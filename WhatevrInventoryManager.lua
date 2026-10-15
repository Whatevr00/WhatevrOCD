local _, core = ...

local Manager = core.InventoryManager or {}
core.InventoryManager = Manager

local pages = {}
local pageOrder = {}
local displayCache = {}
local itemLoadRetries = {}
local frame
local transferDialog
local selectedTab = "junk"
local enabled = false
local ownershipListenerRegistered = false
local slashHandlers = {}
local settingsCategory
local itemDataFrame
local REFRESH_KEY = "inventoryManager.refresh"
local ITEM_RETRY_OWNER = "inventoryManager.itemData"
local managerConstructionFailed = false
local transferDialogConstructionFailed = false
local failedPages = {}
local failedPageRefreshes = {}
local IsSecretValue = issecretvalue or function() return false end
local SafeCall = assert(core.SafeCall, "WhatevrOCD safe call helper must load first")

local components = {
  { id="bank", get=function() return core.AutoBankDeposit end, settings=true },
  { id="restocking", get=function() return core.Restocking end },
  { id="junk", get=function() return core.AutoJunkLoot end, settings=true },
}
local enabledComponents = {}

local function ReportError(message)
  local handler = geterrorhandler and geterrorhandler()
  if type(handler) == "function" then handler(message) end
end

local function RequestItemData(itemID)
  local request = C_Item and C_Item.RequestLoadItemDataByID
  return type(request) == "function" and pcall(request, itemID) or false
end

function Manager:GetItemDisplay(itemID)
  itemID = core:ParseItemID(itemID)
  if not itemID then return nil end
  local cached = displayCache[itemID]
  if cached then return cached end
  local getInfo = C_Item and C_Item.GetItemInfo
  if type(getInfo) ~= "function" then
    return { itemID=itemID, name="Item " .. itemID, icon=134400, loaded=false, failed=true }
  end
  local results = { pcall(getInfo, itemID) }
  if not results[1] then
    return { itemID=itemID, name="Item " .. itemID, icon=134400, loaded=false, failed=true }
  end
  local name, link, quality, icon = results[2], results[3], results[4], results[11]
  if IsSecretValue(name) or IsSecretValue(link) or IsSecretValue(quality) or IsSecretValue(icon) then
    return { itemID=itemID, name="Item " .. itemID, icon=134400, loaded=false, failed=true }
  end
  if not icon and C_Item and type(C_Item.GetItemIconByID) == "function" then
    local succeeded, resolvedIcon = pcall(C_Item.GetItemIconByID, itemID)
    if succeeded and not IsSecretValue(resolvedIcon) then icon = resolvedIcon end
  end
  cached = {
    itemID=itemID, name=name or ("Item " .. itemID), link=link, quality=quality,
    icon=type(icon) == "number" and icon or 134400, loaded=name ~= nil, pending=name == nil,
  }
  displayCache[itemID] = cached
  if cached.pending and not RequestItemData(itemID) then
    cached.pending = nil
    cached.failed = true
  end
  return cached
end

function Manager:InvalidateItem(itemID)
  if itemID then displayCache[itemID] = nil else wipe(displayCache) end
  local page = frame and frame.pages and frame.pages[selectedTab]
  if not itemID or not page or not page.ContainsItem or page:ContainsItem(itemID) then self:RefreshSelected() end
end

function Manager:HandleItemDataResult(itemID, succeeded)
  if type(itemID) ~= "number" then return end
  local retryKey = "inventoryManager.itemData." .. itemID
  if succeeded then
    if not displayCache[itemID] then return end
    core:CancelDeferred(retryKey)
    itemLoadRetries[itemID] = nil
    self:InvalidateItem(itemID)
    return
  end
  local cached = displayCache[itemID]
  if not cached or not cached.pending then return end
  cached.pending = nil
  cached.failed = true
  self:RefreshSelected()
  if itemLoadRetries[itemID] then return end
  itemLoadRetries[itemID] = true
  core:Defer(retryKey, 0.5, function()
    if not enabled or displayCache[itemID] ~= cached then return end
    cached.failed = nil
    cached.pending = true
    if not RequestItemData(itemID) then
      cached.pending = nil
      cached.failed = true
    end
    Manager:RefreshSelected()
  end, ITEM_RETRY_OWNER)
