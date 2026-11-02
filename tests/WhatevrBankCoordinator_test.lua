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

print("WhatevrBankCoordinator tests passed")
