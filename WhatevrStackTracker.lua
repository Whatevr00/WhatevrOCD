-- Feature bundle. Sections keep independent local scopes and original load order.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrStackTracker.lua
local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel
local moduleEnabled = false
local Unpack = unpack or table.unpack
core:RegisterDatabaseRootKey("account", "stackTracker")

local BUTTON_SIZE = 44
local DEFAULT_COUNT_SCOPE = "character"
local VALID_POINTS = {
  TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true,
  RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local tracker = {}
core.StackTracker = tracker

local trackedItemID
local trackedItemName
local trackedItemLink
local trackedItemQuality
local trackedItemIcon
local itemLoadFailed = false
local lastCount
local button
local floatText
local eventFrame
local Masque
local masqueGroup
local settingsCategory
local initialized = false
local enabled = false
local inventoryUpdatePending = false
local inventoryListenerRegistered = false
local database

local SafeCall = assert(core.SafeCall, "WhatevrOCD safe call helper must load first")
local SafeMethod = assert(core.SafeMethod, "WhatevrOCD safe method helper must load first")

local function GetDatabase()
  if database then return database end
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.stackTracker = type(WhatevrOCDDB.stackTracker) == "table" and WhatevrOCDDB.stackTracker or {}
  local db = WhatevrOCDDB.stackTracker
  if type(db.enabled) ~= "boolean" then db.enabled = false end
  if type(db.showCooldownDecimals) ~= "boolean" then db.showCooldownDecimals = false end
  if type(db.showButton) ~= "boolean" then db.showButton = true end
  if db.countScope ~= "bags" and db.countScope ~= "character" and db.countScope ~= "all" then
    db.countScope = DEFAULT_COUNT_SCOPE
  end
  local itemID = tonumber(db.trackedItemID)
  db.trackedItemID = itemID and itemID > 0 and itemID < math.huge and itemID == math.floor(itemID) and itemID or nil
  if type(db.buttonPos) == "table"
    and VALID_POINTS[db.buttonPos.point]
    and VALID_POINTS[db.buttonPos.relativePoint] then
    db.buttonPos = {
      point = db.buttonPos.point,
      relativePoint = db.buttonPos.relativePoint,
      x = tonumber(db.buttonPos.x) or 0,
      y = tonumber(db.buttonPos.y) or 0,
    }
  else
    db.buttonPos = nil
  end
  core:PruneDatabaseTable(db, {
    enabled=true,
    showCooldownDecimals=true,
    showButton=true,
    countScope=true,
    trackedItemID=true,
    buttonPos=true,
  })
  database = db
  return db
end

local function PrintMessage(message)
  core:Print(message, "Stack Tracker")
end

local function IsFiniteNumber(value)
  return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function GetSavedPosition()
  local position = GetDatabase().buttonPos
  if type(position) ~= "table"
    or not VALID_POINTS[position.point]
    or not VALID_POINTS[position.relativePoint]
    or not IsFiniteNumber(position.x)
    or not IsFiniteNumber(position.y) then
    return nil
  end
  return position
end

local function ApplyButtonPosition()
  if not button then return end
  local position = GetSavedPosition()
  button:ClearAllPoints()
  if position then
    button:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
  else
    button:SetPoint("CENTER", UIParent, "CENTER")
  end
end

local function SaveButtonPosition()
  if not button then return end
  local point, _, relativePoint, x, y = button:GetPoint(1)
  if not VALID_POINTS[point] or not VALID_POINTS[relativePoint] then return end
  GetDatabase().buttonPos = { point = point, relativePoint = relativePoint, x = x, y = y }
end

local function EnsureMasque()
  if Masque or not LibStub then return end
  local succeeded, candidate = pcall(function() return LibStub("Masque", true) end)
  if not succeeded or not candidate then return end
  local groupCreated, group = SafeMethod(candidate, "Group", "WhatevrOCD", "Stack Tracker")
  if groupCreated and group then Masque, masqueGroup = candidate, group end
end

local function GetCountScopeLabel()
  local scope = GetDatabase().countScope
  if scope == "bags" then return "Bags only" end
  if scope == "all" then return "All storage, including Warband bank" end
  return "Bags, character bank, and reagent bank"
end

local function GetItemCountForScope()
  if not trackedItemID then return true, 0 end
  local scope = GetDatabase().countScope
  local includeBank = scope ~= "bags"
  local includeReagentBank = scope ~= "bags"
  local includeAccountBank = scope == "all"
  local succeeded, count = SafeCall(C_Item and C_Item.GetItemCount,
    trackedItemID, includeBank, false, includeReagentBank, includeAccountBank)
  return succeeded and type(count) == "number", type(count) == "number" and count or nil
end

local function CreateFloatText()
  if floatText then return end
  local candidate = CreateFrame("Frame", nil, UIParent)
  candidate:SetSize(100, 40)
  candidate.text = candidate:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  candidate.text:SetPoint("CENTER")
  candidate.text:SetTextColor(0, 1, 0)
  candidate:Hide()
  candidate.anim = candidate:CreateAnimationGroup()
  local move = candidate.anim:CreateAnimation("Translation")
  move:SetOffset(0, 24)
  move:SetDuration(0.6)
  move:SetSmoothing("OUT")
  local fade = candidate.anim:CreateAnimation("Alpha")
  fade:SetFromAlpha(1)
  fade:SetToAlpha(0)
  fade:SetDuration(0.6)
  candidate.anim:SetScript("OnFinished", function() candidate:Hide() end)
  floatText = candidate
end

local function ShowFloatIncrease(delta)
  if not button or delta <= 0 then return end
  CreateFloatText()
  floatText.anim:Stop()
  floatText:ClearAllPoints()
  floatText:SetPoint("CENTER", button, "TOP", 0, 10)
  floatText.text:SetText("+" .. delta)
  floatText:SetAlpha(1)
  floatText:Show()
  floatText.anim:Play()
end

local function HideTooltip(owner)
  if owner and GameTooltip:GetOwner() == owner then GameTooltip:Hide() end
end

local function ShowButtonTooltip(owner)
  if not trackedItemID then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  if trackedItemLink then
    GameTooltip:SetHyperlink(trackedItemLink)
  else
    GameTooltip:SetText(trackedItemName or ("Item " .. trackedItemID))
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine("Tracked count", tostring(lastCount or 0), 0.8, 0.8, 0.8, 1, 1, 1)
  GameTooltip:AddLine(GetCountScopeLabel(), 0.65, 0.65, 0.65)
  GameTooltip:AddDoubleLine("Item ID", tostring(trackedItemID), 0.8, 0.8, 0.8, 1, 1, 1)
  GameTooltip:AddLine("Shift-drag to move", 0.35, 0.75, 1)
  GameTooltip:Show()
end

local function CreateButton()
  if button then return end
  local candidate = CreateFrame("Button", "WhatevrOCDStackTrackerButton", UIParent)
  candidate:SetSize(BUTTON_SIZE, BUTTON_SIZE)
  candidate:SetMovable(true)
  candidate:SetClampedToScreen(true)
  candidate:RegisterForDrag("LeftButton")

  local background = candidate:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetColorTexture(0, 0, 0, 0.85)
  local icon = candidate:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", 3, -3)
  icon:SetPoint("BOTTOMRIGHT", -3, 3)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  candidate:SetNormalAtlas("UI-HUD-ActionBar-IconFrame")
  local normal = candidate:GetNormalTexture()
  normal:ClearAllPoints()
  normal:SetAllPoints()
  candidate:SetHighlightAtlas("UI-HUD-ActionBar-IconFrame-Mouseover", "ADD")
  local highlight = candidate:GetHighlightTexture()
  highlight:ClearAllPoints()
  highlight:SetPoint("TOPLEFT", 3, -3)
  highlight:SetPoint("BOTTOMRIGHT", -3, 3)
  local cooldown = CreateFrame("Cooldown", nil, candidate, "CooldownFrameTemplate")
  cooldown:SetAllPoints(icon)
  cooldown:SetDrawEdge(false)
  local count = candidate:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  count:SetPoint("BOTTOMRIGHT", -3, 3)
  local font, _, flags = count:GetFont()
  count:SetFont(font, 24, flags)
  count:SetShadowColor(0, 0, 0)
  count:SetShadowOffset(1, -1)

  candidate.icon = icon
  candidate.cooldown = cooldown
  candidate.count = count
  candidate.normal = normal
  candidate:SetScript("OnEnter", ShowButtonTooltip)
  candidate:SetScript("OnLeave", HideTooltip)
  candidate:SetScript("OnDragStart", function(self)
    if IsShiftKeyDown() and not InCombatLockdown() then
      self.isMoving = true
      self:StartMoving()
    end
  end)
  candidate:SetScript("OnDragStop", function(self)
    if not self.isMoving then return end
    self.isMoving = nil
    self:StopMovingOrSizing()
    SaveButtonPosition()
  end)

  EnsureMasque()
  if masqueGroup then
    SafeMethod(masqueGroup, "AddButton", candidate, { Icon = icon, Cooldown = cooldown, Count = count, Normal = normal }, "Action")
    SafeMethod(masqueGroup, "ReSkin", true)
  end
  candidate:Hide()
  button = candidate
  ApplyButtonPosition()
  tracker:ApplyCooldownNumberStyle()
end

local function UpdateButtonVisibility()
  if button then button:SetShown(enabled and trackedItemID ~= nil and GetDatabase().showButton == true) end
end

local function UpdateIcon()
  if not button then return end
  button.icon:SetTexture(trackedItemIcon or 134400)
  UpdateButtonVisibility()
end

local function UpdateCountText()
  if button then button.count:SetText(trackedItemID and tostring(lastCount or 0) or "") end
end

local function UpdateCooldown()
  if not button or not trackedItemID then
    if button then button.cooldown:SetCooldown(0, 0) end
    return
  end
  local succeeded, startTime, duration, enableCooldownTimer = SafeCall(C_Item and C_Item.GetItemCooldown, trackedItemID)
  if not succeeded then return end
  if enableCooldownTimer and enableCooldownTimer ~= 0 and startTime and duration and duration > 0 then
    button.cooldown:SetCooldown(startTime, duration)
  else
    button.cooldown:SetCooldown(0, 0)
  end
end

-- GetItemInfo's icon is its tenth result; SafeCall intentionally returns eight.
local function ReadItemMetadata(itemID)
  local name, link, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemID)
  return name, link, quality, icon
