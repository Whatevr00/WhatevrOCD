local _, core = ...

local BUTTON_SIZE = 44
local trackedItemID
local trackedItemName
local lastCount
local button
local floatText
local Masque
local masqueGroup
local settingsCategory
local settingsControls
local initialized = false

local function getDB()
  WhatevrOCDDB.stackTracker = WhatevrOCDDB.stackTracker or {}
  return WhatevrOCDDB.stackTracker
end

local function printMessage(message)
  DEFAULT_CHAT_FRAME:AddMessage("|cff00ff7f[WhatevrOCD Stack Tracker]|r " .. message)
end

local function getItemIDFromInput(input)
  if type(input) ~= "string" and type(input) ~= "number" then
    return nil
  end

  local text = tostring(input)
  local itemID = tonumber(text) or tonumber(text:match("item:(%d+)"))
  if not itemID or itemID < 1 or itemID ~= math.floor(itemID) then
    return nil
  end
  return itemID
end

local function ensureMasque()
  if Masque or not LibStub then
    return
  end

  Masque = LibStub("Masque", true)
  if Masque then
    masqueGroup = Masque:Group("WhatevrOCD", "Stack Tracker")
  end
end

local function saveButtonPosition()
  if not button then
    return
  end

  local point, _, relativePoint, x, y = button:GetPoint(1)
  getDB().buttonPos = {
    point = point,
    relativePoint = relativePoint,
    x = x,
    y = y,
  }
end

local function applyButtonPosition()
  local position = getDB().buttonPos
  button:ClearAllPoints()
  if position then
    button:SetPoint(position.point or "CENTER", UIParent, position.relativePoint or position.relPoint or "CENTER", position.x or 0, position.y or 0)
  else
    button:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

local function createFloatText()
  if floatText then
    return
  end

  floatText = CreateFrame("Frame", nil, UIParent)
  floatText:SetSize(100, 40)
  floatText.text = floatText:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  floatText.text:SetPoint("CENTER")
  floatText.text:SetTextColor(0, 1, 0, 1)
  floatText:Hide()

  floatText.anim = floatText:CreateAnimationGroup()
  local move = floatText.anim:CreateAnimation("Translation")
  move:SetOffset(0, 24)
  move:SetDuration(0.6)
  move:SetSmoothing("OUT")

  local fade = floatText.anim:CreateAnimation("Alpha")
  fade:SetFromAlpha(1)
  fade:SetToAlpha(0)
  fade:SetDuration(0.6)
  floatText.anim:SetScript("OnFinished", function()
    floatText:Hide()
  end)
end

local function showFloatIncrease(delta)
  if not button or delta <= 0 then
    return
  end

  createFloatText()
  floatText:ClearAllPoints()
  floatText:SetPoint("CENTER", button, "TOP", 0, 10)
  floatText.text:SetText("+" .. delta)
  floatText:SetAlpha(1)
  floatText:Show()
  floatText.anim:Stop()
  floatText.anim:Play()
end

local function createButton()
  if button then
    return
  end

  button = CreateFrame("Button", "WhatevrOCDStackTrackerButton", UIParent, "ActionButtonTemplate")
  button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
  button:SetMovable(true)
  button:SetClampedToScreen(true)
  button:RegisterForDrag("LeftButton")
  button:SetScript("OnDragStart", function(self)
    if not InCombatLockdown() then
      self:StartMoving()
    end
  end)
  button:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    saveButtonPosition()
  end)

  button.icon = _G[button:GetName() .. "Icon"]
  button.count = _G[button:GetName() .. "Count"]
  button.cooldown = _G[button:GetName() .. "Cooldown"]

  local font, _, flags = button.count:GetFont()
  button.count:SetFont(font, 24, flags)
  button.count:SetShadowColor(0, 0, 0, 1)
  button.count:SetShadowOffset(1, -1)

  ensureMasque()
  if masqueGroup then
    masqueGroup:AddButton(button)
  end

  applyButtonPosition()
  button:Hide()
end

local function updateButtonVisual()
  if not button then
    return
  end
  if not trackedItemID then
    button:Hide()
    return
  end

  local itemName, _, _, _, _, _, _, _, _, icon = GetItemInfo(trackedItemID)
  if itemName then
    trackedItemName = itemName
    getDB().trackedItemName = itemName
  end
  if not icon and C_Item and C_Item.GetItemIconByID then
    icon = C_Item.GetItemIconByID(trackedItemID)
  end
  button.icon:SetTexture(icon)
  button.count:SetText(lastCount and lastCount > 0 and lastCount or "")

  local start, duration, enabled = GetItemCooldown(trackedItemID)
  if start and duration then
    CooldownFrame_Set(button.cooldown, start, duration, enabled)
  else
    CooldownFrame_Set(button.cooldown, 0, 0, 0)
  end

  button:SetShown(getDB().buttonHidden ~= true)
  if masqueGroup then
    masqueGroup:ReSkin()
  end
