local addonName, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel

core.modules = core.modules or {}
core.moduleOrder = core.moduleOrder or {}
core.databaseMigrations = core.databaseMigrations or {}
core.slashSubcommands = core.slashSubcommands or {}
core.generalSettings = core.generalSettings or {}
core.inventoryBatchListeners = core.inventoryBatchListeners or {}
core.SettingsHelpers = core.SettingsHelpers or {}
core.databaseRootKeys = core.databaseRootKeys or { account = {}, character = {} }

local inventoryBatchOwners = {}
local orderedInventoryBatchListeners
local baganatorFullRefresh = false
local baganatorRefreshReasons = {}
local deferredCallbacks = {}
local deferredOwners = {}
local optionalRegistrations = {}
local optionalRegistrationFrame
local protectedErrors = {}

local function reportError(message)
  local errorHandler = geterrorhandler and geterrorhandler()
  if type(errorHandler) == "function" then errorHandler(message) end
end

local IsSecretValue = issecretvalue or function() return false end

function core.IsUsableObject(object)
  if not object or IsSecretValue(object) then return false end
  local succeeded, method = pcall(function() return object.IsForbidden end)
  if not succeeded then return false end
  if type(method) == "function" then
    local checked, forbidden = pcall(method, object)
    if not checked or IsSecretValue(forbidden) or forbidden == true then return false end
  end
  return true
end

function core.SafeMethod(object, methodName, ...)
  if not core.IsUsableObject(object) then return false end
  local succeeded, method = pcall(function() return object[methodName] end)
  if not succeeded or type(method) ~= "function" then return false end
  return core.SafeCall(method, object, ...)
end

function core.SafeCall(callback, ...)
  if type(callback) ~= "function" then return false end
  local succeeded, first, second, third, fourth, fifth, sixth, seventh, eighth = pcall(callback, ...)
  if not succeeded then return false, first end
  if IsSecretValue(first) or IsSecretValue(second) or IsSecretValue(third) or IsSecretValue(fourth)
    or IsSecretValue(fifth) or IsSecretValue(sixth) or IsSecretValue(seventh) or IsSecretValue(eighth) then
    return false, "secret value"
  end
  return true, first, second, third, fourth, fifth, sixth, seventh, eighth
end

function core.SafeField(object, field)
  if not core.IsUsableObject(object) then return false end
  local succeeded, value = pcall(function() return object[field] end)
  if not succeeded or IsSecretValue(value) then return false end
  return true, value
end

-- Value readers omit the success flag for callers that use nil as a fallback.
function core.SafeCallValues(callback, ...)
  local succeeded, first, second, third, fourth, fifth, sixth, seventh, eighth = core.SafeCall(callback, ...)
  if not succeeded then return nil end
  return first, second, third, fourth, fifth, sixth, seventh, eighth
end

function core.SafeFieldValue(object, field)
  local succeeded, value = core.SafeField(object, field)
  if not succeeded then return nil end
  return value
end

local function PackResults(...)
  return { n=select("#", ...), ... }
end

-- Enumeration APIs can return more than the eight values used by SafeCall.
function core.SafeMethodResults(object, methodName)
  if not core.IsUsableObject(object) then return false end
  local read, method = core.SafeField(object, methodName)
  if not read or type(method) ~= "function" then return false end
  local succeeded, results = pcall(function() return PackResults(method(object)) end)
  if not succeeded then return false, results end
  for index = 1, results.n do
    if IsSecretValue(results[index]) then return false, "secret value" end
  end
  return true, results
end

function core:RunProtected(key, label, callback)
  if type(key) ~= "string" or key == "" or type(label) ~= "string" or label == ""
    or type(callback) ~= "function" then return false, "invalid protected callback" end
  local succeeded, first, second, third, fourth, fifth, sixth, seventh, eighth = xpcall(callback, function(reason)
    return tostring(reason) .. (debugstack and ("\n" .. debugstack(2, 20, 20)) or "")
  end)
  if succeeded then
    protectedErrors[key] = nil
    return true, first, second, third, fourth, fifth, sixth, seventh, eighth
  end
  if not protectedErrors[key] then
    protectedErrors[key] = true
    reportError(("WhatevrOCD %s failed: %s"):format(label, tostring(first)))
  end
  return false, first
end

function core:Print(message, context)
  local label = context and ("WhatevrOCD " .. context) or "WhatevrOCD"
  print(("|cff80c0ff%s|r: %s"):format(label, tostring(message)))