end

local function RefreshItemMetadata(requestLoad)
  itemLoadFailed = false
  if not trackedItemID then
    trackedItemName, trackedItemLink, trackedItemQuality, trackedItemIcon = nil, nil, nil, nil
    UpdateIcon()
    return
  end
  local getInfo = C_Item and C_Item.GetItemInfo
  local infoOK, name, link, quality, infoIcon = SafeCall(type(getInfo) == "function" and ReadItemMetadata or nil, trackedItemID)
  if not infoOK then name, link, quality, infoIcon = nil, nil, nil, nil end
  local instantOK, resolvedID, instantIcon, iconOK, fallbackIcon
  if not infoIcon then
    local read, itemID, _, _, _, icon = SafeCall(C_Item and C_Item.GetItemInfoInstant, trackedItemID)
    instantOK, resolvedID, instantIcon = read, itemID, icon
    if not instantOK then resolvedID, instantIcon = nil, nil end
    if not instantIcon then iconOK, fallbackIcon = SafeCall(C_Item and C_Item.GetItemIconByID, trackedItemID) end
    if not iconOK then fallbackIcon = nil end
  end
  if not instantOK and not infoOK and not iconOK then itemLoadFailed = true; return end
  trackedItemName, trackedItemLink, trackedItemQuality = name, link, quality
  trackedItemIcon = infoIcon or (resolvedID and instantIcon) or fallbackIcon
  if requestLoad and not trackedItemName then SafeCall(C_Item and C_Item.RequestLoadItemDataByID, trackedItemID) end
  UpdateIcon()
