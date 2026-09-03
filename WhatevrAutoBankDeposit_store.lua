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

local function withOwnershipTransaction(callback)
  return core.ItemOwnership:WithTransaction(callback)
end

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
  local itemID = core.ItemOwnership:ParseItemID(value)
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
  local itemID = core.ItemOwnership:ParseItemID(value)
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
  local itemID = core.ItemOwnership:ParseItemID(value)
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
  itemID = core.ItemOwnership:ParseItemID(itemID)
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

function bankDeposit:ImportItems(text, destination)
  if not VALID_DESTINATIONS[destination] then
    return { added=0, duplicate=0, conflict=0, invalid=1, changed={} }
  end
  local itemSet = self:GetItemSet(destination)
  local otherSet = self:GetOtherItemSet(destination)
  local parsed = {}
  local invalid = 0

  for line in tostring(text or ""):gmatch("[^\r\n]+") do
    local itemID = core.ItemOwnership:ParseItemID(line)
    if itemID then
      parsed[itemID] = true
    elseif line:match("%S") then
      invalid = invalid + 1
    end
  end

  local added, duplicate, conflict = 0, 0, 0
  local changed = {}
  withOwnershipTransaction(function()
    for itemID in pairs(parsed) do
      local allowed = core.ItemOwnership:CanClaim(itemID, core.ItemOwnership.Owner.BANK)
      if not allowed then
        conflict = conflict + 1
      elseif itemSet[itemID] then
        duplicate = duplicate + 1
      else
        added = added + 1
        changed[#changed + 1] = itemID
      end
      if allowed then
        core.ItemOwnership:Claim(itemID, core.ItemOwnership.Owner.BANK, function()
          otherSet[itemID] = nil
          itemSet[itemID] = true
          updateManagedItem(itemID)
        end)
      end
    end
  end)

  return {
    added = added,
    duplicate = duplicate,
    conflict = conflict,
    invalid = invalid,
    changed = changed,
  }
end
