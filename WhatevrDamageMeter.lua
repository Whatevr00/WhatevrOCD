-- Feature bundle. Sections keep independent local scopes and original load order.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrDamageMeter.lua
local _, core = ...
core:RegisterDatabaseRootKey("account", "damageMeter")

local DamageMeterModule = core.DamageMeter or {}
core.DamageMeter = DamageMeterModule

local SCHEMA_VERSION = 2
local IDLE_FADE_DELAY = 15
local FADE_IN_DURATION = 0.12
local FADE_OUT_DURATION = 0.4
local REFRESH_DELAYS = { 0.25, 1, 3 }
local DB_KEYS = { schemaVersion=true, texture=true, titleSize=true, hideOutsideInstance=true, windowTweaks=true, autoReset=true }

DamageMeterModule.DEFAULTS = {
    texture = "blizzard",
    titleSize = 12,
    hideOutsideInstance = false,
    windowTweaks = false,
    autoReset = false,
}

DamageMeterModule.TEXTURES = {
    blizzard = {
        label = "Blizzard",
        atlas = "UI-HUD-CoolDownManager-Bar",
    },
    flat = {
        label = "Flat",
        texture = "Interface\\Buttons\\WHITE8X8",
    },
    raid = {
        label = "Raid",
        texture = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill",
    },
    smooth = {
        label = "Smooth",
        texture = "Interface\\TargetingFrame\\UI-StatusBar",
    },
}

DamageMeterModule.TEXTURE_ORDER = {
    "blizzard",
    "flat",
    "raid",
    "smooth",
}

core:RegisterDatabaseMigration("damageMeterLegacy", 20, function()
    local legacy = type(WhatevrOCDDB.convenience) == "table" and WhatevrOCDDB.convenience or nil
    if not legacy then return end
    local db = WhatevrOCDDB.damageMeter
    if type(db) ~= "table" then db = {}; WhatevrOCDDB.damageMeter = db end
    db.schemaVersion = SCHEMA_VERSION
    local legacyModules = WhatevrOCDDB.core and WhatevrOCDDB.core.modulesEnabled
    local legacyActive = type(legacyModules) == "table" and rawget(legacyModules, "convenience") == true
    if type(db.windowTweaks) ~= "boolean" then
        local value = rawget(legacy, "damageMeterWindowTweaks")
        if value ~= nil then db.windowTweaks = legacyActive and value == true
        else db.windowTweaks = legacyActive end
    end
    if type(db.autoReset) ~= "boolean" then
        local previousValue = rawget(db, "askResetOnInstance")
        local value = rawget(legacy, "askDamageMeterReset")
        if type(previousValue) == "boolean" then db.autoReset = previousValue
        elseif value ~= nil then db.autoReset = legacyActive and value == true
        else db.autoReset = legacyActive end
    end
end)

function DamageMeterModule:InitializeDatabase()
    WhatevrOCDDB = type(WhatevrOCDDB) == "table" and WhatevrOCDDB or {}

    local db = WhatevrOCDDB.damageMeter
    if type(db) ~= "table" then db = {}; WhatevrOCDDB.damageMeter = db end
    db.schemaVersion = SCHEMA_VERSION

    if not self.TEXTURES[db.texture] then
        db.texture = self.DEFAULTS.texture
    end
    if type(db.titleSize) ~= "number" or db.titleSize ~= db.titleSize or db.titleSize < 8 or db.titleSize > 20 then
        db.titleSize = self.DEFAULTS.titleSize
    end
    if type(db.hideOutsideInstance) ~= "boolean" then
        db.hideOutsideInstance = self.DEFAULTS.hideOutsideInstance
    end
    if type(db.windowTweaks) ~= "boolean" then
        db.windowTweaks = self.DEFAULTS.windowTweaks
    end
    if type(db.autoReset) ~= "boolean" then
        local previousValue = rawget(db, "askResetOnInstance")
        db.autoReset = type(previousValue) == "boolean" and previousValue or self.DEFAULTS.autoReset
    end
    core:PruneDatabaseTable(db, DB_KEYS)

    self.db = db
end

