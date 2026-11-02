local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

Enum = { BagIndex={ ReagentBag=5, Backpack=0, Bag_1=1, Bag_2=2, Bag_3=3, Bag_4=4 } }
Constants = { InventoryConstants={ NumCharacterBankSlots=1, NumAccountBankSlots=1 } }
local slots = {
  [0] = {
    [1] = { itemID=100, stackCount=3, isLocked=false },
    [3] = { itemID=100, stackCount=7, isLocked=true },
  },
  [1] = { [1]={ itemID=200, stackCount=2, isLocked=false } },
}
C_Container = {
  GetContainerNumSlots=function(bag) return bag == 0 and 3 or 2 end,
  GetContainerItemInfo=function(bag, slot)
    if bag == 1 and slot == 2 then error("protected slot") end
    return slots[bag] and slots[bag][slot] or nil
  end,
  GetContainerNumFreeSlots=function() return 0, 0 end,
}

local core = { Restocking={} }
function core.SafeCall(callback, ...) if type(callback)~="function" then return false end return pcall(callback, ...) end
function core.SafeCallValues(callback, ...)
  local succeeded, a, b, c, d, e, f, g, h = core.SafeCall(callback, ...)
  if succeeded then return a, b, c, d, e, f, g, h end
end
function core.SafeField(value,key) if type(value)~="table" then return false end return pcall(function() return value[key] end) end
function core.SafeMethod(value,method,...) if type(value)~="table" or type(value[method])~="function" then return false end return pcall(value[method],value,...) end
assert(loadfile("WhatevrRestocking_model.lua"))("WhatevrOCD", core)
local restocking = core.Restocking
local snapshot = restocking:BuildInventorySnapshot({ 0, 1 })

Check(restocking:GetSnapshotCount(snapshot, 100) == 10 and restocking:GetSnapshotCount(snapshot, 200) == 2,
  "an inventory snapshot must aggregate item counts in one pass")
local bag, slot, source = restocking:FindSnapshotSource(snapshot, 100)
Check(bag == 0 and slot == 1 and source.count == 3, "deposit source order must remain bag-and-slot based")
local sources = restocking:GetSnapshotSources(snapshot, 100)
Check(sources[1].count == 7 and sources[2].count == 3, "withdrawal sources must remain largest-first")
local reserved = {}
local emptyBag, emptySlot = restocking:FindSnapshotEmptyDestination(300, snapshot, reserved)
Check(emptyBag == 0 and emptySlot == 2, "snapshot destination selection must find a real empty slot")
Check(snapshot.slots[1][2].unreadable == true, "an unreadable slot must never be treated as empty")

print("WhatevrRestockingSnapshot tests passed")
