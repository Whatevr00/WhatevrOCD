local _, core = ...
core:RegisterDatabaseRootKey("account", "darkMode")

-- Reimplementation of BetterBlizzFrames' dark-mode behavior, included with
-- permission from its author, Bodify. WhatevrOCD owns the lifecycle and data.

local DarkMode = core.DarkMode or {}
core.DarkMode = DarkMode

local DB_KEYS = {
    intensity=true, unitFrames=true, raidFrames=true, auras=true,
    tooltips=true, minimap=true, objectiveTracker=true, damageMeter=true,
    classResources=true, cooldownManager=true, actionBars=true, castBars=true, vigor=true, eliteFrames=true,
}

DarkMode.DEFAULTS = {
    intensity = 0.18,
    unitFrames = true,
    raidFrames = true,
    auras = true,
    tooltips = true,
    minimap = true,
    objectiveTracker = true,
    damageMeter = true,
    classResources = true,
    cooldownManager = true,
    actionBars = false,
    castBars = false,
    vigor = false,
    eliteFrames = false,
}

local function Clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

function DarkMode:InitializeDatabase()
    WhatevrOCDDB = type(WhatevrOCDDB) == "table" and WhatevrOCDDB or {}
    local db = WhatevrOCDDB.darkMode
    if type(db) ~= "table" then
        db = {}
        WhatevrOCDDB.darkMode = db
    end
    for key, default in pairs(self.DEFAULTS) do
        if type(db[key]) ~= type(default) then
            db[key] = default
        end
    end
    db.intensity = Clamp(db.intensity, 0, 1)
    core:PruneDatabaseTable(db, DB_KEYS)
    self.db = db
end

local Controller = {
    active = false,
    dirty = {},
    eventsRegistered = false,
    hookFlags = {},
}
DarkMode.Controller = Controller

local textureStates = setmetatable({}, { __mode = "k" })
local textureRules = setmetatable({}, { __mode = "k" })
local textureHooks = setmetatable({}, { __mode = "k" })
local textureApplying = setmetatable({}, { __mode = "k" })
local auraStates = setmetatable({}, { __mode = "k" })
local reportedRuntimeErrors = {}

local function Traceback(message)
    if debug and type(debug.traceback) == "function" then return debug.traceback(tostring(message), 2) end
    return tostring(message)
end

local function ReportRuntimeError(context, message)
    context = tostring(context or "unknown")
    if reportedRuntimeErrors[context] then return end
    reportedRuntimeErrors[context] = true
    local handler = geterrorhandler and geterrorhandler()
    if type(handler) == "function" then
        handler(("WhatevrOCD Dark Mode skipped '%s': %s"):format(context, tostring(message)))
    end
end

local function IsSecret(value)
    return type(issecretvalue) == "function" and issecretvalue(value) == true
end

local IsUsable = assert(core.IsUsableObject, "WhatevrOCD safe object helpers must load first")
local SafeCall = assert(core.SafeMethod, "WhatevrOCD safe object helpers must load first")

local function ForEachResult(object, methodName, callback)
    if not IsUsable(object) or type(callback) ~= "function" then return end
    local method = object[methodName]
    if type(method) ~= "function" then return end
    local results = { pcall(method, object) }
    if not results[1] then ReportRuntimeError(methodName, results[2]); return end
    for index = 2, #results do
        if IsUsable(results[index]) then callback(results[index]) end
    end
end

local function IsObjectType(object, objectType)
    local succeeded, matches = SafeCall(object, "IsObjectType", objectType)
    return succeeded and not IsSecret(matches) and matches == true
end

local function GetAtlas(object)
    local succeeded, atlas = SafeCall(object, "GetAtlas")
    if not succeeded or IsSecret(atlas) then return nil end
    return atlas
end

local function Resolve(path)
    local value = _G
    for key in path:gmatch("[^.]+") do
        if not IsUsable(value) then return nil end
        local succeeded, resolved = pcall(function() return value[key] end)
        if not succeeded then ReportRuntimeError("resolve " .. path, resolved); return nil end
        value = resolved
    end
    return value
end

