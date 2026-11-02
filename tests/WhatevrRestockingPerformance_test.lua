local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value, message) if not value then error(message, 2) end end
local core = {Restocking={}, BankCoordinator={}}
local phases, scans, rules, transfers, deferred = {}, {}, {}, {}, {}
local restocking, coordinator = core.Restocking, core.BankCoordinator
function coordinator:RegisterPhase(id, _, callback) phases[id] = callback end
function coordinator:IsCycleActive() return true end
function coordinator:SetPhaseEnabled() end
function coordinator:ExecuteTransfer(action, callback)
  transfers[#transfers+1] = action
  callback(true)
end
function core:Defer(key, _, callback) deferred[key] = callback end
function core:Print() end
function restocking:GetRules() return rules end
function restocking:GetSortedRuleIDs() local ids={} for id in pairs(rules) do ids[#ids+1]=id end table.sort(ids); return ids end
function restocking:GetCarriedBags() return "carried" end
function restocking:GetBankBags(bank) return bank end
function restocking:BuildInventorySnapshot(bags)
  scans[bags] = (scans[bags] or 0) + 1
  return { bags=bags }
end
function restocking:GetSnapshotCount(_, id) return #transfers == 0 and 10 or 0 end
function restocking:FindSnapshotSource() return 0,1,{count=10} end
function restocking:IsItemAllowedInBank() return true end
function restocking:IsBankUsable() return true end
function restocking:GetBankType() return 1 end
function restocking:BuildCounts() return {} end
assert(loadfile("WhatevrRestocking_engine.lua"))("WhatevrOCD", core)
restocking:SetRuntimeEnabled(true)
local completed = 0
phases.restockingWithdrawals(1, function() completed=completed+1 end)
phases.restockingDeposits(1, function() completed=completed+1 end)
Check(completed == 2 and not next(scans), "empty restocking rules must finish both phases without scanning inventory")
rules[100] = {target=0, bank="personal"}
phases.restockingDeposits(2, function() completed=completed+1 end)
local callback = deferred["restocking.deposit.continuation"]
Check(callback and #transfers==1 and transfers[1].amount==10, "a whole excess stack must still be deposited")
callback()
Check(completed == 3 and scans.carried == 2 and not scans.personal,
  "whole-stack deposits must refresh carried inventory without scanning unused bank tabs")
-- An immutable plan must not execute obsolete rules after an asynchronous move.
transfers, rules = {}, {[100]={target=1,bank="personal"}, [200]={target=1,bank="personal"}}
function restocking:GetSnapshotCount() return 0 end
function restocking:GetSnapshotSources(_, id) return {{bag=6,slot=id==100 and 1 or 2,count=1}} end
local destinationSlot = 0
function restocking:FindSnapshotEmptyDestination()
  destinationSlot = destinationSlot + 1
  return 0,destinationSlot
end
phases.restockingWithdrawals(3, function() completed=completed+1 end)
Check(#transfers==1 and transfers[1].itemID==100, "withdrawal plan must execute its first valid rule")
rules[200] = nil
deferred["restocking.withdrawal.continuation"]()
Check(#transfers==1, "a removed restocking rule must not execute from a previously built plan")
deferred["restocking.withdrawal.continuation"]()
Check(completed==4, "a plan with obsolete rules must still finish cleanly")
print("WhatevrRestockingPerformance tests passed")
