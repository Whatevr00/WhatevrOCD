local _, core = ...
core:RegisterDatabaseRootKey("account", "petReminderState")

local _, playerClass = UnitClass("player")
local supported = playerClass == "HUNTER" or playerClass == "WARLOCK" or playerClass == "DEATHKNIGHT"
if not supported then return end

local reminder = core.PetReminder or { playerClass = playerClass }
core.PetReminder = reminder

local db

local function newDB()
  return {
    onlyInInstance = false,
    hideWhenRested = false,
  }
end

function reminder:InitializeStore()
  if db then return end
  WhatevrOCDDB = WhatevrOCDDB or {}
  if type(WhatevrOCDDB.petReminderState) ~= "table" then
    WhatevrOCDDB.petReminderState = newDB()
  end
  db = WhatevrOCDDB.petReminderState
  local defaults = newDB()
  for key, defaultValue in pairs(defaults) do
    if type(db[key]) ~= "boolean" then db[key] = defaultValue end
  end
  for key in pairs(db) do
    if defaults[key] == nil then db[key] = nil end
  end
end

function reminder:GetSetting(key)
  self:InitializeStore()
  return db[key]
end

function reminder:SetSetting(key, value)
  self:InitializeStore()
  if key ~= "onlyInInstance" and key ~= "hideWhenRested" then return false end
  db[key] = value == true
  return true
end