end

function Manager:InvalidateItems(itemIDs)
  for _, itemID in ipairs(itemIDs or {}) do displayCache[itemID] = nil end
end

function Manager:RegisterPage(id, order, factory, label)
  local valid = type(id) == "string" and id ~= "" and type(factory) == "function"
    and (order == nil or type(order) == "number")
    and (label == nil or type(label) == "string" and label ~= "")
  if not valid or pages[id] then
    local handler = geterrorhandler and geterrorhandler()
    if type(handler) == "function" then
      handler(("WhatevrOCD invalid or duplicate Inventory Manager page '%s'"):format(tostring(id)))
    end
    return false
  end
  pages[id] = { id=id, order=order or 100, factory=factory, label=label }
  pageOrder[#pageOrder + 1] = id
  table.sort(pageOrder, function(left, right)
    if pages[left].order == pages[right].order then return left < right end
    return pages[left].order < pages[right].order
  end)
  return true
end

function Manager:IsEnabled()
  return enabled
end

function Manager:RegisterSettings()
  if settingsCategory then return settingsCategory end
  if not core.SettingsHelpers or not core.SettingsHelpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "CreateElementInitializer", "RegisterAddOnCategory"
    ) or not SettingsPanel or not SettingsPanel.GetLayout then return end
  local root = core.GetRootCategory and core:GetRootCategory()
  if not root then return end
  local category = Settings.RegisterVerticalLayoutSubcategory(root, "Inventory Automation")
  core.SettingsHelpers:AddHeader(category, "Inventory Manager")
  core.SettingsHelpers:AddButtonRow(category, {
    leftText="Open Inventory Manager",
    leftCallback=function() Manager:Show() end,
    hint="Opens Junk, Deposits, and Restocking in one window.",
  })
  Settings.RegisterAddOnCategory(category)
  settingsCategory = category
  return settingsCategory
end

function Manager:GetSettingsCategory()
  return settingsCategory
end

