local _, core = ...

local SCHEMA_VERSION = 1
local AURA_ID_CVAR = "tooltipShowAuraSpellIDs"
local IsSecretValue = issecretvalue or function()
    return false
end

local LABEL_COLOR = { r = 0.60, g = 0.80, b = 1.00 }
local VALUE_COLOR = { r = 1.00, g = 0.82, b = 0.00 }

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
    if type(db) ~= "table" or db.schemaVersion ~= SCHEMA_VERSION then
        db = { schemaVersion = SCHEMA_VERSION }
        WhatevrOCDDB.tooltipID = db
    end
    core:PruneDatabaseTable(db, {
        schemaVersion = true,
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
        local id = SafeNumber(tooltipData[field])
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

    local guid = tooltipData.guid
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
    local state = tooltip and tooltip.__WhatevrTooltipIDState
    if state then
        state.dataInstanceID = nil
        state.tooltipType = nil
        state.id = nil
    end
end

local function GetProcessedState(tooltip)
    local state = tooltip.__WhatevrTooltipIDState
    if state then
        return state
    end

    state = {}
    tooltip.__WhatevrTooltipIDState = state

    if type(tooltip.HookScript) == "function" then
        if type(tooltip.HasScript) ~= "function" or tooltip:HasScript("OnTooltipCleared") then
            tooltip:HookScript("OnTooltipCleared", ClearProcessedState)
        end
        if type(tooltip.HasScript) ~= "function" or tooltip:HasScript("OnHide") then
            tooltip:HookScript("OnHide", ClearProcessedState)
        end
    end
    return state
end

local Controller = {
    active = false,
    hooksInstalled = false,
    nativeAuraAvailable = false,
}

function Controller:EnableNativeAuraIDs()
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
    if not enabled then
        WriteNativeAuraIDSetting(true)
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
    if type(tooltip.IsForbidden) == "function" and tooltip:IsForbidden() then
        return
    end
    if definition.aura and self.nativeAuraAvailable then
        return
    end

    local id = GetDefinitionID(tooltipData, definition)
    if not id or type(tooltip.AddDoubleLine) ~= "function" then
        return
    end

    local dataInstanceID = SafeNumber(tooltipData.dataInstanceID)
    local state = GetProcessedState(tooltip)
    if state.dataInstanceID == dataInstanceID and state.tooltipType == tooltipType and state.id == id then
        return
    end

    state.dataInstanceID = dataInstanceID
    state.tooltipType = tooltipType
    state.id = id

    tooltip:AddDoubleLine(
        definition.label .. ":",
        tostring(id),
        LABEL_COLOR.r,
        LABEL_COLOR.g,
        LABEL_COLOR.b,
        VALUE_COLOR.r,
        VALUE_COLOR.g,
        VALUE_COLOR.b
    )
    if type(tooltip.Show) == "function" then
        tooltip:Show()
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

    for _, definition in ipairs(TYPE_DEFINITIONS) do
        local tooltipType = Enum.TooltipDataType[definition.enumName]
        if tooltipType ~= nil then
            local callbackDefinition = definition
            local callbackType = tooltipType
            TooltipDataProcessor.AddTooltipPostCall(callbackType, function(tooltip, tooltipData)
                Controller:AddID(tooltip, tooltipData, callbackDefinition, callbackType)
            end)
        end
    end

    self.hooksInstalled = true
    return true
end

function Controller:SetEnabled(enabled)
    enabled = enabled == true
    if enabled then
        self:InstallHooks()
        self.active = true
        self:EnableNativeAuraIDs()
        return
    end

    self.active = false
    self:RestoreNativeAuraIDs()
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGOUT")
eventFrame:SetScript("OnEvent", function()
    Controller:RestoreNativeAuraIDs()
end)

local module = {
    id = "tooltipid",
    name = "Tooltip ID",
    description = "Show item, spell, currency, achievement, quest, and NPC IDs in tooltips.",
    defaultEnabled = false,
    showInModules = false,
}

core:RegisterGeneralSetting({
    id = "WHATEVROCD_MODULE_TOOLTIPID",
    label = "Tooltip ID",
    tooltip = "Adds IDs to supported tooltips. Applies immediately.",
    default = module.defaultEnabled,
    order = 85,
    settingsCategory = "blizzardUI",
    settingsSection = "Tooltips and Messages",
    get = function()
        return core:IsModuleEnabled(module.id)
    end,
    set = function(value)
        local enabled = value == true
        core:SetModuleEnabled(module.id, enabled)
        Controller:SetEnabled(enabled)
    end,
})

function module:OnEnable()
    Controller:SetEnabled(true)
end

function module:OnDisable()
    Controller:SetEnabled(false)
end

core:RegisterModule(module.id, module)
