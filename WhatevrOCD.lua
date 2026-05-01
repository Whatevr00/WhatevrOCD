local addonName, core = ...

core.modules = core.modules or {}

local function ensureCoreDB()
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.core = WhatevrOCDDB.core or {}
  WhatevrOCDDB.core.modulesEnabled = WhatevrOCDDB.core.modulesEnabled or {}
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

  if WhatevrOCDDB and WhatevrOCDDB.core and WhatevrOCDDB.core.modulesEnabled and WhatevrOCDDB.core.modulesEnabled[moduleID] == nil then
    WhatevrOCDDB.core.modulesEnabled[moduleID] = moduleDef.defaultEnabled == true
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

local function addHeader(category, text)
  if SettingsPanel and SettingsPanel.GetLayout and type(CreateSettingsListSectionHeaderInitializer) == "function" then
    local layout = SettingsPanel:GetLayout(category)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
  end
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
  table.sort(moduleIDs)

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
        WhatevrOCDDB.core.modulesEnabled[moduleID] = (value == true)
        if StaticPopup_Show then
          StaticPopup_Show("CONFIG_RL")
        end
      end
    )
    Settings.CreateCheckbox(category, setting, "Requires reload to apply module enable state.")
  end

  Settings.RegisterAddOnCategory(category)
end

local function enableModules()
  for moduleID, moduleDef in pairs(core.modules) do
    if core:IsModuleEnabled(moduleID) and type(moduleDef.OnEnable) == "function" then
      moduleDef:OnEnable()
    end
  end
end

local startup = CreateFrame("Frame")
startup:RegisterEvent("ADDON_LOADED")
startup:SetScript("OnEvent", function(_, _, loadedAddon)
  if loadedAddon ~= addonName then
    return
  end

  ensureCoreDB()
  createCoreSettingsPage()
  enableModules()
end)
