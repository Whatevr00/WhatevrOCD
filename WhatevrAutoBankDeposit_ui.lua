local _, core = ...
local bankDeposit = core.AutoBankDeposit
if not bankDeposit then return end

local manager
local transferDialog
local displayCache = {}
local itemDataFrame
local uiEnabled = false
local selectedManagerTab = "deposits"

local function requestItemData(itemID)
  if C_Item and C_Item.RequestLoadItemDataByID then
    C_Item.RequestLoadItemDataByID(itemID)
  end
end

local function getItemDisplay(itemID)
  local cached = displayCache[itemID]
  if cached then
    return cached
  end

  local name, link, quality, icon
  if C_Item and C_Item.GetItemInfo then
    name, link, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemID)
  end
  if not icon and C_Item and C_Item.GetItemIconByID then
    icon = C_Item.GetItemIconByID(itemID)
  end

  cached = {
    name = name or ("Item " .. itemID),
    link = link,
    quality = quality,
    icon = icon or 134400,
    loaded = name ~= nil,
  }
  displayCache[itemID] = cached
  if not cached.loaded then
    requestItemData(itemID)
  end
  return cached
end

local function refreshDestination(destination)
  if manager and manager:IsShown() then
    local list = destination == "personal" and manager.personalList or manager.warbandList
    list:Refresh()
  end
end

local function refreshChangedDestination(destination, moved)
  refreshDestination(destination)
  if moved then
    refreshDestination(destination == "personal" and "warband" or "personal")
  end
end

local function addItem(value, destination)
  local itemID, wasPresent, wasMoved, conflict = bankDeposit:AddItem(value, destination)
  if not itemID then
    return false
  end
  if conflict == "restocking" then return false, false, conflict end
  displayCache[itemID] = nil
  requestItemData(itemID)
  refreshChangedDestination(destination, wasMoved)
  return true, wasPresent
end

