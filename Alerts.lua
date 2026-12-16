local ADDON, ns = ...
-- Alerts: chattraden och popup-fönstret (UI_Alert.lua) när brev med snöbollar måste skickas om. Samma modell som
-- Rested-notisen i Bylund Forever:
--   Popup: visas när det finns något i Store.Due (returnerade brev, eller lagrade brev med högst warnDays dagar
--   kvar) som du inte redan har stängt. "OK"/stäng = sett (sparas per grupp, och ett returnerat brev som kommer
--   in i varningstiden räknas som nytt). "Remind me..." tystar popupen i 15 min-2 h. Allt "sett" glöms vid en
--   riktig inloggning (inte vid /reload), så varje inloggning påminner tills breven är omskickade.
--   Aldrig i strid: då väntar popupen till PLAYER_REGEN_ENABLED.
local Store = ns.Store
local Alerts = {}
ns.Alerts = Alerts

Alerts.SNOOZE_CHOICES = { 15, 30, 60, 120 }   -- minuter i "Remind me..."-menyn
Alerts.CHECK_EVERY = 300

function Alerts.Mark(g) return g.urgent and "U" or "S" end

function Alerts.List(db, now)
  return Store.Due(db, now, tonumber(db.settings.warnDays) or 5, ns.MAIL_DAYS)
end

-- De som inte är stängda med samma märke.
function Alerts.Fresh(list, seen)
  local out = {}
  for _, g in ipairs(list) do
    if (seen or {})[g.id] ~= Alerts.Mark(g) then out[#out + 1] = g end
  end
  return out
end

-- Markera listan som sedd; glöm dem som inte längre är med.
function Alerts.Dismiss(db, list)
  local seen = {}
  for _, g in ipairs(list or {}) do seen[g.id] = Alerts.Mark(g) end
  db.seen = seen
end

function Alerts.NewSession(db)
  db.seen = {}
  db.snooze = nil
end

function Alerts.Snooze(db, now, seconds) db.snooze = math.floor(now + (seconds or 1800)) end

function Alerts.MinutesText(m)
  if m % 60 == 0 then
    local h = m / 60
    return h == 1 and "1 hour" or ("%d hours"):format(h)
  end
  return ("%d min"):format(m)
end

-- En rad om gruppen: var den ligger och vad som händer när tiden är slut.
function Alerts.Describe(g, now)
  local left = ns.Duration(g.deadline - now)
  local where = ("In %s's mailbox"):format(ns.ShortName(g.holder))
  if g.state == "returned" then
    return ("%s (returned). Deleted in %s"):format(where, left)
  elseif g.state == "stored" then
    return ("%s. Goes back to %s in %s"):format(where, ns.ShortName(g.from), left)
  end
  return ("%s: the time ran out"):format(where)
end

local function inCombat()
  return InCombatLockdown and select(2, pcall(InCombatLockdown)) == true
end

local function sound()
  if not ns.db.settings.sound or not PlaySound then return end
  pcall(PlaySound, SOUNDKIT and SOUNDKIT.READY_CHECK or 8960)
end

-- Popupen: visa (force = även det som är stängt och trots snooze), eller uppdatera om den redan syns.
function Alerts.Popup(force)
  local db = ns.db
  local now = ns.Now()
  local list = Alerts.List(db, now)
  if ns.UI_Alert:IsShown() then
    -- ett fönster som öppnades tomt (med knappen) står kvar tills du stänger det
    if #list > 0 then ns.UI_Alert:Fill(list) elseif not ns.UI_Alert.empty then ns.UI_Alert:Hide(true) end
    return true
  end
  if not force then
    if not db.settings.popup or #list == 0 then return false end
    if db.snooze and now < db.snooze then return false end
    if #Alerts.Fresh(list, db.seen) == 0 then return false end
    if inCombat() then Alerts.waitCombat = true; return false end
  elseif #list == 0 then
    -- "Show warning" utan något att varna för: visa fönstret ändå, med besked om läget
    ns.UI_Alert:Show(list)
    return true
  end
  ns.UI_Alert:Show(list)
  sound()
  return true
end

function Alerts.Check(isLogin)
  local db = ns.db
  if not db then return end
  if isLogin and db.settings.chat then
    local now = ns.Now()
    local list = Alerts.List(db, now)
    if #list > 0 then
      local n = 0
      for _, g in ipairs(list) do n = n + g.n end
      ns.Print(("|cffff6060%s snowballs in the mail need attention.|r First: %s."):format(ns.Num(n), Alerts.Describe(list[1], now)))
    end
  end
  Alerts.Popup(false)
end

ns:On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
  if isLogin and not isReload then Alerts.NewSession(ns.db) end
end)
ns:On("Login", function()
  C_Timer.After(6, function() Alerts.Check(true) end)
  C_Timer.NewTicker(Alerts.CHECK_EVERY, function() Alerts.Check(false) end)
end)
ns:On("PLAYER_REGEN_ENABLED", function()
  if Alerts.waitCombat then
    Alerts.waitCombat = false
    Alerts.Popup(false)
  end
end)
