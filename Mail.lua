local ADDON, ns = ...
-- Mail: läser lådan, skickar alla snöbollar till lagringsalten, tar ut dem ur breven, returnerar brev och
-- "Renew" (ta ut + skicka igen tills lådan är tom). Allt går som jobb (Jobs.lua): ett kommando i taget, och nästa
-- först när servern har svarat (C_Mail.IsCommandPending).
--   Skicka: plocka upp en stack, ClickSendMailItemButton(plats), vänta tills den sitter, högst ATTACHMENTS_MAX_SEND
--   per brev, SendMail, vänta på MAIL_SEND_SUCCESS, nästa brev.
-- Varje skickat brev med snöbollar (även ett du skickar för hand) läggs som förutsägelse i mottagarens låda (Store).
local W, Jobs, Bags, Store = ns.W, ns.Jobs, ns.Bags, ns.Store
local Mail = {}
ns.Mail = Mail

local MAX_SEND = tonumber(ATTACHMENTS_MAX_SEND) or 12
local MAX_RECV = tonumber(ATTACHMENTS_MAX_RECEIVE) or 16
local STALL = 40          -- så många försök utan att något händer innan ett jobb ger upp

local open = false
function Mail.IsOpen() return open end

local function busy() return C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending() or false end

-- ---------------------------------------------------------------- läsa lådan
-- Breven med snöbollar: { index, n, exp, from, ret, cod, canReturn }, och antalet brev som lådan inte visar.
function Mail.Read()
  local now = ns.Now()
  local shown, total = GetInboxNumItems()
  shown = tonumber(shown) or 0
  local mails = {}
  for i = 1, shown do
    local _, _, sender, _, _, cod, daysLeft, itemCount, _, wasReturned = GetInboxHeaderInfo(i)
    if (tonumber(itemCount) or 0) > 0 then
      local n = 0
      for a = 1, MAX_RECV do
        local _, id, _, count = GetInboxItem(i, a)
        if id == ns.ITEM then n = n + (tonumber(count) or 0) end
      end
      if n > 0 then
        local ret = wasReturned and true or false
        local canReturn = not ret and type(sender) == "string" and sender ~= ""
        if canReturn and InboxItemCanDelete then canReturn = not InboxItemCanDelete(i) end
        mails[#mails + 1] = { index = i, n = n, exp = math.floor(now + (tonumber(daysLeft) or 0) * 86400),
          from = type(sender) == "string" and ns.KeyOf(sender) or nil, ret = ret, cod = tonumber(cod) or 0, canReturn = canReturn }
      end
    end
  end
  return mails, math.max(0, (tonumber(total) or shown) - shown)
end

-- Summor för knapparna: snöbollar som går att ta ut, och brev som går att returnera.
function Mail.InboxSummary()
  if not open then return 0, 0 end
  local n, returnable = 0, 0
  for _, m in ipairs((Mail.Read())) do
    if m.cod == 0 then
      n = n + m.n
      if m.canReturn then returnable = returnable + 1 end
    end
  end
  return n, returnable
end

