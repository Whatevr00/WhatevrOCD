local _, core = ...
local junk = core.AutoJunkLoot
if not junk then return end

local manager
local transferDialog
local merchantButton
local displayCache = {}
local uiEnabled = false

local scopeLabels = {
  warband = "Warband Junk",
  character = "Character Junk",
  protected = "Never Sell",
}

local function requestItemData(itemID)
  if C_Item and C_Item.RequestLoadItemDataByID then
    C_Item.RequestLoadItemDataByID(itemID)
  end
end

local function getItemDisplay(itemID)
  local cached = displayCache[itemID]
  if cached then return cached end
  local name, link, quality, icon
  if C_Item and C_Item.GetItemInfo then
    name, link, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemID)
  end
  if not icon and C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(itemID) end
  cached = {
    name = name or ("Item " .. itemID),
    link = link,
    quality = quality,
    icon = icon or 134400,
    loaded = name ~= nil,
  }
  displayCache[itemID] = cached
  if not cached.loaded then requestItemData(itemID) end
  return cached
end

local function refreshScope(scope)
  if not manager or not manager:IsShown() then return end
  local list = manager.lists and manager.lists[scope]
  if list then list:Refresh() end
end

local function refreshScopes(scopes)
  for scope in pairs(scopes or {}) do refreshScope(scope) end
  if junk.Rules then junk.Rules:RefreshAll() end
end

function junk:OnBankOwnershipChanged(scopes)
  for scope in pairs(scopes or {}) do refreshScope(scope) end
end

local function addItem(value, scope)
  local itemID, duplicate, changedScopes, reason = junk:AddItem(value, scope)
  if not itemID then return false end
  if reason == "bank-managed" then return false, false, reason end
  displayCache[itemID] = nil
  requestItemData(itemID)
  refreshScopes(changedScopes)
  return true, duplicate, nil
end

