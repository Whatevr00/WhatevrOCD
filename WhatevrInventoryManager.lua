local _, core = ...

local Manager = core.InventoryManager or {}
core.InventoryManager = Manager

local pages = {}
local pageOrder = {}
local displayCache = {}
local frame
local transferDialog
local selectedTab = "junk"
local enabled = false
local ownershipListenerRegistered = false
local slashHandlers = {}
local settingsCategory
local refreshQueued = false
local refreshGeneration = 0

local components = {
  { id="bank", get=function() return core.AutoBankDeposit end, settings=true },
  { id="restocking", get=function() return core.Restocking end },
  { id="junk", get=function() return core.AutoJunkLoot end, settings=true },
}

local function RequestItemData(itemID)
  if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
end

function Manager:GetItemDisplay(itemID)
  local cached = displayCache[itemID]
  if cached then return cached end
  local name, link, quality, icon
  if C_Item and C_Item.GetItemInfo then name, link, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemID) end
  if not icon and C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(itemID) end
  cached = { itemID=itemID, name=name or ("Item " .. itemID), link=link, quality=quality, icon=icon or 134400, loaded=name ~= nil }
  displayCache[itemID] = cached
  if not cached.loaded then RequestItemData(itemID) end
  return cached
end

function Manager:InvalidateItem(itemID)
  if itemID then displayCache[itemID] = nil else wipe(displayCache) end
  local page = frame and frame.pages and frame.pages[selectedTab]
  if not itemID or not page or not page.ContainsItem or page:ContainsItem(itemID) then self:RefreshSelected() end
end

function Manager:InvalidateItems(itemIDs)
  for _, itemID in ipairs(itemIDs or {}) do displayCache[itemID] = nil end
end

function Manager:RegisterPage(id, order, factory)
  if type(id) ~= "string" or pages[id] or type(factory) ~= "function" then return false end
  pages[id] = { id=id, order=tonumber(order) or 100, factory=factory }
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

local function InitializeSettingsButton(frame, data)
  if not frame.cbrHandles then frame.cbrHandles = Settings.CreateCallbackHandleContainer() end
  local button = frame.inventoryManagerButton
  if not button then
    button = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
    frame.inventoryManagerButton = button
    button:SetPoint("LEFT", 16, 0)
    button:SetSize(230, 30)
  end
  button:SetText(data.text)
  button:SetScript("OnClick", data.callback)
end