local function createItemList(parent, titleText, destination)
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
  input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

  local addButton = CreateFrame("Button", nil, holder, "SharedButtonTemplate")
  addButton:SetSize(82, 24)
  addButton:SetPoint("LEFT", input, "RIGHT", 8, 0)
  addButton:SetText("Add Item")

  local feedback = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  feedback:SetPoint("TOPLEFT", input, "BOTTOMLEFT", -4, -3)
  feedback:SetText("Drag an item here or enter an item ID/link.")

  local inset = CreateFrame("Frame", nil, holder, "InsetFrameTemplate")
  inset:SetPoint("TOPLEFT", feedback, "BOTTOMLEFT", 0, -8)
  inset:SetPoint("BOTTOMRIGHT")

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
    local accepted, duplicate, conflict = addItem(value, destination)
    if not accepted then
      feedback:SetText(conflict == "restocking"
        and "|cffff6060Item is managed on the Restocking tab.|r"
        or "|cffff6060Enter a valid item ID or item link.|r")
      return
    end
    input:SetText("")
    input:ClearFocus()
    feedback:SetText(duplicate and "|cffffcc00Item is already assigned.|r" or "|cff80ff80Item assigned.|r")
  end

  local function receiveItem()
    local cursorType, itemID, itemLink = GetCursorInfo()
    if cursorType == "item" then
      local accepted, _, conflict = addItem(itemLink or itemID, destination)
      if accepted then
        ClearCursor()
        input:SetText("")
        feedback:SetText("|cff80ff80Item assigned.|r")
      elseif conflict == "restocking" then
        feedback:SetText("|cffff6060Item is managed on the Restocking tab.|r")
      end
    end
  end

  input:SetScript("OnEnterPressed", function(self) submit(self:GetText()) end)
  input:SetScript("OnReceiveDrag", receiveItem)
  addButton:SetScript("OnClick", function() submit(input:GetText()) end)
  addButton:SetScript("OnReceiveDrag", receiveItem)
  inset:EnableMouse(true)
  inset:SetScript("OnReceiveDrag", receiveItem)
  scrollBox:EnableMouse(true)
  scrollBox:SetScript("OnReceiveDrag", receiveItem)

  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(36)
  view:SetElementInitializer("Button", function(row, elementData)
    if not row.bankDepositInitialized then
      row.bankDepositInitialized = true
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
      row:SetScript("OnLeave", GameTooltip_Hide)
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
        if bankDeposit:RemoveItem(row.itemID, destination) then
          refreshDestination(destination)
        end
      end)
    end

    row.itemID = elementData.itemID
    row.itemLink = elementData.link
    row.icon:SetTexture(elementData.icon)
    row.name:SetText(elementData.link or (elementData.name .. " |cff888888(" .. elementData.itemID .. ")|r"))
  end)

  ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
  if ScrollUtil.AddManagedScrollBarVisibilityBehavior then
    ScrollUtil.AddManagedScrollBarVisibilityBehavior(scrollBox, scrollBar)
  end

  function holder:Refresh()
    local entries = {}
    for itemID in pairs(bankDeposit:GetItemSet(destination)) do
      local display = getItemDisplay(itemID)
      entries[#entries + 1] = {
        itemID = itemID,
        name = display.name,
        icon = display.icon,
        link = display.link,
      }
    end
    table.sort(entries, function(left, right)
      local leftName, rightName = left.name:lower(), right.name:lower()
      return leftName == rightName and left.itemID < right.itemID or leftName < rightName
    end)
    emptyText:SetShown(#entries == 0)
    scrollBox:SetDataProvider(CreateDataProvider(entries), true)
  end

  return holder
end

local function createManager()
  if manager then return manager end

  local frame = CreateFrame("Frame", "WhatevrOCD_WarbankManager", UIParent, "ButtonFrameTemplate")
  manager = frame
  frame:Hide()
  frame:SetSize(820, 550)
  frame:SetPoint("CENTER")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetTitle("Warbank Manager")
  if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(frame) end
  if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(frame) end
  if frame.Inset then frame.Inset:Hide() end
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  frame.CloseButton:SetScript("OnClick", function(self) self:GetParent():Hide() end)
  UISpecialFrames[#UISpecialFrames + 1] = frame:GetName()

  frame.depositsTab = CreateFrame("Button", nil, frame, "PanelTabButtonTemplate")
  frame.depositsTab:SetText("Deposits")
  PanelTemplates_TabResize(frame.depositsTab, 20, nil, 90)
  frame.depositsTab:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, -29)
  frame.restockingTab = CreateFrame("Button", nil, frame, "PanelTabButtonTemplate")
  frame.restockingTab:SetText("Restocking")
  PanelTemplates_TabResize(frame.restockingTab, 20, nil, 100)
  frame.restockingTab:SetPoint("BOTTOMLEFT", frame.depositsTab, "BOTTOMRIGHT", 2, 0)

  frame.depositsPage = CreateFrame("Frame", nil, frame)
  frame.depositsPage:SetPoint("TOPLEFT", 24, -46)
  frame.depositsPage:SetPoint("BOTTOMRIGHT", -24, 22)
  local description = frame.depositsPage:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  description:SetPoint("BOTTOMLEFT", 0, 0)
  description:SetPoint("BOTTOMRIGHT", 0, 0)
  description:SetJustifyH("LEFT")
  description:SetText("Add an item to one list only; assigning it to the other list moves its destination. Items deposit automatically when that bank is available.")

  frame.warbandList = createItemList(frame.depositsPage, "Warband Deposits", "warband")
  frame.warbandList:SetPoint("TOPLEFT", 0, 0)
  frame.warbandList:SetPoint("BOTTOMLEFT", description, "TOPLEFT", 0, 14)
  frame.personalList = createItemList(frame.depositsPage, "Personal Deposits", "personal")
  frame.personalList:ClearAllPoints()
  frame.personalList:SetPoint("TOPLEFT", frame.warbandList, "TOPRIGHT", 28, 0)
  frame.personalList:SetPoint("BOTTOMLEFT", frame.warbandList, "BOTTOMRIGHT", 28, 0)
  local restocking = core.Restocking
  if restocking and restocking.CreateManagerPage and restocking.IsIntegrationEnabled
    and restocking:IsIntegrationEnabled() then
    frame.restockingPage = restocking:CreateManagerPage(frame)
    frame.restockingPage:ClearAllPoints()
    frame.restockingPage:SetPoint("TOPLEFT", 24, -46)
    frame.restockingPage:SetPoint("BOTTOMRIGHT", -24, 22)
  else
    frame.restockingTab:Hide()
  end

  local function selectTab(tabName)
    if tabName == "restocking" and not frame.restockingPage then tabName = "deposits" end
    selectedManagerTab = tabName
    frame.depositsPage:SetShown(tabName == "deposits")
    if frame.restockingPage then frame.restockingPage:SetShown(tabName == "restocking") end
    if tabName == "deposits" then
      PanelTemplates_SelectTab(frame.depositsTab)
      PanelTemplates_DeselectTab(frame.restockingTab)
    else
      PanelTemplates_DeselectTab(frame.depositsTab)
      PanelTemplates_SelectTab(frame.restockingTab)
    end
    if tabName == "restocking" and frame.restockingPage then frame.restockingPage:Refresh() end
  end
  frame.SelectTab = selectTab
  frame.depositsTab:SetScript("OnClick", function() selectTab("deposits") end)
  frame.restockingTab:SetScript("OnClick", function() selectTab("restocking") end)
  frame:SetScript("OnShow", function(self)
    self.personalList:Refresh()
    self.warbandList:Refresh()
    selectTab(selectedManagerTab)
  end)
  selectTab(selectedManagerTab)

  itemDataFrame = itemDataFrame or CreateFrame("Frame")
  if uiEnabled then itemDataFrame:RegisterEvent("ITEM_DATA_LOAD_RESULT") end
  itemDataFrame:SetScript("OnEvent", function(_, _, itemID, succeeded)
    if type(itemID) ~= "number" then return end
    local inPersonal = bankDeposit:GetItemSet("personal")[itemID]
    local inWarband = bankDeposit:GetItemSet("warband")[itemID]
    if not inPersonal and not inWarband then return end
    if succeeded then
      displayCache[itemID] = nil
    else
      displayCache[itemID] = {
        name = "Item " .. itemID,
        icon = 134400,
        loaded = false,
        loadFailed = true,
      }
    end
    if inPersonal then refreshDestination("personal") end
    if inWarband then refreshDestination("warband") end
  end)

  return frame
end

function bankDeposit:SetUIEnabled(value)
  uiEnabled = value == true
  if itemDataFrame then
    if uiEnabled then
      itemDataFrame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    else
      itemDataFrame:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    end
  end
  if not uiEnabled then
    if manager then manager:Hide() end
    if transferDialog then transferDialog:Hide() end
  end
end

function bankDeposit:ShowManager(tabName)
  local frame = createManager()
  if tabName and frame.SelectTab then frame.SelectTab(tabName) end
  frame:Show()
  frame:Raise()
end

function bankDeposit:RefreshManager()
  if not manager or not manager:IsShown() then return end
  manager.personalList:Refresh()
  manager.warbandList:Refresh()
  if manager.restockingPage and manager.restockingPage:IsShown() then manager.restockingPage:Refresh() end
end

function bankDeposit:ToggleManager()
  local frame = createManager()
  if frame:IsShown() then
    frame:Hide()
  else
    frame:Show()
    frame:Raise()
  end
end

local function createTransferDialog()
  if transferDialog then return transferDialog end

  local frame = CreateFrame("Frame", "WhatevrOCD_WarbankListTransfer", UIParent, "ButtonFrameTemplate")
  transferDialog = frame
  frame:Hide()
  frame:SetSize(430, 390)
  frame:SetPoint("CENTER")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(frame) end
  if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(frame) end
  if frame.Inset then frame.Inset:Hide() end
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  frame.CloseButton:SetScript("OnClick", function(self) self:GetParent():Hide() end)
  UISpecialFrames[#UISpecialFrames + 1] = frame:GetName()

  frame.instructions = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  frame.instructions:SetPoint("TOPLEFT", 24, -52)

  local inset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
  inset:SetPoint("TOPLEFT", frame.instructions, "BOTTOMLEFT", 0, -10)
  inset:SetPoint("BOTTOMRIGHT", -24, 54)

  local scrollFrame = CreateFrame("ScrollFrame", nil, inset, "InputScrollFrameTemplate")
  scrollFrame.hideCharCount = true
  scrollFrame:SetPoint("TOPLEFT", 8, -8)
  scrollFrame:SetPoint("BOTTOMRIGHT", -8, 8)
  if scrollFrame.CharCount then scrollFrame.CharCount:Hide() end
  frame.editBox = scrollFrame.EditBox
  frame.editBox:SetAutoFocus(false)
  frame.editBox:SetMultiLine(true)
  frame.editBox:SetFontObject(ChatFontNormal)
  frame.editBox:SetScript("OnEscapePressed", function() frame:Hide() end)

  local selectAll = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
  selectAll:SetSize(110, 24)
  selectAll:SetPoint("BOTTOMRIGHT", -24, 20)
  selectAll:SetText("Select All")
  selectAll:SetScript("OnClick", function()
    frame.editBox:SetFocus()
    frame.editBox:HighlightText()
  end)

  frame.actionButton = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
  frame.actionButton:SetSize(110, 24)
  frame.actionButton:SetPoint("BOTTOMLEFT", 24, 20)
  frame.actionButton:SetText("Import List")
  frame.actionButton:SetScript("OnClick", function()
    if frame.OnPrimaryAction then frame:OnPrimaryAction() end
  end)
  return frame
end

function bankDeposit:ShowExport(destination)
  local frame = createTransferDialog()
  frame:SetTitle(destination == "personal" and "Export Personal List" or "Export Warband List")
  frame.instructions:SetText("One item ID per line. Press Ctrl+C to copy the selected list.")
  frame.OnPrimaryAction = nil
  frame.actionButton:Hide()
  frame.editBox:SetText(self:ExportItems(destination))
  frame:Show()
  frame:Raise()
  frame.editBox:SetFocus()
  frame.editBox:HighlightText()
end

function bankDeposit:ShowImport(destination)
  local frame = createTransferDialog()
  frame:SetTitle(destination == "personal" and "Import Personal List" or "Import Warband List")
  frame.instructions:SetText("Paste one item ID or item link per line, then click Import List.")
  frame.editBox:SetText("")
  frame.actionButton:Show()
  frame.OnPrimaryAction = function(self)
    local result = bankDeposit:ImportItems(self.editBox:GetText(), destination)
    for _, itemID in ipairs(result.changed) do
      displayCache[itemID] = nil
      requestItemData(itemID)
    end
    if result.added > 0 then
      refreshDestination(destination)
      refreshDestination(destination == "personal" and "warband" or "personal")
    end
    self.instructions:SetText(("|cff80ff80Added %d.|r |cffffcc00Duplicates %d; restocking conflicts %d; invalid %d.|r"):format(
      result.added,
      result.duplicate,
      result.conflict or 0,
      result.invalid
    ))
  end
  frame:Show()
  frame:Raise()
  frame.editBox:SetFocus()
end
