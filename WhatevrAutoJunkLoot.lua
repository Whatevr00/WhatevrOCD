local addonName, core = ...

local JUNK_PLUGIN_ID = "whatevrocd_auto_junk_loot"

local defaults = {
  enabled = true,
  showSummary = true,
  includeArtifactRelics = false,
  includeGreyItems = true,
  excludeEquipmentSets = true,
  excludeUnboundEquipment = true,
  addMerchantButton = true,
  itemLevelEnabled = false,
  itemLevelThreshold = 10,
  itemLevelMaxQuality = Enum and Enum.ItemQuality and Enum.ItemQuality.Uncommon or 2,
}

local merchantSession = 0
local pluginRegistered = false
local settingsPanel
local junkManager
local exportDialog
local accountDB
local characterDB
local merchantButton
local equipmentSetSlots = {}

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
  if accountDB and characterDB then
    return accountDB, characterDB
  end

  WhatevrOCDDB = WhatevrOCDDB or {}
  if type(WhatevrOCDDB.autoJunkLoot) ~= "table" then
    WhatevrOCDDB.autoJunkLoot = {}
  end

  local db = WhatevrOCDDB.autoJunkLoot
  if type(db.enabled) ~= "boolean" then
    db.enabled = defaults.enabled
  end
  if type(db.showSummary) ~= "boolean" then
    db.showSummary = defaults.showSummary
  end
  if type(db.includeArtifactRelics) ~= "boolean" then
    db.includeArtifactRelics = defaults.includeArtifactRelics
  end
  if type(db.includeGreyItems) ~= "boolean" then
    db.includeGreyItems = defaults.includeGreyItems
  end
  if type(db.excludeEquipmentSets) ~= "boolean" then
    db.excludeEquipmentSets = defaults.excludeEquipmentSets
  end
  if type(db.excludeUnboundEquipment) ~= "boolean" then
    db.excludeUnboundEquipment = defaults.excludeUnboundEquipment
  end
  if type(db.addMerchantButton) ~= "boolean" then
    db.addMerchantButton = defaults.addMerchantButton
  end
  if type(db.itemLevelEnabled) ~= "boolean" then
    db.itemLevelEnabled = defaults.itemLevelEnabled
  end
  if type(db.itemLevelThreshold) ~= "number" then
    db.itemLevelThreshold = defaults.itemLevelThreshold
  else
    db.itemLevelThreshold = math.min(200, math.max(10, math.floor(db.itemLevelThreshold)))
  end
  if type(db.itemLevelMaxQuality) ~= "number" or db.itemLevelMaxQuality < 0 or db.itemLevelMaxQuality > 5 then
    db.itemLevelMaxQuality = defaults.itemLevelMaxQuality
  end
  if type(db.items) ~= "table" then
    db.items = {}
  end
  normalizeItemSet(db.items)

  WhatevrOCDCharDB = WhatevrOCDCharDB or {}
  if type(WhatevrOCDCharDB.autoJunkLoot) ~= "table" then
    WhatevrOCDCharDB.autoJunkLoot = {}
  end
  local charDB = WhatevrOCDCharDB.autoJunkLoot
  if type(charDB.items) ~= "table" then
    charDB.items = {}
  end
  normalizeItemSet(charDB.items)

  accountDB = db
  characterDB = charDB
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

local function requestBaganatorRefresh()
  if Baganator and Baganator.API and type(Baganator.API.RequestItemButtonsRefresh) == "function" then
    Baganator.API.RequestItemButtonsRefresh()
  end
end

local function refreshSettingsPanel()
  if settingsPanel and settingsPanel.Refresh then
    settingsPanel:Refresh()
  end
  if junkManager and junkManager.Refresh then
    junkManager:Refresh()
  end
end

local function addItem(value, scope)
  local itemID = getItemID(value)
  if not itemID then
    return false
  end

  local db, charDB = ensureDB()
  if scope == "character" then
    db.items[itemID] = nil
    charDB.items[itemID] = true
  else
    charDB.items[itemID] = nil
    db.items[itemID] = true
  end

  if C_Item and C_Item.RequestLoadItemDataByID then
    C_Item.RequestLoadItemDataByID(itemID)
  end
  requestBaganatorRefresh()
  refreshSettingsPanel()
  return true
end

local function isEquipment(itemLink)
  if not itemLink or not C_Item or not C_Item.GetItemInfoInstant then
    return false
  end

  local _, _, _, equipLocation, _, classID = C_Item.GetItemInfoInstant(itemLink)
  local itemClass = Enum and Enum.ItemClass
  return equipLocation ~= nil and equipLocation ~= "" and itemClass and (
    classID == itemClass.Weapon
    or classID == itemClass.Armor
    or classID == itemClass.Profession
  )
end

local function getItemQuality(itemLink)
  if not itemLink or not C_Item or not C_Item.GetItemInfo then
    return nil
  end
  return select(3, C_Item.GetItemInfo(itemLink))
end

local function isArtifactRelic(itemLink)
  if not itemLink or not C_Item or not C_Item.GetItemInfoInstant then
    return false
  end

  local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemLink)
  return Enum and Enum.ItemClass and Enum.ItemGemSubclass
    and classID == Enum.ItemClass.Gem
    and subClassID == Enum.ItemGemSubclass.Artifactrelic
end