local Controller = {
    active = false,
    eventsRegistered = false,
    refreshGeneration = 0,
    refreshTimers = {},
    idleFadeTimer = nil,
    mouseLeaveTimer = nil,
    fadeTarget = 0,
    stylePending = false,
    visibilityPending = false,
}
DamageMeterModule.Controller = Controller
local originalWindowLayouts = setmetatable({}, { __mode = "k" })
local wasInInstance = false
local eventFrame

local function ForEachSessionWindow(callback)
    local damageMeter = _G.DamageMeter
    if not damageMeter or type(damageMeter.windowDataList) ~= "table" then return end
    for index = 1, #damageMeter.windowDataList do
        local window = _G["DamageMeterSessionWindow" .. index]
        if window then callback(window) end
    end
end

local function IsAnySessionWindowMouseOver()
    local mouseOver = false
    ForEachSessionWindow(function(window)
        if not window.whatevrOCDRaidHidden and window:IsMouseOver() then mouseOver = true end
    end)
    return mouseOver
end

local mouseInteractionStates = setmetatable({}, { __mode = "k" })

local function SetFrameClickThrough(frame, clickThrough)
    local state = mouseInteractionStates[frame]
    if not state then
        state = {}
        mouseInteractionStates[frame] = state
    end

    if clickThrough then
        if state.disabled then return end
        state.clickEnabled = frame.IsMouseClickEnabled and frame:IsMouseClickEnabled()
        state.wheelEnabled = frame.IsMouseWheelEnabled and frame:IsMouseWheelEnabled()
        state.disabled = true
        if frame.SetMouseClickEnabled then frame:SetMouseClickEnabled(false) end
        if frame.SetMouseWheelEnabled then frame:SetMouseWheelEnabled(false) end
    elseif state.disabled then
        if frame.SetMouseClickEnabled and state.clickEnabled ~= nil then
            frame:SetMouseClickEnabled(state.clickEnabled)
        end
        if frame.SetMouseWheelEnabled and state.wheelEnabled ~= nil then
            frame:SetMouseWheelEnabled(state.wheelEnabled)
        end
        state.disabled = false
    end

    local children = { frame:GetChildren() }
    for _, child in ipairs(children) do
        SetFrameClickThrough(child, clickThrough)
    end
end

local function SetWindowClickThrough(window, clickThrough)
    if window.whatevrOCDClickThrough == clickThrough then return end
    SetFrameClickThrough(window, clickThrough)
    window.whatevrOCDClickThrough = clickThrough
    if window.SetMouseMotionEnabled then window:SetMouseMotionEnabled(true) end
end

local function FadeWindow(window, targetAlpha, duration)
    targetAlpha = window.whatevrOCDRaidHidden and 0 or targetAlpha
    if not window.whatevrOCDFadeGroup then
        local group = window:CreateAnimationGroup()
        local animation = group:CreateAnimation("Alpha")
        group:SetToFinalAlpha(true)
        group:SetScript("OnFinished", function()
            local target = window.whatevrOCDFadeTarget or 0
            window:SetAlpha(target)
            SetWindowClickThrough(window, target == 0)
        end)
        window.whatevrOCDFadeGroup = group
        window.whatevrOCDFadeAnimation = animation
    end

    local group = window.whatevrOCDFadeGroup
    local animation = window.whatevrOCDFadeAnimation
    group:Stop()
    window.whatevrOCDFadeTarget = targetAlpha
    if duration <= 0 then
        window:SetAlpha(targetAlpha)
        SetWindowClickThrough(window, targetAlpha == 0)
        return
    end
    animation:SetFromAlpha(window:GetAlpha())
    animation:SetToAlpha(targetAlpha)
    animation:SetDuration(duration)
    group:Play()
end

function Controller:FadeMeters(targetAlpha, duration)
    self.fadeTarget = targetAlpha
    ForEachSessionWindow(function(window)
        FadeWindow(window, targetAlpha, duration)
    end)
end

function Controller:CancelIdleFade()
    if not self.idleFadeTimer then return end
    self.idleFadeTimer:Cancel()
    self.idleFadeTimer = nil
end

