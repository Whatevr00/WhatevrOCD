-- Feature bundle. Sections keep independent local scopes and original load order.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrDarkMode.lua
local _, core = ...
core:RegisterDatabaseRootKey("account", "darkMode")

-- Reimplementation of BetterBlizzFrames' dark-mode behavior, included with
-- permission from its author, Bodify. WhatevrOCD owns the lifecycle and data.

local DarkMode = core.DarkMode or {}
core.DarkMode = DarkMode

local DB_KEYS = {
    intensity=true, unitFrames=true, raidFrames=true, auras=true,
    tooltips=true, minimap=true, objectiveTracker=true, damageMeter=true,
    classResources=true, cooldownManager=true,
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
    local colorSucceeded, capturedRed, capturedGreen, capturedBlue, capturedAlpha = SafeCall(region, "GetVertexColor")
    if not colorSucceeded or type(capturedRed) ~= "number" or type(capturedGreen) ~= "number"
        or type(capturedBlue) ~= "number" or type(capturedAlpha) ~= "number"
        or IsSecret(capturedRed) or IsSecret(capturedGreen) or IsSecret(capturedBlue) or IsSecret(capturedAlpha) then
        return nil
    end
    local succeeded, desaturated = SafeCall(region, "IsDesaturated")
    if not succeeded or IsSecret(desaturated) or type(desaturated) ~= "boolean" then return nil end
    local state = { red=capturedRed, green=capturedGreen, blue=capturedBlue, alpha=capturedAlpha, desaturated=desaturated }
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
    textureApplying[region] = true
    local succeeded, message = xpcall(function()
        if type(region.SetDesaturated) == "function" then region:SetDesaturated(state.desaturated) end
        region:SetVertexColor(state.red, state.green, state.blue, state.alpha)
    end, Traceback)
    textureApplying[region] = nil
    if succeeded then textureStates[region] = nil else ReportRuntimeError("restore texture", message) end
end

local function DesiredBrightness(rule)
    local base = DarkMode.db and DarkMode.db.intensity or DarkMode.DEFAULTS.intensity
    return Clamp(base + (rule.offset or 0), 0, 1)
end

local function ApplyRule(region, group, offset, forceDesaturated, installReactiveHook)
    if not IsUsable(region) or type(region.SetVertexColor) ~= "function" then return end
    local enabled = Controller.active and DarkMode.db and DarkMode.db[group] == true
    if not enabled then RestoreTexture(region); return end
    if not CaptureTexture(region) then return end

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

local function ApplyPaths(paths, group, offset, desaturated, installReactiveHook)
    for _, path in ipairs(paths) do ApplyRule(Resolve(path), group, offset, desaturated, installReactiveHook) end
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
    -- Aura animations can own TexCoords in 12.1.5. Do not crop or restore
    -- coordinates while that aspect belongs to Blizzard's animation system.
    if type(icon.HasSecretAspect) == "function" and Enum and Enum.SecretAspect then
        local succeeded, restricted = SafeCall(icon, "HasSecretAspect", Enum.SecretAspect.TexCoords)
        if not succeeded or IsSecret(restricted) or restricted ~= false then return end
    end
    local state = auraStates[frame]
    if not state then
        local captured = { SafeCall(icon, "GetTexCoord") }
        if not captured[1] then return end
        table.remove(captured, 1)
        for _, coordinate in ipairs(captured) do
            if IsSecret(coordinate) or type(coordinate) ~= "number" then return end
        end
        if #captured ~= 4 and #captured ~= 8 then return end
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
    local tooltips = {
        _G.GameTooltip, _G.ShoppingTooltip1, _G.ShoppingTooltip2, _G.ItemRefTooltip,
        _G.ItemRefShoppingTooltip1, _G.ItemRefShoppingTooltip2, _G.EmbeddedItemTooltip,
    }
    local enabled = Controller.active and DarkMode.db and DarkMode.db.tooltips
    for _, tooltip in ipairs(tooltips) do
        local nineSlice = IsUsable(tooltip) and tooltip.NineSlice
        if IsUsable(nineSlice) then
            for key, region in pairs(nineSlice) do
                if key ~= "Center" and type(region) == "table" and type(region.SetVertexColor) == "function" then
                    ApplyRule(region, "tooltips", nil, nil, false)
                end
            end
            local center = nineSlice.Center
            if IsUsable(center) then
                if enabled and CaptureTexture(center) and type(nineSlice.SetCenterColor) == "function" then
                    SafeCall(nineSlice, "SetCenterColor", 0, 0, 0, 1)
                elseif not enabled then
                    RestoreTexture(center)
                end
            end
        end
        local compare = IsUsable(tooltip) and tooltip.CompareHeader
        ForEachResult(compare, "GetRegions", function(region)
            if not IsObjectType(region, "FontString") then ApplyRule(region, "tooltips", nil, nil, false) end
        end)
    end
    local aceTooltip = _G.AceConfigDialogTooltip
    local nineSlice = IsUsable(aceTooltip) and aceTooltip.NineSlice
    if IsUsable(nineSlice) then
        for key, region in pairs(nineSlice) do
            if key ~= "Center" and type(region) == "table" and type(region.SetVertexColor) == "function" then
                ApplyRule(region, "tooltips", nil, nil, false)
            end
        end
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

local function ApplyDamageMeter()
    for index = 1, 3 do ApplyRule(_G["DamageMeterSessionWindow" .. index] and _G["DamageMeterSessionWindow" .. index].Header, "damageMeter") end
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
    objectiveTracker = function() ApplyPaths(OBJECTIVE_PATHS, "objectiveTracker", nil, nil, false) end,
    damageMeter = ApplyDamageMeter,
    classResources = ApplyClassResources,
    cooldownManager = ApplyCooldownManager,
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
    -- Combat aura bursts need cosmetic styling only once per short batch.
    core:Defer("darkMode.apply", group == "auras" and 0.1 or 0, function()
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
    local damageMeterController = core.DamageMeter and core.DamageMeter.Controller
    if damageMeterController and type(damageMeterController.InstallHooks) == "function" then
        core:RunProtected("darkMode.hook.damageMeter", "Dark Mode Damage Meter hook", function()
            damageMeterController:InstallHooks()
        end)
    end
    if not flags.totem and _G.TotemFrame and type(TotemFrame.Update) == "function" then
        flags.totem = pcall(hooksecurefunc, TotemFrame, "Update", function()
            pcall(Controller.RequestApply, Controller, "unitFrames")
        end)
    end
    if not flags.cooldownManager and _G.BuffBarCooldownViewer and type(BuffBarCooldownViewer.OnAcquireItemFrame) == "function" then
        flags.cooldownManager = pcall(hooksecurefunc, BuffBarCooldownViewer, "OnAcquireItemFrame", function()
            pcall(Controller.RequestApply, Controller, "cooldownManager")
        end)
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
    core:RunProtected("darkMode.event." .. tostring(event),"Dark Mode event '" .. tostring(event) .. "'",function()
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
      elseif event == "PLAYER_SPECIALIZATION_CHANGED" then Controller:RequestApply("classResources")
      elseif event == "UPDATE_SHAPESHIFT_FORM" then Controller:RequestApply("classResources")
      elseif event == "GROUP_ROSTER_UPDATE" then Controller:RequestApply("raidFrames"); Controller:RequestApply("auras")
      elseif event == "UNIT_AURA" and (unitOrAddon == "player" or type(unitOrAddon) == "string" and unitOrAddon:match("^party%d$")) then Controller:RequestApply("auras") end
    end)
end)

function Controller:RegisterEvents()
    if self.eventsRegistered then return end
    for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_SPECIALIZATION_CHANGED", "UPDATE_SHAPESHIFT_FORM", "GROUP_ROSTER_UPDATE" }) do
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
-- END FEATURE: WhatevrDarkMode.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrDarkMode_options.lua
local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel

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
    local header=SettingsHelpers:AddHeader(category, "Dark Mode")
    if header then header.layoutFullWidth=true;header.layoutColumnFlow=true end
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

    local options={
        {"unitFrames", "Unit Frames", "Darkens player, target, focus, pet, party, boss, and alternate-power frame artwork."},
        {"raidFrames", "Party And Raid Borders", "Darkens Blizzard compact party and raid frame borders and dividers."},
        {"damageMeter", "Damage Meter Headers", "Darkens Blizzard's original Damage Meter window headers."},
        {"objectiveTracker", "Objective Tracker Headers", "Darkens Blizzard Objective Tracker section headers."},
        {"auras", "Aura Borders", "Uses cropped icons with dark borders for player and compact-party auras."},
        {"classResources", "Class Resources", "Darkens supported class-resource backgrounds and borders."},
        {"cooldownManager", "Cooldown Manager Buff Bars", "Darkens the background artwork of Blizzard Cooldown Manager buff bars."},
        {"tooltips", "Tooltips", "Darkens Blizzard tooltip artwork."},
        {"minimap", "Minimap", "Darkens the minimap border, compass, zoom buttons, and expansion button artwork."},
    }
    table.sort(options,function(left,right) return left[2]:lower()<right[2]:lower() end)
    for _,option in ipairs(options) do Checkbox(category,unpack(option)) end

    Settings.RegisterAddOnCategory(category)
    self.registered = true
    return true
end
-- END FEATURE: WhatevrDarkMode_options.lua
  end
  InitializeFeature(...)
end
