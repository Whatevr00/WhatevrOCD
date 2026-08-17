-- WhatevrActionBarTweaks.lua
-- v1.9 (core)
-- Adds:
--   - Per-actionbar cooldown dim mode (vertex/icon-only alpha vs alpha/whole button)
-- Keeps:
--   - Prevent "[]" hotkey flicker by hooking HotKey:SetText and blanking "[]"
--   - Optional dark square icon backdrop toggle
--   - Cooldown desaturate + dim without breaking resource tint (vertex uses ICON alpha)
-- Notes:
--   - Options panel is in WhatevrActionBarTweaks_Options.lua
--   - Ensure your .toc loads core FIRST, then options.

local addonName, core = ...
local DB

local reportedButtonErrors = {}

local function SafelyCallButton(callback, button)
    local succeeded, errorMessage = pcall(callback, button)
    if succeeded then
        return true
    end

    errorMessage = tostring(errorMessage)
    if not reportedButtonErrors[errorMessage] then
        reportedButtonErrors[errorMessage] = true
        local errorHandler = geterrorhandler and geterrorhandler()
        if type(errorHandler) == "function" then
            pcall(errorHandler, errorMessage)
        end
    end
    return false
end

local function EnsureDB()
    WhatevrOCDDB = WhatevrOCDDB or {}

    if type(WhatevrOCDDB.actionBarTweaks) ~= "table" then
        WhatevrOCDDB.actionBarTweaks = {}
    end

    DB = WhatevrOCDDB.actionBarTweaks
    return DB
end

-- Behavior toggles
local SHOW_MACRO_NAMES  = true
local SHOW_KEYBINDS     = true
local SHOW_BACKDROP     = false

-- Custom font for macro/name text (place your .ttf in Fonts/)
local CUSTOM_NAME_FONT  = "Interface\\AddOns\\WhatevrOCD\\Fonts\\MyFont.ttf"
local FALLBACK_NAME_FONT = "Fonts\\FRIZQT__.TTF"
local NAME_FLAGS        = "OUTLINE"
local customNameFontUnavailable = false

-- Macro/macro-name positions & sizes
local NAME_FONT_SIZE_BAR1   = 12
local NAME_FONT_SIZE_OTHERS = 14
local NAME_Y_OFFSET         = 4

-- Count text: Bar 1 bigger (22); others 20 (font size only, position is default)
local COUNT_FONT_SIZE_BAR1   = 22
local COUNT_FONT_SIZE_OTHERS = 20
local COUNT_FLAGS            = "OUTLINE"

-- Backdrop style
local BACKDROP_ALPHA = 0.50 -- tweak if desired

-- Colors
local goldColor  = {r = 1.0, g = 0.82, b = 0.0}

------------------------------------------------------------
-- Helpers
------------------------------------------------------------
local function IsBar1Button(btn)
    local n = btn:GetName()
    return n and n:match("^ActionButton%d+$")
end

local function IsDefaultActionBarButton(btn)
    local n = btn and btn.GetName and btn:GetName()
    if not n then return false end
    return n:match("^ActionButton%d+$")
        or n:match("^MultiBarBottomLeftButton%d+$")
        or n:match("^MultiBarBottomRightButton%d+$")
        or n:match("^MultiBarLeftButton%d+$")
        or n:match("^MultiBarRightButton%d+$")
        or n:match("^MultiBar5Button%d+$")
        or n:match("^MultiBar6Button%d+$")
        or n:match("^MultiBar7Button%d+$")
end

local function SafeSetNameFont(fs, file, size, flags)
    if not fs or not fs.SetFont then return end
    if file == CUSTOM_NAME_FONT and customNameFontUnavailable then
        file = FALLBACK_NAME_FONT
    end
    if fs.__WAB_NameFontFile == file
        and fs.__WAB_NameFontSize == size
        and fs.__WAB_NameFontFlags == flags then
        return
    end

    local succeeded = pcall(fs.SetFont, fs, file, size, flags or "")
    if not succeeded and file == CUSTOM_NAME_FONT then
        customNameFontUnavailable = true
        file = FALLBACK_NAME_FONT
        succeeded = pcall(fs.SetFont, fs, file, size, flags or "")
    end
    if not succeeded then
        return
    end

    fs.__WAB_NameFontFile  = file
    fs.__WAB_NameFontSize  = size
    fs.__WAB_NameFontFlags = flags