end

local function UpdateCount(announce)
  if not trackedItemID then
    lastCount = nil
    UpdateCountText()
    return
  end
  local succeeded, count = GetItemCountForScope()
  if not succeeded then return end
  if announce and lastCount ~= nil and count ~= lastCount then
    local delta = count - lastCount
    if delta > 0 then ShowFloatIncrease(delta) end
    PrintMessage(("%s: %d (%s%d)"):format(trackedItemName or ("item ID " .. trackedItemID), count, delta > 0 and "+" or "", delta))
  end
  lastCount = count
  UpdateCountText()
end

local function RefreshSettings()
  if type(tracker.RefreshSettings) == "function" then tracker:RefreshSettings() end
end

local function SetTrackedItem(itemID)
  local db = GetDatabase()
  if not itemID then
    trackedItemID = nil
    db.trackedItemID = nil
    trackedItemName, trackedItemLink, trackedItemQuality, trackedItemIcon = nil, nil, nil, nil
    itemLoadFailed = false
    lastCount = nil
    UpdateIcon()
    UpdateCountText()
    UpdateCooldown()
    PrintMessage("Tracking cleared.")
    RefreshSettings()
    return true
  end

  local succeeded, resolvedID = SafeCall(C_Item and C_Item.GetItemInfoInstant, itemID)
  if not succeeded or type(resolvedID) ~= "number" then return false end
  trackedItemID = resolvedID
  db.trackedItemID = resolvedID
  lastCount = nil
  RefreshItemMetadata(true)
  UpdateCount(false)
  UpdateCooldown()
  PrintMessage(("Now tracking: %s (ID %d)"):format(trackedItemName or "item", resolvedID))
  PrintMessage(("%s count = %d"):format(trackedItemName or ("Item ID " .. resolvedID), lastCount or 0))
  RefreshSettings()
  return true
