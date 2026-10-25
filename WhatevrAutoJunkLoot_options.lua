local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel
local junk = core.AutoJunkLoot
if not junk then return end

local settingsRegistered = false

local function addButtonRow(category, data)
  core.SettingsHelpers:AddButtonRow(category, data)
end

local function initializeNumberRow(frame, data)
  if not frame.cbrHandles then frame.cbrHandles = Settings.CreateCallbackHandleContainer() end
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
  if settingsRegistered then return true end
  if not core.SettingsHelpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox",
      "CreateDropdown", "CreateElementInitializer", "RegisterAddOnCategory"
    )
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return false
  end
  local parentCategory = core.InventoryManager and core.InventoryManager:GetSettingsCategory()
  if not parentCategory then return false end

  local category = Settings.RegisterVerticalLayoutSubcategory(parentCategory, "Junk")

  local function settingChanged()
    if junk.Rules then junk.Rules:RefreshAll() end
  end

  local function addCheckbox(id, label, key, defaultValue, tooltip, callback)
    core.SettingsHelpers:AddCheckbox(
      category, id, label, defaultValue,
      function() return junk:GetSetting(key) == true end,
      function(value)
        junk:SetSetting(key, value == true)
        settingChanged()
        if callback then callback() end
      end,
      tooltip
    )
  end

  core.SettingsHelpers:AddHeader(category, "General")
  addCheckbox("WHATEVROCD_MERCHANT_REPAIR", "Automatically Repair", "autoRepair", true,
    "Repairs once per merchant visit and combines the result with the junk-sale summary.")
  addCheckbox("WHATEVROCD_MERCHANT_GUILD_REPAIR", "Prefer Guild Repair Funds", "repairGuildFunds", true,
    "Uses guild funds when the balance and allowance cover the repair; otherwise uses personal gold.")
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
    "Adds an Inventory Manager button beside the merchant filter.",
    function() junk:UpdateMerchantButton() end
  )

  core.SettingsHelpers:AddHeader(category, "Mass Auto Include")
  addCheckbox(
    "WHATEVROCD_JUNK_ITEM_LEVEL_ENABLED", "Enable Mass Auto Include", "itemLevelEnabled", false,
    "Automatically includes equipment below the configured item level and at or below the selected rarity."
  )
  addNumberRow(category, "Include Below Item Level")

  local raritySetting = core.SettingsHelpers:RegisterProxy(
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

  core.SettingsHelpers:AddHeader(category, "Manage Lists")
  addButtonRow(category, {
    leftText = "Export Warband List",
    leftCallback = function() junk:ShowExport("warband") end,
    rightText = "Export Character List",
    rightCallback = function() junk:ShowExport("character") end,
  })
  Settings.RegisterAddOnCategory(category)
  settingsRegistered = true
  return true
end
