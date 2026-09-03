local _, core = ...
local restocking = core.Restocking
if not restocking then return end

local page
local displayCache = {}
local inventoryListenerRegistered = false
local eventFrame = CreateFrame("Frame")
local inventoryRefreshPending = false
local HandleInventoryBatch

local function requestItemData(itemID)
  if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
end

local function getDisplay(itemID)
  local cached = displayCache[itemID]
  if cached then return cached end
  local name, link, quality, icon
  if C_Item and C_Item.GetItemInfo then
    name, link, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemID)
  end
  if not icon and C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(itemID) end
  cached = { name = name or ("Item " .. itemID), link = link, quality = quality, icon = icon or 134400 }
  displayCache[itemID] = cached
  if not name then requestItemData(itemID) end
  return cached
end

local function refreshManager()
  if core.InventoryManager then core.InventoryManager:RefreshSelected() end
end

local function addRule(value)
  local parsedItemID = core.ItemOwnership:ParseItemID(value)
  if parsedItemID and restocking:HasRule(parsedItemID) then return true, true end
  local itemID, duplicate = restocking:AddRule(value, 1, "warband")
  if not itemID then return false end
  displayCache[itemID] = nil
  requestItemData(itemID)
  refreshManager()
  return true, duplicate
end

function restocking:ShowExport()
  if not core.InventoryManager:IsEnabled() then return end
  core.InventoryManager:ShowExport({
    title="Export Restocking Rules",
    instructions="Format: itemID,target,bank. Press Ctrl+C to copy the selected rules.",
    text=self:ExportRules(),
  })
end

function restocking:ShowImport()
  if not core.InventoryManager:IsEnabled() then return end
  core.InventoryManager:ShowImport({
    title="Import Restocking Rules",
    instructions="Paste one itemID,target,bank rule per line, then click Import Rules.",
    actionText="Import Rules",
    import=function(text) return restocking:ImportRules(text) end,
    summary=function(result)
      for _, itemID in ipairs(result.changed) do displayCache[itemID] = nil; requestItemData(itemID) end
      return ("|cff80ff80Added %d; updated %d.|r |cffffcc00Duplicates %d; invalid %d.|r")
        :format(result.added, result.updated, result.duplicate, result.invalid)
    end,
  })
end

local function setBankDropdown(row, bank)
  UIDropDownMenu_SetSelectedValue(row.bankDropdown, bank)
  UIDropDownMenu_SetText(row.bankDropdown, bank == "personal" and "Personal" or "Warband")
end

