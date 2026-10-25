local _, core = ...
local Mail = {}
core.AuctionMail = Mail
core:RegisterDatabaseRootKey("account", "auctionMail")
local Read, Safe = core.SafeCallValues, core.SafeCall
local store, active, queue, prepared, sending, mailButton, mailboxHidden
local events = CreateFrame("Frame")
local countsCache
local OWNER = "auctionMail"
local MAX_ATTACHMENTS = ATTACHMENTS_MAX_SEND or 12

local function CharacterKey()
  local name, realm = Read(UnitFullName, "player")
  name = name or Read(UnitName, "player") or "Unknown"
  realm = realm or Read(GetNormalizedRealmName) or Read(GetRealmName) or "Unknown"
  return name .. "-" .. realm
end
local function Trim(value)
  return type(value) == "string" and value:match("^%s*(.-)%s*$") or ""
end
local function Refresh()
  if core.InventoryManager then core.InventoryManager:RefreshSelected() end
end
local function Print(text) core:Print(text, "Auction Mail") end

function Mail:InitializeStore()
  if store then return end
  WhatevrOCDDB = WhatevrOCDDB or {}
  store = type(WhatevrOCDDB.auctionMail) == "table" and WhatevrOCDDB.auctionMail or {}
  WhatevrOCDDB.auctionMail = store
  store.enabled = store.enabled == true
  store.recipient = Trim(store.recipient)
  store.items = type(store.items) == "table" and store.items or {}
  store.ignored = type(store.ignored) == "table" and store.ignored or {}
  for id, value in pairs(store.items) do
    if core:ParseItemID(id) ~= id or value ~= true then store.items[id] = nil end
  end
  for character, items in pairs(store.ignored) do
    if type(character) ~= "string" or type(items) ~= "table" then store.ignored[character] = nil
    else
      for id, value in pairs(items) do
        if core:ParseItemID(id) ~= id or value ~= true then items[id] = nil end
      end
    end
  end
  self:MigrateLegacy()
end
function Mail:MigrateLegacy()
  local legacy = _G.WhatevrProfsDB
  if not store or store.migrated or type(legacy) ~= "table" then return end
  if legacy.auctionMailItems == nil and legacy.auctionMailRecipient == nil and legacy.auctionMailEnabled == nil then return end
  -- Keep the source data as a backup; the old runtime is removed from WhatevrProfs.
  if not next(store.items) and store.recipient == "" then
    store.enabled = legacy.auctionMailEnabled ~= false
    store.recipient = Trim(legacy.auctionMailRecipient)
    if store.recipient == "" then store.recipient = "Weliketools-Tichondrius" end
    for _, value in ipairs(type(legacy.auctionMailItems) == "table" and legacy.auctionMailItems or {}) do
      local id = core:ParseItemID(value)
      if id then store.items[id] = true end
    end
    for character, items in pairs(type(legacy.auctionMailIgnoredItems) == "table" and legacy.auctionMailIgnoredItems or {}) do
      if type(character) == "string" and type(items) == "table" then
        store.ignored[character] = store.ignored[character] or {}
        for value, ignored in pairs(items) do
          local id = core:ParseItemID(value)
          if id and ignored == true then store.ignored[character][id] = true end
        end
      end
    end
  end
  store.migrated = true
  countsCache=nil
end
function Mail:GetSettings() self:InitializeStore(); return store end
function Mail:GetItems() return self:GetSettings().items end
function Mail:GetIgnored()
  self:InitializeStore()
  local key = CharacterKey()
  store.ignored[key] = store.ignored[key] or {}
  return store.ignored[key]
end
function Mail:GetCharacterName() return CharacterKey() end
local UpdateButton
local function Reset()
  core:CancelDeferredOwner(OWNER)
  queue, prepared, sending = nil, nil, nil
  if UpdateButton then UpdateButton() end
end
function Mail:SetEnabled(value)
  self:GetSettings().enabled = value == true
  store.migrated = true
  if not store.enabled then Reset() end
  if UpdateButton then UpdateButton() end
  Refresh()
end
function Mail:SetRecipient(value)
  value = Trim(value)
  if value == "" or #value > 80 or value:find("[|\r\n]") then return false end
  self:GetSettings().recipient = value; store.migrated = true; Reset(); Refresh(); return true
end
function Mail:AddItem(value)
  local id = core:ParseItemID(value)
  if not id then return nil end
  local items = self:GetItems()
  if items[id] then return id, true end
  items[id] = true; store.migrated = true; self:InvalidateCounts(); Reset(); Refresh(); return id, false
end
function Mail:RemoveItem(value)
  local id = core:ParseItemID(value)
  if not id or not self:GetItems()[id] then return false end
  store.items[id] = nil; store.migrated = true; self:InvalidateCounts()
  for _, items in pairs(store.ignored) do items[id] = nil end
  Reset(); Refresh(); return true
end
function Mail:SetIgnored(id, value)
  if not self:GetItems()[id] then return false end
  self:GetIgnored()[id] = value == true or nil
  store.migrated = true
  Reset(); Refresh(); return true
