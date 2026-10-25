local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel
local reminder = core.PetReminder
if not reminder then return end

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
    "Hide Reminder when resting",
    "Hide pet reminders while your character is resting."
  )
  Settings.RegisterAddOnCategory(category)
  settingsRegistered = true
  return true
end
