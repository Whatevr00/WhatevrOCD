local addonName, core = ...

local defaults = {
  enabled = true,
  warbandEnabled = true,
  items = {},
  warbandItems = {},
}

local warbankManager
local bankOpen = false

local function normalizeItemSet(items)
  for itemID, selected in pairs(items) do
    local numericID = tonumber(itemID)
    if not numericID or numericID < 1 or selected ~= true then
      items[itemID] = nil
    elseif numericID ~= itemID then
      items[itemID] = nil
      items[numericID] = true
    end
  end
end

local function ensureDB()
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.autoBankDeposit = WhatevrOCDDB.autoBankDeposit or {}

  local db = WhatevrOCDDB.autoBankDeposit
  if type(db.enabled) ~= "boolean" then
    db.enabled = defaults.enabled
  end
  if type(db.warbandEnabled) ~= "boolean" then
    db.warbandEnabled = defaults.warbandEnabled
  end
  if type(db.items) ~= "table" then
    db.items = {}
  end
  if type(db.warbandItems) ~= "table" then
    db.warbandItems = {}
  end

  db.autoDepositEarmarked = nil
  normalizeItemSet(db.items)
  normalizeItemSet(db.warbandItems)
  for itemID in pairs(db.warbandItems) do
    db.items[itemID] = nil
  end

  return db
end

local function getItemID(value)
  if type(value) == "number" then
    return value > 0 and math.floor(value) or nil
  end
  if type(value) ~= "string" then
    return nil
  end

  local itemID = value:match("|Hitem:(%d+):") or value:match("item:(%d+)") or value:match("^%s*(%d+)%s*$")
  itemID = tonumber(itemID)
  return itemID and itemID > 0 and itemID or nil
end

local function getItemDisplay(itemID)
  local item = Item and Item:CreateFromItemID(itemID)
  local name = (item and item:GetItemName()) or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID))
  local icon = (item and item:GetItemIcon()) or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID))
  return name or ("Item " .. itemID), icon or 134400
end

local function refreshSettingsPanel()
  if warbankManager and warbankManager.Refresh then
    warbankManager:Refresh()
  end
end

local function addItem(itemID, destination)
  itemID = getItemID(itemID)
  if not itemID then
    return false
  end

  local db = ensureDB()
  if destination == "warband" then
    db.items[itemID] = nil
    db.warbandItems[itemID] = true
  else
    db.warbandItems[itemID] = nil
    db.items[itemID] = true
  end

  if C_Item and C_Item.RequestLoadItemDataByID then
    C_Item.RequestLoadItemDataByID(itemID)
  end
  refreshSettingsPanel()
  return true
end

local function addHeader(category, text)
  if SettingsPanel and SettingsPanel.GetLayout and type(CreateSettingsListSectionHeaderInitializer) == "function" then
    SettingsPanel:GetLayout(category):AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
  end
end