function restocking:CreateManagerPage(parent)
  if page then return page end
  local frame = CreateFrame("Frame", nil, parent)
  page = frame

  local input = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
  input:SetSize(270, 28)
  input:SetPoint("TOPLEFT", 5, -6)
  input:SetAutoFocus(false)
  input:SetMaxLetters(255)
  input:SetTextInsets(6, 6, 0, 0)
  input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  local addButton = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
  addButton:SetSize(90, 24)
  addButton:SetPoint("LEFT", input, "RIGHT", 8, 0)
  addButton:SetText("Add Item")
  local feedback = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  feedback:SetPoint("LEFT", addButton, "RIGHT", 12, 0)
  feedback:SetText("Drag an item here or enter an item ID/link.")

  local function submit(value)
    local accepted, duplicate = addRule(value)
    if not accepted then feedback:SetText("|cffff6060Enter a valid item ID or item link.|r") return end
    input:SetText("")
    input:ClearFocus()
    feedback:SetText(duplicate and "|cffffcc00Rule already exists.|r" or "|cff80ff80Rule added with target 1.|r")
  end
  local function receiveItem()
    local cursorType, itemID, itemLink = GetCursorInfo()
    if cursorType == "item" then
      local accepted, duplicate = addRule(itemLink or itemID)
      if accepted then
        ClearCursor()
        input:SetText("")
        feedback:SetText(duplicate and "|cffffcc00Rule already exists.|r" or "|cff80ff80Rule added with target 1.|r")
      end
    end
  end
  input:SetScript("OnEnterPressed", function(self) submit(self:GetText()) end)
  input:SetScript("OnReceiveDrag", receiveItem)
  addButton:SetScript("OnClick", function() submit(input:GetText()) end)
  addButton:SetScript("OnReceiveDrag", receiveItem)

  local header = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  header:SetPoint("TOPLEFT", input, "BOTTOMLEFT", 0, -12)
  header:SetText("Item")
  local carriedHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  carriedHeader:SetPoint("LEFT", frame, "TOPLEFT", 345, -56)
  carriedHeader:SetText("Carried")
  local targetHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  targetHeader:SetPoint("LEFT", frame, "TOPLEFT", 420, -56)
  targetHeader:SetText("Target")
  local sourceHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  sourceHeader:SetPoint("LEFT", frame, "TOPLEFT", 488, -56)
  sourceHeader:SetText("Storage")

  local inset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
  inset:SetPoint("TOPLEFT", 0, -68)
  inset:SetPoint("BOTTOMRIGHT", 0, 48)
  local scrollBox = CreateFrame("Frame", nil, inset, "WowScrollBoxList")
  scrollBox:SetPoint("TOPLEFT", 6, -6)
  scrollBox:SetPoint("BOTTOMRIGHT", -22, 6)
  inset:EnableMouse(true)
  inset:SetScript("OnReceiveDrag", receiveItem)
  scrollBox:EnableMouse(true)
  scrollBox:SetScript("OnReceiveDrag", receiveItem)
  local scrollBar = CreateFrame("EventFrame", nil, inset, "MinimalScrollBar")
  scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 5, 0)
  scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 5, 0)
  local emptyText = inset:CreateFontString(nil, "ARTWORK", "GameFontDisable")
  emptyText:SetPoint("CENTER")
  emptyText:SetText("No restocking rules configured.")

  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(40)
  view:SetElementInitializer("Button", function(row, elementData)
    if not row.restockingInitialized then
      row.restockingInitialized = true
      row:RegisterForClicks("LeftButtonUp")
      row:SetScript("OnReceiveDrag", receiveItem)
      if row.SetHighlightAtlas then row:SetHighlightAtlas("auctionhouse-ui-row-highlight") end
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(30, 30)
      row.icon:SetPoint("LEFT", 2, 0)
      row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
      row.name:SetWidth(295)
      row.name:SetJustifyH("LEFT")
      row.name:SetWordWrap(false)
      row.carried = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      row.carried:SetPoint("LEFT", 340, 0)
      row.carried:SetWidth(60)
      row.target = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
      row.target:SetSize(52, 24)
      row.target:SetPoint("LEFT", 413, 0)
      row.target:SetAutoFocus(false)
      row.target:SetNumeric(true)
      row.target:SetMaxLetters(7)
      row.target:SetJustifyH("CENTER")
      row.target:SetScript("OnReceiveDrag", receiveItem)
      row.target:SetScript("OnEscapePressed", function(self) self:ClearFocus() row.target:SetText(row.savedTarget or 1) end)
      row.target:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
      row.target:SetScript("OnEditFocusLost", function(self)
        local value = math.floor(tonumber(self:GetText()) or 0)
        if value < 1 or not restocking:SetTarget(row.itemID, value) then
          self:SetText(row.savedTarget or 1)
        else
          row.savedTarget = value
        end
      end)
      row.bankDropdown = CreateFrame("Frame", nil, row, "UIDropDownMenuTemplate")
      row.bankDropdown:SetPoint("LEFT", 458, -2)
      row.bankDropdown:SetScript("OnReceiveDrag", receiveItem)
      UIDropDownMenu_SetWidth(row.bankDropdown, 90)
      UIDropDownMenu_Initialize(row.bankDropdown, function()
        for _, value in ipairs({ "warband", "personal" }) do
          local info = UIDropDownMenu_CreateInfo()
          info.text = value == "personal" and "Personal" or "Warband"
          info.value = value
          local rule = restocking:GetRules()[row.itemID]
          info.checked = rule and rule.bank == value or false
          info.func = function()
            if restocking:SetBank(row.itemID, value) then refreshManager() end
          end
          UIDropDownMenu_AddButton(info)
        end
      end)
      row.remove = CreateFrame("Button", nil, row, "SharedButtonTemplate")
      row.remove:SetSize(66, 22)
      row.remove:SetPoint("RIGHT", -2, 0)
      row.remove:SetText("Remove")
      row.remove:SetScript("OnReceiveDrag", receiveItem)
      row.remove:SetScript("OnClick", function()
        if restocking:RemoveRule(row.itemID) then refreshManager() end
      end)
      row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.itemLink then GameTooltip:SetHyperlink(self.itemLink) elseif GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemID) end
        GameTooltip:Show()
      end)
      row:SetScript("OnLeave", GameTooltip_Hide)
      row:SetScript("OnClick", function(self)
        if IsShiftKeyDown() and self.itemLink and ChatEdit_InsertLink then ChatEdit_InsertLink(self.itemLink) end
      end)
    end

    row.itemID = elementData.itemID
    row.itemLink = elementData.link
    row.savedTarget = elementData.target
    row.icon:SetTexture(elementData.icon)
    row.name:SetText(elementData.link or (elementData.name .. " |cff888888(" .. elementData.itemID .. ")|r"))
    row.carried:SetText(elementData.carried)
    row.target:SetText(elementData.target)
    setBankDropdown(row, elementData.bank)
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
  if ScrollUtil.AddManagedScrollBarVisibilityBehavior then ScrollUtil.AddManagedScrollBarVisibilityBehavior(scrollBox, scrollBar) end

  local exportButton = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
  exportButton:SetSize(120, 24)
  exportButton:SetPoint("BOTTOMLEFT", 0, 10)
  exportButton:SetText("Export Rules")
  exportButton:SetScript("OnClick", function() restocking:ShowExport() end)
  local importButton = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
  importButton:SetSize(120, 24)
  importButton:SetPoint("LEFT", exportButton, "RIGHT", 8, 0)
  importButton:SetText("Import Rules")
  importButton:SetScript("OnClick", function() restocking:ShowImport() end)
  local note = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  note:SetPoint("LEFT", importButton, "RIGHT", 14, 0)
  note:SetPoint("RIGHT", -4, 0)
  note:SetJustifyH("LEFT")
  note:SetText("Rules are character-specific. Storage selects the bank used for each item.")

  function frame:Refresh()
    local rules = restocking:GetRules()
    local carriedCounts = restocking:BuildCounts(restocking:GetCarriedBags(), rules)
    local entries = {}
    for itemID, rule in pairs(rules) do
      local display = getDisplay(itemID)
      entries[#entries + 1] = {
        itemID = itemID, target = rule.target, bank = rule.bank,
        name = display.name, link = display.link, icon = display.icon,
        carried = carriedCounts[itemID] or 0,
      }
    end
    table.sort(entries, function(left, right)
      local leftName, rightName = left.name:lower(), right.name:lower()
      return leftName == rightName and left.itemID < right.itemID or leftName < rightName
    end)
    emptyText:SetShown(#entries == 0)
    scrollBox:SetDataProvider(CreateDataProvider(entries), true)
  end
  function frame:ContainsItem(itemID) return restocking:HasRule(itemID) end
  return frame
end

function restocking:SetManagerEventsEnabled(value)
  if value == true then
    if not inventoryListenerRegistered then
      inventoryListenerRegistered = core:RegisterInventoryBatchListener("restockingUI", HandleInventoryBatch) == true
    end
    eventFrame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
    eventFrame:RegisterEvent("BANKFRAME_OPENED")
    eventFrame:RegisterEvent("BANKFRAME_CLOSED")
  else
    inventoryRefreshPending = false
    if inventoryListenerRegistered then
      inventoryListenerRegistered = not core:UnregisterInventoryBatchListener("restockingUI", HandleInventoryBatch)
    end
    eventFrame:UnregisterAllEvents()
  end
end

HandleInventoryBatch = function(active)
  if not active and inventoryRefreshPending then
    inventoryRefreshPending = false
    if core.InventoryManager:IsEnabled() and page and page:IsShown() then core.InventoryManager:RefreshSelected() end
  end
end

eventFrame:SetScript("OnEvent", function(_, event, itemID, succeeded)
  if event == "ITEM_DATA_LOAD_RESULT" and type(itemID) == "number" then
    if not restocking:HasRule(itemID) then return end
    if succeeded then displayCache[itemID] = nil end
  end
  if core.InventoryManager:IsEnabled() and page and page:IsShown() then
    if event == "BAG_UPDATE_DELAYED" and core.IsInventoryBatchActive and core:IsInventoryBatchActive() then
      inventoryRefreshPending = true
    else
      core.InventoryManager:RefreshSelected()
    end
  end
end)

core.InventoryManager:RegisterPage("restocking", 30, function(parent)
  local managerPage = restocking:CreateManagerPage(parent)
  page = managerPage
  return managerPage
end)
