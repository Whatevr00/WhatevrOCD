local _, core = ...
local restocking = core.Restocking
if not restocking then return end

local page
local inventoryListenerRegistered = false
local eventFrame = CreateFrame("Frame")
local inventoryRefreshPending = false
local HandleInventoryBatch
local SafeCall = assert(core.SafeCall, "WhatevrOCD safe call helper must load first")

local function RunAction(id, callback)
  return core:RunProtected("restocking.ui." .. id, "Restocking UI action '" .. id .. "'", callback)
end

local function refreshManager()
  if core.InventoryManager then core.InventoryManager:RefreshSelected() end
end

local function addRule(value)
  local parsedItemID = core:ParseItemID(value)
  if parsedItemID and restocking:HasRule(parsedItemID) then return true, true end
  local itemID, duplicate = restocking:AddRule(value, 1, "warband")
  if not itemID then return false end
  core.InventoryManager:InvalidateItem(itemID)
  return true, duplicate
end

local function setBankDropdown(row, bank)
  UIDropDownMenu_SetSelectedValue(row.bankDropdown, bank)
  UIDropDownMenu_SetText(row.bankDropdown, bank == "personal" and "Personal" or "Warband")
end

function restocking:CreateManagerPage(parent)
  if page then return page end
  local frame = CreateFrame("Frame", nil, parent)
  local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 0, 0); title:SetJustifyH("LEFT"); title:SetText("Restocking")
  local subtitle = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  subtitle:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -28)
  subtitle:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -28)
  subtitle:SetJustifyH("LEFT")
  subtitle:SetText("Keep a target quantity of each item in your bags. Choose which bank supplies it. Rules are Character-Specific.")
  local entryRow = CreateFrame("Frame", nil, frame)
  entryRow:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, -23)
  entryRow:SetPoint("TOPRIGHT", subtitle, "BOTTOMRIGHT", 0, -23)
  entryRow:SetHeight(28)
  local input = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
  input:SetSize(150, 28)
  input:SetPoint("TOPRIGHT", entryRow, "TOPRIGHT", -98, 0)
  input:SetAutoFocus(false)
  input:SetMaxLetters(255)
  input:SetTextInsets(6, 6, 0, 0)
  input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  local addButton = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
  addButton:SetSize(90, 24)
  addButton:SetPoint("LEFT", input, "RIGHT", 8, 0)
  addButton:SetText("Add Item")
  local feedback = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  feedback:SetPoint("LEFT", entryRow, "LEFT", 0, 0)
  local function ResizeFeedback()
    feedback:SetWidth(math.max(1, frame:GetWidth() - 260))
  end
  frame:HookScript("OnSizeChanged", ResizeFeedback)
  ResizeFeedback()
  feedback:SetJustifyH("LEFT"); feedback:SetText("")
  local placeholder = input:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  placeholder:SetPoint("LEFT", 6, 0); placeholder:SetPoint("RIGHT", -6, 0)
  placeholder:SetJustifyH("LEFT"); placeholder:SetText("Item ID or item link")
  local function UpdateInput()
    local hasText = (input:GetText() or ""):find("%S") ~= nil
    placeholder:SetShown(not hasText and not input:HasFocus())
    addButton:SetEnabled(hasText)
  end
  input:SetScript("OnTextChanged", UpdateInput)
  input:SetScript("OnEditFocusGained", UpdateInput)
  input:SetScript("OnEditFocusLost", UpdateInput)
  UpdateInput()
  local feedbackKey = "restocking.ui.feedback"
  local function SetFeedback(text, temporary)
    core:CancelDeferred(feedbackKey)
    feedback:SetText(text)
    if temporary then
      core:Defer(feedbackKey, 2, function() feedback:SetText("") end, "inventoryAutomation")
    end
  end
  frame:HookScript("OnHide", function()
    core:CancelDeferred(feedbackKey); feedback:SetText("")
  end)

  local function submit(value)
    local accepted, duplicate = addRule(value)
    if not accepted then SetFeedback("|cffff6060Enter a valid item ID or item link.|r") return end
    input:SetText("")
    input:ClearFocus()
    SetFeedback(duplicate and "|cffffcc00Rule already exists.|r" or "|cff80ff80Rule added with target 1.|r", true)
  end
  local function receiveItemUnsafe()
    local readCursor, cursorType, itemID, itemLink = SafeCall(GetCursorInfo)
    if not readCursor then return end
    if cursorType == "item" then
      local accepted, duplicate = addRule(itemLink or itemID)
      if accepted then
        SafeCall(ClearCursor)
        input:SetText("")
        SetFeedback(duplicate and "|cffffcc00Rule already exists.|r" or "|cff80ff80Rule added with target 1.|r", true)
      end
    end
  end
  local function receiveItem() RunAction("receiveItem", receiveItemUnsafe) end
  input:SetScript("OnEnterPressed", function(self) RunAction("submit", function() submit(self:GetText()) end) end)
  input:SetScript("OnReceiveDrag", receiveItem)
  addButton:SetScript("OnClick", function() RunAction("submit", function() submit(input:GetText()) end) end)
  addButton:SetScript("OnReceiveDrag", receiveItem)

  local header = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  header:SetPoint("TOPLEFT", entryRow, "BOTTOMLEFT", 8, -12); header:SetJustifyH("LEFT"); header:SetText("Item")
  local carriedHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  carriedHeader:SetText("Carried")
  local targetHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  targetHeader:SetText("Target")
  local sourceHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  sourceHeader:SetText("Bank")
  local inset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
  inset:SetPoint("TOPLEFT", header, "BOTTOMLEFT", -8, -5); inset:SetPoint("BOTTOMRIGHT", 0, 0)
  local scrollBox = CreateFrame("Frame", nil, inset, "WowScrollBoxList")
  scrollBox:SetPoint("TOPLEFT", 6, -6)
  scrollBox:SetPoint("BOTTOMRIGHT", -22, 6)
  -- Match the fixed control columns from the right; item names use the remaining space.
  carriedHeader:SetPoint("BOTTOMLEFT", scrollBox, "TOPRIGHT", -358, 11)
  targetHeader:SetPoint("BOTTOMLEFT", scrollBox, "TOPRIGHT", -284, 11)
  sourceHeader:SetPoint("BOTTOMLEFT", scrollBox, "TOPRIGHT", -210, 11)
  carriedHeader:SetWidth(64); carriedHeader:SetJustifyH("LEFT")
  targetHeader:SetWidth(64); targetHeader:SetJustifyH("LEFT")
  sourceHeader:SetWidth(90); sourceHeader:SetJustifyH("LEFT")
  core.InventoryManager:CreateColumnTexture(frame, header, carriedHeader, "LEFT", -7)
  core.InventoryManager:CreateColumnTexture(frame, carriedHeader, targetHeader, "LEFT", -7)
  core.InventoryManager:CreateColumnTexture(frame, targetHeader, sourceHeader, "LEFT", -7)
  core.InventoryManager:CreateColumnTexture(frame, sourceHeader, sourceHeader, "RIGHT", 142)
  inset:EnableMouse(true)
  inset:SetScript("OnReceiveDrag", receiveItem)
  scrollBox:EnableMouse(true)
  scrollBox:SetScript("OnReceiveDrag", receiveItem)
  local scrollBar = CreateFrame("EventFrame", nil, inset, "MinimalScrollBar")
  scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 5, 0)
  scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 5, 0)
  local emptyText = inset:CreateFontString(nil, "ARTWORK", "GameFontDisable")
  emptyText:SetPoint("BOTTOM", inset, "CENTER", 0, 4)
  emptyText:SetText("No restocking rules")
  local emptyHint = inset:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  emptyHint:SetPoint("TOPLEFT", inset, "LEFT", 14, -4)
  emptyHint:SetPoint("TOPRIGHT", inset, "RIGHT", -14, -4)
  emptyHint:SetJustifyH("CENTER")
  emptyHint:SetText("Add an item above, then set how many to keep.")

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
      row.iconBorder=core.InventoryManager:AddItemBorder(row,row.icon,34)
      row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
      row.name:SetJustifyH("LEFT")
      row.name:SetWordWrap(false)
      row.carried = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      row.carried:SetPoint("RIGHT", row, "RIGHT", -294, 0)
      row.carried:SetWidth(64); row.carried:SetJustifyH("CENTER")
      row.name:SetPoint("RIGHT", row.carried, "LEFT", -12, 0)
      row.target = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
      row.target:SetSize(52, 24)
      row.target:SetPoint("RIGHT", row, "RIGHT", -226, 0)
      row.target:SetAutoFocus(false)
      row.target:SetNumeric(true)
      row.target:SetMaxLetters(7)
      row.target:SetJustifyH("CENTER")
      row.target:SetScript("OnReceiveDrag", receiveItem)
      row.target:SetScript("OnEscapePressed", function(self) self:SetText(row.savedTarget or 1); self:ClearFocus() end)
      row.target:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
      row.target:SetScript("OnEditFocusLost", function(self)
        RunAction("target", function()
          local value = math.floor(tonumber(self:GetText()) or 0)
          if value < 1 or not restocking:SetTarget(row.itemID, value) then
            self:SetText(row.savedTarget or 1)
          else
            row.savedTarget = value
          end
        end)
      end)
      row.bankDropdown = CreateFrame("Frame", nil, row, "UIDropDownMenuTemplate")
      row.bankDropdown:SetPoint("RIGHT", row, "RIGHT", -80, -2)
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
            RunAction("bank", function()
              if restocking:SetBank(row.itemID, value) then refreshManager() end
            end)
          end
          UIDropDownMenu_AddButton(info)
        end
      end)
      row.remove = CreateFrame("Button", nil, row)
      local removeLabel = row.remove:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
      removeLabel:SetPoint("CENTER"); row.remove:SetFontString(removeLabel)
      row.remove:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      row.remove:SetSize(66, 22)
      row.remove:SetPoint("RIGHT", -2, 0)
      row.remove:SetText("Remove")
      row.remove:SetScript("OnReceiveDrag", receiveItem)
      row.remove:SetScript("OnClick", function()
        RunAction("remove", function()
          if restocking:RemoveRule(row.itemID) then refreshManager() end
        end)
      end)
      row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.itemLink then GameTooltip:SetHyperlink(self.itemLink) elseif GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemID) end
        GameTooltip:Show()
      end)
      row:SetScript("OnLeave", GameTooltip_Hide)
      row:SetScript("OnClick", function(self)
        core.InventoryManager:HandleItemClick(self.itemID,self.itemLink)
      end)
    end

    row.itemID = elementData.itemID
    row.itemLink = elementData.link
    row.savedTarget = elementData.target
    row.icon:SetTexture(elementData.icon)
    row.name:SetText((elementData.link or (elementData.name .. " |cff888888(" .. elementData.itemID .. ")|r")))
    local countColor = elementData.carried == 0 and "|cff999999"
      or elementData.carried < elementData.target and "|cffffcc00" or "|cff80ff80"
    row.carried:SetText(countColor .. elementData.carried .. "|r")
    row.target:SetText(elementData.target)
    setBankDropdown(row, elementData.bank)
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
  if ScrollUtil.AddManagedScrollBarVisibilityBehavior then ScrollUtil.AddManagedScrollBarVisibilityBehavior(scrollBox, scrollBar) end

  function frame:Refresh()
    local rules = restocking:GetRules()
    local carriedCounts = restocking:BuildCounts(restocking:GetCarriedBags(), rules)
    local entries = {}
    for itemID, rule in pairs(rules) do
      local display = core.InventoryManager:GetItemDisplay(itemID)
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
    emptyHint:SetShown(#entries == 0)
    scrollBox:SetDataProvider(CreateDataProvider(entries), true)
  end
  function frame:ContainsItem(itemID) return restocking:HasRule(itemID) end
  page = frame
  return page
end

function restocking:SetManagerEventsEnabled(value)
  if value == true then
    if not inventoryListenerRegistered then
      inventoryListenerRegistered = core:RegisterInventoryBatchListener("restockingUI", HandleInventoryBatch) == true
    end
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

eventFrame:SetScript("OnEvent", function(_, event)
  core:RunProtected("restockingUI.event." .. tostring(event), "Restocking UI event '" .. tostring(event) .. "'", function()
    if core.InventoryManager:IsEnabled() and page and page:IsShown() then
      if event == "BAG_UPDATE_DELAYED" and core.IsInventoryBatchActive and core:IsInventoryBatchActive() then
        inventoryRefreshPending = true
      else
        core.InventoryManager:RefreshSelected()
      end
    end
  end)
end)

core.InventoryManager:RegisterPage("restocking", 30, function(parent)
  local managerPage = restocking:CreateManagerPage(parent)
  page = managerPage
  return managerPage
end)
