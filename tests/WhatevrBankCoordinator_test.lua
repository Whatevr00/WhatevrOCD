local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

local timers, errors, batches = {}, {}, {}
C_Timer = { After=function(_, callback) timers[#timers + 1] = callback end }
geterrorhandler = function() return function(message) errors[#errors + 1] = message end end
InCombatLockdown = function() return false end
GetCursorInfo = function() return nil end
ClearCursor = function() end

local bagItem = { itemID=100, stackCount=5, isLocked=false }
C_Container = {
  GetContainerItemInfo=function() return bagItem and { itemID=bagItem.itemID, stackCount=bagItem.stackCount, isLocked=bagItem.isLocked } end,
  UseContainerItem=function() bagItem.stackCount = bagItem.stackCount - 1 end,
  SplitContainerItem=function() end,
  PickupContainerItem=function() end,
}
local eventFrame = { events={} }
function eventFrame:RegisterEvent(event) self.events[event] = true end
function eventFrame:UnregisterAllEvents() for key in pairs(self.events) do self.events[key] = nil end end
function eventFrame:SetScript(_, callback) self.callback = callback end
CreateFrame = function() return eventFrame end

local reconcileFails = false
local core = {
  ItemOwnership={ Reconcile=function() if reconcileFails then error("reconcile") end return 0 end },
  BeginInventoryBatch=function(_, owner) batches[#batches + 1] = "begin:" .. owner end,
  EndInventoryBatch=function(_, owner) batches[#batches + 1] = "end:" .. owner end,
  Print=function() end,
}
function core:RunProtected(_, _, callback) return pcall(callback) end
function core.SafeCall(callback, ...) if type(callback)~="function" then return false end return pcall(callback, ...) end
function core.SafeField(value,key) if type(value)~="table" then return false end return pcall(function() return value[key] end) end
local deferred = {}
function core:Defer(key, delay, callback, owner)
  local current = deferred[key]
  if current then current.callback, current.owner = callback, owner; return true end
  current = { callback=callback, owner=owner }
  deferred[key] = current
  C_Timer.After(delay, function()
    if deferred[key] ~= current then return end
    deferred[key] = nil
    current.callback()
  end)
  return true
end
function core:CancelDeferred(key)
  if not deferred[key] then return false end
  deferred[key] = nil
  return true
end
function core:CancelDeferredOwner(owner)
  local count = 0
  for key, value in pairs(deferred) do
    if value.owner == owner then deferred[key] = nil; count = count + 1 end
  end
  return count
end
assert(loadfile("WhatevrBankCoordinator.lua"))("WhatevrOCD", core)
local coordinator = core.BankCoordinator

local order = {}
local normalFinalizers, normalReason = 0
coordinator:RegisterPhase("late", 20, function() order[#order + 1] = "late"; error("phase failure") end)
coordinator:RegisterPhase("early", 10, function(_, done) order[#order + 1] = "early"; done() end,
  function(_, reason) normalFinalizers = normalFinalizers + 1; normalReason = reason end)
coordinator:SetPhaseEnabled("late", true); coordinator:SetPhaseEnabled("early", true)
eventFrame.callback(eventFrame, "BANKFRAME_OPENED")
table.remove(timers, 1)()
Check(table.concat(order, ",") == "early,late", "bank phases must run in priority order even when a phase fails")
Check(table.concat(batches, ",") == "begin:bankCoordinator,end:bankCoordinator" and #errors == 1, "phase failure must end the inventory batch and report once")
Check(normalFinalizers == 1 and normalReason == "complete", "normal bank completion must finalize each phase exactly once")

coordinator:SetPhaseEnabled("late", false); coordinator:SetPhaseEnabled("early", false)
local serial
local cancelledFinalizers, cancelledReason = 0
coordinator:RegisterPhase("transfer", 5, function(value) serial = value end,
  function(_, reason) cancelledFinalizers = cancelledFinalizers + 1; cancelledReason = reason end)
coordinator:SetPhaseEnabled("transfer", true)
eventFrame.callback(eventFrame, "BANKFRAME_OPENED")
table.remove(timers, 1)()
local result
coordinator:ExecuteTransfer({ sourceBag=0, sourceSlot=0, itemID=100 }, function(ok, reason) result = reason end, serial)
Check(result == "invalid", "invalid transfer actions must fail without touching bags")

bagItem = { itemID=100, stackCount=5, isLocked=true }
result = nil
coordinator:ExecuteTransfer({ sourceBag=0, sourceSlot=1, itemID=100, amount=1 }, function(ok, reason) result = ok and "success" or reason end, serial)
Check(#timers == 1, "locked items must wait without starting a second transfer")
bagItem.isLocked = false
table.remove(timers, 1)()
Check(result == "success" and bagItem.stackCount == 4, "an unlocked item must resume and confirm its transfer")

result = nil
C_Container.UseContainerItem = function() end
coordinator:ExecuteTransfer({ sourceBag=0, sourceSlot=1, itemID=100, amount=1 }, function(ok, reason) result = ok and "success" or reason end, serial)
Check(#timers == 1, "an unconfirmed transfer must schedule a timeout")
coordinator:CancelCycle()
coordinator:CancelCycle()
table.remove(timers, 1)()
Check(result == nil, "callbacks from a cancelled bank cycle must be ignored")
Check(cancelledFinalizers == 1 and cancelledReason == "cancelled", "cycle cancellation must finalize exactly once")
coordinator:StartCycle()
local readableContainerInfo = C_Container.GetContainerItemInfo
C_Container.GetContainerItemInfo = function() error("protected inventory") end
result = nil
coordinator:ExecuteTransfer({ sourceBag=0, sourceSlot=1, itemID=100, amount=1 }, function(ok, reason) result = ok and "success" or reason end, serial)
Check(result == "unreadable", "protected source inventory must fail closed without throwing")
C_Container.GetContainerItemInfo = readableContainerInfo
coordinator:CancelCycle()
reconcileFails = true
coordinator:StartCycle()
Check(#errors == 2 and batches[#batches] == "end:bankCoordinator", "ownership failure must abort before opening another batch")

local function Event(event)
  if eventFrame.events[event] then eventFrame.callback(eventFrame, event) end
end

local function FlushTimers()
  while #timers > 0 do table.remove(timers, 1)() end
end

local stackMove = { mode="placed", sourceBag=0, sourceSlot=1, destinationBag=1, destinationSlot=1, itemID=100, amount=1 }
local cursorID, sourceCount, destinationCount, placements, clears, completions, combat
GetCursorInfo = function() if cursorID then return "item", cursorID end end
InCombatLockdown = function() return combat == true end
C_Container.GetContainerItemInfo = function(bag)
  local count = bag == 0 and sourceCount or destinationCount
  if count > 0 then return { itemID=100, stackCount=count, isLocked=false } end
end
ClearCursor = function()
  clears = clears + 1
  cursorID, sourceCount = nil, 5
  Event("CURSOR_CHANGED")
  Event("BAG_UPDATE_DELAYED")
end

local function BeginPlacementTest()
  reconcileFails = false
  cursorID, sourceCount, destinationCount, placements, clears, completions, combat = nil, 5, 0, 0, 0, 0, false
  result = nil
  coordinator:SetPhaseEnabled("transfer", true)
  Event("BANKFRAME_OPENED")
  FlushTimers()
  Check(coordinator:IsCycleActive(serial), "the open bank must have an active cycle")
end

local function TransferStack()
  coordinator:ExecuteTransfer(stackMove, function(ok, reason)
    completions = completions + 1
    result = ok and "success" or reason
  end, serial)
end

BeginPlacementTest()
local acknowledgedDuringSplit
C_Container.SplitContainerItem = function()
  cursorID, sourceCount = 100, 4
  Event("ITEM_UNLOCKED")
  acknowledgedDuringSplit = completions > 0
end
C_Container.PickupContainerItem = function() error("destination rejected") end
TransferStack()
Check(not acknowledgedDuringSplit and result == "placement", "a source update during split must not acknowledge a rejected placement")
Check(sourceCount == 5 and destinationCount == 0 and clears == 1 and completions == 1,
  "rejected placement must release its cursor item and report one failure")

BeginPlacementTest()
local acknowledgedDuringPlacement
C_Container.PickupContainerItem = function()
  cursorID, destinationCount = nil, 1
  Event("BAG_UPDATE_DELAYED")
  acknowledgedDuringPlacement = completions > 0
end
TransferStack()
Event("ITEM_UNLOCKED")
FlushTimers()
Check(not acknowledgedDuringSplit and not acknowledgedDuringPlacement and result == "success" and completions == 1,
  "synchronous inventory events must be acknowledged once after placement returns")

BeginPlacementTest()
C_Container.SplitContainerItem = function() cursorID = 100 end
C_Container.PickupContainerItem = function() cursorID = nil end
TransferStack()
Check(result == nil and #timers == 1, "placement without an inventory update must wait for acknowledgement")
sourceCount, destinationCount = 4, 1
Event("BAG_UPDATE_DELAYED")
FlushTimers()
Check(result == "success" and completions == 1, "delayed acknowledgement must cancel its timeout and complete exactly once")

local interruptions = {
  function() Event("BANKFRAME_CLOSED") end,
  function() combat = true; Event("PLAYER_REGEN_DISABLED") end,
  function() coordinator:SetPhaseEnabled("transfer", false) end,
}
for index, interrupt in ipairs(interruptions) do
  BeginPlacementTest()
  local lastSerial, lastFinalizer, batchCount = serial, cancelledFinalizers, #batches
  C_Container.SplitContainerItem = function()
    -- A close can arrive before the native call leaves its item on the cursor.
    if index == 1 then interrupt() end
    cursorID, sourceCount = 100, 4
    if index ~= 1 then interrupt() end
  end
  C_Container.PickupContainerItem = function() placements = placements + 1 end
  TransferStack()
  Event("BAG_UPDATE_DELAYED")
  Check(placements == 0 and clears == 1 and cursorID == nil and completions == 0,
    "interrupted placement must stop before the destination call and clear only its own cursor item")
  Check(not coordinator:IsCycleActive(lastSerial) and cancelledFinalizers == lastFinalizer + 1
      and #batches == batchCount + 1 and batches[#batches] == "end:bankCoordinator",
    "interruption must invalidate the cycle, release the batch, and finalize exactly once")
  if index == 2 then
    combat, cursorID = false, 200
    Event("PLAYER_REGEN_ENABLED")
    FlushTimers()
    Check(serial == lastSerial and clears == 1 and cursorID == 200, "combat retry must wait for a player's cursor item")
    cursorID = nil
    Event("CURSOR_CHANGED")
    FlushTimers()
    Check(serial ~= lastSerial and coordinator:IsCycleActive(serial), "clearing the cursor must resume the bank cycle")
  end
end

BeginPlacementTest()
C_Container.SplitContainerItem = function() cursorID, sourceCount = 100, 4 end
C_Container.PickupContainerItem = function()
  Event("BANKFRAME_CLOSED")
  cursorID = 200
end
TransferStack()
Check(cursorID == 200 and clears == 0 and completions == 0,
  "cancellation during the placement call must leave unrelated cursor contents alone")

BeginPlacementTest()
C_Container.SplitContainerItem = function() cursorID = 100 end
C_Container.PickupContainerItem = function() cursorID = nil end
TransferStack()
local oldTimeout = table.remove(timers, 1)
Event("BANKFRAME_CLOSED")
Event("BANKFRAME_OPENED")
FlushTimers()
TransferStack()
oldTimeout()
Check(completions == 0 and #timers == 1, "a cancelled cycle's timeout must not consume a reopened bank's transfer")
sourceCount, destinationCount = 4, 1
Event("BAG_UPDATE_DELAYED")
FlushTimers()
Check(result == "success" and completions == 1, "the reopened cycle must receive its own acknowledgement")

local sorts = 0
C_Container.SortBags = function() sorts = sorts + 1 end
Event("BANKFRAME_CLOSED")
Check(sorts == 1, "closing the bank should sort player bags once")
combat = true
Event("BANKFRAME_CLOSED")
combat, cursorID = false, 200
Event("BANKFRAME_CLOSED")
Check(sorts == 1, "skip sorting during combat or while holding an item")

print("WhatevrBankCoordinator tests passed")