end

local function EnsureIconBackdrop(btn)
    if not btn or btn.__WAB_IconBackdrop then return end
    local icon = btn.icon
    if not icon then return end

    local bd = btn:CreateTexture(nil, "BACKGROUND", nil, 0)
    bd:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
    bd:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
    bd:SetColorTexture(0, 0, 0, BACKDROP_ALPHA)
    bd:Hide()

    btn.__WAB_IconBackdrop = bd
end

local function UpdateIconBackdrop(btn)
    if not btn or not btn.__WAB_IconBackdrop then return end
    if btn.__WAB_BackdropShown == SHOW_BACKDROP then return end
    if SHOW_BACKDROP then
        btn.__WAB_IconBackdrop:Show()
        btn.__WAB_BackdropShown = true
    else
        btn.__WAB_IconBackdrop:Hide()
        btn.__WAB_BackdropShown = false
    end
end

-- Bar mapping for per-bar cooldown modes (Bar 1..8)
local function GetBarKeyForButton(btn)
    local n = btn and btn.GetName and btn:GetName()
    if not n then return nil end
    if n:match("^ActionButton%d+$") then return "bar1" end
    if n:match("^MultiBarBottomLeftButton%d+$") then return "bar2" end
    if n:match("^MultiBarBottomRightButton%d+$") then return "bar3" end
    if n:match("^MultiBarRightButton%d+$") then return "bar4" end
    if n:match("^MultiBarLeftButton%d+$") then return "bar5" end
    if n:match("^MultiBar5Button%d+$") then return "bar6" end
    if n:match("^MultiBar6Button%d+$") then return "bar7" end
    if n:match("^MultiBar7Button%d+$") then return "bar8" end
    return nil
end

local function GetDimModeForButton(btn)
    local barKey = GetBarKeyForButton(btn)
    if not DB or not DB.barDimMode then
        return "vertex"
    end
    local mode = barKey and DB.barDimMode[barKey] or nil
    if mode ~= "alpha" and mode ~= "vertex" then
        return "vertex"
    end
    return mode
end

local function GetShowMacroNamesForButton(btn)
    local barKey = GetBarKeyForButton(btn)
    if not DB or not barKey then
        return SHOW_MACRO_NAMES
    end

    if DB.barShowMacroNames and DB.barShowMacroNames[barKey] ~= nil then
        return DB.barShowMacroNames[barKey] == true
    end

    return SHOW_MACRO_NAMES
end

local function EnsureBarMacroNameDefaults()
    DB.barShowMacroNames = DB.barShowMacroNames or {}
    local defaultValue = (DB.showMacroNames ~= false)
    for i = 1, 8 do
        local k = "bar" .. i
        if DB.barShowMacroNames[k] == nil then
            DB.barShowMacroNames[k] = defaultValue
        end
    end
end

