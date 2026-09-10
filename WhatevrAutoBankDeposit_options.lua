local _, core = ...
local bankDeposit = core.AutoBankDeposit
if not bankDeposit then return end

local settingsRegistered = false

local function addButtonRow(category, data)
  core.SettingsHelpers:AddButtonRow(category, data)
end

function bankDeposit:RegisterSettings()
  if settingsRegistered then return true end
  if not core.SettingsHelpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox",
      "CreateElementInitializer", "RegisterAddOnCategory"
    )
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return false
  end

  local parentCategory = core.InventoryManager and core.InventoryManager:GetSettingsCategory()
  if not parentCategory then return false end

  local category = Settings.RegisterVerticalLayoutSubcategory(parentCategory, "Deposits")
  core.SettingsHelpers:AddHeader(category, "General")
  core.SettingsHelpers:AddCheckbox(
    category, "WHATEVROCD_BANK_DEPOSITS_PERSONAL_ENABLED", "Auto-deposit Personal Bank Items", true,
    function() return bankDeposit:IsDestinationEnabled("personal") end,
    function(value) bankDeposit:SetDestinationEnabled("personal", value) end,
    "Automatically deposits configured personal-bank items when the bank opens."
  )

  core.SettingsHelpers:AddCheckbox(
    category, "WHATEVROCD_BANK_DEPOSITS_WARBAND_ENABLED", "Auto-deposit Warband Bank Items", true,
    function() return bankDeposit:IsDestinationEnabled("warband") end,
    function(value) bankDeposit:SetDestinationEnabled("warband", value) end,
    "Automatically deposits configured warband-bank items when the bank opens."
  )

  core.SettingsHelpers:AddHeader(category, "Manage Lists")
  addButtonRow(category, {
    leftText = "Export Warband List",
    leftCallback = function() bankDeposit:ShowExport("warband") end,
    rightText = "Import Warband List",
    rightCallback = function() bankDeposit:ShowImport("warband") end,
  })
  addButtonRow(category, {
    leftText = "Export Personal List",
    leftCallback = function() bankDeposit:ShowExport("personal") end,
    rightText = "Import Personal List",
    rightCallback = function() bankDeposit:ShowImport("personal") end,
  })
  Settings.RegisterAddOnCategory(category)
  settingsRegistered = true
  return true
end