function Controller:ScheduleIdleFade(delay)
    self:CancelIdleFade()
    local timer
    timer = C_Timer.NewTimer(delay, function()
        if self.idleFadeTimer ~= timer then return end
        self.idleFadeTimer = nil
        if not self.active or InCombatLockdown()
            or IsAnySessionWindowMouseOver() then return end
        self:FadeMeters(0, FADE_OUT_DURATION)
    end)
    self.idleFadeTimer = timer
end

function Controller:CancelMouseLeaveTimer()
    if not self.mouseLeaveTimer then return end
    self.mouseLeaveTimer:Cancel()
    self.mouseLeaveTimer = nil
end

local function InstallFadeHandlers(window)
    if not window.whatevrOCDFadeMotionSaved then
        window.whatevrOCDFadeMotionSaved = true
        window.whatevrOCDFadeMotionEnabled = window.IsMouseMotionEnabled and window:IsMouseMotionEnabled()
    end
    if window.SetMouseMotionEnabled then window:SetMouseMotionEnabled(true) end

    if not window.whatevrOCDFadeHandlers then
        window.whatevrOCDFadeHandlers = true
        FadeWindow(window, Controller.fadeTarget, 0)
        window:HookScript("OnEnter", function()
            if not Controller.active or window.whatevrOCDRaidHidden then return end
            Controller:CancelMouseLeaveTimer()
            Controller:CancelIdleFade()
            Controller:FadeMeters(1, FADE_IN_DURATION)
        end)
        window:HookScript("OnLeave", function()
            Controller:CancelMouseLeaveTimer()
            local timer
            timer = C_Timer.NewTimer(0.05, function()
                if Controller.mouseLeaveTimer ~= timer then return end
                Controller.mouseLeaveTimer = nil
                if not Controller.active or InCombatLockdown() or IsAnySessionWindowMouseOver() then return end
                Controller:ScheduleIdleFade(0.2)
            end)
            Controller.mouseLeaveTimer = timer
        end)
    end
end

function Controller:ApplyRaidWindowVisibility(damageMeter)
    local secondWindow = _G.DamageMeterSessionWindow2
    if not secondWindow then return end

    damageMeter = damageMeter or _G.DamageMeter
    local _, instanceType = IsInInstance()
    local editing = damageMeter and type(damageMeter.IsEditing) == "function" and damageMeter:IsEditing()
    local shouldHide = instanceType == "raid" and not editing
    if secondWindow.whatevrOCDRaidHidden == shouldHide then return end

    secondWindow.whatevrOCDRaidHidden = shouldHide
    FadeWindow(secondWindow, self.fadeTarget, shouldHide and FADE_OUT_DURATION or FADE_IN_DURATION)
end

function Controller:RestoreRaidWindowVisibility()
    local secondWindow = _G.DamageMeterSessionWindow2
    if secondWindow then secondWindow.whatevrOCDRaidHidden = false end
end

function Controller:RestoreFadeInteractions()
    ForEachSessionWindow(function(window)
        SetWindowClickThrough(window, false)
        if window.SetMouseMotionEnabled and window.whatevrOCDFadeMotionEnabled ~= nil then
            window:SetMouseMotionEnabled(window.whatevrOCDFadeMotionEnabled)
        end
    end)
end

function Controller:ResetSessions()
    if not DamageMeterModule.db.autoReset then return end
    if C_DamageMeter and C_DamageMeter.IsDamageMeterAvailable
        and C_DamageMeter.IsDamageMeterAvailable()
        and C_DamageMeter.ResetAllCombatSessions then
        C_DamageMeter.ResetAllCombatSessions()
    end
end

function Controller:MaybeResetForInstanceEntry()
    local inInstance = IsInInstance()
    if not inInstance then wasInInstance = false; return end
    if wasInInstance then return end
    wasInInstance = true
    self:ResetSessions()
end

function Controller:ScheduleResetCheck()
    core:Defer("damageMeter.resetCheck", 0.25, function()
        if self.active then self:MaybeResetForInstanceEntry() end
    end, "damageMeter")
end