local function refreshEquipmentSetSlots()
  wipe(equipmentSetSlots)
  if not (C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs and C_EquipmentSet.GetItemLocations) then
    return
  end

  for _, setID in ipairs(C_EquipmentSet.GetEquipmentSetIDs()) do
    for _, packedLocation in pairs(C_EquipmentSet.GetItemLocations(setID)) do
      if packedLocation and packedLocation >= 0 and bit then
        local onPlayer = bit.band(packedLocation, ITEM_INVENTORY_LOCATION_PLAYER) ~= 0
        local inBags = bit.band(packedLocation, ITEM_INVENTORY_LOCATION_BAGS) ~= 0
        if onPlayer and inBags then
          local location = packedLocation - ITEM_INVENTORY_LOCATION_PLAYER - ITEM_INVENTORY_LOCATION_BAGS
          local bagID = bit.rshift(location, ITEM_INVENTORY_BAG_BIT_OFFSET)
          local slotID = location - bit.lshift(bagID, ITEM_INVENTORY_BAG_BIT_OFFSET)
          equipmentSetSlots[bagID .. ":" .. slotID] = true
        end
      end
    end
  end
end

local function isEquipmentSetItem(bagID, slotID)
  return bagID ~= nil and slotID ~= nil and equipmentSetSlots[bagID .. ":" .. slotID] == true
end

local function isBoundItem(bagID, slotID)
  if bagID == nil or slotID == nil or not C_Item or not ItemLocation then
    return true
  end

  local location = ItemLocation:CreateFromBagAndSlot(bagID, slotID)
  local ok, bound = pcall(C_Item.IsBound, location)
  if ok and bound then
    return true
  end
  if C_Item.IsBoundToAccountUntilEquip then
    ok, bound = pcall(C_Item.IsBoundToAccountUntilEquip, location)
    if ok and bound then
      return true
    end
  end
  return false
end

local function isItemLevelJunk(itemLink, db)
  if not db.itemLevelEnabled or db.itemLevelThreshold <= 0 or not isEquipment(itemLink) then
    return false
  end

  local itemLevel = C_Item.GetDetailedItemLevelInfo(itemLink)
  local quality = getItemQuality(itemLink)
  return type(itemLevel) == "number" and itemLevel > 0 and itemLevel < db.itemLevelThreshold
    and type(quality) == "number" and quality <= db.itemLevelMaxQuality
end

local function isMarkedJunk(bagID, slotID, itemID, itemLink)
  local db, charDB = ensureDB()
  itemID = getItemID(itemID or itemLink)
  if not itemID then
    return false
  end

  if db.excludeEquipmentSets and isEquipmentSetItem(bagID, slotID) then
    return false
  end
  if db.excludeUnboundEquipment and isEquipment(itemLink) and not isBoundItem(bagID, slotID) then
    return false
  end
  if db.items[itemID] == true or charDB.items[itemID] == true then
    return true
  end
  if db.includeGreyItems and getItemQuality(itemLink) == Enum.ItemQuality.Poor then
    return true
  end
  if db.includeArtifactRelics and isArtifactRelic(itemLink) then
    return true
  end
  return isItemLevelJunk(itemLink, db)
end

local function registerBaganatorPlugin()
  if pluginRegistered then
    return true
  end
  if not (Baganator and Baganator.API and type(Baganator.API.RegisterJunkPlugin) == "function") then
    return false
  end

  Baganator.API.RegisterJunkPlugin("WhatevrOCD Auto Junk Loot", JUNK_PLUGIN_ID, isMarkedJunk)
  pluginRegistered = true
  refreshSettingsPanel()
  return true
end

local function isPluginActive()
  return pluginRegistered
    and Baganator
    and Baganator.API
    and type(Baganator.API.IsJunkPluginActive) == "function"
    and Baganator.API.IsJunkPluginActive(JUNK_PLUGIN_ID) == true
end

local function getContainerInfo(bagID, slotID)
  if not (C_Container and C_Container.GetContainerItemInfo) then
    return nil
  end
  return C_Container.GetContainerItemInfo(bagID, slotID)
end

local function getVendorPrice(itemLink)
  if not itemLink or not (C_Item and C_Item.GetItemInfo) then
    return nil
  end
  return select(11, C_Item.GetItemInfo(itemLink))
end

