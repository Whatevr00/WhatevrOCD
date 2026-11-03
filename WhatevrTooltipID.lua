local _, core = ...
core:RegisterDatabaseRootKey("account", "tooltipID")

local AURA_ID_CVAR = "tooltipShowAuraSpellIDs"
local IsSecretValue = issecretvalue or function()
    return false
end

local LABEL_COLOR = { r = 0.60, g = 0.80, b = 1.00 }
local VALUE_COLOR = { r = 1.00, g = 0.82, b = 0.00 }
local IsUsableObject = assert(core.IsUsableObject, "WhatevrOCD safe object helpers must load first")
local SafeMethod = assert(core.SafeMethod, "WhatevrOCD safe object helpers must load first")

local SafeField = assert(core.SafeField, "WhatevrOCD safe field helper must load first")
local trackedTooltips = setmetatable({}, { __mode = "k" })

local function ShiftHeld()
    return type(IsShiftKeyDown) == "function" and IsShiftKeyDown() == true
end

local TYPE_DEFINITIONS = {
    {
        enumName = "Item",
        label = "Item ID",
        fields = { "id" },
    },
    {
        enumName = "Currency",
        label = "Currency ID",
        fields = { "id" },
    },
    {
        enumName = "Spell",
        label = "Spell ID",
        fields = { "id", "spellID" },
    },
    {
        enumName = "UnitAura",
        label = "Spell ID",
        fields = { "spellId", "spellID" },
        aura = true,
    },
    {
        enumName = "Achievement",
        label = "Achievement ID",
        fields = { "id" },
    },
    {
        enumName = "Quest",
        label = "Quest ID",
        fields = { "id", "questID" },
    },
    {
        enumName = "Unit",
        label = "NPC ID",
        npc = true,
    },
}

local function GetDatabase()
    WhatevrOCDDB = type(WhatevrOCDDB) == "table" and WhatevrOCDDB or {}

    local db = WhatevrOCDDB.tooltipID
    if type(db) ~= "table" then db = {}; WhatevrOCDDB.tooltipID = db end
    core:PruneDatabaseTable(db, {
        nativeAuraManaged = true,
        nativeAuraOriginal = true,
    })
    return db
end

local function ReadNativeAuraIDSetting()
    local getter = C_CVar and C_CVar.GetCVar or GetCVar
    if type(getter) ~= "function" then
        return false
    end

    local succeeded, value = pcall(getter, AURA_ID_CVAR)
    if not succeeded or value == nil then
        return false
    end
    return true, value == true or value == 1 or value == "1"
end

local function WriteNativeAuraIDSetting(enabled)
    local setter = C_CVar and C_CVar.SetCVar or SetCVar
    if type(setter) ~= "function" then
        return false
    end
    return pcall(setter, AURA_ID_CVAR, enabled and "1" or "0")
end

local function SafeNumber(value)
    if value == nil or IsSecretValue(value) then
        return nil
    end

    local succeeded, numberValue = pcall(tonumber, value)
    if not succeeded then
        return nil
    end
    return numberValue
end

local function GetID(tooltipData, fields)
    if not tooltipData or IsSecretValue(tooltipData) then
        return nil
    end

    for _, field in ipairs(fields) do
        local succeeded, value = SafeField(tooltipData, field)
        local id = succeeded and SafeNumber(value)
        if id then
            return id
        end
    end
    return nil
end

local function GetNPCID(tooltipData)
    if not tooltipData or IsSecretValue(tooltipData) then
        return nil
    end

    local succeeded, guid = SafeField(tooltipData, "guid")
    if not succeeded then return nil end
    if type(guid) ~= "string" or IsSecretValue(guid) then
        return nil
    end

    if C_CreatureInfo and type(C_CreatureInfo.GetCreatureID) == "function" then
        local succeeded, npcID = pcall(C_CreatureInfo.GetCreatureID, guid)
        if succeeded then
            npcID = SafeNumber(npcID)
            if npcID then
                return npcID
            end
        end
    end

    local succeeded, unitType, npcID = pcall(string.match, guid, "^([^-]+)%-[^-]*%-[^-]*%-[^-]*%-[^-]*%-(%d+)%-")
    if not succeeded or (unitType ~= "Creature" and unitType ~= "Vehicle") then
        return nil
    end
    return SafeNumber(npcID)
