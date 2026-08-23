-- WhatevrRightClickModifier.lua

local _, core = ...

local MODE_ALWAYS = "always"
local MODE_DEBOUNCED = "debounced"
local MODE_NEVER = "never"
local VALID_MODES = { [MODE_ALWAYS]=true, [MODE_DEBOUNCED]=true, [MODE_NEVER]=true }
local DB_SCHEMA = 1
local DB_KEYS = { schema=true, enabled=true, inCombat=true, outOfCombat=true, debounceSeconds=true }
local db

local function EnsureDatabase()
  WhatevrOCDDB = WhatevrOCDDB or {}
  if type(WhatevrOCDDB.rightClickModifier) ~= "table"
    or WhatevrOCDDB.rightClickModifier.schema ~= DB_SCHEMA then
    WhatevrOCDDB.rightClickModifier = {
      schema = DB_SCHEMA,
      enabled = true,
      inCombat = MODE_DEBOUNCED,
      outOfCombat = MODE_NEVER,
      debounceSeconds = 0.2,
    }
  end
  db = WhatevrOCDDB.rightClickModifier
  if type(db.enabled) ~= "boolean" then db.enabled = true end
  db.inCombat = VALID_MODES[db.inCombat] and db.inCombat or MODE_DEBOUNCED
  db.outOfCombat = VALID_MODES[db.outOfCombat] and db.outOfCombat or MODE_NEVER
  db.debounceSeconds = math.max(0, math.min(2, tonumber(db.debounceSeconds) or 0.2))
  core:PruneDatabaseTable(db, DB_KEYS)
end
local function GetDatabase() if not db then EnsureDatabase() end; return db end

local lastStopTime = 0
local function ShouldStopMouselook(mode, currentTime)
  if mode == MODE_ALWAYS then return true end
  if mode == MODE_DEBOUNCED then
    return currentTime - lastStopTime > db.debounceSeconds
  end
  return false
end

local function HandleWorldMouseUp(_, button)
  if button ~= "RightButton" or not db.enabled or not IsMouselooking() then return end
  local mode = UnitAffectingCombat("player") and db.inCombat or db.outOfCombat
  local currentTime = GetTime()
  if ShouldStopMouselook(mode, currentTime) then
    lastStopTime = currentTime
    MouselookStop()
  end
end

core:RegisterGeneralSetting({
  id = "WHATEVROCD_FEATURE_RIGHTCLICKMODIFIER",
  label = "Right Click Modifier",
  tooltip = "Adjusts right-click mouselook behavior.",
  default = true,
  order = 60,
  settingsCategory = "blizzardUI",
  settingsSection = "Mouse and Camera",
  get = function() return GetDatabase().enabled end,
  set = function(value) GetDatabase().enabled = value == true end,
})

local module = { id="rightClickModifier", name="Right Click Modifier", defaultEnabled=true, showInModules=false }
function module:OnEnable()
  EnsureDatabase()
  WorldFrame:HookScript("OnMouseUp", HandleWorldMouseUp)
end
core:RegisterModule(module.id, module)
