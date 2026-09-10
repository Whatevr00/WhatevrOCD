local _, core = ...

local DarkMode = core.DarkMode
local Options = {}
DarkMode.Options = Options

local SettingsHelpers = core.SettingsHelpers

local function Checkbox(category, key, label, description)
    SettingsHelpers:AddCheckbox(
        category,
        "WHATEVROCD_DARK_MODE_" .. key:upper(),
        label,
        DarkMode.DEFAULTS[key],
        function() return DarkMode.db[key] == true end,
        function(value)
            DarkMode.db[key] = value == true
            DarkMode.Controller:RequestApply(key)
        end,
        description
    )
end

function Options:Register()
    if self.registered or not SettingsHelpers:CanRegister(
        "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox",
        "CreateSlider", "CreateSliderOptions", "RegisterAddOnCategory"
    ) then return self.registered == true end
    local root = core:GetRootCategory()
    if not root then return false end

    local category = Settings.RegisterVerticalLayoutSubcategory(root, "Dark Mode")
    SettingsHelpers:AddHeader(category, "Appearance")
    SettingsHelpers:AddSlider(
        category,
        "WHATEVROCD_DARK_MODE_INTENSITY",
        "Brightness",
        DarkMode.DEFAULTS.intensity,
        function() return DarkMode.db.intensity end,
        function(value)
            DarkMode.db.intensity = math.max(0, math.min(1, value))
            DarkMode.Controller:RequestApply()
        end,
        0, 1, 0.01,
        "Brightness multiplier used for darkened Blizzard artwork. The default is 0.18."
    )

    SettingsHelpers:AddHeader(category, "Frames")
    Checkbox(category, "unitFrames", "Unit Frames", "Darkens player, target, focus, pet, party, boss, and alternate-power frame artwork.")
    Checkbox(category, "eliteFrames", "Elite Portrait Artwork", "Darkens target and focus elite portrait artwork.")
    Checkbox(category, "raidFrames", "Party and Raid Borders", "Darkens Blizzard compact party and raid frame borders and dividers.")
    Checkbox(category, "damageMeter", "Damage Meter Headers", "Darkens Blizzard's original Damage Meter window headers.")
    Checkbox(category, "objectiveTracker", "Objective Tracker Headers", "Darkens Blizzard Objective Tracker section headers.")

    SettingsHelpers:AddHeader(category, "HUD")
    Checkbox(category, "auras", "Aura Borders", "Uses cropped icons with dark borders for player and compact-party auras.")
    Checkbox(category, "classResources", "Class Resources", "Darkens supported class-resource backgrounds and borders.")
    Checkbox(category, "cooldownManager", "Cooldown Manager Buff Bars", "Darkens the background artwork of Blizzard Cooldown Manager buff bars.")
    Checkbox(category, "castBars", "Cast Bars", "Darkens player, target, focus, party, pet, and boss cast-bar artwork.")
    Checkbox(category, "vigor", "Vigor", "Darkens supported skyriding Vigor frame artwork.")

    SettingsHelpers:AddHeader(category, "Interface")
    Checkbox(category, "tooltips", "Tooltips", "Darkens Blizzard tooltip borders and backgrounds.")
    Checkbox(category, "minimap", "Minimap", "Darkens the minimap border, compass, zoom buttons, and expansion button artwork.")
    Checkbox(category, "actionBars", "Action Bars", "Darkens Blizzard action-button borders and action-bar artwork.")

    Settings.RegisterAddOnCategory(category)
    self.registered = true
    return true
end
