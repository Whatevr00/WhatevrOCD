local _, core = ...

local FavoriteContacts = core.FavoriteContacts
if not FavoriteContacts then return end

local Options = {}
FavoriteContacts.Options = Options
local registered = false

local function InitializeManagerRow(frame)
  if not frame.cbrHandles then frame.cbrHandles = Settings.CreateCallbackHandleContainer() end
  if not frame.ManageButton then
    frame.ManageButton = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
    frame.ManageButton:SetSize(210, 30)
    frame.ManageButton:SetPoint("LEFT", 16, 0)
    frame.Hint = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    frame.Hint:SetPoint("LEFT", frame.ManageButton, "RIGHT", 16, 0)
    frame.Hint:SetPoint("RIGHT", -16, 0)
    frame.Hint:SetJustifyH("LEFT")
  end
  frame.ManageButton:SetText("Manage Favorite Contacts")
  frame.ManageButton:SetScript("OnClick", function() FavoriteContacts.UI:OpenManager() end)
  frame.Hint:SetText("Account characters appear after you log into them once.")
end

function Options:RegisterSettings()
  if registered then return end
  if not Settings or not Settings.RegisterVerticalLayoutSubcategory or not Settings.CreateElementInitializer
    or not Settings.RegisterAddOnCategory or not SettingsPanel or not SettingsPanel.GetLayout then return end
  local root = core.GetRootCategory and core:GetRootCategory()
  if not root then return end
  registered = true
  local category = Settings.RegisterVerticalLayoutSubcategory(root, "Favorite Contacts")
  core.SettingsHelpers:AddHeader(category, "Contacts")
  core:AddSettingsSummary(category,
    "Favorite contacts are shared across the account. Logged-in characters are recorded as Name-Realm with their current specialization icon; manual contacts remain available for everyone else.")
  local initializer = Settings.CreateElementInitializer("WhatevrOCD_FavoriteContactsManagerRowTemplate", {})
  function initializer:GetExtent() return 42 end
  function initializer:InitFrame(frame) InitializeManagerRow(frame) end
  SettingsPanel:GetLayout(category):AddInitializer(initializer)
  Settings.RegisterAddOnCategory(category)
  FavoriteContacts.settingsCategory = category
  core:RegisterSlashSubcommand("contacts", function()
    if Settings.OpenToCategory then Settings.OpenToCategory(category:GetID()) end
    FavoriteContacts.UI:OpenManager()
  end)
end