local function CaptureTexture(region)
    if textureStates[region] then return textureStates[region] end
    local red, green, blue, alpha = 1, 1, 1, 1
    local colorSucceeded, capturedRed, capturedGreen, capturedBlue, capturedAlpha = SafeCall(region, "GetVertexColor")
    if colorSucceeded and type(capturedRed) == "number" and type(capturedGreen) == "number"
        and type(capturedBlue) == "number" and type(capturedAlpha) == "number"
        and not (IsSecret(capturedRed) or IsSecret(capturedGreen) or IsSecret(capturedBlue) or IsSecret(capturedAlpha)) then
        red, green, blue, alpha = capturedRed, capturedGreen, capturedBlue, capturedAlpha
    end
    local desaturatedSucceeded, capturedDesaturated = SafeCall(region, "IsDesaturated")
    local desaturated = desaturatedSucceeded and capturedDesaturated == true
    local state = { red=red or 1, green=green or 1, blue=blue or 1, alpha=alpha or 1, desaturated=desaturated == true }
    textureStates[region] = state
    return state
end

local function SetTexture(region, desaturated, brightness, alpha)
    if not IsUsable(region) then return end
    textureApplying[region] = true
    local succeeded, message = xpcall(function()
        if type(region.SetDesaturated) == "function" then region:SetDesaturated(desaturated == true) end
        if type(region.SetVertexColor) == "function" then region:SetVertexColor(brightness, brightness, brightness, alpha or 1) end
    end, Traceback)
    textureApplying[region] = nil
    if not succeeded then ReportRuntimeError((textureRules[region] or {}).group or "texture", message) end
    return succeeded
end

local function RestoreTexture(region)
    local state = textureStates[region]
    if not state or not IsUsable(region) then return end
    textureRules[region] = nil
    SetTexture(region, state.desaturated, state.red, state.alpha)
    if type(region.SetVertexColor) == "function" then
        textureApplying[region] = true
        local succeeded, message = xpcall(function()
            region:SetVertexColor(state.red, state.green, state.blue, state.alpha)
        end, Traceback)
        textureApplying[region] = nil
        if not succeeded then ReportRuntimeError("restore texture", message) end
    end
end

local function DesiredBrightness(rule)
    local base = DarkMode.db and DarkMode.db.intensity or DarkMode.DEFAULTS.intensity
    return Clamp(base + (rule.offset or 0), 0, 1)
end

local function ApplyRule(region, group, offset, forceDesaturated, installReactiveHook)
    if not IsUsable(region) or type(region.SetVertexColor) ~= "function" then return end
    CaptureTexture(region)
    local enabled = Controller.active and DarkMode.db and DarkMode.db[group] == true
    if not enabled then RestoreTexture(region); return end

    local rule = textureRules[region] or {}
    rule.group, rule.offset, rule.desaturated = group, offset or 0, forceDesaturated ~= false
    textureRules[region] = rule
    SetTexture(region, rule.desaturated, DesiredBrightness(rule))

    if installReactiveHook ~= false and not textureHooks[region] then
        textureHooks[region] = true
        local succeeded, message = pcall(hooksecurefunc, region, "SetVertexColor", function(self)
            if textureApplying[self] or not Controller.active then return end
            local currentRule = textureRules[self]
            if currentRule and DarkMode.db and DarkMode.db[currentRule.group] then Controller:RequestApply(currentRule.group) end
        end)
        if not succeeded then textureHooks[region] = nil; ReportRuntimeError(group .. " hook", message) end
    end
end

local function ApplyPaths(paths, group, offset, desaturated)
    for _, path in ipairs(paths) do ApplyRule(Resolve(path), group, offset, desaturated) end
end

local UNIT_FRAME_PATHS = {
    "PlayerFrame.PlayerFrameContainer.FrameTexture",
    "PlayerFrame.PlayerFrameContainer.AlternatePowerFrameTexture",
    "PlayerFrame.PlayerFrameContainer.VehicleFrameTexture",
    "PlayerFrame.PlayerFrameContent.PlayerFrameContentContextual.PlayerPortraitCornerIcon",
    "TargetFrame.TargetFrameContainer.FrameTexture",
    "FocusFrame.TargetFrameContainer.FrameTexture",
    "TargetFrame.totFrame.FrameTexture",
    "FocusFrameToT.FrameTexture",
    "PetFrameTexture",
    "PartyFrame.MemberFrame1.Texture", "PartyFrame.MemberFrame2.Texture",
    "PartyFrame.MemberFrame3.Texture", "PartyFrame.MemberFrame4.Texture",
    "PlayerFrameGroupIndicatorLeft", "PlayerFrameGroupIndicatorRight", "PlayerFrameGroupIndicatorMiddle",
}

