local addonName, core = ...

core.modules = core.modules or {}

local function ensureCoreDB()
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.core = WhatevrOCDDB.core or {}
end

function core:RegisterModule(moduleID, moduleDef)
  if type(moduleID) ~= "string" or moduleID == "" or type(moduleDef) ~= "table" then
    return
  end

  moduleDef.id = moduleID
  self.modules[moduleID] = moduleDef
end

function core:GetRootCategory()
  return self.rootCategory
end

local function addHeader(category, text)
  if SettingsPanel and SettingsPanel.GetLayout and type(CreateSettingsListSectionHeaderInitializer) == "function" then
    local layout = SettingsPanel:GetLayout(category)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
  end
end

local function createCoreSettingsPage()
  if not Settings or not Settings.RegisterVerticalLayoutCategory then
    return
  end

  local category = Settings.RegisterVerticalLayoutCategory("WhatevrOCD")
  core.rootCategory = category

  addHeader(category, "Core")

  Settings.RegisterAddOnCategory(category)
end

local function enableModules()
  for _, moduleDef in pairs(core.modules) do
    if type(moduleDef.OnEnable) == "function" then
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
