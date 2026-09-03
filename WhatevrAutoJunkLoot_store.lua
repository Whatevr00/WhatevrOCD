local _, core = ...
core:RegisterDatabaseRootKey("account", "junkSeller")
core:RegisterDatabaseRootKey("character", "junkSeller")

local junk = core.AutoJunkLoot or {}
core.AutoJunkLoot = junk

local accountDB
local characterDB
local VALID_LIST_SCOPES = { warband=true, character=true }

local function newAccountDB()
  return {
    autoSell = true,
    showSummary = true,
    includeArtifactRelics = true,
    includeGreyItems = true,
    protectEquipmentSets = true,
    protectUnboundEquipment = true,
    showMerchantButton = true,
    itemLevelEnabled = false,
    itemLevelThreshold = 10,
    itemLevelMaxQuality = Enum and Enum.ItemQuality and Enum.ItemQuality.Uncommon or 2,
    warbandJunk = {},
  }
end

local function newCharacterDB()
  return { characterJunk = {} }
end

local function validateItemSet(value)
  if type(value) ~= "table" then return {} end
  for itemID, selected in pairs(value) do
    if type(itemID) ~= "number" or itemID < 1 or itemID % 1 ~= 0 or selected ~= true then
      value[itemID] = nil
    end
  end
  return value
end

function junk:InitializeStore()
  if accountDB and characterDB then return end

  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDCharDB = WhatevrOCDCharDB or {}

  if type(WhatevrOCDDB.junkSeller) ~= "table" then
    WhatevrOCDDB.junkSeller = newAccountDB()
  end
  if type(WhatevrOCDCharDB.junkSeller) ~= "table" then
    WhatevrOCDCharDB.junkSeller = newCharacterDB()
  end
  accountDB = WhatevrOCDDB.junkSeller
  characterDB = WhatevrOCDCharDB.junkSeller

  local defaults = newAccountDB()
  for key, defaultValue in pairs(defaults) do
    if type(defaultValue) == "boolean" and type(accountDB[key]) ~= "boolean" then
      accountDB[key] = defaultValue
    end
  end
  accountDB.itemLevelThreshold = math.max(1, math.floor(tonumber(accountDB.itemLevelThreshold) or defaults.itemLevelThreshold))
  local maxQuality = tonumber(accountDB.itemLevelMaxQuality)
  if not maxQuality or maxQuality < 0 or maxQuality > 5 then maxQuality = defaults.itemLevelMaxQuality end
  accountDB.itemLevelMaxQuality = math.floor(maxQuality)
  accountDB.warbandJunk = validateItemSet(accountDB.warbandJunk)
  characterDB.characterJunk = validateItemSet(characterDB.characterJunk)
  core:PruneDatabaseTable(accountDB, {
    autoSell=true,
    showSummary=true,
    includeArtifactRelics=true,
    includeGreyItems=true,
    protectEquipmentSets=true,
    protectUnboundEquipment=true,
    showMerchantButton=true,
    itemLevelEnabled=true,
    itemLevelThreshold=true,
    itemLevelMaxQuality=true,
    warbandJunk=true,
  })
  core:PruneDatabaseTable(characterDB, { characterJunk=true })

  for itemID in pairs(accountDB.warbandJunk) do
    characterDB.characterJunk[itemID] = nil
  end
end

function junk:GetDB()
  self:InitializeStore()
  return accountDB, characterDB
end

function junk:GetList(scope)
  self:InitializeStore()
  if not VALID_LIST_SCOPES[scope] then return nil end
  if scope == "character" then return characterDB.characterJunk end
  return accountDB.warbandJunk
end

function junk:IsManualJunk(itemID)
  self:InitializeStore()
  return accountDB.warbandJunk[itemID] == true or characterDB.characterJunk[itemID] == true
end

function junk:AddItem(value, scope)
  local itemID = core.ItemOwnership:ParseItemID(value)
  if not itemID or not VALID_LIST_SCOPES[scope] then return nil, false, {}, "invalid" end

  local destination = self:GetList(scope)
  local claimed, status, wasPresent, changedScopes = core.ItemOwnership:Claim(itemID, core.ItemOwnership.Owner.JUNK, function()
    local present = destination[itemID] == true
    local scopes = { [scope] = true }
    destination[itemID] = true
    local otherScope = scope == "character" and "warband" or "character"
    local other = self:GetList(otherScope)
    if other[itemID] then scopes[otherScope] = true end
    other[itemID] = nil
    return present, scopes
  end)
  if not claimed then return itemID, false, {}, status end
  return itemID, wasPresent, changedScopes
end

function junk:RemoveItemFromAllLists(value)
  local itemID = core.ItemOwnership:ParseItemID(value)
  if not itemID then return nil end
  self:InitializeStore()

  local changedScopes = {}
  if accountDB.warbandJunk[itemID] then changedScopes.warband = true end
  if characterDB.characterJunk[itemID] then changedScopes.character = true end
  accountDB.warbandJunk[itemID] = nil
  characterDB.characterJunk[itemID] = nil

  return changedScopes
end

function junk:RemoveItem(value, scope)
  local itemID = core.ItemOwnership:ParseItemID(value)
  if not itemID or not VALID_LIST_SCOPES[scope] then return false end
  local list = self:GetList(scope)
  local removed = list[itemID] == true
  list[itemID] = nil
  if removed then core.ItemOwnership:Release(itemID, core.ItemOwnership.Owner.JUNK) end
  return removed
end

function junk:ExportItems(scope)
  if not VALID_LIST_SCOPES[scope] then return "" end
  local itemIDs = {}
  for itemID in pairs(self:GetList(scope)) do itemIDs[#itemIDs + 1] = itemID end
  table.sort(itemIDs)
  return table.concat(itemIDs, "\n")
end

function junk:ImportItems(text, scope)
  if not VALID_LIST_SCOPES[scope] then
    return { added=0, duplicate=0, conflict=0, invalid=1, changedItems={}, changedScopes={} }
  end
  local parsed, invalid = {}, 0
  for line in tostring(text or ""):gmatch("[^\r\n]+") do
    local itemID = core.ItemOwnership:ParseItemID(line)
    if itemID then
      parsed[itemID] = true
    elseif line:match("%S") then
      invalid = invalid + 1
    end
  end

  local added, duplicate, conflict = 0, 0, 0
  local changedItems, changedScopes = {}, {}
  core.ItemOwnership:WithTransaction(function()
    for itemID in pairs(parsed) do
      local _, wasPresent, scopes, reason = self:AddItem(itemID, scope)
      if reason == "bank-managed" then
        conflict = conflict + 1
      else
        if wasPresent then duplicate = duplicate + 1 else added = added + 1 end
        changedItems[#changedItems + 1] = itemID
        for changedScope in pairs(scopes) do changedScopes[changedScope] = true end
      end
    end
  end)
  return {
    added = added,
    duplicate = duplicate,
    conflict = conflict,
    invalid = invalid,
    changedItems = changedItems,
    changedScopes = changedScopes,
  }
end

function junk:GetSetting(key)
  self:InitializeStore()
  return accountDB[key]
end

function junk:SetSetting(key, value)
  self:InitializeStore()
  accountDB[key] = value
end