local function getBagIndexes()
  local bags = {}
  local seen = {}
  for bagID = 0, (NUM_BAG_SLOTS or 4) do
    bags[#bags + 1] = bagID
    seen[bagID] = true
  end

  local reagentBag = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  if reagentBag and not seen[reagentBag] then
    bags[#bags + 1] = reagentBag
  end
  return bags
end

local function isMerchantOpen()
  return MerchantFrame and MerchantFrame:IsShown()
end

local function getItemGUID(bagID, slotID, itemInfo)
  if itemInfo and itemInfo.itemGUID then
    return itemInfo.itemGUID
  end
  if C_Item and C_Item.GetItemGUID then
    return C_Item.GetItemGUID({ bagID = bagID, slotIndex = slotID })
  end
end

local function printMessage(text)
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99WhatevrOCD Auto Junk Loot:|r " .. text)
  end
end

local function getSellDetails(bagID, slotID, itemInfo)
  if not itemInfo or not itemInfo.itemID or not itemInfo.hyperlink or itemInfo.hasNoValue then
    return false
  end

  local vendorPrice = getVendorPrice(itemInfo.hyperlink)
  if not vendorPrice or vendorPrice <= 0 then
    return false
  end

  local ok, marked = pcall(isMarkedJunk, bagID, slotID, itemInfo.itemID, itemInfo.hyperlink)
  return ok and marked == true, vendorPrice
end

local function sellMarkedJunk(session)
  local db = ensureDB()
  if session ~= merchantSession or not isMerchantOpen() or not db.enabled then
    return
  end
  if not isPluginActive() then
    printMessage("select 'WhatevrOCD Auto Junk Loot' under Baganator's Junk Detection setting to enable selling.")
    return
  end

  local queue = {}
  for _, bagID in ipairs(getBagIndexes()) do
    local slotCount = C_Container.GetContainerNumSlots(bagID) or 0
    for slotID = 1, slotCount do
      local itemInfo = getContainerInfo(bagID, slotID)
      local marked = getSellDetails(bagID, slotID, itemInfo)
      if marked then
        queue[#queue + 1] = {
          bagID = bagID,
          slotID = slotID,
          itemID = itemInfo.itemID,
          itemGUID = getItemGUID(bagID, slotID, itemInfo),
        }
      end
    end
  end

  local index = 0
  local soldStacks = 0
  local soldValue = 0
  local lockRetries = 0

  local function finish()
    if db.showSummary and soldStacks > 0 then
      local coinFormatter = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetCoinTextureString
      local money = coinFormatter and coinFormatter(soldValue) or tostring(soldValue) .. " copper"
      printMessage("sold " .. soldStacks .. " junk stack" .. (soldStacks == 1 and "" or "s") .. " for " .. money .. ".")
    end
  end

  local function sellNext()
    if session ~= merchantSession or not isMerchantOpen() then
      return
    end

    index = index + 1
    local entry = queue[index]
    if not entry then
      finish()
      return
    end

    local itemInfo = getContainerInfo(entry.bagID, entry.slotID)
    local sameItem = itemInfo and itemInfo.itemID == entry.itemID
    if sameItem and entry.itemGUID then
      sameItem = getItemGUID(entry.bagID, entry.slotID, itemInfo) == entry.itemGUID
    end

    if sameItem and itemInfo.isLocked then
      index = index - 1
      lockRetries = lockRetries + 1
      if lockRetries > 10 then
        lockRetries = 0
        index = index + 1
      end
      C_Timer.After(0.1, sellNext)
      return
    end

    lockRetries = 0
    local stillMarked, vendorPrice = getSellDetails(entry.bagID, entry.slotID, itemInfo)
    if sameItem and stillMarked then
      local count = itemInfo.stackCount or 1
      C_Container.UseContainerItem(entry.bagID, entry.slotID)
      soldStacks = soldStacks + 1
      soldValue = soldValue + (vendorPrice * count)
    end

    C_Timer.After(0.1, sellNext)
  end

  sellNext()
end

local function createItemList(panel, titleText, scope)
  local holder = CreateFrame("Frame", nil, panel)
  holder:SetSize(330, 330)

  local title = holder:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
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
  emptyText:SetText("No items marked as junk.")

  local function submit(value)
    if addItem(value, scope) then
      input:SetText("")
      input:ClearFocus()
      feedback:SetText("|cff80ff80Item marked as junk.|r")
    else
      feedback:SetText("|cffff6060Enter a valid item ID or item link.|r")
    end
  end

  local function receiveItem()
    local cursorType, itemID, itemLink = GetCursorInfo()
    if cursorType == "item" and addItem(itemLink or itemID, scope) then
      ClearCursor()
      input:SetText("")
      feedback:SetText("|cff80ff80Item marked as junk.|r")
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
        local currentDB, currentCharDB = ensureDB()
        local currentSource = scope == "character" and currentCharDB.items or currentDB.items
        currentSource[row.itemID] = nil
        requestBaganatorRefresh()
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
    local source = scope == "character" and charDB.items or db.items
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

local function createJunkManager()
  if junkManager then
    return junkManager
  end

  local frame = CreateFrame("Frame", "WhatevrOCD_AutoJunkLootManager", UIParent, "ButtonFrameTemplate")
  junkManager = frame
  frame:Hide()
  frame:SetSize(730, 500)
  frame:SetPoint("CENTER")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetTitle("Auto Junk Loot")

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
  description:SetText("Add an item to one list only; adding it to the other list moves it. Items listed here are marked as junk by Baganator.")

  frame.accountList = createItemList(frame, "Warband Marked", "account")
  frame.accountList:SetPoint("TOPLEFT", frame, "TOPLEFT", 24, -52)
  frame.accountList:SetPoint("BOTTOMLEFT", description, "TOPLEFT", 0, 14)
  frame.characterList = createItemList(frame, "Character Marked", "character")
  frame.characterList:ClearAllPoints()
  frame.characterList:SetPoint("TOPLEFT", frame.accountList, "TOPRIGHT", 28, 0)
  frame.characterList:SetPoint("BOTTOMLEFT", frame.accountList, "BOTTOMRIGHT", 28, 0)

  function frame:Refresh()
    self.accountList:Refresh()
    self.characterList:Refresh()
  end

  frame:SetScript("OnShow", function(self)
    self:Refresh()
  end)

  return frame
end

local function showJunkManager()
  local frame = createJunkManager()
  frame:Show()
  frame:Raise()
end

local function toggleJunkManager()
  local frame = createJunkManager()
  if frame:IsShown() then
    frame:Hide()
  else
    frame:Show()
    frame:Raise()
  end
end

local function createExportDialog()
  if exportDialog then
    return exportDialog
  end

  local frame = CreateFrame("Frame", "WhatevrOCD_AutoJunkLootExport", UIParent, "ButtonFrameTemplate")
  exportDialog = frame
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
  instructions:SetText("One item ID per line. Press Ctrl+C to copy the selected list.")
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
  frame.selectAllButton = selectAll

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

local function showExportList(scope)
  local db, charDB = ensureDB()
  local source = scope == "character" and charDB.items or db.items
  local itemIDs = {}
  for itemID, selected in pairs(source) do
    if selected == true then
      itemIDs[#itemIDs + 1] = itemID
    end
  end
  table.sort(itemIDs)

  local frame = createExportDialog()
  frame:SetTitle(scope == "character" and "Export Character List" or "Export Warband List")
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
  local db, charDB = ensureDB()
  local destination = scope == "character" and charDB.items or db.items
  local other = scope == "character" and db.items or charDB.items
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
    requestBaganatorRefresh()
    refreshSettingsPanel()
  end
  return importedCount, invalidLines
end

local function showImportList(scope)
  local frame = createExportDialog()
  frame:SetTitle(scope == "character" and "Import Character List" or "Import Warband List")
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

local function updateMerchantButton()
  if not MerchantFrame then
    return
  end
  if not merchantButton then
    merchantButton = CreateFrame("Button", nil, MerchantFrame, "SharedButtonTemplate")
    merchantButton:SetSize(112, 32)
    merchantButton:SetText("Junk Lists")
    merchantButton:SetScript("OnClick", toggleJunkManager)
  end
  merchantButton:ClearAllPoints()
  local filterDropdown = MerchantFrameLootFilter
    or MerchantFrame.FilterDropdown
    or MerchantFrame.LootFilterDropdown
    or MerchantFrame.ClassDropdown
  if filterDropdown then
    merchantButton:SetPoint("RIGHT", filterDropdown, "LEFT", -8, 0)
  else
    merchantButton:SetPoint("TOPRIGHT", MerchantFrame, "TOPRIGHT", -292, -58)
  end
  merchantButton:SetShown(ensureDB().addMerchantButton == true)
end

local function getColoredQualityLabel(quality)
  local label = _G["ITEM_QUALITY" .. quality .. "_DESC"] or tostring(quality)
  local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
  return color and color.hex and (color.hex .. label .. "|r") or label
end

WhatevrOCD_AutoJunkSettingsButtonsMixin = {}

local function layoutAutoJunkSettingsButtons(row, width)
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

function WhatevrOCD_AutoJunkSettingsButtonsMixin:Init(initializer)
  local data = initializer:GetData()
  self.LeftButton:SetText(data.leftText or "")
  self.LeftButton:SetScript("OnClick", data.leftCallback)
  self.LeftButton:SetShown(data.leftText ~= nil)
  self.RightButton:SetText(data.rightText or "")
  self.RightButton:SetScript("OnClick", data.rightCallback)
  self.RightButton:SetShown(data.rightText ~= nil)
  self.Hint:SetText(data.hint or "")
  self.Hint:SetShown(data.hint ~= nil)

  -- SharedButtonTemplate sizes itself to its label. Settings rows are pooled,
  -- so reapply the two-column geometry after SetText and whenever the pooled
  -- row is resized by the Settings canvas.
  if not self.autoJunkLayoutHooked then
    self:HookScript("OnSizeChanged", layoutAutoJunkSettingsButtons)
    self.autoJunkLayoutHooked = true
  end
  layoutAutoJunkSettingsButtons(self)
end

local function createSettingsPanel()
  if not Settings or not Settings.RegisterCanvasLayoutSubcategory or not Settings.RegisterAddOnCategory then
    return
  end

  local rootCategory = core and core.GetRootCategory and core:GetRootCategory() or nil
  if not rootCategory then
    return
  end

  local panel = CreateFrame("Frame", "WhatevrOCD_AutoJunkLootSettings")
  settingsPanel = panel
  local category = Settings.RegisterCanvasLayoutSubcategory(rootCategory, panel, "Auto Junk Loot")

  local description = core:CreateCanvasSettingsHeader(
    panel,
    "Auto Junk Loot",
    "Marks configured items as Junk in Baganator and automatically sells them when a merchant opens."
  )

  local function createOption(label, key, anchor, onChanged)
    local row = CreateFrame("Frame", nil, panel)
    row:SetHeight(30)
    row:SetPoint("TOPLEFT", anchor.Row or anchor, "BOTTOMLEFT", 0, -3)
    row:SetPoint("RIGHT", panel, "RIGHT", -32, 0)

    local check = CreateFrame("CheckButton", nil, row, "SettingsCheckboxTemplate")
    check:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    check:SetText(label)
    check:SetNormalFontObject(GameFontNormal)
    local labelText = check:GetFontString()
    labelText:ClearAllPoints()
    labelText:SetPoint("LEFT", row, "LEFT", 3, 0)
    labelText:SetPoint("RIGHT", check, "LEFT", -12, 0)
    labelText:SetJustifyH("LEFT")
    check.Text = labelText
    check.Row = row
    row:EnableMouse(true)
    row:SetScript("OnEnter", function()
      check:OnEnter()
    end)
    row:SetScript("OnLeave", function()
      check:OnLeave()
    end)
    row:SetScript("OnMouseUp", function(_, button)
      if button == "LeftButton" then
        check:Click()
      end
    end)
    check:SetScript("OnClick", function(self)
      ensureDB()[key] = self:GetChecked() == true
      requestBaganatorRefresh()
      if onChanged then
        onChanged()
      end
    end)
    return check
  end

  local function createSectionHeader(text)
    local ok, header = pcall(function()
      local frame = CreateFrame("Frame", nil, panel, "SettingsListSectionHeaderTemplate")
      frame:SetHeight(34)
      local initializer = Settings.CreateElementInitializer("SettingsListSectionHeaderTemplate", { name = text })
      SettingsListSectionHeaderMixin.Init(frame, initializer)
      return frame
    end)
    if ok and header then
      return header
    end

    header = CreateFrame("Frame", nil, panel)
    header:SetHeight(34)
    local title = header:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
    title:SetPoint("LEFT", 3, 2)
    title:SetText(text)
    local divider = header:CreateTexture(nil, "ARTWORK")
    divider:SetAtlas("Options_HorizontalDivider")
    divider:SetPoint("BOTTOMLEFT")
    divider:SetPoint("BOTTOMRIGHT")
    divider:SetHeight(2)
    return header
  end

  local enabled = createOption("Auto Sell Marked Junk", "enabled", description)
  local summary = createOption("Show Chat Summary", "showSummary", enabled)
  local artifactRelics = createOption("Include Artifact Relics", "includeArtifactRelics", summary)
  local greyItems = createOption("Include Grey Items", "includeGreyItems", artifactRelics)
  local equipmentSets = createOption("Exclude Equipment Sets", "excludeEquipmentSets", greyItems)
  local unboundEquipment = createOption("Exclude Unbound Equipment", "excludeUnboundEquipment", equipmentSets)
  local merchantShortcut = createOption("Add Button to Merchants", "addMerchantButton", unboundEquipment, updateMerchantButton)

  panel.enabledCheck = enabled
  panel.summaryCheck = summary
  panel.artifactRelicsCheck = artifactRelics
  panel.greyItemsCheck = greyItems
  panel.equipmentSetsCheck = equipmentSets
  panel.unboundEquipmentCheck = unboundEquipment
  panel.merchantShortcutCheck = merchantShortcut

  local massIncludeHeader = createSectionHeader("Mass Auto Include")

  local itemLevel = createOption("Enable Auto Include", "itemLevelEnabled", merchantShortcut)
  panel.itemLevelCheck = itemLevel

  local thresholdRow = CreateFrame("Frame", nil, panel)
  thresholdRow:SetHeight(30)
  thresholdRow:SetPoint("LEFT", panel, "LEFT", 19, 0)
  thresholdRow:SetPoint("RIGHT", panel, "RIGHT", -32, 0)

  local thresholdLabel = thresholdRow:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  thresholdLabel:SetPoint("LEFT", 0, 0)
  thresholdLabel:SetText("Include Below Item Level")

  local threshold = CreateFrame("Slider", nil, thresholdRow, "MinimalSliderWithSteppersTemplate")
  threshold:SetHeight(20)
  threshold:SetPoint("LEFT", thresholdRow, "CENTER", -40, 0)
  threshold:SetPoint("RIGHT", thresholdRow, "RIGHT", -4, 0)
  threshold:Init(10, 10, 200, 190, {
    [MinimalSliderWithSteppersMixin.Label.Right] = CreateMinimalSliderFormatter(
      MinimalSliderWithSteppersMixin.Label.Right,
      function(value)
        return WHITE_FONT_COLOR:WrapTextInColorCode(tostring(math.floor(value + 0.5)))
      end
    ),
  })
  threshold:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
    value = math.min(200, math.max(10, math.floor(value + 0.5)))
    if not threshold.updatingValue then
      ensureDB().itemLevelThreshold = value
      requestBaganatorRefresh()
    end
  end)
  panel.thresholdSlider = threshold

  local rarityRow = CreateFrame("Frame", nil, panel)
  rarityRow:SetHeight(30)
  rarityRow:SetPoint("LEFT", panel, "LEFT", 19, 0)
  rarityRow:SetPoint("RIGHT", panel, "RIGHT", -32, 0)

  local nativeDropdownCreated = pcall(function()
    local raritySetting = Settings.RegisterProxySetting(
      category,
      "WHATEVROCD_AUTO_JUNK_MAX_RARITY",
      Settings.VarType.Number,
      "Maximum Rarity",
      defaults.itemLevelMaxQuality,
      function()
        return ensureDB().itemLevelMaxQuality
      end,
      function(value)
        ensureDB().itemLevelMaxQuality = value
        requestBaganatorRefresh()
      end
    )
    local function getRarityOptions()
      local container = Settings.CreateControlTextContainer()
      for quality = 0, 5 do
        container:Add(quality, getColoredQualityLabel(quality))
      end
      return container:GetData()
    end
    local rarityData = Settings.CreateSettingInitializerData(raritySetting, getRarityOptions, "Highest rarity included by Mass Auto Include.")
    local rarityInitializer = Settings.CreateSettingInitializer("SettingsDropdownControlTemplate", rarityData)
    local rarity = CreateFrame("Frame", nil, rarityRow, "SettingsDropdownControlTemplate")
    rarity:SetAllPoints(rarityRow)
    rarity:Init(rarityInitializer)
    panel.rarityControl = rarity
  end)
  if not nativeDropdownCreated then
    local rarityLabel = rarityRow:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    rarityLabel:SetPoint("LEFT", 0, 0)
    rarityLabel:SetText("Maximum Rarity")
    local rarity = CreateFrame("DropdownButton", nil, rarityRow, "WowStyle1DropdownTemplate")
    rarity:SetSize(300, 28)
    rarity:SetPoint("RIGHT", rarityRow, "RIGHT", -4, 0)
    rarity:SetupMenu(function(_, rootDescription)
      for quality = 0, 5 do
        local optionQuality = quality
        local label = getColoredQualityLabel(quality)
        rootDescription:CreateRadio(label, function()
          return ensureDB().itemLevelMaxQuality == optionQuality
        end, function()
          ensureDB().itemLevelMaxQuality = optionQuality
          rarity:SetText(label)
          requestBaganatorRefresh()
        end)
      end
    end)
    panel.rarityDropdown = rarity
  end

  local manageListsHeader = createSectionHeader("Manage Lists")

  local status = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  status:SetPoint("TOPLEFT", itemLevel, "BOTTOMLEFT", 3, -18)
  status:SetPoint("RIGHT", panel, "RIGHT", -24, 0)
  status:SetJustifyH("LEFT")
  panel.status = status

  local manageRow = CreateFrame("Frame", nil, panel)
  manageRow:SetHeight(30)

  local manageButton = CreateFrame("Button", nil, panel, "SharedButtonTemplate")
  manageButton:SetHeight(30)
  manageButton:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -16)
  manageButton:SetText("Manage Junk Items")
  manageButton:SetScript("OnClick", showJunkManager)

  local manageHint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  manageHint:SetPoint("LEFT", manageButton, "RIGHT", 12, 0)
  manageHint:SetText("You can also open the item manager with /what junk.")

  local listButtons = CreateFrame("Frame", nil, panel)
  listButtons:SetHeight(68)

  local exportWarband = CreateFrame("Button", nil, panel, "SharedButtonTemplate")
  exportWarband:SetHeight(30)
  exportWarband:SetPoint("TOPLEFT", manageButton, "BOTTOMLEFT", 0, -12)
  exportWarband:SetText("Export Warband List")
  exportWarband:SetScript("OnClick", function()
    showExportList("account")
  end)

  local exportCharacter = CreateFrame("Button", nil, panel, "SharedButtonTemplate")
  exportCharacter:SetHeight(30)
  exportCharacter:SetPoint("LEFT", exportWarband, "RIGHT", 12, 0)
  exportCharacter:SetText("Export Character List")
  exportCharacter:SetScript("OnClick", function()
    showExportList("character")
  end)

  local importWarband = CreateFrame("Button", nil, panel, "SharedButtonTemplate")
  importWarband:SetHeight(30)
  importWarband:SetPoint("TOPLEFT", exportWarband, "BOTTOMLEFT", 0, -8)
  importWarband:SetText("Import Warband List")
  importWarband:SetScript("OnClick", function()
    showImportList("account")
  end)

  local importCharacter = CreateFrame("Button", nil, panel, "SharedButtonTemplate")
  importCharacter:SetHeight(30)
  importCharacter:SetPoint("LEFT", importWarband, "RIGHT", 12, 0)
  importCharacter:SetText("Import Character List")
  importCharacter:SetScript("OnClick", function()
    showImportList("character")
  end)

  status:ClearAllPoints()
  status:SetPoint("TOPLEFT", description, "BOTTOMLEFT", 3, -10)
  status:SetPoint("RIGHT", panel, "RIGHT", -24, 0)

  manageRow:ClearAllPoints()
  manageRow:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -14)
  manageRow:SetPoint("RIGHT", panel, "RIGHT", -32, 0)
  manageButton:ClearAllPoints()
  manageButton:SetPoint("TOPLEFT", manageRow, "TOPLEFT", 0, 0)
  manageButton:SetPoint("TOPRIGHT", manageRow, "TOP", -8, 0)
  manageHint:ClearAllPoints()
  manageHint:SetPoint("LEFT", manageRow, "CENTER", 16, 0)

  enabled.Row:ClearAllPoints()
  enabled.Row:SetPoint("TOPLEFT", manageRow, "BOTTOMLEFT", 0, -10)
  enabled.Row:SetPoint("RIGHT", panel, "RIGHT", -32, 0)
  summary.Row:ClearAllPoints()
  summary.Row:SetPoint("TOPLEFT", enabled.Row, "BOTTOMLEFT", 0, -3)
  summary.Row:SetPoint("RIGHT", panel, "RIGHT", -32, 0)
  artifactRelics.Row:ClearAllPoints()
  artifactRelics.Row:SetPoint("TOPLEFT", summary.Row, "BOTTOMLEFT", 0, -3)
  artifactRelics.Row:SetPoint("RIGHT", panel, "RIGHT", -32, 0)
  greyItems.Row:ClearAllPoints()
  greyItems.Row:SetPoint("TOPLEFT", artifactRelics.Row, "BOTTOMLEFT", 0, -3)
  greyItems.Row:SetPoint("RIGHT", panel, "RIGHT", -32, 0)
  equipmentSets.Row:ClearAllPoints()
  equipmentSets.Row:SetPoint("TOPLEFT", greyItems.Row, "BOTTOMLEFT", 0, -3)
  equipmentSets.Row:SetPoint("RIGHT", panel, "RIGHT", -32, 0)
  unboundEquipment.Row:ClearAllPoints()
  unboundEquipment.Row:SetPoint("TOPLEFT", equipmentSets.Row, "BOTTOMLEFT", 0, -3)
  unboundEquipment.Row:SetPoint("RIGHT", panel, "RIGHT", -32, 0)
  merchantShortcut.Row:ClearAllPoints()
  merchantShortcut.Row:SetPoint("TOPLEFT", unboundEquipment.Row, "BOTTOMLEFT", 0, -3)
  merchantShortcut.Row:SetPoint("RIGHT", panel, "RIGHT", -32, 0)

  massIncludeHeader:ClearAllPoints()
  massIncludeHeader:SetPoint("TOPLEFT", merchantShortcut.Row, "BOTTOMLEFT", 0, -10)
  massIncludeHeader:SetPoint("RIGHT", panel, "RIGHT", -32, 0)
  itemLevel.Row:ClearAllPoints()
  itemLevel.Row:SetPoint("TOPLEFT", massIncludeHeader, "BOTTOMLEFT", 0, -1)
  itemLevel.Row:SetPoint("RIGHT", panel, "RIGHT", -32, 0)

  thresholdRow:ClearAllPoints()
  thresholdRow:SetPoint("TOPLEFT", itemLevel.Row, "BOTTOMLEFT", 3, -1)
  thresholdRow:SetPoint("RIGHT", panel, "RIGHT", -32, 0)
  rarityRow:ClearAllPoints()
  rarityRow:SetPoint("TOPLEFT", thresholdRow, "BOTTOMLEFT", 0, -1)
  rarityRow:SetPoint("RIGHT", panel, "RIGHT", -32, 0)

  manageListsHeader:ClearAllPoints()
  manageListsHeader:SetPoint("TOPLEFT", rarityRow, "BOTTOMLEFT", 0, -10)
  manageListsHeader:SetPoint("RIGHT", panel, "RIGHT", -32, 0)

  listButtons:ClearAllPoints()
  listButtons:SetPoint("TOPLEFT", manageListsHeader, "BOTTOMLEFT", 0, -6)
  listButtons:SetPoint("RIGHT", panel, "RIGHT", -32, 0)

  exportWarband:ClearAllPoints()
  exportWarband:SetPoint("TOPLEFT", listButtons, "TOPLEFT", 0, 0)
  exportWarband:SetPoint("TOPRIGHT", listButtons, "TOP", -8, 0)
  importWarband:ClearAllPoints()
  importWarband:SetPoint("TOPLEFT", listButtons, "TOP", 8, 0)
  importWarband:SetPoint("TOPRIGHT", listButtons, "TOPRIGHT", 0, 0)
  exportCharacter:ClearAllPoints()
  exportCharacter:SetPoint("TOPLEFT", exportWarband, "BOTTOMLEFT", 0, -8)
  exportCharacter:SetPoint("TOPRIGHT", exportWarband, "BOTTOMRIGHT", 0, -8)
  importCharacter:ClearAllPoints()
  importCharacter:SetPoint("TOPLEFT", importWarband, "BOTTOMLEFT", 0, -8)
  importCharacter:SetPoint("TOPRIGHT", importWarband, "BOTTOMRIGHT", 0, -8)

  function panel:Refresh()
    local db = ensureDB()
    self.enabledCheck:SetChecked(db.enabled)
    self.summaryCheck:SetChecked(db.showSummary)
    self.artifactRelicsCheck:SetChecked(db.includeArtifactRelics)
    self.greyItemsCheck:SetChecked(db.includeGreyItems)
    self.equipmentSetsCheck:SetChecked(db.excludeEquipmentSets)
    self.unboundEquipmentCheck:SetChecked(db.excludeUnboundEquipment)
    self.merchantShortcutCheck:SetChecked(db.addMerchantButton)
    self.itemLevelCheck:SetChecked(db.itemLevelEnabled)
    self.thresholdSlider.updatingValue = true
    self.thresholdSlider:SetValue(db.itemLevelThreshold)
    self.thresholdSlider.updatingValue = nil
    if self.rarityDropdown then
      self.rarityDropdown:SetText(getColoredQualityLabel(db.itemLevelMaxQuality))
    end

    if not pluginRegistered then
      self.status:SetText("|cffff6060Baganator is not loaded.|r")
    elseif isPluginActive() then
      self.status:SetText("|cff80ff80Active Baganator junk detector.|r")
    else
      self.status:SetText("|cffffcc00Select WhatevrOCD Auto Junk Loot in Baganator's Junk Detection setting.|r")
    end
  end

  panel:SetScript("OnShow", function(self)
    self:Refresh()
  end)

  local itemDataFrame = CreateFrame("Frame")
  itemDataFrame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
  itemDataFrame:SetScript("OnEvent", function()
    if panel:IsShown() or (junkManager and junkManager:IsShown()) then
      refreshSettingsPanel()
    end
  end)

  Settings.RegisterAddOnCategory(category)
