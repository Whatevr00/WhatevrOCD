local _, core = ...
local junk = core.AutoJunkLoot
if not junk then return end

local settingsRegistered = false

local function addHeader(category, text)
  if SettingsPanel and SettingsPanel.GetLayout and type(CreateSettingsListSectionHeaderInitializer) == "function" then
    SettingsPanel:GetLayout(category):AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
  end
end

local function layoutButtonRow(frame)
  local controls = frame.autoJunkControls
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
  if frame.autoJunkNumberControls then
    frame.autoJunkNumberControls.label:Hide()
    frame.autoJunkNumberControls.edit:Hide()
  end
  local controls = frame.autoJunkControls
  if not controls then
    controls = {}
    frame.autoJunkControls = controls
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
  local initializer = Settings.CreateElementInitializer("WhatevrOCD_AutoJunkButtonRowTemplate", data)
  function initializer:GetExtent() return 38 end
  function initializer:InitFrame(frame) initializeButtonRow(frame, self:GetData()) end
  SettingsPanel:GetLayout(category):AddInitializer(initializer)
end

local function initializeNumberRow(frame, data)
  if not frame.cbrHandles then frame.cbrHandles = Settings.CreateCallbackHandleContainer() end
  if frame.autoJunkControls then
    frame.autoJunkControls.left:Hide()
    frame.autoJunkControls.right:Hide()
    frame.autoJunkControls.hint:Hide()
  end
  local controls = frame.autoJunkNumberControls
  if not controls then
    controls = {}
    frame.autoJunkNumberControls = controls
    controls.label = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    controls.label:SetPoint("LEFT", 16, 0)
    controls.edit = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    controls.edit:SetSize(92, 26)
    controls.edit:SetPoint("RIGHT", -22, 0)
    controls.edit:SetAutoFocus(false)
    controls.edit:SetNumeric(true)
    controls.edit:SetMaxLetters(9)
    controls.edit:SetScript("OnEscapePressed", function(self)
      self:SetText(tostring(junk:GetSetting("itemLevelThreshold")))
      self:ClearFocus()
    end)
    controls.edit:SetScript("OnEnterPressed", function(self)
      local value = math.floor(tonumber(self:GetText()) or 0)
      if value < 1 then value = 1 end
      junk:SetSetting("itemLevelThreshold", value)
      self:SetText(tostring(value))
      self:ClearFocus()
      if junk.Rules then junk.Rules:RefreshAll() end
    end)
  end
  controls.label:Show()
  controls.edit:Show()
  controls.label:SetText(data.label)
  controls.edit:SetText(tostring(junk:GetSetting("itemLevelThreshold")))
end

local function addNumberRow(category, label)
  local initializer = Settings.CreateElementInitializer("WhatevrOCD_AutoJunkNumberRowTemplate", { label = label })
  function initializer:GetExtent() return 38 end
  function initializer:InitFrame(frame) initializeNumberRow(frame, self:GetData()) end
  SettingsPanel:GetLayout(category):AddInitializer(initializer)
end

local function qualityLabel(quality)
  local label = _G["ITEM_QUALITY" .. quality .. "_DESC"] or tostring(quality)
  local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
  return color and color.hex and (color.hex .. label .. "|r") or label
end