function Controller:ApplyWindowTweaks(forceDisabled)
    local damageMeter = _G.DamageMeter
    if not damageMeter or type(damageMeter.windowDataList) ~= "table" then return end

    local enabled = not forceDisabled and DamageMeterModule.db.windowTweaks == true
    if enabled and type(damageMeter.IsEditing) == "function" and damageMeter:IsEditing() then
        enabled = false
    end
    local firstWindow = _G.DamageMeterSessionWindow1
    local firstWidth, firstHeight
    if firstWindow then firstWidth, firstHeight = firstWindow:GetSize() end

    for index = 1, #damageMeter.windowDataList do
        local window = _G["DamageMeterSessionWindow" .. index]
        if window then
            if enabled then
                local layout = originalWindowLayouts[window]
                if not layout then
                    layout = {
                        resizable = window.IsResizable and window:IsResizable(),
                    }
                    if index > 1 then layout.size = { window:GetSize() } end
                    if index == 2 then
                        layout.points = {}
                        for pointIndex = 1, window:GetNumPoints() do
                            layout.points[pointIndex] = { window:GetPoint(pointIndex) }
                        end
                    end
                    originalWindowLayouts[window] = layout
                end

                if window.SetResizable then window:SetResizable(false) end
                if index > 1 and firstWidth and firstHeight then
                    window:SetSize(firstWidth, firstHeight)
                end
                if index == 2 and firstWindow then
                    window:ClearAllPoints()
                    window:SetPoint("TOPLEFT", firstWindow, "TOPRIGHT", 4, 0)
                end
            else
                local layout = originalWindowLayouts[window]
                if layout then
                    if layout.size then window:SetSize(layout.size[1], layout.size[2]) end
                    if layout.points then
                        window:ClearAllPoints()
                        for _, point in ipairs(layout.points) do
                            window:SetPoint(point[1], point[2], point[3], point[4], point[5])
                        end
                    end
                    if window.SetResizable and layout.resizable ~= nil then
                        window:SetResizable(layout.resizable)
                    end
                    originalWindowLayouts[window] = nil
                end
            end
        end
    end
end

local function ApplyEntryTexture(entry)
    if not Controller.active or not DamageMeterModule.db or not entry or type(entry.GetStatusBar) ~= "function" then
        return
    end

    if Controller.fadeTarget == 0 then SetFrameClickThrough(entry, true) end

    local textureKey = DamageMeterModule.db.texture
    if entry.whatevrOCDTexture == textureKey then
        return
    end

    local statusBar = entry:GetStatusBar()
    local definition = DamageMeterModule.TEXTURES[textureKey]
    if not statusBar or not definition then
        return
    end

    local oldTexture = statusBar:GetStatusBarTexture()
    local red, green, blue, alpha
    if oldTexture and type(oldTexture.GetVertexColor) == "function" then
        red, green, blue, alpha = oldTexture:GetVertexColor()
    end

    if definition.atlas then
        if oldTexture and type(oldTexture.SetAtlas) == "function" then
            oldTexture:SetAtlas(definition.atlas)
        end
    else
        statusBar:SetStatusBarTexture(definition.texture)
        local fill = statusBar:GetStatusBarTexture()
        if fill and type(fill.SetTexCoord) == "function" then
            fill:SetTexCoord(0, 1, 0, 1)
        end
    end

    local fill = statusBar:GetStatusBarTexture()
    if not fill then
        return
    end
    if red and type(fill.SetVertexColor) == "function" then
        fill:SetVertexColor(red, green, blue, alpha or 1)
    end

    entry.whatevrOCDTexture = textureKey
end

local function ApplyTitleSize(fontString)
    if not fontString or type(fontString.GetFont) ~= "function" or type(fontString.SetFont) ~= "function" then
        return
    end

    local font, currentSize, flags = fontString:GetFont()
    local desiredSize = DamageMeterModule.db.titleSize
    if font and currentSize ~= desiredSize then
        fontString:SetFont(font, desiredSize, flags)
    end
end