end
function Mail:InvalidateCounts() countsCache=nil end
function Mail:GetCounts()
  if countsCache then return countsCache end
  local counts, items = {}, self:GetItems()
  for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5 do
    for slot = 1, Read(C_Container.GetContainerNumSlots, bag) or 0 do
      local info = Read(C_Container.GetContainerItemInfo, bag, slot)
      if info and items[info.itemID] then counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1) end
    end
  end
  countsCache=counts
  return counts
end
local function MailOpen()
  return active and store.enabled and not mailboxHidden and MailFrame and MailFrame:IsShown() and SendMailFrame
end
local function Attachments()
  local parts, records, count = {}, {}, 0
  if type(GetSendMailItem) ~= "function" then return nil end
  for slot = 1, MAX_ATTACHMENTS do
    local _, id, _, amount = Read(GetSendMailItem, slot)
    if id then
      count = count + 1
      local link = Read(GetSendMailItemLink, slot) or ""
      records[slot] = {id=id, count=amount or 1, link=link}
      parts[#parts+1] = slot .. ":" .. id .. ":" .. (amount or 1) .. ":" .. link
    end
  end
  return table.concat(parts, ";"), count, records
end
local function NoMoney()
  return Read(GetSendMailMoney) == 0 and Read(GetSendMailCOD) == 0
end
local function Stop(text)
  Reset()
  if text then Print(text) end
end
local Pump
local function HandleAttachments()
  if not queue or not queue.waiting then return end
  local signature, count, records = Attachments()
  if count == queue.attached + 1 then
    for slot, item in pairs(queue.attachments) do
      local now = records[slot]
      if not now or now.id ~= item.id or now.count ~= item.count or now.link ~= item.link then
        Stop("Mail attachments changed. Review the current mail."); return
      end
    end
    for slot, item in pairs(records) do
      if not queue.attachments[slot] and (item.id ~= queue.pendingID or item.count ~= queue.pendingCount) then
        Stop("An unexpected item was attached. Review the current mail."); return
      end
    end
    core:CancelDeferred("auctionMail.attachTimeout")
    Mail:InvalidateCounts()
    queue.attached = count; queue.signature = signature; queue.attachments = records; queue.waiting = false
    core:Defer("auctionMail.attach", 0, Pump, OWNER)
  elseif count ~= queue.attached then Stop("Mail attachments changed. Review them before preparing another batch.") end
end
Pump = function()
  if not queue or queue.waiting then return end
  if not MailOpen() or not SendMailFrame:IsShown() or Read(InCombatLockdown) == true or Read(GetCursorInfo) ~= nil or not NoMoney() then
    Stop("Auction-mail preparation stopped. Review the mail before continuing."); return
  end
  local signature = Attachments()
  if signature ~= queue.signature then Stop("Mail attachments changed. Review the current mail."); return end
  while queue.index <= #queue.slots and queue.attached < MAX_ATTACHMENTS do
    local slot = queue.slots[queue.index]; queue.index = queue.index + 1
    local info = Read(C_Container.GetContainerItemInfo, slot.bag, slot.slot)
    if info and info.itemID == slot.id and (info.stackCount or 1) == slot.count
      and not info.isLocked and not info.isBound and store.items[slot.id] and not Mail:GetIgnored()[slot.id] then
      queue.waiting = true; queue.pendingID = slot.id; queue.pendingCount = slot.count
      core:Defer("auctionMail.attachTimeout", 2, function()
        Stop("An item could not be attached. Review the current mail before continuing.")
      end, OWNER)
      local ok = Safe(C_Container.UseContainerItem, slot.bag, slot.slot)
      if not ok then Stop("An item could not be attached. Review the current mail."); return end
      HandleAttachments()
      return
    end
  end
  if queue.attached > 0 then
    prepared = { signature=queue.signature, recipient=store.recipient }
    Print("Auction mail prepared for " .. store.recipient .. ". Review it, then click Send Auction Mail.")
  else Print("No eligible configured items found. Locked, bound, and Keep here items are skipped.") end
  queue = nil; UpdateButton()
end
function Mail:Prepare()
  self:InitializeStore()
  if not MailOpen() or queue or sending then return false end
  if Read(InCombatLockdown) == true or Read(GetCursorInfo) ~= nil then Print("Leave combat and clear your cursor before preparing mail."); return false end
  if store.recipient == "" then Print("Set an auction-mail recipient in Inventory Manager first."); return false end
  local signature, count = Attachments()
  if not signature or count ~= 0 or not NoMoney() then Print("Clear existing attachments, gold, and COD before preparing auction mail."); return false end
  if not SendMailFrame:IsShown() then
    if MailFrameTab_OnClick then Safe(MailFrameTab_OnClick, nil, 2) else Safe(SetSendMailShowing, true) end
  end
  if not SendMailFrame:IsShown() or not SendMailNameEditBox or not SendMailSubjectEditBox then return false end
  local slots, ignored = {}, self:GetIgnored()
  for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5 do
    for slot = 1, Read(C_Container.GetContainerNumSlots, bag) or 0 do
      local info = Read(C_Container.GetContainerItemInfo, bag, slot)
      if info and store.items[info.itemID] and not ignored[info.itemID] and not info.isLocked and not info.isBound then
        slots[#slots+1] = {bag=bag, slot=slot, id=info.itemID, count=info.stackCount or 1}
        if #slots >= MAX_ATTACHMENTS then break end
      end
    end
    if #slots >= MAX_ATTACHMENTS then break end
  end
  if #slots == 0 then Print("No eligible configured items found. Locked, bound, and Keep here items are skipped."); return false end
  SendMailNameEditBox:SetText(store.recipient); SendMailNameEditBox:ClearFocus()
  SendMailSubjectEditBox:SetText("Profession materials")
  prepared = nil
  queue = {slots=slots, index=1, attached=0, signature=signature, attachments={}}
  UpdateButton(); Pump(); return true
end
function Mail:SendPrepared()
  if not prepared or sending or queue or not MailOpen() or not SendMailFrame:IsShown() or Read(InCombatLockdown) == true then return false end
  local recipient = Trim(Read(SendMailNameEditBox and SendMailNameEditBox.GetText, SendMailNameEditBox))
  if recipient ~= prepared.recipient or Attachments() ~= prepared.signature or not NoMoney() then
    Stop("The prepared mail changed. Review it before sending with the mailbox controls."); return false
  end
  sending = true; UpdateButton()
  local ok, result = Safe(SendMail, recipient,
    Read(SendMailSubjectEditBox.GetText, SendMailSubjectEditBox) or "",
    Read(SendMailBodyEditBox and SendMailBodyEditBox.GetText, SendMailBodyEditBox) or "")
  if not ok or result == false then sending = false; UpdateButton(); return false end
  return true
end
UpdateButton = function()
  if not mailButton then return end
  mailButton:SetShown(MailOpen() and true or false)
  mailButton:SetText(sending and "Sending..." or queue and "Preparing..." or prepared and "Send Auction Mail" or "Prepare Auction Mail")
  mailButton:SetEnabled(not sending and not queue)
end
local function CreateMailButton()
  if not mailButton and MailFrame and SendMailFrame then
    mailButton = CreateFrame("Button", "WhatevrOCD_AuctionMailButton", MailFrame, "SharedButtonTemplate")
    mailButton:SetSize(180, 24); mailButton:SetPoint("LEFT", MailFrame, "BOTTOMLEFT", 170, -16)
    if MailFrame.GetFrameLevel and SendMailFrame.GetFrameLevel then
      mailButton:SetFrameLevel(math.max(MailFrame:GetFrameLevel(), SendMailFrame:GetFrameLevel()) + 5)
    end
    MailFrame:HookScript("OnShow", function() mailboxHidden=false; UpdateButton() end)
    MailFrame:HookScript("OnHide", function() mailboxHidden=true; Reset(); mailButton:Hide() end)
    SendMailFrame:HookScript("OnShow", UpdateButton)
    SendMailFrame:HookScript("OnHide", Reset)
    mailButton:SetScript("OnClick", function()
      core:RunProtected("auctionMail.mailbox", "Auction Mail mailbox action", function()
        if prepared then Mail:SendPrepared() else Mail:Prepare() end
      end)
    end)
  end
  UpdateButton()
end
function Mail:EnableIntegration()
  self:InitializeStore(); active = true; self:InvalidateCounts()
  for _, event in ipairs({"MAIL_SHOW", "MAIL_CLOSED", "MAIL_SEND_INFO_UPDATE", "MAIL_SEND_SUCCESS", "MAIL_FAILED", "ADDON_LOADED", "BAG_UPDATE_DELAYED"}) do events:RegisterEvent(event) end
  CreateMailButton()
end
function Mail:DisableIntegration()
  active = false; events:UnregisterAllEvents(); Reset()
end
events:SetScript("OnEvent", function(_, event, addon)
  core:RunProtected("auctionMail.event", "Auction Mail event", function()
    if event == "BAG_UPDATE_DELAYED" then Mail:InvalidateCounts()
    elseif event == "ADDON_LOADED" then
      if addon == "WhatevrProfs" then Mail:MigrateLegacy(); Refresh() end
      if addon == "Blizzard_MailUI" or addon == "Blizzard_MailFrame" then CreateMailButton() end
    elseif event == "MAIL_SHOW" then
      Reset(); CreateMailButton()
      -- MAIL_SHOW can precede the Blizzard mail frame's OnShow handler.
      core:Defer("auctionMail.button", 0, function()
        if active then CreateMailButton() end
      end, OWNER)
    elseif event == "MAIL_SEND_INFO_UPDATE" then HandleAttachments()
    elseif event == "MAIL_FAILED" then sending = false; UpdateButton()
    else Reset() end
  end)
end)
