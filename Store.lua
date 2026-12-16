local ADDON, ns = ...
-- Store: var snöbollarna finns och när breven går ut. Ren logik utan spel-API (testas i Tools\tests).
--   db.chars[key] = { bags = antal i väskorna, bagsAt, inbox = { brev... }, inboxAt, hidden = brev som lådan inte visar }
--   brev = { n = antal snöbollar, exp = när dagarna är slut, from = avsändarens nyckel, ret = returnerat brev,
--            pred = förutsagt (inte läst i lådan än), at = när det skickades }
-- Ett brev som skickas läggs som förutsägelse (pred) i mottagarens låda med 30 dagar; när den lådan sedan läses
-- ersätter verkligheten förutsägelsen. Så ser Alt 1 klockan ticka utan att logga in på Alt 2.
-- Regeln för utgångna brev: ett vanligt brev går tillbaka till avsändaren med 30 nya dagar; ett returnerat brev
-- som går ut raderas.
local Store = {}
ns.Store = Store

local DAY = 86400
Store.DELIVERY = 3900          -- brev mellan olika konton tar en timme: så länge får en förutsägelse vara osedd
Store.MATCH = 1.5 * DAY        -- ett läst brev motsvarar en förutsägelse om antal och avsändare stämmer och tiden är nära

function Store.Char(db, key)
  local c = db.chars[key]
  if not c then
    c = { bags = 0, inbox = {} }
    db.chars[key] = c
  end
  c.inbox = c.inbox or {}
  return c
end

-- Hittar en känd karaktär oavsett skiftläge (namnet i inställningen skrivs för hand).
function Store.FindKey(db, key)
  if not key then return nil end
  if db.chars[key] then return key end
  local low = key:lower()
  for k in pairs(db.chars) do if k:lower() == low then return k end end
  return key
end

function Store.SetBags(db, key, n, now)
  local c = Store.Char(db, key)
  if c.bags == n then return false end
  c.bags, c.bagsAt = n, now
  return true
end

