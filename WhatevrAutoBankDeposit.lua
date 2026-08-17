local addonName, core = ...

local defaults = {
  enabled = true,
  warbandEnabled = true,
  items = {},
  warbandItems = {},
}

local warbankManager
local bankListDialog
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
  if type(db.warbandItems) ~= "table" then
    db.warbandItems = {}
  end

  if type(db.legacyPersonalItems) ~= "table" then
    db.legacyPersonalItems = type(db.items) == "table" and db.items or {}
  end
  db.items = nil

  WhatevrOCDCharDB = WhatevrOCDCharDB or {}
  if type(WhatevrOCDCharDB.autoBankDeposit) ~= "table" then
    WhatevrOCDCharDB.autoBankDeposit = {}
  end
  local charDB = WhatevrOCDCharDB.autoBankDeposit
  if type(charDB.items) ~= "table" then
    charDB.items = {}
  end

  db.autoDepositEarmarked = nil
  normalizeItemSet(db.legacyPersonalItems)
  normalizeItemSet(db.warbandItems)
  normalizeItemSet(charDB.items)

  if charDB.accountItemsMigrated ~= true then
    for itemID in pairs(db.legacyPersonalItems) do
      if not db.warbandItems[itemID] then
        charDB.items[itemID] = true
      end
    end
    charDB.accountItemsMigrated = true
  end

  for itemID in pairs(db.warbandItems) do
    charDB.items[itemID] = nil
  end

  return db, charDB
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
  local name, itemLink, icon
  if C_Item and C_Item.GetItemInfo then
    name, itemLink, _, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemID)
  end
  name = name or (item and item:GetItemName()) or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID))
  itemLink = itemLink or (item and item.GetItemLink and item:GetItemLink())
  icon = icon or (item and item:GetItemIcon()) or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID))
  return name or ("Item " .. itemID), icon or 134400, itemLink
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

  local db, charDB = ensureDB()
  if destination == "warband" then
    charDB.items[itemID] = nil
    db.warbandItems[itemID] = true
  else
    db.warbandItems[itemID] = nil
    charDB.items[itemID] = true
  end

  if C_Item and C_Item.RequestLoadItemDataByID then
    C_Item.RequestLoadItemDataByID(itemID)
  end
  refreshSettingsPanel()
  return true
end

local function addHeader(category, text)
  if not (SettingsPanel and SettingsPanel.GetLayout) then
    return
  end

  local layout = SettingsPanel:GetLayout(category)
  if type(CreateSettingsListSectionHeaderInitializer) == "function" then
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
  elseif type(CreateSettingsListHeaderInitializer) == "function" then
    layout:AddInitializer(CreateSettingsListHeaderInitializer(text))
  end
end

