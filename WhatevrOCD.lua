local addonName, core = ...

core.modules = core.modules or {}
core.slashSubcommands = core.slashSubcommands or {}
core.generalSettings = core.generalSettings or {}
core.inventoryBatchListeners = core.inventoryBatchListeners or {}

local inventoryBatchOwners = {}
local baganatorRefreshQueued = false
local baganatorFullRefresh = false
local baganatorRefreshReasons = {}

function core:RegisterInventoryBatchListener(id, handler)
  if type(id) ~= "string" or id == "" or type(handler) ~= "function" then return end
  self.inventoryBatchListeners[id] = handler
end

function core:IsInventoryBatchActive()
  return next(inventoryBatchOwners) ~= nil
end

local function notifyInventoryBatchListeners(active)
  for _, handler in pairs(core.inventoryBatchListeners) do
    local succeeded, message = pcall(handler, active)
    if not succeeded and geterrorhandler then
      local errorHandler = geterrorhandler()
      if type(errorHandler) == "function" then errorHandler(message) end
    end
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

function core:SetInventoryBatchActive(active)
  if active then self:BeginInventoryBatch("legacy") else self:EndInventoryBatch("legacy") end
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
  self.slashSubcommands[command:lower()] = handler
end

function core:RegisterGeneralSetting(definition)
  if type(definition) ~= "table" or type(definition.id) ~= "string" or definition.id == "" then
    return
  end
  self.generalSettings[definition.id] = definition
end

SLASH_WHATEVROCD1 = "/what"

local function dispatchWhatCommand(message)
  local command = type(message) == "string" and message:match("^%s*(%S+)") or nil
  command = command and command:lower() or ""
  local handler = core.slashSubcommands[command]
  if handler then
    handler(message)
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

local ACCOUNT_DATABASE_KEYS = {
  actionBarTweaks=true,
  auctionHouse=true,
  autoQuest=true,
  bankDeposits=true,
  characterSheet=true,
  convenience=true,
  automation=true,
  blizzardUI=true,
  combatIndicators=true,
  mapTools=true,
  integrations=true,
  core=true,
  damageMeter=true,
  favoriteContacts=true,
  friendNotes=true,
  junkSeller=true,
  paragonReputation=true,
  petReminderState=true,
  potionMacros=true,
  rightClickModifier=true,
  stackTracker=true,
  tooltipID=true,
  worldQuests=true,
}

local CHARACTER_DATABASE_KEYS = {
  bankDeposits=true,
  currency=true,
  junkSeller=true,
  restocking=true,
}

local function ensureCoreDB()
  WhatevrOCDDB = type(WhatevrOCDDB) == "table" and WhatevrOCDDB or {}
  WhatevrOCDCharDB = type(WhatevrOCDCharDB) == "table" and WhatevrOCDCharDB or {}
  core:PruneDatabaseTable(WhatevrOCDDB, ACCOUNT_DATABASE_KEYS)
  core:PruneDatabaseTable(WhatevrOCDCharDB, CHARACTER_DATABASE_KEYS)
  core:PruneDatabaseTable(WhatevrOCDDB.favoriteContacts, { version=true, realms=true })
  WhatevrOCDDB.core = type(WhatevrOCDDB.core) == "table" and WhatevrOCDDB.core or {}
  WhatevrOCDDB.core.modulesEnabled = type(WhatevrOCDDB.core.modulesEnabled) == "table"
    and WhatevrOCDDB.core.modulesEnabled or {}
  core:PruneDatabaseTable(WhatevrOCDDB.core, { modulesEnabled = true, featureDomainsMigrationVersion = true })
end

function core:RegisterModule(moduleID, moduleDef)
  if type(moduleID) ~= "string" or moduleID == "" or type(moduleDef) ~= "table" then
    return
  end

  moduleDef.id = moduleID
  if moduleDef.defaultEnabled == nil then
    moduleDef.defaultEnabled = true
  end
  if moduleDef.showInModules == nil then
    moduleDef.showInModules = true
  end

  self.modules[moduleID] = moduleDef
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

function core:SetModuleEnabled(moduleID, enabled)
  ensureCoreDB()
  local moduleDef = self.modules[moduleID]
  if not moduleDef then return false end
  enabled = enabled == true
  WhatevrOCDDB.core.modulesEnabled[moduleID] = enabled ~= (moduleDef.defaultEnabled == true) and enabled or nil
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

local function addHeader(category, text)
  if SettingsPanel and SettingsPanel.GetLayout and type(CreateSettingsListSectionHeaderInitializer) == "function" then
    local layout = SettingsPanel:GetLayout(category)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
  end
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

  addHeader(category, "Modules")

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
    local setting = Settings.RegisterProxySetting(
      category,
      "WHATEVROCD_MODULE_" .. moduleID:upper(),
      Settings.VarType.Boolean,
      moduleDef.name or moduleID,
      moduleDef.defaultEnabled and Settings.Default.True or Settings.Default.False,
      function()
        return core:IsModuleEnabled(moduleID)
      end,
      function(value)
        core:SetModuleEnabled(moduleID, value)
        if StaticPopup_Show then
          StaticPopup_Show("CONFIG_RL")
        end
      end
    )
    Settings.CreateCheckbox(category, setting, "Requires reload to apply module enable state.")
  end

  Settings.RegisterAddOnCategory(category)
  core:RegisterSlashSubcommand("settings", function()
    if Settings and Settings.OpenToCategory then
      Settings.OpenToCategory(category:GetID())
    end
  end)
end

local function enableModules()
  local moduleIDs = {}
  for moduleID in pairs(core.modules) do
    moduleIDs[#moduleIDs + 1] = moduleID
  end

  table.sort(moduleIDs, function(leftID, rightID)
    local left = core.modules[leftID]
    local right = core.modules[rightID]
    local leftIsGeneral = leftID == "general"
    local rightIsGeneral = rightID == "general"

    if leftIsGeneral ~= rightIsGeneral then
      return leftIsGeneral
    end

    local leftName = (left.settingsName or left.name or leftID):lower()
    local rightName = (right.settingsName or right.name or rightID):lower()
    if leftName == rightName then
      return leftID < rightID
    end
    return leftName < rightName
  end)

  for _, moduleID in ipairs(moduleIDs) do
    local moduleDef = core.modules[moduleID]
    local enabled = core:IsModuleEnabled(moduleID)
    local lifecycleMethod = enabled and moduleDef.OnEnable or moduleDef.OnDisable
    if type(lifecycleMethod) == "function" then
      local succeeded, errorMessage = xpcall(function()
        lifecycleMethod(moduleDef)
      end, function(message)
        return ("WhatevrOCD module '%s' failed to %s: %s"):format(
          moduleID,
          enabled and "enable" or "disable",
          tostring(message)
        )
      end)
      if not succeeded then
        local errorHandler = geterrorhandler and geterrorhandler()
        if type(errorHandler) == "function" then
          errorHandler(errorMessage)
        end
      end
    end
  end
end

local startup = CreateFrame("Frame")
startup:RegisterEvent("ADDON_LOADED")
startup:SetScript("OnEvent", function(self, _, loadedAddon)
  if loadedAddon ~= addonName then
    return
  end

  self:UnregisterEvent("ADDON_LOADED")
  ensureCoreDB()
  normalizeModuleSettings()
  createCoreSettingsPage()
  enableModules()
end)