local OBJECTIVE_PATHS = {
    "ObjectiveTrackerFrame.Header.Background", "CampaignQuestObjectiveTracker.Header.Background",
    "QuestObjectiveTracker.Header.Background", "ProfessionsRecipeTracker.Header.Background",
    "WorldQuestObjectiveTracker.Header.Background", "BonusObjectiveTracker.Header.Background",
    "MonthlyActivitiesObjectiveTracker.Header.Background", "AchievementObjectiveTracker.Header.Background",
    "AdventureObjectiveTracker.Header.Background", "UIWidgetObjectiveTracker.Header.Background",
    "ScenarioObjectiveTracker.Header.Background", "WorldQuestTrackerQuestsHeader.Background",
}

local CAST_BAR_PATHS = {
    "TargetFrame.spellbar.Border", "FocusFrame.spellbar.Border", "PlayerCastingBarFrame.Border",
}

local CAST_BACKGROUND_PATHS = {
    "TargetFrame.spellbar.Background", "FocusFrame.spellbar.Background", "PlayerCastingBarFrame.Background",
}

local function ApplyUnitFrames()
    ApplyPaths(UNIT_FRAME_PATHS, "unitFrames")
    for index = 1, 5 do
        ApplyRule(Resolve(("Boss%dTargetFrame.TargetFrameContainer.FrameTexture"):format(index)), "unitFrames")
    end
    ApplyPaths({ "PlayerFrameAlternateManaBarLeftBorder", "PlayerFrameAlternateManaBarRightBorder", "PlayerFrameAlternateManaBarBorder" }, "unitFrames", 0, false)
    ApplyPaths({ "AlternatePowerBar.Border", "AlternatePowerBar.LeftBorder", "AlternatePowerBar.RightBorder" }, "unitFrames", -0.2)
end

local function ApplyRaidFrames()
    for group = 1, 8 do
        local border = _G["CompactRaidGroup" .. group .. "BorderFrame"]
        ForEachResult(border, "GetRegions", function(region)
            if IsObjectType(region, "Texture") then ApplyRule(region, "raidFrames") end
        end)
        for member = 1, 5 do
            local frame = _G[("CompactRaidGroup%dMember%d"):format(group, member)]
            if frame then
                for _, key in ipairs({ "horizDivider", "horizTopBorder", "horizBottomBorder", "vertLeftBorder", "vertRightBorder" }) do
                    ApplyRule(frame[key], "raidFrames")
                end
            end
        end
    end
    local container = _G.CompactPartyFrameBorderFrame or _G.CompactRaidFrameContainerBorderFrame
    ForEachResult(container, "GetRegions", function(region)
        if IsObjectType(region, "Texture") then ApplyRule(region, "raidFrames") end
    end)
    for index = 1, 40 do
        local function StyleFrame(frame)
            if not frame then return end
            for _, key in ipairs({ "horizDivider", "horizTopBorder", "horizBottomBorder", "vertLeftBorder", "vertRightBorder" }) do
                ApplyRule(frame[key], "raidFrames")
            end
        end
        StyleFrame(_G["CompactRaidFrame" .. index])
        if index <= 5 then StyleFrame(_G["CompactPartyFrameMember" .. index]) end
    end
end

