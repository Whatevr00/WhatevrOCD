-- WhatevrGeneral.lua
-- Composes the unified General Settings page from feature-owned definitions.

local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel

local SECTION_ORDER = {
  Features = 1,
  ["Auction House"] = 2,
  ["Additional Settings"] = 3,
}
local settingsRegistered = false

local function CreateBooleanSetting(category, definition)
  core.SettingsHelpers:AddCheckbox(
    category,definition.id,definition.label,definition.default,definition.get,definition.set,definition.tooltip
  )
end

local function SortedDefinitions()
  local definitions = {}
  for _, definition in pairs(core.generalSettings) do
    definitions[#definitions + 1] = definition
  end
  table.sort(definitions, function(left, right)
    local leftSection = SECTION_ORDER[left.section or "Features"] or 99
    local rightSection = SECTION_ORDER[right.section or "Features"] or 99
    if leftSection ~= rightSection then return leftSection < rightSection end
    local leftOrder, rightOrder = left.order or 100, right.order or 100
    if leftOrder ~= rightOrder then return leftOrder < rightOrder end
    return (left.label or left.id):lower() < (right.label or right.id):lower()
  end)
  return definitions
end

local function CreateSettingsPanel()
  if settingsRegistered then return true end
  if not core.SettingsHelpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox", "RegisterAddOnCategory"
    )
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return false
  end

  local rootCategory = core.GetRootCategory and core:GetRootCategory()
  if not rootCategory then return false end

  local definitions = {}
  for _, definition in ipairs(SortedDefinitions()) do
    if not definition.settingsCategory and (type(definition.visible) ~= "function" or definition.visible()) then
      definitions[#definitions + 1] = definition
    end
  end
  if #definitions == 0 then return false end

  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "General")
  local currentSection
  for _, definition in ipairs(definitions) do
    local section = definition.section or "Features"
    if section ~= currentSection then
      currentSection = section
      core.SettingsHelpers:AddHeader(category, section)
    end
    if type(definition.create) == "function" then
      definition.create(category)
    else
      CreateBooleanSetting(category, definition)
    end
  end
  Settings.RegisterAddOnCategory(category)
  settingsRegistered = true
  return true
end

local module = {
  id = "general",
  name = "General",
  defaultEnabled = true,
  showInModules = false,
  lifecyclePriority = 0,
}

function module:OnEnable()
  core:TryOptionalRegistration("settings.general", CreateSettingsPanel, 10)
end

core:RegisterModule(module.id, module)
