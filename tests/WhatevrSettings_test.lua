local function Check(condition, message)
  if not condition then error(message, 2) end
end

wipe = function(value) for key in pairs(value) do value[key] = nil end end
SlashCmdList = {}
C_Timer = { After=function(_, callback) callback() end }
print = function() end
geterrorhandler = function() return function() end end

local layouts, categories, checkboxes = {}, {}, {}
Settings = {
  VarType={ Boolean="boolean", Number="number", String="string" },
  Default={ True=true, False=false },
  RegisterVerticalLayoutSubcategory=function(_, name)
    local category={ name=name, GetID=function(self) return self.name end }
    categories[#categories + 1]=category
    return category
  end,
  RegisterProxySetting=function(category, id, _, label, default, getter, setter) return { category=category, id=id, label=label, default=default, getter=getter, setter=setter } end,
  CreateCheckbox=function(category, setting) checkboxes[#checkboxes + 1] = { category=category.name, label=setting.label }; return { SetParentInitializer=function() end } end,
  CreateSliderOptions=function() return {} end,
  CreateSlider=function() return { SetParentInitializer=function() end } end,
  CreateDropdown=function() return { SetParentInitializer=function() end } end,
  CreateControlTextContainer=function()
    local values = {}
    return { Add=function(_, value, label) values[#values + 1]={value=value,label=label} end, GetData=function() return values end }
  end,
  CreateElementInitializer=function(_, data)
    return { GetData=function() return data end }
  end,
  CreateCallbackHandleContainer=function() return {} end,
  RegisterAddOnCategory=function() end,
}
SettingsPanel = { GetLayout=function(_, category)
  layouts[category] = layouts[category] or { initializers={} }
  local layout = layouts[category]
  function layout:AddInitializer(initializer) self.initializers[#self.initializers + 1] = initializer end
  return layout
end }
CreateSettingsListSectionHeaderInitializer = function() return {} end

local startup
CreateFrame = function()
  local value = { events={}, scripts={}, shown=true }
  function value:RegisterEvent(event) self.events[event]=true end
  function value:UnregisterEvent(event) self.events[event]=nil end
  function value:UnregisterAllEvents() wipe(self.events) end
  function value:SetScript(event, callback) self.scripts[event]=callback end
  function value:SetText(text) self.text=text end
  function value:SetShown(shown) self.shown=shown end
  function value:IsShown() return self.shown end
  function value:SetPoint() end
  function value:SetSize() end
  function value:ClearAllPoints() end
  startup = startup or value
  return value
end

local core = {}
assert(loadfile("WhatevrOCD.lua"))("WhatevrOCD", core)
core.rootCategory = { name="root" }

local buttonClicked = false
local category = { name="buttons" }
core.SettingsHelpers:AddButtonRow(category, { leftText="Run", leftCallback=function() buttonClicked=true end, hint="Hint" })
local initializer = layouts[category].initializers[1]
local row = CreateFrame()
function row:GetWidth() return 600 end
function row:HookScript(_, callback) self.sizeCallback=callback end
function row:CreateFontString()
  local font = CreateFrame()
  function font:SetJustifyH() end
  return font
end
initializer:InitFrame(row)
Check(row.whatevrButtonRow.left.text == "Run" and row.whatevrButtonRow.hint.text == "Hint", "shared button rows must wire their labels")
row.whatevrButtonRow.left.scripts.OnClick()
Check(buttonClicked, "shared button rows must wire their callback")

local defaults = setmetatable({}, { __index=function() return false end })
local domains = {
  definitions={
    automation={defaults=defaults}, blizzardUI={defaults=defaults}, combatIndicators={defaults=defaults},
    map={defaults=defaults}, integrations={defaults=defaults},
  },
  Get=function() return false end, Set=function() end, Apply=function() return true end,
}
core.FeatureDomains = domains
core.generalSettings.DISCOVERED = {
  id="DISCOVERED", label="Automatically Discovered", default=true,
  settingsCategory="automation", settingsSection="Quests and NPC Interaction", order=1,
  get=function() return true end, set=function() end,
}
function domains:RegisterDomain(id, _, values) self.definitions[id]={defaults=values} end
function domains:RegisterController() end
for _, file in ipairs({"WhatevrLeatrix_data.lua", "WhatevrQualityOfLife.lua", "WhatevrAudio.lua", "WhatevrAppearance.lua", "WhatevrDressingRoom.lua", "WhatevrQueueTimers.lua"}) do
  assert(loadfile(file))("WhatevrOCD", core)
end
assert(loadfile("WhatevrFeatureDomains_options.lua"))("WhatevrOCD", core)
domains:RegisterSettings()
local found
for _, entry in ipairs(checkboxes) do if entry.label == "Automatically Discovered" and entry.category == "Automation" then found=true end end
Check(found, "settings metadata must automatically place registered settings in the declared section")
local migrated={}
for _, entry in ipairs(checkboxes) do migrated[entry.category .. ":" .. entry.label]=true end
Check(migrated["Blizzard UI:Maximum Camera Zoom"] and migrated["Blizzard UI:Set Weather Density"]
  and migrated["Blizzard UI:Disable Preview Combat Animation"] and migrated["HUD Indicators:Queue Entry Countdowns"]
  and migrated["Audio:Follow System Audio Output"] and migrated["Appearance:Remove Selected Transformations"]
  and migrated["Dressing Room:Enhance Dressing Room"], "All migrated features must expose settings in their intended categories")
for _, group in ipairs(core.LeatrixPreset.sounds) do Check(migrated["Audio:" .. group.label], "Every selected sound group must be configurable") end
for _, group in ipairs(core.LeatrixPreset.transforms) do Check(migrated["Appearance:" .. group.label], "Every selected transform group must be configurable") end

local attempts = 0
Settings.RegisterAddOnCategory = function() attempts = attempts + 1; if attempts == 1 then error("simulated currency settings failure") end end
core.CurrencyShared = {
  sections={},
  GetGeneralConfig=function() return {} end,
  RequestRefresh=function() end,
}
assert(loadfile("WhatevrCurrency_options.lua"))("WhatevrOCD", core)
Check(not pcall(core.CurrencyShared.InitializeSettings), "Currency must propagate an incomplete settings registration")
Settings.RegisterAddOnCategory = function() attempts = attempts + 1 end
core.CurrencyShared.InitializeSettings()
Check(attempts == 2 and core.CurrencyShared.settingsCategoryID == "Currency", "Currency settings registration must remain retryable until completion")

local generalCategoryCount = 0
Settings.RegisterAddOnCategory = function(category) if category.name == "General" then generalCategoryCount = generalCategoryCount + 1 end end
core.generalSettings.GENERAL_TEST = {
  id="GENERAL_TEST", label="General Test", default=true, get=function() return true end, set=function() end,
}
assert(loadfile("WhatevrGeneral.lua"))("WhatevrOCD", core)
core.modules.general:OnEnable()
core.modules.general:OnEnable()
Check(generalCategoryCount == 1, "General settings must not duplicate after a repeated enable")

local domainCategories = {}
local freshDomains = {
  definitions={
    automation={defaults=defaults}, blizzardUI={defaults=defaults}, combatIndicators={defaults=defaults},
    map={defaults=defaults}, integrations={defaults=defaults},
  },
  Get=function() return false end, Set=function() end, Apply=function() return true end,
}
local freshCore = {
  FeatureDomains=freshDomains,
  SettingsHelpers=core.SettingsHelpers,
  generalSettings={},
  GetRootCategory=function() return core.rootCategory end,
}
local failedHUD = false
Settings.RegisterAddOnCategory = function(category)
  domainCategories[category.name] = (domainCategories[category.name] or 0) + 1
  if category.name == "HUD Indicators" and not failedHUD then failedHUD = true; error("simulated domain settings failure") end
end
assert(loadfile("WhatevrFeatureDomains_options.lua"))("WhatevrOCD", freshCore)
Check(not pcall(function() freshDomains:RegisterSettings() end), "a partial Feature Domain settings failure must propagate")
freshDomains:RegisterSettings()
Check(domainCategories.Automation == 1 and domainCategories["Blizzard UI"] == 1
    and domainCategories["HUD Indicators"] == 2 and domainCategories.Map == 1 and domainCategories.Integrations == 1,
  "Feature Domain settings must retry only categories that did not complete")

-- Action Bars must remain pending until Settings and the root category exist.
local actionDatabase = { macroFontSize=12 }
core.ActionBarTweaksShared = {
  barDefinitions={}, modeDark="dark", modeClear="clear", defaultMacroFontSize=12,
  NormalizeDimMode=function(mode) return mode end,
  NormalizeMacroFontSize=function(value) return value end,
  EnsureDatabase=function() return actionDatabase end,
}
assert(loadfile("WhatevrActionBarTweaks_options.lua"))("WhatevrOCD", core)
local settingsAPI, rootCategory = Settings, core.rootCategory
Settings = nil
Check(not core:TryOptionalRegistration("settings.actionBarTweaks", core.ActionBarTweaksShared.CreateSettings, 20),
  "missing Settings must leave Action Bars registration pending")
Settings = settingsAPI
core.rootCategory = nil
core:RetryOptionalRegistrations(true)
Check(not core.ActionBarTweaksShared.settingsRegistered, "Action Bars must also wait for the root category")
core.rootCategory = rootCategory
local actionCategoryCount = 0
Settings.RegisterAddOnCategory = function(category)
  if category.name == "Action Bars" then actionCategoryCount = actionCategoryCount + 1 end
end
core:RetryOptionalRegistrations(true)
Check(core.ActionBarTweaksShared.settingsRegistered and actionCategoryCount == 1,
  "the optional registration scheduler must create Action Bars when Settings becomes ready")
Check(core.ActionBarTweaksShared.CreateSettings() == true and actionCategoryCount == 1,
  "completed Action Bars registration must report success without duplicating its category")

core.DamageMeter = {
  DEFAULTS={texture="blizzard",titleSize=12,hideOutsideInstance=false,windowTweaks=false,autoReset=false},
  TEXTURES={blizzard={label="Blizzard"}}, TEXTURE_ORDER={"blizzard"}, db={}, Controller={},
}
assert(loadfile("WhatevrDamageMeter_options.lua"))("WhatevrOCD", core)
Settings = nil
Check(not core:TryOptionalRegistration("settings.damageMeter", function() return core.DamageMeter.Options:Register() end, 20),
  "Damage Meter must wait for Settings to become available")
Settings = settingsAPI
core.rootCategory = nil
core:RetryOptionalRegistrations(true)
Check(not core.DamageMeter.Options.registered, "Damage Meter must also wait for the root category")
core.rootCategory = rootCategory
local meterCategories = 0
Settings.RegisterAddOnCategory = function(category)
  if category.name == "Damage Meter" then meterCategories = meterCategories + 1 end
end
core:RetryOptionalRegistrations(true)
Check(core.DamageMeter.Options.registered and meterCategories == 1,
  "Damage Meter settings must register once the dependencies are ready")
Check(core.DamageMeter.Options:Register() == true and meterCategories == 1,
  "completed Damage Meter settings registration must be idempotent")

print("WhatevrSettings tests passed")