------------------------------------------------------------
-- Per-button styling (default action bars only)
------------------------------------------------------------
local function ApplyTextAndNameFont(btn)
    if not btn or not IsDefaultActionBarButton(btn) then return end

    EnsureIconBackdrop(btn)
    UpdateIconBackdrop(btn)

    local count  = btn.Count
    local nameFS = btn.Name
    local hotkey = btn.HotKey

    -- Hard block "[]": Blizzard may briefly set it on hover/update
    if hotkey and not hotkey.__WAB_SetTextHooked then
        hotkey.__WAB_SetTextHooked = true
        hooksecurefunc(hotkey, "SetText", function(fs, txt)
            if txt == "[]" or not SHOW_KEYBINDS then
                if txt ~= "" then
                    fs:SetText("")
                end
                fs:Hide()
                fs.__WAB_Visible = false
            end
        end)
    end

    -- Keybind visibility (hide unbound to avoid "[]")
    if hotkey then
        local shouldShow = false
        if SHOW_KEYBINDS then
            local bindingID = btn.bindingAction or btn.commandName
            if bindingID then
                local k1, k2 = GetBindingKey(bindingID)
                shouldShow = (k1 ~= nil or k2 ~= nil)
            end
        end
        if hotkey.__WAB_Visible ~= shouldShow then
            hotkey.__WAB_Visible = shouldShow
            if shouldShow then
                hotkey:Show()
            else
                hotkey:SetText("")
                hotkey:Hide()
            end
        end
    end

    -- Macro name (gold)
    if nameFS then
        local size = IsBar1Button(btn) and NAME_FONT_SIZE_BAR1 or NAME_FONT_SIZE_OTHERS
        local showMacroNames = GetShowMacroNamesForButton(btn)
        SafeSetNameFont(nameFS, CUSTOM_NAME_FONT, size, NAME_FLAGS)
        local nr, ng, nb = nameFS:GetTextColor()
        if nr ~= goldColor.r or ng ~= goldColor.g or nb ~= goldColor.b then
            nameFS:SetTextColor(goldColor.r, goldColor.g, goldColor.b)
        end
        if nameFS.__WAB_NameShown ~= showMacroNames then
            nameFS:SetShown(showMacroNames)
            nameFS.__WAB_NameShown = showMacroNames
        end
        if nameFS.__WAB_NameY ~= NAME_Y_OFFSET then
            nameFS:ClearAllPoints()
            nameFS:SetPoint("BOTTOM", btn, "BOTTOM", 0, NAME_Y_OFFSET)
            nameFS.__WAB_NameY = NAME_Y_OFFSET
        end
    end

    -- Count / charges text (default position)
    if count then
        if not count.__WAB_Shadow then
            count:SetShadowColor(0, 0, 0, 0.8)
            count:SetShadowOffset(1, -1)
            count.__WAB_Shadow = true
        end

        local isBar1 = IsBar1Button(btn)
        local file, currentSize, flags = count:GetFont()
        local desired = isBar1 and COUNT_FONT_SIZE_BAR1 or COUNT_FONT_SIZE_OTHERS
        local desiredFlags = flags or COUNT_FLAGS
        if currentSize ~= desired or count.__WAB_CountFlags ~= desiredFlags then
            count:SetFont(file or "Fonts\\FRIZQT__.TTF", desired, desiredFlags)
            count.__WAB_CountFlags = desiredFlags
        end
    end
end

local function ApplyAll(btn)
    ApplyTextAndNameFont(btn)
end

------------------------------------------------------------
-- Button iteration (default action bars)
------------------------------------------------------------
local prefixes = {
    "ActionButton",
    "MultiBarBottomLeftButton","MultiBarBottomRightButton",
    "MultiBarRightButton","MultiBarLeftButton",
    "MultiBar5Button","MultiBar6Button","MultiBar7Button",
}

local function IterateButtons(func)
    for _, p in ipairs(prefixes) do
        for i = 1, 24 do
            local b = _G[p..i]
            if b then SafelyCallButton(func, b) end
        end
    end
end

------------------------------------------------------------
-- Cooldown curves
------------------------------------------------------------
local desaturationCurve, alphaCurve, iconAlphaCurve

local function InitCurves()
    if desaturationCurve then return end

    desaturationCurve = C_CurveUtil.CreateCurve()
    desaturationCurve:SetType(Enum.LuaCurveType.Step)
    desaturationCurve:AddPoint(0, 0)
    desaturationCurve:AddPoint(0.001, 1)

    alphaCurve = C_CurveUtil.CreateCurve()
    alphaCurve:SetType(Enum.LuaCurveType.Step)
    alphaCurve:AddPoint(0, 1)
    alphaCurve:AddPoint(0.001, 0.33)

    iconAlphaCurve = C_CurveUtil.CreateCurve()
    iconAlphaCurve:SetType(Enum.LuaCurveType.Step)
    iconAlphaCurve:AddPoint(0, 1)
    iconAlphaCurve:AddPoint(0.001, 0.10) -- icon alpha while on cooldown (vertex mode)
end

local function GetActionCooldownDurationObject(actionSlot)
    local cooldownInfo = C_ActionBar.GetActionCooldown(actionSlot)
    if not cooldownInfo or not cooldownInfo.isActive or cooldownInfo.isOnGCD then
        return nil
    end

    local locInfo = C_ActionBar.GetActionLossOfControlCooldownInfo(actionSlot)
    if locInfo and locInfo.isActive and locInfo.shouldReplaceNormalCooldown then
        return C_ActionBar.GetActionLossOfControlCooldownDuration(actionSlot)
    end

    return C_ActionBar.GetActionCooldownDuration(actionSlot)
