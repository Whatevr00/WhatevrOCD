local _, core = ...

local CharacterSheet = core.CharacterSheet
local Options = {}
CharacterSheet.Options = Options

local SETTINGS_PREFIX = "WHATEVROCD_CHARACTER_SHEET_"

local function AddHeader(category, text)
    if SettingsPanel and SettingsPanel.GetLayout and type(CreateSettingsListSectionHeaderInitializer) == "function" then
        SettingsPanel:GetLayout(category):AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
    end
end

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
        return
    end
    local root = core:GetRootCategory()
    if not root or not Settings or not Settings.RegisterVerticalLayoutSubcategory then
        return
    end

    local category = Settings.RegisterVerticalLayoutSubcategory(root, "Character Sheet")
    AddHeader(category, "Rarity Icons")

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

    AddHeader(category, "Permanent Changes")
    core:AddSettingsSummary(
        category,
        "- Displays item levels and abbreviated upgrade tracks beside equipped items.\n"
            .. "- Adds upgrade-track icons and maximum item levels to item tooltips.\n"
            .. "- Keeps equipment flyout buttons visible and removes the character model background artwork."
    )
    Settings.RegisterAddOnCategory(category)
    self.registered = true
end
