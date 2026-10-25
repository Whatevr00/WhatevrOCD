-- WhatevrActionBarTweaks_options.lua
-- Native Settings.* UI for action-bar options.

local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel
local DB
local SettingsHelpers = core.SettingsHelpers

local shared = core.ActionBarTweaksShared
local BAR_DEFINITIONS = shared.barDefinitions
local MODE_DARK = shared.modeDark
local MODE_CLEAR = shared.modeClear
local NormalizeDimMode = shared.NormalizeDimMode
local EnsureDatabase = shared.EnsureDatabase

local function EnsureDefaults()
    DB = EnsureDatabase()
end

local function Apply()
    if type(shared.ApplySettings) == "function" then
        shared.ApplySettings()
    end
end

local function ModeToIndex(mode)
    return (NormalizeDimMode(mode) == MODE_CLEAR) and 2 or 1
end

local function IndexToMode(idx)
    return (idx == 2) and MODE_CLEAR or MODE_DARK
end

local function GetModeOptions()
    local container = Settings.CreateControlTextContainer()
    container:Add(1, "Dark")
    container:Add(2, "Clear")
    return container:GetData()
end

local function AddBooleanSetting(category, id, label, key, default, tooltip)
    SettingsHelpers:AddCheckbox(
        category, id, label, default,
        function() return DB[key] == true end,
        function(value) DB[key] = value == true; Apply() end,
        tooltip
    )
end

local function InitializeSettings()
    if shared.settingsRegistered then return true end
    if not Settings or not Settings.RegisterVerticalLayoutSubcategory or not SettingsPanel or not SettingsPanel.GetLayout then
        return
    end

    EnsureDefaults()

    local rootCategory = core and core.GetRootCategory and core:GetRootCategory() or nil
    if not rootCategory then
        return
    end

    local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Action Bars")

    -- SECTION: General
    SettingsHelpers:AddHeader(category, "General")

    AddBooleanSetting(
        category, "WHATEVROCD_ACTION_BAR_SHOW_MACRO_NAMES", "Show Macro Text", "showMacroNames", true,
        "Toggles macro/name text on action buttons."
    )
    SettingsHelpers:AddSlider(
        category, "WHATEVROCD_ACTION_BAR_MACRO_FONT_SIZE", "Macro Text Size", shared.defaultMacroFontSize,
        function() return DB.macroFontSize end,
        function(value)
            DB.macroFontSize = shared.NormalizeMacroFontSize(value, shared.defaultMacroFontSize)
            Apply()
        end,
        8, 32, 1, "Adjusts macro text size on all action bars. Changes apply immediately."
    )
    AddBooleanSetting(
        category, "WHATEVROCD_ACTION_BAR_SHOW_KEYBINDS", "Show Keybind Text and Hide Unbound []", "showKeybinds", true,
        "When enabled, hides brackets on unbound keys by hiding unbound keybind text."
    )

    SettingsHelpers:AddHeader(category, "Interaction")

    AddBooleanSetting(
        category, "WHATEVROCD_ACTION_BAR_EXTRA_ACTION_CLICK_THROUGH", "Click-Through Extra Action Art", "extraActionArtClickThrough", false,
        "Prevents ExtraActionBarFrame, ExtraAbilityContainer, and ZoneAbilityFrame.Style art from intercepting mouse input."
    )

    SettingsHelpers:AddHeader(category, "Visuals")

    AddBooleanSetting(
        category, "WHATEVROCD_ACTION_BAR_SHOW_OUT_OF_RANGE_TINT", "Tint Out-of-Range Icons Red", "showOutOfRangeTint", true,
        "Adds a red tint over an action icon while its target is out of range."
    )
    AddBooleanSetting(
        category, "WHATEVROCD_ACTION_BAR_SHOW_BACKDROP", "Show Backdrop Behind Bars", "showBackdrop", false,
        "Optional dark square behind action icons."
    )
    AddBooleanSetting(
        category, "WHATEVROCD_ACTION_BAR_SHOW_COOLDOWN_DECIMALS", "Show Decimal Cooldowns Below 10 Seconds", "showCooldownDecimals", false,
        "Uses the native cooldown formatter for tenths of a second below 10 seconds."
    )
    AddBooleanSetting(
        category, "WHATEVROCD_ACTION_BAR_CLASS_COLOR_COOLDOWN_TEXT", "Use Class-Colored Cooldown Text", "useClassColorCooldownText", true,
        "Colors native action-button cooldown numbers using your class color."
    )

    -- SECTION: Action Bars On Cooldown Mode
    SettingsHelpers:AddHeader(category, "Action Bars On Cooldown Mode")

    for _, definition in ipairs(BAR_DEFINITIONS) do
        local barKey = definition.key
        local settingID = "WHATEVROCD_ACTION_BAR_DIM_MODE_" .. barKey:upper()
        local label = definition.label

        local barSetting = SettingsHelpers:RegisterProxy(
            category,
            settingID,
            Settings.VarType.Number,
            label,
            1,
            function()
                EnsureDefaults()
                return ModeToIndex(DB.barDimMode[barKey])
            end,
            function(value)
                EnsureDefaults()
                DB.barDimMode[barKey] = IndexToMode(value)
                Apply()
            end
        )
        Settings.CreateDropdown(category, barSetting, GetModeOptions)
    end

    SettingsHelpers:AddHeader(category, "Permanent Changes")
    if core and type(core.AddSettingsSummary) == "function" then
        core:AddSettingsSummary(
            category,
            "- Styles macro text with a custom font, outline, gold color, and consistent positioning.\n"
                .. "- Enlarges stack and charge counts on action buttons.\n"
                .. "- Prevents empty keybind brackets from flashing on unbound buttons."
        )
    end

    Settings.RegisterAddOnCategory(category)
    shared.settingsRegistered = true
    return true
end

shared.CreateSettings = InitializeSettings