function junk:RegisterSettings()
  if settingsRegistered then return end
  if not Settings
    or not Settings.RegisterVerticalLayoutSubcategory
    or not Settings.RegisterProxySetting
    or not Settings.CreateCheckbox
    or not Settings.CreateDropdown
    or not Settings.CreateElementInitializer
    or not Settings.RegisterAddOnCategory
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return
  end
  local rootCategory = core.GetRootCategory and core:GetRootCategory()
  if not rootCategory then return end

  settingsRegistered = true
  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Auto Junk Loot")

  local function settingChanged()
    if junk.Rules then junk.Rules:RefreshAll() end
  end

  local function addCheckbox(id, label, key, defaultValue, tooltip, callback)
    local setting = Settings.RegisterProxySetting(
      category,
      id,
      Settings.VarType.Boolean,
      label,
      defaultValue and Settings.Default.True or Settings.Default.False,
      function() return junk:GetSetting(key) == true end,
      function(value)
        junk:SetSetting(key, value == true)
        settingChanged()
        if callback then callback() end
      end
    )
    Settings.CreateCheckbox(category, setting, tooltip)
  end

  addHeader(category, "General")
  addButtonRow(category, {
    leftText = "Manage Junk Items",
    leftCallback = function() junk:ShowManager("junk") end,
    hint = "You can also open the manager with /what junk.",
  })
  addCheckbox(
    "WHATEVROCD_JUNK_AUTO_SELL", "Auto Sell Marked Junk", "autoSell", true,
    "Automatically sells items selected by these rules when you visit a merchant."
  )
  addCheckbox(
    "WHATEVROCD_JUNK_SUMMARY", "Show Chat Summary", "showSummary", true,
    "Reports confirmed sales and meaningful reasons that matching items were protected."
  )
  addCheckbox(
    "WHATEVROCD_JUNK_ARTIFACT_RELICS", "Include Artifact Relics", "includeArtifactRelics", true,
    "Automatically includes artifact relic gems unless another protection applies."
  )
  addCheckbox(
    "WHATEVROCD_JUNK_GREY_ITEMS", "Include Grey Items", "includeGreyItems", true,
    "Automatically includes poor-quality items unless another protection applies."
  )
  addCheckbox(
    "WHATEVROCD_JUNK_EQUIPMENT_SETS", "Exclude Equipment Sets", "protectEquipmentSets", true,
    "Never automatically sells an item assigned to an equipment set."
  )
  addCheckbox(
    "WHATEVROCD_JUNK_UNBOUND", "Exclude Unbound Equipment", "protectUnboundEquipment", true,
    "Protects ordinary unbound equipment selected by automatic rules. Manual junk and grey items are unaffected."
  )
  addCheckbox(
    "WHATEVROCD_JUNK_MERCHANT_BUTTON", "Add Button to Merchants", "showMerchantButton", true,
    "Adds a Junk Lists button beside the merchant filter.",
    function() junk:UpdateMerchantButton() end
  )

  addHeader(category, "Mass Auto Include")
  addCheckbox(
    "WHATEVROCD_JUNK_ITEM_LEVEL_ENABLED", "Enable Mass Auto Include", "itemLevelEnabled", false,
    "Automatically includes equipment below the configured item level and at or below the selected rarity."
  )
  addNumberRow(category, "Include Below Item Level")

  local raritySetting = Settings.RegisterProxySetting(
    category,
    "WHATEVROCD_JUNK_MAX_RARITY",
    Settings.VarType.Number,
    "Maximum Rarity",
    Enum and Enum.ItemQuality and Enum.ItemQuality.Uncommon or 2,
    function() return junk:GetSetting("itemLevelMaxQuality") end,
    function(value)
      junk:SetSetting("itemLevelMaxQuality", math.floor(tonumber(value) or 2))
      settingChanged()
    end
  )
  Settings.CreateDropdown(category, raritySetting, function()
    local options = Settings.CreateControlTextContainer()
    for quality = 0, 5 do options:Add(quality, qualityLabel(quality)) end
    return options:GetData()
  end, "Highest rarity included by Mass Auto Include.")

  addHeader(category, "Manage Lists")
  addButtonRow(category, {
    leftText = "Export Warband List",
    leftCallback = function() junk:ShowExport("warband") end,
    rightText = "Import Warband List",
    rightCallback = function() junk:ShowImport("warband") end,
  })
  addButtonRow(category, {
    leftText = "Export Character List",
    leftCallback = function() junk:ShowExport("character") end,
    rightText = "Import Character List",
    rightCallback = function() junk:ShowImport("character") end,
  })
  addButtonRow(category, {
    leftText = "Export Never Sell List",
    leftCallback = function() junk:ShowExport("protected") end,
    rightText = "Import Never Sell List",
    rightCallback = function() junk:ShowImport("protected") end,
  })
  Settings.RegisterAddOnCategory(category)
end