end

local function updateTrackedCount(announce)
  if not trackedItemID then
    return
  end

  local count = GetItemCount(trackedItemID, true) or 0
  if lastCount ~= nil and count ~= lastCount and announce then
    local delta = count - lastCount
    if delta > 0 then
      showFloatIncrease(delta)
    end
    printMessage(string.format("%s: %d (%s%d)", trackedItemName or ("item ID " .. trackedItemID), count, delta > 0 and "+" or "", delta))
  end

  lastCount = count
  updateButtonVisual()
end

local function setTrackedItem(itemID)
  local db = getDB()
  trackedItemID = itemID
  lastCount = nil

  if not itemID then
    trackedItemName = nil
    db.trackedItemID = nil
    db.trackedItemName = nil
    printMessage("Tracking cleared.")
    updateButtonVisual()
    return
  end

  trackedItemName = GetItemInfo(itemID)
  db.trackedItemID = itemID
  db.trackedItemName = trackedItemName
  if trackedItemName then
    printMessage("Now tracking: " .. trackedItemName .. " (ID " .. itemID .. ")")
  else
    printMessage("Now tracking item ID: " .. itemID .. " (name not cached)")
  end

  updateTrackedCount(false)
  printMessage(string.format("%s count = %d", trackedItemName or ("item ID " .. itemID), lastCount or 0))
end

local function getTrackedItemIcon()
  if not trackedItemID then
    return nil
  end
  local icon = select(10, GetItemInfo(trackedItemID))
  if not icon and C_Item and C_Item.GetItemIconByID then
    icon = C_Item.GetItemIconByID(trackedItemID)
  end
  return icon
end

local function refreshSettingsPanel()
  if not settingsControls then
    return
  end

  if not settingsControls.itemInput:HasFocus() then
    settingsControls.itemInput:SetText(trackedItemID and tostring(trackedItemID) or "")
  end
  settingsControls.itemSlot.Icon:SetTexture(getTrackedItemIcon())
  settingsControls.itemSlot.itemID = trackedItemID

  if trackedItemID then
    local quality = select(3, GetItemInfo(trackedItemID))
    local qualityColor = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if qualityColor then
      settingsControls.itemName:SetTextColor(qualityColor.r, qualityColor.g, qualityColor.b)
    else
      settingsControls.itemName:SetTextColor(1, 1, 1)
    end
    settingsControls.itemName:SetText(trackedItemName or ("Item ID " .. trackedItemID))
    settingsControls.itemStatus:SetText(string.format("Current count: %d", lastCount or 0))
  else
    settingsControls.itemName:SetTextColor(1, 1, 1)
    settingsControls.itemName:SetText("No item selected")
    settingsControls.itemStatus:SetText("Enter an item ID or drag an item into the slot.")
  end
end

local function applySettingsItemInput(input)
  local itemID = getItemIDFromInput(input)
  if not itemID then
    settingsControls.itemStatus:SetText("|cffff6060Enter a valid item ID or drag an item here.|r")
    return false
  end

  setTrackedItem(itemID)
  settingsControls.itemInput:ClearFocus()
  refreshSettingsPanel()
  return true
end

local function receiveSettingsItem()
  local cursorType, itemID, itemLink = GetCursorInfo()
  if cursorType == "item" and applySettingsItemInput(itemLink or itemID) then
    ClearCursor()
  end
end

WhatevrOCDStackTrackerItemSettingMixin = {}

function WhatevrOCDStackTrackerItemSettingMixin:Init()
  settingsControls = {
    itemSlot = self.ItemSlot,
    itemInput = self.ItemInput,
    itemName = self.ItemName,
    itemStatus = self.ItemStatus,
  }

  if not self.initialized then
    self.initialized = true
    self.ItemSlot.Background:SetAtlas("bags-item-slot64", false)
    self.ItemSlot:RegisterForDrag("LeftButton")
    self.ItemSlot:SetScript("OnReceiveDrag", receiveSettingsItem)
    self.ItemSlot:SetScript("OnClick", function()
      self.ItemInput:SetFocus()
      self.ItemInput:HighlightText()
    end)
    self.ItemSlot:SetScript("OnEnter", function(slot)
      GameTooltip:SetOwner(slot, "ANCHOR_RIGHT")
      if slot.itemID then
        GameTooltip:SetHyperlink("item:" .. slot.itemID)
      else
        GameTooltip:SetText("Drop an item here")
      end
      GameTooltip:AddLine("Drag an inventory item onto this slot to track it.", 0.8, 0.8, 0.8, true)
      GameTooltip:Show()
    end)
    self.ItemSlot:SetScript("OnLeave", GameTooltip_Hide)

    self.ItemInput:SetAutoFocus(false)
    self.ItemInput:SetMaxLetters(255)
    self.ItemInput:SetTextInsets(6, 6, 0, 0)
    self.ItemInput:SetScript("OnEnterPressed", function(input)
      applySettingsItemInput(input:GetText())
    end)
    self.ItemInput:SetScript("OnEscapePressed", function(input)
      input:ClearFocus()
      refreshSettingsPanel()
    end)
    self.ItemInput:SetScript("OnReceiveDrag", receiveSettingsItem)

    self.ClearButton:SetText("Clear")
    self.ClearButton:SetScript("OnClick", function()
      setTrackedItem(nil)
      refreshSettingsPanel()
    end)
    self:EnableMouse(true)
    self:SetScript("OnReceiveDrag", receiveSettingsItem)
  end

  refreshSettingsPanel()
