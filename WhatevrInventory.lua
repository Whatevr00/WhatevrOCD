-- Gold and auction-mail automation plus shared Inventory Manager pages and item metadata.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrGold.lua
local _,core=...
local Gold={}
core.Gold=Gold
core:RegisterDatabaseRootKey("account","gold")
core:RegisterDatabaseRootKey("character","gold")
local account,character,currentGUID
local newCharacterStore
local enabled=false
local rosterVersion=0
local pendingTransfer
local moneyEvents=CreateFrame("Frame")
local Read=core.SafeCallValues
local MAX_GOLD=999999999
local function Amount(value)
  value=tonumber(value)
  if not value or value~=value or value<0 or value>MAX_GOLD then return nil end
  return math.floor(value)
end
function Gold:InitializeStore()
  if account then return end
  WhatevrOCDDB=WhatevrOCDDB or {}; WhatevrOCDCharDB=WhatevrOCDCharDB or {}
  newCharacterStore=type(WhatevrOCDCharDB.gold)~="table"
  account=type(WhatevrOCDDB.gold)=="table" and WhatevrOCDDB.gold or {}
  character=type(WhatevrOCDCharDB.gold)=="table" and WhatevrOCDCharDB.gold or {}
  WhatevrOCDDB.gold,WhatevrOCDCharDB.gold=account,character
  if type(account.enabled)~="boolean" then account.enabled=false end
  if type(account.withdraw)~="boolean" then account.withdraw=true end
  account.target=Amount(account.target) or 15000
  character.target=Amount(character.target)
  character.excluded=character.excluded==true
  character.exclusionMigrated=character.exclusionMigrated==true
  account.characters=type(account.characters)=="table" and account.characters or {}
  account.excludedCharacters=type(account.excludedCharacters)=="table" and account.excludedCharacters or {}
  for guid,entry in pairs(account.characters) do
    if type(guid)~="string" or type(entry)~="table" or type(entry.name)~="string" then account.characters[guid]=nil
    else account.characters[guid]={name=entry.name,realm=type(entry.realm)=="string" and entry.realm or "",class=type(entry.class)=="string" and entry.class or nil,target=Amount(entry.target)} end
  end
  for guid,value in pairs(account.excludedCharacters) do
    if type(guid)~="string" or value~=true then account.excludedCharacters[guid]=nil end
  end
  core:PruneDatabaseTable(account,{enabled=true,withdraw=true,target=true,characters=true,excludedCharacters=true})
  core:PruneDatabaseTable(character,{target=true,excluded=true,exclusionMigrated=true})
end
local function RegisterCurrentCharacter()
  currentGUID=currentGUID or Read(UnitGUID,"player")
  if type(currentGUID)~="string" then return end
  local previous=account.characters[currentGUID]
  if newCharacterStore and not previous then character.excluded=true end
  newCharacterStore=false
  local name=Read(UnitName,"player") or (previous and previous.name) or "Current character"
  local realm=Read(GetRealmName) or (previous and previous.realm) or ""
  local _,class=Read(UnitClass,"player")
  class=type(class)=="string" and class or (previous and previous.class)
  if not previous or previous.name~=name or previous.realm~=realm or previous.class~=class or previous.target~=character.target then
    account.characters[currentGUID]={name=name,realm=realm,class=class,target=character.target}
    rosterVersion=rosterVersion+1
  end
  -- Import per-character exclusions once; subsequent shared edits must
  -- survive loading another character's older saved flag.
  if not character.exclusionMigrated then
    if character.excluded then account.excludedCharacters[currentGUID]=true; rosterVersion=rosterVersion+1 end
    character.exclusionMigrated=true
  end
  character.excluded=account.excludedCharacters[currentGUID]==true
end
function Gold:GetSettings()
  self:InitializeStore(); RegisterCurrentCharacter()
  return account,character
