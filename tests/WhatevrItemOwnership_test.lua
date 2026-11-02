local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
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
function core:ParseItemID(value)
  if type(value) == "number" then value = math.floor(value); return value > 0 and value or nil end
  if type(value) ~= "string" then return nil end
  local itemID = tonumber(value:match("|Hitem:(%d+):") or value:match("item:(%d+)") or value:match("^%s*(%d+)%s*$"))
  return itemID and itemID > 0 and math.floor(itemID) or nil
end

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

Check(core:ParseItemID(123.9) == 123, "numeric item IDs must be normalized")
Check(core:ParseItemID("|Hitem:456:0:0|h[Test]|h") == 456, "item links must be parsed centrally")
Check(core:ParseItemID(" 789 ") == 789, "plain item IDs must be parsed centrally")
Check(core:ParseItemID("not an item") == nil, "invalid item values must be rejected")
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
local healthyNotificationsBeforeFailure = notifications
ownership:RegisterListener("failing-test", function() error("simulated listener failure") end)
ownership:Claim(109, owner.JUNK, function() state.junk[109] = true end)
Check(#reported == reportsBeforeFailure + 1, "listener failure must be reported once immediately")
for _ = 1, 3 do table.remove(scheduled, 1)() end
Check(#reported == reportsBeforeFailure + 2, "repeated listener failures must produce one final aggregate")
Check(notifications == healthyNotificationsBeforeFailure + 1, "successful listeners must not be called again during another listener's retries")
ownership:UnregisterListener("failing-test")

state.junk[110] = true
failJunkCleanup = true
claimed, status = ownership:Claim(110, owner.BANK, function() state.warband[110] = true end)
Check(claimed and status == "claimed-pending-reconciliation", "exhaustion test claim must remain authoritative")
for _ = 1, 3 do table.remove(scheduled, 1)() end
Check(state.junk[110] == true and #scheduled == 0, "ownership cleanup retries must stop at their bounded limit")
failJunkCleanup = false
ownership:Reconcile()
Check(state.junk[110] == nil, "an explicit later reconciliation must recover after retry exhaustion")

-- New ownership must supersede failed notifications before a retry fires.
local failNotification, delivered, latestCalls = true, nil, 0
ownership:RegisterListener("latest", function(items)
  latestCalls = latestCalls + 1
  if failNotification then error("temporary display failure") end
  delivered = items
end)
ownership:NotifyReconciled({ [111]=owner.BANK, [112]=owner.BANK })
failNotification = false
ownership:NotifyReconciled({ [111]=owner.JUNK })
Check(delivered[111] == owner.JUNK and delivered[112] == owner.BANK,
  "fresh notifications must merge undelivered items and supersede stale ownership")
local callsBeforeRetry = latestCalls
table.remove(scheduled, 1)()
Check(latestCalls == callsBeforeRetry, "a successful fresh notification must cancel stale retry delivery")
ownership:UnregisterListener("latest")

ownership:RegisterListener("replaced", function() error("old listener failed") end)
ownership:NotifyReconciled({ [113]=owner.BANK })
ownership:UnregisterListener("replaced")
local replacementCalls = 0
ownership:RegisterListener("replaced", function() replacementCalls = replacementCalls + 1 end)
table.remove(scheduled, 1)()
Check(replacementCalls == 0, "a replacement listener must not inherit the previous listener's retry queue")
ownership:UnregisterListener("replaced")

local reentrantCalls = 0
ownership:RegisterListener("reentrant", function(items)
  reentrantCalls = reentrantCalls + 1
  if items[114] == owner.BANK then
    ownership:NotifyReconciled({ [114]=owner.JUNK })
    error("outer notification failed after newer success")
  end
end)
ownership:NotifyReconciled({ [114]=owner.BANK })
Check(reentrantCalls == 2 and lastNotification[114] == owner.JUNK,
  "a failed outer callback must not requeue ownership already superseded by a reentrant callback")
table.remove(scheduled, 1)()
Check(reentrantCalls == 2 and lastNotification[114] == owner.JUNK,
  "successful reentrant delivery must leave no stale notifications to retry")
ownership:UnregisterListener("reentrant")
print("WhatevrItemOwnership tests passed")
