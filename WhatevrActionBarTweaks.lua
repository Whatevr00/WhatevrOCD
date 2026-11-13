-- Feature bundle. Sections keep independent local scopes and original load order.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrActionBarTweaks.lua
-- WhatevrActionBarTweaks.lua
-- Action-bar styling and cooldown presentation.
-- Includes:
--   - Per-actionbar Dark/Clear cooldown presentation
--   - Prevent "[]" hotkey flicker by hooking HotKey:SetText and blanking "[]"
--   - Optional dark square icon backdrop toggle
--   - Cooldown desaturation and icon-only alpha without breaking resource tint
-- Notes:
--   - Options panel is in WhatevrActionBarTweaks_options.lua
--   - Ensure your .toc loads core FIRST, then options.

local _, core = ...
core:RegisterDatabaseRootKey("account", "actionBarTweaks")
local DB

local MODE_DARK = "dark"
local MODE_CLEAR = "clear"

local BAR_DEFINITIONS = {
    {key = "bar1", prefix = "ActionButton", label = "Bar 1", isPrimary = true, buttonCount = 12},
    {key = "bar2", prefix = "MultiBarBottomLeftButton", label = "Bar 2", buttonCount = 12},
    {key = "bar3", prefix = "MultiBarBottomRightButton", label = "Bar 3", buttonCount = 12},
    {key = "bar4", prefix = "MultiBarRightButton", label = "Bar 4", buttonCount = 12},
    {key = "bar5", prefix = "MultiBarLeftButton", label = "Bar 5", buttonCount = 12},
    {key = "bar6", prefix = "MultiBar5Button", label = "Bar 6", buttonCount = 12},
    {key = "bar7", prefix = "MultiBar6Button", label = "Bar 7", buttonCount = 12},
    {key = "bar8", prefix = "MultiBar7Button", label = "Bar 8", buttonCount = 12},
}

local function NormalizeDimMode(mode)
    if mode == MODE_CLEAR or mode == "alpha" then
        return MODE_CLEAR
    end
    return MODE_DARK
end

local ACTION_BAR_DEFAULTS = {
    showMacroNames = true,
    macroFontSize = 12,
    showKeybinds = true,
    showBackdrop = false,
    showCooldownDecimals = false,
    showOutOfRangeTint = true,
    useClassColorCooldownText = true,
    extraActionArtClickThrough = false,
}

local function NormalizeMacroFontSize(value, default)
    if type(value) ~= "number" or value ~= value then return default end
    return math.max(8, math.min(32, math.floor(value + 0.5)))
end

local ACTION_BAR_KEYS = { barDimMode = true, macroFontSizeRevision = true }
for key in pairs(ACTION_BAR_DEFAULTS) do ACTION_BAR_KEYS[key] = true end

core:RegisterDatabaseMigration("actionBarTweaksLegacy", 10, function()
    local legacy = type(WhatevrOCDDB.convenience) == "table" and WhatevrOCDDB.convenience or nil
    if not legacy then return end
    local database = type(WhatevrOCDDB.actionBarTweaks) == "table" and WhatevrOCDDB.actionBarTweaks or {}
    WhatevrOCDDB.actionBarTweaks = database
    if type(database.extraActionArtClickThrough) == "boolean" then return end
    local legacyValue = rawget(legacy, "extraActionArtClickThrough")
    local legacyModules = WhatevrOCDDB.core and WhatevrOCDDB.core.modulesEnabled
    local legacyActive = type(legacyModules) == "table" and rawget(legacyModules, "convenience") == true
    if legacyValue ~= nil then
        database.extraActionArtClickThrough = legacyActive and legacyValue == true
    else
        database.extraActionArtClickThrough = legacyActive
    end
end)

local function EnsureActionBarDatabase()
    if type(WhatevrOCDDB) ~= "table" then
        WhatevrOCDDB = {}
    end
    if type(WhatevrOCDDB.actionBarTweaks) ~= "table" then
        WhatevrOCDDB.actionBarTweaks = {}
    end

    local database = WhatevrOCDDB.actionBarTweaks
    -- Upgrade the old default once, then retain subsequent slider changes.
    if database.macroFontSizeRevision ~= 1 then
        if database.macroFontSize == nil or database.macroFontSize == 10 then
            database.macroFontSize = ACTION_BAR_DEFAULTS.macroFontSize
        end
        database.macroFontSizeRevision = 1
    end
    for key, defaultValue in pairs(ACTION_BAR_DEFAULTS) do
        if type(defaultValue) == "number" then
            database[key] = NormalizeMacroFontSize(database[key], defaultValue)
        elseif type(database[key]) ~= "boolean" then
            database[key] = defaultValue
        end
    end

    if type(database.barDimMode) ~= "table" then
        database.barDimMode = {}
    end
    local barKeys = {}
    for _, definition in ipairs(BAR_DEFINITIONS) do
        barKeys[definition.key] = true
        database.barDimMode[definition.key] = NormalizeDimMode(database.barDimMode[definition.key])
    end
    core:PruneDatabaseTable(database.barDimMode, barKeys)
    core:PruneDatabaseTable(database, ACTION_BAR_KEYS)

    return database
end

core.ActionBarTweaksShared = {
    barDefinitions = BAR_DEFINITIONS,
    modeDark = MODE_DARK,
    modeClear = MODE_CLEAR,
    NormalizeDimMode = NormalizeDimMode,
    EnsureDatabase = EnsureActionBarDatabase,
    NormalizeMacroFontSize = NormalizeMacroFontSize,
    defaultMacroFontSize = ACTION_BAR_DEFAULTS.macroFontSize,
}

local reportedButtonErrors = {}

local function SafelyCallButton(callback, ...)
    local succeeded, result = pcall(callback, ...)
    if succeeded then
        return true, result
    end

    local errorMessage = tostring(result)
    if not reportedButtonErrors[errorMessage] then
        reportedButtonErrors[errorMessage] = true
        local errorHandler = geterrorhandler and geterrorhandler()
        if type(errorHandler) == "function" then
            pcall(errorHandler, errorMessage)
        end
    end
    return false