local function ApplyWindowStyle(sessionWindow)
    if not sessionWindow then
        return
    end

    InstallFadeHandlers(sessionWindow)
    if not sessionWindow.whatevrOCDFadeGroup:IsPlaying() then
        sessionWindow:SetAlpha(sessionWindow.whatevrOCDRaidHidden and 0 or Controller.fadeTarget)
    end

    if type(sessionWindow.GetSessionTimerFontString) == "function" then
        ApplyTitleSize(sessionWindow:GetSessionTimerFontString())
    end
    if type(sessionWindow.GetDamageMeterTypeName) == "function" then
        ApplyTitleSize(sessionWindow:GetDamageMeterTypeName())
    end
    if type(sessionWindow.GetSessionName) == "function" then
        ApplyTitleSize(sessionWindow:GetSessionName())
    end

    if type(sessionWindow.ForEachEntryFrame) == "function" then
        sessionWindow:ForEachEntryFrame(ApplyEntryTexture)
    end
    if type(sessionWindow.GetLocalPlayerEntry) == "function" then
        ApplyEntryTexture(sessionWindow:GetLocalPlayerEntry())
    end
    if type(sessionWindow.GetSourceWindow) == "function" then
        local sourceWindow = sessionWindow:GetSourceWindow()
        if sourceWindow and type(sourceWindow.ForEachEntryFrame) == "function" then
            sourceWindow:ForEachEntryFrame(ApplyEntryTexture)
        end
    end
end

function Controller:ApplyStyles()
    local damageMeter = _G.DamageMeter
    if not self.active or not damageMeter or type(damageMeter.windowDataList) ~= "table" then
        return
    end

    -- Do not call or hook Blizzard's Damage Meter update methods here. Those
    -- methods handle secret combat values and must run in an untainted context.
    ForEachSessionWindow(ApplyWindowStyle)
    self:ApplyRaidWindowVisibility(damageMeter)
    self:ApplyWindowTweaks()
end

function Controller:ApplyInstanceVisibility(damageMeter)
    damageMeter = damageMeter or _G.DamageMeter
    if not self.active or not damageMeter or not DamageMeterModule.db.hideOutsideInstance then
        return
    end

    if type(damageMeter.IsEditing) == "function" and damageMeter:IsEditing() then
        return
    end

    local inInstance = IsInInstance()
    if not inInstance and damageMeter:IsShown() then
        damageMeter:Hide()
    end
end

function Controller:RefreshVisibility()
    local damageMeter = _G.DamageMeter
    if not self.active or not damageMeter then
        return
    end

    self:ApplyInstanceVisibility(damageMeter)
end

function Controller:Request(style, visibility)
    if not self.active then return end
    self.stylePending = self.stylePending or style == true
    self.visibilityPending = self.visibilityPending or visibility == true
    core:Defer("damageMeter.refresh", 0, function()
        if not self.active then return end

        local applyStyle = self.stylePending
        local applyVisibility = self.visibilityPending
        self.stylePending = false
        self.visibilityPending = false

        if applyStyle then
            core:RunProtected("damageMeter.style", "Damage Meter styling", function() self:ApplyStyles() end)
        end
        if applyVisibility then
            core:RunProtected("damageMeter.visibility", "Damage Meter visibility", function() self:RefreshVisibility() end)
        end
    end, "damageMeter")
end

function Controller:RequestStyle()
    self:Request(true, false)
end

function Controller:RequestVisibility()
    self:Request(false, true)
end

function Controller:CancelRefreshTimers()
    self.refreshGeneration = self.refreshGeneration + 1
    for index, timer in pairs(self.refreshTimers) do
        timer:Cancel()
        self.refreshTimers[index] = nil
    end
end

function Controller:ScheduleRefreshBurst(style, visibility)
    self:CancelRefreshTimers()
    local generation = self.refreshGeneration
    self:Request(style, visibility)

    -- Blizzard builds and recycles meter rows over several deferred updates.
    -- A finite burst catches those changes without permanently polling.
    for index, delay in ipairs(REFRESH_DELAYS) do
        local timerIndex = index
        self.refreshTimers[timerIndex] = C_Timer.NewTimer(delay, function()
            if not self.active or self.refreshGeneration ~= generation then return end
            self.refreshTimers[timerIndex] = nil
            self:Request(style, visibility)
        end)
    end
end

function Controller:InitializeBlizzardDamageMeter()
    if not _G.DamageMeter then
        return false
    end

    self:ScheduleRefreshBurst(true, true)
    return true
end

eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(self, event, loadedAddon)
    if not Controller.active then
        return
    end

    if event == "ADDON_LOADED" then
        if loadedAddon ~= "Blizzard_DamageMeter" then
            return
        end
        if Controller:InitializeBlizzardDamageMeter() then self:UnregisterEvent("ADDON_LOADED") end
    elseif event == "PLAYER_ENTERING_WORLD" then
        if Controller:InitializeBlizzardDamageMeter() then
            self:UnregisterEvent("ADDON_LOADED")
        end
        Controller:ScheduleResetCheck()
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        Controller:ScheduleRefreshBurst(true, true)
        Controller:ScheduleResetCheck()
    elseif event == "PLAYER_REGEN_DISABLED" then
        Controller:CancelIdleFade()
        Controller:FadeMeters(1, FADE_IN_DURATION)
        Controller:ScheduleRefreshBurst(true, true)
    elseif event == "PLAYER_REGEN_ENABLED" then
        Controller:ScheduleIdleFade(IDLE_FADE_DELAY)
        Controller:ScheduleRefreshBurst(true, true)
    elseif event == "GROUP_ROSTER_UPDATE" or event == "EDIT_MODE_LAYOUTS_UPDATED" then
        Controller:ScheduleRefreshBurst(true, true)
    elseif event == "CHALLENGE_MODE_START" then
        Controller:ResetSessions()
        Controller:ScheduleRefreshBurst(true, true)
    elseif event == "ENCOUNTER_START" then
        local _, instanceType = IsInInstance()
        if instanceType == "raid" then Controller:ResetSessions() end
        Controller:ScheduleRefreshBurst(true, true)
    end
end)

function Controller:RegisterEvents()
    if self.eventsRegistered then
        return
    end

    eventFrame:RegisterEvent("ADDON_LOADED")
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
    eventFrame:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
    eventFrame:RegisterEvent("CHALLENGE_MODE_START")
    eventFrame:RegisterEvent("ENCOUNTER_START")
    self.eventsRegistered = true
end

local module = {
    id = "damageMeter",
    name = "Damage Meter",
    defaultEnabled = true,
}

function module:OnEnable()
    if Controller.active then
        return
    end

    DamageMeterModule:InitializeDatabase()
    Controller.active = true
    Controller.fadeTarget = 0
    Controller:CancelIdleFade()
    Controller:FadeMeters(0, 0)
    wasInInstance = IsInInstance()
    Controller:RegisterEvents()
    if DamageMeterModule.Options then
        core:TryOptionalRegistration("settings.damageMeter", function() return DamageMeterModule.Options:Register() end, 20)
    end
    if Controller:InitializeBlizzardDamageMeter() then
        eventFrame:UnregisterEvent("ADDON_LOADED")
    end
end

function module:OnDisable()
    Controller.active = false
    core:CancelDeferredOwner("damageMeter")
    Controller:CancelMouseLeaveTimer()
    Controller:CancelIdleFade()
    Controller:RestoreRaidWindowVisibility()
    Controller:FadeMeters(1, 0)
    Controller:RestoreFadeInteractions()
    Controller.stylePending = false
    Controller.visibilityPending = false
    eventFrame:UnregisterAllEvents()
    Controller.eventsRegistered = false
    Controller:CancelRefreshTimers()
    if DamageMeterModule.db then Controller:ApplyWindowTweaks(true) end
end

core:RegisterModule(module.id, module)
-- END FEATURE: WhatevrDamageMeter.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrDamageMeter_options.lua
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

    SettingsHelpers:AddHeader(category, "Damage Meter")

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

    SettingsHelpers:AddCheckbox(
        category,
        "WHATEVROCD_DAMAGE_METER_AUTO_RESET",
        "Automatic Session Resets",
        defaults.autoReset,
        function() return DamageMeterModule.db.autoReset == true end,
        function(value) DamageMeterModule.db.autoReset = value == true end,
        "Automatically resets at instance entry, Mythic+ start, and each raid boss pull. Mythic+ dungeon bosses do not reset Overall."
    )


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

    Settings.RegisterAddOnCategory(category)
    self.registered = true
    return true
end
-- END FEATURE: WhatevrDamageMeter_options.lua
  end
  InitializeFeature(...)
end