end

function core:PrintWarning(message, context)
  local label = context and ("WhatevrOCD " .. context) or "WhatevrOCD"
  print(("|cffffcc00%s|r: %s"):format(label, tostring(message)))
end

function core:PrintError(message, context)
  local label = context and ("WhatevrOCD " .. context) or "WhatevrOCD"
  print(("|cffff6060%s|r: %s"):format(label, tostring(message)))
end

local function RemoveDeferred(key)
  local pending = deferredCallbacks[key]
  if not pending then return end
  deferredCallbacks[key] = nil
  if pending.owner and deferredOwners[pending.owner] then
    deferredOwners[pending.owner][key] = nil
    if not next(deferredOwners[pending.owner]) then deferredOwners[pending.owner] = nil end
  end
end

function core:Defer(key, delay, callback, owner)
  if type(key) ~= "string" or key == "" or type(callback) ~= "function"
    or (owner ~= nil and (type(owner) ~= "string" or owner == "")) then
    reportError(("WhatevrOCD invalid deferred callback '%s'"):format(tostring(key)))
    return false
  end
  delay = tonumber(delay) or 0
  if delay ~= delay or delay == math.huge or delay == -math.huge then
    reportError(("WhatevrOCD invalid delay for deferred callback '%s'"):format(key))
    return false
  end
  delay = math.max(0, delay)
  local pending = deferredCallbacks[key]
  if pending then
    if pending.owner ~= owner then
      if pending.owner and deferredOwners[pending.owner] then
        deferredOwners[pending.owner][key] = nil
        if not next(deferredOwners[pending.owner]) then deferredOwners[pending.owner] = nil end
      end
      pending.owner = owner
      if owner then deferredOwners[owner] = deferredOwners[owner] or {}; deferredOwners[owner][key] = true end
    end
    pending.callback = callback
    return true
  end
  pending = { callback=callback, owner=owner }
  deferredCallbacks[key] = pending
  if owner then deferredOwners[owner] = deferredOwners[owner] or {}; deferredOwners[owner][key] = true end
  C_Timer.After(delay, function()
    if deferredCallbacks[key] ~= pending then return end
    RemoveDeferred(key)
    core:RunProtected("deferred." .. key, "deferred callback '" .. key .. "'", pending.callback)
  end)
  return true
end

function core:CancelDeferred(key)
  if type(key) ~= "string" or deferredCallbacks[key] == nil then return false end
  RemoveDeferred(key)
  return true
end


