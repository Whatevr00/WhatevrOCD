-- Feature bundle. Sections keep independent local scopes and original load order.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoBankDeposit_store.lua
local _, core = ...
core:RegisterDatabaseRootKey("account", "bankDeposits")
core:RegisterDatabaseRootKey("character", "bankDeposits")

local bankDeposit = core.AutoBankDeposit or {}
core.AutoBankDeposit = bankDeposit

local accountDB
local characterDB
local managedItems = {}
local restockingItems = {}
local restockingCacheSynced = false
local VALID_DESTINATIONS = { personal=true, warband=true }

local function updateManagedItem(itemID)
  managedItems[itemID] = accountDB and accountDB.warbandItems[itemID] == true
    or characterDB and characterDB.personalItems[itemID] == true
    or restockingItems[itemID] == true
    or nil
end

local function newAccountDB()
  return {
    personalEnabled = true,
    warbandEnabled = true,
    warbandItems = {},
  }
end

local function newCharacterDB()
  return {
    personalItems = {},
  }
end

local function validateItemSet(itemSet)
  if type(itemSet) ~= "table" then
    return {}
  end

  for itemID, selected in pairs(itemSet) do
    if type(itemID) ~= "number" or itemID < 1 or itemID % 1 ~= 0 or selected ~= true then
      itemSet[itemID] = nil
    end
  end
  return itemSet
end

function bankDeposit:InitializeStore()
  if accountDB and characterDB then
    return
  end

  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDCharDB = WhatevrOCDCharDB or {}

  if type(WhatevrOCDDB.bankDeposits) ~= "table" then
    WhatevrOCDDB.bankDeposits = newAccountDB()
  end
  if type(WhatevrOCDCharDB.bankDeposits) ~= "table" then
    WhatevrOCDCharDB.bankDeposits = newCharacterDB()
  end

  accountDB = WhatevrOCDDB.bankDeposits
  characterDB = WhatevrOCDCharDB.bankDeposits

  if type(accountDB.personalEnabled) ~= "boolean" then
    accountDB.personalEnabled = true
  end
  if type(accountDB.warbandEnabled) ~= "boolean" then
    accountDB.warbandEnabled = true
  end
  accountDB.warbandItems = validateItemSet(accountDB.warbandItems)
  characterDB.personalItems = validateItemSet(characterDB.personalItems)
  core:PruneDatabaseTable(accountDB, {
    personalEnabled=true,
    warbandEnabled=true,
    warbandItems=true,
  })
  core:PruneDatabaseTable(characterDB, { personalItems=true })

  for itemID in pairs(accountDB.warbandItems) do
    characterDB.personalItems[itemID] = nil
  end
  wipe(managedItems)
  for itemID in pairs(accountDB.warbandItems) do managedItems[itemID] = true end
  for itemID in pairs(characterDB.personalItems) do managedItems[itemID] = true end
end

function bankDeposit:GetItemSet(destination)
  self:InitializeStore()
  if not VALID_DESTINATIONS[destination] then return nil end
  if destination == "personal" then
    return characterDB.personalItems
  end
  return accountDB.warbandItems
end

function bankDeposit:GetOtherItemSet(destination)
  if not VALID_DESTINATIONS[destination] then return nil end
  return self:GetItemSet(destination == "personal" and "warband" or "personal")
end

function bankDeposit:IsDestinationEnabled(destination)
  self:InitializeStore()
  if not VALID_DESTINATIONS[destination] then return false end
  if destination == "personal" then
    return accountDB.personalEnabled
  end
  return accountDB.warbandEnabled
end

function bankDeposit:IsItemManaged(value)
  local itemID = core:ParseItemID(value)
  if not itemID then return false end
  self:InitializeStore()
  if not restockingCacheSynced then
    restockingCacheSynced = true
    local restocking = core.Restocking
    if restocking and restocking.InitializeStore then restocking:InitializeStore() end
  end
  return managedItems[itemID] == true
end

