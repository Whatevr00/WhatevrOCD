local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value, message) if not value then error(message, 2) end end
local core = {AutoBankDeposit={}, BankCoordinator={}}
local bank, coordinator = core.AutoBankDeposit, core.BankCoordinator
local phase, continuation, confirm, allowed, destinationEnabled = nil, nil, nil, false, true
local itemSet, transfers, maxDepth = {[100]=true}, 0, 0
Enum = {BankType={Character=1,Account=2}, BagIndex={ReagentBag=5}}
C_Container = {
  GetContainerNumSlots=function(bag) return bag == 0 and 3000 or 0 end,
  GetContainerItemInfo=function() return {itemID=100, stackCount=1} end,
}
C_Bank = {
  CanViewBank=function() return true end, CanUseBank=function() return true end,
  FetchBankLockedReason=function() end,
  IsItemAllowedInBankType=function()
    local depth = 1
    while debug.getinfo(depth) do depth=depth+1 end
    maxDepth = math.max(maxDepth, depth)
    return allowed
  end,
}
ItemLocation = {CreateFromBagAndSlot=function() return {} end}
function core.SafeCall(callback, ...) if type(callback)=="function" then return pcall(callback, ...) end return false end
function core.SafeField(object, field) return true, object[field] end
function core:Defer(_, _, callback) continuation=callback end
function core:Print() end
function bank:InitializeStore() end
function bank:IsDestinationEnabled(destination) return destination == "personal" and destinationEnabled end
function bank:GetItemSet(destination) return destination == "personal" and itemSet or {} end
function coordinator:RegisterPhase(_, _, callback) phase=callback end
function coordinator:SetPhaseEnabled() end
function coordinator:IsCycleActive() return true end
function coordinator:ExecuteTransfer(_, callback) transfers=transfers+1; confirm=callback end
assert(loadfile("WhatevrAutoBankDeposit.lua"))("WhatevrOCD", core)
bank:EnableIntegration()
local completed = 0
phase(1, function() completed=completed+1 end)
Check(completed==1 and transfers==0 and maxDepth<40,
  "thousands of ineligible deposits must be skipped with bounded Lua stack depth")

allowed = true
phase(2, function() completed=completed+1 end)
Check(transfers==1 and confirm, "an eligible queue must start its first transfer")
itemSet[100] = nil
confirm(true); continuation()
Check(completed==2 and transfers==1, "removing item ownership must invalidate remaining queued deposits")

itemSet[100] = true
phase(3, function() completed=completed+1 end)
destinationEnabled = false
confirm(true); continuation()
Check(completed==3 and transfers==2, "disabling a destination must skip its remaining queued transfers")

destinationEnabled = true
phase(4, function() completed=completed+1 end)
bank:DisableIntegration()
confirm(true); continuation()
Check(completed==4 and transfers==3, "disabling the bank integration must stop an existing queue")
print("WhatevrDepositQueue tests passed")