function core:CancelDeferredOwner(owner)
  local keys = deferredOwners[owner]
  if not keys then return 0 end
  local snapshot = {}
  for key in pairs(keys) do snapshot[#snapshot + 1] = key end
  for _, key in ipairs(snapshot) do RemoveDeferred(key) end
  return #snapshot
end

local function AttemptOptionalRegistration(id, entry)
  local succeeded, completeOrMessage = xpcall(entry.callback, function(reason)
    return ("WhatevrOCD optional registration '%s' failed: %s"):format(id, tostring(reason))
  end)
  if succeeded and completeOrMessage == true then
    optionalRegistrations[id] = nil
    return true
  end
  if not succeeded then
    entry.blocked = true
    if not entry.errorReported then
      entry.errorReported = true
      reportError(completeOrMessage)
    end
  else
    entry.blocked = false
    entry.errorReported = false
  end
  return false
end

local function HasPendingOptionalRegistrations()
  return next(optionalRegistrations) ~= nil
end

local function RefreshOptionalRegistrationEvents()
  if not optionalRegistrationFrame then return end
  optionalRegistrationFrame:UnregisterAllEvents()
  if HasPendingOptionalRegistrations() then
    optionalRegistrationFrame:RegisterEvent("ADDON_LOADED")
    optionalRegistrationFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
  end
end

function core:RetryOptionalRegistrations(includeBlocked)
  local pending = {}
  for id, entry in pairs(optionalRegistrations) do pending[#pending + 1] = { id=id, entry=entry } end
  table.sort(pending, function(left, right)
    if left.entry.priority ~= right.entry.priority then return left.entry.priority < right.entry.priority end
    return left.id < right.id
  end)
  for _, registration in ipairs(pending) do
    if optionalRegistrations[registration.id] == registration.entry then
      if includeBlocked then registration.entry.blocked = false end
      if not registration.entry.blocked then
        AttemptOptionalRegistration(registration.id, registration.entry)
      end
    end
  end
  RefreshOptionalRegistrationEvents()
  return not next(optionalRegistrations)
end

function core:TryOptionalRegistration(id, callback, priority)
  if type(id) ~= "string" or id == "" or type(callback) ~= "function" then return false end
  local entry = optionalRegistrations[id]
  if not entry then
    entry = { callback=callback, priority=tonumber(priority) or 100 }
    optionalRegistrations[id] = entry
  else
    entry.callback = callback
    entry.priority = tonumber(priority) or entry.priority
  end
  local complete = not entry.blocked and AttemptOptionalRegistration(id, entry) or false
  if complete then
    RefreshOptionalRegistrationEvents()
  else
    if not optionalRegistrationFrame then
      optionalRegistrationFrame = CreateFrame("Frame")
      optionalRegistrationFrame:SetScript("OnEvent", function(_, event, loadedAddon)
        if event == "ADDON_LOADED" and loadedAddon ~= "Blizzard_Settings" then return end
        core:Defer("core.optionalRegistrations", 0,
          function() core:RetryOptionalRegistrations(true) end, "core")
      end)
    end
    RefreshOptionalRegistrationEvents()
  end
  return complete
end

local function registerUnique(registry, kind, id, value)
  if registry[id] ~= nil then
    reportError(("WhatevrOCD duplicate %s registration '%s'"):format(kind, tostring(id)))
    return false
  end
  registry[id] = value
  return true
end

function core:ParseItemID(value)
  if type(value) == "number" then
    if IsSecretValue(value) or value ~= value or value == math.huge or value == -math.huge then return nil end
    value = math.floor(value)
    return value > 0 and value or nil
  end
  if type(value) ~= "string" or IsSecretValue(value) then return nil end
  local itemID = tonumber(value:match("|Hitem:(%d+):") or value:match("item:(%d+)") or value:match("^%s*(%d+)%s*$"))
  return itemID and itemID > 0 and itemID < math.huge and math.floor(itemID) or nil
end

-- Saved sets use numeric IDs and true values; repair them in place.
function core:ValidateItemSet(value)
  if type(value) ~= "table" then return {} end
  for itemID, selected in pairs(value) do
    if type(itemID) ~= "number" or self:ParseItemID(itemID) ~= itemID or selected ~= true then
      value[itemID] = nil
    end
  end
  return value
end

function core:RegisterInventoryBatchListener(id, handler)
  if type(id) ~= "string" or id == "" or type(handler) ~= "function" then return end
  local registered = registerUnique(self.inventoryBatchListeners, "inventory batch listener", id, handler)
  if registered then orderedInventoryBatchListeners = nil end
  return registered
end

function core:UnregisterInventoryBatchListener(id, handler)
  if type(id) ~= "string" or (handler ~= nil and self.inventoryBatchListeners[id] ~= handler) then return false end
  if self.inventoryBatchListeners[id] == nil then return false end
  self.inventoryBatchListeners[id] = nil
  orderedInventoryBatchListeners = nil
  return true
end

function core:IsInventoryBatchActive()
  return next(inventoryBatchOwners) ~= nil
end

local function notifyInventoryBatchListeners(active)
  if not orderedInventoryBatchListeners then
    orderedInventoryBatchListeners = {}
    for id, handler in pairs(core.inventoryBatchListeners) do
      orderedInventoryBatchListeners[#orderedInventoryBatchListeners + 1] = { id=id, handler=handler }
    end
    table.sort(orderedInventoryBatchListeners, function(left, right) return left.id < right.id end)
  end
  for _, listener in ipairs(orderedInventoryBatchListeners) do
    local id, handler = listener.id, listener.handler
    core:RunProtected("inventoryListener." .. id, "inventory listener '" .. id .. "'", function() handler(active) end)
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
  self:Defer("core.baganatorRefresh", 0.05, function()
    local fullRefresh = baganatorFullRefresh
    local reasons = {}
    for refreshReason in pairs(baganatorRefreshReasons) do reasons[#reasons + 1] = refreshReason end
    table.sort(reasons, function(left, right)
      local leftText, rightText = tostring(left), tostring(right)
      if leftText == rightText then return type(left) < type(right) end
      return leftText < rightText
    end)
    baganatorFullRefresh = false
    for _, refreshReason in ipairs(reasons) do baganatorRefreshReasons[refreshReason] = nil end
    local function RestoreRequest()
      baganatorFullRefresh = baganatorFullRefresh or fullRefresh
      for _, refreshReason in ipairs(reasons) do baganatorRefreshReasons[refreshReason] = true end
    end
    local api = Baganator and Baganator.API
    if not api or type(api.RequestItemButtonsRefresh) ~= "function" then RestoreRequest(); return end
    local succeeded
    if fullRefresh or #reasons == 0 then
      succeeded = pcall(api.RequestItemButtonsRefresh)
    else
      succeeded = pcall(api.RequestItemButtonsRefresh, reasons)
    end
    if not succeeded then RestoreRequest() end
  end, "core")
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
  if type(definition) ~= "table"
    or type(definition.id) ~= "string" or definition.id == ""
    or type(definition.label) ~= "string" or definition.label == ""
    or type(definition.default) ~= "boolean"
    or type(definition.get) ~= "function"
    or type(definition.set) ~= "function"
    or (definition.order ~= nil and type(definition.order) ~= "number")
    or (definition.settingsSection ~= nil and definition.settingsCategory == nil)
    or (definition.settingsCategory ~= nil and (type(definition.settingsCategory) ~= "string" or definition.settingsCategory == ""))
    or (definition.settingsSection ~= nil and (type(definition.settingsSection) ~= "string" or definition.settingsSection == "")) then
    reportError("WhatevrOCD invalid general setting registration '" .. tostring(type(definition) == "table" and definition.id or nil) .. "'")
    return false
  end
  return registerUnique(self.generalSettings, "general setting", definition.id, definition)
end

function core:RegisterDatabaseRootKey(scope, key)
  local registry = self.databaseRootKeys[scope]
  if not registry or type(key) ~= "string" or key == "" then return false end
  return registerUnique(registry, scope .. " database root", key, true)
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
  core:Print("Available commands: " .. table.concat(commands, ", "))
end

SlashCmdList.WHATEVROCD = dispatchWhatCommand

function core:PruneDatabaseTable(database, allowedKeys)
  if type(database) ~= "table" or type(allowedKeys) ~= "table" then return end
  for key in pairs(database) do
    -- A defaults table may declare a valid setting with a false default.
    if allowedKeys[key] == nil then database[key] = nil end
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
  if type(moduleID) ~= "string" or moduleID == "" or type(moduleDef) ~= "table"
    or type(moduleDef.name) ~= "string" or moduleDef.name == ""
    or (moduleDef.defaultEnabled ~= nil and type(moduleDef.defaultEnabled) ~= "boolean")
    or (moduleDef.showInModules ~= nil and type(moduleDef.showInModules) ~= "boolean")
    or (moduleDef.lifecyclePriority ~= nil and type(moduleDef.lifecyclePriority) ~= "number")
    or (moduleDef.OnEnable ~= nil and type(moduleDef.OnEnable) ~= "function")
    or (moduleDef.OnDisable ~= nil and type(moduleDef.OnDisable) ~= "function") then
    reportError(("WhatevrOCD invalid module registration '%s'"):format(tostring(moduleID)))
    return false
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
  if enabled == (moduleDef.defaultEnabled == true) then
    WhatevrOCDDB.core.modulesEnabled[moduleID] = nil
  else
    WhatevrOCDDB.core.modulesEnabled[moduleID] = enabled
  end
end

function core:SetModuleEnabled(moduleID, enabled)
  ensureDatabaseContainers()
  local moduleDef = self.modules[moduleID]
  if not moduleDef then return false end
  enabled = enabled == true
  local settings = WhatevrOCDDB.core.modulesEnabled
  local previousStored = rawget(settings, moduleID)
  local previousEnabled = self:IsModuleEnabled(moduleID)
  local previousRuntimeEnabled = moduleDef.runtimeEnabled == true
  if previousEnabled == enabled and previousRuntimeEnabled == enabled then return true end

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
      moduleDef.runtimeEnabled = previousRuntimeEnabled
      reportError(errorMessage)
      return false
    end
  end
  moduleDef.runtimeEnabled = enabled
  moduleDef.startupFailed = nil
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
  if Settings.CreateHeader then return Settings.CreateHeader(category, text) end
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

local function LayoutButtonRow(frame)
  local controls = frame.whatevrButtonRow
  if not controls then return end
  local width = frame:GetWidth()
  if not width or width <= 0 then return end
  controls.left:ClearAllPoints(); controls.right:ClearAllPoints(); controls.hint:ClearAllPoints()
  if controls.right:IsShown() then
    local buttonWidth = math.max(120, (width - 48) / 2)
    controls.left:SetPoint("LEFT", 16, 0); controls.left:SetSize(buttonWidth, 30)
    controls.right:SetPoint("RIGHT", -16, 0); controls.right:SetSize(buttonWidth, 30)
  else
    controls.left:SetPoint("LEFT", 16, 0); controls.left:SetSize(math.min(230, width - 32), 30)
    controls.hint:SetPoint("LEFT", controls.left, "RIGHT", 16, 0); controls.hint:SetPoint("RIGHT", -16, 0)
  end
end

local function InitializeButtonRow(frame, data)
  if not frame.cbrHandles then frame.cbrHandles = Settings.CreateCallbackHandleContainer() end
  local controls = frame.whatevrButtonRow
  if not controls then
    controls = {}
    frame.whatevrButtonRow = controls
    controls.left = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
    controls.right = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
    controls.hint = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    controls.hint:SetJustifyH("LEFT")
    frame:HookScript("OnSizeChanged", LayoutButtonRow)
  end
  controls.left:SetText(data.leftText or ""); controls.left:SetScript("OnClick", data.leftCallback); controls.left:SetShown(data.leftText ~= nil)
  controls.right:SetText(data.rightText or ""); controls.right:SetScript("OnClick", data.rightCallback); controls.right:SetShown(data.rightText ~= nil)
  for _, side in ipairs({ "left", "right" }) do
    local predicate = data[side .. "Enabled"]
    if predicate ~= nil then
      local enabled = type(predicate) == "function" and predicate() == true or predicate == true
      if controls[side]:IsEnabled() ~= enabled then controls[side]:SetEnabled(enabled) end
    end
  end
  controls.hint:SetText(data.hint or ""); controls.hint:SetShown(data.hint ~= nil)
  LayoutButtonRow(frame)
end

function core.SettingsHelpers:AddButtonRow(category, data, extent)
  if not category or type(data) ~= "table" or not self:CanRegister("CreateElementInitializer")
    or not SettingsPanel or not SettingsPanel.GetLayout then return end
  local initializer = Settings.CreateElementInitializer("WhatevrOCD_SettingsButtonRowTemplate", data)
  function initializer:GetExtent() return extent or 38 end
  function initializer:InitFrame(frame) InitializeButtonRow(frame, self:GetData()) end
  SettingsPanel:GetLayout(category):AddInitializer(initializer)
  return initializer
end

function core:AddSettingsSummary(category, text)
  if not category
    or (type(text) ~= "string" and type(text) ~= "function")
    or not Settings
    or not Settings.CreateElementInitializer
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return
  end

  -- Summary rows need their own frame pool. Reusing
  -- SettingsListSectionHeaderTemplate here and changing its font/anchors causes
  -- Blizzard to recycle those changes into ordinary section headers elsewhere.
  local initializer = Settings.CreateElementInitializer("WhatevrOCD_SettingsSummaryTemplate", { text = text, dynamicHeight = type(text) == "function" })
  function initializer:GetExtent()
    return self.extent or 90
  end
  function initializer:InitFrame(frame)
    if not frame.cbrHandles then
      frame.cbrHandles = Settings.CreateCallbackHandleContainer()
    end
    local title = frame and frame.Title
    if not title then
      return
    end

    local value = self:GetData().text
    if type(value) == "function" then value = value() end
    title:SetText(value or "")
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
    if self:GetData().dynamicHeight then
      title:SetWidth(math.max(40, frame:GetWidth() - 55))
      self.extent = math.max(36, title:GetStringHeight() + 12)
      frame:SetHeight(self.extent)
    end
  end

  SettingsPanel:GetLayout(category):AddInitializer(initializer)
  return initializer
end

function core.SettingsHelpers:AddCheckboxRow(category, entries)
  if not category or not self:CanRegister("CreateElementInitializer") or not SettingsPanel or not SettingsPanel.GetLayout then return end
  local options = {}
  for _, entry in ipairs(entries) do
    local setting = self:RegisterProxy(category, entry.id, Settings.VarType.Boolean, entry.label, false, entry.get, entry.set)
    if not setting then return end
    options[#options + 1] = { setting = setting }
  end
  if #options == 0 then return end
  local row = Settings.CreateElementInitializer("WhatevrOCD_SettingsButtonRowTemplate", { options = options, dynamicHeight = true })
  function row:GetExtent() return self.extent or 38 end
  function row:InitFrame(frame)
    if frame.Title then frame.Title:Hide() end
    frame.whatevrCheckboxRow = frame.whatevrCheckboxRow or {}
    local width = math.max(160, frame:GetWidth() - 32)
    local columns = math.min(#options, math.max(1, math.floor(width / 165)))
    local cellWidth = width / columns
    for index, option in ipairs(options) do
      local control = frame.whatevrCheckboxRow[index]
      if not control then
        local setting = option.setting
        control = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
        control:SetSize(30, 30)
        control.label = control:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        control.label:SetPoint("TOPLEFT", 32, -7); control.label:SetJustifyH("LEFT"); control.label:SetWordWrap(true)
        control.label:SetText(setting.label)
        control.hit = CreateFrame("Button", nil, frame)
        control.hit:SetScript("OnClick", function() if row:IsEnabled() then setting:SetValue(not setting:GetValue()) end end)
        control:SetScript("OnClick", function(self) if row:IsEnabled() then setting:SetValue(self:GetChecked() == true) end end)
        frame.whatevrCheckboxRow[index] = control
      end
      control:ClearAllPoints(); control:SetPoint("TOPLEFT", 16 + ((index - 1) % columns) * cellWidth, -math.floor((index - 1) / columns) * 38)
      control.label:SetWidth(math.max(40, cellWidth - 36))
      control.hit:ClearAllPoints(); control.hit:SetPoint("TOPLEFT", control, "TOPRIGHT", 0, 0); control.hit:SetSize(cellWidth - 32, 34)
      local enabled, checked = row:IsEnabled() == true, option.setting:GetValue() == true
      if control:IsEnabled() ~= enabled then control:SetEnabled(enabled) end
      if control.hit:IsEnabled() ~= enabled then control.hit:SetEnabled(enabled) end
      if control:GetChecked() ~= checked then control:SetChecked(checked) end
    end
    self.extent = math.ceil(#options / columns) * 38
    frame:SetHeight(self.extent)
  end
  SettingsPanel:GetLayout(category):AddInitializer(row)
  return row
end

local coreSettingsCategory
local settingsSlashRegistered = false
local function OpenCoreSettings()
  local category = coreSettingsCategory
  if category and Settings and Settings.OpenToCategory then Settings.OpenToCategory(category:GetID()) end
end

local function createCoreSettingsPage()
  if coreSettingsCategory then
    if not settingsSlashRegistered then settingsSlashRegistered = core:RegisterSlashSubcommand("settings", OpenCoreSettings) == true end
    return coreSettingsCategory
  end
  if not core.SettingsHelpers:CanRegister(
    "RegisterVerticalLayoutCategory", "RegisterProxySetting", "CreateCheckbox", "RegisterAddOnCategory"
  ) then
    return
  end

  local category = Settings.RegisterVerticalLayoutCategory("WhatevrOCD")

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
    local description = settingModuleDef.description or "Controls this module."
    Settings.CreateCheckbox(category, setting,
      description .. " Changes apply immediately; disable temporarily if a game update breaks compatibility.")
  end

  Settings.RegisterAddOnCategory(category)
  coreSettingsCategory = category
  core.rootCategory = category
  settingsSlashRegistered = core:RegisterSlashSubcommand("settings", OpenCoreSettings) == true
  return category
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
        if type(moduleDef.OnDisable) == "function" then
          local cleanupSucceeded, cleanupError = xpcall(function()
            moduleDef:OnDisable()
          end, function(message)
            return ("WhatevrOCD module '%s' startup cleanup failed: %s"):format(moduleID, tostring(message))
          end)
          if not cleanupSucceeded then reportError(cleanupError) end
        end
        reportError(errorMessage)
        moduleDef.startupFailed = errorMessage
        enabled = false
      else
        moduleDef.startupFailed = nil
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
  core:RunProtected("core.startup", "startup", function()
    ensureDatabaseContainers()
    if not runDatabaseMigrations() then return end
    pruneDatabases()
    normalizeModuleSettings()
    core:TryOptionalRegistration("core.settings", function() return createCoreSettingsPage() ~= nil end, 0)
    enableModules()
  end)
end)