end

------------------------------------------------------------
-- Cooldown dim/desaturate (per-bar mode)
------------------------------------------------------------
local function updateCooldown(button)
    InitCurves()

    local duration

    local actionType, actionID = GetActionInfo(button.action)
    if actionType == "item" then
        local startTime, durationSecond = C_Item.GetItemCooldown(actionID)
        if durationSecond and durationSecond > 1.5 then
            duration = C_DurationUtil.CreateDuration()
            duration:SetTimeFromStart(startTime, durationSecond)
        end
    elseif actionType then
        duration = GetActionCooldownDurationObject(button.action)
    end

    if duration then
        button.icon:SetDesaturation(duration:EvaluateRemainingDuration(desaturationCurve))

        local mode = GetDimModeForButton(button)
        if mode == "alpha" then
            button:SetAlpha(duration:EvaluateRemainingDuration(alphaCurve))
            button.icon:SetAlpha(1)
        else
            button:SetAlpha(1)
            button.icon:SetAlpha(duration:EvaluateRemainingDuration(iconAlphaCurve))
        end
    else
        button.icon:SetDesaturation(0)
        button:SetAlpha(1)
        button.icon:SetAlpha(1)
    end
end

local function SafelyUpdateCooldown(button)
    SafelyCallButton(updateCooldown, button)
end

local function SafelyApplyAll(button)
    SafelyCallButton(ApplyAll, button)
end

local function HandleCooldownDone(button)
    SafelyUpdateCooldown(button)
    SafelyApplyAll(button)
    C_Timer.After(0.05, function()
        SafelyApplyAll(button)
    end)
end

local function RefreshCooldownVisuals()
    for prefix, numButtons in next, {
        ActionButton = 12,
        MultiBarBottomLeftButton = 12,
        MultiBarBottomRightButton = 12,
        MultiBarLeftButton = 12,
        MultiBarRightButton = 12,
        MultiBar5Button = 12,
        MultiBar6Button = 12,
        MultiBar7Button = 12,
    } do
        for i = 1, numButtons do
            local b = _G[prefix .. i]
            if b and b.icon and b.action then
                SafelyUpdateCooldown(b)
            end
        end
    end
end

local pendingFullRefresh = false
local pendingCooldownRefresh = false

local function ScheduleFullRefresh()
    if pendingFullRefresh then return end
    pendingFullRefresh = true
    C_Timer.After(0.15, function()
        pendingFullRefresh = false
        IterateButtons(ApplyAll)
        RefreshCooldownVisuals()
    end)
end

local function ScheduleCooldownRefresh()
    if pendingCooldownRefresh then return end
    pendingCooldownRefresh = true
    C_Timer.After(0.15, function()
        pendingCooldownRefresh = false
        RefreshCooldownVisuals()
    end)
end

local function HookCooldownUpdates()
    for prefix, numButtons in next, {
        ActionButton = 12,
        MultiBarBottomLeftButton = 12,
        MultiBarBottomRightButton = 12,
        MultiBarLeftButton = 12,
        MultiBarRightButton = 12,
        MultiBar5Button = 12,
        MultiBar6Button = 12,
        MultiBar7Button = 12,
    } do
        for index = 1, numButtons do
            local button = _G[prefix .. index]
            if button and not button.__WAB_UpdateActionHooked then
                button.__WAB_UpdateActionHooked = true
                hooksecurefunc(button, "UpdateAction", SafelyUpdateCooldown)
                if button.cooldown then
                    button.cooldown:HookScript("OnCooldownDone", function(cooldown)
                        local owner = cooldown:GetParent()
                        if owner then
                            HandleCooldownDone(owner)
                        end
                    end)
                end
            end
        end
    end
end

local function HookButton(btn)
    if not btn or not IsDefaultActionBarButton(btn) then return end
    if btn.__WAB_ButtonHooked then return end
    btn.__WAB_ButtonHooked = true
    if type(btn.UpdateCooldown) == "function" then
        hooksecurefunc(btn, "UpdateCooldown", SafelyApplyAll)
    end
    if type(btn.Update) == "function" then
        hooksecurefunc(btn, "Update", SafelyApplyAll)
    end
end

------------------------------------------------------------
-- Init
------------------------------------------------------------
local function InitialSetup()
    IterateButtons(function(b)
        HookButton(b)
        ApplyAll(b)
    end)
