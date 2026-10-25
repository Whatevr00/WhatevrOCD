local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel

local Manager = core.InventoryManager or {}
core.InventoryManager = Manager

local pages = {}
local pageOrder = {}
local displayCache = {}
local itemLoadRetries = {}
local displayPolicy=core.CachePolicies and core.CachePolicies:Register("inventory.display",displayCache,1024,
  function(value) return value.pending==true end,function(itemID)
    itemLoadRetries[itemID]=nil
    core:CancelDeferred("inventoryManager.itemData."..itemID)
  end)
local function RemoveDisplay(itemID)
  if displayPolicy then displayPolicy:Remove(itemID) else displayCache[itemID]=nil end
end
local frame
local transferDialog
local selectedTab = "junk"
local enabled = false
local ownershipListenerRegistered = false
local slashHandlers = {}
local settingsCategory
function Manager:HandleItemClick(itemID,itemLink)
  if IsAltKeyDown and IsAltKeyDown() and core.ItemOwnership.GetExplanation then
    local explanation=core.ItemOwnership:GetExplanation(itemID)
    if explanation and explanation.tab then self:Show(explanation.tab) end
  end
end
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
  { id="gold", get=function() return core.Gold end, optional=true, settings=true },
  { id="auctionMail", get=function() return core.AuctionMail end, optional=true, settings=true },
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
  local cached = displayPolicy and displayPolicy:Get(itemID) or displayCache[itemID]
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
  if displayPolicy then
    if not displayPolicy:Set(itemID,cached) then cached.pending=nil; cached.failed=true; return cached end
  else displayCache[itemID]=cached end
  if cached.pending and not RequestItemData(itemID) then
    cached.pending = nil
    cached.failed = true
  end
  return cached
end

function Manager:InvalidateItem(itemID)
  if itemID then RemoveDisplay(itemID) elseif displayPolicy then displayPolicy:Clear() else wipe(displayCache) end
  local page = frame and frame.pages and frame.pages[selectedTab]
  if not itemID or not page or not page.ContainsItem or page:ContainsItem(itemID) then self:RefreshSelected() end
end

function Manager:HandleItemDataResult(itemID, succeeded)
  if type(itemID) ~= "number" then return end
  local cached = displayCache[itemID]
  -- Tooltip-driven load results also arrive for fully cached items.
  if not cached or cached.loaded then return end
  local retryKey = "inventoryManager.itemData." .. itemID
  if succeeded then
    core:CancelDeferred(retryKey)
    itemLoadRetries[itemID] = nil
    self:InvalidateItem(itemID)
    return
  end
  if not cached.pending then return end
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
  for _, itemID in ipairs(itemIDs or {}) do RemoveDisplay(itemID) end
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
    hint="Opens Junk, Deposits, Restocking, Gold, and Auction Mail.",
  })
  Settings.RegisterAddOnCategory(category)
  settingsCategory = category
  return settingsCategory
end

function Manager:GetSettingsCategory()
  return settingsCategory
end

local function AtlasTexture(parent,layer,atlas)
  local texture=parent:CreateTexture(nil,layer)
  if not core.SafeCall(texture.SetAtlas,texture,atlas,false) then texture:Hide() end
  return texture
end
function Manager:CreateDivider(parent,y)
  local texture=AtlasTexture(parent,"BORDER","_UI-Frame-InnerTopTile")
  texture:SetPoint("TOPLEFT",16,y); texture:SetPoint("TOPRIGHT",-16,y)
  texture:SetHeight(2); texture:SetAlpha(0.6)
  return texture
end
function Manager:AddItemBorder(parent,icon,size)
  local texture=AtlasTexture(parent,"OVERLAY","auctionhouse-itemicon-small-border")
  texture:SetPoint("CENTER",icon,"CENTER",0,0); texture:SetSize(size,size); texture:SetAlpha(0.8)
  return texture
end

