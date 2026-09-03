local function Check(condition, message)
  if not condition then error(message, 2) end
end

unpack = unpack or table.unpack

local scheduled = {}
local reported = {}
C_Timer = { After=function(_, callback) scheduled[#scheduled + 1] = callback end }
geterrorhandler = function() return function(message) reported[#reported + 1] = message end end

local state = {
  restocking = {},
  personal = {},
  warband = {},
  junk = {},
}
local cleanupCalls = 0
local failJunkCleanup = false
local core = {}

core.Restocking = {
  enabled = false,
  HasRule=function(_, itemID) return state.restocking[itemID] ~= nil end,
  GetRules=function() return state.restocking end,
}
core.AutoBankDeposit = {
  enabled = false,
  IsItemManaged=function(_, itemID) return state.personal[itemID] == true or state.warband[itemID] == true end,
  GetItemSet=function(_, destination) return state[destination] end,
  RemoveItem=function(_, itemID, destination)
    cleanupCalls = cleanupCalls + 1
    local removed = state[destination][itemID] == true
    state[destination][itemID] = nil
    return removed
  end,
}
core.AutoJunkLoot = {
  enabled = false,
  IsManualJunk=function(_, itemID) return state.junk[itemID] == true end,
  RemoveItemFromAllLists=function(_, itemID)
    cleanupCalls = cleanupCalls + 1
    if failJunkCleanup then error("simulated cleanup failure") end
    local changed = {}
    if state.junk[itemID] then changed.junk = true end
    state.junk[itemID] = nil
    return changed
  end,
}

local chunk = assert(loadfile("WhatevrItemOwnership.lua"))
chunk("WhatevrOCD", core)
local ownership = core.ItemOwnership
local owner = ownership.Owner

Check(ownership:ParseItemID(123.9) == 123, "numeric item IDs must be normalized")
Check(ownership:ParseItemID("|Hitem:456:0:0|h[Test]|h") == 456, "item links must be parsed centrally")
Check(ownership:ParseItemID(" 789 ") == 789, "plain item IDs must be parsed centrally")
Check(ownership:ParseItemID("not an item") == nil, "invalid item values must be rejected")
Check(ownership.PERSIST_WHEN_DISABLED == true, "saved ownership must persist while modules are disabled")
Check(ownership.Priority[owner.RESTOCKING] > ownership.Priority[owner.BANK], "restocking must outrank bank")
Check(ownership.Priority[owner.BANK] > ownership.Priority[owner.JUNK], "bank must outrank junk")

state.restocking[101] = { target=1, bank="warband" }
Check(ownership:CanClaim(101, owner.BANK) == false, "bank must not claim a restocking item")
state.warband[102] = true
Check(ownership:CanClaim(102, owner.JUNK) == false, "junk must not claim a bank item")

state.personal[103] = true
state.junk[103] = true
local claimed, status = ownership:Claim(103, owner.RESTOCKING, function()
  state.restocking[103] = { target=2, bank="personal" }
end)
Check(claimed and status == "claimed", "restocking claim should succeed")
Check(not state.personal[103] and not state.junk[103], "restocking claim must remove lower-priority ownership")

state.junk[104] = true
failJunkCleanup = true
claimed, status = ownership:Claim(104, owner.BANK, function() state.warband[104] = true end)
Check(claimed and status == "claimed-pending-reconciliation", "partial cleanup must be explicit")
Check(state.warband[104] == true and state.junk[104] == true, "authoritative claim must survive cleanup failure")
Check(#scheduled == 1 and #reported == 1, "cleanup failure should report once and schedule recovery")
failJunkCleanup = false
table.remove(scheduled, 1)()
Check(not state.junk[104], "scheduled reconciliation must finish cleanup")

state.junk[106] = true
failJunkCleanup = true
claimed, status = ownership:Claim(106, owner.BANK, function() state.warband[106] = true end)
Check(claimed and status == "claimed-pending-reconciliation", "second partial cleanup should be pending")
state.warband[106] = nil
ownership:Release(106, owner.BANK)
failJunkCleanup = false
table.remove(scheduled, 1)()
Check(state.junk[106] == true, "releasing a pending claim must cancel its cleanup")

local notifications, lastNotification = 0
ownership:RegisterListener("test", function(items)
  notifications = notifications + 1
  lastNotification = items
end)
state.restocking[105] = { target=1, bank="warband" }
state.personal[105] = true
state.junk[105] = true
ownership:MarkDirty()
local beforeReconcileCalls = cleanupCalls
Check(ownership:Reconcile() >= 2, "reconciliation must repair conflicting lists")
Check(not state.personal[105] and not state.junk[105], "reconciliation must enforce priority")
Check(notifications == 1, "reconciliation must send one batched notification")
Check(lastNotification[105] == owner.RESTOCKING, "listener must receive the winning owner")
local afterReconcileCalls = cleanupCalls
Check(afterReconcileCalls > beforeReconcileCalls, "first reconciliation must inspect ownership")
Check(ownership:Reconcile() == 0, "unchanged generation must skip reconciliation")
Check(cleanupCalls == afterReconcileCalls, "skipped reconciliation must not repeat cleanup work")

local beforeTransactionNotifications = notifications
ownership:WithTransaction(function()
  ownership:Claim(107, owner.JUNK, function() state.junk[107] = true end)
  ownership:Claim(108, owner.JUNK, function() state.junk[108] = true end)
end)
Check(notifications == beforeTransactionNotifications + 1, "bulk transaction must emit one notification")
Check(lastNotification[107] == owner.JUNK and lastNotification[108] == owner.JUNK, "bulk notification must contain every changed item")

local reportsBeforeFailure = #reported
ownership:RegisterListener("failing-test", function() error("simulated listener failure") end)
ownership:Claim(109, owner.JUNK, function() state.junk[109] = true end)
Check(#reported == reportsBeforeFailure + 1, "listener failure must be reported once immediately")
for _ = 1, 3 do table.remove(scheduled, 1)() end
Check(#reported == reportsBeforeFailure + 2, "repeated listener failures must produce one final aggregate")
ownership:UnregisterListener("failing-test")

print("WhatevrItemOwnership tests passed")
