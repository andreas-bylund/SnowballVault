local ADDON, ns = ...
-- Core: namnrymden, databasen, händelsebussen och småhjälpare. Allt annat lyssnar med ns:On(namn, fn);
-- spelets händelser skickas vidare under sitt eget namn, och egna heter "Init", "Login", "DataChanged", "JobChanged".
local W = ns.W

ns.VERSION = "0.4.2"
ns.ITEM = 17202                                     -- Snowball
ns.ICON = "Interface\\Icons\\INV_Ammo_Snowball"
ns.MAIL_DAYS = 30                                   -- så länge ligger ett brev innan det går ut
ns.Print = W.Printer("Snowball Vault", "9fd8ff")
-- Annan UI-svit, som i Bylund Forever: Naowh Forever i första hand, annars EllesmereUI. Utseendet börjar vid PLAYER_LOGIN.
ns.skinSuite = W.UseNaowh(ADDON) and "naowh" or nil
if not ns.skinSuite then ns.skinSuite = W.UseEllesmere(ADDON) and "eui" or nil end

local bus = W.EventBus(function(err) ns.Print("error: " .. tostring(err)) end)
function ns:On(name, fn) bus:On(name, fn) end
function ns:Fire(name, ...) bus:Fire(name, ...) end

function ns.Now()
  if GetServerTime then
    local ok, t = pcall(GetServerTime)
    if ok and type(t) == "number" then return t end
  end
  return time()
end

-- Kör fn en gång, delay sekunder efter det senaste anropet med samma nyckel.
local tokens = {}
function ns.Debounce(key, delay, fn)
  local token = {}
  tokens[key] = token
  C_Timer.After(delay, function()
    if tokens[key] == token then tokens[key] = nil; fn() end
  end)
end

-- Forever: en karaktär heter "Förnamn Efternamn" och realms finns inte. Nyckeln är hela namnet (som i Bylund Forever).
-- UnitNameUnmodified ger (förnamn, efternamn); UnitName som reserv. UnitFullName används inte: på Forever är dess
-- andra värde efternamnet, inte realm.
function ns.PlayerName()
  local fn = UnitNameUnmodified or UnitName
  local ok, first, surname = pcall(fn, "player")
  if not ok or type(first) ~= "string" or first == "" then return "Unknown" end
  if type(surname) ~= "string" or surname == "" then return first end
  local sep = Constants and Constants.CharacterNameSeparatorConsts
    and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR or " "
  local tail = sep .. surname
  if first:sub(-#tail) == tail then return first end
  return first .. tail
end
function ns.PlayerKey() return ns.PlayerName() end

-- Ett namn som det skrivs för hand eller står i ett brev till nyckeln: "Förnamn-Efternamn" (länk-/whisperformen)
-- och extra mellanslag blir "Förnamn Efternamn".
function ns.KeyOf(name)
  if type(name) ~= "string" then return nil end
  name = name:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if name == "" then return nil end
  if not name:find(" ", 1, true) then
    local first, surname = name:match("^([^%-]+)%-([^%-]+)$")
    if first then return first .. " " .. surname end
  end
  return name
end
function ns.ShortName(key) return key or "?" end
function ns.SameChar(a, b) return a ~= nil and b ~= nil and a:lower() == b:lower() end

-- 1234567 -> "1 234 567"
function ns.Num(n)
  local s = tostring(math.floor((n or 0) + 0.5))
  local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
  return (out:gsub("^%s+", ""))
end

-- Sekunder -> "4 d 3 h", "5 h 10 min", "12 min".
function ns.Duration(sec)
  sec = math.max(0, math.floor(sec or 0))
  local d, h, m = math.floor(sec / 86400), math.floor((sec % 86400) / 3600), math.floor((sec % 3600) / 60)
  if d > 0 then return ("%d d %d h"):format(d, h) end
  if h > 0 then return ("%d h %d min"):format(h, m) end
  return ("%d min"):format(m)
end

local DEFAULTS = {
  settings = { storage = "", warnDays = 5, keepFree = 0, popup = true, sound = true, chat = true, snoozeMinutes = 30 },
  chars = {},
  window = {}, alertWindow = {},
  minimap = { hide = false, angle = 215 },
  seen = {},
  history = {},
  spent = { bought = 0, cost = 0, postage = 0 },   -- köpta snöbollar, vad de kostade och portot (koppar)
  view = { tab = "where", period = 30 },
}

local f = CreateFrame("Frame")
ns.failedEvents = W.RegisterEvents(f, { "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED",
  "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE", "MAIL_SEND_SUCCESS", "MAIL_SEND_INFO_UPDATE", "MAIL_FAILED", "MERCHANT_SHOW", "MERCHANT_CLOSED",
  "MERCHANT_UPDATE", "PLAYER_MONEY", "PLAYER_REGEN_ENABLED" })
f:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= ADDON then return end
    SnowballVaultDB = W.CopyDefaults(SnowballVaultDB or {}, DEFAULTS)
    ns.db = SnowballVaultDB
    -- före 0.3.0 var nycklarna "Namn-Realm" med bara förnamnet: den datan går inte att känna igen, börja om
    if ns.db.schema ~= 2 then
      ns.db.chars, ns.db.history, ns.db.seen, ns.db.schema = {}, {}, {}, 2
      ns.db.settings.storage = ns.KeyOf(ns.db.settings.storage) or ""
    end
    ns:Fire("Init")
  elseif event == "PLAYER_LOGIN" then
    if not ns.db then return end
    ns:Fire("Login")
  elseif ns.db then
    ns:Fire(event, ...)
  end
end)

W.Slash("SNOWBALLVAULT", { "/snowball", "/snowballvault", "/sbv" }, function(cmd, arg)
  if cmd == "alert" then
    ns.Alerts.Popup(true)
  elseif cmd == "storage" and arg ~= "" then
    ns.db.settings.storage = ns.KeyOf(arg) or ""
    ns.Print("Storage alt set to " .. ns.db.settings.storage .. ".")
    ns:Fire("DataChanged")
  elseif cmd == "resetcost" then
    ns.db.spent = { bought = 0, cost = 0, postage = 0 }
    ns.Print("The bought amount, the cost and the postage are back at zero.")
    ns:Fire("DataChanged")
  elseif cmd == "minimap" then
    if ns.minimap then ns.minimap:Toggle(); ns:Fire("DataChanged") end
  elseif cmd == "help" then
    ns.Print("/snowball - open the window. /snowball alert - show the mail warning. /snowball storage <name> - set the storage alt. /snowball resetcost - start counting the cost from zero. /snowball minimap - show or hide the minimap button.")
  else
    ns.UI:Toggle()
  end
end)
