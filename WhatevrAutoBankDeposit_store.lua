local _, core = ...

local bankDeposit = core.AutoBankDeposit or {}
core.AutoBankDeposit = bankDeposit

local accountDB
local characterDB
local managedItems = {}
local restockingItems = {}
local restockingCacheSynced = false

local function removeJunkAssignments(itemID)
  local junk = core.AutoJunkLoot
  if junk and junk.RemoveItemFromAllLists then junk:RemoveItemFromAllLists(itemID) end
end

local function beginJunkOwnershipUpdate()
  local junk = core.AutoJunkLoot
  if junk and junk.BeginOwnershipUpdate then junk:BeginOwnershipUpdate() end
end

local function endJunkOwnershipUpdate()
  local junk = core.AutoJunkLoot
  if junk and junk.EndOwnershipUpdate then junk:EndOwnershipUpdate() end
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
  beginJunkOwnershipUpdate()
  for itemID in pairs(accountDB.warbandItems) do removeJunkAssignments(itemID) end
  for itemID in pairs(characterDB.personalItems) do removeJunkAssignments(itemID) end
  endJunkOwnershipUpdate()
end

function bankDeposit:GetItemID(value)
  if type(value) == "number" then
    value = math.floor(value)
    return value > 0 and value or nil
  end
  if type(value) ~= "string" then
    return nil
  end

  local itemID = value:match("|Hitem:(%d+):")
    or value:match("item:(%d+)")
    or value:match("^%s*(%d+)%s*$")
  itemID = tonumber(itemID)
  return itemID and itemID > 0 and math.floor(itemID) or nil
end

function bankDeposit:GetItemSet(destination)
  self:InitializeStore()
  if destination == "personal" then
    return characterDB.personalItems
  end
  return accountDB.warbandItems
end

function bankDeposit:GetOtherItemSet(destination)
  return self:GetItemSet(destination == "personal" and "warband" or "personal")
end

function bankDeposit:IsDestinationEnabled(destination)
  self:InitializeStore()
  if destination == "personal" then
    return accountDB.personalEnabled
  end
  return accountDB.warbandEnabled
end

function bankDeposit:IsItemManaged(value)
  local itemID = self:GetItemID(value)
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
  local itemID = self:GetItemID(value)
  if not itemID then return end
  self:InitializeStore()
  restockingItems[itemID] = managed == true or nil
  updateManagedItem(itemID)
end

function bankDeposit:SetDestinationEnabled(destination, enabled)
  self:InitializeStore()
  if destination == "personal" then
    accountDB.personalEnabled = enabled == true
  else
    accountDB.warbandEnabled = enabled == true
  end
end

function bankDeposit:AddItem(value, destination)
  local itemID = self:GetItemID(value)
  if not itemID then
    return nil
  end

  local restocking = core.Restocking
  if restocking and restocking.HasRule and restocking:HasRule(itemID) then
    return itemID, false, false, "restocking"
  end

  local itemSet = self:GetItemSet(destination)
  local otherSet = self:GetOtherItemSet(destination)
  local wasPresent = itemSet[itemID] == true
  local wasMoved = otherSet[itemID] == true
  otherSet[itemID] = nil
  itemSet[itemID] = true
  updateManagedItem(itemID)
  removeJunkAssignments(itemID)
  return itemID, wasPresent, wasMoved
end

function bankDeposit:RemoveItem(itemID, destination)
  itemID = self:GetItemID(itemID)
  if not itemID then
    return false
  end
  local itemSet = self:GetItemSet(destination)
  local removed = itemSet[itemID] == true
  itemSet[itemID] = nil
  updateManagedItem(itemID)
  return removed
end

function bankDeposit:ExportItems(destination)
  local itemIDs = {}
  for itemID in pairs(self:GetItemSet(destination)) do
    itemIDs[#itemIDs + 1] = itemID
  end
  table.sort(itemIDs)
  return table.concat(itemIDs, "\n")
end

function bankDeposit:ImportItems(text, destination)
  local itemSet = self:GetItemSet(destination)
  local otherSet = self:GetOtherItemSet(destination)
  local parsed = {}
  local invalid = 0

  for line in tostring(text or ""):gmatch("[^\r\n]+") do
    local itemID = self:GetItemID(line)
    if itemID then
      parsed[itemID] = true
    elseif line:match("%S") then
      invalid = invalid + 1
    end
  end

  local added, duplicate, conflict = 0, 0, 0
  local changed = {}
  beginJunkOwnershipUpdate()
  for itemID in pairs(parsed) do
    local restocking = core.Restocking
    local hasConflict = restocking and restocking.HasRule and restocking:HasRule(itemID)
    if hasConflict then
      conflict = conflict + 1
    elseif itemSet[itemID] then
      duplicate = duplicate + 1
    else
      added = added + 1
      changed[#changed + 1] = itemID
    end
    if not hasConflict then
      otherSet[itemID] = nil
      itemSet[itemID] = true
      updateManagedItem(itemID)
      removeJunkAssignments(itemID)
    end
  end
  endJunkOwnershipUpdate()

  return {
    added = added,
    duplicate = duplicate,
    conflict = conflict,
    invalid = invalid,
    changed = changed,
  }
end