local function StyleAura(frame)
    if not frame then return end
    local icon = frame.Icon or frame.icon
    if not icon then return end
    local state = auraStates[frame]
    if not state then
        local captured = { SafeCall(icon, "GetTexCoord") }
        if not captured[1] then return end
        table.remove(captured, 1)
        state = { texCoord = captured }
        auraStates[frame] = state
    end
    local masqueLoaded = _G.C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Masque")
    if Controller.active and DarkMode.db.auras and not masqueLoaded then
        SafeCall(icon, "SetTexCoord", 0.08, 0.92, 0.08, 0.92)
        local border = state.border
        if not border then
            local created, newBorder = SafeCall(frame, "CreateTexture", nil, "OVERLAY", nil, 7)
            border = created and newBorder or nil
            SafeCall(border, "SetAtlas", "Adventures-Spell-Border")
            SafeCall(border, "SetPoint", "TOPLEFT", icon, "TOPLEFT", -2, 2)
            SafeCall(border, "SetPoint", "BOTTOMRIGHT", icon, "BOTTOMRIGHT", 2, -2)
            state.border = border
        end
        if border then SafeCall(border, "Show"); ApplyRule(border, "auras") end
    else
        SafeCall(icon, "SetTexCoord", unpack(state.texCoord))
        if state.border then SafeCall(state.border, "Hide") end
    end
end

local function ApplyAuras()
    local buffFrame = _G.BuffFrame
    local container = buffFrame and buffFrame.AuraContainer
    ForEachResult(container, "GetChildren", StyleAura)
    for member = 1, 5 do
        for buff = 1, 6 do StyleAura(_G[("CompactPartyFrameMember%dBuff%d"):format(member, buff)]) end
    end
    local collapse = buffFrame and buffFrame.CollapseAndExpandButton
    ForEachResult(collapse, "GetRegions", function(region)
        if IsObjectType(region, "Texture") then ApplyRule(region, "auras", 0.02) end
    end)
end

local function ApplyTooltips()
    local names = { "GameTooltip", "ShoppingTooltip1", "ShoppingTooltip2", "ItemRefTooltip", "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2", "EmbeddedItemTooltip", "AceConfigDialogTooltip" }
    for _, name in ipairs(names) do
        local tooltip = _G[name]
        if tooltip and tooltip.NineSlice then
            for key, region in pairs(tooltip.NineSlice) do
                if type(region) == "table" and type(region.SetVertexColor) == "function" then
                    -- A SetVertexColor post-hook here runs inside Blizzard's
                    -- embedded UI-widget tooltip setup. In Midnight that taints
                    -- the dimensions returned by the tooltip and causes secret
                    -- number arithmetic errors in UIWidgetTemplateBase:Setup.
                    ApplyRule(region, "tooltips", key == "Center" and -1 or 0, nil, false)
                end
            end
        end
        local compare = tooltip and tooltip.CompareHeader
        ForEachResult(compare, "GetRegions", function(region)
            if not IsObjectType(region, "FontString") then ApplyRule(region, "tooltips", nil, nil, false) end
        end)
    end
end

local function ApplyMinimap()
    local minimap = _G.Minimap
    if minimap then
        local function Inspect(frame)
            ForEachResult(frame, "GetRegions", function(region)
                if not IsObjectType(region, "Texture") then return end
                local succeeded, texture = SafeCall(region, "GetTexture")
                if succeeded and not IsSecret(texture)
                    and texture and tostring(texture):find("136430", 1, true) then ApplyRule(region, "minimap") end
            end)
        end
        ForEachResult(minimap, "GetChildren", function(child)
            Inspect(child)
            ForEachResult(child, "GetChildren", Inspect)
        end)
    end
    ApplyPaths({ "MinimapCompassTexture" }, "minimap")
    local minimapContainer = Resolve("MinimapCluster.MinimapContainer.Minimap")
    for _, button in pairs({ minimapContainer and minimapContainer.ZoomOut, minimapContainer and minimapContainer.ZoomIn, _G.ExpansionLandingPageMinimapButton }) do
        ForEachResult(button, "GetRegions", function(region)
            if IsObjectType(region, "Texture") then ApplyRule(region, "minimap") end
        end)
    end
end