end

-- Behavior toggles
local SHOW_KEYBINDS     = true
local SHOW_BACKDROP     = false
local SHOW_COOLDOWN_DECIMALS = false
local SHOW_OUT_OF_RANGE_TINT = true
local USE_CLASS_COLOR_COOLDOWN_TEXT = true
local EXTRA_ACTION_ART_CLICK_THROUGH = false
local runtimeEnabled = false
local runtimeGeneration = 0
local pendingExtraActionMouseUpdate = false
local originalExtraActionMouse = setmetatable({}, {__mode = "k"})
local originalVisuals = setmetatable({}, {__mode = "k"})
local pendingVisualRestore = false
local capturedButtons = setmetatable({}, {__mode = "k"})
local restoreAttempts = 0
local eventFrame
local Unpack = unpack or table.unpack

-- Save only properties we modify, before their first modification.
local function CaptureProperty(object, getter, setter)
    if not object or type(object[getter]) ~= "function" then return true end
    local state = originalVisuals[object]
    if not state then state = {}; originalVisuals[object] = state end
    if state[setter] then return true end
    local values = { object[getter](object) }
    for _, value in ipairs(values) do
        if issecretvalue and issecretvalue(value) then return false end
    end
    if values[1] ~= nil then state[setter] = values end
    return true
end

local function CaptureButtonVisuals(button)
    if capturedButtons[button] then return end
    local complete = true
    local function Capture(object, getter, setter)
        if not CaptureProperty(object, getter, setter) then complete = false end
    end
    Capture(button.icon, "GetAlpha", "SetAlpha")
    Capture(button.icon, "GetDesaturation", "SetDesaturation")
    Capture(button.HotKey, "IsShown", "SetShown")
    Capture(button.HotKey, "GetText", "SetText")
    Capture(button.Name, "IsShown", "SetShown")
    Capture(button.Name, "GetFont", "SetFont")
    Capture(button.Name, "GetTextColor", "SetTextColor")
    if button.Name then
        local state = originalVisuals[button.Name]
        if not state.points then
            -- Publish anchors only after every point has been read. A failed
            -- read must not leave a partial snapshot that looks complete.
            local points, pointsComplete = {}, true
            local count = button.Name:GetNumPoints()
            if issecretvalue and issecretvalue(count) then
                pointsComplete = false
            else
                for index = 1, count do
                    local point = { button.Name:GetPoint(index) }
                    for _, value in pairs(point) do
                        if issecretvalue and issecretvalue(value) then pointsComplete = false end
                    end
                    points[index] = point
                end
            end
            if pointsComplete then state.points = points else complete = false end
        end
    end
    Capture(button.Count, "GetFont", "SetFont")
    Capture(button.Count, "GetShadowColor", "SetShadowColor")
    Capture(button.Count, "GetShadowOffset", "SetShadowOffset")
    capturedButtons[button] = complete
end

local function RestoreVisuals()
    if InCombatLockdown and InCombatLockdown() then
        pendingVisualRestore = true
        return
    end
    pendingVisualRestore = false
    for object, state in pairs(originalVisuals) do
        for setter, values in pairs(state) do
            local succeeded = SafelyCallButton(function()
                if setter == "points" then
                    object:ClearAllPoints()
                    for _, point in ipairs(values) do object:SetPoint(Unpack(point)) end
                else
                    local result = object[setter](object, Unpack(values))
                    if setter == "SetFont" and result ~= true then
                        error("WhatevrOCD could not restore an action-bar font", 0)
                    end
                end
            end, object)
            if succeeded then state[setter] = nil end
        end
        if not next(state) then originalVisuals[object] = nil end
    end
end

