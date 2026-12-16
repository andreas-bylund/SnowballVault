local ADDON, ns = ...
-- UI: huvudfönstret. Överst räknaren (totalt, väskor, post, nästa tidsgräns), sedan inställningarna (lagringsalt,
-- varningsdagar, tomma platser), knapparna (Buy, Mail to storage, Take, Renew, Return all, Stop) och listan över
-- var snöbollarna finns, med det som går ut först överst. Fönstret öppnas aldrig av sig självt.
local W, Store, Jobs = ns.W, ns.Store, ns.Jobs
local UI = {}
ns.UI = UI

local HINT = "Open a snowball vendor to buy, or a mailbox to mail."

local function bigLabel(parent)
  local ok, fs = pcall(W.Label, parent, "", "GameFontNormalHuge", "titleBright")
  if ok and fs then return fs end
  return W.Label(parent, "", "GameFontNormalLarge", "titleBright")
end

function UI:Build()
  if self.frame then return end
  local db = ns.db
  local s = db.settings
  local f = W.Window(ADDON .. "Frame", "Snowball Vault", 660, 660, { db = db.window, version = ns.VERSION, strip = true })
  self.frame = f
  f:SetToplevel(true)
  local c = f.content

  f.status = W.Label(f.strip, "", "GameFontHighlightSmall", "muted")
  f.status:SetPoint("LEFT", 12, 0); f.status:SetPoint("RIGHT", -70, 0)
  f.status:SetWordWrap(false)
  f.stop = W.GoldButton(f.strip, "Stop", 56, 20, function() Jobs.Stop("Stopped.") end)
  f.stop:SetPoint("RIGHT", -8, 0)

  -- räknaren
  f.icon = c:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(44, 44)
  f.icon:SetPoint("TOPLEFT", f.strip, "BOTTOMLEFT", 4, -12)
  f.icon:SetTexture(ns.ICON)
  f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f.total = bigLabel(c)
  f.total:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 12, -2)
  W.Shadow(f.total)
  f.worth = W.Label(c, "", "GameFontNormalLarge", "good")
  f.worth:SetPoint("BOTTOMLEFT", f.total, "BOTTOMRIGHT", 16, 1)
  f.worth:SetPoint("RIGHT", c, "RIGHT", -16, 0)
  f.worth:SetWordWrap(false)
  f.split = W.Label(c, "", "GameFontHighlight", "text")
  f.split:SetPoint("TOPLEFT", f.total, "BOTTOMLEFT", 0, -6)
  f.next = W.Label(c, "", "GameFontHighlight", "muted")
  f.next:SetPoint("TOPLEFT", f.icon, "BOTTOMLEFT", 0, -10)
  f.next:SetPoint("RIGHT", c, "RIGHT", -16, 0)
  f.next:SetWordWrap(false)

  f.cost = W.Label(c, "", "GameFontHighlight", "muted")
  f.cost:SetPoint("TOPLEFT", f.next, "BOTTOMLEFT", 0, -6)
  f.cost:SetPoint("RIGHT", c, "RIGHT", -16, 0)
  f.cost:SetWordWrap(false)
  W.Tooltip(f.cost, "Cost and return", "What you have paid for snowballs at vendors and in postage since you started counting, also when you buy or mail by hand. The return compares that with what the snowballs you have now are worth. The auction house cut is not included. /snowball resetcost starts from zero.")

  -- inställningarna
  local head = W.Heading(c, "Settings")
  head:SetPoint("TOPLEFT", f.cost, "BOTTOMLEFT", 0, -14)
  head.line:SetPoint("RIGHT", c, "RIGHT", -16, 0)
  local l1 = W.Label(c, "Storage alt", "GameFontHighlightSmall", "muted")
  l1:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -16)
  f.storage = W.TextBox(c, 150, "First name Surname", function(text, user)
    if not user then return end
    s.storage = ns.KeyOf(text) or ""
    ns.Debounce("RefreshUI", 0.3, function() UI:Refresh() end)
  end, 48)
  f.storage:SetPoint("LEFT", l1, "RIGHT", 12, 0)
  W.Tooltip(f.storage, "Storage alt", "The character whose mailbox stores the snowballs. Write the whole name, first name and surname, as in \"Snowballs Bank\".")
  local l2 = W.Label(c, "Warn at (days left)", "GameFontHighlightSmall", "muted")
  l2:SetPoint("LEFT", f.storage, "RIGHT", 18, 0)
  f.warn = W.NumberBox(c, 36, s.warnDays, function(v)
    s.warnDays = math.max(0, math.min(ns.MAIL_DAYS, math.floor(v)))
    f.warn:SetValue(s.warnDays)
    ns:Fire("DataChanged")
  end)
  f.warn:SetPoint("LEFT", l2, "RIGHT", 10, 0)
  W.Tooltip(f.warn, "Warn at", "For letters still in storage: the warning shows them when they have this many days left or fewer before they go back.\n\nLetters that have come back are always shown, whatever the days left. They are the ones that can be deleted.")
  local l3 = W.Label(c, "Keep free slots", "GameFontHighlightSmall", "muted")
  l3:SetPoint("LEFT", f.warn, "RIGHT", 18, 0)
  f.keep = W.NumberBox(c, 36, s.keepFree, function(v)
    s.keepFree = math.max(0, math.floor(v))
    f.keep:SetValue(s.keepFree)
    UI:Refresh()
  end)
  f.keep:SetPoint("LEFT", l3, "RIGHT", 10, 0)
  W.Tooltip(f.keep, "Keep free slots", "Bag slots left empty when buying and when taking snowballs out of the mail.")

  f.popup = W.Checkbox(c, "Warning window", s.popup, function(v) s.popup = v end,
    "Shows a window when mail with snowballs has to be sent again.")
  -- en rad över hela bredden: innehållet är olika brett i de olika utseendena (eget, Naowh Forever, EllesmereUI)
  local function fullRow(anchor, x, y)
    local r = CreateFrame("Frame", nil, c)
    r:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
    r:SetPoint("RIGHT", c, "RIGHT", -16, 0)
    r:SetHeight(24)
    return r
  end
  local checkRow = fullRow(l1, -4, -12)
  f.popup:SetPoint("LEFT", checkRow, "LEFT", 0, 0)
  f.sound = W.Checkbox(c, "Sound", s.sound, function(v) s.sound = v end, "Plays a sound with the warning window.")
  f.sound:SetPoint("LEFT", f.popup, "RIGHT", 112, 0)
  f.chat = W.Checkbox(c, "Chat line", s.chat, function(v) s.chat = v end, "Prints a line in chat at login when mail needs attention.")
  f.chat:SetPoint("LEFT", f.sound, "RIGHT", 56, 0)
  f.minimapBox = W.Checkbox(c, "Minimap button", not db.minimap.hide, function(v)
    if not ns.minimap then return end
    if v then ns.minimap:Show() else ns.minimap:Hide() end
  end, "Shows the button at the minimap. /snowball opens the window without it.")
  f.minimapBox:SetPoint("LEFT", f.chat, "RIGHT", 74, 0)
  f.test = W.GoldButton(c, "Show warning", 110, 22, function() ns.Alerts.Popup(true) end)
  f.test:SetPoint("RIGHT", checkRow, "RIGHT", 0, 0)

  -- knapparna
  local bw, gap = 112, 6
  f.buy = W.GoldButton(c, "Buy snowballs", bw, 24, function() ns.Vendor.BuyFill() end)
  f.buy:SetPoint("TOPLEFT", checkRow, "BOTTOMLEFT", 4, -12)
  W.Tooltip(f.buy, "Buy snowballs", function()
    local plan, why = ns.Vendor.Plan()
    if not plan then return why end
    return ("Fills your bags: %s snowballs for %s. You confirm first."):format(ns.Num(plan.units), W.FormatMoney(plan.cost))
  end)
  f.send = W.GoldButton(c, "Mail to storage", bw, 24, function() ns.Mail.SendAll() end)
  f.send:SetPoint("LEFT", f.buy, "RIGHT", gap, 0)
  W.Tooltip(f.send, "Mail to storage", "Mails every snowball in your bags to the storage alt, 12 stacks per letter.")
  f.take = W.GoldButton(c, "Take from mail", bw, 24, function() ns.Mail.TakeAll() end)
  f.take:SetPoint("LEFT", f.send, "RIGHT", gap, 0)
  W.Tooltip(f.take, "Take from mail", "Takes the snowballs out of the letters in this mailbox until your bags are full.")
  f.renew = W.GoldButton(c, "Renew", bw, 24, function() ns.Mail.Renew() end)
  f.renew:SetPoint("LEFT", f.take, "RIGHT", gap, 0)
  W.Tooltip(f.renew, "Renew", "For returned mail: takes the snowballs out and mails them to the storage alt again, round after round until the mailbox is empty. They get 30 new days.")
  f.back = W.GoldButton(c, "Return all", bw, 24, function() ns.Mail.ReturnAll() end)
  f.back:SetPoint("LEFT", f.renew, "RIGHT", gap, 0)
  W.Tooltip(f.back, "Return all", "On the storage alt: sends every letter with snowballs back to its sender now, instead of waiting for the time to run out. Free, and needs no bag space.")

  -- listan
  -- nederst: listan eller grafen, valt med två flikknappar
  local view = db.view
  f.tabWhere = W.TabButton(c, "Where the snowballs are", 190, 24, function() view.tab = "where"; UI:Refresh() end)
  local tabRow = fullRow(f.buy, -4, -14)
  f.tabWhere:SetPoint("LEFT", tabRow, "LEFT", 0, 0)
  f.tabValue = W.TabButton(c, "Value over time", 140, 24, function() view.tab = "value"; UI:Refresh() end)
  f.tabValue:SetPoint("LEFT", f.tabWhere, "RIGHT", 6, 0)
  f.period = W.Select(c, 110, { { value = 7, label = "7 days" }, { value = 30, label = "30 days" },
    { value = 90, label = "90 days" }, { value = 0, label = "All" } }, view.period, function(v) view.period = v; UI:Refresh() end)
  f.period:SetPoint("RIGHT", tabRow, "RIGHT", 0, 0)

  f.list = W.VirtualList(c, 40, {})
  f.list:SetPoint("TOPLEFT", f.tabWhere, "BOTTOMLEFT", 0, -10)
  f.list:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -14, 22)
  f.empty = W.Label(c, "No snowballs yet. Buy some from a Winter Veil vendor.", "GameFontHighlight", "dim")
  f.empty:SetPoint("TOPLEFT", f.list, "TOPLEFT", 4, -8)

  f.chartTitle = W.Label(c, "", "GameFontHighlight", "text")
  f.chartTitle:SetPoint("TOPLEFT", f.tabWhere, "BOTTOMLEFT", 2, -10)
  f.chartTitle:SetPoint("RIGHT", c, "RIGHT", -16, 0)
  f.chartTitle:SetWordWrap(false)
  f.chart = W.Chart(c, { formatValue = function(v) return W.FormatMoney(v, true) end,
    emptyText = "No price yet. Scan the auction house with Auctionator and the graph starts." })
  f.chart:SetPoint("TOPLEFT", f.chartTitle, "BOTTOMLEFT", -2, -8)
  f.chart:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -14, 14)

  f.storage:SetValue(s.storage)
  f:HookScript("OnShow", function() UI:Refresh() end)
  f:SetScript("OnUpdate", function(self, elapsed)
    self.tick = (self.tick or 0) + elapsed
    if self.tick > 20 then self.tick = 0; UI:Refresh() end
  end)
  f:Hide()