local function ApplyClassResources()
    local definitions = {
        { "RuneFrame", { BG_Active=0, BG_Inactive=0 } },
        { "WarlockPowerFrame", { Background=0.1 } },
        { "DruidComboPointBarFrame", { BG_Inactive=0.2, BG_Active=0.1, ChargedFrameActive=0.1 } },
        { "MageArcaneChargesFrame", { ArcaneBG=0.15 } },
        { "MonkHarmonyBarFrame", { Chi_BG=0.1, Chi_BG_Active=0 } },
        { "RogueComboPointBarFrame", { BGInactive=0.45, BGActive=0.2 } },
        { "PaladinPowerBarFrame", { Background=0, ActiveTexture=0 } },
    }
    local function ApplyDefinition(frame, fields)
        if frame then
            ForEachResult(frame, "GetChildren", function(child)
                for key, offset in pairs(fields) do ApplyRule(child[key], "classResources", offset) end
            end)
            for key, offset in pairs(fields) do ApplyRule(frame[key], "classResources", offset) end
        end
    end
    for _, definition in ipairs(definitions) do ApplyDefinition(_G[definition[1]], definition[2]) end

    local personal = _G.PersonalResourceDisplayFrame and PersonalResourceDisplayFrame.classFrame
    if personal then
        local playerClass = UnitClassBase and UnitClassBase("player")
        local fields = playerClass == "DRUID" and { BG_Inactive=0.2, BG_Active=0.1, ChargedFrameActive=0.1 }
            or playerClass == "MAGE" and { ArcaneBG=0.15 }
            or playerClass == "MONK" and { Chi_BG=0.1, Chi_BG_Active=0 }
            or playerClass == "ROGUE" and { BGInactive=0.45, BGActive=0.2 }
            or playerClass == "WARLOCK" and { Background=0.1 }
            or playerClass == "PALADIN" and { Background=0, ActiveTexture=0 }
        if fields then ApplyDefinition(personal, fields) end
    end
    local essence = _G.EssencePlayerFrame
    if essence then
        ForEachResult(essence, "GetChildren", function(child)
            for _, path in ipairs({ "EssenceFillDone.CircBG", "EssenceFillDone.CircBGActive", "EssenceFillDone.RimGlow", "EssenceFilling.EssenceBG", "EssenceEmpty.EssenceBG", "EssenceDepleting.EssenceBG", "EssenceDepleting.CircBGActive", "EssenceDepleting.RimGlow" }) do
                local value = child
                for key in path:gmatch("[^.]+") do value = value and value[key] end
                local offset = (path:find("RimGlow", 1, true) or path == "EssenceFillDone.CircBG") and 0.1 or 0
                ApplyRule(value, "classResources", offset)
            end
        end)
    end
end

local function ApplyCooldownManager()
    local viewer = _G.BuffBarCooldownViewer
    local pool = viewer and viewer.itemFramePool
    if pool and type(pool.EnumerateActive) == "function" then
        for item in pool:EnumerateActive() do ApplyRule(item and item.Bar and item.Bar.BarBG, "cooldownManager") end
    end
end

local function ApplyActionBars()
    local prefixes = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton", "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button", "PetActionButton", "StanceButton" }
    for _, prefix in ipairs(prefixes) do
        for index = 1, 12 do ApplyRule(_G[prefix .. index .. "NormalTexture"], "actionBars", 0.15) end
    end
    local main = _G.MainMenuBar or _G.MainActionBar
    if main then
        ForEachResult(main, "GetChildren", function(child)
            ApplyRule(child.TopEdge, "actionBars", 0.15)
            ApplyRule(child.BottomEdge, "actionBars", 0.15)
            ApplyRule(child.Center, "actionBars", 0.15)
        end)
    end
    ApplyRule(main and main.BorderArt, "actionBars", 0.15)
    ApplyRule(main and main.EndCaps and main.EndCaps.LeftEndCap, "actionBars", 0.25)
    ApplyRule(main and main.EndCaps and main.EndCaps.RightEndCap, "actionBars", 0.25)
    ApplyPaths({ "StatusTrackingBarManager.MainStatusTrackingBarContainer.BarFrameTexture", "StatusTrackingBarManager.SecondaryStatusTrackingBarContainer.BarFrameTexture" }, "actionBars", 0.15)
    for index = 1, 180 do
        local button = _G["BT4Button" .. index] or _G["DominosActionButton" .. index]
        if button and button.GetNormalTexture then ApplyRule(button:GetNormalTexture(), "actionBars", 0.15) end
    end
    for index = 1, 10 do
        local button = _G["BT4PetButton" .. index] or _G["DominosPetActionButton" .. index]
        if button and button.GetNormalTexture then ApplyRule(button:GetNormalTexture(), "actionBars", 0.15) end
    end
    for index = 0, 3 do ApplyRule(_G["BlizzardArtTex" .. index], "actionBars", 0.15) end
    ApplyRule(_G.BlizzardArtLeftCap, "actionBars", 0.25)
    ApplyRule(_G.BlizzardArtRightCap, "actionBars", 0.25)