local function createBankItemList(parent, titleText, destination)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(330, 330)

  local title = holder:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT")
  title:SetText(titleText)

  local syncNote = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  syncNote:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
  syncNote:SetTextColor(0.56, 0.72, 0.56)
  syncNote:SetText(destination == "warband" and "List synced across Warband." or "List saved as Character only.")

  local input = CreateFrame("EditBox", nil, holder, "InputBoxTemplate")
  input:SetSize(220, 28)
  input:SetPoint("TOPLEFT", syncNote, "BOTTOMLEFT", 5, -7)
  input:SetAutoFocus(false)
  input:SetMaxLetters(255)
  input:SetTextInsets(6, 6, 0, 0)
  input:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
  end)

  local addButton = CreateFrame("Button", nil, holder, "SharedButtonTemplate")
  addButton:SetSize(82, 24)
  addButton:SetPoint("LEFT", input, "RIGHT", 8, 0)
  addButton:SetText("Add Item")

  local feedback = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  feedback:SetPoint("TOPLEFT", input, "BOTTOMLEFT", -4, -3)
  feedback:SetText("Drag an item here or enter an item ID/link.")

  local inset = CreateFrame("Frame", nil, holder, "InsetFrameTemplate")
  inset:SetPoint("TOPLEFT", feedback, "BOTTOMLEFT", 0, -8)
  inset:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)

  local scrollBox = CreateFrame("Frame", nil, inset, "WowScrollBoxList")
  scrollBox:SetPoint("TOPLEFT", 6, -6)
  scrollBox:SetPoint("BOTTOMRIGHT", -22, 6)

  local scrollBar = CreateFrame("EventFrame", nil, inset, "MinimalScrollBar")
  scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 5, 0)
  scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 5, 0)

  local emptyText = inset:CreateFontString(nil, "ARTWORK", "GameFontDisable")
  emptyText:SetPoint("CENTER")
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
  inset:EnableMouse(true)
  inset:SetScript("OnReceiveDrag", receiveItem)
  scrollBox:EnableMouse(true)
  scrollBox:SetScript("OnReceiveDrag", receiveItem)

  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(36)
  view:SetElementInitializer("Button", function(row, elementData)
    if not row.initialized then
      row.initialized = true
      row:RegisterForClicks("LeftButtonUp")
      row:SetScript("OnReceiveDrag", receiveItem)
      if row.SetHighlightAtlas then
        row:SetHighlightAtlas("auctionhouse-ui-row-highlight")
      else
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      end
      row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.itemLink then
          GameTooltip:SetHyperlink(self.itemLink)
        elseif self.itemID and GameTooltip.SetItemByID then
          GameTooltip:SetItemByID(self.itemID)
        end
        GameTooltip:Show()
      end)
      row:SetScript("OnLeave", function()
        GameTooltip:Hide()
      end)
      row:SetScript("OnClick", function(self)
        if IsShiftKeyDown() and self.itemLink and ChatEdit_InsertLink then
          ChatEdit_InsertLink(self.itemLink)
        end
      end)

      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(28, 28)
      row.icon:SetPoint("LEFT", 2, 0)

      row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
      row.name:SetJustifyH("LEFT")
      row.name:SetWordWrap(false)

      row.remove = CreateFrame("Button", nil, row, "SharedButtonTemplate")
      row.remove:SetSize(64, 22)
      row.remove:SetPoint("RIGHT", -2, 0)
      row.remove:SetText("Remove")
      row.name:SetPoint("RIGHT", row.remove, "LEFT", -6, 0)
      row.remove:SetScript("OnReceiveDrag", receiveItem)
      row.remove:SetScript("OnClick", function()
        local db, charDB = ensureDB()
        local source = destination == "warband" and db.warbandItems or charDB.items
        source[row.itemID] = nil
        refreshSettingsPanel()
      end)
    end

    row.itemID = elementData.itemID
    row.itemLink = elementData.itemLink
    row.icon:SetTexture(elementData.icon)
    row.name:SetText(elementData.itemLink or (elementData.name .. " |cff888888(" .. elementData.itemID .. ")|r"))
  end)

  ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
  if ScrollUtil.AddManagedScrollBarVisibilityBehavior then
    ScrollUtil.AddManagedScrollBarVisibilityBehavior(scrollBox, scrollBar)
  end

  function holder:Refresh()
    local db, charDB = ensureDB()
    local source = destination == "warband" and db.warbandItems or charDB.items
    local entries = {}
    for itemID, selected in pairs(source) do
      if selected == true then
        local name, icon, itemLink = getItemDisplay(itemID)
        entries[#entries + 1] = {
          itemID = itemID,
          name = name,
          icon = icon,
          itemLink = itemLink,
        }
      end
    end
    table.sort(entries, function(left, right)
      return left.name < right.name
    end)

    emptyText:SetShown(#entries == 0)
    scrollBox:SetDataProvider(CreateDataProvider(entries), true)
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
  description:SetPoint("BOTTOMLEFT", 24, 18)
  description:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -24, 18)
  description:SetJustifyH("LEFT")
  description:SetText("Add an item to one list only; adding it to the other list moves its destination. Items are deposited automatically when that bank is open.")

  frame.warbandList = createBankItemList(frame, "Warband Deposits", "warband")
  frame.warbandList:SetPoint("TOPLEFT", frame, "TOPLEFT", 24, -52)
  frame.warbandList:SetPoint("BOTTOMLEFT", description, "TOPLEFT", 0, 14)
  frame.personalList = createBankItemList(frame, "Personal Deposits", "personal")
  frame.personalList:ClearAllPoints()
  frame.personalList:SetPoint("TOPLEFT", frame.warbandList, "TOPRIGHT", 28, 0)
  frame.personalList:SetPoint("BOTTOMLEFT", frame.warbandList, "BOTTOMRIGHT", 28, 0)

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

