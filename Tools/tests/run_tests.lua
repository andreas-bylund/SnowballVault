local ADDON_DIR, ADDON_NAME = ADDON_DIR, ADDON_NAME
local mock = dofile(MOCK_PATH)
mock.install()

local passed, failed = 0, 0
local function check(cond, msg)
  if cond then passed = passed + 1 else failed = failed + 1; io.write("FAIL: ", msg, "\n") end
end
local function section(name) io.write("\n== ", name, "\n") end

-- ---------------------------------------------------------------- spelet: väskor, vendor, post
local SNOW, STACK, DAY = 17202, 20, 86400
local G = { me = "Bylund Buyer", money = 100000, bags = {}, sizes = { [0] = 16, [1] = 8 }, cursor = nil, send = {},
  inboxes = {}, queue = {}, pending = false, merchant = nil, sentLetters = {} }
for bag, size in pairs(G.sizes) do G.bags[bag] = {} end
local function inbox() G.inboxes[G.me] = G.inboxes[G.me] or {}; return G.inboxes[G.me] end

_G.NUM_BAG_SLOTS = 1
_G.ATTACHMENTS_MAX_SEND, _G.ATTACHMENTS_MAX_RECEIVE = 12, 16
_G.UnitName = function() return (G.me:match("^(%S+)")) end
_G.UnitNameUnmodified = function() return G.me:match("^(%S+) (%S+)$") end
_G.GetMoney = function() return G.money end
_G.InCombatLockdown = function() return false end
_G.C_Item.GetItemMaxStackSizeByID = function() return STACK end
_G.C_Container = {
  GetContainerNumSlots = function(bag) return G.sizes[bag] or 0 end,
  GetContainerItemInfo = function(bag, slot)
    local it = G.bags[bag] and G.bags[bag][slot]
    if it then return { itemID = it.id, stackCount = it.n, isLocked = it.locked or false } end
  end,
  GetContainerNumFreeSlots = function(bag)
    local free = 0
    for slot = 1, G.sizes[bag] or 0 do if not G.bags[bag][slot] then free = free + 1 end end
    return free, 0
  end,
  PickupContainerItem = function(bag, slot)
    local it = G.bags[bag][slot]
    if it and not it.locked then G.cursor = { bag = bag, slot = slot } end
  end,
}
_G.GetCursorInfo = function() if G.cursor then return "item", SNOW end end
_G.ClearCursor = function() G.cursor = nil end
local function addToBags(id, n)
  for bag = 0, 1 do
    for slot = 1, G.sizes[bag] do
      local it = G.bags[bag][slot]
      if it and it.id == id and it.n < STACK and n > 0 then local add = math.min(STACK - it.n, n); it.n = it.n + add; n = n - add end
    end
  end
  for bag = 0, 1 do
    for slot = 1, G.sizes[bag] do
      if n > 0 and not G.bags[bag][slot] then local add = math.min(STACK, n); G.bags[bag][slot] = { id = id, n = add }; n = n - add end
    end
  end
  return n   -- det som inte fick plats
end
-- vendor
_G.GetMerchantNumItems = function() return G.merchant and #G.merchant or 0 end
_G.GetMerchantItemID = function(i) return G.merchant and G.merchant[i] and G.merchant[i].id end
_G.GetMerchantItemMaxStack = function() return STACK end
_G.C_MerchantFrame = { GetItemInfo = function(i)
  local m = G.merchant[i]
  return { price = m.price, stackCount = 1, numAvailable = -1, hasExtendedCost = false }
end }
_G.BuyMerchantItem = function(i, count)
  local m = G.merchant[i]
  assert(G.money >= m.price * count, "bought without money")
  local over = addToBags(m.id, count)
  assert(over == 0, "bought more than fits")
  G.money = G.money - m.price * count
end
-- skicka
_G.HasSendMailItem = function(i) return G.send[i] ~= nil end
_G.GetSendMailItem = function(i) local s = G.send[i]; if s then return "Snowball", G.bags[s.bag][s.slot].id, 1, G.bags[s.bag][s.slot].n end end
_G.ClickSendMailItemButton = function(i)
  if G.cursor and not G.send[i] then
    G.send[i] = G.cursor
    G.bags[G.cursor.bag][G.cursor.slot].locked = true
    G.cursor = nil
  end