end

local function HandleEventUnsafe(_, event, ...)
  if event == "BAG_UPDATE_DELAYED" then
    if core.IsInventoryBatchActive and core:IsInventoryBatchActive() then
      inventoryUpdatePending = true
    else
      UpdateCount(true)
      RefreshSettings()
    end
  elseif event == "BAG_UPDATE_COOLDOWN" then
    UpdateCooldown()
  elseif event == "ITEM_DATA_LOAD_RESULT" then
    local itemID, success = ...
    if itemID == trackedItemID then
      itemLoadFailed = success ~= true
      if success then RefreshItemMetadata(false) end
      RefreshSettings()
    end
  elseif event == "PLAYER_ENTERING_WORLD" then
    UpdateCount(false)
    UpdateCooldown()
    RefreshSettings()
  end
end

local function HandleEvent(frame, event, ...)
  local arguments = { ... }
  core:RunProtected("stackTracker.event." .. tostring(event),
    "Stack Tracker event '" .. tostring(event) .. "'", function()
      HandleEventUnsafe(frame, event, Unpack(arguments))
    end)
end

local function HandleInventoryBatch(active)
  if not active and inventoryUpdatePending then
    inventoryUpdatePending = false
    if enabled then
      UpdateCount(true)
      RefreshSettings()
    end
  end
end

local function RegisterRuntimeEvents()
  eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
  eventFrame:RegisterEvent("BAG_UPDATE_COOLDOWN")
  eventFrame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
  eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
end

local function UnregisterRuntimeEvents()
  if eventFrame then eventFrame:UnregisterAllEvents() end
end

local function OpenSettingsPanel()
  if settingsCategory and Settings and Settings.OpenToCategory then Settings.OpenToCategory(settingsCategory:GetID()) end
end