end

local BADGE = { stored = "text", returned = "warn", lost = "bad" }
-- "  12g34s" i grönt efter antalet, eller "" utan pris.
local function worth(n)
  local text = ns.Value.Text(n, true)
  return text ~= "" and ("  " .. W.Colored("good", text)) or ""
end
local function fill(row, e)
  local now = ns.Now()
  row.icon:SetTexture(ns.ICON)
  if e.bags then
    row.title:SetText(("%s snowballs"):format(ns.Num(e.n)) .. worth(e.n))
    row.sub:SetText(("In %s's bags"):format(ns.ShortName(e.key)))
    row:SetBadge("", "dim")
    return
  end
  local g = e
  row.title:SetText(("%s snowballs%s  %s"):format(ns.Num(g.n), worth(g.n), W.Colored("dim", ("(%d %s%s)"):format(g.mails,
    g.mails == 1 and "letter" or "letters", g.pred and ", not seen in the mailbox yet" or ""))))
  row.sub:SetText(ns.Alerts.Describe(g, now))
  if g.state == "lost" then
    row:SetBadge("Lost?", "bad")
  else
    local warn = (tonumber(ns.db.settings.warnDays) or 5) * 86400
    local left = g.deadline - now
    local role = BADGE[g.state]
    if left <= warn then role = g.state == "returned" and "bad" or "warn" end
    row:SetBadge(("%d d"):format(math.floor(left / 86400)), role)
  end
