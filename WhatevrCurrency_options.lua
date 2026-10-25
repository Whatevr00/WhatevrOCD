-- WhatevrCurrency_options.lua
-- Native Settings UI for the Currency tracker.

local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel
local shared = assert(core.CurrencyShared, "WhatevrCurrency.lua must load before its options file")
local SettingsHelpers = core.SettingsHelpers

local settingsCategory

local function MakeSettingID(prefix, entry)
  local entryType = entry.type == "item" and "ITEM" or "CURR"
  return string.format("WC_%s_%s_%d", prefix, entryType, entry.id)
end

local function AddBooleanSetting(category, settingID, label, defaultValue, getter, setter, tooltip)
  SettingsHelpers:AddCheckbox(category, settingID, label, defaultValue, getter, setter, tooltip)
end

local function AddEntryControls(category, entry)
  AddBooleanSetting(
    category,
    MakeSettingID("ENABLED", entry),
    shared.GetEntrySettingLabel(entry),
    true,
    function() return shared.GetEntryConfig(entry).enabled ~= false end,
    function(value)
      shared.GetEntryConfig(entry).enabled = value == true
      shared.RequestRefresh()
    end,
    "Enable or disable this entry."
  )

  if entry.isMoxie then
    AddBooleanSetting(
      category,
      MakeSettingID("MOXIE_MIN_600", entry),
      "        Only display if 600+",
      false,
      function() return shared.GetEntryConfig(entry).moxieMin600 == true end,
      function(value)
        shared.GetEntryConfig(entry).moxieMin600 = value == true
        shared.RequestRefresh()
      end,
      "Only show this Moxie currency when it is 600 or higher."
    )
  end

  if entry.isCofferKeys then
    AddBooleanSetting(
      category,
      MakeSettingID("COFFER_MIN_100", entry),
      "        Only display if 100+",
      false,
      function() return shared.GetEntryConfig(entry).cofferMin100 == true end,
      function(value)
        shared.GetEntryConfig(entry).cofferMin100 = value == true
        shared.RequestRefresh()
      end,
      "Only show Coffer Keys when the quantity is 100 or higher."
    )
  end

  if entry.isCrest and Settings.CreateSlider and Settings.CreateSliderOptions then
    local setting = SettingsHelpers:RegisterProxy(
      category,
      MakeSettingID("MIN", entry),
      Settings.VarType.Number,
      "        Minimum to Display:",
      0,
      function() return shared.GetEntryConfig(entry).crestMin or 0 end,
      function(value)
        shared.GetEntryConfig(entry).crestMin = math.max(0, math.min(100, math.floor(tonumber(value) or 0)))
        shared.RequestRefresh()
      end
    )
    local options = Settings.CreateSliderOptions(0, 100, 1)
    if options and options.SetLabelFormatter and MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
      options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
        return tostring(math.floor((value or 0) + 0.5))
      end)
    end
    if options then
      Settings.CreateSlider(category, setting, options, "0 disables minimum. Crest shows only when quantity is at least this value.")
    end
  end
end

function shared.InitializeSettings()
  if settingsCategory then return true end
  if not SettingsHelpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox",
      "CreateSlider", "CreateSliderOptions", "RegisterAddOnCategory"
    )
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return false
  end

  local rootCategory = core.GetRootCategory and core:GetRootCategory()
  if not rootCategory then return false end

  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Currency")

  SettingsHelpers:AddHeader(category, "General")
  AddBooleanSetting(
    category,
    "WC_GENERAL_DEBUG_SHOW_ALL",
    "Show zero-quantity currencies",
    false,
    function() return shared.GetGeneralConfig().debugShowAll == true end,
    function(value)
      shared.GetGeneralConfig().debugShowAll = value == true
      shared.RequestRefresh()
    end,
    "Show all currencies even when they are 0."
  )
  AddBooleanSetting(
    category,
    "WC_GENERAL_SHOW_TOOLTIP",
    "Show icon tooltip on hover",
    true,
    function() return shared.GetGeneralConfig().showTooltip ~= false end,
    function(value) shared.GetGeneralConfig().showTooltip = value == true end,
    "Show a tooltip when hovering an icon."
  )
  AddBooleanSetting(
    category,
    "WC_GENERAL_CLICK_OPEN_CURRENCY",
    "Open currency tab when clicked",
    true,
    function() return shared.GetGeneralConfig().clickOpenCurrency ~= false end,
    function(value) shared.GetGeneralConfig().clickOpenCurrency = value == true end,
    "Clicking a currency icon opens the currency pane."
  )

  for _, section in ipairs(shared.sections) do
    SettingsHelpers:AddHeader(category, section.name)
    for _, entry in ipairs(section.entries) do
      AddEntryControls(category, entry)
    end
  end

  Settings.RegisterAddOnCategory(category)
  settingsCategory = category
  shared.settingsCategoryID = category:GetID()
  return true
end