function Manager:RegisterSettings()
  if settingsCategory then return settingsCategory end
  if not Settings or not Settings.RegisterVerticalLayoutSubcategory or not Settings.CreateElementInitializer
    or not Settings.RegisterAddOnCategory or not SettingsPanel or not SettingsPanel.GetLayout then return end
  local root = core.GetRootCategory and core:GetRootCategory()
  if not root then return end
  settingsCategory = Settings.RegisterVerticalLayoutSubcategory(root, "Inventory Automation")
  core.SettingsHelpers:AddHeader(settingsCategory, "Inventory Manager")
  local initializer = Settings.CreateElementInitializer("WhatevrOCD_InventoryManagerButtonRowTemplate", {
    text="Open Inventory Manager",
    callback=function() Manager:Show() end,
  })
  function initializer:GetExtent() return 38 end
  function initializer:InitFrame(settingsFrame) InitializeSettingsButton(settingsFrame, self:GetData()) end
  SettingsPanel:GetLayout(settingsCategory):AddInitializer(initializer)
  Settings.RegisterAddOnCategory(settingsCategory)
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
    local cursorType, itemID, itemLink = GetCursorInfo()
    if cursorType ~= "item" then return end
    local accepted, duplicate, reason, acceptedID = config.add(itemLink or itemID)
    if not accepted then
      feedback:SetText((config.failureText and config.failureText(reason)) or "|cffff6060Unable to assign item.|r")
      return
    end
    ClearCursor()
    input:SetText("")
    acceptedID = acceptedID or itemID
    displayCache[acceptedID] = nil
    RequestItemData(acceptedID)
    feedback:SetText((config.successText and config.successText(duplicate)) or "|cff80ff80Item assigned.|r")
    if not config.externalRefresh then holder:Refresh() end
  end
  input:SetScript("OnEnterPressed", function(self) Submit(self:GetText()) end)
  input:SetScript("OnReceiveDrag", ReceiveItem)
  addButton:SetScript("OnClick", function() Submit(input:GetText()) end)
  addButton:SetScript("OnReceiveDrag", ReceiveItem)
  inset:EnableMouse(true); inset:SetScript("OnReceiveDrag", ReceiveItem)
  scrollBox:EnableMouse(true); scrollBox:SetScript("OnReceiveDrag", ReceiveItem)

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
        if config.remove(row.itemID) then
          if not config.externalRefresh then holder:Refresh() end
        end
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
    for itemID in pairs(config.getItems()) do entries[#entries + 1] = Manager:GetItemDisplay(itemID) end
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
  local dialog = CreateFrame("Frame", "WhatevrOCD_InventoryTransfer", UIParent, "ButtonFrameTemplate")
  transferDialog = dialog
  dialog:Hide(); dialog:SetSize(450, 400); dialog:SetPoint("CENTER"); dialog:SetToplevel(true); dialog:SetClampedToScreen(true)
  dialog:SetMovable(true); dialog:EnableMouse(true); dialog:RegisterForDrag("LeftButton")
  if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(dialog) end
  if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(dialog) end
  if dialog.Inset then dialog.Inset:Hide() end
  dialog:SetScript("OnDragStart", function(self) self:StartMoving() end)
  dialog:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  dialog.CloseButton:SetScript("OnClick", function(self) self:GetParent():Hide() end)
  UISpecialFrames[#UISpecialFrames + 1] = dialog:GetName()
  dialog.instructions = dialog:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  dialog.instructions:SetPoint("TOPLEFT", 24, -52); dialog.instructions:SetPoint("TOPRIGHT", -24, -52); dialog.instructions:SetJustifyH("LEFT")
  local inset = CreateFrame("Frame", nil, dialog, "InsetFrameTemplate")
  inset:SetPoint("TOPLEFT", dialog.instructions, "BOTTOMLEFT", 0, -10); inset:SetPoint("BOTTOMRIGHT", -24, 54)
  local scrollFrame = CreateFrame("ScrollFrame", nil, inset, "InputScrollFrameTemplate")
  scrollFrame.hideCharCount = true; scrollFrame:SetPoint("TOPLEFT", 8, -8); scrollFrame:SetPoint("BOTTOMRIGHT", -8, 8)
  if scrollFrame.CharCount then scrollFrame.CharCount:Hide() end
  dialog.editBox = scrollFrame.EditBox; dialog.editBox:SetAutoFocus(false); dialog.editBox:SetMultiLine(true); dialog.editBox:SetFontObject(ChatFontNormal)
  dialog.editBox:SetScript("OnEscapePressed", function() dialog:Hide() end)
  dialog.selectAll = CreateFrame("Button", nil, dialog, "SharedButtonTemplate")
  dialog.selectAll:SetSize(110, 24); dialog.selectAll:SetPoint("BOTTOMRIGHT", -24, 20); dialog.selectAll:SetText("Select All")
  dialog.selectAll:SetScript("OnClick", function() dialog.editBox:SetFocus(); dialog.editBox:HighlightText() end)
  dialog.action = CreateFrame("Button", nil, dialog, "SharedButtonTemplate")
  dialog.action:SetSize(110, 24); dialog.action:SetPoint("BOTTOMLEFT", 24, 20)
  return dialog
end

function Manager:ShowExport(options)
  local dialog = CreateTransferDialog()
  dialog:SetTitle(options.title); dialog.instructions:SetText(options.instructions); dialog.action:Hide()
  dialog.editBox:SetText(options.text or ""); dialog:Show(); dialog:Raise(); dialog.editBox:SetFocus(); dialog.editBox:HighlightText()
end

function Manager:ShowImport(options)
  local dialog = CreateTransferDialog()
  dialog:SetTitle(options.title); dialog.instructions:SetText(options.instructions); dialog.editBox:SetText("")
  dialog.action:SetText(options.actionText or "Import")
  dialog.action:SetScript("OnClick", function()
    local result = options.import(dialog.editBox:GetText())
    dialog.instructions:SetText(options.summary(result))
    Manager:RefreshSelected()
  end)
  dialog.action:Show(); dialog:Show(); dialog:Raise(); dialog.editBox:SetFocus()
end

local function CreateManager()
  if frame then return frame end
  frame = CreateFrame("Frame", "WhatevrOCD_InventoryManager", UIParent, "ButtonFrameTemplate")
  frame:Hide(); frame:SetSize(820, 550); frame:SetPoint("CENTER"); frame:SetToplevel(true); frame:SetClampedToScreen(true)
  frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton"); frame:SetTitle("Inventory Manager")
  if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(frame) end
  if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(frame) end
  if frame.Inset then frame.Inset:Hide() end
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  frame.CloseButton:SetScript("OnClick", function(self) self:GetParent():Hide() end)
  UISpecialFrames[#UISpecialFrames + 1] = frame:GetName()
  frame.pages, frame.tabs = {}, {}
  local previousTab
  for _, id in ipairs(pageOrder) do
    local definition = pages[id]
    local tab = CreateFrame("Button", nil, frame, "PanelTabButtonTemplate")
    tab:SetText(definition.label or id:gsub("^%l", string.upper)); PanelTemplates_TabResize(tab, 20, nil, 100)
    if previousTab then tab:SetPoint("BOTTOMLEFT", previousTab, "BOTTOMRIGHT", 2, 0)
    else tab:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, -29) end
    tab:SetScript("OnClick", function() Manager:SelectTab(id) end)
    frame.tabs[id], previousTab = tab, tab
  end
  frame:SetScript("OnShow", function() Manager:SelectTab(selectedTab) end)
  return frame
end

local function EnsurePage(id)
  local manager = CreateManager()
  if manager.pages[id] then return manager.pages[id] end
  local definition = pages[id]
  if not definition then return end
  local page = definition.factory(manager)
  page:ClearAllPoints()
  page:SetPoint("TOPLEFT", 24, -46); page:SetPoint("BOTTOMRIGHT", -24, 22); page:Hide()
  manager.pages[id] = page
  return page
end

function Manager:SelectTab(id)
  if not pages[id] then id = pageOrder[1] end
  selectedTab = id
  local manager = CreateManager()
  EnsurePage(id)
  for pageID, page in pairs(manager.pages) do
    page:SetShown(pageID == id)
  end
  for tabID, tab in pairs(manager.tabs) do
    if tabID == id then PanelTemplates_SelectTab(tab) else PanelTemplates_DeselectTab(tab) end
  end
  self:RefreshSelectedNow()
end

function Manager:RefreshSelectedNow()
  if not frame or not frame:IsShown() then return end
  local page = frame.pages[selectedTab]
  if page and page.Refresh then page:Refresh() end
end

function Manager:RefreshSelected()
  if not enabled or refreshQueued or not frame or not frame:IsShown() then return end
  if not (C_Timer and C_Timer.After) then self:RefreshSelectedNow(); return end
  refreshQueued = true
  local generation = refreshGeneration
  C_Timer.After(0, function()
    if generation ~= refreshGeneration then return end
    refreshQueued = false
    Manager:RefreshSelectedNow()
  end)
end

function Manager:Show(tab)
  if not enabled then return end
  local manager = CreateManager()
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
  if enabled and not ownershipListenerRegistered then
    ownershipListenerRegistered = core.ItemOwnership:RegisterListener("inventoryManager", function()
      Manager:RefreshSelected()
      local junk = core.AutoJunkLoot
      if junk and junk.Rules then junk.Rules:RefreshAll() end
    end) == true
  elseif not enabled and ownershipListenerRegistered then
    ownershipListenerRegistered = not core.ItemOwnership:UnregisterListener("inventoryManager")
  end
  if not enabled then
    refreshGeneration = refreshGeneration + 1
    refreshQueued = false
    if frame then frame:Hide() end
    if transferDialog then transferDialog:Hide() end
  end
end


local function InitializeComponents()
  for _, descriptor in ipairs(components) do descriptor.get():InitializeStore() end
end

local function EnableComponents()
  for _, descriptor in ipairs(components) do descriptor.get():EnableIntegration() end
end

local function DisableComponents()
  for index = #components, 1, -1 do components[index].get():DisableIntegration() end
end

local function RegisterComponentSettings()
  Manager:RegisterSettings()
  for _, descriptor in ipairs(components) do
    local component = descriptor.get()
    if descriptor.settings and component.RegisterSettings then component:RegisterSettings() end
  end
end

local function RegisterSlash(command, tab)
  local handler = function() Manager:Toggle(tab) end
  slashHandlers[command] = handler
  core:RegisterSlashSubcommand(command, handler)
end

local module = { id="inventoryAutomation", name="Inventory Automation", description="Manages junk, bank deposits, and restocking as one inventory workflow.", defaultEnabled=true }
function module:OnEnable()
  InitializeComponents()
  Manager:SetEnabled(true)
  EnableComponents()
  RegisterComponentSettings()
  if not next(slashHandlers) then
    RegisterSlash("inventory"); RegisterSlash("junk", "junk"); RegisterSlash("warbank", "deposits"); RegisterSlash("restock", "restocking")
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
