local _, core = ...
local restocking = core.Restocking
if not restocking then return end

local function enumBag(name, fallback)
  return Enum and Enum.BagIndex and Enum.BagIndex[name] or fallback
end

local reagentBagIndex = enumBag("ReagentBag", 5)
local carriedBags = {
  enumBag("Backpack", 0), enumBag("Bag_1", 1), enumBag("Bag_2", 2),
  enumBag("Bag_3", 3), enumBag("Bag_4", 4), reagentBagIndex,
}

local function createBankBags(prefix, count, fallbackStart)
  local bags = {}
  for index = 1, count do bags[index] = enumBag(prefix .. index, fallbackStart + index - 1) end
  return bags
end

local inventoryConstants = Constants and Constants.InventoryConstants or {}
local characterBankBags = createBankBags(
  "CharacterBankTab_", tonumber(inventoryConstants.NumCharacterBankSlots) or 6, 6
)
local accountBankBags = createBankBags(
  "AccountBankTab_", tonumber(inventoryConstants.NumAccountBankSlots) or 5, 12
)
local TryCall = assert(core.SafeCall, "WhatevrOCD safe call helper must load first")
local TryField = assert(core.SafeField, "WhatevrOCD safe field helper must load first")
local TryMethod = assert(core.SafeMethod, "WhatevrOCD safe method helper must load first")
local IsSecretValue = issecretvalue or function() return false end

local function safeCall(func, ...)
  local succeeded, first, second, third, fourth, fifth, sixth, seventh, eighth = TryCall(func, ...)
  if not succeeded then return nil end
  return first, second, third, fourth, fifth, sixth, seventh, eighth
end

local function safeBooleanCall(func, ...)
  return safeCall(func, ...) == true
end

function restocking:GetBankType(bank)
  if not Enum or not Enum.BankType then return nil end
  return bank == "personal" and Enum.BankType.Character or Enum.BankType.Account
end

function restocking:GetBankBags(bank)
  return bank == "personal" and characterBankBags or accountBankBags
end

function restocking:IsBankUsable(bank)
  local bankType = self:GetBankType(bank)
  if not C_Bank or bankType == nil then return false end
  if not safeBooleanCall(C_Bank.CanViewBank, bankType) or not safeBooleanCall(C_Bank.CanUseBank, bankType) then return false end
  if type(C_Bank.FetchBankLockedReason) ~= "function" then return false end
  local succeeded, reason = TryCall(C_Bank.FetchBankLockedReason, bankType)
  return succeeded and reason == nil
end

function restocking:BuildCounts(bags, itemSet)
  local counts = {}
  if not C_Container or not C_Container.GetContainerNumSlots or not C_Container.GetContainerItemInfo then return counts end
  for _, bag in ipairs(bags) do
    local slotCount=tonumber(safeCall(C_Container.GetContainerNumSlots,bag)) or 0
    for slot = 1, math.max(0,math.floor(slotCount)) do
      local info=safeCall(C_Container.GetContainerItemInfo,bag,slot)
      local fieldsRead,itemID,stackCount=pcall(function() return info and info.itemID,info and info.stackCount end)
      if fieldsRead and not IsSecretValue(itemID) and not IsSecretValue(stackCount)
        and type(itemID)=="number" and (not itemSet or itemSet[itemID]) then
        counts[itemID] = (counts[itemID] or 0) + (tonumber(stackCount) or 0)
      end
    end
  end
  return counts
end