end
function Gold:GetCharacterVersion() self:GetSettings(); return rosterVersion end
function Gold:GetCharacters()
  self:GetSettings()
  local rows={}
  for guid,entry in pairs(account.characters) do
    if not entry.class then
      local _,class=Read(GetPlayerInfoByGUID,guid)
      if type(class)=="string" then entry.class=class; rosterVersion=rosterVersion+1 end
    end
    rows[#rows+1]={guid=guid,name=entry.name,realm=entry.realm,class=entry.class,target=entry.target or account.target,current=guid==currentGUID,excluded=account.excludedCharacters[guid]==true}
  end
  table.sort(rows,function(a,b)
    if a.current~=b.current then return a.current end
    if a.name~=b.name then return a.name<b.name end
    if a.realm~=b.realm then return a.realm<b.realm end
    return a.guid<b.guid
  end)
  return rows
end
function Gold:SetCharacterExcluded(guid,value)
  self:GetSettings()
  if type(guid)~="string" or not account.characters[guid] then return false end
  if (account.excludedCharacters[guid]==true)==(value==true) then return true end
  account.excludedCharacters[guid]=value==true or nil
  rosterVersion=rosterVersion+1
  if guid==currentGUID then character.excluded=value==true end
  if core.InventoryManager then core.InventoryManager:RefreshSelected() end
  return true
end
function Gold:SetSetting(key,value,scope)
  self:GetSettings()
  if key=="excluded" and scope=="character" and currentGUID then return self:SetCharacterExcluded(currentGUID,value) end
  local db=scope=="character" and character or account
  if key=="target" then
    if scope=="character" and value==nil then
      character.target=nil; RegisterCurrentCharacter()
      if core.InventoryManager then core.InventoryManager:RefreshSelected() end
      return true
    end
    value=Amount(value); if not value then return false end
  elseif not ((scope=="character" and key=="excluded") or (scope~="character" and (key=="enabled" or key=="withdraw"))) then return false
  else value=value==true end
  local changed=db[key]~=value
  db[key]=value
  if key=="target" and changed then
    if scope=="character" then RegisterCurrentCharacter() else rosterVersion=rosterVersion+1 end
  end
  if core.InventoryManager then core.InventoryManager:RefreshSelected() end
  return true
end
function Gold:GetPlan()
  self:GetSettings()
  local plan={target=character.target or account.target,amount=0}
  if not account.enabled then plan.reason="Automatic balancing is off"; return plan end
  if character.excluded then plan.reason="This character is excluded"; return plan end
  if not core.BankCoordinator:IsBankOpen() then plan.reason="Open an available Warband bank"; return plan end
  if InCombatLockdown and InCombatLockdown() then plan.reason="Unavailable in combat"; return plan end
  local bankType=Enum and Enum.BankType and Enum.BankType.Account
  plan.bankType=bankType
  if not bankType or not C_Bank or Read(C_Bank.CanUseBank,bankType)~=true
    or Read(C_Bank.DoesBankTypeSupportMoneyTransfer,bankType)~=true then plan.reason="Open an available Warband bank"; return plan end
  local lockRead,locked=core.SafeCall(C_Bank.FetchBankLockedReason,bankType)
  if not lockRead or locked~=nil then plan.reason="Warband bank is locked or unavailable"; return plan end
  local money=Read(GetMoney)
  if type(money)~="number" then plan.reason="Character gold is unavailable"; return plan end
  plan.money=money
  local difference=money-plan.target*10000
  if difference>0 then
    if Read(C_Bank.CanDepositMoney,bankType)~=true then plan.reason="Deposits unavailable"; return plan end
    plan.direction="deposit"; plan.amount=difference
  elseif difference<0 and account.withdraw then
    if Read(C_Bank.CanWithdrawMoney,bankType)~=true then plan.reason="Withdrawals unavailable"; return plan end
    local available=Read(C_Bank.FetchDepositedMoney,bankType)
    if type(available)~="number" then plan.reason="Warband balance is unavailable"; return plan end
    plan.bankMoney=available
    plan.direction="withdraw"; plan.amount=math.max(0,math.min(-difference,available))
    if plan.amount==0 then plan.reason="No Warband gold available" end
  else plan.reason=difference==0 and "At target" or "Withdrawals are off" end
  return plan
end

local function ConfirmTransfer()
  local request = pendingTransfer
  if not request or request.issuing then return end
  local money=Read(GetMoney)
  local bankMoney=Read(C_Bank and C_Bank.FetchDepositedMoney,request.bankType)
  if type(money)~="number" or type(bankMoney)~="number" or pendingTransfer~=request then return end
  if request.direction=="deposit" and money<=request.expectedMoney and bankMoney>=request.expectedBankMoney
    or request.direction=="withdraw" and money>=request.expectedMoney and bankMoney<=request.expectedBankMoney then
    pendingTransfer=nil
  end
end
moneyEvents:SetScript("OnEvent",ConfirmTransfer)

function Gold:Balance()
  if not enabled then return false,"Gold balancing is disabled" end
  ConfirmTransfer()
  if pendingTransfer then return false,"Waiting for confirmation of the previous gold transfer." end
  local plan=self:GetPlan()
  if plan.amount<=0 then return false,plan.reason end
  local bankMoney=plan.bankMoney or Read(C_Bank.FetchDepositedMoney,plan.bankType)
  if type(bankMoney)~="number" then return false,"Warband balance is unavailable" end
  local deposit=plan.direction=="deposit"
  local bankDelta=deposit and plan.amount or -plan.amount
  local callback=C_Bank.WithdrawMoney
  if deposit then callback=C_Bank.DepositMoney end
  local request={
    direction=plan.direction, bankType=plan.bankType, issuing=true,
    expectedMoney=plan.money-bankDelta, expectedBankMoney=bankMoney+bankDelta,
  }
  -- A request blocks further transfers until rejected or acknowledged. Its
  -- lifetime is independent of the bank window and integration subscriptions.
  pendingTransfer=request
  local succeeded,result=core.SafeCall(callback,plan.bankType,plan.amount)
  if not succeeded or result==false then
    if pendingTransfer==request then pendingTransfer=nil end
    return false,"Gold transfer unavailable"
  end
  request.issuing=false
  ConfirmTransfer()
  local formatMoney=C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetMoneyString
  local text=Read(formatMoney,plan.amount) or (plan.amount.." copper")
  core:Print((plan.direction=="deposit" and "Requested deposit of " or "Requested withdrawal of ")..text.." (Warband gold target).","Gold")
  if core.InventoryManager then core.InventoryManager:RefreshSelected() end
  return true,plan
end
core.BankCoordinator:RegisterPhase("goldBalance",40,function(serial,done)
  if enabled and core.BankCoordinator:IsCycleActive(serial) then Gold:Balance() end
  done()
end)
function Gold:EnableIntegration()
  self:GetSettings(); enabled=true
  moneyEvents:RegisterEvent("PLAYER_MONEY")
  moneyEvents:RegisterEvent("ACCOUNT_MONEY")
  ConfirmTransfer()
  core.BankCoordinator:SetPhaseEnabled("goldBalance",true)
end
function Gold:DisableIntegration()
  enabled=false; moneyEvents:UnregisterAllEvents()
  -- Retain pending requests when disabled so re-enabling cannot send them twice.
  core.BankCoordinator:SetPhaseEnabled("goldBalance",false)
end
-- END FEATURE: WhatevrGold.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAuctionMail.lua
local _, core = ...
local Mail = {}
core.AuctionMail = Mail
core:RegisterDatabaseRootKey("account", "auctionMail")
local Read, Safe = core.SafeCallValues, core.SafeCall
local store, active, batch, mailButton, mailboxHidden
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
  store.migrated = store.migrated == true or nil
  store.recipient = Trim(store.recipient)
  store.items = core:ValidateItemSet(store.items)
  store.ignored = type(store.ignored) == "table" and store.ignored or {}
  for character, items in pairs(store.ignored) do
    if type(character) ~= "string" or type(items) ~= "table" then store.ignored[character] = nil
    else
      core:ValidateItemSet(items)
      if not next(items) then store.ignored[character] = nil end
    end
  end
  self:MigrateLegacy()
  core:PruneDatabaseTable(store, { enabled=true, recipient=true, items=true, ignored=true, migrated=true })
end
function Mail:MigrateLegacy()
  local legacy = _G.WhatevrProfsDB
  if not store or store.migrated or type(legacy) ~= "table" then return end
  if legacy.auctionMailItems == nil and legacy.auctionMailRecipient == nil and legacy.auctionMailEnabled == nil then return end
  -- Preserve the legacy profession mail data as the migration backup.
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
local UpdateButton
local function Reset()
  core:CancelDeferredOwner(OWNER)
  batch = nil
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
  local queue = batch
  if not queue or queue.phase ~= "waitingForAttachment" then return end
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
    queue.attached = count; queue.signature = signature; queue.attachments = records
    queue.phase = "preparing"
    core:Defer("auctionMail.attach", 0, Pump, OWNER)
  elseif count ~= queue.attached then Stop("Mail attachments changed. Review them before preparing another batch.") end
end
Pump = function()
  local queue = batch
  if not queue or queue.phase ~= "preparing" then return end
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
      queue.phase = "waitingForAttachment"
      queue.pendingID = slot.id; queue.pendingCount = slot.count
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
    batch = { phase="prepared", signature=queue.signature, recipient=store.recipient }
    Print("Auction mail prepared for " .. store.recipient .. ". Review it, then click Send Auction Mail.")
  else
    batch = nil
    Print("No eligible configured items found. Locked, bound, and Keep here items are skipped.")
  end
  UpdateButton()
end
function Mail:Prepare()
  self:InitializeStore()
  if not MailOpen() or (batch and batch.phase ~= "prepared") then return false end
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
  batch = {phase="preparing", slots=slots, index=1, attached=0, signature=signature, attachments={}}
  UpdateButton(); Pump(); return true
end
function Mail:SendPrepared()
  local prepared = batch
  if not prepared or prepared.phase ~= "prepared" or not MailOpen() or not SendMailFrame:IsShown() or Read(InCombatLockdown) == true then return false end
  local recipient = Trim(Read(SendMailNameEditBox and SendMailNameEditBox.GetText, SendMailNameEditBox))
  if recipient ~= prepared.recipient or Attachments() ~= prepared.signature or not NoMoney() then
    Stop("The prepared mail changed. Review it before sending with the mailbox controls."); return false
  end
  prepared.phase = "sending"; UpdateButton()
  local ok, result = Safe(SendMail, recipient,
    Read(SendMailSubjectEditBox.GetText, SendMailSubjectEditBox) or "",
    Read(SendMailBodyEditBox and SendMailBodyEditBox.GetText, SendMailBodyEditBox) or "")
  if not ok or result == false then
    if batch == prepared then prepared.phase = "prepared"; UpdateButton() end
    return false
  end
  return true
end
UpdateButton = function()
  if not mailButton then return end
  mailButton:SetShown(MailOpen() and true or false)
  local phase = batch and batch.phase
  local preparing = phase == "preparing" or phase == "waitingForAttachment"
  mailButton:SetText(phase == "sending" and "Sending..." or preparing and "Preparing..." or phase == "prepared" and "Send Auction Mail" or "Prepare Auction Mail")
  mailButton:SetEnabled(phase ~= "sending" and not preparing)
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
        if batch and batch.phase == "prepared" then Mail:SendPrepared() else Mail:Prepare() end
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
      -- Defer setup because MAIL_SHOW may arrive before the native frame's OnShow handler.
      core:Defer("auctionMail.button", 0, function()
        if active then CreateMailButton() end
      end, OWNER)
    elseif event == "MAIL_SEND_INFO_UPDATE" then HandleAttachments()
    elseif event == "MAIL_SEND_SUCCESS" then
      -- Global mail results are independent of a batch still attaching items.
      if not batch or batch.phase == "sending" or batch.phase == "prepared" then Reset() end
    elseif event == "MAIL_FAILED" then
      if batch and batch.phase == "sending" then batch.phase = "prepared"; UpdateButton() end
    elseif event == "MAIL_CLOSED" then Reset() end
  end)
