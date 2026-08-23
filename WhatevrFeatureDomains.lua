local _, core = ...

local domains = core.FeatureDomains or {}
core.FeatureDomains = domains

local MIGRATION_VERSION = 1

domains.definitions = domains.definitions or {}
domains.controllers = domains.controllers or {}
domains.order = domains.order or {}
domains.active = false

local LEGACY_DEFAULTS = {
  autoAcceptInvites = true,
  autoConfirmRoles = true,
  autoSkipSingleGossip = true,
  autoConfirmDecorPurchases = true,
  autoNeedCollectibles = true,
  autoConfirmBindLoot = true,
  autoCombatLog = true,
  askDamageMeterReset = true,
  chatLinkTooltips = true,
  alwaysShowAltPowerText = true,
  cleanObjectiveTracker = true,
  enhanceErrorText = true,
  hideBagBar = true,
  customizeXPBar = true,
  xpBarWidth = 600,
  xpBarHeight = 30,
  extraActionArtClickThrough = true,
  mountableIndicator = true,
  spellCooldownIndicator = true,
  failedActionAlerts = true,
  preyProgressBar = true,
  channelTicks = true,
  mountIndicatorPoint = "BOTTOM",
  mountIndicatorRelativePoint = "BOTTOM",
  mountIndicatorX = -127,
  mountIndicatorY = 80,
  cooldownIndicatorPoint = "CENTER",
  cooldownIndicatorRelativePoint = "CENTER",
  cooldownIndicatorX = -69,
  cooldownIndicatorY = 26,
  waypointCommands = true,
  preferZygorWaypoints = true,
  worldQuestRewardIcons = true,
  enhancedBattlefieldMap = true,
  battlefieldMapScale = 1.5,
  bigWigsAbilityNameColors = true,
  bigWigsEnhancedBarColors = true,
  damageMeterWindowTweaks = true,
}

local function ReportError(message)
  local handler = geterrorhandler and geterrorhandler()
  if type(handler) == "function" then handler(message) end
end

function domains:RegisterDomain(id, databaseKey, defaults, legacyKeys)
  if type(id) ~= "string" or type(databaseKey) ~= "string" or type(defaults) ~= "table" then return end
  self.definitions[id] = {
    databaseKey = databaseKey,
    defaults = defaults,
    legacyKeys = legacyKeys or {},
  }
end

function domains:RegisterController(id, controller)
  if type(id) ~= "string" or type(controller) ~= "table" then return end
  if not self.controllers[id] then self.order[#self.order + 1] = id end
  self.controllers[id] = controller
end

local function StoreSparse(database, key, value, default)
  if type(value) ~= type(default) or value == default then database[key] = nil
  else database[key] = value end
end

function domains:MigrateLegacyDatabase()
  WhatevrOCDDB.core = type(WhatevrOCDDB.core) == "table" and WhatevrOCDDB.core or {}
  if WhatevrOCDDB.core.featureDomainsMigrationVersion == MIGRATION_VERSION then return end

  local legacy = type(WhatevrOCDDB.convenience) == "table" and WhatevrOCDDB.convenience or nil
  local moduleStates = WhatevrOCDDB.core.modulesEnabled
  local legacyActive = type(moduleStates) == "table" and rawget(moduleStates, "convenience") == true

  if legacy then
    for _, definition in pairs(self.definitions) do
      local database = type(WhatevrOCDDB[definition.databaseKey]) == "table" and WhatevrOCDDB[definition.databaseKey] or {}
      WhatevrOCDDB[definition.databaseKey] = database
      for newKey, oldKey in pairs(definition.legacyKeys) do
        if rawget(database, newKey) == nil then
          local value = rawget(legacy, oldKey)
          local oldDefault = LEGACY_DEFAULTS[oldKey]
          if type(oldDefault) == "boolean" then
            if value == nil then value = oldDefault end
            value = legacyActive and value == true
          elseif value == nil then value = oldDefault end
          local default = definition.defaults[newKey]
          if default ~= nil then StoreSparse(database, newKey, value, default) end
        end
      end
    end
  end

  WhatevrOCDDB.convenience = nil
  if type(moduleStates) == "table" then moduleStates.convenience = nil end
  WhatevrOCDDB.core.featureDomainsMigrationVersion = MIGRATION_VERSION
end

function domains:InitializeDatabases()
  WhatevrOCDDB = type(WhatevrOCDDB) == "table" and WhatevrOCDDB or {}
  self:MigrateLegacyDatabase()
  for id, definition in pairs(self.definitions) do
    local database = type(WhatevrOCDDB[definition.databaseKey]) == "table" and WhatevrOCDDB[definition.databaseKey] or {}
    WhatevrOCDDB[definition.databaseKey] = database
    for key, value in pairs(database) do
      local default = definition.defaults[key]
      if default == nil or type(value) ~= type(default) or value == default then database[key] = nil end
    end
    self[id] = database
  end
end

function domains:Get(domainID, key)
  local definition = self.definitions[domainID]
  local database = self[domainID]
  if not definition then return end
  local value = database and rawget(database, key)
  if value == nil then return definition.defaults[key] end
  return value
end

function domains:Set(domainID, key, value)
  local definition = self.definitions[domainID]
  local database = self[domainID]
  local default = definition and definition.defaults[key]
  if not definition or not database or default == nil or type(value) ~= type(default) then return end
  StoreSparse(database, key, value, default)
end

function domains:IsEnabled(domainID, key)
  return self.active and self:Get(domainID, key) == true
end

local function RunController(id, method)
  local controller = domains.controllers[id]
  local callback = controller and controller[method]
  if type(callback) ~= "function" then return end
  local ok, message = xpcall(function() callback(controller) end, function(errorMessage)
    return ("WhatevrOCD feature controller '%s' failed during %s: %s"):format(id, method, tostring(errorMessage))
  end)
  if not ok then ReportError(message) end
end

function domains:Apply(domainID)
  if not self.active then return end
  if domainID then RunController(domainID, "Apply"); return end
  for _, id in ipairs(self.order) do RunController(id, "Apply") end
end

local module = {
  id = "featureDomains",
  name = "Feature Domains",
  defaultEnabled = true,
  showInModules = false,
}

function module:OnEnable()
  domains:InitializeDatabases()
  domains.active = true
  for _, id in ipairs(domains.order) do RunController(id, "Initialize") end
  if domains.RegisterSettings then domains:RegisterSettings() end
end

function module:OnDisable()
  domains.active = false
  for index = #domains.order, 1, -1 do RunController(domains.order[index], "Disable") end
end

core:RegisterModule(module.id, module)

-- Keep the former module ID known until the migration reads and removes its
-- saved enable state. It has no runtime behavior of its own.
core:RegisterModule("convenience", {
  name = "Legacy Convenience",
  defaultEnabled = false,
  showInModules = false,
})
