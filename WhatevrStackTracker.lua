local _, core = ...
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

local function GetDatabase()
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
  db.trackedItemID = itemID and itemID > 0 and itemID == math.floor(itemID) and itemID or nil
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
  Masque = LibStub("Masque", true)
  if Masque then masqueGroup = Masque:Group("WhatevrOCD", "Stack Tracker") end
end

local function GetCountScopeLabel()
  local scope = GetDatabase().countScope
  if scope == "bags" then return "Bags only" end
  if scope == "all" then return "All storage, including Warband bank" end
  return "Bags, character bank, and reagent bank"
end

local function GetItemCountForScope()
  if not trackedItemID then return 0 end
  local scope = GetDatabase().countScope
  local includeBank = scope ~= "bags"
  local includeReagentBank = scope ~= "bags"
  local includeAccountBank = scope == "all"
  return C_Item.GetItemCount(trackedItemID, includeBank, false, includeReagentBank, includeAccountBank) or 0
end

local function CreateFloatText()
  if floatText then return end
  floatText = CreateFrame("Frame", nil, UIParent)
  floatText:SetSize(100, 40)
  floatText.text = floatText:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  floatText.text:SetPoint("CENTER")
  floatText.text:SetTextColor(0, 1, 0)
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
  floatText.anim:SetScript("OnFinished", function() floatText:Hide() end)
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
  button = CreateFrame("Button", "WhatevrOCDStackTrackerButton", UIParent)
  button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
  button:SetMovable(true)
  button:SetClampedToScreen(true)
  button:RegisterForDrag("LeftButton")

  local background = button:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetColorTexture(0, 0, 0, 0.85)
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", 3, -3)
  icon:SetPoint("BOTTOMRIGHT", -3, 3)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  button:SetNormalTexture("Interface\\Buttons\\UI-Quickslot2")
  local normal = button:GetNormalTexture()
  normal:ClearAllPoints()
  normal:SetAllPoints()
  button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  local highlight = button:GetHighlightTexture()
  highlight:ClearAllPoints()
  highlight:SetPoint("TOPLEFT", 3, -3)
  highlight:SetPoint("BOTTOMRIGHT", -3, 3)
  local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
  cooldown:SetAllPoints(icon)
  cooldown:SetDrawEdge(false)
  local count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  count:SetPoint("BOTTOMRIGHT", -3, 3)
  local font, _, flags = count:GetFont()
  count:SetFont(font, 24, flags)
  count:SetShadowColor(0, 0, 0)
  count:SetShadowOffset(1, -1)

  button.icon = icon
  button.cooldown = cooldown
  button.count = count
  button.normal = normal
  button:SetScript("OnEnter", ShowButtonTooltip)
  button:SetScript("OnLeave", HideTooltip)
  button:SetScript("OnDragStart", function(self)
    if IsShiftKeyDown() and not InCombatLockdown() then
      self.isMoving = true
      self:StartMoving()
    end
  end)
  button:SetScript("OnDragStop", function(self)
    if not self.isMoving then return end
    self.isMoving = nil
    self:StopMovingOrSizing()
    SaveButtonPosition()
  end)

  ApplyButtonPosition()
  tracker:ApplyCooldownNumberStyle()
  EnsureMasque()
  if masqueGroup then
    masqueGroup:AddButton(button, { Icon = icon, Cooldown = cooldown, Count = count, Normal = normal }, "Action")
    masqueGroup:ReSkin(true)
  end
  button:Hide()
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
  local startTime, duration, enableCooldownTimer = C_Item.GetItemCooldown(trackedItemID)
  if enableCooldownTimer and enableCooldownTimer ~= 0 and startTime and duration and duration > 0 then
    button.cooldown:SetCooldown(startTime, duration)
  else
    button.cooldown:SetCooldown(0, 0)
  end
end

local function RefreshItemMetadata(requestLoad)
  trackedItemName, trackedItemLink, trackedItemQuality, trackedItemIcon = nil, nil, nil, nil
  itemLoadFailed = false
  if not trackedItemID then
    UpdateIcon()
    return
  end
  local resolvedID, _, _, _, instantIcon = C_Item.GetItemInfoInstant(trackedItemID)
  if resolvedID then trackedItemIcon = instantIcon end
  trackedItemName, trackedItemLink, trackedItemQuality, _, _, _, _, _, _, trackedItemIcon = C_Item.GetItemInfo(trackedItemID)
  if not trackedItemIcon then trackedItemIcon = instantIcon or C_Item.GetItemIconByID(trackedItemID) end
  if requestLoad and not trackedItemName then C_Item.RequestLoadItemDataByID(tostring(trackedItemID)) end
  UpdateIcon()
end

local function UpdateCount(announce)
  if not trackedItemID then
    lastCount = nil
    UpdateCountText()
    return
  end
  local count = GetItemCountForScope()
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

  local resolvedID = C_Item.GetItemInfoInstant(itemID)
  if not resolvedID then return false end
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

local function HandleEvent(_, event, ...)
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
  initialized = true
  eventFrame = CreateFrame("Frame")
  eventFrame:SetScript("OnEvent", HandleEvent)
  trackedItemID = GetDatabase().trackedItemID
  RefreshItemMetadata(false)
  UpdateCount(false)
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
  self:SetRuntimeEnabled(value)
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
  tracker:SetRuntimeEnabled(false)
  UnregisterSlashCommand()
  if inventoryListenerRegistered then
    inventoryListenerRegistered = not core:UnregisterInventoryBatchListener("stackTracker", HandleInventoryBatch)
  end
end
core:RegisterModule(module.id, module)