end

local function GetDefinitionID(tooltipData, definition)
    if definition.npc then
        return GetNPCID(tooltipData)
    end
    return GetID(tooltipData, definition.fields)
end

local function ClearProcessedState(tooltip)
    trackedTooltips[tooltip] = nil
    local succeeded, state = SafeField(tooltip, "__WhatevrTooltipIDState")
    if not succeeded then return end
    if state then
        state.dataInstanceID = nil
        state.tooltipType = nil
        state.id = nil
        state.sourceType = nil
        state.definition = nil
        state.unitData = nil
        state.left = nil
        state.right = nil
    end
end

local function GetProcessedState(tooltip)
    if not IsUsableObject(tooltip) then return nil end
    local succeeded, state = SafeField(tooltip, "__WhatevrTooltipIDState")
    if not succeeded then return nil end
    if state then
        return state
    end

    state = {}
    succeeded = pcall(function() tooltip.__WhatevrTooltipIDState = state end)
    if not succeeded then return nil end

    local hasHook, hookScript = SafeField(tooltip, "HookScript")
    if hasHook and type(hookScript) == "function" then
        local hasHasScript, hasScript = SafeField(tooltip, "HasScript")
        local clearedSupported = not hasHasScript or type(hasScript) ~= "function"
        if type(hasScript) == "function" then
            local checked, supported = pcall(hasScript, tooltip, "OnTooltipCleared")
            clearedSupported = checked and supported == true
        end
        if clearedSupported then SafeMethod(tooltip, "HookScript", "OnTooltipCleared", ClearProcessedState) end
        local hideSupported = not hasHasScript or type(hasScript) ~= "function"
        if type(hasScript) == "function" then
            local checked, supported = pcall(hasScript, tooltip, "OnHide")
            hideSupported = checked and supported == true
        end
        if hideSupported then SafeMethod(tooltip, "HookScript", "OnHide", ClearProcessedState) end
    end
    return state
end

local Controller = {
    active = false,
    hooksInstalled = false,
    hookTypes = {},
    nativeAuraAvailable = false,
}

function Controller:UpdateNativeAuraIDs()
    local available, enabled = ReadNativeAuraIDSetting()
    self.nativeAuraAvailable = available
    if not available then
        return
    end

    local db = GetDatabase()
    if not db.nativeAuraManaged then
        db.nativeAuraManaged = true
        db.nativeAuraOriginal = enabled == true
    end
    local wanted = ShiftHeld()
    if enabled ~= wanted then
        WriteNativeAuraIDSetting(wanted)
    end
end

function Controller:RestoreNativeAuraIDs()
    local db = GetDatabase()
    if db.nativeAuraManaged then
        local available = ReadNativeAuraIDSetting()
        if available then
            WriteNativeAuraIDSetting(db.nativeAuraOriginal == true)
            db.nativeAuraManaged = nil
            db.nativeAuraOriginal = nil
        end
    end
    self.nativeAuraAvailable = false
end

