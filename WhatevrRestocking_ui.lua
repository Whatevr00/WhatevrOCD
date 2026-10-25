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
  row.bankDropdown:SetText(bank == "personal" and "Personal" or "Warband")
  row.bankDropdown:GenerateMenu()
end

function restocking:CreateManagerPage(parent)
  if page then return page end
  local frame = CreateFrame("Frame", nil, parent)
  local targetDrafts, activeTarget, refreshPending = {}, nil, false
  local manager=core.InventoryManager
  local _,subtitle=manager:CreatePageHeading(frame,"Restocking",
    "Keep a target quantity of each item in your bags. Choose which bank supplies it. Rules are Character-Specific.")
  local entryRow=manager:CreateEntryRow(frame,subtitle)
  local input,addButton=manager:CreateItemEntry(frame,entryRow)
  local feedback=manager:CreateListFeedback(frame,entryRow,true)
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

  local header,inset,scrollBox,scrollBar=manager:CreateListInset(frame,entryRow)
  manager:CreateListColumns(frame,header,scrollBox,{
    {text="Carried",width=64,x=-358},
    {text="Target",width=64,x=-284},
    {text="Bank",width=90,x=-210},
  })
  inset:EnableMouse(true)
  inset:SetScript("OnReceiveDrag", receiveItem)
  scrollBox:EnableMouse(true)
  scrollBox:SetScript("OnReceiveDrag", receiveItem)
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
      row.target:SetScript("OnEditFocusGained", function(self) activeTarget=self end)
      row.target:SetScript("OnTextChanged", function(self)
        if not self.binding and row.itemID then targetDrafts[row.itemID]=self:GetText() end
      end)
      row.target:SetScript("OnEscapePressed", function(self)
        targetDrafts[row.itemID]=nil
        self.binding=true; self:SetText(row.savedTarget or 1); self.binding=false
        self.cancelled=true; self:ClearFocus(); self.cancelled=false
      end)
      row.target:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
      row.target:SetScript("OnEditFocusLost", function(self)
        if activeTarget==self then activeTarget=nil end
        RunAction("target", function()
          if not self.cancelled then
            local value = math.floor(tonumber(self:GetText()) or 0)
            if value < 1 or not restocking:SetTarget(row.itemID, value) then
              self.binding=true; self:SetText(row.savedTarget or 1); self.binding=false
            else row.savedTarget=value end
          end
          targetDrafts[row.itemID]=nil
          if refreshPending then refreshPending=false; refreshManager() end
        end)
      end)
      row.bankDropdown = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
      row.bankDropdown:SetPoint("RIGHT", row, "RIGHT", -80, -2)
      row.bankDropdown:SetScript("OnReceiveDrag", receiveItem)
      row.bankDropdown:SetWidth(110)
      row.bankDropdown:SetupMenu(function(_, root)
        for _, value in ipairs({ "warband", "personal" }) do
          root:CreateRadio(value == "personal" and "Personal" or "Warband", function()
            local rule = restocking:GetRules()[row.itemID]
            return rule and rule.bank == value or false
          end, function()
            RunAction("bank", function()
              if restocking:SetBank(row.itemID, value) then refreshManager() end
            end)
          end)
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
    row.target.binding=true
    row.target:SetText(targetDrafts[elementData.itemID] or elementData.target)
    row.target.binding=false
    setBankDropdown(row, elementData.bank)
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
  if ScrollUtil.AddManagedScrollBarVisibilityBehavior then ScrollUtil.AddManagedScrollBarVisibilityBehavior(scrollBox, scrollBar) end

  function frame:Refresh()
    -- Keep the live edit box (and focus) intact while bag/item-data updates arrive.
    if activeTarget and activeTarget:HasFocus() then refreshPending=true; return end
    local rules = restocking:GetRules()
    for id in pairs(targetDrafts) do if not rules[id] then targetDrafts[id]=nil end end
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