end

local function ApplyCastBars()
    ApplyPaths(CAST_BAR_PATHS, "castBars", 0.1)
    ApplyPaths(CAST_BACKGROUND_PATHS, "castBars", 0.3)
    for index = 1, 5 do
        ApplyRule(Resolve(("Boss%dTargetFrame.spellbar.Border"):format(index)), "castBars", 0.1)
        ApplyRule(Resolve(("Boss%dTargetFrame.spellbar.Background"):format(index)), "castBars", 0.3)
        ApplyRule(Resolve(("Party%dSpellBar.Border"):format(index)), "castBars", 0.1)
        ApplyRule(Resolve(("Party%dSpellBar.Background"):format(index)), "castBars", 0.3)
    end
    ApplyRule(Resolve("PetSpellBar.Border"), "castBars", 0.1)
    ApplyRule(Resolve("PetSpellBar.Background"), "castBars", 0.3)
end

local function ApplyVigor()
    local container = _G.UIWidgetPowerBarContainerFrame
    if not container then return end
    ForEachResult(container, "GetChildren", function(child)
        for _, region in pairs({ child.DecorLeft, child.DecorRight }) do
            if GetAtlas(region) == "dragonriding_vigor_decor" then ApplyRule(region, "vigor", 0.1) end
        end
        ForEachResult(child, "GetChildren", function(grandchild)
            local frame = grandchild.Frame
            if GetAtlas(frame) == "dragonriding_vigor_frame" then ApplyRule(frame, "vigor", 0.1) end
        end)
    end)
end

local function ApplyDamageMeter()
    for index = 1, 3 do ApplyRule(_G["DamageMeterSessionWindow" .. index] and _G["DamageMeterSessionWindow" .. index].Header, "damageMeter") end
end

local function ApplyEliteFrames()
    ApplyRule(Resolve("TargetFrame.TargetFrameContainer.BossPortraitFrameTexture"), "eliteFrames", 0.25)
    ApplyRule(Resolve("FocusFrame.TargetFrameContainer.BossPortraitFrameTexture"), "eliteFrames", 0.25)
end

local function ApplyTotems()
    local frame = _G.TotemFrame
    if not frame then return end
    ForEachResult(frame, "GetChildren", function(child) ApplyRule(child.Border, "unitFrames") end)
end

local GROUP_APPLIERS = {
    unitFrames = function() ApplyUnitFrames(); ApplyTotems() end,
    raidFrames = ApplyRaidFrames,
    auras = ApplyAuras,
    tooltips = ApplyTooltips,
    minimap = ApplyMinimap,
    objectiveTracker = function() ApplyPaths(OBJECTIVE_PATHS, "objectiveTracker") end,
    damageMeter = ApplyDamageMeter,
    eliteFrames = ApplyEliteFrames,
    classResources = ApplyClassResources,
    cooldownManager = ApplyCooldownManager,
    actionBars = ApplyActionBars,
    castBars = ApplyCastBars,
    vigor = ApplyVigor,
}

local function ApplyGroup(group, apply)
    local succeeded, message = xpcall(apply, Traceback)
    if not succeeded then ReportRuntimeError(group, message) end
    return succeeded
end

function Controller:ApplyAll()
    if not self.active or not DarkMode.db then return end
    for group, apply in pairs(GROUP_APPLIERS) do ApplyGroup(group, apply) end
end

function Controller:RequestApply(group)
    if not self.active then return end
    if group and GROUP_APPLIERS[group] then self.dirty[group] = true
    else self.dirty.all = true end
    core:Defer("darkMode.apply", 0, function()
        if not self.active then wipe(self.dirty); return end
        local dirty = self.dirty
        self.dirty = {}
        if dirty.all then self:ApplyAll(); return end
        for dirtyGroup in pairs(dirty) do
            local apply = GROUP_APPLIERS[dirtyGroup]
            if apply then ApplyGroup(dirtyGroup, apply) end
        end
    end, "darkMode")
end