function restocking:BuildInventorySnapshot(bags)
  local snapshot = { bags=bags, slots={}, counts={}, sources={} }
  if not C_Container or type(C_Container.GetContainerNumSlots) ~= "function"
    or type(C_Container.GetContainerItemInfo) ~= "function" then return snapshot end
  for _, bag in ipairs(bags) do
    local bagSlots = {}
    snapshot.slots[bag] = bagSlots
    local slotCount = safeCall(C_Container.GetContainerNumSlots, bag)
    slotCount = type(slotCount) == "number" and slotCount or 0
    for slot = 1, slotCount do
      local infoRead, info = TryCall(C_Container.GetContainerItemInfo, bag, slot)
      if not infoRead then
        bagSlots[slot] = { unreadable=true }
      elseif info then
        local fieldsRead, itemID, count, locked = pcall(function()
          return info.itemID, info.stackCount, info.isLocked
        end)
        if not fieldsRead or IsSecretValue(itemID) or IsSecretValue(count) or IsSecretValue(locked)
          or type(itemID) ~= "number" then
          bagSlots[slot] = { unreadable=true }
        else
          local source = { bag=bag, slot=slot, itemID=itemID, count=tonumber(count) or 0, locked=locked == true }
          bagSlots[slot] = source
          snapshot.counts[itemID] = (snapshot.counts[itemID] or 0) + source.count
          snapshot.sources[itemID] = snapshot.sources[itemID] or {}
          snapshot.sources[itemID][#snapshot.sources[itemID] + 1] = source
        end
      else
        bagSlots[slot] = false
      end
    end
  end
  for _, sources in pairs(snapshot.sources) do
    table.sort(sources, function(left, right)
      if left.count ~= right.count then return left.count > right.count end
      if left.bag ~= right.bag then return left.bag < right.bag end
      return left.slot < right.slot
    end)
  end
  return snapshot
end

function restocking:GetSnapshotCount(snapshot, itemID)
  return snapshot and snapshot.counts[itemID] or 0
end

function restocking:GetSnapshotSources(snapshot, itemID)
  return snapshot and snapshot.sources[itemID] or {}
end

function restocking:FindSnapshotSource(snapshot, itemID)
  if not snapshot then return end
  for _, bag in ipairs(snapshot.bags) do
    for slot, source in ipairs(snapshot.slots[bag] or {}) do
      if source and not source.unreadable and source.itemID == itemID and source.count > 0 then
        return bag, slot, source
      end
    end
  end
end

function restocking:GetCarriedBags()
  return carriedBags
end

local function maxStackSize(itemID)
  if C_Item and C_Item.GetItemMaxStackSizeByID then
    local value = safeCall(C_Item.GetItemMaxStackSizeByID, itemID)
    if type(value) == "number" and value > 0 then return value end
  end
  if C_Item and C_Item.GetItemInfo then
    local _, _, _, _, _, _, _, value = safeCall(C_Item.GetItemInfo, itemID)
    if type(value) == "number" and value > 0 then return value end
  end
  return 1
end

local function itemFamily(itemID)
  if C_Item and C_Item.GetItemFamily then
    local value = safeCall(C_Item.GetItemFamily, itemID)
    if type(value) == "number" then return value end
  end
  return 0
end

local function bagAcceptsItem(bag, itemID)
  if not C_Container.GetContainerNumFreeSlots then return true end
  if bag == reagentBagIndex then
    if not C_Item or not C_Item.GetItemInfo then return false end
    local values = { pcall(C_Item.GetItemInfo,itemID) }
    return values[1] and values[18] == true
  end
  local _,bagFamily=safeCall(C_Container.GetContainerNumFreeSlots,bag)
  if bagFamily == nil then return false end
  bagFamily = tonumber(bagFamily) or 0
  if bagFamily == 0 then return true end
  local family = itemFamily(itemID)
  return family ~= 0 and bit and bit.band(family, bagFamily) ~= 0
end

local function slotKey(bag, slot)
  return bag .. ":" .. slot
end

function restocking:FindSnapshotEmptyDestination(itemID, snapshot, reserved)
  local ordered = {}
  if bagAcceptsItem(reagentBagIndex, itemID) then ordered[#ordered + 1] = reagentBagIndex end
  for _, bag in ipairs(snapshot.bags) do
    if bag ~= reagentBagIndex then ordered[#ordered + 1] = bag end
  end
  for _, bag in ipairs(ordered) do
    if bagAcceptsItem(bag, itemID) then
      for slot, info in ipairs(snapshot.slots[bag] or {}) do
        local key = slotKey(bag, slot)
        if info == false and not reserved[key] then
          reserved[key] = true
          return bag, slot
        end
      end
    end
  end
end

function restocking:FindSnapshotDestination(itemID, snapshot)
  local maximum = maxStackSize(itemID)
  local ordered = {}
  for _, bag in ipairs(snapshot.bags) do if bag ~= reagentBagIndex then ordered[#ordered + 1] = bag end end
  for _, bag in ipairs(snapshot.bags) do if bag == reagentBagIndex then ordered[#ordered + 1] = bag end end
  for _, bag in ipairs(ordered) do
    if bagAcceptsItem(bag, itemID) then
      for slot, info in ipairs(snapshot.slots[bag] or {}) do
        if info == false then return bag, slot, maximum end
      end
    end
  end
  for _, source in ipairs(self:GetSnapshotSources(snapshot, itemID)) do
    if not source.locked and source.count < maximum then
      return source.bag, source.slot, maximum - source.count
    end
  end
end

function restocking:GetSortedRuleIDs()
  local itemIDs = {}
  for itemID in pairs(self:GetRules()) do itemIDs[#itemIDs + 1] = itemID end
  table.sort(itemIDs)
  return itemIDs
end

function restocking:IsItemAllowedInBank(itemID, bag, slot, bank)
  local bankType = self:GetBankType(bank)
  if not ItemLocation or not ItemLocation.CreateFromBagAndSlot or not C_Bank
    or type(C_Bank.IsItemAllowedInBankType) ~= "function" then return false end
  local created,location=TryCall(ItemLocation.CreateFromBagAndSlot,ItemLocation,bag,slot)
  if not created or not location then return false end
  local methodRead, isValid = TryField(location, "IsValid")
  if not methodRead then return false end
  if type(isValid)=="function" then local checked,valid=TryMethod(location,"IsValid"); if not checked or not valid then return false end end
  local succeeded, allowed = TryCall(C_Bank.IsItemAllowedInBankType, bankType, location)
  if not succeeded or not allowed then return false end
  if bank == "warband" and C_Item and type(C_Item.CanBeRefunded) == "function" then
    local ok, refundable = TryCall(C_Item.CanBeRefunded, location)
    if not ok or refundable then return false end
  end
  return true
end