local function SlashHandler(message)
  message = type(message) == "string" and message:match("^%s*(.-)%s*$") or ""
  local command = message:lower()
  if message == "" or command == "help" then
    PrintMessage("Usage:")
    PrintMessage("/stacktrack <item> - Track an item")
    PrintMessage("/stacktrack status - Show count")
    PrintMessage("/stacktrack clear - Stop tracking")
    PrintMessage("/stacktrack show - Show button")
    PrintMessage("/stacktrack hide - Hide button")
    PrintMessage("/stacktrack config - Open WhatevrOCD Stack Tracker settings")
  elseif command == "status" then
    if trackedItemID then
      PrintMessage("Tracking: " .. (trackedItemName or trackedItemID))
      PrintMessage(("Count: %d (%s)"):format(lastCount or 0, GetCountScopeLabel()))
    else
      PrintMessage("Nothing is being tracked.")
    end
  elseif command == "clear" then
    SetTrackedItem(nil)
  elseif command == "show" or command == "hide" then
    GetDatabase().showButton = command == "show"
    UpdateButtonVisibility()
    RefreshSettings()
  elseif command == "config" or command == "options" or command == "settings" then
    OpenSettingsPanel()
  else
    local itemID = core:ParseItemID(message)
    if not itemID or not SetTrackedItem(itemID) then PrintMessage("Invalid item input. Use an item ID or shift-click an item.") end
  end
end

local slashRegistered = false
local function RegisterSlashCommand()
  if slashRegistered then return true end
  SLASH_WHATEVROCDSTACKTRACK1 = "/stacktrack"
  SlashCmdList.WHATEVROCDSTACKTRACK = SlashHandler
  slashRegistered = true
  return true
end

local function UnregisterSlashCommand()
  if not slashRegistered then return end
  if SlashCmdList.WHATEVROCDSTACKTRACK == SlashHandler then SlashCmdList.WHATEVROCDSTACKTRACK = nil end
  if SLASH_WHATEVROCDSTACKTRACK1 == "/stacktrack" then SLASH_WHATEVROCDSTACKTRACK1 = nil end
  slashRegistered = false
end

function tracker:Initialize()
  if initialized then return end
  eventFrame = eventFrame or CreateFrame("Frame")
  eventFrame:SetScript("OnEvent", HandleEvent)
  trackedItemID = GetDatabase().trackedItemID
  RefreshItemMetadata(false)
  UpdateCount(false)
  initialized = true
end

function tracker:SetRuntimeEnabled(value)
  self:Initialize()
  value = value == true
  if enabled == value then
    UpdateButtonVisibility()
    return
  end
  enabled = value
  if enabled then
    CreateButton()
    trackedItemID = GetDatabase().trackedItemID
    RegisterRuntimeEvents()
    RefreshItemMetadata(true)
    UpdateCount(false)
    UpdateCooldown()
    UpdateButtonVisibility()
  else
    inventoryUpdatePending = false
    UnregisterRuntimeEvents()
    if floatText and floatText.anim then floatText.anim:Stop() end
    if floatText then floatText:Hide() end
    if button then button:Hide() end
    HideTooltip(button)
  end
  RefreshSettings()
end

function tracker:SetEnabled(value)
  value = value == true
  GetDatabase().enabled = value
  self:SetRuntimeEnabled(moduleEnabled and value)
end

function tracker:IsEnabled() return GetDatabase().enabled == true end
function tracker:SetShowButton(value)
  GetDatabase().showButton = value == true
  UpdateButtonVisibility()
end
function tracker:GetShowButton() return GetDatabase().showButton == true end
function tracker:ApplyCooldownNumberStyle()
  local cooldown = button and button.cooldown
  if cooldown and cooldown.SetCountdownMillisecondsThreshold then
    cooldown:SetCountdownMillisecondsThreshold(GetDatabase().showCooldownDecimals and 10 or 0)
  end
end
function tracker:SetShowCooldownDecimals(value)
  GetDatabase().showCooldownDecimals = value == true
  self:ApplyCooldownNumberStyle()