function Mail.Scan()
  if not open then return end
  local mails, hidden = Mail.Read()
  local mine = {}
  for _, m in ipairs(mails) do
    if m.cod == 0 then mine[#mine + 1] = m end   -- postförskott är inte mitt förrän det är betalt
  end
  Store.SetInbox(ns.db, ns.PlayerKey(), mine, hidden, ns.Now())
  ns:Fire("DataChanged")
end

ns:On("MAIL_SHOW", function() open = true; ns:Fire("DataChanged") end)
ns:On("MAIL_CLOSED", function() open = false; ns:Fire("DataChanged") end)
ns:On("MAIL_INBOX_UPDATE", function() if open then ns.Debounce("Inbox", 0.3, Mail.Scan) end end)

-- ---------------------------------------------------------------- spåra skickade brev
local function attached()
  local n = 0
  for i = 1, MAX_SEND do
    if HasSendMailItem(i) then
      local _, id, _, count = GetSendMailItem(i)
      if id == ns.ITEM then n = n + (tonumber(count) or 0) end
    end
  end
  return n
end
local function attachedAny()
  for i = 1, MAX_SEND do if HasSendMailItem(i) then return true end end
  return false
end

local pendingSend, lastAttached, lastPrice = nil, 0, 0
local function postage() return GetSendMailPrice and tonumber(GetSendMailPrice()) or 0 end
ns:On("MAIL_SEND_INFO_UPDATE", function() lastAttached, lastPrice = attached(), postage() end)
-- Brev som skickas för hand (eller av en annan addon): räkna snöbollarna som sitter på brevet.
hooksecurefunc("SendMail", function(to)
  if pendingSend and pendingSend.own then return end
  local n = math.max(attached(), lastAttached)
  pendingSend = (n > 0 and type(to) == "string") and { to = to, n = n, price = lastPrice } or nil
end)
ns:On("MAIL_SEND_SUCCESS", function()
  local p = pendingSend
  pendingSend, lastAttached, lastPrice = nil, 0, 0
  if not p then return end
  ns.db.spent.postage = ns.db.spent.postage + (p.price or 0)   -- portot är en del av vad lagret har kostat
  local to, me = ns.KeyOf(p.to), ns.PlayerKey()
  if to and not ns.SameChar(to, me) then
    Store.AddSent(ns.db, to, me, p.n, ns.Now(), ns.MAIL_DAYS)
    ns:Fire("DataChanged")
  end
end)
ns:On("MAIL_FAILED", function() pendingSend = nil end)

-- ---------------------------------------------------------------- skicka allt
-- Mottagaren och varför det inte går att skicka (nil = det går).
function Mail.Target()
  local to = ns.KeyOf(ns.db.settings.storage)
  if not to then return nil, "Set a storage alt first." end
  if ns.SameChar(to, ns.PlayerKey()) then return nil, "This character is the storage alt." end
  return Store.FindKey(ns.db, to)   -- en känd karaktär: namnet som spelet skriver det
end

function Mail.SendAll(onDone)
  if Jobs.Running() then return end
  local function refuse(text) Jobs.SetStatus(text); ns.Print(text) end
  if not open then return refuse("Open a mailbox first.") end
  local to, why = Mail.Target()
  if not to then return refuse(why) end
  if attachedAny() then return refuse("Empty the attachments on the Send Mail tab first.") end
  if Bags.Count() == 0 then return refuse("No snowballs in your bags.") end

  local state, queue, slot, deadline, batch, lockWait = "plan", nil, 0, 0, 0, 0
  local sent, letters = 0, 0
  local job = Jobs.Start("send", function(job)
    if job.mailFailed then job:Fail(("The mail failed after %s snowballs in %d letters. Is the name %s right?"):format(ns.Num(sent), letters, to)) return end
    if state == "plan" then
      if busy() then return end
      queue = {}
      local slots = Bags.Slots()
      for _, s in ipairs(slots) do
        if not s.locked and #queue < MAX_SEND then queue[#queue + 1] = s end
      end
      if #queue == 0 then
        -- stackar som just har skickats kan vara låsta en kort stund
        if #slots > 0 and lockWait < 30 then lockWait = lockWait + 1 return end
        job.result = sent
        job:Finish(("Sent %s snowballs to %s in %d %s."):format(ns.Num(sent), to, letters, letters == 1 and "letter" or "letters"))
        return
      end
      lockWait, slot, state = 0, 0, "attach"
    elseif state == "attach" then
      if slot > 0 and not HasSendMailItem(slot) then
        if GetTime() > deadline then job:Fail("Stopped: could not attach the snowballs to the letter.") end
        return
      end
      if slot >= #queue then state = "send" return end
      slot = slot + 1
      local s = queue[slot]
      local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
      if not (info and info.itemID == ns.ITEM and not info.isLocked) then job:Fail("Stopped: your bags changed while attaching.") return end
      ClearCursor()
      C_Container.PickupContainerItem(s.bag, s.slot)
      ClickSendMailItemButton(slot)
      if GetCursorInfo() then
        ClearCursor()
        job:Fail("Stopped: could not attach the snowballs to the letter.")
        return
      end
      deadline = GetTime() + 4
    elseif state == "send" then
      batch = attached()
      local price = postage()
      if price > (GetMoney() or 0) then job:Fail(("Stopped: not enough money for the postage (%s)."):format(W.FormatMoney(price))) return end
      if SetSendMailCOD then SetSendMailCOD(0) end
      if SetSendMailMoney then SetSendMailMoney(0) end
      job.sendOk = nil
      pendingSend = { to = to, n = batch, own = true, price = price }
      SendMail(to, ("Snowballs x%d"):format(batch), "")
      state, deadline = "sent", GetTime() + 20
    elseif state == "sent" then
      if job.sendOk then
        sent, letters = sent + batch, letters + 1
        Jobs.SetStatus(("Mailing to %s... %s snowballs in %d letters"):format(to, ns.Num(sent), letters))
        state, job.wait = "plan", GetTime() + 0.3
      elseif GetTime() > deadline then
        job:Fail("Stopped: the mail server did not answer.")
      end
    end
  end, { needs = "mail", onDone = onDone, cleanup = function()
    -- avbrutet mitt i ett brev: lägg tillbaka det som sitter på
    if state == "attach" or state == "send" then
      ClearCursor()
      if ClearSendMail and open then ClearSendMail() end
    end
    if state ~= "sent" then pendingSend = nil end
  end })
  if job then Jobs.SetStatus(("Mailing to %s..."):format(to)) end
end

-- ---------------------------------------------------------------- ta ut ur breven
function Mail.TakeAll(onDone)
  if Jobs.Running() then return end
  if not open then Jobs.SetStatus("Open a mailbox first."); ns.Print("Open a mailbox first.") return end
  local start, lastLeft, stall = nil, nil, 0
  Jobs.Start("take", function(job)
    if job.mailFailed then job.mailFailed = nil; stall = stall + 10 end
    if busy() then return end
    local left, first = 0, nil
    for _, m in ipairs((Mail.Read())) do
      if m.cod == 0 then
        left = left + m.n
        first = first or m
      end
    end
    start = start or left
    job.result = start - left
    if not first then
      job:Finish(("Took %s snowballs out of the mail."):format(ns.Num(start)))
      return
    end
    if Bags.FreeSlots() <= (ns.db.settings.keepFree or 0) then
      job:Finish(("Took %s snowballs; your bags are full and %s are still in the mail."):format(ns.Num(start - left), ns.Num(left)))
      return
    end
    if left == lastLeft then
      stall = stall + 1
      if stall > STALL then job:Fail("Stopped: the mailbox is not answering.") return end
    else
      stall, lastLeft = 0, left
    end
    for a = 1, MAX_RECV do
      local _, id = GetInboxItem(first.index, a)
      if id == ns.ITEM then
        TakeInboxItem(first.index, a)
        break
      end
    end
    Jobs.SetStatus(("Taking from the mail... %s left"):format(ns.Num(left)))
    job.wait = GetTime() + 0.15
  end, { needs = "mail", onDone = onDone })
end

-- ---------------------------------------------------------------- returnera (på lagringsalten)
-- Skickar tillbaka alla brev med snöbollar till avsändaren. Där ligger de sedan som returnerade brev.
function Mail.ReturnAll()
  if Jobs.Running() then return end
  if not open or not ReturnInboxItem then return end
  local _, returnable = Mail.InboxSummary()
  if returnable == 0 then ns.Print("No letters with snowballs to return.") return end
  W.Confirm(("Return %d letters with snowballs to their sender? The sender then has %d days to take them out and mail them again."):format(returnable, ns.MAIL_DAYS), function()
    if Jobs.Running() or not open then return end
    local lastCount, last, stall, done = nil, nil, 0, 0
    Jobs.Start("return", function(job)
      if job.mailFailed then job.mailFailed = nil; stall = stall + 10 end
      if busy() then return end
      local list = {}
      for _, m in ipairs((Mail.Read())) do
        if m.cod == 0 and m.canReturn then list[#list + 1] = m end
      end
      if lastCount and #list < lastCount and last then
        -- det förra brevet är på väg: förutsägelse i avsändarens låda
        Store.AddSent(ns.db, last.from, ns.PlayerKey(), last.n, ns.Now(), ns.MAIL_DAYS, true)
        done, last, stall = done + 1, nil, 0
      elseif lastCount then
        stall = stall + 1
        if stall > STALL then job:Fail("Stopped: the mailbox is not answering.") return end
      end
      lastCount = #list
      if #list == 0 then
        job:Finish(("Returned %d letters."):format(done))
        return
      end
      if not last then
        last = list[1]
        ReturnInboxItem(last.index)
        Jobs.SetStatus(("Returning letters... %d left"):format(#list))
        job.wait = GetTime() + 0.2
      end
    end, { needs = "mail", cleanup = function() ns.Debounce("Inbox", 0.3, Mail.Scan) end })
  end)
end

-- ---------------------------------------------------------------- förnya: ta ut och skicka igen tills lådan är tom
function Mail.Renew()
  if Jobs.Running() then return end
  local function refuse(text) Jobs.SetStatus(text); ns.Print(text) end
  if not open then return refuse("Open a mailbox first.") end
  local to, why = Mail.Target()
  if not to then return refuse(why) end
  local rounds, total = 0, 0
  local function round()
    if not open or Jobs.Running() then return end
    rounds = rounds + 1
    Mail.TakeAll(function(take)
      -- väskorna uppdateras strax efter det sista brevet
      C_Timer.After(0.8, function()
        if not open or Jobs.Running() then return end
        if Bags.Count() == 0 then
          ns.Print(("Renewed %s snowballs."):format(ns.Num(total)))
          return
        end
        Mail.SendAll(function(send)
          total = total + (send.result or 0)
          local moved = (take.result or 0) + (send.result or 0)
          C_Timer.After(0.8, function()
            if not open then return end
            local left = Mail.InboxSummary()
            if left > 0 and moved > 0 and rounds < 100 then
              round()
            else
              ns.Print(("Renewed %s snowballs: they have %d new days at %s."):format(ns.Num(total), ns.MAIL_DAYS, to))
            end
          end)
        end)
      end)
    end)
  end
  round()
end