end

local function createNativeSettingsPanel()
  if not Settings
    or not Settings.RegisterVerticalLayoutSubcategory
    or not Settings.RegisterProxySetting
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return
  end

  local rootCategory = core and core.GetRootCategory and core:GetRootCategory() or nil
  if not rootCategory then
    return
  end

  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Auto Junk Loot")
  local layout = SettingsPanel:GetLayout(category)

  local function addHeader(text)
    if type(CreateSettingsListSectionHeaderInitializer) == "function" then
      layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
    elseif type(CreateSettingsListHeaderInitializer) == "function" then
      layout:AddInitializer(CreateSettingsListHeaderInitializer(text))
    end
  end

  local function addCheckbox(id, label, key, defaultValue, tooltip, onChanged)
    local setting = Settings.RegisterProxySetting(
      category,
      id,
      Settings.VarType.Boolean,
      label,
      defaultValue and Settings.Default.True or Settings.Default.False,
      function()
        return ensureDB()[key] == true
      end,
      function(value)
        ensureDB()[key] = value == true
        requestBaganatorRefresh()
        if onChanged then
          onChanged()
        end
      end
    )
    Settings.CreateCheckbox(category, setting, tooltip)
    return setting
  end

  local function addButtonRow(data)
    local initializer = Settings.CreateElementInitializer("WhatevrOCD_AutoJunkSettingsButtonsTemplate", data)
    function initializer:GetExtent()
      return 38
    end
    layout:AddInitializer(initializer)
  end

  local function suppressControlRowHighlight(initializer)
    if not initializer or type(initializer.InitFrame) ~= "function" then
      return initializer
    end

    local initializeFrame = initializer.InitFrame
    function initializer:InitFrame(frame)
      initializeFrame(self, frame)
      local hoverBackground = frame
        and frame.Tooltip
        and frame.Tooltip.HoverBackground
      if hoverBackground then
        hoverBackground:SetAlpha(0)
      end
    end

    return initializer
  end

  addHeader("General")
  addButtonRow({
    leftText = "Manage Junk Items",
    leftCallback = showJunkManager,
    hint = "You can also toggle the item manager with /what junk.",
  })
  addCheckbox(
    "WHATEVROCD_AUTO_JUNK_ENABLED",
    "Auto Sell Marked Junk",
    "enabled",
    defaults.enabled,
    "Automatically sell items identified by the active Baganator junk detector."
  )
  addCheckbox(
    "WHATEVROCD_AUTO_JUNK_SUMMARY",
    "Show Chat Summary",
    "showSummary",
    defaults.showSummary,
    "Show the number and value of item stacks sold."
  )
  addCheckbox(
    "WHATEVROCD_AUTO_JUNK_ARTIFACT_RELICS",
    "Include Artifact Relics",
    "includeArtifactRelics",
    defaults.includeArtifactRelics,
    "Automatically include artifact relic gems."
  )
  addCheckbox(
    "WHATEVROCD_AUTO_JUNK_GREY_ITEMS",
    "Include Grey Items",
    "includeGreyItems",
    defaults.includeGreyItems,
    "Automatically include poor-quality items."
  )
  addCheckbox(
    "WHATEVROCD_AUTO_JUNK_EQUIPMENT_SETS",
    "Exclude Equipment Sets",
    "excludeEquipmentSets",
    defaults.excludeEquipmentSets,
    "Never mark items assigned to an equipment set as junk."
  )
  addCheckbox(
    "WHATEVROCD_AUTO_JUNK_UNBOUND_EQUIPMENT",
    "Exclude Unbound Equipment",
    "excludeUnboundEquipment",
    defaults.excludeUnboundEquipment,
    "Never mark unbound equipment as junk."
  )
  addCheckbox(
    "WHATEVROCD_AUTO_JUNK_MERCHANT_BUTTON",
    "Add Button to Merchants",
    "addMerchantButton",
    defaults.addMerchantButton,
    "Add a Junk Lists toggle beside the merchant filter.",
    updateMerchantButton
  )

  addHeader("Mass Auto Include")
  addCheckbox(
    "WHATEVROCD_AUTO_JUNK_ITEM_LEVEL_ENABLED",
    "Enable Mass Auto Include",
    "itemLevelEnabled",
    defaults.itemLevelEnabled,
    "Automatically include equipment below the selected item level and at or below the selected rarity."
  )

  local thresholdSetting = Settings.RegisterProxySetting(
    category,
    "WHATEVROCD_AUTO_JUNK_ITEM_LEVEL",
    Settings.VarType.Number,
    "Include Below Item Level",
    defaults.itemLevelThreshold,
    function()
      return ensureDB().itemLevelThreshold
    end,
    function(value)
      ensureDB().itemLevelThreshold = math.min(200, math.max(10, math.floor(tonumber(value) or 10)))
      requestBaganatorRefresh()
    end
  )
  local sliderOptions = Settings.CreateSliderOptions(10, 200, 1)
  sliderOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
    return tostring(math.floor((value or 10) + 0.5))
  end)
  suppressControlRowHighlight(Settings.CreateSlider(
    category,
    thresholdSetting,
    sliderOptions,
    "Equipment below this item level can be automatically included."
  ))

  local raritySetting = Settings.RegisterProxySetting(
    category,
    "WHATEVROCD_AUTO_JUNK_MAX_RARITY_NATIVE",
    Settings.VarType.Number,
    "Maximum Rarity",
    defaults.itemLevelMaxQuality,
    function()
      return ensureDB().itemLevelMaxQuality
    end,
    function(value)
      ensureDB().itemLevelMaxQuality = value
      requestBaganatorRefresh()
    end
  )
  local function getRarityOptions()
    local container = Settings.CreateControlTextContainer()
    for quality = 0, 5 do
      container:Add(quality, getColoredQualityLabel(quality))
    end
    return container:GetData()
  end
  suppressControlRowHighlight(Settings.CreateDropdown(
    category,
    raritySetting,
    getRarityOptions,
    "Highest rarity included by Mass Auto Include."
  ))

  addHeader("Manage Lists")
  addButtonRow({
    leftText = "Export Warband List",
    leftCallback = function()
      showExportList("account")
    end,
    rightText = "Import Warband List",
    rightCallback = function()
      showImportList("account")
    end,
  })
  addButtonRow({
    leftText = "Export Character List",
    leftCallback = function()
      showExportList("character")
    end,
    rightText = "Import Character List",
    rightCallback = function()
      showImportList("character")
    end,
  })

  Settings.RegisterAddOnCategory(category)