function Controller:RestoreAll()
    for region in pairs(textureStates) do RestoreTexture(region) end
    for frame, state in pairs(auraStates) do
        local icon = frame and (frame.Icon or frame.icon)
        if icon and state.texCoord then SafeCall(icon, "SetTexCoord", unpack(state.texCoord)) end
        if state.border then SafeCall(state.border, "Hide") end
    end
end

function Controller:InstallHooks()
    local flags = self.hookFlags
    -- Do not hook SharedTooltip_SetBackdropStyle. The shared function is used
    -- while protected UI widgets build embedded item tooltips; an addon
    -- post-hook contaminates the remainder of that sizing path.
    local damageMeterController = core.DamageMeter and core.DamageMeter.Controller
    if damageMeterController and type(damageMeterController.InstallHooks) == "function" then damageMeterController:InstallHooks() end
    if not flags.totem and _G.TotemFrame and type(TotemFrame.Update) == "function" then
        hooksecurefunc(TotemFrame, "Update", function() Controller:RequestApply("unitFrames") end)
        flags.totem = true
    end
    if not flags.cooldownManager and _G.BuffBarCooldownViewer and type(BuffBarCooldownViewer.OnAcquireItemFrame) == "function" then
        hooksecurefunc(BuffBarCooldownViewer, "OnAcquireItemFrame", function() Controller:RequestApply("cooldownManager") end)
        flags.cooldownManager = true
    end
end

local eventFrame = CreateFrame("Frame")
local ADDON_GROUPS = {
    Blizzard_CompactRaidFrames = { "raidFrames", "auras" },
    Blizzard_CooldownViewer = { "cooldownManager" },
    Blizzard_DamageMeter = { "damageMeter" },
    Blizzard_ObjectiveTracker = { "objectiveTracker" },
    Blizzard_PlayerSpells = { "classResources" },
}

eventFrame:SetScript("OnEvent", function(_, event, unitOrAddon)
    if not Controller.active then return end
    if event == "ADDON_LOADED" and not ADDON_GROUPS[unitOrAddon] then return end
    Controller:InstallHooks()
    if event == "PLAYER_ENTERING_WORLD" then
        Controller:RequestApply()
        core:Defer("darkMode.enteringWorld", 0.1, function()
            if Controller.active then Controller:ApplyAll() end
        end, "darkMode")
    elseif event == "ADDON_LOADED" then
        for _, group in ipairs(ADDON_GROUPS[unitOrAddon]) do Controller:RequestApply(group) end
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
        Controller:RequestApply("classResources")
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        Controller:RequestApply("classResources")
        Controller:RequestApply("actionBars")
    elseif event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
        Controller:RequestApply("vigor")
    elseif event == "GROUP_ROSTER_UPDATE" then
        Controller:RequestApply("raidFrames")
        Controller:RequestApply("auras")
    elseif event == "UNIT_AURA" and (unitOrAddon == "player" or type(unitOrAddon) == "string" and unitOrAddon:match("^party%d$")) then
        Controller:RequestApply("auras")
    end
end)

function Controller:RegisterEvents()
    if self.eventsRegistered then return end
    for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_SPECIALIZATION_CHANGED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_MOUNT_DISPLAY_CHANGED", "GROUP_ROSTER_UPDATE" }) do
        eventFrame:RegisterEvent(event)
    end
    eventFrame:RegisterUnitEvent("UNIT_AURA", "player", "party1", "party2", "party3", "party4")
    self.eventsRegistered = true
end

local module = { id="darkMode", name="Dark Mode", defaultEnabled=true }

function module:OnEnable()
    wipe(reportedRuntimeErrors)
    DarkMode:InitializeDatabase()
    Controller.active = true
    Controller:RegisterEvents()
    Controller:InstallHooks()
    if DarkMode.Options then
        core:TryOptionalRegistration("settings.darkMode", function() return DarkMode.Options:Register() end, 20)
    end
    Controller:RequestApply()
end

function module:OnDisable()
    Controller.active = false
    core:CancelDeferredOwner("darkMode")
    wipe(Controller.dirty)
    eventFrame:UnregisterAllEvents()
    Controller.eventsRegistered = false
    Controller:RestoreAll()
end

core:RegisterModule(module.id, module)