end

------------------------------------------------------------
-- Public apply function (used by Options file)
------------------------------------------------------------
function _G.WhatevrOCD_ActionBarTweaks_ApplySettings()
    if not DB then return end
    SHOW_MACRO_NAMES = (DB.showMacroNames ~= false)
    SHOW_KEYBINDS    = (DB.showKeybinds   ~= false)
    SHOW_BACKDROP    = (DB.showBackdrop   == true)
    EnsureBarMacroNameDefaults()

    ScheduleFullRefresh()
end

------------------------------------------------------------
-- Events + periodic refresh
------------------------------------------------------------
local events = {
    "PLAYER_ENTERING_WORLD","ACTIONBAR_UPDATE_COOLDOWN","SPELL_UPDATE_CHARGES",
    "SPELL_UPDATE_COOLDOWN","UPDATE_SHAPESHIFT_FORM","ACTIONBAR_SLOT_CHANGED","UPDATE_BINDINGS",
    "ACTIONBAR_UPDATE_USABLE","ACTIONBAR_UPDATE_STATE","PLAYER_REGEN_ENABLED","ACTIONBAR_PAGE_CHANGED",
    "UPDATE_VEHICLE_ACTIONBAR","SPELLS_CHANGED","PLAYER_TALENT_UPDATE","PLAYER_SPECIALIZATION_CHANGED",
    "UPDATE_MACROS","PLAYER_EQUIPMENT_CHANGED","BAG_UPDATE_COOLDOWN","ACTIONBAR_SHOWGRID","ACTIONBAR_HIDEGRID",
}
local function EnsureBarDimDefaults()
    DB.barDimMode = DB.barDimMode or {}
    for i = 1, 8 do
        local k = "bar"..i
        if DB.barDimMode[k] ~= "alpha" and DB.barDimMode[k] ~= "vertex" then
            DB.barDimMode[k] = "vertex"
        end
    end
end

local function HandleEvent(_, evt)
    if evt == "PLAYER_ENTERING_WORLD" then
        InitCurves()
        InitialSetup()
        ScheduleFullRefresh()
    else
        if evt == "ACTIONBAR_UPDATE_COOLDOWN"
            or evt == "SPELL_UPDATE_COOLDOWN"
            or evt == "SPELL_UPDATE_CHARGES"
            or evt == "BAG_UPDATE_COOLDOWN" then
            ScheduleCooldownRefresh()
        else
            ScheduleFullRefresh()
        end
    end
end

local module = {
    id = "actionBarTweaks",
    name = "Action Bars",
    settingsName = "Action Bars",
    description = "Customizes action-bar cooldown visuals, macro text, keybinds, and icon backdrops.",
    defaultEnabled = true,
}

function module:OnEnable()
    EnsureDB()
    DB.showMacroNames = (DB.showMacroNames ~= nil) and DB.showMacroNames or true
    DB.showKeybinds   = (DB.showKeybinds   ~= nil) and DB.showKeybinds   or true
    DB.showBackdrop   = (DB.showBackdrop   ~= nil) and DB.showBackdrop   or false
    EnsureBarDimDefaults()
    EnsureBarMacroNameDefaults()

    SHOW_MACRO_NAMES = DB.showMacroNames
    SHOW_KEYBINDS = DB.showKeybinds
    SHOW_BACKDROP = DB.showBackdrop

    HookCooldownUpdates()

    local eventFrame = CreateFrame("Frame")
    for _, event in ipairs(events) do
        eventFrame:RegisterEvent(event)
    end
    eventFrame:SetScript("OnEvent", HandleEvent)

    if type(_G.WhatevrOCD_ActionBarTweaks_CreateSettings) == "function" then
        _G.WhatevrOCD_ActionBarTweaks_CreateSettings()
    end
end

if core and type(core.RegisterModule) == "function" then
    core:RegisterModule(module.id, module)
else
    local startup = CreateFrame("Frame")
    startup:RegisterEvent("ADDON_LOADED")
    startup:SetScript("OnEvent", function(_, _, loadedAddon)
        if loadedAddon == addonName then
            module:OnEnable()
        end
    end)
end

-- NOTE: Removed unbounded periodic refresh loop to avoid constant CPU usage.
-- Updates are driven by events registered above.
