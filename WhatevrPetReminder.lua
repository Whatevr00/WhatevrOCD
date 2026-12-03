-- Evaluate pet requirements and manage the reminder frame, events, and settings.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrPetReminder_model.lua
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

-- Evaluate whether the player's class, specialization, and current pet need a reminder.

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
-- END FEATURE: WhatevrPetReminder_model.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrPetReminder_ui.lua
local _, core = ...
local reminder = core.PetReminder
if not reminder then return end

local frame
local icon
local text
local renderedKey
local renderedIcon
local renderedText
local renderedColor

local function colorKey(color)
  return color and table.concat(color, ":") or "class"
end

local function createFrame()
  if frame then return frame end
  local candidate = CreateFrame("Frame", "WhatevrOCDPetReminderFrame", UIParent)
  candidate:SetSize(45, 145)
  candidate:SetPoint("CENTER", UIParent, "CENTER", 0, 300)
  candidate:Hide()

  local newIcon = candidate:CreateTexture(nil, "OVERLAY")
  newIcon:SetSize(54, 54)
  newIcon:SetPoint("CENTER", 0, 20)

  local newText = candidate:CreateFontString(nil, "OVERLAY")
  newText:SetPoint("CENTER", 0, -40)
  newText:SetFont("Fonts\\FRIZQT__.TTF", 32, "OUTLINE")
  newText:SetShadowOffset(1, -1)
  newText:SetShadowColor(0, 0, 0, 1)
  frame,icon,text=candidate,newIcon,newText
  return frame
end

local function setClassColor()
  local color = C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(reminder.playerClass)
  if color then text:SetTextColor(color.r, color.g, color.b) else text:SetTextColor(1, 0, 0) end
end

function reminder:RenderState(state)
  local display = createFrame()
  if not state or state.key == "hidden" then
    if display:IsShown() then display:Hide() end
    renderedKey = "hidden"
    renderedIcon, renderedText, renderedColor = nil, nil, nil
    return
  end

  local nextColor = colorKey(state.color)
  local changed = renderedKey ~= state.key
    or renderedIcon ~= state.icon
    or renderedText ~= state.text
    or renderedColor ~= nextColor
  if changed then
    icon:SetTexture(state.icon)
    text:SetText(state.text)
    if state.color then text:SetTextColor(state.color[1], state.color[2], state.color[3]) else setClassColor() end
    renderedKey = state.key
    renderedIcon = state.icon
    renderedText = state.text
    renderedColor = nextColor
  end
  if not display:IsShown() then display:Show() end
end

function reminder:HideReminder()
  if frame and frame:IsShown() then frame:Hide() end
end

function reminder:InitializeUI()
  createFrame()
end

-- Register reminder options alongside the alert UI.
do
  local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })

  local settingsRegistered = false

  function reminder:RegisterSettings()
    if settingsRegistered then return true end
    if not core.SettingsHelpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox", "RegisterAddOnCategory"
    ) then
      return false
    end
    local rootCategory = core.GetRootCategory and core:GetRootCategory()
    if not rootCategory then return false end
    local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Pet Reminder")

    local function addCheckbox(id, key, label, tooltip)
      core.SettingsHelpers:AddCheckbox(
        category, id, label, false,
        function() return reminder:GetSetting(key) == true end,
        function(value)
          reminder:SetSetting(key, value == true)
          if type(reminder.ScheduleEvaluation) == "function" then reminder:ScheduleEvaluation() end
        end,
        tooltip
      )
    end

    addCheckbox(
      "WHATEVROCD_PET_REMINDER_ONLY_IN_INSTANCES",
      "onlyInInstance",
      "Only Show Reminder In Instances",
      "Show pet reminders only while inside an instance."
    )
    addCheckbox(
      "WHATEVROCD_PET_REMINDER_HIDE_WHEN_RESTED",
      "hideWhenRested",
      "Hide Reminder When Resting",
      "Hide pet reminders while your character is resting."
    )
    Settings.RegisterAddOnCategory(category)
    settingsRegistered = true
    return true
  end
end
-- END FEATURE: WhatevrPetReminder_ui.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrPetReminder.lua
local _, core = ...
local reminder = core.PetReminder
if not reminder then return end

local eventFrame = CreateFrame("Frame")
local runtimePhase = "disabled"
local playerReady = false

local WATCHER_EVENTS = {
  "PLAYER_ENTERING_WORLD",
  "PLAYER_SPECIALIZATION_CHANGED",
}

local ACTIVE_EVENTS = {
  "UNIT_PET",
  "UNIT_HEALTH",
  "SPELLS_CHANGED",
  "TRAIT_CONFIG_UPDATED",
  "PET_BAR_UPDATE",
  "PET_INFO_UPDATE",
  "PLAYER_MOUNT_DISPLAY_CHANGED",
  "UNIT_ENTERED_VEHICLE",
  "UNIT_EXITED_VEHICLE",
  "PLAYER_FLAGS_CHANGED",
  "PLAYER_UPDATE_RESTING",
  "PLAYER_ALIVE",
  "PLAYER_UNGHOST",
  "ZONE_CHANGED_NEW_AREA",
}

local function cancelGrace()
  reminder.graceActive = false
  core:CancelDeferred("petReminder.grace")
end

local function cancelEvaluation()
  core:CancelDeferred("petReminder.evaluation")
end

