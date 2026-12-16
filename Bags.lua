local ADDON, ns = ...
-- Bags: snöbollarna i väskorna och hur många till som får plats (bara vanliga väskor, inte yrkesväskor).
local Bags = {}
ns.Bags = Bags

local function lastBag() return tonumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or tonumber(NUM_BAG_SLOTS) or 4 end

function Bags.StackSize()
  local n
  if C_Item and C_Item.GetItemMaxStackSizeByID then
    local ok, v = pcall(C_Item.GetItemMaxStackSizeByID, ns.ITEM)
    if ok then n = tonumber(v) end
  end
  if not n and GetItemInfo then n = tonumber((select(8, GetItemInfo(ns.ITEM)))) end
  return (n and n > 0) and n or nil
end

-- Platserna med snöbollar: { { bag, slot, count, locked } }.
function Bags.Slots()
  local out = {}
  for bag = 0, lastBag() do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == ns.ITEM then
        out[#out + 1] = { bag = bag, slot = slot, count = info.stackCount or 1, locked = info.isLocked and true or false }
      end
    end
  end
  return out
end

function Bags.Count()
  local n = 0
  for _, s in ipairs(Bags.Slots()) do n = n + s.count end
  return n
end

-- Tomma platser i vanliga väskor.
function Bags.FreeSlots()
  local free = 0
  for bag = 0, lastBag() do
    local n, family = C_Container.GetContainerNumFreeSlots(bag)
    if (family or 0) == 0 then free = free + (n or 0) end
  end
  return free
end

-- Hur många snöbollar till som får plats, med keepFree platser lämnade tomma.
function Bags.Room(keepFree)
  local stack = Bags.StackSize() or 20
  local room = math.max(0, Bags.FreeSlots() - (keepFree or 0)) * stack
  for _, s in ipairs(Bags.Slots()) do room = room + math.max(0, stack - s.count) end
  return room, stack
end

local function save()
  if ns.Store.SetBags(ns.db, ns.PlayerKey(), Bags.Count(), ns.Now()) then ns:Fire("DataChanged") end
end
ns:On("Login", save)
ns:On("BAG_UPDATE_DELAYED", function() ns.Debounce("Bags", 0.2, save) end)
