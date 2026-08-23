local _, core = ...
local reminder = core.PetReminder
if not reminder then return end

local SPEC_UNHOLY = 252
local SPEC_BEAST_MASTERY = 253
local SPEC_MARKSMANSHIP = 254
local SPEC_SURVIVAL = 255
local SPEC_DEMONOLOGY = 266

local CALL_PET_SPELL_ID = 883
local MARKSMANSHIP_PET_TALENT_ID = 1223323
local SUMMON_FELGUARD_SPELL_ID = 30146
local GRIMOIRE_OF_SACRIFICE_SPELL_ID = 108503
local GRIMOIRE_OF_SACRIFICE_AURA_ID = 196099
local FELGUARD_CREATURE_ID = 17252

local PET_PASSIVE_ICON = 132276
local PET_INFO = {
  HUNTER = { icon = 136095, missingText = "Hunter Pet Missing!" },
  WARLOCK = { icon = 236292, missingText = "Warlock Pet Missing!" },
  DEATHKNIGHT = { icon = 1100170, missingText = "Unholy Ghoul Missing!" },
}
local FELGUARD_ABILITY_IDS = {
  [89751] = true,
  [30213] = true,
  [89766] = true,
  [30146] = true,
  [30151] = true,
}

local spellKnownCache = {}
local grimoireKnown

local function currentSpecID()
  local specIndex = GetSpecialization and GetSpecialization()
  return specIndex and select(1, GetSpecializationInfo(specIndex)) or nil
end

local function isSpellKnown(spellID)
  if spellKnownCache[spellID] ~= nil then return spellKnownCache[spellID] end
  local known = false
  if C_SpellBook and C_SpellBook.IsSpellKnown then
    known = C_SpellBook.IsSpellKnown(spellID) == true
  end
  if not known and type(IsPlayerSpell) == "function" then known = IsPlayerSpell(spellID) == true end
  spellKnownCache[spellID] = known
  return known
end

local function hasReadableAura(spellID)
  if not C_UnitAuras or type(C_UnitAuras.GetPlayerAuraBySpellID) ~= "function" then return false end
  local succeeded, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
  return succeeded and aura ~= nil
end

local function hasGrimoireOfSacrifice()
  if grimoireKnown ~= nil then return grimoireKnown end
  grimoireKnown = isSpellKnown(GRIMOIRE_OF_SACRIFICE_SPELL_ID)
    or hasReadableAura(GRIMOIRE_OF_SACRIFICE_AURA_ID)
  return grimoireKnown
end

local function isPlainString(value)
  if type(value) ~= "string" then return nil end
  if type(issecretvalue) == "function" and issecretvalue(value) then return nil end
  return value
end

local function getPetActionSpell(slot)
  local succeeded, _, _, _, _, _, _, spellID = pcall(GetPetActionInfo, slot)
  if not succeeded or type(spellID) ~= "number" then return nil end
  if type(issecretvalue) == "function" and issecretvalue(spellID) then return nil end
  return spellID
end

local function isPetPassive()
  if not UnitExists("pet") or not PetHasActionBar() then return false end
  for slot = 1, (NUM_PET_ACTION_SLOTS or 10) do
    local succeeded, name, _, isToken, isActive = pcall(GetPetActionInfo, slot)
    if succeeded and isToken and isPlainString(name) == "PET_MODE_PASSIVE" and isActive then return true end
  end
  return false
end

local function getPetCreatureID()
  if type(UnitCreatureID) ~= "function" then return nil end
  local succeeded, creatureID = pcall(UnitCreatureID, "pet")
  if not succeeded or type(creatureID) ~= "number" then return nil end
  if type(issecretvalue) == "function" and issecretvalue(creatureID) then return nil end
  return creatureID
end

local function stringContains(value, needle)
  value = isPlainString(value)
  return value and value:lower():find(needle, 1, true) ~= nil or false
end