local function createBankItemList(parent, titleText, destination, leftAnchor)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetPoint("TOPLEFT", leftAnchor, "BOTTOMLEFT", 0, -22)
  holder:SetSize(330, 330)

  local title = holder:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  title:SetPoint("TOPLEFT")
  title:SetText(titleText)

  local input = CreateFrame("EditBox", nil, holder, "InputBoxTemplate")
  input:SetSize(220, 28)
  input:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 5, -7)
  input:SetAutoFocus(false)
  input:SetMaxLetters(255)
  input:SetTextInsets(6, 6, 0, 0)
  input:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
  end)

  local addButton = CreateFrame("Button", nil, holder, "UIPanelButtonTemplate")
  addButton:SetSize(82, 24)
  addButton:SetPoint("LEFT", input, "RIGHT", 8, 0)
  addButton:SetText("Add Item")

  local feedback = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  feedback:SetPoint("TOPLEFT", input, "BOTTOMLEFT", -4, -3)
  feedback:SetText("Drag an item here or enter an item ID/link.")

  local scroll = CreateFrame("ScrollFrame", nil, holder, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", feedback, "BOTTOMLEFT", 0, -8)
  scroll:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -26, 0)

  local list = CreateFrame("Frame", nil, scroll)
  list:SetSize(1, 1)
  scroll:SetScrollChild(list)
  scroll:SetScript("OnSizeChanged", function(_, width)
    list:SetWidth(math.max(1, width))
  end)

  local rows = {}
  local emptyText = list:CreateFontString(nil, "ARTWORK", "GameFontDisable")
  emptyText:SetPoint("TOPLEFT", 4, -4)
  emptyText:SetText("No items assigned.")

  local function submit(value)
    if addItem(value, destination) then
      input:SetText("")
      input:ClearFocus()
      feedback:SetText("|cff80ff80Item assigned.|r")
    else
      feedback:SetText("|cffff6060Enter a valid item ID or item link.|r")
    end
  end

  local function receiveItem()
    local cursorType, itemID, itemLink = GetCursorInfo()
    if cursorType == "item" and addItem(itemLink or itemID, destination) then
      ClearCursor()
      input:SetText("")
      feedback:SetText("|cff80ff80Item assigned.|r")
    end
  end

  input:SetScript("OnEnterPressed", function(self)
    submit(self:GetText())
  end)
  input:SetScript("OnReceiveDrag", receiveItem)
  addButton:SetScript("OnClick", function()
    submit(input:GetText())
  end)
  addButton:SetScript("OnReceiveDrag", receiveItem)

  local function acquireRow(index)
    if rows[index] then
      return rows[index]
    end

    local row = CreateFrame("Frame", nil, list)
    row:SetHeight(34)
    row:SetPoint("LEFT")
    row:SetPoint("RIGHT")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(28, 28)
    row.icon:SetPoint("LEFT", 2, 0)

    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetJustifyH("LEFT")

    row.remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.remove:SetSize(64, 22)
    row.remove:SetPoint("RIGHT", -2, 0)
    row.remove:SetText("Remove")
    row.name:SetPoint("RIGHT", row.remove, "LEFT", -6, 0)

    rows[index] = row
    return row
  end

  function holder:Refresh()
    local db = ensureDB()
    local source = destination == "warband" and db.warbandItems or db.items
    local itemIDs = {}
    for itemID, selected in pairs(source) do
      if selected == true then
        itemIDs[#itemIDs + 1] = itemID
      end
    end
    table.sort(itemIDs, function(left, right)
      local leftName = getItemDisplay(left)
      local rightName = getItemDisplay(right)
      return leftName < rightName
    end)

    for _, row in ipairs(rows) do
      row:Hide()
    end
    emptyText:SetShown(#itemIDs == 0)
    list:SetHeight(math.max(1, #itemIDs * 36))

    for index, itemID in ipairs(itemIDs) do
      local row = acquireRow(index)
      local name, icon = getItemDisplay(itemID)
      row:SetPoint("TOP", 0, -((index - 1) * 36))
      row.icon:SetTexture(icon)
      row.name:SetText(name .. " |cff888888(" .. itemID .. ")|r")
      row.remove:SetScript("OnClick", function()
        local db = ensureDB()
        local currentSource = destination == "warband" and db.warbandItems or db.items
        currentSource[itemID] = nil
        refreshSettingsPanel()
      end)
      row:Show()
    end
  end

  return holder
end

local function createWarbankManager()
  if warbankManager then
    return warbankManager
  end

  local frame = CreateFrame("Frame", "WhatevrOCD_WarbankManager", UIParent, "ButtonFrameTemplate")
  warbankManager = frame
  frame:Hide()
  frame:SetSize(730, 500)
  frame:SetPoint("CENTER")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetTitle("Warbank Manager")

  if ButtonFrameTemplate_HidePortrait then
    ButtonFrameTemplate_HidePortrait(frame)
  end
  if ButtonFrameTemplate_HideButtonBar then
    ButtonFrameTemplate_HideButtonBar(frame)
  end
  if frame.Inset then
    frame.Inset:Hide()
  end

  frame:SetScript("OnDragStart", function(self)
    self:StartMoving()
  end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
  end)
  frame.CloseButton:SetScript("OnClick", function(self)
    self:GetParent():Hide()
  end)
  table.insert(UISpecialFrames, frame:GetName())

  local description = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  description:SetPoint("TOPLEFT", 24, -48)
  description:SetPoint("RIGHT", frame, "RIGHT", -24, 0)
  description:SetJustifyH("LEFT")
  description:SetText("Assign items to your personal bank or warband bank. Adding an item to the other list moves its destination.")

  frame.personalList = createBankItemList(frame, "Personal bank items", "personal", description)
  frame.warbandList = createBankItemList(frame, "Warband bank items", "warband", description)
  frame.warbandList:ClearAllPoints()
  frame.warbandList:SetPoint("TOPLEFT", frame.personalList, "TOPRIGHT", 28, 0)

  function frame:Refresh()
    self.personalList:Refresh()
    self.warbandList:Refresh()
  end

  frame:SetScript("OnShow", function(self)
    self:Refresh()
  end)

  return frame
end

local function showWarbankManager()
  local frame = createWarbankManager()
  frame:Show()
  frame:Raise()
end

local function createSettingsPanel()
  if not Settings
    or not Settings.RegisterVerticalLayoutSubcategory
    or not Settings.RegisterProxySetting
    or not Settings.CreateCheckbox
    or not Settings.CreateElementInitializer
    or not Settings.RegisterAddOnCategory then
    return
  end

  local rootCategory = core and core.GetRootCategory and core:GetRootCategory() or nil
  if not rootCategory then
    return
  end

  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Warbank Manager")

  addHeader(category, "Automatic Deposits")

  local personalSetting = Settings.RegisterProxySetting(
    category,
    "WHATEVROCD_WARBANK_PERSONAL_ENABLED",
    Settings.VarType.Boolean,
    "Auto-deposit Personal Bank Items",
    Settings.Default.True,
    function()
      return ensureDB().enabled == true
    end,
    function(value)
      ensureDB().enabled = value == true
    end
  )
  Settings.CreateCheckbox(category, personalSetting, "Automatically deposits configured personal-bank items when the bank opens.")

  local warbandSetting = Settings.RegisterProxySetting(
    category,
    "WHATEVROCD_WARBANK_WARBAND_ENABLED",
    Settings.VarType.Boolean,
    "Auto-deposit Warband Bank Items",
    Settings.Default.True,
    function()
      return ensureDB().warbandEnabled == true
    end,
    function(value)
      ensureDB().warbandEnabled = value == true
    end
  )
  Settings.CreateCheckbox(category, warbandSetting, "Automatically deposits configured warband-bank items when the bank opens.")

  addHeader(category, "Item Assignments")

  local managerInitializer = Settings.CreateElementInitializer("WhatevrOCDWarbankInputSettingsTemplate", {})
  function managerInitializer:GetExtent()
    return 54
  end
  function managerInitializer:InitFrame(frame)
    if frame.__whatevrOCDManagerInitialized then
      return
    end
    frame.__whatevrOCDManagerInitialized = true

    local manageButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    manageButton:SetSize(180, 24)
    manageButton:SetPoint("TOPLEFT", 16, -4)
    manageButton:SetText("Manage Bank Items")
    manageButton:SetScript("OnClick", showWarbankManager)

    local hint = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("LEFT", manageButton, "RIGHT", 12, 0)
    hint:SetText("You can also open the item manager with /what warbank.")
  end
  SettingsPanel:GetLayout(category):AddInitializer(managerInitializer)

  -- Item assignments are managed in the dedicated /what warbank window.

  local itemDataFrame = CreateFrame("Frame")
  itemDataFrame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
  itemDataFrame:SetScript("OnEvent", function()
    if warbankManager and warbankManager:IsShown() then
      warbankManager:Refresh()
    end
  end)

  Settings.RegisterAddOnCategory(category)
end

local function getSourceBags()
  local sourceBags = {}
  local seen = {}
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    sourceBags[#sourceBags + 1] = bag
    seen[bag] = true
  end
  local reagentBag = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  if reagentBag and not seen[reagentBag] then
    sourceBags[#sourceBags + 1] = reagentBag
  end
  return sourceBags
end

local function getBankBags(bankType)
  local bankBags = {}
  if not (Enum and Enum.BagIndex and Enum.BankType) then
    return bankBags
  end

  if bankType == Enum.BankType.Account and Enum.BagIndex.AccountBankTab_1 then
    for index = 1, 5 do
      local bag = Enum.BagIndex["AccountBankTab_" .. index]
      if bag then
        bankBags[#bankBags + 1] = bag
      end
    end
  elseif bankType == Enum.BankType.Character and Enum.BagIndex.CharacterBankTab_1 then
    for index = 1, 6 do
      local bag = Enum.BagIndex["CharacterBankTab_" .. index]
      if bag then
        bankBags[#bankBags + 1] = bag
      end
    end
  elseif bankType == Enum.BankType.Character and Enum.BagIndex.Bank then
    bankBags[1] = Enum.BagIndex.Bank
  end
  return bankBags
end

local function isItemAllowedInBank(bankType, bag, slot)
  if not C_Bank
    or not C_Bank.IsItemAllowedInBankType
    or not ItemLocation
    or not ItemLocation.CreateFromBagAndSlot then
    return true
  end

  local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
  local succeeded, allowed = pcall(C_Bank.IsItemAllowedInBankType, bankType, location)
  return not succeeded or allowed == true
end

local function depositConfiguredItems(itemSet, bankType, bankLabel, onComplete)
  local function finish()
    if onComplete then
      onComplete()
    end
  end

  if not bankOpen
    or InCombatLockdown()
    or not bankType
    or not C_Container
    or not C_Container.GetContainerNumSlots then
    finish()
    return
  end

  if C_Bank and C_Bank.FetchBankLockedReason and C_Bank.FetchBankLockedReason(bankType) then
    UIErrorsFrame:AddMessage("Warbank Manager skipped: " .. bankLabel .. " is unavailable.", 1, 0.1, 0.1, 1)
    finish()
    return
  end

  local bankBags = getBankBags(bankType)
  if #bankBags == 0 then
    finish()
    return
  end

  local queuedSlots = {}
  for _, bag in ipairs(getSourceBags()) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info
        and info.itemID
        and itemSet[info.itemID]
        and isItemAllowedInBank(bankType, bag, slot) then
        queuedSlots[#queuedSlots + 1] = { bag = bag, slot = slot, itemID = info.itemID }
      end
    end
  end

  local function findBankTarget(itemID)
    local emptyBag, emptySlot
    local maxStack = C_Item and C_Item.GetItemMaxStackSizeByID and C_Item.GetItemMaxStackSizeByID(itemID)

    for _, bag in ipairs(bankBags) do
      for slot = 1, C_Container.GetContainerNumSlots(bag) do
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then
          if maxStack and info.itemID == itemID and info.stackCount < maxStack and not info.isLocked then
            return bag, slot
          end
        elseif not emptyBag then
          emptyBag, emptySlot = bag, slot
        end
      end
    end

    return emptyBag, emptySlot
  end

  local index = 1
  local lockedRetries = 0
  local transferRetries = 0
  local function depositNext()
    if not bankOpen then
      finish()
      return
    end

    local queued = queuedSlots[index]
    if not queued then
      finish()
      return
    end

    local info = C_Container.GetContainerItemInfo(queued.bag, queued.slot)
    if info and info.itemID == queued.itemID and itemSet[info.itemID] then
      if info.isLocked then
        lockedRetries = lockedRetries + 1
        if lockedRetries <= 20 then
          C_Timer.After(0.05, depositNext)
          return
        end
      else
        local targetBag, targetSlot = findBankTarget(info.itemID)
        if targetBag then
          C_Container.PickupContainerItem(queued.bag, queued.slot)
          C_Container.PickupContainerItem(targetBag, targetSlot)
          ClearCursor()
          transferRetries = transferRetries + 1
          if transferRetries <= 20 then
            C_Timer.After(0.05, depositNext)
            return
          end
        else
          UIErrorsFrame:AddMessage("Warbank Manager stopped: " .. bankLabel .. " is full.", 1, 0.1, 0.1, 1)
          finish()
          return
        end
      end
    end

    index = index + 1
    lockedRetries = 0
    transferRetries = 0
    C_Timer.After(0.05, depositNext)
  end

  depositNext()
end

local function runConfiguredDeposits()
  local db = ensureDB()
  local tasks = {}
  local characterBank = Enum and Enum.BankType and Enum.BankType.Character
  local warbandBank = Enum and Enum.BankType and Enum.BankType.Account

  if db.enabled and next(db.items) then
    tasks[#tasks + 1] = {
      itemSet = db.items,
      bankType = characterBank,
      label = "your personal bank",
    }
  end
  if db.warbandEnabled and next(db.warbandItems) then
    tasks[#tasks + 1] = {
      itemSet = db.warbandItems,
      bankType = warbandBank,
      label = "your warband bank",
    }
  end

  local index = 0
  local function runNext()
    index = index + 1
    local task = tasks[index]
    if task then
      depositConfiguredItems(task.itemSet, task.bankType, task.label, runNext)
    end
  end
  runNext()
end

local function enableAutoDeposit()
  local eventFrame = CreateFrame("Frame")
  eventFrame:RegisterEvent("BANKFRAME_OPENED")
  eventFrame:RegisterEvent("BANKFRAME_CLOSED")
  eventFrame:SetScript("OnEvent", function(_, event)
    bankOpen = event == "BANKFRAME_OPENED"
    if bankOpen then
      C_Timer.After(0.1, runConfiguredDeposits)
    end
  end)
end

local module = {
  id = "autoBankDeposit",
  name = "Warbank Manager",
  description = "Moves selected items from your bags into your personal or warband bank when it opens.",
  defaultEnabled = true,
}

function module:OnEnable()
  ensureDB()
  createSettingsPanel()
  enableAutoDeposit()
  if core and type(core.RegisterSlashSubcommand) == "function" then
    core:RegisterSlashSubcommand("warbank", showWarbankManager)
  end
end

if core and type(core.RegisterModule) == "function" then
  core:RegisterModule(module.id, module)
else
  local startup = CreateFrame("Frame")
  startup:RegisterEvent("ADDON_LOADED")
  startup:SetScript("OnEvent", function(_, _, loadedAddon)
    if loadedAddon == addonName then
      module:OnEnable()
    end
  end)
end