local function toggleWarbankManager()
  local frame = createWarbankManager()
  if frame:IsShown() then
    frame:Hide()
  else
    frame:Show()
    frame:Raise()
  end
end

local function createBankListDialog()
  if bankListDialog then
    return bankListDialog
  end

  local frame = CreateFrame("Frame", "WhatevrOCD_WarbankListTransfer", UIParent, "ButtonFrameTemplate")
  bankListDialog = frame
  frame:Hide()
  frame:SetSize(430, 390)
  frame:SetPoint("CENTER")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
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

  local instructions = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  instructions:SetPoint("TOPLEFT", 24, -52)
  frame.instructions = instructions

  local inset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
  inset:SetPoint("TOPLEFT", instructions, "BOTTOMLEFT", 0, -10)
  inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -24, 54)

  local scrollFrame = CreateFrame("ScrollFrame", nil, inset, "InputScrollFrameTemplate")
  scrollFrame.hideCharCount = true
  scrollFrame:SetPoint("TOPLEFT", 8, -8)
  scrollFrame:SetPoint("BOTTOMRIGHT", -8, 8)
  if scrollFrame.CharCount then
    scrollFrame.CharCount:Hide()
  end
  local editBox = scrollFrame.EditBox
  editBox:SetAutoFocus(false)
  editBox:SetMultiLine(true)
  editBox:SetFontObject(ChatFontNormal)
  editBox:SetScript("OnEscapePressed", function()
    frame:Hide()
  end)
  frame.editBox = editBox

  local selectAll = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
  selectAll:SetSize(110, 24)
  selectAll:SetPoint("BOTTOMRIGHT", -24, 20)
  selectAll:SetText("Select All")
  selectAll:SetScript("OnClick", function()
    editBox:SetFocus()
    editBox:HighlightText()
  end)

  local action = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
  action:SetSize(110, 24)
  action:SetPoint("BOTTOMLEFT", 24, 20)
  action:SetText("Import List")
  action:SetScript("OnClick", function()
    if frame.OnPrimaryAction then
      frame:OnPrimaryAction()
    end
  end)
  action:Hide()
  frame.actionButton = action

  return frame
end

local function getBankItemSet(scope)
  local db, charDB = ensureDB()
  if scope == "personal" then
    return charDB.items, db.warbandItems
  end
  return db.warbandItems, charDB.items
end