end

function core:AddStackTrackerSettings(category)
  if not category or not Settings or not Settings.RegisterProxySetting or not Settings.CreateCheckbox
    or not Settings.CreateElementInitializer or not SettingsPanel or not SettingsPanel.GetLayout then
    return
  end

  settingsCategory = category
  local layout = SettingsPanel:GetLayout(category)
  if type(CreateSettingsListSectionHeaderInitializer) == "function" then
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Stack Tracker"))
  end

  local showButtonSetting = Settings.RegisterProxySetting(
    category,
    "WHATEVROCD_STACK_TRACKER_SHOW_BUTTON",
    Settings.VarType.Boolean,
    "Show tracker button",
    Settings.Default.True,
    function()
      return getDB().buttonHidden ~= true
    end,
    function(value)
      getDB().buttonHidden = value ~= true
      updateButtonVisual()
    end
  )
  Settings.CreateCheckbox(category, showButtonSetting, "Show the stack-count button when an item is selected.")

  local itemInitializer = Settings.CreateElementInitializer("WhatevrOCDStackTrackerItemSettingTemplate", {})
  function itemInitializer:GetExtent()
    return 116
  end
  layout:AddInitializer(itemInitializer)
end

local function openSettingsPanel()
  if settingsCategory and Settings and Settings.OpenToCategory then
    Settings.OpenToCategory(settingsCategory:GetID())
  end
end

local function slashHandler(message)
  message = type(message) == "string" and message:match("^%s*(.-)%s*$") or ""
  local command = message:lower()

  if message == "" or command == "help" then
    printMessage("Usage:")
    printMessage("/stacktrack <item> - Track an item")
    printMessage("/stacktrack status - Show count")
    printMessage("/stacktrack clear - Stop tracking")
    printMessage("/stacktrack show - Show button")
    printMessage("/stacktrack hide - Hide button")
    printMessage("/stacktrack config - Open WhatevrOCD General settings")
  elseif command == "status" then
    if trackedItemID then
      printMessage("Tracking: " .. (trackedItemName or trackedItemID))
      printMessage("Count: " .. (lastCount or 0))
    else
      printMessage("Nothing is being tracked.")
    end
  elseif command == "clear" then
    setTrackedItem(nil)
    refreshSettingsPanel()
  elseif command == "show" or command == "hide" then
    getDB().buttonHidden = command == "hide"
    updateButtonVisual()
    refreshSettingsPanel()
  elseif command == "config" or command == "options" or command == "settings" then
    openSettingsPanel()
  else
    local itemID = getItemIDFromInput(message)
    if not itemID then
      printMessage("Invalid item input. Use an item ID or shift-click an item.")
      return
    end
    setTrackedItem(itemID)
    refreshSettingsPanel()
  end
end

function core:InitializeStackTracker()
  if initialized then
    return
  end
  initialized = true

  local db = getDB()
  trackedItemID = db.trackedItemID
  trackedItemName = db.trackedItemName
  createButton()
  updateTrackedCount(false)

  SLASH_WHATEVROCDSTACKTRACK1 = "/stacktrack"
  SlashCmdList.WHATEVROCDSTACKTRACK = slashHandler
  if type(core.RegisterSlashSubcommand) == "function" then
    core:RegisterSlashSubcommand("stacktrack", function(message)
      slashHandler(message:match("^%s*%S+%s*(.-)%s*$"))
    end)
  end

  local frame = CreateFrame("Frame")
  frame:RegisterEvent("BAG_UPDATE_DELAYED")
  frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  frame:SetScript("OnEvent", function(_, event, itemID)
    if event == "BAG_UPDATE_DELAYED" then
      updateTrackedCount(true)
      refreshSettingsPanel()
    elseif itemID == trackedItemID then
      updateButtonVisual()
      refreshSettingsPanel()
    end
  end)
end
