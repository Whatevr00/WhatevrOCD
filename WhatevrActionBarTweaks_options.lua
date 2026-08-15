-- WhatevrActionBarTweaks_Options.lua
-- v1.9 (options) - Native Settings.* UI with section headers + dropdown menus
-- Change: dropdown labels updated to "Dark" / "Clear"

local _, core = ...
local DB

local BAR_LABELS = {
    bar1 = "Bar 1",
    bar2 = "Bar 2",
    bar3 = "Bar 3",
    bar4 = "Bar 4",
    bar5 = "Bar 5",
    bar6 = "Bar 6",
    bar7 = "Bar 7",
    bar8 = "Bar 8",
}

local function SetAllBarMacroNames(enabled)
    DB.barShowMacroNames = DB.barShowMacroNames or {}
    for i = 1, 8 do
        DB.barShowMacroNames["bar" .. i] = enabled
    end
end

local function EnsureDefaults()
    WhatevrOCDDB = WhatevrOCDDB or {}
    WhatevrOCDDB.actionBarTweaks = WhatevrOCDDB.actionBarTweaks or {}
    DB = WhatevrOCDDB.actionBarTweaks
    DB.barDimMode = DB.barDimMode or {}
    for i = 1, 8 do
        local k = "bar" .. i
        if DB.barDimMode[k] ~= "alpha" and DB.barDimMode[k] ~= "vertex" then
            DB.barDimMode[k] = "vertex"
        end
    end
    if DB.showMacroNames == nil then DB.showMacroNames = true end
    DB.barShowMacroNames = DB.barShowMacroNames or {}
    for i = 1, 8 do
        local k = "bar" .. i
        if DB.barShowMacroNames[k] == nil then
            DB.barShowMacroNames[k] = DB.showMacroNames
        end
    end
    if DB.showKeybinds == nil then DB.showKeybinds = true end
    if DB.showBackdrop == nil then DB.showBackdrop = false end
end

local function Apply()
    if type(_G.WhatevrOCD_ActionBarTweaks_ApplySettings) == "function" then
        _G.WhatevrOCD_ActionBarTweaks_ApplySettings()
    end
end

local function ModeToIndex(mode)
    return (mode == "alpha") and 2 or 1
end

local function IndexToMode(idx)
    return (idx == 2) and "alpha" or "vertex"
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
        return
    end

    local HeaderInit = CreateFromMixins(SettingsElementHierarchyMixin, SettingsSearchableElementMixin)

    function HeaderInit:Init()
        self.data = { name = text, tooltip = text }
        self.text = text
    end
    function HeaderInit:GetExtent()
        return 30
    end
    function HeaderInit:InitFrame(frame)
        frame:SetSize(600, 30)
        if not frame.__WAB_HeaderText then
            frame.__WAB_HeaderText = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
            frame.__WAB_HeaderText:SetPoint("LEFT", frame, "LEFT", 16, 0)
        end
        frame.__WAB_HeaderText:SetText(self.text)
    end
    function HeaderInit:Resetter(frame) end

    local init = CreateFromMixins(HeaderInit)
    init:Init()
    layout:AddInitializer(init)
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
    _G.WhatevrOCD_ActionBarTweaks_SettingsCategory = category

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
            SetAllBarMacroNames(DB.showMacroNames)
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

    -- SECTION: Action Bars On Cooldown Mode
    AddHeader(category, "Action Bars On Cooldown Mode")

    local ordered = { "bar1","bar2","bar3","bar4","bar5","bar6","bar7","bar8" }
    for _, barKey in ipairs(ordered) do
        local settingID = "WHATEVROCD_ACTION_BAR_DIM_MODE_" .. barKey:upper()
        local label = BAR_LABELS[barKey] or barKey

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