function Controller:AddID(tooltip, tooltipData, definition, tooltipType)
    if not self.active or not tooltip or not tooltipData then
        return
    end
    if not IsUsableObject(tooltip) then return end
    local state = GetProcessedState(tooltip)
    if not state then return end
    -- Remember tooltips even while Shift is up so pressing it can rebuild the
    -- tooltip under the cursor without requiring another mouseover.
    trackedTooltips[tooltip] = true
    state.sourceType = tooltipType
    if definition.npc then
        -- Retain only readable source values for our own ID row. Never cache
        -- Blizzard's complete tooltip data, which can contain secret line units.
        local readable, guid = SafeField(tooltipData, "guid")
        if readable and not IsSecretValue(guid) and type(guid) == "string" then
            state.unitData = state.unitData or {}
            state.unitData.guid = guid
            local instanceOK, instance = SafeField(tooltipData, "dataInstanceID")
            state.unitData.dataInstanceID = instanceOK and SafeNumber(instance) or nil
            state.definition = definition
        else
            state.unitData, state.definition = nil, nil
        end
    end
    if not ShiftHeld() then return end
    if definition.aura and self.nativeAuraAvailable then
        return
    end

    local id = GetDefinitionID(tooltipData, definition)
    local hasAddLine, addDoubleLine = SafeField(tooltip, "AddDoubleLine")
    if not id or not hasAddLine or type(addDoubleLine) ~= "function" then
        return
    end

    local hasInstanceID, rawInstanceID = SafeField(tooltipData, "dataInstanceID")
    local dataInstanceID = hasInstanceID and SafeNumber(rawInstanceID)
    if state.dataInstanceID == dataInstanceID and state.tooltipType == tooltipType and state.id == id then
        return
    end

    local added = SafeMethod(tooltip, "AddDoubleLine",
        definition.label .. ":",
        tostring(id),
        LABEL_COLOR.r,
        LABEL_COLOR.g,
        LABEL_COLOR.b,
        VALUE_COLOR.r,
        VALUE_COLOR.g,
        VALUE_COLOR.b
    )
    if added then
        state.dataInstanceID = dataInstanceID
        state.tooltipType = tooltipType
        state.id = id
        local countOK, count = SafeMethod(tooltip, "NumLines")
        if countOK and not IsSecretValue(count) and type(count) == "number" then
            local leftOK, left = SafeField(tooltip, "TextLeft" .. count)
            local rightOK, right = SafeField(tooltip, "TextRight" .. count)
            if not leftOK then left = nil end
            if not rightOK then right = nil end
            local nameOK, name = SafeMethod(tooltip, "GetName")
            if nameOK and not IsSecretValue(name) and type(name) == "string" then
                left = left or _G[name .. "TextLeft" .. count]
                right = right or _G[name .. "TextRight" .. count]
            end
            state.left, state.right = left, right
        end
    end
end

local function CanReplayTooltip(tooltip)
    if InCombatLockdown and InCombatLockdown() then return false end
    local stateOK, state = SafeField(tooltip, "__WhatevrTooltipIDState")
    if stateOK and state and Enum.TooltipDataType.Unit and state.sourceType == Enum.TooltipDataType.Unit then
        return false
    end
    local fieldOK, getter = SafeField(tooltip, "GetUnit")
    if not fieldOK then return false end
    if type(getter) == "function" then
        local unitOK, name, unit = SafeMethod(tooltip, "GetUnit")
        if not unitOK or IsSecretValue(name) or IsSecretValue(unit) or unit ~= nil then return false end
    end
    return true
end

function Controller:RefreshOwnedID(tooltip)
    local readable, state = SafeField(tooltip, "__WhatevrTooltipIDState")
    if not readable or not state then return end
    if self.active and ShiftHeld() then
        if state.unitData and state.definition then
            self:AddID(tooltip, state.unitData, state.definition, state.sourceType)
        end
        if state.id then SafeMethod(state.left, "Show");SafeMethod(state.right, "Show") end
    else
        SafeMethod(state.left, "Hide");SafeMethod(state.right, "Hide")
    end
end

