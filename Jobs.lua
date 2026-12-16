local ADDON, ns = ...
-- Jobs: ett jobb åt gången (köp, skicka, ta ut, returnera). Ett jobb är en stegfunktion som körs var TICK sekund
-- tills den anropar job:Finish(text). job.wait = tidpunkt att vänta till. Stop avbryter (knappen Stop, eller att
-- brevlådan/vendorn stängs).
local Jobs = {}
ns.Jobs = Jobs

local TICK = 0.1
local current, status = nil, ""
local frame = CreateFrame("Frame")
frame:Hide()

function Jobs.Running() return current and current.name or nil end
function Jobs.Status() return status end
function Jobs.SetStatus(text)
  status = text or ""
  ns:Fire("JobChanged")
end

local function finish(job, text, failed)
  if current ~= job then return end
  current = nil
  frame:Hide()
  if job.cleanup then pcall(job.cleanup, job) end
  Jobs.SetStatus(text)
  if text and text ~= "" then ns.Print(text) end
  if job.onDone and not failed then job.onDone(job) end
end

-- step(job) körs tills jobbet är klart. opts.cleanup(job) körs alltid efteråt, opts.onDone(job) bara om det gick bra.
function Jobs.Start(name, step, opts)
  if current then return nil end
  opts = opts or {}
  local job = { name = name, step = step, wait = 0, cleanup = opts.cleanup, onDone = opts.onDone, needs = opts.needs }
  function job:Finish(text) finish(self, text, false) end
  function job:Fail(text) finish(self, text, true) end
  current = job
  frame.elapsed = TICK
  frame:Show()
  ns:Fire("JobChanged")
  return job
end

function Jobs.Stop(text)
  if current then current:Fail(text or "Stopped.") end
end

frame:SetScript("OnUpdate", function(self, elapsed)
  self.elapsed = (self.elapsed or 0) + elapsed
  if self.elapsed < TICK then return end
  self.elapsed = 0
  local job = current
  if not job then self:Hide() return end
  if GetTime() < job.wait then return end
  local ok, err = pcall(job.step, job)
  if not ok and current == job then job:Fail("Stopped on an error: " .. tostring(err)) end
end)

-- needs = "mail" eller "merchant": jobbet avbryts när det fönstret stängs.
ns:On("MAIL_CLOSED", function() if current and current.needs == "mail" then Jobs.Stop("Stopped: the mailbox was closed.") end end)
ns:On("MERCHANT_CLOSED", function() if current and current.needs == "merchant" then Jobs.Stop("Stopped: the vendor was closed.") end end)
ns:On("MAIL_SEND_SUCCESS", function() if current then current.sendOk = true end end)
ns:On("MAIL_FAILED", function() if current and current.needs == "mail" then current.mailFailed = true end end)