end)
-- END FEATURE: WhatevrAuctionMail.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrInventoryManager.lua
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
  -- Item-data notifications may come from tooltip reads even for fully cached items.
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

-- Shared dimensions for Inventory Manager headers and item lists.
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
  -- Allow a new bounded metadata request when the user reopens the page.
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
  -- Honor the scheduled retry delay even when more item-data events arrive.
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
      -- Recompute ownership classification without discarding unchanged item metadata.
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

-- Create the shared secondary-page controls only when a page needs them.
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
-- END FEATURE: WhatevrInventoryManager.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrGold_ui.lua
local _, core = ...
local manager, gold = core.InventoryManager, core.Gold
local Read = core.SafeCallValues

local function Group(value)
  local text = tostring(math.floor(value))
  repeat
    local count
    text, count = text:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
    if count == 0 then return text end
  until false
end

local function Money(value)
  if type(value) ~= "number" then return "Unavailable" end
  if value > 0 and value < 10000 then return "<1 g" end
  return Group(value / 10000) .. " g"
end

local function ClassColor(class)
  local color=class and (Read(C_ClassColor and C_ClassColor.GetClassColor,class)
    or RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
  local r,g,b
  if color then
    r,g,b=Read(color.GetRGB,color)
    r,g,b=r or color.r,g or color.g,b or color.b
  end
  return r or 1,g or 1,b or 1
end

local function Text(parent, value, x, y, style)
  local text = parent:CreateFontString(nil, "ARTWORK", style or "GameFontHighlight")
  text:SetPoint("TOPLEFT", x, y)
  text:SetJustifyH("LEFT")
  text:SetText(value)
  return text
end

local function Card(parent, height)
  local card = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
  card:SetHeight(height)
  return card
end

local function CreatePage(parent)
  local page = CreateFrame("Frame", nil, parent)
  manager:CreatePageHeading(page,"Gold",
    "Keep a set amount on this character. Move the rest to your Warband bank.")

  local shared, ignored = Card(page, 430), Card(page, 430)
  shared:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -52)
  shared:SetPoint("TOPRIGHT", page, "TOP", -8, -52)
  ignored:SetPoint("TOPLEFT", page, "TOP", 8, -52)
  ignored:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -52)
  Text(shared, "Default for all characters", 16, -14, "GameFontNormalLarge")
  Text(shared, "Keep this much gold", 16, -40)
  manager:CreateDivider(shared,-122)
  local characterRules=Text(shared, "", 16, -130, "GameFontNormal")
  Text(ignored, "Ignored characters", 16, -14, "GameFontNormalLarge")
  Text(ignored, "Checked characters will not move gold.", 16, -40, "GameFontHighlight")

  local function Setting(key, value, scope)
    gold:SetSetting(key, value, scope)
    page:Refresh()
  end
  local excluded = manager:CreateCheck(shared, "Disable for this character", 12, -150, function(value) Setting("excluded", value, "character") end)
  local override = manager:CreateCheck(shared, "Use a different target", 12, -184, function(value)
    local account = gold:GetSettings()
    Setting("target", value and account.target or nil, "character")
  end)
  local characterHint = Text(shared, "", 16, -286, "GameFontHighlightSmall")
  characterHint:ClearAllPoints()
  characterHint:SetPoint("BOTTOMLEFT", shared, "BOTTOMLEFT", 16, 16)
  characterHint:SetPoint("BOTTOMRIGHT", shared, "BOTTOMRIGHT", -16, 16)

  local function TargetEditor(parentCard, y, scope, width)
    local editor = CreateFrame("Frame", nil, parentCard)
    editor.scope = scope
    editor:SetPoint("TOPLEFT", 16, y); editor:SetPoint("TOPRIGHT", -16, y); editor:SetHeight(74)
    local edit = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
    edit:SetSize(width, 30); edit:SetPoint("TOPLEFT", 4, 0)
    edit:SetAutoFocus(false); edit:SetNumeric(true); edit:SetMaxLetters(9)
    edit:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    local message = Text(editor, "", 0, -40, "GameFontHighlightSmall")
    message:SetPoint("TOPRIGHT", editor, "TOPRIGHT", 0, -40)
    local messageKey = "gold.ui.targetFeedback." .. scope
    local function ClearMessage()
      core:CancelDeferred(messageKey); message:SetText("")
    end
    editor:HookScript("OnHide", ClearMessage)
    local save
    local function SavedValue()
      local account, current = gold:GetSettings()
      return scope == "character" and (current.target or account.target) or account.target
    end
    function editor:Reset()
      self.dirty = false; self.syncing = true
      edit:SetText(tostring(SavedValue()))
      self.syncing = false; ClearMessage()
      if save then save:Disable() end
    end
    local function Commit()
      if not editor.dirty then return end
      if not edit:GetText():match("^%d+$") or not gold:SetSetting("target", edit:GetText(), scope) then
        message:SetText("|cffff6060Enter a whole amount from 0 to 999,999,999.|r")
        return
      end
      editor:Reset(); edit:ClearFocus()
      message:SetText("|cff80ff80Target saved.|r")
      core:Defer(messageKey, 2, function() message:SetText("") end, "inventoryAutomation")
      page:Refresh()
    end
    save = manager:CreateButton(editor, "Save", 0, 0, 74, Commit)
    save:ClearAllPoints(); save:SetPoint("LEFT",edit,"RIGHT",10,0)
    save:Disable()
    edit:SetScript("OnTextChanged", function()
      if editor.syncing then return end
      editor.dirty = edit:GetText() ~= tostring(SavedValue())
      save:SetEnabled(editor.dirty); ClearMessage()
      page:Refresh()
    end)
    edit:SetScript("OnEnterPressed", Commit)
    edit:SetScript("OnEscapePressed", function() editor:Reset(); edit:ClearFocus(); page:Refresh() end)
    function editor:Sync()
      if not self.dirty and not edit:HasFocus() and edit:GetText() ~= tostring(SavedValue()) then
        self.syncing = true; edit:SetText(tostring(SavedValue())); self.syncing = false
      end
    end
    return editor
  end
  local defaultTarget = TargetEditor(shared, -64, "account", 88)
  local characterTarget = TargetEditor(shared, -220, "character", 88)

  local scroll = CreateFrame("Frame", nil, ignored, "WowScrollBoxList")
  scroll:SetPoint("TOPLEFT", 12, -66); scroll:SetPoint("BOTTOMRIGHT", -28, 42)
  local bar = CreateFrame("EventFrame", nil, ignored, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 5, 0); bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 5, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(42)
  view:SetElementInitializer("Button", function(row, data)
    if not row.goldInitialized then
      row.goldInitialized=true
      row:RegisterForClicks("LeftButtonUp")
      row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      row.check=manager:CreateCheck(row, "", 0, -4, function(value) gold:SetCharacterExcluded(row.guid,value) end)
      row.name=Text(row, "", 34, -5)
      row.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -150, -5)
      row.name:SetWordWrap(false)
      row.realm=row:CreateFontString(nil,"ARTWORK","GameFontDisableSmall")
      row.realm:SetPoint("TOPRIGHT",row,"TOPRIGHT",-4,-7); row.realm:SetWidth(134); row.realm:SetJustifyH("RIGHT")
      row.cap=row:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall")
      row.cap:SetPoint("TOPLEFT",row,"TOPLEFT",34,-23); row.cap:SetPoint("TOPRIGHT",row,"TOPRIGHT",-4,-23); row.cap:SetJustifyH("LEFT")
      row.realm:SetWordWrap(false)
      row.currentDivider=manager:CreateDivider(row,-40)
      row:SetScript("OnClick", function() gold:SetCharacterExcluded(row.guid,not row.check:GetChecked()) end)
    end
    row.guid=data.guid
    row.currentDivider:SetShown(data.current==true)
    row.check:SetChecked(data.excluded)
    row.name:SetTextColor(ClassColor(data.class))
    row.name:SetText(data.name)
    row.realm:SetText(data.realm)
    row.cap:SetText(data.excluded and "|cffffcc00Disabled|r" or "Target: " .. Group(data.target) .. " g")
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(scroll, bar, view)
  if ScrollUtil.AddManagedScrollBarVisibilityBehavior then ScrollUtil.AddManagedScrollBarVisibilityBehavior(scroll,bar) end
  local rosterHint=Text(ignored, "Characters appear here after logging in with this addon.", 16, -286, "GameFontDisableSmall")
  rosterHint:ClearAllPoints()
  rosterHint:SetPoint("BOTTOMLEFT", ignored, "BOTTOMLEFT", 16, 16)
  rosterHint:SetPoint("BOTTOMRIGHT", ignored, "BOTTOMRIGHT", -16, 16)

  local carriedCard, bankCard = Card(page, 70), Card(page, 70)
  carriedCard:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
  carriedCard:SetPoint("BOTTOMRIGHT", page, "BOTTOM", -8, 0)
  bankCard:SetPoint("BOTTOMLEFT", page, "BOTTOM", 8, 0)
  bankCard:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
  local function BalanceRow(card,label)
    local amount=card:CreateFontString(nil,"ARTWORK","GameFontNormalLarge")
    amount:SetPoint("RIGHT",card,"RIGHT",-16,0); amount:SetJustifyH("RIGHT")
    local name=card:CreateFontString(nil,"ARTWORK","GameFontHighlight")
    name:SetPoint("LEFT",card,"LEFT",16,0); name:SetPoint("RIGHT",amount,"LEFT",-12,0)
    name:SetJustifyH("LEFT"); name:SetWordWrap(false); name:SetText(label)
    return amount
  end
  local carried=BalanceRow(carriedCard,"On this character")
  local bank=BalanceRow(bankCard,"Warband bank")
  local lastRosterVersion
  function page:Refresh()
    local account, current = gold:GetSettings()
    local _,class=Read(UnitClass,"player")
    local r,g,b=ClassColor(class)
    characterRules:SetText(("|cff%02x%02x%02x%s|r Rules"):format(
      math.floor(r*255+0.5),math.floor(g*255+0.5),math.floor(b*255+0.5),Read(UnitName,"player") or "Character"))
    excluded:SetChecked(current.excluded); override:SetChecked(current.target ~= nil)
    defaultTarget:Sync()
    characterTarget:SetShown(current.target ~= nil)
    if current.target ~= nil then characterTarget:Sync()
    elseif characterTarget.dirty then characterTarget:Reset() end
    local target = current.target or account.target
    characterHint:SetText(current.excluded and "|cffffcc00Disabled|r" or
      (current.target ~= nil and "Character target: " or "Using the default: ") .. Group(target) .. " g")
    carried:SetText(Money(Read(GetMoney)))
    local bankType = Enum and Enum.BankType and Enum.BankType.Account
    bank:SetText(Money(bankType and Read(C_Bank and C_Bank.FetchDepositedMoney, bankType)))
    local version=gold:GetCharacterVersion()
    if lastRosterVersion~=version then
      scroll:SetDataProvider(CreateDataProvider(gold:GetCharacters()),true)
      lastRosterVersion=gold:GetCharacterVersion()
    end
  end
  page:SetScript("OnShow", function(self)
    for _, event in ipairs({"PLAYER_MONEY", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED"}) do self:RegisterEvent(event) end
  end)
  page:SetScript("OnHide", function(self)
    self:UnregisterAllEvents()
    defaultTarget:Reset(); characterTarget:Reset()
  end)
  page:SetScript("OnEvent", function() manager:RefreshSelected() end)
  return page
end
manager:RegisterPage("gold", 40, CreatePage, "Gold")

local settingsRegistered = false
function gold:RegisterSettings()
  if settingsRegistered then return true end
  local settings = core.SettingsAPI or _G.Settings
  local helpers = core.SettingsHelpers
  if not settings or not helpers or not helpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox", "RegisterAddOnCategory") then return false end
  local parent = manager:GetSettingsCategory()
  if not parent then return false end
  local category = settings.RegisterVerticalLayoutSubcategory(parent, "Gold")
  helpers:AddHeader(category, "Gold Balancing")
  local enabled=helpers:AddCheckbox(category, "WHATEVROCD_GOLD_ENABLED", "Enable Automatic Gold Balancing", false,
    function() return gold:GetSettings().enabled end,
    function(value) gold:SetSetting("enabled", value) end,
    "Automatically balances gold with your saved target when an available Warband bank opens. New characters start disabled.")
  local withdraw=helpers:AddCheckbox(category, "WHATEVROCD_GOLD_WITHDRAW", "Top Up From The Bank When Below Target", true,
    function() return gold:GetSettings().withdraw end,
    function(value) gold:SetSetting("withdraw", value) end,
    "When off, only excess gold is deposited.")
  if withdraw and enabled then withdraw:SetParentInitializer(enabled,function() return gold:GetSettings().enabled==true end) end
  settings.RegisterAddOnCategory(category)
  settingsRegistered = true
  return true
end
-- END FEATURE: WhatevrGold_ui.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAuctionMail_ui.lua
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
      -- Refresh quantities and icons while retaining the existing sorted row order.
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
-- END FEATURE: WhatevrAuctionMail_ui.lua
  end
  InitializeFeature(...)
end