end
function tracker:GetShowCooldownDecimals() return GetDatabase().showCooldownDecimals == true end
function tracker:SetCountScope(scope)
  if scope ~= "bags" and scope ~= "character" and scope ~= "all" then return end
  GetDatabase().countScope = scope
  UpdateCount(false)
  RefreshSettings()
end
function tracker:GetCountScope() return GetDatabase().countScope end
function tracker:GetTrackedItemInfo()
  return trackedItemID, trackedItemName, trackedItemLink, trackedItemQuality, trackedItemIcon, lastCount, itemLoadFailed
end
function tracker:ApplyItemInput(input)
  local itemID = core:ParseItemID(input)
  return itemID ~= nil and SetTrackedItem(itemID)
end
function tracker:ClearTrackedItem() SetTrackedItem(nil) end
function tracker:SetSettingsCategory(category) settingsCategory = category end

core:RegisterGeneralSetting({
  id = "WHATEVROCD_FEATURE_STACKTRACKER",
  label = "Stack Tracker",
  tooltip = "Tracks the selected item's stack count. Applies immediately.",
  default = false,
  order = 80,
  settingsCategory = "stackTracker",
  get = function() return tracker:IsEnabled() end,
  set = function(value) tracker:SetEnabled(value) end,
})

local module = { id = "stackTracker", name = "Stack Tracker", defaultEnabled = true, showInModules = false }
function module:OnEnable()
  moduleEnabled = true
  tracker:Initialize()
  RegisterSlashCommand()
  if not inventoryListenerRegistered then
    inventoryListenerRegistered = core:RegisterInventoryBatchListener("stackTracker", HandleInventoryBatch) == true
  end
  tracker:SetRuntimeEnabled(GetDatabase().enabled)
  if type(tracker.RegisterSettings) == "function" then
    core:TryOptionalRegistration("settings.stackTracker", function() return tracker:RegisterSettings() end, 20)
  end
end
function module:OnDisable()
  moduleEnabled = false
  tracker:SetRuntimeEnabled(false)
  UnregisterSlashCommand()
  if inventoryListenerRegistered then
    inventoryListenerRegistered = not core:UnregisterInventoryBatchListener("stackTracker", HandleInventoryBatch)
  end
end
core:RegisterModule(module.id, module)
-- END FEATURE: WhatevrStackTracker.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrStackTracker_options.lua
local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel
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
  slot:SetHighlightAtlas("UI-HUD-ActionBar-IconFrame-Mouseover", "ADD")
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
  return core.SettingsHelpers:AddCheckbox(category, id, label, defaultValue, getter, setter, tooltip)
end

function tracker:AddSettings(category, parentInitializer)
  if not category
    or not core.SettingsHelpers:CanRegister(
      "RegisterProxySetting", "CreateCheckbox", "CreateDropdown", "CreateElementInitializer", "CreateControlTextContainer"
    )
    or not SettingsPanel
    or not SettingsPanel.GetLayout then return end

  self:SetSettingsCategory(category)
  local layout = SettingsPanel:GetLayout(category)
  core.SettingsHelpers:AddHeader(category, "Display")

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

  local scopeSetting = core.SettingsHelpers:RegisterProxy(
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
    or not core.SettingsHelpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox", "RegisterAddOnCategory"
    ) then return settingsRegistered == true end
  local rootCategory=core.GetRootCategory and core:GetRootCategory()
  if not rootCategory then return false end

  local category=Settings.RegisterVerticalLayoutSubcategory(rootCategory,"Stack Tracker")
  local definition=core.generalSettings and core.generalSettings.WHATEVROCD_FEATURE_STACKTRACKER
  local enableInitializer
  if definition then
    enableInitializer=core.SettingsHelpers:AddCheckbox(
      category,definition.id,definition.label,definition.default,definition.get,definition.set,definition.tooltip
    )
  end
  self:AddSettings(category,enableInitializer)
  Settings.RegisterAddOnCategory(category)
  settingsRegistered=true
  return true
end
-- END FEATURE: WhatevrStackTracker_options.lua
  end
  InitializeFeature(...)
end