function reminder:ScheduleEvaluation()
  if runtimePhase ~= "active" or not playerReady then return end
  core:Defer("petReminder.evaluation", 0, function()
    if runtimePhase == "active" then
      core:RunProtected("petReminder.evaluation", "Pet Reminder evaluation", function()
        reminder:RenderState(reminder:EvaluateState())
      end)
    end
  end, "petReminder")
end

local function beginDismountGrace()
  cancelGrace()
  cancelEvaluation()
  reminder.graceActive = true
  reminder:HideReminder()
  core:Defer("petReminder.grace", 5, function()
    reminder.graceActive = false
    reminder:ScheduleEvaluation()
  end, "petReminder")
end

local function endGraceEarlyIfPetReturned()
  if reminder.graceActive and reminder:HasUsablePet() then
    cancelGrace()
    reminder:ScheduleEvaluation()
    return true
  end
  return false
end

local function activateRuntime()
  if runtimePhase == "active" then
    reminder:ScheduleEvaluation()
    return
  end
  runtimePhase = "active"
  for _, event in ipairs(ACTIVE_EVENTS) do
    if event == "UNIT_HEALTH" then
      eventFrame:RegisterUnitEvent(event, "player", "pet")
    elseif event == "UNIT_PET" or event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" then
      eventFrame:RegisterUnitEvent(event, "player")
    else
      eventFrame:RegisterEvent(event)
    end
  end
  reminder:ScheduleEvaluation()
end

local function deactivateRuntime(nextPhase)
  if runtimePhase == "active" then
    for _, event in ipairs(ACTIVE_EVENTS) do eventFrame:UnregisterEvent(event) end
  end
  runtimePhase = nextPhase
  cancelGrace()
  cancelEvaluation()
  reminder:HideReminder()
end

local function refreshRuntime()
  if reminder:IsSupportedSpecialization() then activateRuntime() else deactivateRuntime("watching") end
end

local function onEventUnsafe(_, event, arg1)
  if event == "PLAYER_ENTERING_WORLD" then
    playerReady = true
    cancelGrace()
    reminder:InvalidateSpellModel()
    refreshRuntime()
    return
  elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
    if arg1 and arg1 ~= "player" then return end
    cancelGrace()
    reminder:InvalidateSpellModel()
    refreshRuntime()
    return
  end
  if runtimePhase ~= "active" then return end

  if event == "UNIT_PET" then
    if arg1 ~= "player" then return end
    if not endGraceEarlyIfPetReturned() and not reminder.graceActive then reminder:ScheduleEvaluation() end
  elseif event == "UNIT_HEALTH" then
    if arg1 ~= "player" and arg1 ~= "pet" then return end
    if arg1 == "player" and UnitIsDeadOrGhost("player") then
      cancelEvaluation()
      reminder:HideReminder()
    else
      reminder:ScheduleEvaluation()
    end
  elseif event == "SPELLS_CHANGED" or event == "TRAIT_CONFIG_UPDATED" then
    reminder:InvalidateSpellModel()
    reminder:ScheduleEvaluation()
  elseif event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
    if IsMounted() then
      cancelGrace()
      cancelEvaluation()
      reminder:HideReminder()
    else
      beginDismountGrace()
    end
  elseif event == "UNIT_ENTERED_VEHICLE" then
    if arg1 ~= "player" then return end
    cancelGrace()
    cancelEvaluation()
    reminder:HideReminder()
  elseif event == "UNIT_EXITED_VEHICLE" then
    if arg1 == "player" then reminder:ScheduleEvaluation() end
  elseif event == "PLAYER_FLAGS_CHANGED" then
    if arg1 and arg1 ~= "player" then return end
    if UnitOnTaxi("player") then
      cancelEvaluation()
      reminder:HideReminder()
    else
      reminder:ScheduleEvaluation()
    end
  else
    reminder:ScheduleEvaluation()
  end
end

local function onEvent(frame, event, arg1)
  core:RunProtected("petReminder.event." .. tostring(event),
    "Pet Reminder event '" .. tostring(event) .. "'", function()
      onEventUnsafe(frame, event, arg1)
    end)
end

local function enableModuleRuntime()
  if runtimePhase ~= "disabled" then return end
  runtimePhase = "watching"
  reminder.enabled = true
  playerReady = IsLoggedIn and IsLoggedIn() == true or false
  eventFrame:SetScript("OnEvent", onEvent)
  for _, event in ipairs(WATCHER_EVENTS) do eventFrame:RegisterEvent(event) end
  refreshRuntime()
end

local function disableModuleRuntime()
  if runtimePhase == "disabled" then return end
  reminder.enabled = false
  playerReady = false
  deactivateRuntime("disabled")
  eventFrame:UnregisterAllEvents()
  eventFrame:SetScript("OnEvent", nil)
end

local module = {
  id = "petReminder",
  name = "Pet Reminder",
  description = "Warns when your class pet is missing, dead, passive, or incorrect for your specialization.",
  defaultEnabled = true,
}

function module:OnEnable()
  reminder:InitializeStore()
  reminder:InitializeUI()
  core:TryOptionalRegistration("settings.petReminder", function() return reminder:RegisterSettings() end, 20)
  enableModuleRuntime()
end

function module:OnDisable()
  disableModuleRuntime()
end

core:RegisterModule(module.id, module)
-- END FEATURE: WhatevrPetReminder.lua
  end
  InitializeFeature(...)
end