local function createItemList(parent, titleText, scope, width)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(width or 330, 330)

  local title = holder:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT")
  title:SetText(titleText)

  local note = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
  note:SetTextColor(0.56, 0.72, 0.56)
  if scope == "warband" then
    note:SetText("Junk list synced across your Warband.")
  elseif scope == "character" then
    note:SetText("Junk list saved for this character only.")
  else
    note:SetText("Account-wide protection; takes priority over every junk rule.")
  end

  local input = CreateFrame("EditBox", nil, holder, "InputBoxTemplate")
  input:SetHeight(28)
  input:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 5, -7)
  input:SetPoint("RIGHT", holder, "RIGHT", -98, 0)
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
  emptyText:SetText(scope == "protected" and "No protected items." or "No items marked as junk.")

  local function successMessage(duplicate)
    if duplicate then return "|cffffcc00Item is already on this list.|r" end
    if scope == "protected" then return "|cff80ff80Item will never be sold automatically.|r" end
    return "|cff80ff80Item marked as junk; other list assignments were removed.|r"
  end

  local function submit(value)
    local accepted, duplicate, reason = addItem(value, scope)
    if not accepted then
      feedback:SetText(reason == "bank-managed"
        and "|cffff6060Item is managed by Warbank Manager.|r"
        or "|cffff6060Enter a valid item ID or item link.|r")
      return
    end
    input:SetText("")
    input:ClearFocus()
    feedback:SetText(successMessage(duplicate))
  end

  local function receiveItem()
    local cursorType, itemID, itemLink = GetCursorInfo()
    if cursorType == "item" then
      local accepted, duplicate, reason = addItem(itemLink or itemID, scope)
      if accepted then
        ClearCursor()
        input:SetText("")
        feedback:SetText(successMessage(duplicate))
      elseif reason == "bank-managed" then
        feedback:SetText("|cffff6060Item is managed by Warbank Manager.|r")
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
  view:SetElementInitializer("Button", function(row, data)
    if not row.autoJunkInitialized then
      row.autoJunkInitialized = true
      row:RegisterForClicks("LeftButtonUp")
      if row.SetHighlightAtlas then
        row:SetHighlightAtlas("auctionhouse-ui-row-highlight")
      else
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      end
      row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.itemLink then GameTooltip:SetHyperlink(self.itemLink)
        elseif self.itemID and GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemID) end
        GameTooltip:Show()
      end)
      row:SetScript("OnLeave", GameTooltip_Hide)
      row:SetScript("OnClick", function(self)
        if IsShiftKeyDown() and self.itemLink and ChatEdit_InsertLink then ChatEdit_InsertLink(self.itemLink) end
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
      row.remove:SetScript("OnClick", function()
        if junk:RemoveItem(row.itemID, scope) then
          refreshScope(scope)
          if junk.Rules then junk.Rules:RefreshAll() end
        end
      end)
    end
    row.itemID = data.itemID
    row.itemLink = data.link
    row.icon:SetTexture(data.icon)
    row.name:SetText(data.link or (data.name .. " |cff888888(" .. data.itemID .. ")|r"))
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
  if ScrollUtil.AddManagedScrollBarVisibilityBehavior then
    ScrollUtil.AddManagedScrollBarVisibilityBehavior(scrollBox, scrollBar)
  end

  function holder:Refresh()
    local entries = {}
    for itemID in pairs(junk:GetList(scope)) do
      local display = getItemDisplay(itemID)
      entries[#entries + 1] = {
        itemID = itemID, name = display.name, link = display.link, icon = display.icon,
      }
    end
    table.sort(entries, function(left, right)
      local a, b = left.name:lower(), right.name:lower()
      return a == b and left.itemID < right.itemID or a < b
    end)
    emptyText:SetShown(#entries == 0)
    scrollBox:SetDataProvider(CreateDataProvider(entries), true)
  end
  return holder
end

local function createManager()
  if manager then return manager end
  local frame = CreateFrame("Frame", "WhatevrOCD_JunkManager", UIParent, "ButtonFrameTemplate")
  manager = frame
  frame:Hide()
  frame:SetSize(730, 520)
  frame:SetPoint("CENTER")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetTitle("Auto Junk Loot")
  if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(frame) end
  if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(frame) end
  if frame.Inset then frame.Inset:Hide() end
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  frame.CloseButton:SetScript("OnClick", function(self) self:GetParent():Hide() end)
  UISpecialFrames[#UISpecialFrames + 1] = frame:GetName()

  local junkTab = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
  junkTab:SetSize(130, 26)
  junkTab:SetPoint("TOPLEFT", 24, -48)
  junkTab:SetText("Junk Lists")
  local protectedTab = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
  protectedTab:SetSize(130, 26)
  protectedTab:SetPoint("LEFT", junkTab, "RIGHT", 8, 0)
  protectedTab:SetText("Never Sell")

  local description = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  description:SetPoint("BOTTOMLEFT", 24, 18)
  description:SetPoint("BOTTOMRIGHT", -24, 18)
  description:SetJustifyH("LEFT")

  frame.lists = {}
  frame.lists.warband = createItemList(frame, "Warband Junk", "warband", 330)
  frame.lists.warband:SetPoint("TOPLEFT", 24, -88)
  frame.lists.warband:SetPoint("BOTTOMLEFT", description, "TOPLEFT", 0, 14)
  frame.lists.character = createItemList(frame, "Character Junk", "character", 330)
  frame.lists.character:SetPoint("TOPRIGHT", -24, -88)
  frame.lists.character:SetPoint("BOTTOMRIGHT", description, "TOPRIGHT", 0, 14)
  frame.lists.protected = createItemList(frame, "Never Sell", "protected", 682)
  frame.lists.protected:SetPoint("TOPLEFT", 24, -88)
  frame.lists.protected:SetPoint("BOTTOMRIGHT", description, "TOPRIGHT", 0, 14)

  local function showPage(page)
    local junkPage = page == "junk"
    frame.lists.warband:SetShown(junkPage)
    frame.lists.character:SetShown(junkPage)
    frame.lists.protected:SetShown(not junkPage)
    junkTab:SetEnabled(not junkPage)
    protectedTab:SetEnabled(junkPage)
    description:SetText(junkPage
      and "Assigning an item to one junk list removes it from the other and from Never Sell."
      or "Never Sell is account-wide and overrides manual junk, grey-item, relic, and item-level rules.")
    if junkPage then
      frame.lists.warband:Refresh()
      frame.lists.character:Refresh()
    else
      frame.lists.protected:Refresh()
    end
  end
  junkTab:SetScript("OnClick", function() showPage("junk") end)
  protectedTab:SetScript("OnClick", function() showPage("protected") end)
  frame:SetScript("OnShow", function() showPage(frame.page or "junk") end)
  frame.ShowPage = function(_, page) frame.page = page; showPage(page) end
  frame.page = "junk"
  return frame
end

function junk:SetUIEnabled(value)
  uiEnabled = value == true
  if not uiEnabled then
    if manager then manager:Hide() end
    if transferDialog then transferDialog:Hide() end
    if merchantButton then merchantButton:Hide() end
  end
end

function junk:ShowManager(page)
  if not uiEnabled then return end
  local frame = createManager()
  frame:Show()
  frame:Raise()
  frame:ShowPage(page or frame.page or "junk")
end

function junk:ToggleManager()
  if not uiEnabled then return end
  local frame = createManager()
  if frame:IsShown() then frame:Hide() else self:ShowManager() end
end

function junk:OnItemData(itemID)
  if not itemID then return end
  displayCache[itemID] = nil
  if not manager or not manager:IsShown() then return end
  for scope, list in pairs(manager.lists) do
    if junk:GetList(scope)[itemID] then list:Refresh() end
  end
end

local function createTransferDialog()
  if transferDialog then return transferDialog end
  local frame = CreateFrame("Frame", "WhatevrOCD_JunkListTransfer", UIParent, "ButtonFrameTemplate")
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
  frame.instructions:SetPoint("RIGHT", -24, 0)
  frame.instructions:SetJustifyH("LEFT")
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
  selectAll:SetScript("OnClick", function() frame.editBox:SetFocus(); frame.editBox:HighlightText() end)
  frame.actionButton = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
  frame.actionButton:SetSize(110, 24)
  frame.actionButton:SetPoint("BOTTOMLEFT", 24, 20)
  frame.actionButton:SetText("Import List")
  frame.actionButton:SetScript("OnClick", function()
    if frame.OnPrimaryAction then frame:OnPrimaryAction() end
  end)
  return frame
end

function junk:ShowExport(scope)
  if not uiEnabled then return end
  local frame = createTransferDialog()
  frame:SetTitle("Export " .. scopeLabels[scope] .. " List")
  frame.instructions:SetText("One item ID per line. Press Ctrl+C to copy the selected list.")
  frame.OnPrimaryAction = nil
  frame.actionButton:Hide()
  frame.editBox:SetText(self:ExportItems(scope))
  frame:Show()
  frame:Raise()
  frame.editBox:SetFocus()
  frame.editBox:HighlightText()
end

function junk:ShowImport(scope)
  if not uiEnabled then return end
  local frame = createTransferDialog()
  frame:SetTitle("Import " .. scopeLabels[scope] .. " List")
  frame.instructions:SetText("Paste one item ID or item link per line, then click Import List.")
  frame.editBox:SetText("")
  frame.actionButton:Show()
  frame.OnPrimaryAction = function(self)
    local result = junk:ImportItems(self.editBox:GetText(), scope)
    for _, itemID in ipairs(result.changedItems) do
      displayCache[itemID] = nil
      requestItemData(itemID)
    end
    refreshScopes(result.changedScopes)
    self.instructions:SetText(("|cff80ff80Added %d.|r |cffffcc00Duplicates %d; bank conflicts %d; invalid %d.|r"):format(
      result.added, result.duplicate, result.conflict, result.invalid
    ))
  end
  frame:Show()
  frame:Raise()
  frame.editBox:SetFocus()
end

function junk:UpdateMerchantButton()
  if not MerchantFrame then return end
  if not merchantButton then
    merchantButton = CreateFrame("Button", nil, MerchantFrame, "SharedButtonTemplate")
    merchantButton:SetSize(112, 32)
    merchantButton:SetText("Junk Lists")
    merchantButton:SetScript("OnClick", function() junk:ToggleManager() end)
  end
  merchantButton:ClearAllPoints()
  local dropdown = MerchantFrame.FilterDropdown or MerchantFrameLootFilter
  if dropdown then
    merchantButton:SetPoint("RIGHT", dropdown, "LEFT", -8, 0)
  else
    merchantButton:SetPoint("TOPRIGHT", MerchantFrame, "TOPRIGHT", -292, -58)
  end
  merchantButton:SetShown(uiEnabled and self:GetSetting("showMerchantButton"))
end
