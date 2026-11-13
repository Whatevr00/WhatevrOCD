local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

wipe = function(value) for key in pairs(value) do value[key] = nil end end
SlashCmdList = {}
issecretvalue = function(value) return type(value) == "table" and value.secret == true end
local timers, errors, messages = {}, {}, {}
C_Timer = { After=function(_, callback) timers[#timers + 1] = callback end }
geterrorhandler = function() return function(message) errors[#errors + 1] = message end end
print = function(message) messages[#messages + 1] = message end

local startup
CreateFrame = function()
  local frame = { events={}, scripts={} }
  function frame:RegisterEvent(event) self.events[event] = true end
  function frame:UnregisterEvent(event) self.events[event] = nil end
  function frame:UnregisterAllEvents() wipe(self.events) end
  function frame:SetScript(event, callback) self.scripts[event] = callback end
  startup = startup or frame
  return frame
end

local core = {}
assert(loadfile("WhatevrOCD.lua"))("WhatevrOCDTest", core)
Check(core:ParseItemID("|Hitem:321:0|h[Test]|h") == 321, "core item parsing must accept links")
Check(core:ParseItemID(math.huge) == nil and core:ParseItemID(-math.huge) == nil
  and core:ParseItemID(0/0) == nil and core:ParseItemID(string.rep("9", 400)) == nil,
  "item IDs must reject non-finite numbers and overflowing numeric strings")
local itemSet = { [123]=true, [456]=false, [789]=1, ["123"]=true,
  [0]=true, [-1]=true, [1.5]=true, [math.huge]=true, [-math.huge]=true }
Check(core:ValidateItemSet(itemSet) == itemSet and itemSet[123] == true and next(itemSet, 123) == nil,
  "saved item validation must preserve table identity and only retain positive integer IDs with true values")
for _, malformed in ipairs({false, 1, "invalid"}) do
  Check(next(core:ValidateItemSet(malformed)) == nil, "malformed item sets must become empty tables")
end
Check(next(core:ValidateItemSet(nil)) == nil, "missing item sets must become empty tables")
local settingsToPrune = { enabled=true, threshold=12, items={}, obsolete=true }
core:PruneDatabaseTable(settingsToPrune, { enabled=false, threshold=0, items={} })
Check(settingsToPrune.enabled == true and settingsToPrune.threshold == 12
  and type(settingsToPrune.items) == "table" and settingsToPrune.obsolete == nil,
  "defaults-based pruning must preserve false-default settings and their saved values")
local safeObject={ Read=function() return "visible",nil,{ secret=true } end }
Check(core.SafeMethod(safeObject,"Read") == false,"safe object calls must reject secret values in any return position")
Check(core.SafeField({ value={ secret=true } },"value") == false,"safe field reads must reject secret values")
Check(core.SafeFieldValue({ value=false }, "value") == false, "value readers must preserve false fields")
Check(core.SafeCallValues(function() error("unreadable") end) == nil, "value readers must discard failed calls")
local valueResults = { core.SafeCallValues(function() return false, 2, 3 end) }
Check(valueResults[1] == false and valueResults[3] == 3, "value readers must preserve successful results")
local regions = {}
for index = 1, 12 do regions[index] = { index=index } end
local enumeration = { GetRegions=function() return unpack(regions) end }
local enumerated, results = core.SafeMethodResults(enumeration, "GetRegions")
Check(enumerated and results.n == 12 and results[12] == regions[12], "safe enumeration must preserve more than eight results")
enumeration.GetRegions = function() return regions[1], nil, regions[12] end
enumerated, results = core.SafeMethodResults(enumeration, "GetRegions")
Check(enumerated and results.n == 3 and results[3] == regions[12], "safe enumeration must preserve nil gaps")
regions[12] = { secret=true }
enumeration.GetRegions = function() return unpack(regions) end
Check(not core.SafeMethodResults(enumeration, "GetRegions"), "safe enumeration must reject secret results")
enumeration.GetRegions = function() error("unreadable regions") end
Check(not core.SafeMethodResults(enumeration, "GetRegions"), "safe enumeration must contain method failures")
Check(not core.SafeMethodResults(setmetatable({ secret=false }, { __index=function(_, key)
  if key == "GetRegions" then error("unreadable method") end
end }), "GetRegions"),
  "safe enumeration must contain method lookup failures")

local protectedAttempts = 0
local errorsBeforeProtected = #errors
for _ = 1, 2 do
  Check(core:RunProtected("test.protected", "protected test", function()
    protectedAttempts = protectedAttempts + 1
    error("expected protected failure")
  end) == false, "protected callbacks must contain errors")
end
Check(protectedAttempts == 2 and #errors == errorsBeforeProtected + 1,
  "repeated protected callback failures must report once")
Check(core:RunProtected("test.protected", "protected test", function() return 42 end) == true,
  "a protected callback must recover after success")
Check(core:RunProtected("test.protected", "protected test", function() error("expected second failure") end) == false
  and #errors == errorsBeforeProtected + 2, "a successful protected callback must clear prior failure suppression")

core:Print("hello", "Test")
Check(messages[#messages]:find("WhatevrOCD Test", 1, true) ~= nil, "chat output must use the shared formatter")

local deferredValue = 0
core:Defer("test", 0, function() deferredValue = 1 end)
core:Defer("test", 0, function() deferredValue = 2 end)
Check(#timers == 1, "a keyed deferred callback must coalesce")
table.remove(timers, 1)()
Check(deferredValue == 2, "the newest coalesced callback must run")
local errorsBeforeDeferredFailure = #errors
for _ = 1, 2 do
  core:Defer("failing", 0, function() error("expected deferred failure") end)
  table.remove(timers, 1)()
end
Check(#errors == errorsBeforeDeferredFailure + 1, "repeated failures for one deferred key must report once")
core:Defer("failing", 0, function() end); table.remove(timers, 1)()
core:Defer("failing", 0, function() error("expected recovered deferred failure") end); table.remove(timers, 1)()
Check(#errors == errorsBeforeDeferredFailure + 2, "a successful deferred callback must reset failure suppression")
core:Defer("cancel", 0, function() deferredValue = 3 end)
Check(core:CancelDeferred("cancel"), "a pending deferred callback must be cancellable")
table.remove(timers, 1)()
Check(deferredValue == 2, "a cancelled callback must not run")
core:Defer("owned.one", 0, function() deferredValue = 4 end, "owner")
core:Defer("owned.two", 0, function() deferredValue = 5 end, "owner")
Check(core:CancelDeferredOwner("owner") == 2, "all callbacks for an owner must be cancellable together")
table.remove(timers, 1)(); table.remove(timers, 1)()
Check(deferredValue == 2, "owner-cancelled callbacks must not run")
local timersBeforeNormalizedDelay = #timers
Check(core:Defer("negative", -5, function() end, "owner") == true and #timers == timersBeforeNormalizedDelay + 1,
  "negative deferred delays must normalize without rejecting valid work")
table.remove(timers, 1)()
local errorsBeforeInvalidDeferred = #errors
Check(core:Defer("invalid-owner", 0, function() end, {}) == false, "non-string deferred owners must be rejected")
Check(core:Defer("invalid-delay", math.huge, function() end, "owner") == false, "non-finite deferred delays must be rejected")
Check(#errors == errorsBeforeInvalidDeferred + 2, "invalid deferred metadata must report both failures")

local refreshCalls, failRefresh = {}, true
Baganator = { API={ RequestItemButtonsRefresh=function(reasons)
  if failRefresh then error("expected refresh failure") end
  refreshCalls[#refreshCalls + 1] = reasons and table.concat(reasons, ",") or "full"
end } }
core:RequestBaganatorRefresh("z")
core:RequestBaganatorRefresh("a")
table.remove(timers, 1)()
failRefresh = false
core:RequestBaganatorRefresh("m")
table.remove(timers, 1)()
Check(refreshCalls[1] == "a,m,z", "failed Baganator refresh reasons must be retained and delivered in stable order")
local reentrant = true
Baganator.API.RequestItemButtonsRefresh = function(reasons)
  refreshCalls[#refreshCalls + 1] = reasons and table.concat(reasons, ",") or "full"
  if reentrant then reentrant = false; core:RequestBaganatorRefresh("same") end
end
core:RequestBaganatorRefresh("same")
table.remove(timers, 1)()
table.remove(timers, 1)()
Check(refreshCalls[#refreshCalls - 1] == "same" and refreshCalls[#refreshCalls] == "same",
  "a re-entrant Baganator refresh must survive cleanup of the request currently being delivered")
Baganator = nil

local optionalAttempts = 0
local errorsBeforeOptional = #errors
Check(core:TryOptionalRegistration("test.optional", function()
  optionalAttempts = optionalAttempts + 1
  if optionalAttempts == 1 then error("expected optional failure") end
  return true
end, 50) == false, "an optional registration failure must be contained")
Check(#errors == errorsBeforeOptional + 1, "an optional registration failure must be reported once")
Check(core:TryOptionalRegistration("test.optional", function() optionalAttempts = optionalAttempts + 1; return true end, 50) == false
  and optionalAttempts == 1, "a failed partial registration must not retry automatically")
Check(core:RetryOptionalRegistrations(true) == true and optionalAttempts == 2,
  "a failed partial registration must support an explicit forced retry")
local notReadyAttempts = 0
Check(core:TryOptionalRegistration("test.notReady", function()
  notReadyAttempts = notReadyAttempts + 1
  return notReadyAttempts > 1
end, 50) == false, "an unavailable dependency must remain pending")
Check(core:RetryOptionalRegistrations() == true and notReadyAttempts == 2,
  "an unavailable dependency must retry normally")

local errorsBeforeDatabaseRoot = #errors
Check(core:RegisterDatabaseRootKey("account", "owned") == true, "a database root must register")
Check(core:RegisterDatabaseRootKey("account", "owned") == false and #errors == errorsBeforeDatabaseRoot + 1, "duplicate database roots must be reported")

local validSetting = {
  id="VALID_SETTING", label="Valid", default=true, order=1, settingsCategory="test",
  get=function() return true end, set=function() end,
}
Check(core:RegisterGeneralSetting(validSetting) == true, "valid general-setting metadata must register")
local errorsBeforeInvalidSetting = #errors
Check(core:RegisterGeneralSetting({ id="INVALID_SETTING", label="Invalid", default=true }) == false,
  "general settings without accessors must be rejected")
Check(core:RegisterGeneralSetting({
  id="INVALID_SECTION", label="Invalid", default=true, settingsSection="Section",
  get=function() return true end, set=function() end,
}) == false, "a general-setting section must identify its category")
Check(#errors == errorsBeforeInvalidSetting + 2 and core.generalSettings.INVALID_SETTING == nil,
  "invalid general-setting metadata must report errors without entering the registry")

local lifecycle = {}
core:RegisterDatabaseMigration("late", 20, function() lifecycle[#lifecycle + 1] = "migration:late" end)
core:RegisterDatabaseMigration("early", 10, function() lifecycle[#lifecycle + 1] = "migration:early" end)
core:RegisterModule("late", { name="Late", defaultEnabled=true, lifecyclePriority=20, OnEnable=function() lifecycle[#lifecycle + 1] = "module:late" end, OnDisable=function() lifecycle[#lifecycle + 1] = "disable:late" end })
core:RegisterModule("early", { name="Early", defaultEnabled=true, lifecyclePriority=10, OnEnable=function() lifecycle[#lifecycle + 1] = "module:early" end, OnDisable=function() lifecycle[#lifecycle + 1] = "disable:early" end })
local startupCleanup = 0
core:RegisterModule("startupFlaky", {
  name="Startup Flaky", defaultEnabled=true, lifecyclePriority=30,
  OnEnable=function() error("expected startup failure") end,
  OnDisable=function() startupCleanup = startupCleanup + 1 end,
})
WhatevrOCDDB = { owned={ value=true }, unknown={} }
WhatevrOCDCharDB = {}
startup.scripts.OnEvent(startup, "ADDON_LOADED", "WhatevrOCDTest")
Check(table.concat(lifecycle, ",") == "migration:early,migration:late,module:early,module:late", "migrations and modules must honor priority")
Check(WhatevrOCDDB.owned.value == true and WhatevrOCDDB.unknown == nil, "root pruning must preserve only registered owners")
Check(WhatevrOCDDB.core.modulesEnabled.startupFlaky == nil and core.modules.startupFlaky.runtimeEnabled == false
  and core.modules.startupFlaky.startupFailed and startupCleanup == 1,
  "startup failures must preserve the enabled preference while marking only the current runtime failed")
core.modules.startupFlaky.OnEnable = function() end
Check(core:SetModuleEnabled("startupFlaky", true) and core.modules.startupFlaky.runtimeEnabled
  and core.modules.startupFlaky.startupFailed == nil,
  "an explicitly retried startup failure must recover without changing its saved preference")

local listenerOrder = {}
local function Listener(id) return function(active) listenerOrder[#listenerOrder + 1] = id .. ":" .. tostring(active) end end
local listenerB, listenerA, listenerC = Listener("b"), Listener("a"), Listener("c")
core:RegisterInventoryBatchListener("b", listenerB)
core:RegisterInventoryBatchListener("a", listenerA)
core:BeginInventoryBatch("test"); core:EndInventoryBatch("test")
Check(table.concat(listenerOrder, ",") == "a:true,b:true,a:false,b:false", "inventory listeners must use stable ID order")
core:RegisterInventoryBatchListener("c", listenerC)
core:BeginInventoryBatch("test"); core:EndInventoryBatch("test")
Check(table.concat(listenerOrder, ",", 5) == "a:true,b:true,c:true,a:false,b:false,c:false",
  "registering a listener must invalidate the cached order")
core:UnregisterInventoryBatchListener("b", listenerB)
core:BeginInventoryBatch("test"); core:EndInventoryBatch("test")
Check(table.concat(listenerOrder, ",", 11) == "a:true,c:true,a:false,c:false",
  "unregistering a listener must invalidate the cached order")

Check(core:SetModuleEnabled("early", false), "an enabled module must disable")
Check(WhatevrOCDDB.core.modulesEnabled.early == false, "non-default module state must be stored")
Check(core:SetModuleEnabled("early", true), "a disabled module must re-enable")
Check(WhatevrOCDDB.core.modulesEnabled.early == nil, "default module state must be stored sparsely")

local cleanupCount = 0
core:RegisterModule("flaky", {
  name="Flaky",
  defaultEnabled=true,
  OnEnable=function() error("expected enable failure") end,
  OnDisable=function() cleanupCount = cleanupCount + 1 end,
})
WhatevrOCDDB.core.modulesEnabled.flaky = false
Check(core:SetModuleEnabled("flaky", true) == false, "failed enable must report failure")
Check(WhatevrOCDDB.core.modulesEnabled.flaky == false and cleanupCount == 1, "failed enable must restore state and clean up")

print("WhatevrCore tests passed")
