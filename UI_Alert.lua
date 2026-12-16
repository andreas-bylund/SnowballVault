local ADDON, ns = ...
-- Popup-fönstret "Snowball mail needs attention" (Alerts.lua bestämmer när). En rad per grupp av brev: antal,
-- var de ligger och hur lång tid som är kvar. Knappar: OK (sett), Remind me... (15 min-2 h), Open (huvudfönstret).
-- Esc och krysset = OK.
local W = ns.W
local UI_Alert = {}
ns.UI_Alert = UI_Alert

local ROW, MAX_ROWS, WIDTH = 40, 6, 470

function UI_Alert:Build()
  if self.frame then return end
  local f = W.Window(ADDON .. "Alert", "Snowball mail needs attention", WIDTH, 240, { db = ns.db.alertWindow, onHide = function()
    if not UI_Alert.quiet and not UI_Alert.empty then ns.Alerts.Dismiss(ns.db, UI_Alert.list) end
  end })
  self.frame = f
  -- ett lager över huvudfönstret (DIALOG): annars ritas de två i varandra när de ligger på samma plats
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetToplevel(true)
  local c = f.content

  f.intro = W.Label(c, "", "GameFontHighlight", "text")
  f.intro:SetPoint("TOPLEFT", 14, -12); f.intro:SetPoint("TOPRIGHT", -14, -12)
  f.intro:SetJustifyH("LEFT")

  f.ok = W.GoldButton(c, "OK", 90, 24, function() f:Hide() end)
  f.ok:SetPoint("BOTTOMRIGHT", -12, 10)
  f.later = W.GoldButton(c, "Remind me...", 140, 24, function(self) UI_Alert:LaterMenu(self) end)
  f.later:SetPoint("RIGHT", f.ok, "LEFT", -8, 0)
  W.Tooltip(f.later, "Remind me...", "Hides this window for a while. It comes back if the mail is still waiting.")
  f.open = W.GoldButton(c, "Open", 100, 24, function() UI_Alert:Open() end)
  f.open:SetPoint("BOTTOMLEFT", 12, 10)

  f.list = W.VirtualList(c, ROW, { onClick = function() UI_Alert:Open() end })
  f.list:SetPoint("TOPLEFT", f.intro, "BOTTOMLEFT", 0, -10)
  f.list:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -12, 44)
  f:Hide()
end

local function fill(row, g)
  row.icon:SetTexture(ns.ICON)
  row.title:SetText(("%s snowballs  %s"):format(ns.Num(g.n), W.Colored("dim", ("(%d %s)"):format(g.mails, g.mails == 1 and "letter" or "letters"))))
  row.sub:SetText(ns.Alerts.Describe(g, ns.Now()))
  if g.urgent then row:SetBadge("URGENT", "bad")
  elseif g.state == "returned" then row:SetBadge("Resend", "warn")
  else row:SetBadge("Soon", "warn") end
end

function UI_Alert:Fill(list)
  self:Build()
  local f = self.frame
  self.list = list
  local returned, soon = 0, 0
  for _, g in ipairs(list) do
    if g.state == "returned" then returned = returned + g.n else soon = soon + g.n end
  end
  self.empty = #list == 0
  f.later:SetEnabled(not self.empty)
  local text
  if self.empty then
    local t = ns.Store.Totals(ns.db, ns.Now(), ns.MAIL_DAYS)
    local days = tonumber(ns.db.settings.warnDays) or 5
    if t.next then
      text = ("Nothing needs attention right now. Next: %s snowballs. %s.\n\nThis window opens by itself when letters in storage have %d days left or fewer, and as soon as letters have come back."):format(
        ns.Num(t.next.n), ns.Alerts.Describe(t.next, ns.Now()), days)
    else
      text = ("No snowballs in the mail, so there is nothing to warn about.\n\nThis window opens by itself when letters in storage have %d days left or fewer, and as soon as letters have come back."):format(days)
    end
  elseif returned > 0 then
    text = ("%s snowballs have come back: open a mailbox and press Renew. Returned mail is always shown here, whatever the days left, because it is deleted when its time runs out."):format(ns.Num(returned))
    if soon > 0 then text = text .. (" %s more go back to the sender soon."):format(ns.Num(soon)) end
  else
    text = ("%s snowballs go back to the sender within %d days. After that the sender has to mail them again."):format(ns.Num(soon), tonumber(ns.db.settings.warnDays) or 5)
  end
  f.intro:SetText(text)
  local rows = math.min(#list, MAX_ROWS)
  f:SetSize(WIDTH, 52 + 18 + 12 + (self.empty and 84 or (returned > 0 and (soon > 0 and 74 or 58) or 44)) + 10 + rows * ROW + 44 + (#list > MAX_ROWS and 14 or 0))
  f.list:Render(list, fill)
end

function UI_Alert:Show(list)
  self:Fill(list)
  self.frame:Show()
  self.frame:Raise()
end

-- quiet = stäng utan att markera som sett (snooze, eller listan blev tom).
function UI_Alert:Hide(quiet)
  if not self.frame then return end
  self.quiet = quiet
  self.frame:Hide()
  self.quiet = nil
end

function UI_Alert:Snooze(minutes)
  local db = ns.db
  db.settings.snoozeMinutes = minutes
  ns.Alerts.Snooze(db, ns.Now(), minutes * 60)
  self:Hide(true)
  ns.Print(("I will remind you again in %s."):format(ns.Alerts.MinutesText(minutes)))
  C_Timer.After(minutes * 60 + 1, function() ns.Alerts.Popup(false) end)
end

function UI_Alert:LaterMenu(anchor)
  local items = { { text = "Remind me...", header = true } }
  for _, m in ipairs(ns.Alerts.SNOOZE_CHOICES) do
    items[#items + 1] = { text = "In " .. ns.Alerts.MinutesText(m), checked = m == ns.db.settings.snoozeMinutes,
      onClick = function() UI_Alert:Snooze(m) end }
  end
  W.ShowPopup(anchor, items, 160)
end

function UI_Alert:IsShown() return self.frame ~= nil and self.frame:IsShown() end

function UI_Alert:Open()
  self:Hide()
  ns.UI:Show()
end

ns:On("DataChanged", function()
  ns.Debounce("AlertPopup", 0.5, function() ns.Alerts.Popup(false) end)
end)
