local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel

local CharacterSheet = core.CharacterSheet
local Options = {}
CharacterSheet.Options = Options
local SettingsHelpers = core.SettingsHelpers

local SETTINGS_PREFIX = "WHATEVROCD_CHARACTER_SHEET_"

local function GetThemeOptions(trackKey)
    local container = Settings.CreateControlTextContainer()
    local ownAsset = CharacterSheet.ICON_ASSETS[trackKey]
    container:Add("default", ownAsset.inline:format(16, 16) .. " Default")
    for _, track in ipairs(CharacterSheet.TRACKS) do
        if track.key ~= trackKey then
            local asset = CharacterSheet.ICON_ASSETS[track.key]
            container:Add(track.key, asset.inline:format(16, 16) .. " " .. asset.name)
        end
    end
    return container:GetData()
end

function Options:Register()
    if self.registered then
        return true
    end
    local root = core:GetRootCategory()
    if not root or not SettingsHelpers:CanRegister(
        "RegisterVerticalLayoutSubcategory", "RegisterAddOnSetting", "SetOnValueChangedCallback",
        "CreateDropdown", "CreateControlTextContainer", "RegisterAddOnCategory"
    ) then
        return false
    end

    local category = Settings.RegisterVerticalLayoutSubcategory(root, "Character Sheet")
    SettingsHelpers:AddCheckbox(category,"WHATEVROCD_EQUIPMENT_WARNINGS","Missing Enchant and Socket Warnings",true,
        function() return CharacterSheet.db.equipmentWarnings~=false end,
        function(value)
            CharacterSheet.db.equipmentWarnings=value==true
            if CharacterSheet.Controller then CharacterSheet.Controller:Request("settings") end
        end,"Marks current-expansion equipped items at maximum level. Hover the marker for details.")
    SettingsHelpers:AddHeader(category, "Rarity Icons")

    local function RegisterTrackSetting(track)
        local trackKey = track.key
        local variable = SETTINGS_PREFIX .. trackKey:upper() .. "_THEME"
        local setting = Settings.RegisterAddOnSetting(
            category,
            variable,
            trackKey,
            CharacterSheet.db.themes,
            type("default"),
            track.name .. " Icon",
            "default"
        )
        setting:SetValue(CharacterSheet.db.themes[trackKey])
        Settings.SetOnValueChangedCallback(variable, function()
            if CharacterSheet.Controller then
                CharacterSheet.Controller:Request("settings")
            end
        end)
        Settings.CreateDropdown(category, setting, function()
            return GetThemeOptions(trackKey)
        end, ("Icon that appears on %s items and tooltips."):format(track.name))
    end
    for _, track in ipairs(CharacterSheet.TRACKS) do
        RegisterTrackSetting(track)
    end

    SettingsHelpers:AddHeader(category, "Permanent Changes")
    core:AddSettingsSummary(
        category,
        "- Displays item levels and abbreviated upgrade tracks beside equipped items.\n"
            .. "- Adds upgrade-track icons and maximum item levels to item tooltips.\n"
            .. "- Keeps equipment flyout buttons visible and removes the character model background artwork."
    )
    Settings.RegisterAddOnCategory(category)
    self.registered = true
    return true
end
