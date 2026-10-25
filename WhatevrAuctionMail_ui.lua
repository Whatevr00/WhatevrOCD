local _, core = ...
local mail, manager = core.AuctionMail, core.InventoryManager
local function Text(parent, value, style)
  local label = parent:CreateFontString(nil, "ARTWORK", style or "GameFontHighlightSmall")
  label:SetJustifyH("LEFT"); label:SetText(value)
  return label
end
local function CreatePage(parent)
  local page = CreateFrame("Frame", nil, parent)
  local _,subtitle=manager:CreatePageHeading(page,"Auction Mail",
    "Choose items to mail to your auction character. Keep here applies only to this character.")
  local row=manager:CreateEntryRow(page,subtitle)
  local feedback=manager:CreateListFeedback(page,row)
  local function Feedback(text)
    core:CancelDeferred("auctionMail.feedback"); feedback:SetText(text)
    core:Defer("auctionMail.feedback", 2, function() feedback:SetText("") end, "auctionMailUI")
  end
  Text(row, "Recipient:"):SetPoint("LEFT", 0, 0)
  local recipient = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
  recipient:SetSize(175, 28); recipient:SetPoint("LEFT", row, "LEFT", 66, 0)
  recipient:SetAutoFocus(false); recipient:SetMaxLetters(80); recipient:SetTextInsets(6, 6, 0, 0)
  local syncing, recipientDirty
  local function SaveRecipient()
    if mail:SetRecipient(recipient:GetText()) then
      recipientDirty = false; recipient:ClearFocus(); Feedback("|cff80ff80Recipient saved.|r")
    else Feedback("|cffff6060Enter a character name, including realm if needed.|r") end
  end
  local save = manager:CreateButton(page, "Save", 0, 0, 70, SaveRecipient)
  save:ClearAllPoints(); save:SetPoint("LEFT", recipient, "RIGHT", 8, 0)
  recipient:SetScript("OnTextChanged", function()
    if not syncing then recipientDirty = recipient:GetText() ~= mail:GetSettings().recipient; save:SetEnabled(recipientDirty) end
  end)
  recipient:SetScript("OnEnterPressed", function() core:RunProtected("auctionMail.recipient", "Auction Mail recipient", SaveRecipient) end)
  recipient:SetScript("OnEscapePressed", function() recipientDirty=false; recipient:ClearFocus(); page:Refresh() end)
  local input,add=manager:CreateItemEntry(page,row)
  local function Add(value)
    local id, duplicate = mail:AddItem(value)
    if not id then Feedback("|cffff6060Enter a valid item ID or item link.|r"); return false end
    input:SetText(""); input:ClearFocus(); manager:InvalidateItem(id)
    Feedback(duplicate and "|cffffcc00Item is already on this list.|r" or "|cff80ff80Item added.|r")
    return true
  end
  input:SetScript("OnEnterPressed", function(self) core:RunProtected("auctionMail.add", "Auction Mail add item", function() Add(self:GetText()) end) end)
  add:SetScript("OnClick", function() core:RunProtected("auctionMail.add", "Auction Mail add item", function() Add(input:GetText()) end) end)
  local function Receive()
    core:RunProtected("auctionMail.drag", "Auction Mail drag item", function()
      local kind, id, link = core.SafeCallValues(GetCursorInfo)
      if kind == "item" and Add(link or id) then core.SafeCall(ClearCursor) end
    end)
  end
  input:SetScript("OnReceiveDrag", Receive); add:SetScript("OnReceiveDrag", Receive)
  local heading,inset,scroll,bar=manager:CreateListInset(page,row)
  manager:CreateListColumns(page,heading,scroll,{
    {text="Bags",width=64,x=-240},
    {text="Keep here",width=90,x=-166},
  },-4)
  inset:EnableMouse(true); inset:SetScript("OnReceiveDrag", Receive)
  scroll:EnableMouse(true); scroll:SetScript("OnReceiveDrag", Receive)
  local empty = Text(inset, "No auction-mail items", "GameFontDisable")
  empty:SetPoint("BOTTOM", inset, "CENTER", 0, 4)
  local emptyHint = Text(inset, "Add an item above, then prepare your mail at a mailbox.", "GameFontDisableSmall")
  emptyHint:SetPoint("TOPLEFT", inset, "LEFT", 14, -4); emptyHint:SetPoint("TOPRIGHT", inset, "RIGHT", -14, -4)
  emptyHint:SetJustifyH("CENTER")
  local view = CreateScrollBoxListLinearView(); view:SetElementExtent(40)
  view:SetElementInitializer("Button", function(item, data)
    if not item.initialized then
      item.initialized = true; item:RegisterForClicks("LeftButtonUp")
      item:SetHighlightAtlas("auctionhouse-ui-row-highlight")
      item.icon = item:CreateTexture(nil, "ARTWORK"); item.icon:SetSize(28, 28); item.icon:SetPoint("LEFT", 2, 0)
      item.border = manager:AddItemBorder(item, item.icon, 32)
      item.name = Text(item, "", "GameFontHighlight"); item.name:SetWordWrap(false)
      item.name:SetPoint("LEFT", item.icon, "RIGHT", 8, 0)
      item.count = Text(item, ""); item.count:SetPoint("RIGHT", -176, 0); item.count:SetWidth(64); item.count:SetJustifyH("CENTER")
      item.name:SetPoint("RIGHT", item.count, "LEFT", -12, 0)
      item.keep = manager:CreateCheck(item, "", 0, 0, function(value) mail:SetIgnored(item.itemID, value) end)
      item.keep:ClearAllPoints(); item.keep:SetPoint("RIGHT", item, "RIGHT", -140, 0)
      item.remove = CreateFrame("Button", nil, item)
      local label = Text(item.remove, "Remove"); label:SetPoint("CENTER"); item.remove:SetFontString(label)
      item.remove:SetSize(64, 22); item.remove:SetPoint("RIGHT", -2, 0); item.remove:SetText("Remove")
      item.remove:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      item.remove:SetScript("OnClick", function() core:RunProtected("auctionMail.remove", "Auction Mail remove item", function() mail:RemoveItem(item.itemID) end) end)
      item:SetScript("OnReceiveDrag", Receive)
      item:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.itemLink then GameTooltip:SetHyperlink(self.itemLink) elseif GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemID) end
        GameTooltip:Show()
      end)
      item:SetScript("OnLeave", GameTooltip_Hide)
      item:SetScript("OnClick", function(self) manager:HandleItemClick(self.itemID, self.itemLink) end)
    end
    item.itemID, item.itemLink = data.itemID, data.link
    item.icon:SetTexture(data.icon); item.name:SetText(data.link or data.name)
    item.count:SetText(data.count); item.keep:SetChecked(data.ignored)
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(scroll, bar, view)
  if ScrollUtil.AddManagedScrollBarVisibilityBehavior then ScrollUtil.AddManagedScrollBarVisibilityBehavior(scroll, bar) end
  local renderedByID,renderedOrder
  function page:Refresh()
    local settings = mail:GetSettings()
    if not recipientDirty then syncing=true; recipient:SetText(settings.recipient); syncing=false; save:Disable() end
    local counts, ignored, entries = mail:GetCounts(), mail:GetIgnored(), {}
    local byID,changed,orderChanged={},renderedByID==nil,renderedByID==nil
    for id in pairs(settings.items) do
      local display = manager:GetItemDisplay(id)
      local entry={itemID=id, name=display.name, link=display.link, icon=display.icon, count=counts[id] or 0, ignored=ignored[id] == true}
      entries[#entries+1]=entry; byID[id]=entry
      local old=renderedByID and renderedByID[id]
      if not old or old.name~=entry.name or old.ignored~=entry.ignored then orderChanged=true; changed=true end
      if old and (old.link~=entry.link or old.icon~=entry.icon or old.count~=entry.count) then changed=true end
    end
    if renderedOrder and #renderedOrder~=#entries then changed=true; orderChanged=true end
    if not changed then return end
    if orderChanged then
      table.sort(entries, function(a,b)
        if a.ignored ~= b.ignored then return a.ignored end
        local left, right = a.name:lower(), b.name:lower()
        return left == right and a.itemID < b.itemID or left < right
      end)
    else
      -- Counts/icons can change without invalidating the established sort order.
      for index,old in ipairs(renderedOrder) do entries[index]=byID[old.itemID] end
    end
    renderedByID,renderedOrder=byID,entries
    empty:SetShown(#entries == 0); emptyHint:SetShown(#entries == 0)
    scroll:SetDataProvider(CreateDataProvider(entries), true)
  end
  page:SetScript("OnShow", function(self) mail:InvalidateCounts(); self:RegisterEvent("BAG_UPDATE_DELAYED") end)
  page:SetScript("OnHide", function(self)
    self:UnregisterAllEvents(); recipientDirty=false
    core:CancelDeferredOwner("auctionMailUI"); feedback:SetText("")
  end)
  page:SetScript("OnEvent", function() mail:InvalidateCounts(); manager:RefreshSelected() end)
  function page:ContainsItem(id) return mail:GetItems()[id] == true end
  return page
end
manager:RegisterPage("auctionmail", 50, CreatePage, "Auction Mail")
_G.WhatevrOCDAuctionMailOpen = function() manager:Show("auctionmail") end
local registered
function mail:RegisterSettings()
  if registered then return true end
  local api, helpers = core.SettingsAPI, core.SettingsHelpers
  local parent = manager:GetSettingsCategory()
  if not parent or not api or not helpers or not helpers:CanRegister("RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox", "RegisterAddOnCategory") then return false end
  local category = api.RegisterVerticalLayoutSubcategory(parent, "Auction Mail")
  helpers:AddHeader(category, "Auction Mail")
  helpers:AddCheckbox(category, "WHATEVROCD_AUCTION_MAIL_ENABLED", "Enable auction-mail preparation", false,
    function() return mail:GetSettings().enabled end, function(value) mail:SetEnabled(value) end,
    "Adds a mailbox button to prepare configured items, then send them after you review the mail.")
  helpers:AddButtonRow(category, {leftText="Open Auction Mail", leftCallback=_G.WhatevrOCDAuctionMailOpen})
  api.RegisterAddOnCategory(category); registered=true; return true
end
