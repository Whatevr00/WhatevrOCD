-- WhatevrActionBarTweaks_options.lua
-- Native Settings.* UI for action-bar options.

local _, core = ...
local DB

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
    if type(_G.WhatevrOCD_ActionBarTweaks_ApplySettings) == "function" then
        _G.WhatevrOCD_ActionBarTweaks_ApplySettings()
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

local function AddHeader(category, text)
    local layout = SettingsPanel:GetLayout(category)

    if type(CreateSettingsListSectionHeaderInitializer) == "function" then
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
        return
    end
    if type(CreateSettingsListHeaderInitializer) == "function" then
        layout:AddInitializer(CreateSettingsListHeaderInitializer(text))
    end
end

local function InitializeSettings()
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
    AddHeader(category, "General")

    local macroSetting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_ACTION_BAR_SHOW_MACRO_NAMES",
        Settings.VarType.Boolean,
        "Show Macro Text",
        Settings.Default.True,
        function() return DB.showMacroNames == true end,
        function(v)
            DB.showMacroNames = (v == true)
            Apply()
        end
    )
    Settings.CreateCheckbox(category, macroSetting, "Toggles macro/name text on action buttons.")

    local keybindSetting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_ACTION_BAR_SHOW_KEYBINDS",
        Settings.VarType.Boolean,
        "Show Keybind Text and Hide Unbound []",
        Settings.Default.True,
        function() return DB.showKeybinds == true end,
        function(v)
            DB.showKeybinds = (v == true)
            Apply()
        end
    )
    Settings.CreateCheckbox(category, keybindSetting, "When enabled, hides brackets on unbound keys by hiding unbound keybind text.")

    AddHeader(category, "Interaction")

    local extraActionSetting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_ACTION_BAR_EXTRA_ACTION_CLICK_THROUGH",
        Settings.VarType.Boolean,
        "Click-Through Extra Action Art",
        Settings.Default.False,
        function() return DB.extraActionArtClickThrough == true end,
        function(v)
            DB.extraActionArtClickThrough = v == true
            Apply()
        end
    )
    Settings.CreateCheckbox(
        category,
        extraActionSetting,
        "Prevents ExtraActionBarFrame, ExtraAbilityContainer, and ZoneAbilityFrame.Style art from intercepting mouse input."
    )

    AddHeader(category, "Visuals")

    local rangeTintSetting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_ACTION_BAR_SHOW_OUT_OF_RANGE_TINT",
        Settings.VarType.Boolean,
        "Tint Out-of-Range Icons Red",
        Settings.Default.True,
        function() return DB.showOutOfRangeTint ~= false end,
        function(v)
            DB.showOutOfRangeTint = (v == true)
            Apply()
        end
    )
    Settings.CreateCheckbox(category, rangeTintSetting, "Adds a red tint over an action icon while its target is out of range.")

    local backdropSetting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_ACTION_BAR_SHOW_BACKDROP",
        Settings.VarType.Boolean,
        "Show Backdrop Behind Bars",
        Settings.Default.False,
        function() return DB.showBackdrop == true end,
        function(v)
            DB.showBackdrop = (v == true)
            Apply()
        end
    )
    Settings.CreateCheckbox(category, backdropSetting, "Optional dark square behind action icons.")

    local decimalCooldownSetting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_ACTION_BAR_SHOW_COOLDOWN_DECIMALS",
        Settings.VarType.Boolean,
        "Show Decimal Cooldowns Below 10 Seconds",
        Settings.Default.False,
        function() return DB.showCooldownDecimals == true end,
        function(v)
            DB.showCooldownDecimals = (v == true)
            Apply()
        end
    )
    Settings.CreateCheckbox(category, decimalCooldownSetting, "Uses the native cooldown formatter for tenths of a second below 10 seconds.")

    local classColorCooldownSetting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_ACTION_BAR_CLASS_COLOR_COOLDOWN_TEXT",
        Settings.VarType.Boolean,
        "Use Class-Colored Cooldown Text",
        Settings.Default.True,
        function() return DB.useClassColorCooldownText ~= false end,
        function(v)
            DB.useClassColorCooldownText = (v == true)
            Apply()
        end
    )
    Settings.CreateCheckbox(category, classColorCooldownSetting, "Colors native action-button cooldown numbers using your class color.")

    -- SECTION: Action Bars On Cooldown Mode
    AddHeader(category, "Action Bars On Cooldown Mode")

    for _, definition in ipairs(BAR_DEFINITIONS) do
        local barKey = definition.key
        local settingID = "WHATEVROCD_ACTION_BAR_DIM_MODE_" .. barKey:upper()
        local label = definition.label

        local barSetting = Settings.RegisterProxySetting(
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

    AddHeader(category, "Permanent Changes")
    if core and type(core.AddSettingsSummary) == "function" then
        core:AddSettingsSummary(
            category,
            "- Styles macro text with a custom font, outline, gold color, and consistent positioning.\n"
                .. "- Enlarges stack and charge counts on action buttons.\n"
                .. "- Prevents empty keybind brackets from flashing on unbound buttons."
        )
    end

    Settings.RegisterAddOnCategory(category)
end

_G.WhatevrOCD_ActionBarTweaks_CreateSettings = InitializeSettings