local function showExportList(scope)
  local source = getBankItemSet(scope)
  local itemIDs = {}
  for itemID, selected in pairs(source) do
    if selected == true then
      itemIDs[#itemIDs + 1] = itemID
    end
  end
  table.sort(itemIDs)

  local frame = createBankListDialog()
  frame:SetTitle(scope == "personal" and "Export Personal List" or "Export Warband List")
  frame.instructions:SetText("One item ID per line. Press Ctrl+C to copy the selected list.")
  frame.OnPrimaryAction = nil
  frame.actionButton:Hide()
  frame.editBox:SetText(table.concat(itemIDs, "\n"))
  frame:Show()
  frame:Raise()
  frame.editBox:SetFocus()
  frame.editBox:HighlightText()
end

local function importItemList(text, scope)
  local destination, other = getBankItemSet(scope)
  local imported = {}
  local invalidLines = 0

  for line in text:gmatch("[^\r\n]+") do
    local itemID = getItemID(line)
    if itemID then
      imported[itemID] = true
    elseif line:match("%S") then
      invalidLines = invalidLines + 1
    end
  end

  local importedCount = 0
  for itemID in pairs(imported) do
    destination[itemID] = true
    other[itemID] = nil
    importedCount = importedCount + 1
    if C_Item and C_Item.RequestLoadItemDataByID then
      C_Item.RequestLoadItemDataByID(itemID)
    end
  end

  if importedCount > 0 then
    refreshSettingsPanel()
  end
  return importedCount, invalidLines
end

local function showImportList(scope)
  local frame = createBankListDialog()
  frame:SetTitle(scope == "personal" and "Import Personal List" or "Import Warband List")
  frame.instructions:SetText("Paste one item ID or item link per line, then click Import List.")
  frame.editBox:SetText("")
  frame.actionButton:Show()
  frame.OnPrimaryAction = function(self)
    local importedCount, invalidLines = importItemList(self.editBox:GetText(), scope)
    if importedCount == 0 then
      self.instructions:SetText("|cffff6060No valid item IDs or item links were found.|r")
    elseif invalidLines > 0 then
      self.instructions:SetText("|cff80ff80Imported " .. importedCount .. " item(s).|r |cffffcc00Skipped " .. invalidLines .. " invalid line(s).|r")
    else
      self.instructions:SetText("|cff80ff80Imported " .. importedCount .. " item(s).|r")
    end
  end
  frame:Show()
  frame:Raise()
  frame.editBox:SetFocus()
end

WhatevrOCD_WarbankSettingsButtonsMixin = {}

local function layoutWarbankSettingsButtons(row, width)
  width = tonumber(width) or row:GetWidth()
  if not width or width <= 0 then
    return
  end

  local columnWidth = math.max(120, (width - 48) / 2)

  row.LeftButton:ClearAllPoints()
  row.LeftButton:SetPoint("LEFT", row, "LEFT", 16, 0)
  row.LeftButton:SetSize(columnWidth, 30)

  row.RightButton:ClearAllPoints()
  row.RightButton:SetPoint("RIGHT", row, "RIGHT", -16, 0)
  row.RightButton:SetSize(columnWidth, 30)

  row.Hint:ClearAllPoints()
  row.Hint:SetPoint("LEFT", row, "CENTER", 12, 0)
  row.Hint:SetPoint("RIGHT", row, "RIGHT", -16, 0)
end

function WhatevrOCD_WarbankSettingsButtonsMixin:Init(initializer)
  local data = initializer:GetData()
  self.LeftButton:SetText(data.leftText or "")
  self.LeftButton:SetScript("OnClick", data.leftCallback)
  self.LeftButton:SetShown(data.leftText ~= nil)
  self.RightButton:SetText(data.rightText or "")
  self.RightButton:SetScript("OnClick", data.rightCallback)
  self.RightButton:SetShown(data.rightText ~= nil)
  self.Hint:SetText(data.hint or "")
  self.Hint:SetShown(data.hint ~= nil)

  if not self.warbankLayoutHooked then
    self:HookScript("OnSizeChanged", layoutWarbankSettingsButtons)
    self.warbankLayoutHooked = true
  end
  layoutWarbankSettingsButtons(self)
end

local function createSettingsPanel()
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

  local rootCategory = core and core.GetRootCategory and core:GetRootCategory() or nil
  if not rootCategory then
    return
  end

  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Warbank Manager")
  local layout = SettingsPanel:GetLayout(category)

  local function addButtonRow(data)
    local initializer = Settings.CreateElementInitializer("WhatevrOCD_WarbankSettingsButtonsTemplate", data)
    function initializer:GetExtent()
      return 38
    end
    layout:AddInitializer(initializer)
  end

  addHeader(category, "General")
  addButtonRow({
    leftText = "Manage Bank Items",
    leftCallback = showWarbankManager,
    hint = "You can also open the item manager with /what warbank.",
  })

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

  addHeader(category, "Manage Lists")
  addButtonRow({
    leftText = "Export Warband List",
    leftCallback = function()
      showExportList("warband")
    end,
    rightText = "Import Warband List",
    rightCallback = function()
      showImportList("warband")
    end,
  })
  addButtonRow({
    leftText = "Export Personal List",
    leftCallback = function()
      showExportList("personal")
    end,
    rightText = "Import Personal List",
    rightCallback = function()
      showImportList("personal")
    end,
  })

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
  local db, charDB = ensureDB()
  local tasks = {}
  local characterBank = Enum and Enum.BankType and Enum.BankType.Character
  local warbandBank = Enum and Enum.BankType and Enum.BankType.Account

  if db.enabled and next(charDB.items) then
    tasks[#tasks + 1] = {
      itemSet = charDB.items,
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
    core:RegisterSlashSubcommand("warbank", toggleWarbankManager)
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