local function isPetFelguard()
  if not UnitExists("pet") then return false end
  for slot = 1, (NUM_PET_ACTION_SLOTS or 10) do
    local spellID = getPetActionSpell(slot)
    if spellID and FELGUARD_ABILITY_IDS[spellID] then return true end
  end
  if getPetCreatureID() == FELGUARD_CREATURE_ID then return true end
  local family = UnitCreatureFamily and UnitCreatureFamily("pet") or nil
  local name = UnitName and UnitName("pet") or nil
  return stringContains(family, "felguard")
    or stringContains(name, "felguard")
    or stringContains(family, "izikthun")
    or stringContains(name, "izikthun")
end

local function isInNeighborhood()
  if not C_Housing then return false end
  local inHouse = C_Housing.IsInsideHouseOrPlot and C_Housing.IsInsideHouseOrPlot()
  local onMap = C_Housing.IsOnNeighborhoodMap and C_Housing.IsOnNeighborhoodMap()
  return inHouse == true or onMap == true
end

local function isSuppressed()
  if reminder.graceActive then return true end
  if UnitIsDeadOrGhost("player") then return true end
  if IsMounted() or UnitOnTaxi("player") or UnitHasVehicleUI("player") then return true end
  if type(UnitInVehicle) == "function" and UnitInVehicle("player") then return true end
  if isInNeighborhood() then return true end
  if reminder:GetSetting("hideWhenRested") and IsResting() then return true end
  if reminder:GetSetting("onlyInInstance") and not IsInInstance() then return true end
  return false
end

local function isPetExpected(specID)
  local class = reminder.playerClass
  if class == "DEATHKNIGHT" then return specID == SPEC_UNHOLY end
  if class == "WARLOCK" then return not hasGrimoireOfSacrifice() end
  if class ~= "HUNTER" or not isSpellKnown(CALL_PET_SPELL_ID) then return false end
  if specID == SPEC_MARKSMANSHIP then return isSpellKnown(MARKSMANSHIP_PET_TALENT_ID) end
  return specID == SPEC_BEAST_MASTERY or specID == SPEC_SURVIVAL or specID == nil
end

local function passiveText()
  local family = UnitCreatureFamily and isPlainString(UnitCreatureFamily("pet")) or nil
  return family and (family .. " pet is set to PASSIVE!") or "Pet is set to PASSIVE!"
end

function reminder:IsSupportedSpecialization()
  return self.playerClass ~= "DEATHKNIGHT" or currentSpecID() == SPEC_UNHOLY
end

function reminder:HasUsablePet()
  return UnitExists("pet") and not UnitIsDeadOrGhost("pet")
end

function reminder:InvalidateSpellModel()
  wipe(spellKnownCache)
  grimoireKnown = nil
end

function reminder:EvaluateState()
  if isSuppressed() then return { key = "hidden" } end
  local info = PET_INFO[self.playerClass]
  if not info then return { key = "hidden" } end
  local specID = currentSpecID()

  local petExists = UnitExists("pet")
  if petExists and UnitIsDeadOrGhost("pet") then
    return { key = "dead", icon = info.icon, text = "Pet is dead!" }
  end

  if self.playerClass == "WARLOCK" and hasGrimoireOfSacrifice() then
    if petExists then
      return {
        key = "sacrifice-pet",
        icon = info.icon,
        text = "GRIMOIRE: SACRIFICE YOUR PET!",
        color = { 0.8, 0.2, 1 },
      }
    end
    return { key = "hidden" }
  end

  if petExists and isPetPassive() then
    return { key = "passive", icon = PET_PASSIVE_ICON, text = passiveText() }
  end

  if self.playerClass == "WARLOCK"
    and specID == SPEC_DEMONOLOGY
    and isSpellKnown(SUMMON_FELGUARD_SPELL_ID)
    and petExists
    and not isPetFelguard() then
    return { key = "wrong-felguard", icon = info.icon, text = "WRONG PET: SUMMON FELGUARD!" }
  end

  if not petExists and isPetExpected(specID) then
    return { key = "missing", icon = info.icon, text = info.missingText }
  end
  return { key = "hidden" }
end
