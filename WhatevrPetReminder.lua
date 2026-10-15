local _, core = ...
local reminder = core.PetReminder
if not reminder then return end

local eventFrame = CreateFrame("Frame")
local moduleEnabled = false
local runtimeActive = false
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
  if not moduleEnabled or not runtimeActive or not playerReady then return end
  core:Defer("petReminder.evaluation", 0, function()
    if moduleEnabled and runtimeActive then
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
  if runtimeActive then
    reminder:ScheduleEvaluation()
    return
  end
  runtimeActive = true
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

local function deactivateRuntime()
  if runtimeActive then
    for _, event in ipairs(ACTIVE_EVENTS) do eventFrame:UnregisterEvent(event) end
  end
  runtimeActive = false
  cancelGrace()
  cancelEvaluation()
  reminder:HideReminder()
end

local function refreshRuntime()
  if reminder:IsSupportedSpecialization() then activateRuntime() else deactivateRuntime() end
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
  if not runtimeActive then return end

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
  if moduleEnabled then return end
  moduleEnabled = true
  reminder.enabled = true
  playerReady = IsLoggedIn and IsLoggedIn() == true or false
  eventFrame:SetScript("OnEvent", onEvent)
  for _, event in ipairs(WATCHER_EVENTS) do eventFrame:RegisterEvent(event) end
  refreshRuntime()
end

local function disableModuleRuntime()
  if not moduleEnabled then return end
  moduleEnabled = false
  reminder.enabled = false
  playerReady = false
  deactivateRuntime()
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
