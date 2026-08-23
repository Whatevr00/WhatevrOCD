local _, core = ...
local reminder = core.PetReminder
if not reminder then return end

local settingsRegistered = false

function reminder:RegisterSettings()
  if settingsRegistered then return end
  if not Settings
    or not Settings.RegisterVerticalLayoutSubcategory
    or not Settings.RegisterProxySetting
    or not Settings.CreateCheckbox
    or not Settings.RegisterAddOnCategory then
    return
  end
  local rootCategory = core.GetRootCategory and core:GetRootCategory()
  if not rootCategory then return end
  settingsRegistered = true
  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Pet Reminder")

  local function addCheckbox(id, key, label, tooltip)
    local setting = Settings.RegisterProxySetting(
      category,
      id,
      Settings.VarType.Boolean,
      label,
      Settings.Default.False,
      function() return reminder:GetSetting(key) == true end,
      function(value)
        reminder:SetSetting(key, value == true)
        if type(reminder.ScheduleEvaluation) == "function" then reminder:ScheduleEvaluation() end
      end
    )
    Settings.CreateCheckbox(category, setting, tooltip)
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
end
