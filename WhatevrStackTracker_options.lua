local _, core = ...
local tracker = core.StackTracker
if not tracker then return end

local settingsFrame
local settingsRegistered = false

local function ReceiveCursorItem()
  local cursorType, itemID, itemLink = GetCursorInfo()
  if cursorType == "item" and tracker:ApplyItemInput(itemLink or itemID) then ClearCursor() end
end

local function CreateItemControls(frame)
  if frame.stackTrackerControls then return frame.stackTrackerControls end
  local controls = {}
  frame.stackTrackerControls = controls

  local slot = CreateFrame("Button", nil, frame)
  slot:SetSize(44, 44)
  slot:SetPoint("TOPLEFT", 28, -14)
  slot:RegisterForClicks("LeftButtonUp")
  slot:RegisterForDrag("LeftButton")
  slot.background = slot:CreateTexture(nil, "BACKGROUND")
  slot.background:SetAllPoints()
  slot.background:SetAtlas("bags-item-slot64", false)
  slot.icon = slot:CreateTexture(nil, "ARTWORK")
  slot.icon:SetPoint("TOPLEFT", 5, -5)
  slot.icon:SetPoint("BOTTOMRIGHT", -5, 5)
  slot.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  slot:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  slot:SetScript("OnClick", function()
    controls.input:SetFocus()
    controls.input:HighlightText()
  end)
  slot:SetScript("OnReceiveDrag", ReceiveCursorItem)
  slot:SetScript("OnEnter", function(self)
    local itemID = tracker:GetTrackedItemInfo()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if itemID then GameTooltip:SetHyperlink("item:" .. itemID) else GameTooltip:SetText("Drop an item here") end
    GameTooltip:AddLine("Drag an inventory item onto this slot to track it.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  slot:SetScript("OnLeave", GameTooltip_Hide)
  controls.slot = slot

  local input = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
  input:SetSize(320, 30)
  input:SetPoint("TOPLEFT", 84, -12)
  input:SetAutoFocus(false)
  input:SetMaxLetters(255)
  input:SetTextInsets(6, 6, 0, 0)
  input:SetScript("OnEnterPressed", function(self)
    if tracker:ApplyItemInput(self:GetText()) then
      self:ClearFocus()
    else
      controls.status:SetText("|cffff6060Enter a valid item ID or drag an item here.|r")
    end
  end)
  input:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    tracker:RefreshSettings()
  end)
  input:SetScript("OnReceiveDrag", ReceiveCursorItem)
  controls.input = input

  local clearButton = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
  clearButton:SetSize(82, 24)
  clearButton:SetPoint("TOPLEFT", 414, -15)
  clearButton:SetText("Clear")
  clearButton:SetScript("OnClick", function() tracker:ClearTrackedItem() end)
  controls.clearButton = clearButton

  local name = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  name:SetPoint("TOPLEFT", 84, -50)
  name:SetPoint("RIGHT", -20, 0)
  name:SetJustifyH("LEFT")
  controls.name = name
  local status = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  status:SetPoint("TOPLEFT", 84, -72)
  status:SetPoint("RIGHT", -20, 0)
  status:SetJustifyH("LEFT")
  controls.status = status

  return controls
end

function tracker:RefreshSettings()
  local frame = settingsFrame
  if not frame or not frame:IsVisible() then return end
  local controls = CreateItemControls(frame)
  local itemID, itemName, _, quality, icon, count, loadFailed = self:GetTrackedItemInfo()
  if not controls.input:HasFocus() then controls.input:SetText(itemID and tostring(itemID) or "") end
  controls.slot.icon:SetTexture(icon)
  controls.clearButton:SetEnabled(itemID ~= nil)
  if not itemID then
    controls.name:SetTextColor(1, 1, 1)
    controls.name:SetText("No item selected")
    controls.status:SetText("Enter an item ID or drag an item into the slot.")
    return
  end
  local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
  if color then controls.name:SetTextColor(color.r, color.g, color.b) else controls.name:SetTextColor(1, 1, 1) end
  controls.name:SetText(itemName or ("Item ID " .. itemID))
  if loadFailed then
    controls.status:SetText("|cffff6060Item data could not be loaded.|r")
  elseif not itemName then
    controls.status:SetText("Loading item data...")
  else
    controls.status:SetText(("Current count: %d"):format(count or 0))
  end
end

local function AddBooleanSetting(category, id, label, defaultValue, getter, setter, tooltip)
  local setting = Settings.RegisterProxySetting(
    category, id, Settings.VarType.Boolean, label,
    defaultValue and Settings.Default.True or Settings.Default.False,
    getter, setter
  )
  return Settings.CreateCheckbox(category, setting, tooltip)
end

function tracker:AddSettings(category, parentInitializer)
  if not category
    or not Settings
    or not Settings.RegisterProxySetting
    or not Settings.CreateCheckbox
    or not Settings.CreateDropdown
    or not Settings.CreateElementInitializer
    or not SettingsPanel
    or not SettingsPanel.GetLayout then return end

  self:SetSettingsCategory(category)
  local layout = SettingsPanel:GetLayout(category)
  if type(CreateSettingsListSectionHeaderInitializer) == "function" then
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Display"))
  end

  local showButtonInitializer = AddBooleanSetting(
    category,
    "WHATEVROCD_STACK_TRACKER_SHOW_BUTTON",
    "Show tracker button",
    true,
    function() return tracker:GetShowButton() end,
    function(value) tracker:SetShowButton(value) end,
    "Show the stack-count button when Stack Tracker is enabled and an item is selected."
  )
  local decimalsInitializer = AddBooleanSetting(
    category,
    "WHATEVROCD_STACK_TRACKER_SHOW_COOLDOWN_DECIMALS",
    "Show decimal cooldowns below 10 seconds",
    false,
    function() return tracker:GetShowCooldownDecimals() end,
    function(value) tracker:SetShowCooldownDecimals(value) end,
    "Uses the native cooldown formatter for tenths of a second below 10 seconds."
  )

  local scopeSetting = Settings.RegisterProxySetting(
    category,
    "WHATEVROCD_STACK_TRACKER_COUNT_SCOPE",
    Settings.VarType.String,
    "Count items from",
    "character",
    function() return tracker:GetCountScope() end,
    function(value) tracker:SetCountScope(value) end
  )
  local function GetScopeOptions()
    local options = Settings.CreateControlTextContainer()
    options:Add("bags", "Bags only")
    options:Add("character", "Bags + character and reagent banks")
    options:Add("all", "All storage, including Warband bank")
    return options:GetData()
  end
  local scopeInitializer = Settings.CreateDropdown(category, scopeSetting, GetScopeOptions, "Select which storage locations contribute to the displayed count.")

  local itemInitializer = Settings.CreateElementInitializer("WhatevrOCD_StackTrackerItemRowTemplate", {})
  function itemInitializer:GetExtent() return 108 end
  function itemInitializer:InitFrame(frame)
    if not frame.cbrHandles then frame.cbrHandles = Settings.CreateCallbackHandleContainer() end
    settingsFrame = frame
    CreateItemControls(frame)
    tracker:RefreshSettings()
  end
  layout:AddInitializer(itemInitializer)

  if parentInitializer then
    for _, initializer in ipairs({ showButtonInitializer, decimalsInitializer, scopeInitializer, itemInitializer }) do
      if initializer and type(initializer.SetParentInitializer) == "function" then
        initializer:SetParentInitializer(parentInitializer, function() return tracker:IsEnabled() end)
      end
    end
  end
end

function tracker:RegisterSettings()
  if settingsRegistered
    or not Settings
    or not Settings.RegisterVerticalLayoutSubcategory
    or not Settings.RegisterProxySetting
    or not Settings.CreateCheckbox
    or not Settings.RegisterAddOnCategory then return end
  local rootCategory=core.GetRootCategory and core:GetRootCategory()
  if not rootCategory then return end

  settingsRegistered=true
  local category=Settings.RegisterVerticalLayoutSubcategory(rootCategory,"Stack Tracker")
  local definition=core.generalSettings and core.generalSettings.WHATEVROCD_FEATURE_STACKTRACKER
  local enableInitializer
  if definition then
    local setting=Settings.RegisterProxySetting(
      category,
      definition.id,
      Settings.VarType.Boolean,
      definition.label,
      definition.default and Settings.Default.True or Settings.Default.False,
      definition.get,
      definition.set
    )
    enableInitializer=Settings.CreateCheckbox(category,setting,definition.tooltip)
  end
  self:AddSettings(category,enableInitializer)
  Settings.RegisterAddOnCategory(category)
end
