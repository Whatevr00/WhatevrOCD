local _, core = ...

local DamageMeterModule = core.DamageMeter or {}
core.DamageMeter = DamageMeterModule

local SCHEMA_VERSION = 1
local DB_KEYS = { schemaVersion=true, texture=true, titleSize=true, hideOutsideInstance=true, windowTweaks=true, askResetOnInstance=true }

DamageMeterModule.DEFAULTS = {
    texture = "blizzard",
    titleSize = 12,
    hideOutsideInstance = false,
    windowTweaks = false,
    askResetOnInstance = false,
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

function DamageMeterModule:InitializeDatabase()
    WhatevrOCDDB = type(WhatevrOCDDB) == "table" and WhatevrOCDDB or {}

    local db = WhatevrOCDDB.damageMeter
    if type(db) ~= "table" or db.schemaVersion ~= SCHEMA_VERSION then
        db = { schemaVersion = SCHEMA_VERSION }
        WhatevrOCDDB.damageMeter = db
    end

    if not self.TEXTURES[db.texture] then
        db.texture = self.DEFAULTS.texture
    end
    if type(db.titleSize) ~= "number" or db.titleSize < 8 or db.titleSize > 20 then
        db.titleSize = self.DEFAULTS.titleSize
    end
    if type(db.hideOutsideInstance) ~= "boolean" then
        db.hideOutsideInstance = self.DEFAULTS.hideOutsideInstance
    end
    local legacy = type(WhatevrOCDDB.convenience) == "table" and WhatevrOCDDB.convenience or nil
    local legacyModules = WhatevrOCDDB.core and WhatevrOCDDB.core.modulesEnabled
    local legacyActive = type(legacyModules) == "table" and rawget(legacyModules, "convenience") == true
    if type(db.windowTweaks) ~= "boolean" then
        local value = legacy and rawget(legacy, "damageMeterWindowTweaks")
        if value ~= nil then
            db.windowTweaks = legacyActive and value == true
        else
            db.windowTweaks = legacy ~= nil and legacyActive
        end
    end
    if type(db.askResetOnInstance) ~= "boolean" then
        local value = legacy and rawget(legacy, "askDamageMeterReset")
        if value ~= nil then
            db.askResetOnInstance = legacyActive and value == true
        else
            db.askResetOnInstance = legacy ~= nil and legacyActive
        end
    end
    core:PruneDatabaseTable(db, DB_KEYS)

    self.db = db
end

local Controller = {
    active = false,
    eventsRegistered = false,
    hooksInstalled = false,
    scheduled = false,
    stylePending = false,
    visibilityPending = false,
}
DamageMeterModule.Controller = Controller
local windowStates = setmetatable({}, { __mode = "k" })
local wasInInstance = false

StaticPopupDialogs.WHATEVROCD_DAMAGE_METER_RESET = {
    text = "Reset the built-in damage meter for this instance?",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
        if C_DamageMeter and C_DamageMeter.ResetAllCombatSessions then
            C_DamageMeter.ResetAllCombatSessions()
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

function Controller:MaybeAskForReset()
    local inInstance = IsInInstance()
    if not inInstance then wasInInstance = false; return end
    if wasInInstance or not DamageMeterModule.db.askResetOnInstance then return end
    wasInInstance = true
    if not C_DamageMeter or not C_DamageMeter.IsDamageMeterAvailable or not C_DamageMeter.IsDamageMeterAvailable() then return end
    local sessions = C_DamageMeter.GetAvailableCombatSessions and C_DamageMeter.GetAvailableCombatSessions()
    if sessions and #sessions > 0 then StaticPopup_Show("WHATEVROCD_DAMAGE_METER_RESET") end
end

function Controller:ApplyWindowTweaks()
    local damageMeter = _G.DamageMeter
    if not damageMeter or type(damageMeter.windowDataList) ~= "table" then return end
    local enabled = DamageMeterModule.db.windowTweaks == true
    local firstWidth, firstHeight
    for index = 1, #damageMeter.windowDataList do
        local window = _G["DamageMeterSessionWindow" .. index]
        if window then
            local state = windowStates[window]
            if not state then
                state = { width=window:GetWidth(), height=window:GetHeight(), headerShown=window.Header and window.Header:IsShown() }
                windowStates[window] = state
            end
            if index == 1 then firstWidth, firstHeight = window:GetSize()
            elseif enabled and firstWidth and firstHeight then window:SetSize(firstWidth, firstHeight)
            else window:SetSize(state.width, state.height) end
            if enabled and window.Header and not state.replacement then
                local replacement = window:CreateTexture(nil, "OVERLAY")
                replacement:SetAtlas("UI-QuestTracker-Primary-Objective-Header", true)
                local firstPoint = { window.Header:GetPoint(1) }
                local secondPoint = { window.Header:GetPoint(2) }
                if firstPoint[1] then replacement:SetPoint(firstPoint[1],firstPoint[2],firstPoint[3],0,6) end
                if secondPoint[1] then replacement:SetPoint(secondPoint[1],secondPoint[2],secondPoint[3],0,6) end
                state.replacement = replacement
            end
            if state.replacement then state.replacement:SetShown(enabled) end
            if window.Header then
                if enabled then window.Header:Hide() else window.Header:SetShown(state.headerShown) end
            end
        end
    end
end

local function ApplyEntryTexture(entry)
    if not Controller.active or not DamageMeterModule.db or not entry or type(entry.GetStatusBar) ~= "function" then
        return
    end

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
    if not self.active or not damageMeter or type(damageMeter.ForEachSessionWindow) ~= "function" then
        return
    end
    damageMeter:ForEachSessionWindow(ApplyWindowStyle)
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

    if type(damageMeter.UpdateShownState) == "function" then
        damageMeter:UpdateShownState()
    else
        self:ApplyInstanceVisibility(damageMeter)
    end
end

function Controller:Request(style, visibility)
    self.stylePending = self.stylePending or style == true
    self.visibilityPending = self.visibilityPending or visibility == true
    if not self.active or self.scheduled then
        return
    end

    self.scheduled = true
    C_Timer.After(0, function()
        self.scheduled = false
        if not self.active then
            self.stylePending = false
            self.visibilityPending = false
            return
        end

        local applyStyle = self.stylePending
        local applyVisibility = self.visibilityPending
        self.stylePending = false
        self.visibilityPending = false

        if applyStyle then
            self:ApplyStyles()
        end
        if applyVisibility then
            self:RefreshVisibility()
        end
    end)
end

function Controller:RequestStyle()
    self:Request(true, false)
end

function Controller:RequestVisibility()
    self:Request(false, true)
end

function Controller:InstallHooks()
    if self.hooksInstalled or not _G.DamageMeter then
        return false
    end

    if DamageMeterEntryMixin and type(DamageMeterEntryMixin.Init) == "function" then
        hooksecurefunc(DamageMeterEntryMixin, "Init", ApplyEntryTexture)
    end
    if DamageMeterMixin and type(DamageMeterMixin.SetupSessionWindow) == "function" then
        hooksecurefunc(DamageMeterMixin, "SetupSessionWindow", function(_, _, windowData)
            if Controller.active and windowData then
                ApplyWindowStyle(windowData.sessionWindow)
                C_Timer.After(0, function() if Controller.active then Controller:ApplyWindowTweaks() end end)
            end
        end)
    end
    for _, method in ipairs({ "SetNumWindows", "UpdateSessionWindows", "RefreshWindows" }) do
        if type(DamageMeter[method]) == "function" then
            hooksecurefunc(DamageMeter, method, function() Controller:RequestStyle() end)
        end
    end
    if DamageMeterMixin and type(DamageMeterMixin.UpdateShownState) == "function" then
        hooksecurefunc(DamageMeterMixin, "UpdateShownState", function(damageMeter)
            Controller:ApplyInstanceVisibility(damageMeter)
        end)
    end

    self.hooksInstalled = true
    return true
end

function Controller:InitializeBlizzardDamageMeter()
    if not _G.DamageMeter then
        return false
    end

    self:InstallHooks()
    self:Request(true, true)
    return true
end

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(self, event, loadedAddon)
    if not Controller.active then
        return
    end

    if event == "ADDON_LOADED" then
        if loadedAddon ~= "Blizzard_DamageMeter" then
            return
        end
        self:UnregisterEvent("ADDON_LOADED")
        Controller:InitializeBlizzardDamageMeter()
    elseif event == "PLAYER_ENTERING_WORLD" then
        if Controller:InitializeBlizzardDamageMeter() then
            self:UnregisterEvent("ADDON_LOADED")
        end
        C_Timer.After(0.25, function() if Controller.active then Controller:MaybeAskForReset() end end)
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        Controller:RequestVisibility()
        C_Timer.After(0.25, function() if Controller.active then Controller:MaybeAskForReset() end end)
    end
end)

function Controller:RegisterEvents()
    if self.eventsRegistered then
        return
    end

    eventFrame:RegisterEvent("ADDON_LOADED")
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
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
    Controller:RegisterEvents()
    if DamageMeterModule.Options then
        DamageMeterModule.Options:Register()
    end
    if Controller:InitializeBlizzardDamageMeter() then
        eventFrame:UnregisterEvent("ADDON_LOADED")
    end
end

function module:OnDisable()
    Controller.active = false
    Controller.stylePending = false
    Controller.visibilityPending = false
    eventFrame:UnregisterAllEvents()
    Controller.eventsRegistered = false
    if DamageMeterModule.db then
        local saved = DamageMeterModule.db.windowTweaks
        DamageMeterModule.db.windowTweaks = false
        Controller:ApplyWindowTweaks()
        DamageMeterModule.db.windowTweaks = saved
    end
end

core:RegisterModule(module.id, module)
