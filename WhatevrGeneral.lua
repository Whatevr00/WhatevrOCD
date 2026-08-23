-- WhatevrGeneral.lua
-- Composes the unified General Settings page from feature-owned definitions.

local _, core = ...

local SECTION_ORDER = {
  Features = 1,
  ["Auction House"] = 2,
  ["Additional Settings"] = 3,
}

local function AddHeader(category, text)
  local layout = SettingsPanel:GetLayout(category)
  if type(CreateSettingsListSectionHeaderInitializer) == "function" then
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
  elseif type(CreateSettingsListHeaderInitializer) == "function" then
    layout:AddInitializer(CreateSettingsListHeaderInitializer(text))
  end
end

local function CreateBooleanSetting(category, definition)
  local setting = Settings.RegisterProxySetting(
    category,
    definition.id,
    Settings.VarType.Boolean,
    definition.label,
    definition.default and Settings.Default.True or Settings.Default.False,
    definition.get,
    definition.set
  )
  Settings.CreateCheckbox(category, setting, definition.tooltip)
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
  if not Settings
    or not Settings.RegisterVerticalLayoutSubcategory
    or not Settings.RegisterProxySetting
    or not Settings.CreateCheckbox
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return
  end

  local rootCategory = core.GetRootCategory and core:GetRootCategory()
  if not rootCategory then return end

  local definitions = {}
  for _, definition in ipairs(SortedDefinitions()) do
    if not definition.settingsCategory and (type(definition.visible) ~= "function" or definition.visible()) then
      definitions[#definitions + 1] = definition
    end
  end
  if #definitions == 0 then return end

  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "General")
  local currentSection
  for _, definition in ipairs(definitions) do
    local section = definition.section or "Features"
    if section ~= currentSection then
      currentSection = section
      AddHeader(category, section)
    end
    if type(definition.create) == "function" then
      definition.create(category)
    else
      CreateBooleanSetting(category, definition)
    end
  end
  Settings.RegisterAddOnCategory(category)
end

local module = {
  id = "general",
  name = "General",
  defaultEnabled = true,
  showInModules = false,
}

function module:OnEnable()
  CreateSettingsPanel()
end

core:RegisterModule(module.id, module)