end
_G.ClearSendMail = function()
  for _, s in pairs(G.send) do G.bags[s.bag][s.slot].locked = false end
  G.send = {}
end
_G.GetSendMailPrice = function() local n = 0; for _ in pairs(G.send) do n = n + 1 end return 30 * math.max(1, n) end
_G.SetSendMailCOD, _G.SetSendMailMoney = function() end, function() end
_G.SendMail = function(to, subject)
  G.pending = true
  G.queue[#G.queue + 1] = function()
    local items, n = {}, 0
    for _, s in pairs(G.send) do
      local it = G.bags[s.bag][s.slot]
      items[#items + 1] = { id = it.id, n = it.n }
      n = n + it.n
      G.bags[s.bag][s.slot] = nil
    end
    G.money = G.money - 30 * #items
    G.send = {}
    G.inboxes[to] = G.inboxes[to] or {}
    table.insert(G.inboxes[to], { sender = G.me, days = 30, items = items })
    G.sentLetters[#G.sentLetters + 1] = { to = to, n = n, stacks = #items }
    G.pending = false
    mock.fire("MAIL_SEND_SUCCESS")
    mock.fire("BAG_UPDATE_DELAYED")
  end
end
-- lådan
_G.C_Mail = { IsCommandPending = function() return G.pending end }
_G.GetInboxNumItems = function() return #inbox(), #inbox() end
_G.GetInboxHeaderInfo = function(i)
  local m = inbox()[i]
  if not m then return end
  return nil, nil, (m.sender:gsub(" ", "-")), "Snowballs", 0, 0, m.days, #m.items, false, m.returned or false
end
_G.GetInboxItem = function(i, a)
  local m = inbox()[i]
  local it = m and m.items[a]
  if it then return "Snowball", it.id, 1, it.n end
end
_G.InboxItemCanDelete = function(i) return inbox()[i].returned == true end
_G.TakeInboxItem = function(i, a)
  G.pending = true
  G.queue[#G.queue + 1] = function()
    local m = inbox()[i]
    local it = m.items[a]
    assert(addToBags(it.id, it.n) == 0, "took an item without bag space")
    table.remove(m.items, a)
    if #m.items == 0 then table.remove(inbox(), i) end
    G.pending = false
    mock.fire("MAIL_INBOX_UPDATE")
    mock.fire("BAG_UPDATE_DELAYED")
  end
end
_G.ReturnInboxItem = function(i)
  G.pending = true
  G.queue[#G.queue + 1] = function()
    local m = table.remove(inbox(), i)
    G.inboxes[m.sender] = G.inboxes[m.sender] or {}
    table.insert(G.inboxes[m.sender], { sender = G.me, days = 30, items = m.items, returned = true })
    G.pending = false
    mock.fire("MAIL_INBOX_UPDATE")
  end
end

-- Ett steg: servern svarar på det som köats, sedan OnUpdate på alla synliga ramar.
local function tick(times)
  for _ = 1, times or 1 do
    local q = G.queue
    G.queue = {}
    for _, fn in ipairs(q) do fn() end
    mock.advance(0.1)
    for _, f in ipairs(mock.frames) do
      local s = f._scripts.OnUpdate
      if s and f._shown then s(f, 0.1) end
    end
  end
end

local function loadAddon(dir, toc, nsTable, addonName)
  for raw in io.lines(dir .. "/" .. toc) do
    local line = raw:gsub("\r", "")
    if line ~= "" and not line:match("^#") then
      local chunk, err = loadfile(dir .. "/" .. line:gsub("\\", "/"))
      assert(chunk, err)
      chunk(addonName, nsTable)
    end
  end
end

local ns = {}
loadAddon(ADDON_DIR, ADDON_NAME .. ".toc", ns, ADDON_NAME)
mock.fire("ADDON_LOADED", ADDON_NAME)
mock.fire("PLAYER_LOGIN")
mock.fire("PLAYER_ENTERING_WORLD", true, false)
local db, Store = ns.db, ns.Store
local BUYER, BANK = "Bylund Buyer", "Snowballs Bank"

section("Start")
check(db and db.settings.warnDays == 5 and db.settings.popup == true, "db defaults")
check(#ns.failedEvents == 0, "all events registered in the mock")
check(ns.Num(1234567) == "1 234 567" and ns.Num(20) == "20", "Num groups thousands")
check(ns.Duration(4 * DAY + 3 * 3600) == "4 d 3 h" and ns.Duration(600) == "10 min", "Duration")
check(ns.KeyOf("Snowballs-Bank") == BANK and ns.KeyOf("  Snowballs   Bank ") == BANK and ns.KeyOf("Bank") == "Bank" and ns.KeyOf("") == nil, "KeyOf: first name and surname, with a space")
check(ns.PlayerKey() == BUYER, "the player key is the whole name: " .. ns.PlayerKey())
ns.UI:Show()
check(ns.UI.frame and ns.UI.frame:IsShown(), "window opens")
check(ns.UI.frame.buy._enabled == false and ns.UI.frame.send._enabled == false, "buttons off without vendor or mailbox")

section("Buy")
G.merchant = { { id = 159, price = 25 }, { id = SNOW, price = 10 } }
mock.fire("MERCHANT_SHOW")
local plan = ns.Vendor.Plan()
check(plan and plan.index == 2 and plan.units == 480 and plan.cost == 4800, "plan fills 24 slots: 480 for 48s")
tick(3)
check(ns.UI.frame.buy._enabled == true, "buy button on at a snowball vendor")
ns.Vendor.BuyFill()
check(ns.Bags.Count() == 0 and mock.lastPopup ~= nil, "buying asks first")
mock.acceptPopup()
tick(40)
check(ns.Bags.Count() == 480 and G.money == 100000 - 4800, "bags filled, money paid: " .. ns.Bags.Count())
check(ns.Jobs.Running() == nil, "buy job finished")
check(db.spent.bought == 480 and db.spent.cost == 4800 and db.spent.postage == 0, "the purchase is counted: 480 for 48s")
mock.fire("BAG_UPDATE_DELAYED"); tick(5)
check(db.chars[BUYER].bags == 480, "bag count saved")
check(ns.Vendor.Plan() == nil, "nothing more to buy with full bags")
db.settings.keepFree = 0
G.merchant = nil
mock.fire("MERCHANT_CLOSED")

section("Send")
mock.fire("MAIL_SHOW")
ns.Mail.SendAll()
check(ns.Jobs.Running() == nil, "no send without a storage alt")
db.settings.storage = "Snowballs-Bank"
ns.Mail.SendAll()
check(ns.Jobs.Running() == "send", "send job started")
tick(80)
check(ns.Jobs.Running() == nil, "send job finished")
check(#G.sentLetters == 2 and G.sentLetters[1].stacks == 12 and G.sentLetters[1].n == 240, "two letters of 12 stacks")
check(ns.Bags.Count() == 0, "bags empty after sending")
check(G.sentLetters[1].to == BANK, "mailed to the whole name with a space: " .. tostring(G.sentLetters[1].to))
check(db.spent.postage == 720, "postage counted: 2 letters of 12 stacks = 7s 20c, got " .. db.spent.postage)
local bank = db.chars[BANK]
check(bank and #bank.inbox == 2 and bank.inbox[1].pred and bank.inbox[1].n == 240 and bank.inbox[1].from == BUYER, "sent letters predicted in the storage alt's mailbox")
local t = Store.Totals(db, ns.Now(), 30)
check(t.mail == 480 and t.bags == 0 and t.total == 480, "totals after sending")
check(t.next and t.next.state == "stored" and math.abs(t.next.deadline - ns.Now() - 30 * DAY) < 60, "30 days on the clock")
check(#ns.Alerts.List(db, ns.Now()) == 0 and not ns.UI_Alert:IsShown(), "no warning with 30 days left")
mock.fire("MAIL_CLOSED")

section("Warning")
mock.advance(26 * DAY)
tick(2)
local due = ns.Alerts.List(db, ns.Now())
check(#due == 1 and due[1].n == 480 and due[1].mails == 2 and due[1].state == "stored" and not due[1].urgent, "4 days left: due")
check(ns.UI_Alert:IsShown(), "warning window shown by the periodic check")
check(ns.UI_Alert.frame.intro._text:find("480 snowballs go back", 1, true) ~= nil, "warning text: " .. ns.UI_Alert.frame.intro._text)
ns.UI_Alert.frame:Hide()
tick(2)
check(not ns.UI_Alert:IsShown(), "closed = seen, stays closed")
mock.fire("PLAYER_ENTERING_WORLD", true, false)
tick(2)
check(ns.UI_Alert:IsShown(), "a new login shows it again")
ns.UI_Alert:Snooze(30)
tick(2)
check(not ns.UI_Alert:IsShown(), "snoozed")

section("Storage alt: read and return")
G.me = BANK
for _, m in ipairs(G.inboxes[BANK]) do m.days = 4 end
mock.fire("MAIL_SHOW"); mock.fire("MAIL_INBOX_UPDATE"); tick(5)
bank = db.chars[BANK]
check(#bank.inbox == 2 and not bank.inbox[1].pred and not bank.inbox[2].pred, "the real letters replace the predictions")
check(Store.Totals(db, ns.Now(), 30).mail == 480, "still 480 in the mail")
check(ns.Mail.Target() == nil, "the storage alt cannot mail to itself")
ns.Mail.ReturnAll()
mock.acceptPopup()
tick(40)
check(ns.Jobs.Running() == nil and #G.inboxes[BANK] == 0 and #G.inboxes[BUYER] == 2, "both letters returned")
tick(5)
local buyer = db.chars[BUYER]
check(#db.chars[BANK].inbox == 0 and #buyer.inbox == 2 and buyer.inbox[1].ret and buyer.inbox[1].pred, "returned letters predicted at the sender")
due = ns.Alerts.List(db, ns.Now())
check(#due == 1 and due[1].state == "returned" and due[1].holder == BUYER and not due[1].urgent, "returned mail is always due")
mock.fire("MAIL_CLOSED")

section("Sender: renew")
G.me = BUYER
mock.fire("MAIL_SHOW"); mock.fire("MAIL_INBOX_UPDATE"); tick(5)
buyer = db.chars[BUYER]
check(#buyer.inbox == 2 and not buyer.inbox[1].pred and buyer.inbox[1].ret, "returned letters read")
-- bara 20 platser lediga: Renew måste gå i två rundor
for slot = 1, 4 do G.bags[1][slot] = { id = 6948, n = 1 } end
G.sentLetters = {}
ns.Mail.Renew()
for _ = 1, 60 do tick(10) end
check(ns.Jobs.Running() == nil, "renew finished")
local sent = 0
for _, l in ipairs(G.sentLetters) do sent = sent + l.n end
check(sent == 480 and #G.inboxes[BUYER] == 0, "all 480 taken out and mailed again in " .. #G.sentLetters .. " letters")
tick(5)
check(#db.chars[BUYER].inbox == 0, "sender's mailbox empty")
t = Store.Totals(db, ns.Now(), 30)
check(t.mail == 480 and t.next.state == "stored" and t.next.holder == BANK and (t.next.deadline - ns.Now()) > 29 * DAY, "480 stored again with 30 new days")
check(#ns.Alerts.List(db, ns.Now()) == 0, "nothing due after renewing")
mock.fire("MAIL_CLOSED")

section("Store: time runs out")
local d = { chars = {} }
local now = 1000000
Store.AddSent(d, BANK, BUYER, 240, now, 30)
local m = Store.Mails(d, now + 31 * DAY, 30)
check(#m == 1 and m[1].state == "returned" and m[1].holder == BUYER and m[1].deadline == now + 60 * DAY, "an expired letter goes back to the sender with 30 days")
m = Store.Mails(d, now + 61 * DAY, 30)
check(m[1].state == "lost", "after 60 days it is lost")
local dd = Store.Due(d, now + 57 * DAY, 5, 30)
check(#dd == 1 and dd[1].urgent, "returned and 3 days left = urgent")
check(Store.Totals(d, now + 61 * DAY, 30).lost == 240 and Store.Totals(d, now + 61 * DAY, 30).mail == 0, "lost snowballs are not counted")
-- avsändaren läser sin låda efter returen: brevet flyttar från mottagarens lista till avsändarens
Store.SetInbox(d, BUYER, { { n = 240, exp = now + 60 * DAY, from = BANK, ret = true } }, 0, now + 31 * DAY)
m = Store.Mails(d, now + 31 * DAY, 30)
check(#m == 1 and m[1].holder == BUYER and not m[1].pred and #d.chars[BANK].inbox == 0, "the sender's mailbox takes over the letter")
-- nyskickat brev som inte har kommit fram än överlever en läsning av lådan; ett gammalt som saknas tas bort
d = { chars = {} }
Store.AddSent(d, BANK, BUYER, 240, now, 30)
Store.SetInbox(d, BANK, {}, 0, now + 60)
check(#d.chars[BANK].inbox == 1, "a letter still on its way is kept")
Store.SetInbox(d, BANK, {}, 0, now + 2 * 3600)
check(#d.chars[BANK].inbox == 0, "a letter that never arrived is dropped")
Store.AddSent(d, BANK, BUYER, 240, now, 30)
Store.SetInbox(d, BANK, {}, 3, now + 2 * 3600)
check(#d.chars[BANK].inbox == 1, "kept while the mailbox has letters it does not show")
Store.SetInbox(d, BANK, { { n = 240, exp = now + 30 * DAY - 500, from = BUYER } }, 3, now + 2 * 3600)
check(#d.chars[BANK].inbox == 1 and not d.chars[BANK].inbox[1].pred, "a read letter replaces its prediction")

section("Window")
ns.UI:Show(); ns.UI:Refresh()
check(ns.UI.frame.total._text == "480 snowballs", "counter: " .. ns.UI.frame.total._text)
local rows = 0
for _, r in ipairs(ns.UI.frame.list.rows) do if r._shown then rows = rows + 1 end end
check(rows >= 1 and ns.UI.frame.list.rows[1].sub._text:find("In Snowballs Bank's mailbox", 1, true) ~= nil, "list row: " .. ns.UI.frame.list.rows[1].sub._text)
SlashCmdList.SNOWBALLVAULT("alert")
check(ns.UI_Alert:IsShown() and ns.UI_Alert.frame.intro._text:find("Nothing needs attention right now. Next: 480 snowballs", 1, true) ~= nil,
  "/snowball alert with nothing due opens the window: " .. ns.UI_Alert.frame.intro._text)
check(ns.UI_Alert.frame.later._enabled == false, "nothing to snooze")
mock.fire("BAG_UPDATE_DELAYED"); tick(10)
check(ns.UI_Alert:IsShown(), "the empty window stays open when data changes")
local seenBefore = db.seen
ns.UI_Alert.frame:Hide()
check(db.seen == seenBefore, "closing the empty window does not touch what is marked as seen")
local keptInbox = db.chars[BANK].inbox
db.chars[BANK].inbox = {}
ns.Alerts.Popup(true)
check(ns.UI_Alert:IsShown() and ns.UI_Alert.frame.intro._text:find("No snowballs in the mail", 1, true) ~= nil, "empty window with no mail at all")
ns.UI_Alert.frame:Hide()
db.chars[BANK].inbox = keptInbox

section("Warning on top, minimap button")
ns.UI:Show()
ns.Alerts.Popup(true)
check(ns.UI.frame:GetFrameStrata() == "DIALOG" and ns.UI_Alert.frame:GetFrameStrata() == "FULLSCREEN_DIALOG",
  "the warning window is a layer above the main window")
ns.UI_Alert.frame:Hide()
local box = ns.UI.frame.minimapBox
check(box:GetChecked() == true and ns.minimap:IsShown(), "minimap check box on from the start")
mock.click(box)
check(db.minimap.hide == true and not ns.minimap:IsShown() and not ns.minimap.button:IsShown(), "unchecking hides the minimap button")
mock.click(box)
check(db.minimap.hide == false and ns.minimap.button:IsShown(), "checking shows it again")
SlashCmdList.SNOWBALLVAULT("minimap"); tick(3)
check(db.minimap.hide == true and box:GetChecked() == false, "/snowball minimap unchecks the box")
mock.click(ns.minimap.button, "RightButton")
SlashCmdList.SNOWBALLVAULT("minimap"); tick(3)
check(db.minimap.hide == false and box:GetChecked() == true, "and checks it again")

section("Value")
local V = ns.Value
local each, source = V.Each()
check(each and source == "vendor", "without Auctionator: the vendor price")
local ahPrice = 250
_G.Auctionator = { API = { v1 = {
  GetAuctionPriceByItemID = function(caller, id) assert(caller == ADDON_NAME); return id == SNOW and ahPrice or nil end,
  GetAuctionAgeByItemID = function() return 0 end,
} } }
V.Clear()
each, source = V.Each()
check(each == 250 and source == "ah", "Auctionator's price is used")
check(V.Of(480) == 120000 and V.Text(480) == "12g 00s 00c", "480 snowballs are worth 12g")
check(V.SourceText() == "2s 50c each, seen today", "source text: " .. V.SourceText())
ns.UI:Refresh()
check(ns.UI.frame.worth._text:find("12g 00s 00c", 1, true) ~= nil, "worth in the window: " .. ns.UI.frame.worth._text)
check(ns.UI.frame.list.rows[1].title._text:find("12g00s", 1, true) ~= nil, "worth on the list row")
-- vad det har kostat: 48s köp + porto för 2 + 3 brev (24 + 24 stackar à 30c)
check(db.spent.postage == 1440, "postage after renewing: " .. db.spent.postage)
local roi = V.Roi(db.spent, 480)
check(roi.spent == 6240 and roi.value == 120000 and roi.profit == 113760 and math.floor(roi.pct) == 1823, "return: value minus purchases and postage")
check(ns.UI.frame.cost._text:find("Bought: 480 for 48s 00c   Postage: 14s 40c", 1, true) ~= nil
  and ns.UI.frame.cost._text:find("Return: +11g 37s 60c (+1823%)", 1, true) ~= nil, "cost line: " .. ns.UI.frame.cost._text)
check(V.Roi({ bought = 0, cost = 0, postage = 0 }, 480).pct == nil, "no percentage when nothing was paid")
-- historiken: en punkt per ändring, högst en i timmen, minst en var sjätte timme
local h = {}
check(V.AddPoint(h, 1000, 480, 250) and #h == 1, "first point")
check(not V.AddPoint(h, 2000, 480, 250) and #h == 1, "no change = no point")
check(V.AddPoint(h, 2000, 960, 250) and #h == 1 and h[1][2] == 960, "a change within the hour overwrites")
check(V.AddPoint(h, 1000 + 2 * 3600, 960, 300) and #h == 2, "a new price later = a new point")
check(V.AddPoint(h, 1000 + 9 * 3600, 960, 300) and #h == 3, "at least one point every six hours")
local pts = V.Points({ { 100, 10, 5 }, { 200, 20, 5 }, { 300, 20, 6 } }, 150, 400, 130)
check(#pts == 4 and pts[1][1] == 150 and pts[1][2] == 50 and pts[2][2] == 100 and pts[4][1] == 400 and pts[4][2] == 130,
  "points: the value at the start, the history, and now")
-- addonens egen historik och grafen
db.history = {}
V.Record()
check(#db.history == 1 and db.history[1][2] == 480 and db.history[1][3] == 250, "the value is recorded")
mock.advance(3 * DAY)
ahPrice = 400
mock.fire("AUCTION_HOUSE_CLOSED")
tick(30)
check(#db.history == 2 and db.history[2][3] == 400, "a new price after an auction house visit is recorded")
local M_click = mock.click
M_click(ns.UI.frame.tabValue)
check(ns.UI.frame.chart._shown and not ns.UI.frame.list._shown, "the graph replaces the list")
ns.UI.frame.chart.plot._w, ns.UI.frame.chart.plot._h = 500, 200
ns.UI:Refresh()
check(ns.UI.frame.chart.drawn ~= nil and ns.UI.frame.chart.used.line >= 1, "the graph is drawn")
check(ns.UI.frame.chartTitle._text:find("19g 20s 00c", 1, true) ~= nil and ns.UI.frame.chartTitle._text:find("+", 1, true) ~= nil,
  "graph title: " .. ns.UI.frame.chartTitle._text)
M_click(ns.UI.frame.tabWhere)
check(ns.UI.frame.list._shown and not ns.UI.frame.chart._shown, "back to the list")

io.write(("\n%d passed, %d failed\n"):format(passed, failed))
return failed == 0