function Controller:RefreshVisibleTooltips()
    -- Rebuilds clear and repopulate tracking through tooltip callbacks. Take a
    -- snapshot so those callbacks cannot change the table being iterated.
    local visible = {}
    for tooltip in pairs(trackedTooltips) do visible[#visible + 1] = tooltip end
    if _G.GameTooltip and not trackedTooltips[_G.GameTooltip] then
        visible[#visible + 1] = _G.GameTooltip
    end
    local refreshComparison = false
    for _, tooltip in ipairs(visible) do
        local succeeded, shown = SafeMethod(tooltip, "IsShown")
        if succeeded and not IsSecretValue(shown) and shown == true then
            local readable, header = SafeField(tooltip, "CompareHeader")
            if readable and header ~= nil then
                -- ShoppingTooltipTemplate clears handler info in ClearLines.
                -- A generic rebuild changes append to false and then loses its
                -- infoList while processing. The comparison owner must rebuild it.
                if CanReplayTooltip(tooltip) then refreshComparison = true
                else self:RefreshOwnedID(tooltip) end
            elseif CanReplayTooltip(tooltip) then
                ClearProcessedState(tooltip)
                SafeMethod(tooltip, "RebuildFromTooltipInfo")
            else
                -- Restricted/unit tooltip data must be rebuilt by Blizzard.
                -- Touch only our appended ID text; leave native rows intact.
                self:RefreshOwnedID(tooltip)
            end
        end
    end
    if refreshComparison then
        local manager = _G.TooltipComparisonManager
        local ownerOK, owner = SafeField(manager, "tooltip")
        local itemOK, item = SafeField(manager, "comparisonItem")
        local shownOK, shown = SafeMethod(owner, "IsShown")
        if ownerOK and itemOK and item and shownOK and shown == true and CanReplayTooltip(owner) then
            local anchorOK, anchor = SafeField(manager, "anchorFrame")
            -- Use the public comparison entry point to retain headers, deltas,
            -- and paired-item selection, after all source tooltips are refreshed.
            SafeMethod(manager, "CompareItem", item, owner, anchorOK and anchor or nil)
        end
    end
end

function Controller:InstallHooks()
    if self.hooksInstalled then
        return true
    end
    if not TooltipDataProcessor
        or type(TooltipDataProcessor.AddTooltipPostCall) ~= "function"
        or not Enum
        or not Enum.TooltipDataType then
        return false
    end

    local complete = true
    for _, definition in ipairs(TYPE_DEFINITIONS) do
        local tooltipType = Enum.TooltipDataType[definition.enumName]
        if tooltipType ~= nil and not self.hookTypes[tooltipType] then
            local callbackDefinition = definition
            local callbackType = tooltipType
            local succeeded = pcall(TooltipDataProcessor.AddTooltipPostCall, callbackType, function(tooltip, tooltipData)
                Controller:AddID(tooltip, tooltipData, callbackDefinition, callbackType)
            end)
            if succeeded then self.hookTypes[tooltipType] = true end
        end
        if tooltipType ~= nil and not self.hookTypes[tooltipType] then complete = false end
    end

    self.hooksInstalled = complete
    return complete
end

local eventFrame = CreateFrame("Frame")

function Controller:SetEnabled(enabled)
    enabled = enabled == true
    if enabled then
        self:InstallHooks()
        self.active = true
        self.shiftDown = ShiftHeld()
        eventFrame:RegisterEvent("PLAYER_LOGOUT")
        eventFrame:RegisterEvent("MODIFIER_STATE_CHANGED")
        self:UpdateNativeAuraIDs()
        self:RefreshVisibleTooltips()
        return
    end

    self.active = false
    self:RestoreNativeAuraIDs()
    eventFrame:UnregisterEvent("PLAYER_LOGOUT")
    eventFrame:UnregisterEvent("MODIFIER_STATE_CHANGED")
    self:RefreshVisibleTooltips()
end

eventFrame:SetScript("OnEvent", function(_, event, key)
    core:RunProtected("tooltipID.event", "Tooltip ID event", function()
        if event == "PLAYER_LOGOUT" then
            Controller:RestoreNativeAuraIDs()
        elseif event == "MODIFIER_STATE_CHANGED" and Controller.active and (key == "LSHIFT" or key == "RSHIFT") then
            local held = ShiftHeld()
            if held ~= Controller.shiftDown then
                Controller.shiftDown = held
                Controller:UpdateNativeAuraIDs()
                Controller:RefreshVisibleTooltips()
            end
        end
    end)
end)

local module = {
    id = "tooltipid",
    name = "Tooltip ID",
    description = "Hold Shift to show item, spell, currency, achievement, quest, and NPC IDs in tooltips.",
    defaultEnabled = false,
    showInModules = false,
}

core:RegisterGeneralSetting({
    id = "WHATEVROCD_MODULE_TOOLTIPID",
    label = "Tooltip ID",
    tooltip = "Shows IDs in supported tooltips only while Shift is held. Applies immediately.",
    default = module.defaultEnabled,
    order = 85,
    settingsCategory = "blizzardUI",
    settingsSection = "Tooltips and Messages",
    get = function()
        return core:IsModuleEnabled(module.id)
    end,
    set = function(value)
        core:SetModuleEnabled(module.id, value == true)
    end,
})

function module:OnEnable()
    Controller:SetEnabled(true)
end

function module:OnDisable()
    Controller:SetEnabled(false)
end

core:RegisterModule(module.id, module)
