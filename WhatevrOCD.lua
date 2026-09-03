local addonName, core = ...

core.modules = core.modules or {}
core.moduleOrder = core.moduleOrder or {}
core.databaseMigrations = core.databaseMigrations or {}
core.slashSubcommands = core.slashSubcommands or {}
core.generalSettings = core.generalSettings or {}
core.inventoryBatchListeners = core.inventoryBatchListeners or {}
core.SettingsHelpers = core.SettingsHelpers or {}
core.databaseRootKeys = core.databaseRootKeys or { account = {}, character = {} }

local inventoryBatchOwners = {}
local baganatorRefreshQueued = false
local baganatorFullRefresh = false
local baganatorRefreshReasons = {}

local function reportError(message)
  local errorHandler = geterrorhandler and geterrorhandler()
  if type(errorHandler) == "function" then errorHandler(message) end
end

local function registerUnique(registry, kind, id, value)
  if registry[id] ~= nil then
    reportError(("WhatevrOCD duplicate %s registration '%s'"):format(kind, tostring(id)))
    return false
  end
  registry[id] = value
  return true
end

function core:RegisterInventoryBatchListener(id, handler)
  if type(id) ~= "string" or id == "" or type(handler) ~= "function" then return end
  return registerUnique(self.inventoryBatchListeners, "inventory batch listener", id, handler)
end

function core:UnregisterInventoryBatchListener(id, handler)
  if type(id) ~= "string" or (handler ~= nil and self.inventoryBatchListeners[id] ~= handler) then return false end
  if self.inventoryBatchListeners[id] == nil then return false end
  self.inventoryBatchListeners[id] = nil
  return true
end

function core:IsInventoryBatchActive()
  return next(inventoryBatchOwners) ~= nil
end