function bankDeposit:SetRestockingManaged(value, managed)
  local itemID = core:ParseItemID(value)
  if not itemID then return end
  self:InitializeStore()
  restockingItems[itemID] = managed == true or nil
  updateManagedItem(itemID)
end

function bankDeposit:SetDestinationEnabled(destination, enabled)
  self:InitializeStore()
  if not VALID_DESTINATIONS[destination] then return false end
  if destination == "personal" then
    accountDB.personalEnabled = enabled == true
  else
    accountDB.warbandEnabled = enabled == true
  end
  return true
end

function bankDeposit:AddItem(value, destination)
  local itemID = core:ParseItemID(value)
  if not itemID or not VALID_DESTINATIONS[destination] then
    return nil
  end

  local itemSet = self:GetItemSet(destination)
  local otherSet = self:GetOtherItemSet(destination)
  local claimed, status, wasPresent, wasMoved = core.ItemOwnership:Claim(itemID, core.ItemOwnership.Owner.BANK, function()
    local present = itemSet[itemID] == true
    local moved = otherSet[itemID] == true
    otherSet[itemID] = nil
    itemSet[itemID] = true
    updateManagedItem(itemID)
    return present, moved
  end)
  if not claimed then return itemID, false, false, status end
  return itemID, wasPresent, wasMoved
end

function bankDeposit:RemoveItem(itemID, destination)
  itemID = core:ParseItemID(itemID)
  if not itemID or not VALID_DESTINATIONS[destination] then
    return false
  end
  local itemSet = self:GetItemSet(destination)
  local removed = itemSet[itemID] == true
  itemSet[itemID] = nil
  updateManagedItem(itemID)
  if removed then core.ItemOwnership:Release(itemID, core.ItemOwnership.Owner.BANK) end
  return removed
end

