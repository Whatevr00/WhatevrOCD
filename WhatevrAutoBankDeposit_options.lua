local _, core = ...
local bankDeposit = core.AutoBankDeposit
if not bankDeposit then return end

local settingsRegistered = false

local function addHeader(category, text)
  if SettingsPanel and SettingsPanel.GetLayout and type(CreateSettingsListSectionHeaderInitializer) == "function" then
    SettingsPanel:GetLayout(category):AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
  end
end

local function layoutButtonRow(frame)
  local controls = frame.bankDepositControls
  if not controls then return end
  local width = frame:GetWidth()
  if not width or width <= 0 then return end

  controls.left:ClearAllPoints()
  controls.right:ClearAllPoints()
  controls.hint:ClearAllPoints()
  if controls.right:IsShown() then
    local buttonWidth = math.max(120, (width - 48) / 2)
    controls.left:SetPoint("LEFT", 16, 0)
    controls.left:SetSize(buttonWidth, 30)
    controls.right:SetPoint("RIGHT", -16, 0)
    controls.right:SetSize(buttonWidth, 30)
  else
    controls.left:SetPoint("LEFT", 16, 0)
    controls.left:SetSize(math.min(230, width - 32), 30)
    controls.hint:SetPoint("LEFT", controls.left, "RIGHT", 16, 0)
    controls.hint:SetPoint("RIGHT", -16, 0)
  end
end

local function initializeButtonRow(frame, data)
  if not frame.cbrHandles then frame.cbrHandles = Settings.CreateCallbackHandleContainer() end
  local controls = frame.bankDepositControls
  if not controls then
    controls = {}
    frame.bankDepositControls = controls
    controls.left = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
    controls.right = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
    controls.hint = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    controls.hint:SetJustifyH("LEFT")
    frame:HookScript("OnSizeChanged", layoutButtonRow)
  end

  controls.left:SetText(data.leftText or "")
  controls.left:SetScript("OnClick", data.leftCallback)
  controls.left:SetShown(data.leftText ~= nil)
  controls.right:SetText(data.rightText or "")
  controls.right:SetScript("OnClick", data.rightCallback)
  controls.right:SetShown(data.rightText ~= nil)
  controls.hint:SetText(data.hint or "")
  controls.hint:SetShown(data.hint ~= nil)
  layoutButtonRow(frame)
end

local function addButtonRow(category, data)
  local initializer = Settings.CreateElementInitializer("WhatevrOCD_AutoBankButtonRowTemplate", data)
  function initializer:GetExtent() return 38 end
  function initializer:InitFrame(frame)
    initializeButtonRow(frame, self:GetData())
  end
  SettingsPanel:GetLayout(category):AddInitializer(initializer)
end

function bankDeposit:RegisterSettings()
  if settingsRegistered then return end
  if not Settings
    or not Settings.RegisterVerticalLayoutSubcategory
    or not Settings.RegisterProxySetting
    or not Settings.CreateCheckbox
    or not Settings.CreateElementInitializer
    or not Settings.RegisterAddOnCategory
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return
  end

  local rootCategory = core.GetRootCategory and core:GetRootCategory()
  if not rootCategory then return end

  settingsRegistered = true
  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Warbank Manager")
  addHeader(category, "General")
  addButtonRow(category, {
    leftText = "Manage Bank Items",
    leftCallback = function() bankDeposit:ShowManager() end,
    hint = "You can also open the item manager with /what warbank.",
  })

  local personalSetting = Settings.RegisterProxySetting(
    category,
    "WHATEVROCD_BANK_DEPOSITS_PERSONAL_ENABLED",
    Settings.VarType.Boolean,
    "Auto-deposit Personal Bank Items",
    Settings.Default.True,
    function() return bankDeposit:IsDestinationEnabled("personal") end,
    function(value) bankDeposit:SetDestinationEnabled("personal", value) end
  )
  Settings.CreateCheckbox(category, personalSetting, "Automatically deposits configured personal-bank items when the bank opens.")

  local warbandSetting = Settings.RegisterProxySetting(
    category,
    "WHATEVROCD_BANK_DEPOSITS_WARBAND_ENABLED",
    Settings.VarType.Boolean,
    "Auto-deposit Warband Bank Items",
    Settings.Default.True,
    function() return bankDeposit:IsDestinationEnabled("warband") end,
    function(value) bankDeposit:SetDestinationEnabled("warband", value) end
  )
  Settings.CreateCheckbox(category, warbandSetting, "Automatically deposits configured warband-bank items when the bank opens.")

  addHeader(category, "Manage Lists")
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
end