function Manager:CreateItemList(parent, config)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(config.width or 330, 330)
  local title = holder:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT")
  title:SetText(config.title)
  local note = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
  note:SetTextColor(0.56, 0.72, 0.56)
  note:SetText(config.note or "")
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
  emptyText:SetText(config.emptyText or "No items assigned.")

  local function Submit(value)
    local accepted, duplicate, reason, itemID = config.add(value)
    if not accepted then
      feedback:SetText((config.failureText and config.failureText(reason)) or "|cffff6060Enter a valid item ID or item link.|r")
      return
    end
    input:SetText("")
    input:ClearFocus()
    if itemID then displayCache[itemID] = nil; RequestItemData(itemID) end
    feedback:SetText((config.successText and config.successText(duplicate)) or "|cff80ff80Item assigned.|r")
    if not config.externalRefresh then holder:Refresh() end
  end
  local function ReceiveItem()
    local readCursor, cursorType, itemID, itemLink = SafeCall(GetCursorInfo)
    if not readCursor then return end
    if cursorType ~= "item" then return end
    local accepted, duplicate, reason, acceptedID = config.add(itemLink or itemID)
    if not accepted then
      feedback:SetText((config.failureText and config.failureText(reason)) or "|cffff6060Unable to assign item.|r")
      return
    end
    SafeCall(ClearCursor)
    input:SetText("")
    acceptedID = acceptedID or itemID
    displayCache[acceptedID] = nil
    RequestItemData(acceptedID)
    feedback:SetText((config.successText and config.successText(duplicate)) or "|cff80ff80Item assigned.|r")
    if not config.externalRefresh then holder:Refresh() end
  end
  local function RunItemAction(id, callback)
    core:RunProtected("inventoryManager.itemList." .. id, "Inventory Manager item-list action", callback)
  end
  input:SetScript("OnEnterPressed", function(self) RunItemAction("submit", function() Submit(self:GetText()) end) end)
  input:SetScript("OnReceiveDrag", function() RunItemAction("receiveDrag", ReceiveItem) end)
  addButton:SetScript("OnClick", function() RunItemAction("add", function() Submit(input:GetText()) end) end)
  addButton:SetScript("OnReceiveDrag", function() RunItemAction("receiveDrag", ReceiveItem) end)
  inset:EnableMouse(true); inset:SetScript("OnReceiveDrag", function() RunItemAction("receiveDrag", ReceiveItem) end)
  scrollBox:EnableMouse(true); scrollBox:SetScript("OnReceiveDrag", function() RunItemAction("receiveDrag", ReceiveItem) end)

  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(36)
  view:SetElementInitializer("Button", function(row, data)
    if not row.inventoryManagerInitialized then
      row.inventoryManagerInitialized = true
      row:RegisterForClicks("LeftButtonUp")
      if row.SetHighlightAtlas then row:SetHighlightAtlas("auctionhouse-ui-row-highlight")
      else row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD") end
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
      row.icon:SetSize(28, 28); row.icon:SetPoint("LEFT", 2, 0)
      row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0); row.name:SetJustifyH("LEFT"); row.name:SetWordWrap(false)
      row.remove = CreateFrame("Button", nil, row, "SharedButtonTemplate")
      row.remove:SetSize(64, 22); row.remove:SetPoint("RIGHT", -2, 0); row.remove:SetText("Remove")
      row.name:SetPoint("RIGHT", row.remove, "LEFT", -6, 0)
      row.remove:SetScript("OnClick", function()
        RunItemAction("remove", function()
          if config.remove(row.itemID) and not config.externalRefresh then holder:Refresh() end
        end)
      end)
    end
    row.itemID, row.itemLink = data.itemID, data.link
    row.icon:SetTexture(data.icon)
    row.name:SetText(data.link or (data.name .. " |cff888888(" .. data.itemID .. ")|r"))
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
  if ScrollUtil.AddManagedScrollBarVisibilityBehavior then ScrollUtil.AddManagedScrollBarVisibilityBehavior(scrollBox, scrollBar) end
  function holder:Refresh()
    local entries = {}
    for itemID in pairs(config.getItems()) do
      local display = Manager:GetItemDisplay(itemID)
      if display then entries[#entries + 1] = display end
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

local function CreateTransferDialog()
  if transferDialog then return transferDialog end
  if transferDialogConstructionFailed then return nil end
  local succeeded, dialog = core:RunProtected("inventoryManager.transferDialog",
    "Inventory Manager transfer-dialog construction", function()
    local created = CreateFrame("Frame", "WhatevrOCD_InventoryTransfer", UIParent, "ButtonFrameTemplate")
    created:Hide(); created:SetSize(450, 400); created:SetPoint("CENTER"); created:SetToplevel(true); created:SetClampedToScreen(true)
    created:SetMovable(true); created:EnableMouse(true); created:RegisterForDrag("LeftButton")
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(created) end
    if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(created) end
    if created.Inset then created.Inset:Hide() end
    created:SetScript("OnDragStart", function(self) self:StartMoving() end)
    created:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    created.CloseButton:SetScript("OnClick", function(self) self:GetParent():Hide() end)
    created.instructions = created:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    created.instructions:SetPoint("TOPLEFT", 24, -52); created.instructions:SetPoint("TOPRIGHT", -24, -52); created.instructions:SetJustifyH("LEFT")
    local inset = CreateFrame("Frame", nil, created, "InsetFrameTemplate")
    inset:SetPoint("TOPLEFT", created.instructions, "BOTTOMLEFT", 0, -10); inset:SetPoint("BOTTOMRIGHT", -24, 54)
    local scrollFrame = CreateFrame("ScrollFrame", nil, inset, "InputScrollFrameTemplate")
    scrollFrame.hideCharCount = true; scrollFrame:SetPoint("TOPLEFT", 8, -8); scrollFrame:SetPoint("BOTTOMRIGHT", -8, 8)
    if scrollFrame.CharCount then scrollFrame.CharCount:Hide() end
    created.editBox = scrollFrame.EditBox; created.editBox:SetAutoFocus(false); created.editBox:SetMultiLine(true); created.editBox:SetFontObject(ChatFontNormal)
    created.editBox:SetScript("OnEscapePressed", function() created:Hide() end)
    created.selectAll = CreateFrame("Button", nil, created, "SharedButtonTemplate")
    created.selectAll:SetSize(110, 24); created.selectAll:SetPoint("BOTTOMRIGHT", -24, 20); created.selectAll:SetText("Select All")
    created.selectAll:SetScript("OnClick", function() created.editBox:SetFocus(); created.editBox:HighlightText() end)
    created.action = CreateFrame("Button", nil, created, "SharedButtonTemplate")
    created.action:SetSize(110, 24); created.action:SetPoint("BOTTOMLEFT", 24, 20)
    return created
  end)
  if not succeeded or not dialog then transferDialogConstructionFailed = true; return nil end
  transferDialog = dialog
  UISpecialFrames[#UISpecialFrames + 1] = dialog:GetName()
  return transferDialog
end

function Manager:ShowExport(options)
  local dialog = CreateTransferDialog()
  if not dialog then return false end
  dialog:SetTitle(options.title); dialog.instructions:SetText(options.instructions); dialog.action:Hide()
  dialog.editBox:SetText(options.text or ""); dialog:Show(); dialog:Raise(); dialog.editBox:SetFocus(); dialog.editBox:HighlightText()
end

function Manager:ShowImport(options)
  local dialog = CreateTransferDialog()
  if not dialog then return false end
  dialog:SetTitle(options.title); dialog.instructions:SetText(options.instructions); dialog.editBox:SetText("")
  dialog.action:SetText(options.actionText or "Import")
  dialog.action:SetScript("OnClick", function()
    if type(options.import) ~= "function" or type(options.summary) ~= "function" then
      ReportError("WhatevrOCD Inventory Manager import configuration is invalid")
      dialog.instructions:SetText("|cffff6060Import is unavailable because this page is misconfigured.|r")
      return
    end
    local succeeded, summary = core:RunProtected("inventoryManager.import", "Inventory Manager import", function()
      local result = options.import(dialog.editBox:GetText())
      if type(result) ~= "table" then error("import did not return a result table", 0) end
      local text = options.summary(result)
      if type(text) ~= "string" then error("import summary did not return text", 0) end
      return text
    end)
    if not succeeded then
      dialog.instructions:SetText("|cffff6060Import failed. Review the Lua error, then close and reopen this tab before retrying.|r")
      return
    end
    dialog.instructions:SetText(summary)
    Manager:RefreshSelected()
  end)
  dialog.action:Show(); dialog:Show(); dialog:Raise(); dialog.editBox:SetFocus()
end

local function CreateManager()
  if frame then return frame end
  if managerConstructionFailed then return nil end
  local succeeded, manager = core:RunProtected("inventoryManager.frame", "Inventory Manager frame construction", function()
    local created = CreateFrame("Frame", "WhatevrOCD_InventoryManager", UIParent, "ButtonFrameTemplate")
    created:Hide(); created:SetSize(820, 550); created:SetPoint("CENTER"); created:SetToplevel(true); created:SetClampedToScreen(true)
    created:SetMovable(true); created:EnableMouse(true); created:RegisterForDrag("LeftButton"); created:SetTitle("Inventory Manager")
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(created) end
    if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(created) end
    if created.Inset then created.Inset:Hide() end
    created:SetScript("OnDragStart", function(self) self:StartMoving() end)
    created:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    created.CloseButton:SetScript("OnClick", function(self) self:GetParent():Hide() end)
    created.pages, created.tabs = {}, {}
    local previousTab
    for _, id in ipairs(pageOrder) do
      local definition = pages[id]
      local tab = CreateFrame("Button", nil, created, "PanelTabButtonTemplate")
      tab:SetText(definition.label or id:gsub("^%l", string.upper)); PanelTemplates_TabResize(tab, 20, nil, 100)
      if previousTab then tab:SetPoint("BOTTOMLEFT", previousTab, "BOTTOMRIGHT", 2, 0)
      else tab:SetPoint("BOTTOMLEFT", created, "BOTTOMLEFT", 16, -29) end
      tab:SetScript("OnClick", function() Manager:SelectTab(id) end)
      created.tabs[id], previousTab = tab, tab
    end
    created:SetScript("OnShow", function() Manager:SelectTab(selectedTab) end)
    return created
  end)
  if not succeeded or not manager then managerConstructionFailed = true; return nil end
  frame = manager
  UISpecialFrames[#UISpecialFrames + 1] = manager:GetName()
  return manager
end

local function EnsurePage(id)
  local manager = CreateManager()
  if not manager or failedPages[id] then return nil end
  if manager.pages[id] then return manager.pages[id] end
  local definition = pages[id]
  if not definition then return end
  local succeeded, page = core:RunProtected("inventoryManager.page." .. tostring(id),
    "Inventory Manager page '" .. tostring(id) .. "'", function()
    local createdPage = definition.factory(manager)
    if not createdPage or type(createdPage.ClearAllPoints) ~= "function"
      or type(createdPage.SetPoint) ~= "function" or type(createdPage.Hide) ~= "function" then
      error("page factory did not return a usable frame", 0)
    end
    createdPage:ClearAllPoints()
    createdPage:SetPoint("TOPLEFT", 24, -46); createdPage:SetPoint("BOTTOMRIGHT", -24, 22); createdPage:Hide()
    return createdPage
  end)
  if not succeeded then
    failedPages[id] = true
    return nil
  end
  manager.pages[id] = page
  return page
end

function Manager:SelectTab(id)
  if not pages[id] then id = pageOrder[1] end
  local manager = CreateManager()
  if not manager then return false end
  local page = EnsurePage(id)
  if not page then return false end
  selectedTab = id
  -- Reopening a tab permits a fresh request after the bounded retry failed.
  for itemID, display in pairs(displayCache) do
    if display.failed then
      displayCache[itemID] = nil
      itemLoadRetries[itemID] = nil
      core:CancelDeferred("inventoryManager.itemData." .. itemID)
    end
  end
  for pageID, page in pairs(manager.pages) do
    page:SetShown(pageID == id)
  end
  for tabID, tab in pairs(manager.tabs) do
    if tabID == id then PanelTemplates_SelectTab(tab) else PanelTemplates_DeselectTab(tab) end
  end
  self:RefreshSelectedNow(true)
  return true
end

function Manager:RefreshSelectedNow(force)
  if not frame or not frame:IsShown() then return end
  local page = frame.pages[selectedTab]
  if not page or type(page.Refresh) ~= "function" then return end
  if failedPageRefreshes[selectedTab] and not force then return false end
  local pageID = selectedTab
  local succeeded = core:RunProtected("inventoryManager.refresh." .. pageID,
    "Inventory Manager page '" .. pageID .. "' refresh", function() page:Refresh() end)
  failedPageRefreshes[pageID] = not succeeded or nil
  return succeeded
end

function Manager:RefreshSelected()
  if not enabled or not frame or not frame:IsShown() then return end
  core:Defer(REFRESH_KEY, 0, function() Manager:RefreshSelectedNow() end, "inventoryAutomation")
end

function Manager:Show(tab)
  if not enabled then return end
  local manager = CreateManager()
  if not manager then return end
  if tab and pages[tab] then selectedTab = tab end
  local wasShown = manager:IsShown()
  manager:Show()
  if wasShown then self:SelectTab(selectedTab) end
  manager:Raise()
end

function Manager:Toggle(tab)
  if frame and frame:IsShown() and (not tab or tab == selectedTab) then frame:Hide() else self:Show(tab) end
end

function Manager:SetEnabled(value)
  enabled = value == true
  if enabled then
    itemDataFrame = itemDataFrame or CreateFrame("Frame")
    itemDataFrame:SetScript("OnEvent", function(_, _, itemID, succeeded)
      core:RunProtected("inventoryManager.itemData", "Inventory Manager item-data event", function()
        Manager:HandleItemDataResult(itemID, succeeded)
      end)
    end)
    itemDataFrame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
  elseif itemDataFrame then
    itemDataFrame:UnregisterAllEvents()
    itemDataFrame:SetScript("OnEvent", nil)
  end
  if enabled and not ownershipListenerRegistered then
    ownershipListenerRegistered = core.ItemOwnership:RegisterListener("inventoryManager", function()
      Manager:RefreshSelected()
      local junk = core.AutoJunkLoot
      -- Classification reads ownership directly; static item data is unchanged.
      if junk and junk.RequestBaganatorRefresh then junk:RequestBaganatorRefresh() end
    end) == true
  elseif not enabled and ownershipListenerRegistered then
    ownershipListenerRegistered = not core.ItemOwnership:UnregisterListener("inventoryManager")
  end
  if not enabled then
    core:CancelDeferredOwner("inventoryAutomation")
    core:CancelDeferredOwner(ITEM_RETRY_OWNER)
    wipe(itemLoadRetries)
    for itemID, display in pairs(displayCache) do
      if display.pending or display.failed then displayCache[itemID] = nil end
    end
    if frame then frame:Hide() end
    if transferDialog then transferDialog:Hide() end
  end
end


local function InitializeComponents()
  for _, descriptor in ipairs(components) do descriptor.get():InitializeStore() end
end

local function EnableComponents()
  wipe(enabledComponents)
  for _, descriptor in ipairs(components) do
    local component = descriptor.get()
    local succeeded, message = core:RunProtected("inventoryManager.component." .. descriptor.id,
      "Inventory component '" .. descriptor.id .. "' enable", function() component:EnableIntegration() end)
    if not succeeded then
      pcall(component.DisableIntegration, component)
      error(message, 0)
    end
    enabledComponents[#enabledComponents + 1] = descriptor
  end
end

local function DisableComponents()
  local firstError
  for index = #enabledComponents, 1, -1 do
    local descriptor = enabledComponents[index]
    local component = descriptor.get()
    local succeeded, message = pcall(component.DisableIntegration, component)
    if not succeeded and not firstError then firstError = ("Inventory component '%s' failed to disable: %s"):format(descriptor.id, tostring(message)) end
  end
  wipe(enabledComponents)
  if firstError then error(firstError, 0) end
end

local function RegisterComponentSettings()
  core:TryOptionalRegistration("settings.inventoryManager", function() return Manager:RegisterSettings() ~= nil end, 20)
  for _, descriptor in ipairs(components) do
    local component = descriptor.get()
    if descriptor.settings and component.RegisterSettings then
      local registrationID = "settings.inventoryManager." .. descriptor.id
      core:TryOptionalRegistration(registrationID, function() return component:RegisterSettings() end, 30)
    end
  end
end

local function RegisterSlash(command, tab)
  local handler = function() Manager:Toggle(tab) end
  if core:RegisterSlashSubcommand(command, handler) ~= true then return false end
  slashHandlers[command] = handler
  return true
end

local module = { id="inventoryAutomation", name="Inventory Automation", description="Manages junk, bank deposits, and restocking as one inventory workflow.", defaultEnabled=true }
function module:OnEnable()
  InitializeComponents()
  Manager:SetEnabled(true)
  EnableComponents()
  RegisterComponentSettings()
  if not next(slashHandlers) then
    for _, slash in ipairs({
      { "inventory" }, { "junk", "junk" }, { "warbank", "deposits" }, { "restock", "restocking" },
    }) do
      if not RegisterSlash(slash[1], slash[2]) then
        for command, handler in pairs(slashHandlers) do core:UnregisterSlashSubcommand(command, handler) end
        wipe(slashHandlers)
        error(("Unable to register Inventory Manager slash command '/what %s'"):format(slash[1]), 0)
      end
    end
  end
  core.ItemOwnership:MarkDirty()
  core.ItemOwnership:Reconcile()
end
function module:OnDisable()
  Manager:SetEnabled(false)
  DisableComponents()
  for command, handler in pairs(slashHandlers) do core:UnregisterSlashSubcommand(command, handler) end
  wipe(slashHandlers)
end
core:RegisterModule(module.id, module)
