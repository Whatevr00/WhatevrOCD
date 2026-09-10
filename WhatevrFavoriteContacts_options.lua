local _, core = ...

local FavoriteContacts = core.FavoriteContacts
if not FavoriteContacts then return end

local Options = {}
FavoriteContacts.Options = Options
local registered = false

function Options:RegisterSettings()
  if registered then return true end
  if not core.SettingsHelpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "CreateElementInitializer", "RegisterAddOnCategory"
    ) or not SettingsPanel or not SettingsPanel.GetLayout then return false end
  local root = core.GetRootCategory and core:GetRootCategory()
  if not root then return false end
  local category = Settings.RegisterVerticalLayoutSubcategory(root, "Favorite Contacts")
  core.SettingsHelpers:AddHeader(category, "Contacts")
  core:AddSettingsSummary(category,
    "Favorite contacts are shared across the account. Logged-in characters are recorded as Name-Realm with their current specialization icon; manual contacts remain available for everyone else.")
  core.SettingsHelpers:AddButtonRow(category, {
    leftText="Manage Favorite Contacts",
    leftCallback=function() FavoriteContacts.UI:OpenManager() end,
    hint="Account characters appear after you log into them once.",
  }, 42)
  Settings.RegisterAddOnCategory(category)
  FavoriteContacts.settingsCategory = category
  registered = true
  return true
end
