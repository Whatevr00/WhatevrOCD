local _, core = ...

local DamageMeterModule = core.DamageMeter
local Options = {}
DamageMeterModule.Options = Options

local function AddHeader(category, text)
    if SettingsPanel and SettingsPanel.GetLayout and type(CreateSettingsListSectionHeaderInitializer) == "function" then
        SettingsPanel:GetLayout(category):AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
    end
end

local function GetTextureOptions()
    local container = Settings.CreateControlTextContainer()
    for _, textureKey in ipairs(DamageMeterModule.TEXTURE_ORDER) do
        container:Add(textureKey, DamageMeterModule.TEXTURES[textureKey].label)
    end
    return container:GetData()
end

function Options:Register()
    if self.registered then
        return
    end
    if not Settings
        or not Settings.RegisterVerticalLayoutSubcategory
        or not Settings.RegisterProxySetting
        or not Settings.CreateControlTextContainer
        or not Settings.CreateDropdown
        or not Settings.CreateSlider
        or not Settings.CreateSliderOptions
        or not Settings.CreateCheckbox then
        return
    end

    local rootCategory = core:GetRootCategory()
    if not rootCategory then
        return
    end

    local defaults = DamageMeterModule.DEFAULTS
    local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Damage Meter")

    AddHeader(category, "Appearance")

    local textureSetting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_DAMAGE_METER_TEXTURE",
        Settings.VarType.String,
        "Bar Texture",
        defaults.texture,
        function()
            return DamageMeterModule.db.texture
        end,
        function(value)
            if DamageMeterModule.TEXTURES[value] then
                DamageMeterModule.db.texture = value
                DamageMeterModule.Controller:RequestStyle()
            end
        end
    )
    Settings.CreateDropdown(
        category,
        textureSetting,
        GetTextureOptions,
        "Texture used by the main and source-detail Damage Meter bars."
    )

    local titleSizeSetting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_DAMAGE_METER_TITLE_SIZE",
        Settings.VarType.Number,
        "Title Size",
        defaults.titleSize,
        function()
            return DamageMeterModule.db.titleSize
        end,
        function(value)
            DamageMeterModule.db.titleSize = value
            DamageMeterModule.Controller:RequestStyle()
        end
    )
    local titleSizeOptions = Settings.CreateSliderOptions(8, 20, 1)
    if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
        titleSizeOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
    end
    Settings.CreateSlider(
        category,
        titleSizeSetting,
        titleSizeOptions,
        "Font size for the meter type, session, and timer in every Damage Meter window."
    )

    AddHeader(category, "Visibility")

    local hideOutsideSetting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_DAMAGE_METER_HIDE_OUTSIDE_INSTANCE",
        Settings.VarType.Boolean,
        "Hide Damage Meter outside Instances",
        Settings.Default.False,
        function()
            return DamageMeterModule.db.hideOutsideInstance == true
        end,
        function(value)
            DamageMeterModule.db.hideOutsideInstance = value == true
            DamageMeterModule.Controller:RequestVisibility()
        end
    )
    Settings.CreateCheckbox(
        category,
        hideOutsideSetting,
        "Adds an instance-only restriction to Blizzard's visibility mode. The meter remains available in Edit Mode."
    )

    AddHeader(category, "Window Layout")

    local windowTweaksSetting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_DAMAGE_METER_WINDOW_TWEAKS",
        Settings.VarType.Boolean,
        "Compact Matching Windows",
        Settings.Default.False,
        function() return DamageMeterModule.db.windowTweaks == true end,
        function(value)
            DamageMeterModule.db.windowTweaks = value == true
            DamageMeterModule.Controller:RequestStyle()
        end
    )
    Settings.CreateCheckbox(category, windowTweaksSetting, "Matches secondary windows to the first window and replaces the bulky header treatment.")

    AddHeader(category, "Sessions")

    local resetSetting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_DAMAGE_METER_ASK_RESET",
        Settings.VarType.Boolean,
        "Ask to Reset on Instance Entry",
        Settings.Default.False,
        function() return DamageMeterModule.db.askResetOnInstance == true end,
        function(value) DamageMeterModule.db.askResetOnInstance = value == true end
    )
    Settings.CreateCheckbox(category, resetSetting, "Prompts once when entering an instance if the built-in meter has existing sessions.")

    Settings.RegisterAddOnCategory(category)
    self.registered = true
end