-- Ett skickat brev: förutsägelse i mottagarens låda.
function Store.AddSent(db, toKey, fromKey, n, now, mailDays, returned)
  if not toKey or (n or 0) <= 0 then return end
  local c = Store.Char(db, Store.FindKey(db, toKey))
  c.inbox[#c.inbox + 1] = { n = n, exp = now + (mailDays or 30) * DAY, from = fromKey, ret = returned or nil, pred = true, at = now }
end

-- Lådan på key är läst: mails = { { n, exp, from, ret } }, hidden = brev som servern har men lådan inte visar.
-- Förutsägelser som inte syns än behålls om de är nyskickade eller ryms bland de dolda breven.
function Store.SetInbox(db, key, mails, hidden, now)
  local c = Store.Char(db, key)
  local used, keep = {}, {}
  local room = hidden or 0
  for _, old in ipairs(c.inbox) do
    if old.pred then
      local found
      for i, m in ipairs(mails) do
        if not used[i] and m.n == old.n and (m.ret and true or false) == (old.ret and true or false)
          and math.abs(m.exp - old.exp) < Store.MATCH then
          used[i], found = true, true
          break
        end
      end
      if not found then
        if now - (old.at or 0) < Store.DELIVERY then
          keep[#keep + 1] = old
        elseif room > 0 and old.exp > now then
          keep[#keep + 1] = old
          room = room - 1
        end
      end
    end
  end
  local inbox = {}
  for _, m in ipairs(mails) do inbox[#inbox + 1] = { n = m.n, exp = m.exp, from = m.from, ret = m.ret or nil } end
  for _, old in ipairs(keep) do inbox[#inbox + 1] = old end
  c.inbox, c.inboxAt, c.hidden = inbox, now, hidden or 0
  -- brev som jag skickade och som har gått ut hos mottagaren ligger nu i min låda: glöm dem där
  for other, oc in pairs(db.chars) do
    if other ~= key and oc.inbox then
      for i = #oc.inbox, 1, -1 do
        local m = oc.inbox[i]
        if not m.ret and m.exp <= now and m.from and m.from:lower() == key:lower() then table.remove(oc.inbox, i) end
      end
    end
  end
end

-- Var varje brev är just nu: { holder = nyckel, from, n, deadline, state, pred }.
--   state "stored"   ligger hos mottagaren; deadline = när det går tillbaka till avsändaren
--         "returned" ligger hos avsändaren som returnerat brev; deadline = när det raderas
--         "lost"     tiden har gått ut för ett returnerat brev
function Store.Mails(db, now, mailDays)
  local out = {}
  local span = (mailDays or 30) * DAY
  for key, c in pairs(db.chars) do
    for _, m in ipairs(c.inbox or {}) do
      local e = { n = m.n, from = m.from, pred = m.pred or false }
      if m.ret then
        e.holder, e.deadline = key, m.exp
        e.state = m.exp > now and "returned" or "lost"
      elseif m.exp > now then
        e.holder, e.deadline, e.state = key, m.exp, "stored"
      else
        -- gick ut hos mottagaren: på väg tillbaka (inte bekräftat förrän avsändarens låda är läst)
        e.holder, e.from, e.deadline, e.pred = m.from or key, key, m.exp + span, true
        e.state = e.deadline > now and "returned" or "lost"
      end
      out[#out + 1] = e
    end
  end
  return out
end

-- Slår ihop brev med samma plats, läge, avsändare och dag: { holder, from, state, pred, n, mails, deadline (tidigaste) }.
-- Sorterat med det som brinner först överst.
function Store.Groups(db, now, mailDays)
  local groups, index = {}, {}
  for _, e in ipairs(Store.Mails(db, now, mailDays)) do
    local id = table.concat({ e.holder:lower(), e.state, (e.from or ""):lower(), math.floor(e.deadline / DAY), e.pred and 1 or 0 }, "|")
    local g = index[id]
    if not g then
      g = { id = id, holder = e.holder, from = e.from, state = e.state, pred = e.pred, n = 0, mails = 0, deadline = e.deadline }
      index[id] = g
      groups[#groups + 1] = g
    end
    g.n, g.mails = g.n + e.n, g.mails + 1
    if e.deadline < g.deadline then g.deadline = e.deadline end
  end
  local rank = { lost = 0, returned = 1, stored = 2 }
  table.sort(groups, function(a, b)
    if a.state ~= b.state and (a.state == "lost" or b.state == "lost") then return rank[a.state] < rank[b.state] end
    if a.deadline ~= b.deadline then return a.deadline < b.deadline end
    return a.id < b.id
  end)
  return groups
end

-- Summor: { bags, mail, lost, total (bags + mail), next = gruppen som går ut först }.
function Store.Totals(db, now, mailDays)
  local t = { bags = 0, mail = 0, lost = 0 }
  for _, c in pairs(db.chars) do t.bags = t.bags + (c.bags or 0) end
  for _, g in ipairs(Store.Groups(db, now, mailDays)) do
    if g.state == "lost" then
      t.lost = t.lost + g.n
    else
      t.mail = t.mail + g.n
      if not t.next or g.deadline < t.next.deadline then t.next = g end
    end
  end
  t.total = t.bags + t.mail
  return t
end

-- Det som kräver handling: returnerade brev (måste tas ut och skickas igen innan de raderas) och lagrade brev
-- med högst warnDays dagar kvar. urgent = returnerat brev inom varningstiden.
function Store.Due(db, now, warnDays, mailDays)
  local warn = (warnDays or 5) * DAY
  local out = {}
  for _, g in ipairs(Store.Groups(db, now, mailDays)) do
    local left = g.deadline - now
    if g.state == "returned" or (g.state == "stored" and left <= warn) then
      g.left = left
      g.urgent = g.state == "returned" and left <= warn
      out[#out + 1] = g
    end
  end
  return out
end

function Store.Forget(db, key) db.chars[key] = nil end
