local ADDON, ns = ...
-- Vendor: fyller väskorna med snöbollar hos den öppna vendorn. BuyMerchantItem(index, antal föremål) i bitar om
-- högst GetMerchantItemMaxStack, en bit per steg så servern hinner med.
local W, Jobs, Bags = ns.W, ns.Jobs, ns.Bags
local Vendor = {}
ns.Vendor = Vendor

local open = false
ns:On("MERCHANT_SHOW", function() open = true; ns:Fire("DataChanged") end)
ns:On("MERCHANT_UPDATE", function() ns:Fire("DataChanged") end)
ns:On("MERCHANT_CLOSED", function() open = false; ns:Fire("DataChanged") end)
function Vendor.IsOpen() return open end

-- index, pris per köp, antal per köp, lager (-1 = obegränsat) för snöbollen hos den öppna vendorn.
function Vendor.Find()
  if not open then return nil end
  for i = 1, GetMerchantNumItems() or 0 do
    if GetMerchantItemID(i) == ns.ITEM then
      local info = C_MerchantFrame and C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(i)
      if info and not info.hasExtendedCost then
        return i, tonumber(info.price) or 0, math.max(1, tonumber(info.stackCount) or 1), tonumber(info.numAvailable) or -1
      end
    end
  end
  return nil
end

-- Varje köp av snöbollar räknas, även dem du gör för hand hos vendorn: antal och vad de kostade (db.spent).
hooksecurefunc("BuyMerchantItem", function(index, quantity)
  if not ns.db or GetMerchantItemID(index) ~= ns.ITEM then return end
  local info = C_MerchantFrame and C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(index)
  if not info or info.hasExtendedCost then return end
  local bundle = math.max(1, tonumber(info.stackCount) or 1)
  local units = tonumber(quantity) or bundle
  local spent = ns.db.spent
  spent.bought = spent.bought + units
  spent.cost = spent.cost + units / bundle * (tonumber(info.price) or 0)
  ns:Fire("DataChanged")
end)

-- Planen för att fylla väskorna: { index, units, cost, price, bundle } eller nil och en förklaring.
function Vendor.Plan()
  local index, price, bundle, avail = Vendor.Find()
  if not index then return nil, open and "This vendor does not sell snowballs." or "Open a vendor that sells snowballs." end
  local room = Bags.Room(ns.db.settings.keepFree)
  local units = math.floor(room / bundle) * bundle
  if avail >= 0 then units = math.min(units, avail * bundle) end
  if price > 0 then units = math.min(units, math.floor((GetMoney() or 0) / price) * bundle) end
  if units <= 0 then
    if room < bundle then return nil, "Your bags are full." end
    return nil, "Not enough money."
  end
  return { index = index, units = units, cost = units / bundle * price, price = price, bundle = bundle }
end

local function run(plan)
  local most = tonumber(GetMerchantItemMaxStack(plan.index)) or 0
  if most <= 0 then most = Bags.StackSize() or plan.bundle end
  most = math.max(plan.bundle, math.floor(most / plan.bundle) * plan.bundle)
  local left, bought = plan.units, 0
  Jobs.Start("buy", function(job)
    if left <= 0 then
      job:Finish(("Bought %s snowballs for %s."):format(ns.Num(bought), W.FormatMoney(bought / plan.bundle * plan.price)))
      return
    end
    -- vendorlistan kan ha ändrats: köp bara om raden fortfarande är snöbollen
    if GetMerchantItemID(plan.index) ~= ns.ITEM then job:Fail("Stopped: the vendor's list changed.") return end
    local count = math.min(left, most)
    BuyMerchantItem(plan.index, count)
    left, bought = left - count, bought + count
    Jobs.SetStatus(("Buying... %s of %s"):format(ns.Num(bought), ns.Num(plan.units)))
  end, { needs = "merchant" })
end

-- Från ett knappklick: frågar först, eftersom det kostar pengar.
function Vendor.BuyFill()
  if Jobs.Running() then return end
  local plan, why = Vendor.Plan()
  if not plan then Jobs.SetStatus(why); ns.Print(why) return end
  W.Confirm(("Buy %s snowballs for %s?"):format(ns.Num(plan.units), W.FormatMoney(plan.cost)), function()
    if Jobs.Running() then return end
    local now, why2 = Vendor.Plan()   -- väskor och pengar kan ha ändrats medan frågan stod kvar
    if not now then Jobs.SetStatus(why2); ns.Print(why2) return end
    run(now)
  end)
end