local function notifyInventoryBatchListeners(active)
  local listeners = {}
  for id, handler in pairs(core.inventoryBatchListeners) do
    listeners[#listeners + 1] = { id=id, handler=handler }
  end
  table.sort(listeners, function(left, right) return left.id < right.id end)
  for _, listener in ipairs(listeners) do
    local id, handler = listener.id, listener.handler
    local succeeded, message = xpcall(function()
      handler(active)
    end, function(errorMessage)
      return ("WhatevrOCD inventory listener '%s' failed: %s"):format(id, tostring(errorMessage))
    end)
    if not succeeded then reportError(message) end
  end
end

function core:BeginInventoryBatch(owner)
  if type(owner) ~= "string" or owner == "" or inventoryBatchOwners[owner] then return end
  local wasActive = next(inventoryBatchOwners) ~= nil
  inventoryBatchOwners[owner] = true
  if not wasActive then notifyInventoryBatchListeners(true) end
end

function core:EndInventoryBatch(owner)
  if type(owner) ~= "string" or not inventoryBatchOwners[owner] then return end
  inventoryBatchOwners[owner] = nil
  if not next(inventoryBatchOwners) then notifyInventoryBatchListeners(false) end
end

function core:RequestBaganatorRefresh(reason)
  if reason == nil then
    baganatorFullRefresh = true
  else
    baganatorRefreshReasons[reason] = true
  end
  if baganatorRefreshQueued then return end
  baganatorRefreshQueued = true
  C_Timer.After(0.05, function()
    baganatorRefreshQueued = false
    local fullRefresh = baganatorFullRefresh
    baganatorFullRefresh = false
    local reasons = {}
    for refreshReason in pairs(baganatorRefreshReasons) do reasons[#reasons + 1] = refreshReason end
    wipe(baganatorRefreshReasons)
    local api = Baganator and Baganator.API
    if not api or type(api.RequestItemButtonsRefresh) ~= "function" then return end
    if fullRefresh or #reasons == 0 then
      api.RequestItemButtonsRefresh()
    else
      api.RequestItemButtonsRefresh(reasons)
    end
  end)
end

function core:RegisterSlashSubcommand(command, handler)
  if type(command) ~= "string" or command == "" or type(handler) ~= "function" then
    return
  end
  return registerUnique(self.slashSubcommands, "slash subcommand", command:lower(), handler)
end

function core:UnregisterSlashSubcommand(command, handler)
  if type(command) ~= "string" then return false end
  command = command:lower()
  if handler ~= nil and self.slashSubcommands[command] ~= handler then return false end
  if self.slashSubcommands[command] == nil then return false end
  self.slashSubcommands[command] = nil
  return true
end

function core:RegisterGeneralSetting(definition)
  if type(definition) ~= "table" or type(definition.id) ~= "string" or definition.id == "" then
    return
  end
  return registerUnique(self.generalSettings, "general setting", definition.id, definition)
end

function core:RegisterDatabaseRootKey(scope, key)
  local registry = self.databaseRootKeys[scope]
  if not registry or type(key) ~= "string" or key == "" then return false end
  registry[key] = true
  return true
end

core:RegisterDatabaseRootKey("account", "core")

SLASH_WHATEVROCD1 = "/what"

local function dispatchWhatCommand(message)
  local command = type(message) == "string" and message:match("^%s*(%S+)") or nil
  command = command and command:lower() or ""
  local handler = core.slashSubcommands[command]
  if handler then
    local succeeded, errorMessage = xpcall(function()
      handler(message)
    end, function(reason)
      return ("WhatevrOCD slash subcommand '%s' failed: %s"):format(command, tostring(reason))
    end)
    if not succeeded then reportError(errorMessage) end
    return
  end

  local commands = {}
  for registeredCommand in pairs(core.slashSubcommands) do
    commands[#commands + 1] = "/what " .. registeredCommand
  end
  table.sort(commands)
  print("|cff80c0ffWhatevrOCD|r: Available commands: " .. table.concat(commands, ", "))
end

SlashCmdList.WHATEVROCD = dispatchWhatCommand

function core:PruneDatabaseTable(database, allowedKeys)
  if type(database) ~= "table" or type(allowedKeys) ~= "table" then return end
  for key in pairs(database) do
    if not allowedKeys[key] then database[key] = nil end
  end
end

local function ensureDatabaseContainers()
  WhatevrOCDDB = type(WhatevrOCDDB) == "table" and WhatevrOCDDB or {}
  WhatevrOCDCharDB = type(WhatevrOCDCharDB) == "table" and WhatevrOCDCharDB or {}
  WhatevrOCDDB.core = type(WhatevrOCDDB.core) == "table" and WhatevrOCDDB.core or {}
  WhatevrOCDDB.core.modulesEnabled = type(WhatevrOCDDB.core.modulesEnabled) == "table"
    and WhatevrOCDDB.core.modulesEnabled or {}
end

local function pruneDatabases()
  core:PruneDatabaseTable(WhatevrOCDDB, core.databaseRootKeys.account)
  core:PruneDatabaseTable(WhatevrOCDCharDB, core.databaseRootKeys.character)
  core:PruneDatabaseTable(WhatevrOCDDB.favoriteContacts, { version=true, store=true, realms=true })
  core:PruneDatabaseTable(WhatevrOCDDB.core, { modulesEnabled = true })
end

function core:RegisterDatabaseMigration(id, priority, handler)
  if type(id) ~= "string" or id == "" or type(handler) ~= "function" then return end
  return registerUnique(self.databaseMigrations, "database migration", id, {
    id = id,
    priority = tonumber(priority) or 100,
    handler = handler,
  })
end

local function runDatabaseMigrations()
  local migrations = {}
  for _, migration in pairs(core.databaseMigrations) do migrations[#migrations + 1] = migration end
  table.sort(migrations, function(left, right)
    if left.priority == right.priority then return left.id < right.id end
    return left.priority < right.priority
  end)
  for _, migration in ipairs(migrations) do
    local succeeded, message = xpcall(migration.handler, function(errorMessage)
      return ("WhatevrOCD database migration '%s' failed: %s"):format(migration.id, tostring(errorMessage))
    end)
    if not succeeded then
      reportError(message)
      return false
    end
  end
  return true
end

function core:RegisterModule(moduleID, moduleDef)
  if type(moduleID) ~= "string" or moduleID == "" or type(moduleDef) ~= "table" then
    return
  end

  if self.modules[moduleID] then
    reportError(("WhatevrOCD duplicate module registration '%s'"):format(moduleID))
    return false
  end

  moduleDef.id = moduleID
  if moduleDef.defaultEnabled == nil then
    moduleDef.defaultEnabled = true
  end
  if moduleDef.showInModules == nil then
    moduleDef.showInModules = true
  end

  self.moduleOrder[#self.moduleOrder + 1] = moduleID
  self.modules[moduleID] = moduleDef
  return true
end

function core:GetRootCategory()
  return self.rootCategory
end

function core:IsModuleEnabled(moduleID)
  local db = WhatevrOCDDB
  if not (db and db.core and db.core.modulesEnabled) then
    return true
  end

  if db.core.modulesEnabled[moduleID] == nil then
    local moduleDef = self.modules[moduleID]
    return not moduleDef or moduleDef.defaultEnabled ~= false
  end

  return db.core.modulesEnabled[moduleID] == true
end

local function storeModuleEnabled(moduleID, moduleDef, enabled)
  WhatevrOCDDB.core.modulesEnabled[moduleID] = enabled ~= (moduleDef.defaultEnabled == true) and enabled or nil
end

function core:SetModuleEnabled(moduleID, enabled)
  ensureDatabaseContainers()
  local moduleDef = self.modules[moduleID]
  if not moduleDef then return false end
  enabled = enabled == true
  local settings = WhatevrOCDDB.core.modulesEnabled
  local previousStored = rawget(settings, moduleID)
  local previousEnabled = self:IsModuleEnabled(moduleID)
  if previousEnabled == enabled then return true end

  storeModuleEnabled(moduleID, moduleDef, enabled)
  local lifecycleMethod = enabled and moduleDef.OnEnable or moduleDef.OnDisable
  if type(lifecycleMethod) == "function" then
    local succeeded, errorMessage = xpcall(function()
      lifecycleMethod(moduleDef)
    end, function(message)
      return ("WhatevrOCD module '%s' failed to %s: %s"):format(
        moduleID, enabled and "enable" or "disable", tostring(message)
      )
    end)
    if not succeeded then
      settings[moduleID] = previousStored
      local rollbackMethod = enabled and moduleDef.OnDisable or moduleDef.OnEnable
      if type(rollbackMethod) == "function" then
        local rollbackSucceeded, rollbackError = xpcall(function()
          rollbackMethod(moduleDef)
        end, function(message)
          return ("WhatevrOCD module '%s' rollback failed: %s"):format(moduleID, tostring(message))
        end)
        if not rollbackSucceeded then reportError(rollbackError) end
      end
      moduleDef.runtimeEnabled = previousEnabled
      reportError(errorMessage)
      return false
    end
  end
  moduleDef.runtimeEnabled = enabled
  return true
end

local function normalizeModuleSettings()
  local settings = WhatevrOCDDB.core.modulesEnabled
  for moduleID, enabled in pairs(settings) do
    local moduleDef = core.modules[moduleID]
    if not moduleDef or type(enabled) ~= "boolean" or enabled == (moduleDef.defaultEnabled == true) then
      settings[moduleID] = nil
    end
  end
end

function core.SettingsHelpers:AddHeader(category, text)
  if not SettingsPanel or not SettingsPanel.GetLayout then return end
  local initializer
  if type(CreateSettingsListSectionHeaderInitializer) == "function" then
    initializer = CreateSettingsListSectionHeaderInitializer(text)
  elseif type(CreateSettingsListHeaderInitializer) == "function" then
    initializer = CreateSettingsListHeaderInitializer(text)
  end
  if initializer then SettingsPanel:GetLayout(category):AddInitializer(initializer) end
end

function core.SettingsHelpers:CanRegister(...)
  if not Settings then return false end
  for index = 1, select("#", ...) do
    if type(Settings[select(index, ...)]) ~= "function" then return false end
  end
  return true
end

function core.SettingsHelpers:RegisterProxy(category, id, valueType, label, default, getter, setter)
  if not self:CanRegister("RegisterProxySetting") then return nil end
  local settingDefault = default
  if valueType == Settings.VarType.Boolean then
    settingDefault = default and Settings.Default.True or Settings.Default.False
  end
  return Settings.RegisterProxySetting(category, id, valueType, label, settingDefault, getter, setter)
end

function core.SettingsHelpers:AddCheckbox(category, id, label, default, getter, setter, tooltip)
  if not self:CanRegister("RegisterProxySetting", "CreateCheckbox") then return nil end
  local setting = self:RegisterProxy(category, id, Settings.VarType.Boolean, label, default, getter, setter)
  return setting and Settings.CreateCheckbox(category, setting, tooltip), setting
end

function core.SettingsHelpers:AddSlider(category, id, label, default, getter, setter, minimum, maximum, step, tooltip)
  if not self:CanRegister("RegisterProxySetting", "CreateSlider", "CreateSliderOptions") then return nil end
  local setting = self:RegisterProxy(category, id, Settings.VarType.Number, label, default, getter, setter)
  if not setting then return nil end
  local options = Settings.CreateSliderOptions(minimum, maximum, step)
  return Settings.CreateSlider(category, setting, options, tooltip), setting
end

function core:AddSettingsSummary(category, text)
  if not category
    or type(text) ~= "string"
    or not Settings
    or not Settings.CreateElementInitializer
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return
  end

  -- Summary rows need their own frame pool. Reusing
  -- SettingsListSectionHeaderTemplate here and changing its font/anchors causes
  -- Blizzard to recycle those changes into ordinary section headers elsewhere.
  local initializer = Settings.CreateElementInitializer("WhatevrOCD_SettingsSummaryTemplate", { text = text })
  function initializer:GetExtent()
    return 90
  end
  function initializer:InitFrame(frame)
    if not frame.cbrHandles then
      frame.cbrHandles = Settings.CreateCallbackHandleContainer()
    end
    local title = frame and frame.Title
    if not title then
      return
    end

    title:SetText(self:GetData().text or "")
    title:SetFontObject(GameFontHighlightSmall)
    title:SetTextColor(1, 0.82, 0)
    title:SetJustifyH("LEFT")
    title:SetJustifyV("TOP")
    title:SetWordWrap(true)
    if title.SetNonSpaceWrap then
      title:SetNonSpaceWrap(true)
    end
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", 35, 0)
    title:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -20, 0)
  end

  SettingsPanel:GetLayout(category):AddInitializer(initializer)
end

local function createCoreSettingsPage()
  if not Settings
    or not Settings.RegisterVerticalLayoutCategory
    or not Settings.RegisterProxySetting
    or not Settings.CreateCheckbox then
    return
  end

  local category = Settings.RegisterVerticalLayoutCategory("WhatevrOCD")
  core.rootCategory = category

  core.SettingsHelpers:AddHeader(category, "Modules")

  local moduleIDs = {}
  for moduleID, moduleDef in pairs(core.modules) do
    if moduleDef.showInModules ~= false then
      moduleIDs[#moduleIDs + 1] = moduleID
    end
  end
  table.sort(moduleIDs, function(leftID, rightID)
    local leftName = (core.modules[leftID].name or leftID):lower()
    local rightName = (core.modules[rightID].name or rightID):lower()
    if leftName == rightName then
      return leftID < rightID
    end
    return leftName < rightName
  end)

  for _, moduleID in ipairs(moduleIDs) do
    local moduleDef = core.modules[moduleID]
    local settingModuleID = moduleID
    local settingModuleDef = moduleDef
    local setting = Settings.RegisterProxySetting(
      category,
      "WHATEVROCD_MODULE_" .. settingModuleID:upper(),
      Settings.VarType.Boolean,
      settingModuleDef.name or settingModuleID,
      settingModuleDef.defaultEnabled and Settings.Default.True or Settings.Default.False,
      function()
        return core:IsModuleEnabled(settingModuleID)
      end,
      function(value)
        core:SetModuleEnabled(settingModuleID, value)
      end
    )
    Settings.CreateCheckbox(category, setting, "Applies immediately.")
  end

  Settings.RegisterAddOnCategory(category)
  core:RegisterSlashSubcommand("settings", function()
    if Settings and Settings.OpenToCategory then
      Settings.OpenToCategory(category:GetID())
    end
  end)
end

local function enableModules()
  local registrationIndex = {}
  local moduleIDs = {}
  for index, moduleID in ipairs(core.moduleOrder) do
    if core.modules[moduleID] then
      registrationIndex[moduleID] = index
      moduleIDs[#moduleIDs + 1] = moduleID
    end
  end

  table.sort(moduleIDs, function(leftID, rightID)
    local left = core.modules[leftID]
    local right = core.modules[rightID]
    local leftPriority = tonumber(left.lifecyclePriority) or 100
    local rightPriority = tonumber(right.lifecyclePriority) or 100
    if leftPriority ~= rightPriority then return leftPriority < rightPriority end
    return registrationIndex[leftID] < registrationIndex[rightID]
  end)

  for _, moduleID in ipairs(moduleIDs) do
    local moduleDef = core.modules[moduleID]
    local enabled = core:IsModuleEnabled(moduleID)
    if enabled and type(moduleDef.OnEnable) == "function" then
      local succeeded, errorMessage = xpcall(function()
        moduleDef:OnEnable()
      end, function(message)
        return ("WhatevrOCD module '%s' failed to enable: %s"):format(moduleID, tostring(message))
      end)
      if not succeeded then
        storeModuleEnabled(moduleID, moduleDef, false)
        if type(moduleDef.OnDisable) == "function" then
          local cleanupSucceeded, cleanupError = xpcall(function()
            moduleDef:OnDisable()
          end, function(message)
            return ("WhatevrOCD module '%s' startup cleanup failed: %s"):format(moduleID, tostring(message))
          end)
          if not cleanupSucceeded then reportError(cleanupError) end
        end
        reportError(errorMessage)
        enabled = false
      end
    end
    moduleDef.runtimeEnabled = enabled
  end
end

local startup = CreateFrame("Frame")
startup:RegisterEvent("ADDON_LOADED")
startup:SetScript("OnEvent", function(self, _, loadedAddon)
  if loadedAddon ~= addonName then
    return
  end

  self:UnregisterEvent("ADDON_LOADED")
  ensureDatabaseContainers()
  if not runDatabaseMigrations() then return end
  pruneDatabases()
  normalizeModuleSettings()
  createCoreSettingsPage()
  enableModules()
end)