end

function UI:Refresh()
  local f = self.frame
  if not f or not f:IsShown() then return end
  local db, now = ns.db, ns.Now()
  local t = Store.Totals(db, now, ns.MAIL_DAYS)
  local me = ns.PlayerKey()
  local mine = (db.chars[me] and db.chars[me].bags) or 0

  f.total:SetText(("%s snowballs"):format(ns.Num(t.total)))
  f.split:SetText(("In bags: %s  (this character %s)      In the mail: %s"):format(ns.Num(t.bags), ns.Num(mine), ns.Num(t.mail)))
  local value = ns.Value.Of(t.total)
  f.worth:SetText(value and ("%s  %s"):format(W.FormatMoney(value), W.Colored("dim", "(" .. ns.Value.SourceText() .. ")"))
    or W.Colored("dim", "(" .. ns.Value.SourceText() .. ")"))
  local roi = ns.Value.Roi(db.spent, t.total)
  if roi.spent <= 0 then
    f.cost:SetText(W.Colored("dim", "Bought: nothing yet. Purchases and postage are counted from now on."))
  else
    local text = ("Bought: %s for %s   Postage: %s"):format(ns.Num(roi.bought), W.FormatMoney(roi.cost), W.FormatMoney(roi.postage))
    if roi.profit then
      local sign = roi.profit >= 0 and "+" or "-"
      text = text .. "   " .. W.Colored(roi.profit >= 0 and "good" or "bad",
        ("Return: %s%s (%s%d%%)"):format(sign, W.FormatMoney(math.abs(roi.profit)), sign, math.floor(math.abs(roi.pct) + 0.5)))
    end
    f.cost:SetText(text)
  end
  if t.next then
    local g = t.next
    local urgent = (g.deadline - now) <= (tonumber(db.settings.warnDays) or 5) * 86400
    local text = ("Next: %s snowballs. %s."):format(ns.Num(g.n), ns.Alerts.Describe(g, now))
    f.next:SetText(urgent and W.Colored(g.state == "returned" and "bad" or "warn", text) or text)
  elseif t.lost > 0 then
    f.next:SetText(W.Colored("bad", ("%s snowballs may be lost: their time ran out. Open the mailbox to check."):format(ns.Num(t.lost))))
  else
    f.next:SetText("Nothing in the mail.")
  end

  -- knapparna
  local running = Jobs.Running()
  local mailOpen = ns.Mail.IsOpen()
  local target = ns.Mail.Target()
  local inboxN, returnable = ns.Mail.InboxSummary()
  f.buy:SetEnabled(not running and ns.Vendor.Find() ~= nil)
  f.send:SetEnabled(not running and mailOpen and target ~= nil and mine > 0)
  f.take:SetEnabled(not running and mailOpen and inboxN > 0)
  f.renew:SetEnabled(not running and mailOpen and target ~= nil and (inboxN > 0 or mine > 0))
  f.back:SetEnabled(not running and mailOpen and returnable > 0)
  f.stop:SetShown(running ~= nil)
  f.minimapBox:SetChecked(not db.minimap.hide)   -- knappen går också att dölja med högerklick eller /snowball minimap

  local status = Jobs.Status()
  if not running then
    if db.settings.storage == "" then
      status = "Set a storage alt below. " .. HINT
    elseif status == "" or not (mailOpen or ns.Vendor.IsOpen()) then
      status = HINT
    end
  end
  f.status:SetText(status)

  -- listan: brevgrupperna (det som går ut först överst), sedan väskorna per karaktär
  local entries = Store.Groups(db, now, ns.MAIL_DAYS)
  local bags = {}
  for key, ch in pairs(db.chars) do
    if (ch.bags or 0) > 0 then bags[#bags + 1] = { bags = true, key = key, n = ch.bags } end
  end
  table.sort(bags, function(a, b) return a.n > b.n end)
  for _, b in ipairs(bags) do entries[#entries + 1] = b end
  local showValue = db.view.tab == "value"
  f.tabWhere:SetSelected(not showValue); f.tabValue:SetSelected(showValue)
  f.list:SetShown(not showValue)
  f.empty:SetShown(not showValue and #entries == 0)
  f.period:SetShown(showValue); f.chartTitle:SetShown(showValue); f.chart:SetShown(showValue)
  if not showValue then
    f.list:Render(entries, fill)
    return
  end

  -- grafen: värdet av allt (antal x styckpris) över perioden
  local history = db.history or {}
  local days = tonumber(db.view.period) or 30
  local from = days > 0 and now - days * 86400 or (history[1] and history[1][1] or now - 86400)
  if now - from < 3600 then from = now - 3600 end
  local points = ns.Value.Points(history, from, now, value)
  local first = points[1]
  local title = value and ("Worth now: %s"):format(W.Colored("good", W.FormatMoney(value))) or "Worth now: unknown"
  if value and first and first[1] < now and first[2] ~= value then
    local diff = value - first[2]
    title = title .. "    " .. W.Colored(diff >= 0 and "good" or "bad", (diff >= 0 and "+" or "-") .. W.FormatMoney(math.abs(diff)))
      .. W.Colored("dim", " over the period")
  end
  f.chartTitle:SetText(title)
  f.period:SetValue(db.view.period)
  f.chart:SetData({ { label = "Value", color = "title", points = points } }, from, now)
end

function UI:Show() self:Build(); self.frame:Show() end
function UI:Hide() if self.frame then self.frame:Hide() end end
function UI:Toggle() if self.frame and self.frame:IsShown() then self:Hide() else self:Show() end end

for _, ev in ipairs({ "DataChanged", "JobChanged", "ValueChanged", "PLAYER_MONEY" }) do
  ns:On(ev, function() ns.Debounce("RefreshUI", 0.1, function() UI:Refresh() end) end)
end

ns:On("Login", function()
  ns.minimap = W.MinimapButton("SnowballVault", ns.ICON, ns.db.minimap, {
    onClick = function() UI:Toggle() end,
    print = ns.Print,
    hiddenMessage = "Minimap button hidden. The check box under Settings or /snowball minimap shows it again.",
    onRightClick = function() ns.minimap:Hide(); UI:Refresh() end,
    tooltip = function(tt)
      local now = ns.Now()
      local t = Store.Totals(ns.db, now, ns.MAIL_DAYS)
      tt:AddLine("Snowball Vault", 1, 0.82, 0.25)
      tt:AddLine(("%s snowballs (%s in bags, %s in the mail)"):format(ns.Num(t.total), ns.Num(t.bags), ns.Num(t.mail)), 0.9, 0.9, 0.9)
      local value = ns.Value.Of(t.total)
      if value then tt:AddLine(("Worth %s (%s)"):format(W.FormatMoney(value), ns.Value.SourceText()), 0.33, 0.88, 0.44) end
      if t.next then tt:AddLine(ns.Alerts.Describe(t.next, now), 1, 0.63, 0.25) end
      tt:AddLine(" ")
      tt:AddLine("Left-click: open. Right-click: hide this button.", 0.8, 0.8, 0.8)
    end,
  })
end)
