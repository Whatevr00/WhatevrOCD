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
assert(loadfile("WhatevrFeatureDomains_options.lua"))("WhatevrOCD", core)
domains:RegisterSettings()
local found
for _, entry in ipairs(checkboxes) do if entry.label == "Automatically Discovered" and entry.category == "Automation" then found=true end end
Check(found, "settings metadata must automatically place registered settings in the declared section")

local attempts = 0
Settings.RegisterAddOnCategory = function() attempts = attempts + 1; if attempts == 1 then error("simulated settings failure") end end
core.FavoriteContacts = { UI={ OpenManager=function() end } }
core.RegisterSlashSubcommand = function() return true end
assert(loadfile("WhatevrFavoriteContacts_options.lua"))("WhatevrOCD", core)
Check(not pcall(function() core.FavoriteContacts.Options:RegisterSettings() end), "the simulated first settings registration must fail")
Settings.RegisterAddOnCategory = function() attempts = attempts + 1 end
core.FavoriteContacts.Options:RegisterSettings()
Check(attempts == 2 and core.FavoriteContacts.settingsCategory ~= nil, "settings registration must remain retryable until completion")

attempts = 0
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

print("WhatevrSettings tests passed")