local function GetExtraActionArtFrames()
    local frames = {}
    if _G.ExtraActionBarFrame then frames[#frames + 1] = _G.ExtraActionBarFrame end
    if _G.ExtraAbilityContainer then frames[#frames + 1] = _G.ExtraAbilityContainer end
    if _G.ZoneAbilityFrame and _G.ZoneAbilityFrame.Style then frames[#frames + 1] = _G.ZoneAbilityFrame.Style end
    return frames
end

local function ApplyExtraActionClickThrough()
    if InCombatLockdown and InCombatLockdown() then
        pendingExtraActionMouseUpdate = true
        return
    end

    pendingExtraActionMouseUpdate = false
    for _, frame in ipairs(GetExtraActionArtFrames()) do
        if frame and frame.EnableMouse then
            if originalExtraActionMouse[frame] == nil then
                originalExtraActionMouse[frame] = frame:IsMouseEnabled() == true
            end
            if EXTRA_ACTION_ART_CLICK_THROUGH then
                frame:EnableMouse(false)
            else
                frame:EnableMouse(originalExtraActionMouse[frame])
            end
        end
    end
end

-- Custom font for macro/name text (place your .ttf in Fonts/)
local CUSTOM_NAME_FONT  = "Interface\\AddOns\\WhatevrOCD\\Fonts\\MyFont.ttf"
local FALLBACK_NAME_FONT = "Fonts\\FRIZQT__.TTF"
local NAME_FLAGS        = "OUTLINE"
local nameFontRetries = setmetatable({}, { __mode = "k" })
local NAME_FONT_RETRY_DELAYS = { 0.25, 1, 3 }

-- Macro/macro-name positions & sizes
local NAME_Y_OFFSET         = 4

-- Count text: Bar 1 bigger (22); others 20 (font size only, position is default)
local COUNT_FONT_SIZE_BAR1   = 22
local COUNT_FONT_SIZE_OTHERS = 20
local COUNT_FLAGS            = "OUTLINE"

-- Backdrop style
local BACKDROP_ALPHA = 0.50 -- tweak if desired
local OUT_OF_RANGE_TINT = {r = 1.0, g = 0.05, b = 0.05, a = 0.45}

-- Colors
local goldColor  = {r = 1.0, g = 0.82, b = 0.0}

------------------------------------------------------------
-- Helpers
------------------------------------------------------------
local function GetBarDefinitionForButton(btn)
    if btn and btn.__WAB_BarDefinition then
        return btn.__WAB_BarDefinition
    end

    local n = btn and btn.GetName and btn:GetName()
    if not n then return nil end

    for _, definition in ipairs(BAR_DEFINITIONS) do
        if n:match("^" .. definition.prefix .. "%d+$") then
            btn.__WAB_BarDefinition = definition
            return definition
        end
    end
    return nil
end

local function IsBar1Button(btn)
    local definition = GetBarDefinitionForButton(btn)
    return definition and definition.isPrimary == true
end

local function IsDefaultActionBarButton(btn)
    return GetBarDefinitionForButton(btn) ~= nil
end

local function ApplyMacroFont(fs)
    if not fs or not fs.SetFont then return end
    local file, size = CUSTOM_NAME_FONT, DB.macroFontSize
    local retry = nameFontRetries[fs]
    if file == CUSTOM_NAME_FONT and retry and (retry.pending or retry.exhausted) then
        file = FALLBACK_NAME_FONT
    end
    -- Read the live font: login and other addons can replace it after our write.
    local currentFile, currentSize, currentFlags = fs:GetFont()
    if not (issecretvalue and (issecretvalue(currentFile)
        or issecretvalue(currentSize) or issecretvalue(currentFlags)))
        and currentFile == file and currentSize == size and currentFlags == NAME_FLAGS then
        return
    end

    fs.__WAB_ApplyingNameFont = true
    local succeeded, fontSet = pcall(fs.SetFont, fs, file, size, NAME_FLAGS)
    if (not succeeded or fontSet ~= true) and file == CUSTOM_NAME_FONT then
        -- A failed font load is local to this label and may be temporary.
        -- Keep readable text while retrying, without poisoning other buttons.
        retry = retry or { attempts = 0 }
        nameFontRetries[fs] = retry
        local delay = NAME_FONT_RETRY_DELAYS[retry.attempts + 1]
        if delay then
            retry.attempts = retry.attempts + 1
            retry.pending = true
            local generation = runtimeGeneration
            C_Timer.After(delay, function()
                if not runtimeEnabled or runtimeGeneration ~= generation or nameFontRetries[fs] ~= retry then return end
                retry.pending = false
                SafelyCallButton(ApplyMacroFont, fs)
            end)
        else
            retry.exhausted = true
        end
        file = FALLBACK_NAME_FONT
        pcall(fs.SetFont, fs, file, size, NAME_FLAGS)
    elseif succeeded and fontSet == true and file == CUSTOM_NAME_FONT then
        nameFontRetries[fs] = nil
    end
    fs.__WAB_ApplyingNameFont = nil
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

local function EnsureOutOfRangeTint(btn)
    if not btn or btn.__WAB_OutOfRangeTint then return end
    local icon = btn.icon
    if not icon then return end

    local tint = btn:CreateTexture(nil, "ARTWORK", nil, 7)
    tint:SetAllPoints(icon)
    tint:SetColorTexture(
        OUT_OF_RANGE_TINT.r,
        OUT_OF_RANGE_TINT.g,
        OUT_OF_RANGE_TINT.b,
        OUT_OF_RANGE_TINT.a
    )
    if btn.IconMask and tint.AddMaskTexture then
        pcall(tint.AddMaskTexture, tint, btn.IconMask)
    end
    tint:Hide()

    btn.__WAB_OutOfRangeTint = tint
    btn.__WAB_IsOutOfRange = false
    btn.__WAB_RangeAction = btn.action
end

local function UpdateOutOfRangeTint(btn)
    if not btn or not btn.__WAB_OutOfRangeTint then return end

    btn.__WAB_OutOfRangeTint:SetShown(
        SHOW_OUT_OF_RANGE_TINT and btn.__WAB_IsOutOfRange == true
    )
end

local function SetButtonOutOfRange(btn, isOutOfRange)
    if not btn or not IsDefaultActionBarButton(btn) then return end
    btn.__WAB_IsOutOfRange = isOutOfRange == true
    UpdateOutOfRangeTint(btn)
end

local rangeIndicatorHookInstalled = false

local function EnsureRangeIndicatorHook()
    if rangeIndicatorHookInstalled or type(ActionButton_UpdateRangeIndicator) ~= "function" then
        return
    end

    hooksecurefunc("ActionButton_UpdateRangeIndicator", function(button, checksRange, inRange)
        if not runtimeEnabled then return end
        SetButtonOutOfRange(button, checksRange == true and inRange == false)
    end)
    rangeIndicatorHookInstalled = true
end

-- Bar mapping for per-bar cooldown modes (Bar 1..8)
local function GetBarKeyForButton(btn)
    local definition = GetBarDefinitionForButton(btn)
    return definition and definition.key or nil
end

local function GetDimModeForButton(btn)
    local barKey = GetBarKeyForButton(btn)
    if not DB or not DB.barDimMode then
        return MODE_DARK
    end
    return NormalizeDimMode(barKey and DB.barDimMode[barKey] or nil)
end

local function GetShowMacroNamesForButton(btn)
    local shouldShow = DB.showMacroNames ~= false
    if shouldShow and btn and btn.action and C_ActionBar and C_ActionBar.UsesActionText then
        local succeeded, usesActionText = pcall(C_ActionBar.UsesActionText, btn.action)
        if succeeded then
            shouldShow = usesActionText == true
        end
    end
    return shouldShow
end

local cachedPlayerClassColor

local function GetPlayerClassColor()
    if cachedPlayerClassColor then
        return cachedPlayerClassColor:GetRGBA()
    end

    local _, classFilename = UnitClass("player")
    if C_ClassColor and C_ClassColor.GetClassColor then
        local color = C_ClassColor.GetClassColor(classFilename)
        if color then
            cachedPlayerClassColor = color
            return color:GetRGBA()
        end
    end

    if not (issecretvalue and issecretvalue(classFilename)) then
        local color = classFilename and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFilename]
        if color then
            return color.r, color.g, color.b, color.a or 1
        end
    end
    return 1, 1, 1, 1
end

local function ApplyCooldownFrameStyle(btn, cooldownInfo)
    local cooldown = btn and btn.cooldown
    if not cooldown or not cooldown.SetCountdownMillisecondsThreshold then return end

    local mode = GetDimModeForButton(btn)
    if not cooldownInfo and btn.action and C_ActionBar and C_ActionBar.GetActionCooldown then
        cooldownInfo = C_ActionBar.GetActionCooldown(btn.action)
    end
    local drawSwipe = mode == MODE_CLEAR or (cooldownInfo and cooldownInfo.isOnGCD == true) or false
    if CaptureProperty(cooldown, "GetDrawSwipe", "SetDrawSwipe") then
        cooldown:SetDrawSwipe(drawSwipe)
    end

    local threshold = SHOW_COOLDOWN_DECIMALS and 10 or 0
    if CaptureProperty(cooldown, "GetCountdownMillisecondsThreshold", "SetCountdownMillisecondsThreshold") then
        cooldown:SetCountdownMillisecondsThreshold(threshold)
    end

    if cooldown.GetCountdownFontString then
        local fontString = cooldown:GetCountdownFontString()
        if fontString and fontString.SetTextColor
            and CaptureProperty(fontString, "GetTextColor", "SetTextColor") then
            local r, g, b, a
            if USE_CLASS_COLOR_COOLDOWN_TEXT then
                r, g, b, a = GetPlayerClassColor()
            else
                r, g, b, a = 1, 1, 1, 1
            end
            fontString:SetTextColor(r, g, b, a)
        end
    end
end

------------------------------------------------------------
-- Per-button initialization and settings
------------------------------------------------------------
local function InitializeButtonVisuals(btn)
    if not btn or not IsDefaultActionBarButton(btn) then return end
    if btn.__WAB_VisualsInitialized then return end
    CaptureButtonVisuals(btn)
    if not capturedButtons[btn] then return end

    EnsureIconBackdrop(btn)
    EnsureOutOfRangeTint(btn)

    local count  = btn.Count
    local nameFS = btn.Name
    local hotkey = btn.HotKey

    -- Hard block "[]": Blizzard may briefly set it on hover/update
    if hotkey and not hotkey.__WAB_TextHooked then
        hooksecurefunc(hotkey, "SetText", function(fs, txt)
            if not runtimeEnabled then return end
            if txt == "[]" or not SHOW_KEYBINDS then
                if txt ~= "" then
                    fs:SetText("")
                end
                fs:Hide()
            end
        end)
        hotkey.__WAB_TextHooked = true
    end

    -- Macro name (gold)
    if nameFS then
        nameFS:SetTextColor(goldColor.r, goldColor.g, goldColor.b)
        nameFS:ClearAllPoints()
        nameFS:SetPoint("BOTTOM", btn, "BOTTOM", 0, NAME_Y_OFFSET)
    end

    -- Count / charges text (default position)
    if count then
        count:SetShadowColor(0, 0, 0, 0.8)
        count:SetShadowOffset(1, -1)

        local isBar1 = IsBar1Button(btn)
        local file, _, flags = count:GetFont()
        local desired = isBar1 and COUNT_FONT_SIZE_BAR1 or COUNT_FONT_SIZE_OTHERS
        local desiredFlags = flags or COUNT_FLAGS
        count:SetFont(file or "Fonts\\FRIZQT__.TTF", desired, desiredFlags)
    end

    btn.__WAB_VisualsInitialized = true
end

local function ApplyButtonSettings(btn, skipCooldownStyle)
    if not btn or not IsDefaultActionBarButton(btn) then return end
    InitializeButtonVisuals(btn)
    if not btn.__WAB_VisualsInitialized then return end

    UpdateIconBackdrop(btn)
    UpdateOutOfRangeTint(btn)

    local hotkey = btn.HotKey
    if hotkey then
        if SHOW_KEYBINDS and type(btn.UpdateHotkeys) == "function" then
            -- Omitting buttonType makes Blizzard use ACTIONBUTTON even for
            -- secondary bars and overwrites the button's bindingAction.
            btn:UpdateHotkeys(btn.buttonType)
        else
            local shouldShow = false
            if SHOW_KEYBINDS then
                local bindingID = btn.bindingAction or btn.commandName
                if bindingID then
                    local k1, k2 = GetBindingKey(bindingID)
                    shouldShow = (k1 ~= nil or k2 ~= nil)
                end
            end
            if shouldShow then
                hotkey:Show()
            else
                hotkey:SetText("")
                hotkey:Hide()
            end
        end
    end

    local nameFS = btn.Name
    if nameFS then
        ApplyMacroFont(nameFS)
        local showMacroNames = GetShowMacroNamesForButton(btn)
        nameFS:SetShown(showMacroNames)
    end

    if not skipCooldownStyle then ApplyCooldownFrameStyle(btn) end
end

------------------------------------------------------------
-- Button iteration (default action bars)
------------------------------------------------------------
local cachedButtons

local function GetButtons()
    if cachedButtons then
        return cachedButtons
    end

    cachedButtons = {}
    for _, definition in ipairs(BAR_DEFINITIONS) do
        for index = 1, definition.buttonCount do
            local button = _G[definition.prefix .. index]
            if button then
                button.__WAB_BarDefinition = definition
                cachedButtons[#cachedButtons + 1] = button
            end
        end
    end
    return cachedButtons
end

local function IterateButtons(func)
    for _, button in ipairs(GetButtons()) do
        SafelyCallButton(func, button)
    end
end

local function RestoreButtonPresentation()
    RestoreVisuals()
    if pendingVisualRestore then
        eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    restoreAttempts = restoreAttempts + 1
    if next(originalVisuals) and restoreAttempts < 3 then
        local generation = runtimeGeneration
        C_Timer.After(0.2, function()
            if runtimeEnabled or generation ~= runtimeGeneration then return end
            RestoreButtonPresentation()
        end)
    end
    IterateButtons(function(button)
        if type(button.UpdateHotkeys) == "function" then button:UpdateHotkeys(button.buttonType) end
    end)
end

------------------------------------------------------------
-- Cooldown curves
------------------------------------------------------------
local desaturationCurve, darkIconAlphaCurve, clearIconAlphaCurve
local sharedDesaturationCurve, sharedDarkIconAlphaCurve, sharedClearIconAlphaCurve

local function CreateStepCurve(readyValue, cooldownValue)
    local curve = C_CurveUtil.CreateCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    curve:AddPoint(0, readyValue)
    curve:AddPoint(0.001, cooldownValue)
    return curve
end

local function InitCurves()
    if desaturationCurve then return end

    local desaturation = CreateStepCurve(0, 1)
    local darkAlpha = CreateStepCurve(1, 0.10)
    local clearAlpha = CreateStepCurve(1, 0.33)

    -- A shared category cooldown is intentionally less prominent than the
    -- action that actually triggered it.
    local sharedDesaturation = CreateStepCurve(0, 0.55)
    local sharedDarkAlpha = CreateStepCurve(1, 0.40)
    local sharedClearAlpha = CreateStepCurve(1, 0.60)
    desaturationCurve, darkIconAlphaCurve, clearIconAlphaCurve = desaturation, darkAlpha, clearAlpha
    sharedDesaturationCurve, sharedDarkIconAlphaCurve, sharedClearIconAlphaCurve = sharedDesaturation, sharedDarkAlpha, sharedClearAlpha
end

local function GetActionVisualCooldownDuration(actionSlot)
    local cooldownInfo = C_ActionBar.GetActionCooldown(actionSlot)
    local locInfo = C_ActionBar.GetActionLossOfControlCooldownInfo(actionSlot)
    if locInfo and locInfo.isActive and locInfo.shouldReplaceNormalCooldown then
        return C_ActionBar.GetActionLossOfControlCooldownDuration(actionSlot), cooldownInfo
    end
    if not cooldownInfo or not cooldownInfo.isActive then
        return nil, cooldownInfo
    end

    return C_ActionBar.GetActionCooldownDuration(actionSlot, true), cooldownInfo
end

local function GetBaseSpellID(spellID)
    if not spellID or not (C_Spell and C_Spell.GetBaseSpell) then
        return spellID
    end

    local succeeded, baseSpellID = pcall(C_Spell.GetBaseSpell, spellID)
    return succeeded and baseSpellID or spellID
end

local function IsSecretValue(value)
    return type(issecretvalue) == "function" and issecretvalue(value)
end

local function SpellIDsMatch(firstSpellID, secondSpellID)
    if IsSecretValue(firstSpellID) or IsSecretValue(secondSpellID) then
        return false
    end
    if not firstSpellID or not secondSpellID then
        return false
    end
    if firstSpellID == secondSpellID then
        return true
    end
    local firstBaseSpellID = GetBaseSpellID(firstSpellID)
    local secondBaseSpellID = GetBaseSpellID(secondSpellID)
    if IsSecretValue(firstBaseSpellID) or IsSecretValue(secondBaseSpellID) then
        return false
    end
    return firstBaseSpellID == secondBaseSpellID
end

local function GetActionSourceIDs(actionType, actionID)
    if actionType == "spell" then
        return actionID, nil
    elseif actionType == "item" then
        return nil, actionID
    elseif actionType ~= "macro" then
        return nil, nil
    end

    local spellID = GetMacroSpell and GetMacroSpell(actionID) or nil
    local itemID
    if GetMacroItem then
        local _, itemLink = GetMacroItem(actionID)
        if itemLink and C_Item and C_Item.GetItemInfoInstant then
            itemID = C_Item.GetItemInfoInstant(itemLink)
        end
    end
    return spellID, itemID
end

local function IsSharedCategoryCooldown(actionType, actionID, cooldownInfo)
    if IsSecretValue(actionType) or IsSecretValue(actionID) then
        return false
    end
    local category = cooldownInfo and cooldownInfo.activeCategory
    if not category or not (C_Spell and C_Spell.GetLastCategoryCooldownSource) then
        return false
    end

    local succeeded, sourceSpellID, sourceItemID = pcall(C_Spell.GetLastCategoryCooldownSource, category)
    if IsSecretValue(sourceSpellID) or IsSecretValue(sourceItemID) then
        -- Restricted combat values cannot be compared safely. Treat the
        -- cooldown as belonging to this action so it receives the full dim.
        return false
    end
    if not succeeded or (not sourceSpellID and not sourceItemID) then
        return false
    end

    local actionSpellID, actionItemID = GetActionSourceIDs(actionType, actionID)
    if IsSecretValue(actionSpellID) or IsSecretValue(actionItemID) then
        return false
    end
    if not actionSpellID and not actionItemID then
        return false
    end

    if sourceItemID and actionItemID == sourceItemID then
        return false
    end
    if sourceSpellID and SpellIDsMatch(actionSpellID, sourceSpellID) then
        return false
    end
    return true
end

------------------------------------------------------------
-- Cooldown dim/desaturate (per-bar mode)
------------------------------------------------------------
local function RefreshButtonCooldownVisual(button)
    InitCurves()
    if not capturedButtons[button] then
        SafelyCallButton(CaptureButtonVisuals, button)
    end

    local duration, cooldownInfo

    local actionType, actionID = GetActionInfo(button.action)
    if actionType then
        duration, cooldownInfo = GetActionVisualCooldownDuration(button.action)
    end

    if duration then
        -- Shared-category emphasis is optional; lookup failures must never
        -- leave an active cooldown looking ready.
        local classified, isSharedCooldown = SafelyCallButton(IsSharedCategoryCooldown, actionType, actionID, cooldownInfo)
        isSharedCooldown = classified and isSharedCooldown == true
        local mode = GetDimModeForButton(button)
        local desaturation = isSharedCooldown and sharedDesaturationCurve or desaturationCurve
        local iconAlpha
        if isSharedCooldown then
            iconAlpha = mode == MODE_CLEAR and sharedClearIconAlphaCurve or sharedDarkIconAlphaCurve
        else
            iconAlpha = mode == MODE_CLEAR and clearIconAlphaCurve or darkIconAlphaCurve
        end

        button.icon:SetDesaturation(duration:EvaluateRemainingDuration(desaturation))
        button.icon:SetAlpha(duration:EvaluateRemainingDuration(iconAlpha))
    else
        button.icon:SetDesaturation(0)
        button.icon:SetAlpha(1)
    end
    -- Cosmetic reads and countdown formatting must not prevent the essential
    -- icon cooldown update above from taking effect.
    ApplyCooldownFrameStyle(button, cooldownInfo)
end

local function SafelyRefreshButtonCooldownVisual(button)
    SafelyCallButton(RefreshButtonCooldownVisual, button)
end

local function RefreshAllCooldownVisuals()
    for _, button in ipairs(GetButtons()) do
        if button.icon and button.action then
            SafelyRefreshButtonCooldownVisual(button)
        end
    end
end

local buttonRefreshQueued = false
local buttonRefreshIncludesCooldowns = false
-- Coalesce bursts of button callbacks into one short, targeted refresh batch.
local cooldownRefreshQueued = false
local queuedCooldownButtons = {}
local refreshAllCooldownButtons = false

local function QueueButtonRefresh(includeCooldowns)
    if not runtimeEnabled then return end
    if includeCooldowns then
        buttonRefreshIncludesCooldowns = true
    end
    if buttonRefreshQueued then return end
    buttonRefreshQueued = true
    local generation = runtimeGeneration
    C_Timer.After(0.15, function()
        if generation ~= runtimeGeneration then return end
        buttonRefreshQueued = false
        local refreshCooldowns = buttonRefreshIncludesCooldowns
        buttonRefreshIncludesCooldowns = false
        if not runtimeEnabled then return end

        IterateButtons(function(button) ApplyButtonSettings(button, refreshCooldowns) end)
        if refreshCooldowns then
            RefreshAllCooldownVisuals()
        end
    end)
end

local function QueueFullButtonRefresh()
    QueueButtonRefresh(true)
end

local function QueueButtonSettingsRefresh()
    QueueButtonRefresh(false)
end

local pendingNameFonts = {}
local nameFontRefreshQueued = false
local function QueueNameFontRefresh(fontString)
    if not runtimeEnabled then return end
    pendingNameFonts[fontString] = true
    if nameFontRefreshQueued then return end
    nameFontRefreshQueued = true
    local generation = runtimeGeneration
    C_Timer.After(0.15, function()
        if generation ~= runtimeGeneration then return end
        nameFontRefreshQueued = false
        local pending = pendingNameFonts
        pendingNameFonts = {}
        if not runtimeEnabled or generation ~= runtimeGeneration then return end
        for name in pairs(pending) do
            SafelyCallButton(ApplyMacroFont, name)
        end
    end)
end

local function QueueCooldownVisualRefresh(button)
    if not runtimeEnabled then return end
    if button then
        queuedCooldownButtons[button] = true
    else
        refreshAllCooldownButtons = true
    end
    if cooldownRefreshQueued then return end
    cooldownRefreshQueued = true
    local generation = runtimeGeneration
    C_Timer.After(0.05, function()
        if generation ~= runtimeGeneration then return end
        cooldownRefreshQueued = false
        if not runtimeEnabled then
            refreshAllCooldownButtons = false
            wipe(queuedCooldownButtons)
            return
        end
        if refreshAllCooldownButtons then
            refreshAllCooldownButtons = false
            wipe(queuedCooldownButtons)
            RefreshAllCooldownVisuals()
            return
        end

        local buttons = queuedCooldownButtons
        queuedCooldownButtons = {}
        for queuedButton in pairs(buttons) do
            if queuedButton.icon and queuedButton.action then
                SafelyRefreshButtonCooldownVisual(queuedButton)
            end
        end
    end)
end

local function ScanSourceCooldownVisualRefreshes(spellID, baseSpellID, itemID, refreshAllItemActions)
    if refreshAllCooldownButtons then return end
    if IsSecretValue(spellID) or IsSecretValue(baseSpellID) or IsSecretValue(itemID) then
        QueueCooldownVisualRefresh()
        return
    end
    if not refreshAllItemActions and not spellID and not baseSpellID and not itemID then
        QueueCooldownVisualRefresh()
        return
    end

    local matchingSpellSlots = {}
    local findSpellActionButtons = C_ActionBar and C_ActionBar.FindSpellActionButtons
    if findSpellActionButtons then
        local function AddSpellSlots(searchSpellID)
            if not searchSpellID then return true end
            local succeeded, slots = pcall(findSpellActionButtons, searchSpellID)
            if not succeeded or IsSecretValue(slots) then return false end
            if succeeded and slots then
                for _, slot in ipairs(slots) do
                    if IsSecretValue(slot) then
                        return false
                    end
                    matchingSpellSlots[slot] = true
                end
            end
            return true
        end
        if not AddSpellSlots(spellID) or (baseSpellID ~= spellID and not AddSpellSlots(baseSpellID)) then
            QueueCooldownVisualRefresh()
            return
        end
    end

    local needsSourceResolution = refreshAllItemActions
        or itemID ~= nil
        or not findSpellActionButtons

    for _, button in ipairs(GetButtons()) do
        if IsSecretValue(button.action) then
            QueueCooldownVisualRefresh()
            return
        end
        local matches = matchingSpellSlots[button.action] == true
        if not matches and needsSourceResolution then
            local actionType, actionID = GetActionInfo(button.action)
            if IsSecretValue(actionType) or IsSecretValue(actionID) then
                QueueCooldownVisualRefresh()
                return
            end
            local actionSpellID, actionItemID = GetActionSourceIDs(actionType, actionID)
            if IsSecretValue(actionSpellID) or IsSecretValue(actionItemID) then
                QueueCooldownVisualRefresh()
                return
            end
            matches = refreshAllItemActions and actionItemID ~= nil
                or itemID and actionItemID == itemID
                or not findSpellActionButtons and spellID and SpellIDsMatch(actionSpellID, spellID)
                or not findSpellActionButtons and baseSpellID and SpellIDsMatch(actionSpellID, baseSpellID)
        end

        if matches then
            QueueCooldownVisualRefresh(button)
        end
    end
end

local function QueueSourceCooldownVisualRefreshes(spellID, baseSpellID, itemID, refreshAllItemActions)
    if refreshAllCooldownButtons then return end
    local succeeded = SafelyCallButton(function()
        ScanSourceCooldownVisualRefreshes(spellID, baseSpellID, itemID, refreshAllItemActions)
    end)
    if not succeeded then QueueCooldownVisualRefresh() end
end

local function HookButton(btn)
    if not btn or not IsDefaultActionBarButton(btn) then return end
    if btn.Name then
        -- Font resets can happen after the login refresh, without an action
        -- event. Defer our correction until the caller finishes its layout.
        for _, method in ipairs({"SetFont", "SetFontObject", "SetFontHeight", "SetTextHeight"}) do
            local hookKey = "__WAB_Name" .. method .. "Hooked"
            if not btn.Name[hookKey] and type(btn.Name[method]) == "function" then
                hooksecurefunc(btn.Name, method, function(fontString)
                    if runtimeEnabled and not fontString.__WAB_ApplyingNameFont then
                        QueueNameFontRefresh(fontString)
                    end
                end)
                btn.Name[hookKey] = true
            end
        end
    end
    if not btn.__WAB_CooldownHooked and type(btn.UpdateCooldown) == "function" then
        hooksecurefunc(btn, "UpdateCooldown", function(updatedButton)
            if not runtimeEnabled then return end
            QueueCooldownVisualRefresh(updatedButton)
        end)
        btn.__WAB_CooldownHooked = true
    end
    if not btn.__WAB_ActionHooked and type(btn.UpdateAction) == "function" then
        hooksecurefunc(btn, "UpdateAction", function(updatedButton)
            if not runtimeEnabled then return end
            QueueCooldownVisualRefresh(updatedButton)
            if updatedButton.__WAB_RangeAction ~= updatedButton.action then
                updatedButton.__WAB_RangeAction = updatedButton.action
                SetButtonOutOfRange(updatedButton, false)
            end
            SafelyCallButton(ApplyButtonSettings, updatedButton)
        end)
        btn.__WAB_ActionHooked = true
    end
    if btn.cooldown and not btn.cooldown.__WAB_DoneHooked then
        btn.cooldown:HookScript("OnCooldownDone", function(cooldown)
            if not runtimeEnabled then return end
            local owner = cooldown:GetParent()
            if owner then
                -- Completion may fire inside Blizzard's Clear/SetCooldown path.
                -- Finish that update before reading or restyling its frames.
                QueueCooldownVisualRefresh(owner)
            end
        end)
        btn.cooldown.__WAB_DoneHooked = true
    end
end

------------------------------------------------------------
-- Init
------------------------------------------------------------
local function InitialSetup()
    EnsureRangeIndicatorHook()
    IterateButtons(function(b)
        -- Install hooks even if styling fails, and style even if a hook fails.
        SafelyCallButton(HookButton, b)
        ApplyButtonSettings(b)
    end)
end

------------------------------------------------------------
-- Public apply function (used by Options file)
------------------------------------------------------------
function core.ActionBarTweaksShared.ApplySettings()
    if not DB then return end
    SHOW_KEYBINDS    = (DB.showKeybinds   ~= false)
    SHOW_BACKDROP    = (DB.showBackdrop   == true)
    SHOW_COOLDOWN_DECIMALS = (DB.showCooldownDecimals == true)
    SHOW_OUT_OF_RANGE_TINT = (DB.showOutOfRangeTint ~= false)
    USE_CLASS_COLOR_COOLDOWN_TEXT = (DB.useClassColorCooldownText ~= false)
    EXTRA_ACTION_ART_CLICK_THROUGH = (DB.extraActionArtClickThrough == true)

    if not runtimeEnabled then return end
    QueueFullButtonRefresh()
    ApplyExtraActionClickThrough()
end

------------------------------------------------------------
-- Events + queued refresh
------------------------------------------------------------
local events = {
    "PLAYER_ENTERING_WORLD","ACTIONBAR_UPDATE_COOLDOWN","SPELL_UPDATE_CHARGES",
    "SPELL_UPDATE_COOLDOWN","UPDATE_SHAPESHIFT_FORM","ACTIONBAR_SLOT_CHANGED","UPDATE_BINDINGS",
    "ACTIONBAR_PAGE_CHANGED","UPDATE_VEHICLE_ACTIONBAR","UPDATE_MACROS","BAG_UPDATE_COOLDOWN",
    "PLAYER_REGEN_ENABLED",
    "LOSS_OF_CONTROL_ADDED","LOSS_OF_CONTROL_UPDATE",
}
eventFrame = CreateFrame("Frame")
local function HandleEvent(_, evt, ...)
    if evt == "PLAYER_REGEN_ENABLED" and pendingVisualRestore then
        RestoreButtonPresentation()
    end
    if evt == "PLAYER_REGEN_ENABLED" and pendingExtraActionMouseUpdate then
        ApplyExtraActionClickThrough()
        if not runtimeEnabled and not pendingExtraActionMouseUpdate then eventFrame:UnregisterAllEvents() end
        return
    end
    if not runtimeEnabled then
        if not pendingVisualRestore and not pendingExtraActionMouseUpdate then eventFrame:UnregisterAllEvents() end
        return
    end
    if evt == "PLAYER_ENTERING_WORLD" then
        InitCurves()
        wipe(nameFontRetries)
        cachedButtons = nil
        InitialSetup()
        QueueFullButtonRefresh()
        ApplyExtraActionClickThrough()
        return
    end

    if evt == "ACTIONBAR_UPDATE_COOLDOWN" or evt == "LOSS_OF_CONTROL_ADDED" or evt == "LOSS_OF_CONTROL_UPDATE" then
        -- Blizzard updates default buttons through the global
        -- ActionButton_UpdateCooldown path, which bypasses the per-button
        -- UpdateCooldown hook. Refresh every cached button after that update.
        QueueCooldownVisualRefresh()
    elseif evt == "SPELL_UPDATE_COOLDOWN" then
        local spellID, baseSpellID, _, _, itemID = ...
        -- Queue the source button as a targeted spell-event fallback.
        QueueSourceCooldownVisualRefreshes(spellID, baseSpellID, itemID, false)
    elseif evt == "SPELL_UPDATE_CHARGES" then
        local spellID = ...
        QueueSourceCooldownVisualRefreshes(spellID, nil, nil, false)
    elseif evt == "BAG_UPDATE_COOLDOWN" then
        QueueSourceCooldownVisualRefreshes(nil, nil, nil, true)
    else
        QueueButtonSettingsRefresh()
    end
end
eventFrame:SetScript("OnEvent", HandleEvent)

local module = {
    id = "actionBarTweaks",
    name = "Action Bars",
    settingsName = "Action Bars",
    description = "Customizes action-bar cooldown visuals, macro text, keybinds, and icon backdrops.",
    defaultEnabled = true,
}

function module:OnEnable()
    if runtimeEnabled then return end
    DB = EnsureActionBarDatabase()
    pendingVisualRestore = false
    runtimeEnabled = true
    runtimeGeneration = runtimeGeneration + 1
    wipe(nameFontRetries)

    SHOW_KEYBINDS = DB.showKeybinds
    SHOW_BACKDROP = DB.showBackdrop
    SHOW_COOLDOWN_DECIMALS = DB.showCooldownDecimals
    SHOW_OUT_OF_RANGE_TINT = DB.showOutOfRangeTint
    USE_CLASS_COLOR_COOLDOWN_TEXT = DB.useClassColorCooldownText
    EXTRA_ACTION_ART_CLICK_THROUGH = DB.extraActionArtClickThrough

    for _, event in ipairs(events) do
        eventFrame:RegisterEvent(event)
    end
    InitCurves()
    cachedButtons = nil
    IterateButtons(function(button)
        button.__WAB_IsOutOfRange = false
        button.__WAB_RangeAction = button.action
    end)
    InitialSetup()
    QueueFullButtonRefresh()
    ApplyExtraActionClickThrough()

    if type(core.ActionBarTweaksShared.CreateSettings) == "function" then
        core:TryOptionalRegistration("settings.actionBarTweaks", core.ActionBarTweaksShared.CreateSettings, 20)
    end
end

function module:OnDisable()
    runtimeEnabled = false
    runtimeGeneration = runtimeGeneration + 1
    wipe(nameFontRetries)
    eventFrame:UnregisterAllEvents()
    buttonRefreshQueued = false
    buttonRefreshIncludesCooldowns = false
    cooldownRefreshQueued = false
    nameFontRefreshQueued = false
    wipe(pendingNameFonts)
    refreshAllCooldownButtons = false
    wipe(queuedCooldownButtons)
    wipe(capturedButtons)
    restoreAttempts = 0

    SHOW_BACKDROP = false
    SHOW_OUT_OF_RANGE_TINT = false
    EXTRA_ACTION_ART_CLICK_THROUGH = false
    IterateButtons(function(button)
        UpdateIconBackdrop(button)
        UpdateOutOfRangeTint(button)
        button.__WAB_VisualsInitialized = nil
    end)
    RestoreButtonPresentation()
    ApplyExtraActionClickThrough()
    if pendingExtraActionMouseUpdate or pendingVisualRestore then eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED") end
end

core:RegisterModule(module.id, module)
-- END FEATURE: WhatevrActionBarTweaks.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrActionBarTweaks_options.lua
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
    return SettingsHelpers:AddCheckbox(
        category, id, label, default,
        function() return DB[key] == true end,
        function(value) DB[key] = value == true; Apply() end,
        tooltip
    )
end

local function FullWidthHeader(category, label)
    local header = SettingsHelpers:AddHeader(category, label)
    if header then
        header.layoutFullWidth=true
        header.layoutColumnFlow=true
        header.layoutBalancedColumns=true
    end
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
    FullWidthHeader(category, "General")

    local macroText = AddBooleanSetting(
        category, "WHATEVROCD_ACTION_BAR_SHOW_MACRO_NAMES", "Show Macro Text", "showMacroNames", true,
        "Toggles macro/name text on action buttons."
    )
    local macroSize = SettingsHelpers:AddSlider(
        category, "WHATEVROCD_ACTION_BAR_MACRO_FONT_SIZE", "Macro Text Size", shared.defaultMacroFontSize,
        function() return DB.macroFontSize end,
        function(value)
            DB.macroFontSize = shared.NormalizeMacroFontSize(value, shared.defaultMacroFontSize)
            Apply()
        end,
        8, 32, 1, "Adjusts macro text size on all action bars. Changes apply immediately."
    )
    if macroSize and macroText then
        macroSize:SetParentInitializer(macroText, function() return DB.showMacroNames == true end)
    end
    AddBooleanSetting(
        category, "WHATEVROCD_ACTION_BAR_SHOW_KEYBINDS", "Show Keybind Text and Hide Unbound []", "showKeybinds", true,
        "When enabled, hides brackets on unbound keys by hiding unbound keybind text."
    )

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

    AddBooleanSetting(
        category, "WHATEVROCD_ACTION_BAR_EXTRA_ACTION_CLICK_THROUGH", "Click-Through Extra Action Art", "extraActionArtClickThrough", false,
        "Prevents ExtraActionBarFrame, ExtraAbilityContainer, and ZoneAbilityFrame.Style art from intercepting mouse input."
    )

    -- SECTION: Action Bars On Cooldown Mode
    FullWidthHeader(category, "Action Bars On Cooldown Mode")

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

    Settings.RegisterAddOnCategory(category)
    shared.settingsRegistered = true
    return true
end

shared.CreateSettings = InitializeSettings
-- END FEATURE: WhatevrActionBarTweaks_options.lua
  end
  InitializeFeature(...)
end