function Manager:GetCharacterListTitle(label)
  local read = core.SafeCallValues
  local _, class = read(UnitClass, "player")
  local color = class and (read(C_ClassColor and C_ClassColor.GetClassColor, class)
    or RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
  local r, g, b
  if color then
    r, g, b = read(color.GetRGB, color)
    r, g, b = r or color.r, g or color.g, b or color.b
  end
  return ("|cff%02x%02x%02x%s|r %s"):format(
    math.floor((r or 1)*255+0.5), math.floor((g or 1)*255+0.5), math.floor((b or 1)*255+0.5),
    read(UnitName, "player") or "Character", label)
end


function Manager:CreateColumnTexture(parent, label, rightAnchor, rightPoint, rightOffset)
    local texturePath = "Interface\\FriendsFrame\\WhoFrame-ColumnTabs"
    local left = parent:CreateTexture(nil, "BACKGROUND")
    left:SetTexture(texturePath); left:SetTexCoord(0, 0.078125, 0, 0.75)
    left:SetSize(5, 19); left:SetPoint("LEFT", label, "LEFT", -8, 0)
    local right = parent:CreateTexture(nil, "BACKGROUND")
    right:SetTexture(texturePath); right:SetTexCoord(0.90625, 0.96875, 0, 0.75)
    right:SetSize(4, 19); right:SetPoint("RIGHT", rightAnchor or label, rightPoint or "RIGHT", rightOffset or 4, 0)
    local middle = parent:CreateTexture(nil, "BACKGROUND")
    middle:SetTexture(texturePath); middle:SetTexCoord(0.078125, 0.90625, 0, 0.75)
    middle:SetHeight(19)
    middle:SetPoint("LEFT", left, "RIGHT", 0, 0)
    middle:SetPoint("RIGHT", right, "LEFT", 0, 0)
  end

-- Shared geometry for the manager's approved header and list presentation.
Manager.Layout = { subtitleY=-28, entryGap=23, entryHeight=28, inputWidth=150,
  buttonWidth=90, buttonHeight=24, controlGap=8, headerGap=12, insetGap=5,
  textInset=8, feedbackHeight=20, scrollLeft=6, scrollRight=22, scrollInset=6 }
local layout=Manager.Layout

function Manager:CreatePageHeading(parent, title, description)
  local heading=parent:CreateFontString(nil,"ARTWORK","GameFontNormalLarge")
  heading:SetPoint("TOPLEFT",0,0); heading:SetJustifyH("LEFT"); heading:SetText(title)
  local note=parent:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall")
  note:SetPoint("TOPLEFT",parent,"TOPLEFT",0,layout.subtitleY)
  note:SetPoint("TOPRIGHT",parent,"TOPRIGHT",0,layout.subtitleY)
  note:SetJustifyH("LEFT"); note:SetText(description or "")
  return heading,note
end
function Manager:CreateEntryRow(parent, note)
  local row=CreateFrame("Frame",nil,parent)
  row:SetPoint("TOPLEFT",note,"BOTTOMLEFT",0,-layout.entryGap)
  row:SetPoint("TOPRIGHT",note,"BOTTOMRIGHT",0,-layout.entryGap)
  row:SetHeight(layout.entryHeight)
  return row
end
function Manager:CreateItemEntry(parent, row, hint)
  local input=CreateFrame("EditBox",nil,parent,"InputBoxTemplate")
  input:SetSize(layout.inputWidth,layout.entryHeight)
  input:SetPoint("TOPRIGHT",row,"TOPRIGHT",-layout.buttonWidth-layout.controlGap,0)
  input:SetAutoFocus(false); input:SetMaxLetters(255); input:SetTextInsets(6,6,0,0)
  input:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
  local add=CreateFrame("Button",nil,parent,"SharedButtonTemplate")
  add:SetSize(layout.buttonWidth,layout.buttonHeight)
  add:SetPoint("LEFT",input,"RIGHT",layout.controlGap,0); add:SetText("Add Item")
  local placeholder=input:CreateFontString(nil,"ARTWORK","GameFontDisableSmall")
  placeholder:SetPoint("LEFT",6,0); placeholder:SetPoint("RIGHT",-6,0)
  placeholder:SetJustifyH("LEFT"); placeholder:SetText(hint or "Item ID or item link")
  local function Update()
    local filled=(input:GetText() or ""):find("%S")~=nil
    add:SetEnabled(filled); placeholder:SetShown(not filled and not input:HasFocus())
  end
  input:SetScript("OnTextChanged",Update); input:SetScript("OnEditFocusGained",Update)
  input:SetScript("OnEditFocusLost",Update); Update()
  return input,add
end
function Manager:CreateListFeedback(parent, row, inline)
  local feedback=parent:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall")
  feedback:SetJustifyH("LEFT"); feedback:SetText("")
  if inline then
    feedback:SetPoint("LEFT",row,"LEFT",0,0)
    local function Resize()
      feedback:SetWidth(math.max(1,parent:GetWidth()-layout.inputWidth-layout.buttonWidth-2*layout.controlGap-4))
    end
    parent:HookScript("OnSizeChanged",Resize); Resize()
  else
    feedback:SetPoint("BOTTOMLEFT",row,"TOPLEFT",0,2)
    feedback:SetPoint("BOTTOMRIGHT",row,"TOPRIGHT",0,2)
    feedback:SetHeight(layout.feedbackHeight); feedback:SetJustifyV("BOTTOM")
  end
  return feedback
end
function Manager:CreateListInset(parent, row)
  local heading=parent:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall")
  heading:SetPoint("TOPLEFT",row,"BOTTOMLEFT",layout.textInset,-layout.headerGap)
  heading:SetJustifyH("LEFT"); heading:SetText("Item")
  local inset=CreateFrame("Frame",nil,parent,"InsetFrameTemplate")
  inset:SetPoint("TOPLEFT",heading,"BOTTOMLEFT",-layout.textInset,-layout.insetGap)
  inset:SetPoint("BOTTOMRIGHT",0,0)
  local scroll=CreateFrame("Frame",nil,inset,"WowScrollBoxList")
  scroll:SetPoint("TOPLEFT",layout.scrollLeft,-layout.scrollInset)
  scroll:SetPoint("BOTTOMRIGHT",-layout.scrollRight,layout.scrollInset)
  local bar=CreateFrame("EventFrame",nil,inset,"MinimalScrollBar")
  bar:SetPoint("TOPLEFT",scroll,"TOPRIGHT",5,0); bar:SetPoint("BOTTOMLEFT",scroll,"BOTTOMRIGHT",5,0)
  return heading,inset,scroll,bar
end

function Manager:CreateListColumns(parent, heading, scroll, definitions, seam)
  local labels={}
  for index,column in ipairs(definitions or {}) do
    local label=parent:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall")
    label:SetText(column.text); label:SetWidth(column.width); label:SetJustifyH("LEFT")
    label:SetPoint("BOTTOMLEFT",scroll,"TOPRIGHT",column.x,layout.scrollInset+layout.insetGap)
    labels[index]=label
  end
  if #labels==0 then
    local edge=CreateFrame("Frame",nil,parent)
    edge:SetPoint("BOTTOMRIGHT",scroll,"TOPRIGHT",layout.scrollRight,layout.scrollInset+layout.insetGap)
    edge:SetSize(1,heading:GetStringHeight())
    self:CreateColumnTexture(parent,heading,edge,"RIGHT",0)
  else
    local previous=heading
    for _,label in ipairs(labels) do
      self:CreateColumnTexture(parent,previous,label,"LEFT",seam or -7)
      previous=label
    end
    local last=definitions[#definitions]
    self:CreateColumnTexture(parent,previous,previous,"RIGHT",layout.scrollRight-last.x-last.width)
  end
  return labels
end

function Manager:CreateItemList(parent, config)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(config.width or 330, 330)
  local title,note=self:CreatePageHeading(holder,
    type(config.title)=="function" and config.title() or config.title,config.note)
  local entryRow=self:CreateEntryRow(holder,note)
  local input,addButton=self:CreateItemEntry(holder,entryRow,config.placeholder)
  local feedback=self:CreateListFeedback(holder,entryRow)
  feedback:SetText(config.dragHint or "Drag an item here or enter an item ID/link.")
  local itemHeader,inset,scrollBox,scrollBar=self:CreateListInset(holder,entryRow)
  self:CreateListColumns(holder,itemHeader,scrollBox)
  local emptyText = inset:CreateFontString(nil, "ARTWORK", "GameFontDisable")
  emptyText:SetPoint("CENTER"); emptyText:SetText(config.emptyText or "No items assigned.")
  local emptyHint
  if config.emptyHint then
    emptyText:ClearAllPoints(); emptyText:SetPoint("BOTTOM", inset, "CENTER", 0, 4)
    emptyHint = inset:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    emptyHint:SetPoint("TOPLEFT", inset, "LEFT", 14, -4)
    emptyHint:SetPoint("TOPRIGHT", inset, "RIGHT", -14, -4)
    emptyHint:SetJustifyH("CENTER"); emptyHint:SetText(config.emptyHint)
  end

  local feedbackKey = "inventoryManager.feedback." .. tostring(holder)
  local function SetFeedback(text, temporary)
    core:CancelDeferred(feedbackKey)
    feedback:SetText(text)
    if temporary and config.feedbackDuration then
      core:Defer(feedbackKey, config.feedbackDuration, function()
        feedback:SetText(config.dragHint or "Drag an item here or enter an item ID/link.")
      end, "inventoryAutomation")
    end
  end
  holder:HookScript("OnHide", function()
    core:CancelDeferred(feedbackKey)
    feedback:SetText(config.dragHint or "Drag an item here or enter an item ID/link.")
  end)

  local function Submit(value)
    local accepted, duplicate, reason, itemID = config.add(value)
    if not accepted then
      SetFeedback((config.failureText and config.failureText(reason)) or "|cffff6060Enter a valid item ID or item link.|r")
      return
    end
    input:SetText("")
    input:ClearFocus()
    if itemID then RemoveDisplay(itemID); RequestItemData(itemID) end
    SetFeedback((config.successText and config.successText(duplicate)) or "|cff80ff80Item assigned.|r", true)
    if not config.externalRefresh then holder:Refresh() end
  end
  local function ReceiveItem()
    local readCursor, cursorType, itemID, itemLink = SafeCall(GetCursorInfo)
    if not readCursor then return end
    if cursorType ~= "item" then return end
    local accepted, duplicate, reason, acceptedID = config.add(itemLink or itemID)
    if not accepted then
      SetFeedback((config.failureText and config.failureText(reason)) or "|cffff6060Unable to assign item.|r")
      return
    end
    SafeCall(ClearCursor)
    input:SetText("")
    acceptedID = acceptedID or itemID
    RemoveDisplay(acceptedID)
    RequestItemData(acceptedID)
    SetFeedback((config.successText and config.successText(duplicate)) or "|cff80ff80Item assigned.|r", true)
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
        Manager:HandleItemClick(self.itemID,self.itemLink)
      end)
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(28, 28); row.icon:SetPoint("LEFT", 2, 0)
      row.iconBorder=Manager:AddItemBorder(row,row.icon,32)
      row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0); row.name:SetJustifyH("LEFT"); row.name:SetWordWrap(false)
      row.remove = CreateFrame("Button", nil, row, not config.quietRemove and "SharedButtonTemplate" or nil)
      if config.quietRemove then
        local label = row.remove:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        label:SetPoint("CENTER"); row.remove:SetFontString(label)
        row.remove:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.remove:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          GameTooltip:AddLine(config.removeTooltipTitle or "Remove junk assignment")
          GameTooltip:AddLine(config.removeTooltipText or "Removes the junk assignment. Keeps the item.", 1, 1, 1, true)
          GameTooltip:Show()
        end)
        row.remove:SetScript("OnLeave", GameTooltip_Hide)
      end
      row.remove:SetSize(64, 22); row.remove:SetPoint("RIGHT", -2, 0); row.remove:SetText(config.removeText or "Remove")
      row.name:SetPoint("RIGHT", row.remove, "LEFT", -6, 0)
      row.remove:SetScript("OnClick", function()
        RunItemAction("remove", function()
          if config.remove(row.itemID) and not config.externalRefresh then holder:Refresh() end
        end)
      end)
    end
    row.itemID, row.itemLink = data.itemID, data.link
    row.icon:SetTexture(data.icon)
    row.name:SetText((data.link or (data.name .. " |cff888888(" .. data.itemID .. ")|r")))
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
  if ScrollUtil.AddManagedScrollBarVisibilityBehavior then ScrollUtil.AddManagedScrollBarVisibilityBehavior(scrollBox, scrollBar) end
  function holder:Refresh()
    if type(config.title) == "function" then title:SetText(config.title()) end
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
    if emptyHint then emptyHint:SetShown(#entries == 0) end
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
  dialog:SetTitle(options.title); dialog.instructions:SetText(options.instructions)
  dialog.editBox:SetText(options.text or ""); dialog:Show(); dialog:Raise(); dialog.editBox:SetFocus(); dialog.editBox:HighlightText()
end

local function CreateManager()
  if frame then return frame end
  if managerConstructionFailed then return nil end
  local succeeded, manager = core:RunProtected("inventoryManager.frame", "Inventory Manager frame construction", function()
    local created = CreateFrame("Frame", "WhatevrOCD_InventoryManager", UIParent, "ButtonFrameTemplate")
    created:Hide(); created:SetSize(860, 640); created:SetPoint("CENTER"); created:SetToplevel(true); created:SetClampedToScreen(true)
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
    createdPage:SetPoint("TOPLEFT", 24, -52); createdPage:SetPoint("BOTTOMRIGHT", -24, 22); createdPage:Hide()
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
      RemoveDisplay(itemID)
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

function Manager:RefreshSelectedNow(force, retry)
  if not frame or not frame:IsShown() then return end
  local pageID = selectedTab
  local page = frame.pages[pageID]
  if not page or type(page.Refresh) ~= "function" then return end
  local retryKey="inventoryManager.pageRetry." .. pageID
  if force then
    core:CancelDeferred(retryKey)
    failedPageRefreshes[pageID]=nil
  end
  local failure=failedPageRefreshes[pageID]
  -- Events must not bypass the retry delay or turn a persistent error into a loop.
  if failure and not retry then return false end
  local succeeded = core:RunProtected("inventoryManager.refresh." .. pageID,
    "Inventory Manager page '" .. pageID .. "' refresh", function() page:Refresh() end)
  if succeeded then
    failedPageRefreshes[pageID]=nil
    core:CancelDeferred(retryKey)
  else
    failure={attempts=(failure and failure.attempts or 0)+1}
    failedPageRefreshes[pageID]=failure
    if failure.attempts<=2 then
      core:Defer(retryKey,0.5*failure.attempts,function()
        if enabled and frame:IsShown() and selectedTab==pageID
          and frame.pages[pageID]==page and failedPageRefreshes[pageID]==failure then
          Manager:RefreshSelectedNow(false,true)
        end
      end,"inventoryAutomation")
    end
  end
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
      if display.pending or display.failed then RemoveDisplay(itemID) end
    end
    if frame then frame:Hide() end
    if transferDialog then transferDialog:Hide() end
  end
end


local function InitializeComponents()
  for _, descriptor in ipairs(components) do
    local component=descriptor.get()
    if component then component:InitializeStore() elseif not descriptor.optional then error("Missing inventory component: "..descriptor.id) end
  end
end

local function EnableComponents()
  wipe(enabledComponents)
  for _, descriptor in ipairs(components) do
    local component = descriptor.get()
    if component then
    local succeeded, message = core:RunProtected("inventoryManager.component." .. descriptor.id,
      "Inventory component '" .. descriptor.id .. "' enable", function() component:EnableIntegration() end)
    if not succeeded then
      pcall(component.DisableIntegration, component)
      error(message, 0)
    end
    enabledComponents[#enabledComponents + 1] = descriptor
    end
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
    if descriptor.settings and component and component.RegisterSettings then
      local registrationID = "settings.inventoryManager." .. descriptor.id
      core:TryOptionalRegistration(registrationID, function() return component:RegisterSettings() end, 30)
    end
  end
end

-- Shared, on-demand controls for the additional manager pages.
function Manager:CreateButton(parent,label,x,y,width,callback)
  local button=CreateFrame("Button",nil,parent,"SharedButtonTemplate")
  button:SetSize(width or 130,24); button:SetPoint("TOPLEFT",x,y); button:SetText(label)
  button:SetScript("OnClick",function()
    core:RunProtected("inventoryManager.button."..label,"Inventory Manager action",callback)
  end)
  return button
end
function Manager:CreateCheck(parent,label,x,y,callback)
  local button=CreateFrame("CheckButton",nil,parent,"UICheckButtonTemplate")
  button:SetSize(26,26); button:SetPoint("TOPLEFT",x,y)
  local text=button:CreateFontString(nil,"ARTWORK","GameFontHighlight")
  text:SetPoint("LEFT",button,"RIGHT",4,0); text:SetText(label)
  button:SetScript("OnClick",function()
    core:RunProtected("inventoryManager.check."..label,"Inventory Manager setting",function() callback(button:GetChecked()==true) end)
    Manager:RefreshSelected()
  end)
  return button
end
function Manager:CreateTextPage(parent,title,description,top)
  local page=CreateFrame("Frame",nil,parent)
  local heading=page:CreateFontString(nil,"ARTWORK","GameFontNormalLarge")
  heading:SetPoint("TOPLEFT",0,0); heading:SetText(title)
  local note=page:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall")
  note:SetPoint("TOPLEFT",0,-26); note:SetPoint("RIGHT",page,"RIGHT",-8,0); note:SetJustifyH("LEFT"); note:SetText(description)
  local scroll=CreateFrame("ScrollFrame",nil,page)
  scroll:SetPoint("TOPLEFT",0,top or -100); scroll:SetPoint("BOTTOMRIGHT",-28,8)
  local content=CreateFrame("Frame",nil,scroll); content:SetSize(700,100); scroll:SetScrollChild(content)
  local bar=CreateFrame("EventFrame",nil,scroll,"MinimalScrollBar")
  bar:SetPoint("TOPLEFT",scroll,"TOPRIGHT",5,0); bar:SetPoint("BOTTOMLEFT",scroll,"BOTTOMRIGHT",5,0)
  ScrollUtil.InitScrollFrameWithScrollBar(scroll,bar)
  local text=content:CreateFontString(nil,"ARTWORK","GameFontHighlight")
  text:SetPoint("TOPLEFT",4,-4); text:SetWidth(690); text:SetJustifyH("LEFT")
  function page:SetLines(lines)
    text:SetText(type(lines)=="table" and table.concat(lines,"\n\n") or lines)
    content:SetHeight(math.max(100,(text:GetStringHeight() or 100)+16))
  end
  scroll:HookScript("OnSizeChanged",function(self,width)
    if width and width>40 then content:SetWidth(width-8); text:SetWidth(width-16); content:SetHeight(math.max(100,(text:GetStringHeight() or 100)+16)) end
  end)
  return page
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
      { "gold", "gold" }, { "auctionmail", "auctionmail" },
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
