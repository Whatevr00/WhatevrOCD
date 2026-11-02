local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

wipe = function(value) for key in pairs(value) do value[key] = nil end end
local registeredModule
local registeredRoots = {}
local core = {
  RegisterDatabaseRootKey=function(_, _, key)
    if registeredRoots[key] then return false end
    registeredRoots[key] = true
    return true
  end,
  RegisterModule=function(_, _, module) registeredModule=module end,
  TryOptionalRegistration=function(_, _, callback) return callback() end,
}
assert(loadfile("WhatevrFeatureDomains.lua"))("WhatevrOCD", core)
local domains = core.FeatureDomains
local calls = {}
domains:RegisterDomain("test", "test", { enabled=true })
Check(domains:RegisterDomain("conflict", "test", { enabled=false }) == false and domains.definitions.conflict == nil,
  "a failed database-root claim must not partially register a feature domain")
Check(domains:RegisterController("invalid", { Apply=true }) == false and domains.controllers.invalid == nil,
  "invalid feature controller methods must be rejected")
domains:RegisterController("first", {
  Initialize=function() calls[#calls + 1]="first:init" end,
  Disable=function() calls[#calls + 1]="first:disable" end,
})
domains:RegisterController("failing", {
  Initialize=function() calls[#calls + 1]="failing:init"; error("expected") end,
  Disable=function() calls[#calls + 1]="failing:disable" end,
})
domains:RegisterController("never", {
  Initialize=function() calls[#calls + 1]="never:init" end,
  Disable=function() calls[#calls + 1]="never:disable" end,
})
WhatevrOCDDB = {}
Check(not pcall(function() registeredModule:OnEnable() end), "controller initialization failure must propagate")
registeredModule:OnDisable()
Check(table.concat(calls, ",") == "first:init,failing:init,failing:disable,first:disable", "feature startup must clean the failing controller and unwind only initialized controllers")

print("WhatevrFeatureDomains tests passed")