function bankDeposit:ExportItems(destination)
  if not VALID_DESTINATIONS[destination] then return "" end
  local itemIDs = {}
  for itemID in pairs(self:GetItemSet(destination)) do
    itemIDs[#itemIDs + 1] = itemID
  end
  table.sort(itemIDs)
  return table.concat(itemIDs, "\n")
end
-- END FEATURE: WhatevrAutoBankDeposit_store.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoBankDeposit_ui.lua
local _, core = ...
local bankDeposit = core.AutoBankDeposit
local manager = core.InventoryManager
if not bankDeposit or not manager then return end

local function FailureText(reason)
  return reason == "restocking"
    and "|cffff6060Item is managed on the Restocking tab.|r"
    or "|cffff6060Enter a valid item ID or item link.|r"
end

local function CreatePage(parent)
  local page = CreateFrame("Frame", nil, parent)
  page.lists = {}
  local function Create(destination, title, note)
    return manager:CreateItemList(page, {
      title=title, note=note,
      emptyText=destination == "personal" and "No character-only deposits" or "No Warband deposits",
      emptyHint="Add an item above or drag one into this list.",
      placeholder="Item ID or item link", dragHint="",
      quietRemove=true, removeText="Remove", feedbackDuration=2,
      removeTooltipTitle="Remove deposit assignment",
      removeTooltipText="Removes the deposit assignment. Keeps the item.",
      setEnabled=function(value) bankDeposit:SetDestinationEnabled(destination,value) end,
      getItems=function() return bankDeposit:GetItemSet(destination) end,
      add=function(value)
        local itemID, duplicate, _, reason = bankDeposit:AddItem(value, destination)
        return itemID ~= nil and reason == nil, duplicate, reason, itemID
      end,
      remove=function(itemID) return bankDeposit:RemoveItem(itemID, destination) end,
      failureText=FailureText,
      successText=function(duplicate) return duplicate and "|cffffcc00Item is already assigned.|r" or "|cff80ff80Item assigned.|r" end,
      externalRefresh=true,
    })
  end
  page.lists.warband = Create("warband", "Warband Deposits", "Shared across your Warband.")
  page.lists.warband:SetPoint("TOPLEFT", 0, 0); page.lists.warband:SetPoint("BOTTOMRIGHT", page, "BOTTOM", -14, 0)
  page.lists.personal = Create("personal", function() return manager:GetCharacterListTitle("Deposits") end, "Saved for this character only.")
  page.lists.personal:ClearAllPoints(); page.lists.personal:SetPoint("TOPLEFT", page, "TOP", 14, 0)
  page.lists.personal:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
  function page:Refresh()
    self.lists.warband:Refresh()
    self.lists.personal:Refresh()
  end
  function page:ContainsItem(itemID)
    return bankDeposit:GetItemSet("warband")[itemID] == true or bankDeposit:GetItemSet("personal")[itemID] == true
  end
  return page
end

manager:RegisterPage("deposits", 20, CreatePage)

function bankDeposit:ShowExport(destination)
  if not manager:IsEnabled() then return end
  manager:ShowExport({
    title=destination == "personal" and "Export Personal Deposits" or "Export Warband Deposits",
    instructions="One item ID per line. Press Ctrl+C to copy the selected list.",
    text=self:ExportItems(destination),
  })
end

-- Deposit settings live with their list UI.
do
  local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
  local SettingsPanel = core.SettingsPanel or SettingsPanel

  local settingsRegistered = false

  function bankDeposit:RegisterSettings()
    if settingsRegistered then return true end
    if not core.SettingsHelpers:CanRegister(
        "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox",
        "CreateElementInitializer", "RegisterAddOnCategory"
      )
      or not SettingsPanel
      or not SettingsPanel.GetLayout then
      return false
    end

    local parentCategory = core.InventoryManager and core.InventoryManager:GetSettingsCategory()
    if not parentCategory then return false end

    local category = Settings.RegisterVerticalLayoutSubcategory(parentCategory, "Deposits")
    core.SettingsHelpers:AddHeader(category, "General")
    core.SettingsHelpers:AddCheckbox(
      category, "WHATEVROCD_BANK_DEPOSITS_PERSONAL_ENABLED", "Auto-deposit Personal Bank Items", true,
      function() return bankDeposit:IsDestinationEnabled("personal") end,
      function(value) bankDeposit:SetDestinationEnabled("personal", value) end,
      "Automatically deposits configured personal-bank items when the bank opens."
    )

    core.SettingsHelpers:AddCheckbox(
      category, "WHATEVROCD_BANK_DEPOSITS_WARBAND_ENABLED", "Auto-deposit Warband Bank Items", true,
      function() return bankDeposit:IsDestinationEnabled("warband") end,
      function(value) bankDeposit:SetDestinationEnabled("warband", value) end,
      "Automatically deposits configured warband-bank items when the bank opens."
    )

    core.SettingsHelpers:AddHeader(category, "Manage Lists")
    core.SettingsHelpers:AddButtonRow(category, {
      leftText = "Export Warband List",
      leftCallback = function() bankDeposit:ShowExport("warband") end,
      rightText = "Export Personal List",
      rightCallback = function() bankDeposit:ShowExport("personal") end,
    })
    Settings.RegisterAddOnCategory(category)
    settingsRegistered = true
    return true
  end
end
-- END FEATURE: WhatevrAutoBankDeposit_ui.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoBankDeposit.lua
local _, core = ...
local bankDeposit = core.AutoBankDeposit
local coordinator = core.BankCoordinator
if not bankDeposit or not coordinator then return end

local runtimeEnabled = false
local DEFER_KEY = "autoBankDeposit.continuation"

local safeCall = assert(core.SafeCall, "WhatevrOCD safe call helper must load first")
local safeField = assert(core.SafeField, "WhatevrOCD safe field helper must load first")

local function scheduleContinuation(serial, callback)
  core:Defer(DEFER_KEY, 0, function()
    if not coordinator:IsCycleActive(serial) then return end
    local succeeded, message = xpcall(callback, function(errorMessage)
      return ("WhatevrOCD auto-bank continuation failed: %s"):format(tostring(errorMessage))
    end)
    if succeeded then return end
    local errorHandler = geterrorhandler and geterrorhandler()
    if type(errorHandler) == "function" then errorHandler(message) end
    coordinator:CancelCycle()
  end, "inventoryAutomation")
end

local function sourceBags()
  local bags = {}
  for bag = 0, (NUM_BAG_SLOTS or 4) do bags[#bags + 1] = bag end
  local reagentBag = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  if reagentBag and reagentBag > (NUM_BAG_SLOTS or 4) then bags[#bags + 1] = reagentBag end
  return bags
end

local carriedBags = sourceBags()

local function canUseBank(bankType)
  if not C_Bank or bankType == nil then return false end
  local okView, canView = safeCall(C_Bank.CanViewBank, bankType)
  local okUse, canUse = safeCall(C_Bank.CanUseBank, bankType)
  local okReason, reason = safeCall(C_Bank.FetchBankLockedReason, bankType)
  return okView and canView == true and okUse and canUse == true and okReason and reason == nil
end

local function locationFor(bag, slot)
  if not ItemLocation or not ItemLocation.CreateFromBagAndSlot then return nil end
  local created, location = safeCall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
  if not created or not location then return nil end
  local readValidator, validator = safeField(location, "IsValid")
  if not readValidator then return nil end
  if type(validator) ~= "function" then return location end
  local checked, valid = safeCall(validator, location)
  return checked and valid == true and location or nil
end

local function allowedInBank(bankType, location)
  if not location or not C_Bank or type(C_Bank.IsItemAllowedInBankType) ~= "function" then return false end
  local succeeded, allowed = safeCall(C_Bank.IsItemAllowedInBankType, bankType, location)
  return succeeded and allowed == true
end

local function refundable(location)
  if not location or not C_Item or type(C_Item.CanBeRefunded) ~= "function" then return nil end
  local succeeded, value = safeCall(C_Item.CanBeRefunded, location)
  if not succeeded then return nil end
  return value == true
end

local function copyItemSet(source)
  local result = {}
  for itemID, included in pairs(type(source) == "table" and source or {}) do
    if included == true then result[itemID] = true end
  end
  return result
end

local function collectQueues(tasks)
  for _, task in ipairs(tasks) do task.queue = {} end
  for _, bag in ipairs(carriedBags) do
    local readCount, slotCount = safeCall(C_Container and C_Container.GetContainerNumSlots, bag)
    if readCount and type(slotCount) == "number" and slotCount >= 0 then
      for slot = 1, math.floor(slotCount) do
        local readInfo, info = safeCall(C_Container.GetContainerItemInfo, bag, slot)
        local readItem, itemID = false, nil
        if readInfo and info then readItem, itemID = safeField(info, "itemID") end
        itemID = readItem and itemID or nil
        if type(itemID) == "number" then
          for _, task in ipairs(tasks) do
            if task.itemSet[itemID] then
              task.queue[#task.queue + 1] = { bag = bag, slot = slot, itemID = itemID }
              break
            end
          end
        end
      end
    end
  end
end

local function report(stats)
  local deposited = stats.personal + stats.warband
  local skipped = stats.unavailable + stats.ineligible + stats.refundable + stats.failed
  if deposited == 0 and skipped == 0 then return end
  local parts = {
    ("deposited %d stack%s (%d personal, %d warband)"):format(
      deposited, deposited == 1 and "" or "s", stats.personal, stats.warband
    ),
  }
  if skipped > 0 then
    local reasons = {}
    if stats.refundable > 0 then reasons[#reasons + 1] = stats.refundable .. " refundable" end
    if stats.ineligible > 0 then reasons[#reasons + 1] = stats.ineligible .. " ineligible" end
    if stats.unavailable > 0 then reasons[#reasons + 1] = stats.unavailable .. " unavailable" end
    if stats.failed > 0 then reasons[#reasons + 1] = stats.failed .. " failed" end
    parts[#parts + 1] = ("skipped %d (%s)"):format(skipped, table.concat(reasons, ", "))
  end
  core:Print("Bank deposits " .. table.concat(parts, "; ") .. ".")
end

local function buildDepositAction(task, entry, stats)
  -- The manager can change ownership or destinations while a transfer waits.
  if not bankDeposit:IsDestinationEnabled(task.destination)
    or not bankDeposit:GetItemSet(task.destination)[entry.itemID] then return end
  local readInfo, info = safeCall(C_Container and C_Container.GetContainerItemInfo, entry.bag, entry.slot)
  if not readInfo then stats.failed = stats.failed + 1; return end
  if not info then return end
  local readItem, itemID = safeField(info, "itemID")
  local readCount, stackCount = safeField(info, "stackCount")
  if not readItem or not readCount then stats.failed = stats.failed + 1; return end
  if itemID ~= entry.itemID then return end
  stackCount = tonumber(stackCount)
  if not stackCount or stackCount < 1 then stats.failed = stats.failed + 1; return end
  local location = locationFor(entry.bag, entry.slot)
  if not allowedInBank(task.bankType, location) then
    stats.ineligible = stats.ineligible + 1
    return
  end
  if task.destination == "warband" then
    local value = refundable(location)
    if value == true then stats.refundable = stats.refundable + 1; return
    elseif value == nil then stats.failed = stats.failed + 1; return end
  end
  return {
    sourceBag = entry.bag, sourceSlot = entry.slot, itemID = entry.itemID,
    amount = stackCount, bankType = task.bankType,
  }
end

local function runDepositPhase(serial, done)
  if not runtimeEnabled then done() return end
  local tasks = {}
  local personalType = Enum and Enum.BankType and Enum.BankType.Character
  local accountType = Enum and Enum.BankType and Enum.BankType.Account
  local personalSet = copyItemSet(bankDeposit:GetItemSet("personal"))
  local warbandSet = copyItemSet(bankDeposit:GetItemSet("warband"))
  if bankDeposit:IsDestinationEnabled("personal") and next(personalSet) then
    tasks[#tasks + 1] = {
      destination = "personal", bankType = personalType, itemSet = personalSet,
    }
  end
  if bankDeposit:IsDestinationEnabled("warband") and next(warbandSet) then
    tasks[#tasks + 1] = {
      destination = "warband", bankType = accountType, itemSet = warbandSet,
    }
  end
  if #tasks == 0 then done() return end
  collectQueues(tasks)

  local stats = { personal = 0, warband = 0, unavailable = 0, ineligible = 0, refundable = 0, failed = 0 }
  local taskIndex, queueIndex = 1, 1
  local process

  local function finish()
    report(stats)
    done()
  end

  process = function()
    -- Skip entries iteratively; a bag full of ineligible items must not grow
    -- the Lua call stack. Confirmed transfers resume through the owned queue.
    while coordinator:IsCycleActive(serial) do
      if not runtimeEnabled then done(); return end
      local task = tasks[taskIndex]
      if not task then finish(); return end
      if queueIndex == 1 and not canUseBank(task.bankType) then
        stats.unavailable = stats.unavailable + #task.queue
        taskIndex = taskIndex + 1
      else
        local entry = task.queue[queueIndex]
        if not entry then
          taskIndex, queueIndex = taskIndex + 1, 1
        else
          queueIndex = queueIndex + 1
          local action = buildDepositAction(task, entry, stats)
          if action then
            coordinator:ExecuteTransfer(action, function(succeeded)
              if not coordinator:IsCycleActive(serial) then return end
              if succeeded then stats[task.destination] = stats[task.destination] + 1
              else stats.failed = stats.failed + 1 end
              scheduleContinuation(serial, process)
            end, serial)
            return
          end
        end
      end
    end
  end
  process()
end

coordinator:RegisterPhase("autoBankDeposits", 10, runDepositPhase)

function bankDeposit:EnableIntegration()
  bankDeposit:InitializeStore()
  runtimeEnabled = true
  coordinator:SetPhaseEnabled("autoBankDeposits", true)
end

function bankDeposit:DisableIntegration()
  runtimeEnabled = false
  coordinator:SetPhaseEnabled("autoBankDeposits", false)
end
-- END FEATURE: WhatevrAutoBankDeposit.lua
  end
  InitializeFeature(...)
end
