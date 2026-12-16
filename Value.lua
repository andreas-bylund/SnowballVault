local ADDON, ns = ...
-- Value: vad snöbollarna är värda i guld, och historiken bakom grafen.
--   Pris: Auctionators senaste pris (Auctionator.API.v1, alltid via pcall), annars vad en handlare betalar.
--   Value.Each() -> koppar per styck (eller nil), källa "ah" | "vendor" | nil. Svaret sparas i fem minuter och
--   glöms när AH stängs, då Auctionator kan ha nya priser.
--   Historik: db.history = { { t, antal, styckpris } }. En ny punkt när antalet eller priset har ändrats, dock högst
--   en per timme (den senaste skrivs över), och minst en var sjätte timme. Inget skrivs medan ett jobb går:
--   då är snöbollarna på väg mellan väskor och post.
local Store = ns.Store
local Value = {}
ns.Value = Value
Value.KEEP = 300
Value.MERGE = 3600
Value.EVERY = 6 * 3600
Value.MAX = 1500

local cache

local function api()
  local a = _G.Auctionator
  a = type(a) == "table" and type(a.API) == "table" and a.API.v1
  return type(a) == "table" and type(a.GetAuctionPriceByItemID) == "function" and a or nil
end
function Value.HasAuctionator() return api() ~= nil end

local function number(ok, v)
  if ok and type(v) == "number" and v > 0 then return v end
  return nil
end

local function vendorPrice()
  if not (C_Item and C_Item.GetItemInfo) then return nil end
  local r = { pcall(C_Item.GetItemInfo, ns.ITEM) }
  return number(r[1], r[12])   -- sellPrice är det elfte värdet
end

function Value.Each()
  local now = ns.Now()
  if cache and now - cache.at < Value.KEEP then return cache.price, cache.source end
  local price, source
  local a = api()
  if a then
    price = number(pcall(a.GetAuctionPriceByItemID, ADDON, ns.ITEM))
    if price then source = "ah" end
  end
  if not price then
    price = vendorPrice()
    if price then source = "vendor" end
  end
  -- utan pris (föremålet inte inläst än): prova igen snart i stället för i fem minuter
  cache = { price = price, source = source, at = price and now or now - Value.KEEP + 15 }
  return price, source
end

-- Hur gammalt Auctionators pris är, i dagar (0 = sett i dag).
function Value.Age()
  local a = api()
  if not a or type(a.GetAuctionAgeByItemID) ~= "function" then return nil end
  local ok, v = pcall(a.GetAuctionAgeByItemID, ADDON, ns.ITEM)
  if ok and type(v) == "number" then return v end
  return nil
end

function Value.Clear() cache = nil end

-- Värdet av n snöbollar i koppar (nil utan pris).
function Value.Of(n)
  local p = Value.Each()
  return p and p * (n or 0) or nil
end

-- "12g 34s 56c" för n snöbollar, eller "" utan pris.
function Value.Text(n, compact)
  local v = Value.Of(n)
  return v and ns.W.FormatMoney(v, compact) or ""
end

-- "2s 10c each, Auctionator, seen today" / "vendor price".
function Value.SourceText()
  local p, source = Value.Each()
  if not p then
    return Value.HasAuctionator() and "no price yet: scan the auction house" or "no price: Auctionator is not loaded"
  end
  local text = ns.W.FormatMoney(p) .. " each"
  if source == "vendor" then return text .. ", vendor price" end
  local age = Value.Age()
  if age then text = text .. (age <= 0 and ", seen today" or (", seen %d d ago"):format(age)) end
  return text
end

-- ---------------------------------------------------------------- vad det har kostat
-- { bought, cost, postage, spent (cost + postage), value, profit, pct } för total snöbollar i lager.
-- value/profit/pct är nil utan pris; pct är nil när inget har kostat något. AH-avgiften är inte med.
function Value.Roi(spent, total)
  spent = spent or {}
  local r = { bought = spent.bought or 0, cost = spent.cost or 0, postage = spent.postage or 0 }
  r.spent = r.cost + r.postage
  r.value = Value.Of(total)
  if r.value then
    r.profit = r.value - r.spent
    if r.spent > 0 then r.pct = r.profit / r.spent * 100 end
  end
  return r
end

-- ---------------------------------------------------------------- historik
-- Lägger till (eller skriver över) en punkt. Returnerar true om något ändrades.
function Value.AddPoint(history, now, n, price)
  local last = history[#history]
  if last then
    local same = last[2] == n and last[3] == price
    if same and now - last[1] < Value.EVERY then return false end
    if now - last[1] < Value.MERGE then
      last[2], last[3] = n, price
      return true
    end
  end
  history[#history + 1] = { now, n, price }
  while #history > Value.MAX do table.remove(history, 1) end
  return true
end

function Value.Record()
  local db = ns.db
  if not db then return end
  if ns.Jobs.Running() then ns.Debounce("ValueRecord", 5, Value.Record) return end
  local price = Value.Each()
  if not price then return end
  local now = ns.Now()
  local t = Store.Totals(db, now, ns.MAIL_DAYS)
  db.history = db.history or {}
  if Value.AddPoint(db.history, now, t.total, price) then ns:Fire("ValueChanged") end
end

-- Punkterna för grafen: { { t, värde i koppar } } från from till now, med värdet vid from som första punkt och
-- värdet just nu som sista.
function Value.Points(history, from, now, nowValue)
  local points, before = {}, nil
  for _, h in ipairs(history or {}) do
    local v = h[2] * h[3]
    if h[1] < from then before = v
    elseif h[1] <= now then
      if #points == 0 and before then points[1] = { from, before } end
      points[#points + 1] = { h[1], v }
    end
  end
  if #points == 0 and before then points[1] = { from, before } end
  if nowValue and (#points == 0 or points[#points][1] < now) then points[#points + 1] = { now, nowValue } end
  return points
end

ns:On("Login", function() C_Timer.After(10, Value.Record) end)
ns:On("DataChanged", function() ns.Debounce("ValueRecord", 5, Value.Record) end)

local f = CreateFrame("Frame")
ns.W.RegisterEvents(f, { "AUCTION_HOUSE_CLOSED" })
f:SetScript("OnEvent", function()
  Value.Clear()
  ns.Debounce("ValueRecord", 2, Value.Record)
end)
