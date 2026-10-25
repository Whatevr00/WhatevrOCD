local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel

local DamageMeterModule = core.DamageMeter
local Options = {}
DamageMeterModule.Options = Options
local SettingsHelpers = core.SettingsHelpers

local function GetTextureOptions()
    local container = Settings.CreateControlTextContainer()
    for _, textureKey in ipairs(DamageMeterModule.TEXTURE_ORDER) do
        container:Add(textureKey, DamageMeterModule.TEXTURES[textureKey].label)
    end
    return container:GetData()
end

function Options:Register()
    if self.registered then
        return true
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

    SettingsHelpers:AddHeader(category, "Appearance")

    local textureSetting = SettingsHelpers:RegisterProxy(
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

    local titleSizeSetting = SettingsHelpers:RegisterProxy(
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

    SettingsHelpers:AddHeader(category, "Visibility")

    SettingsHelpers:AddCheckbox(
        category,
        "WHATEVROCD_DAMAGE_METER_HIDE_OUTSIDE_INSTANCE",
        "Hide Damage Meter outside Instances",
        defaults.hideOutsideInstance,
        function()
            return DamageMeterModule.db.hideOutsideInstance == true
        end,
        function(value)
            DamageMeterModule.db.hideOutsideInstance = value == true
            DamageMeterModule.Controller:RequestVisibility()
        end,
        "Adds an instance-only restriction to Blizzard's visibility mode. The meter remains available in Edit Mode."
    )

    SettingsHelpers:AddHeader(category, "Window Layout")

    SettingsHelpers:AddCheckbox(
        category,
        "WHATEVROCD_DAMAGE_METER_WINDOW_TWEAKS",
        "Lock and Link Windows",
        defaults.windowTweaks,
        function() return DamageMeterModule.db.windowTweaks == true end,
        function(value)
            DamageMeterModule.db.windowTweaks = value == true
            DamageMeterModule.Controller:RequestStyle()
        end,
        "Locks meter sizing, matches secondary windows to the first, and attaches window 2 four pixels to the right of window 1."
    )

    SettingsHelpers:AddHeader(category, "Sessions")

    SettingsHelpers:AddCheckbox(
        category,
        "WHATEVROCD_DAMAGE_METER_AUTO_RESET",
        "Automatic Session Resets",
        defaults.autoReset,
        function() return DamageMeterModule.db.autoReset == true end,
        function(value) DamageMeterModule.db.autoReset = value == true end,
        "Automatically resets at instance entry, Mythic+ start, and each raid boss pull. Mythic+ dungeon bosses do not reset Overall."
    )

    Settings.RegisterAddOnCategory(category)
    self.registered = true
    return true
end