end

local function enableAutoSelling()
  local eventFrame = CreateFrame("Frame")
  eventFrame:RegisterEvent("ADDON_LOADED")
  eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
  eventFrame:RegisterEvent("EQUIPMENT_SETS_CHANGED")
  eventFrame:RegisterEvent("MERCHANT_SHOW")
  eventFrame:RegisterEvent("MERCHANT_CLOSED")
  eventFrame:SetScript("OnEvent", function(_, event, loadedAddon)
    if event == "ADDON_LOADED" then
      if loadedAddon == "Baganator" then
        registerBaganatorPlugin()
      end
      return
    end

    if event == "BAG_UPDATE_DELAYED" or event == "EQUIPMENT_SETS_CHANGED" then
      refreshEquipmentSetSlots()
      requestBaganatorRefresh()
      return
    end

    merchantSession = merchantSession + 1
    if event == "MERCHANT_SHOW" then
      refreshEquipmentSetSlots()
      updateMerchantButton()
      local session = merchantSession
      C_Timer.After(0.35, function()
        sellMarkedJunk(session)
      end)
    end
  end)

  refreshEquipmentSetSlots()
  registerBaganatorPlugin()
end

local module = {
  id = "autoJunkLoot",
  name = "Auto Junk Loot",
  description = "Provides Baganator junk detection and automatically sells marked items.",
  defaultEnabled = true,
}

function module:OnEnable()
  ensureDB()
  local settingsOK, settingsError = pcall(createNativeSettingsPanel)
  if not settingsOK then
    printMessage("settings page could not be initialized: " .. tostring(settingsError))
  end
  enableAutoSelling()
  if core and type(core.RegisterSlashSubcommand) == "function" then
    core:RegisterSlashSubcommand("junk", toggleJunkManager)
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
