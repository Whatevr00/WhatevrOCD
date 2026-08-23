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

local function safeBooleanCall(func, ...)
  if type(func) ~= "function" then return false end
  local succeeded, value = pcall(func, ...)
  return succeeded and value == true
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
  local succeeded, reason = pcall(C_Bank.FetchBankLockedReason, bankType)
  return succeeded and reason == nil
end

local function countItemInBags(itemID, bags)
  local total = 0
  if not C_Container or not C_Container.GetContainerNumSlots or not C_Container.GetContainerItemInfo then return total end
  for _, bag in ipairs(bags) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == itemID then total = total + (info.stackCount or 0) end
    end
  end
  return total
end

function restocking:BuildCounts(bags, itemSet)
  local counts = {}
  if not C_Container or not C_Container.GetContainerNumSlots or not C_Container.GetContainerItemInfo then return counts end
  for _, bag in ipairs(bags) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID and (not itemSet or itemSet[info.itemID]) then
        counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 0)
      end
    end
  end
  return counts
end

function restocking:GetCarriedCount(itemID)
  return countItemInBags(itemID, carriedBags)
end

function restocking:GetBankCount(itemID, bank)
  if not self:IsBankUsable(bank) then return nil end
  return countItemInBags(itemID, self:GetBankBags(bank))
end

function restocking:GetCarriedBags()
  return carriedBags
end

function restocking:FindSource(itemID, bags, preferLargest)
  local bestBag, bestSlot, bestInfo
  for _, bag in ipairs(bags) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      -- The coordinator waits for locked source items to unlock before moving
      -- them. Returning the stack here prevents a multi-stack restock from
      -- being mistaken for insufficient stock between consecutive transfers.
      if info and info.itemID == itemID and (info.stackCount or 0) > 0 then
        if not preferLargest then return bag, slot, info end
        if not bestInfo or (info.stackCount or 0) > (bestInfo.stackCount or 0) then
          bestBag, bestSlot, bestInfo = bag, slot, info
        end
      end
    end
  end
  return bestBag, bestSlot, bestInfo
end

function restocking:GetSources(itemID, bags, largestFirst)
  local sources = {}
  for _, bag in ipairs(bags) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == itemID and (info.stackCount or 0) > 0 then
        sources[#sources + 1] = {
          bag = bag,
          slot = slot,
          count = info.stackCount,
        }
      end
    end
  end
  table.sort(sources, function(left, right)
    if largestFirst and left.count ~= right.count then return left.count > right.count end
    if left.bag ~= right.bag then return left.bag < right.bag end
    return left.slot < right.slot
  end)
  return sources
end

local function maxStackSize(itemID)
  if C_Item and C_Item.GetItemMaxStackSizeByID then
    local succeeded, value = pcall(C_Item.GetItemMaxStackSizeByID, itemID)
    if succeeded and type(value) == "number" and value > 0 then return value end
  end
  if C_Item and C_Item.GetItemInfo then
    local succeeded, _, _, _, _, _, _, _, value = pcall(C_Item.GetItemInfo, itemID)
    if succeeded and type(value) == "number" and value > 0 then return value end
  end
  return 1
end

local function itemFamily(itemID)
  if C_Item and C_Item.GetItemFamily then
    local succeeded, value = pcall(C_Item.GetItemFamily, itemID)
    if succeeded and type(value) == "number" then return value end
  end
  return 0
end

local function bagAcceptsItem(bag, itemID)
  if not C_Container.GetContainerNumFreeSlots then return true end
  if bag == reagentBagIndex then
    if not C_Item or not C_Item.GetItemInfo then return false end
    local values = { C_Item.GetItemInfo(itemID) }
    return values[17] == true
  end
  local _, bagFamily = C_Container.GetContainerNumFreeSlots(bag)
  bagFamily = tonumber(bagFamily) or 0
  if bagFamily == 0 then return true end
  local family = itemFamily(itemID)
  return family ~= 0 and bit and bit.band(family, bagFamily) ~= 0
end

local function firstFreeSlot(bag)
  if C_Container.GetContainerFreeSlots then
    local freeSlots = C_Container.GetContainerFreeSlots(bag)
    if type(freeSlots) == "table" then return freeSlots[1] end
  end
  for slot = 1, C_Container.GetContainerNumSlots(bag) do
    if not C_Container.GetContainerItemInfo(bag, slot) then return slot end
  end
end

local function slotKey(bag, slot)
  return bag .. ":" .. slot
end

function restocking:FindEmptyDestination(itemID, bags, preferReagentBag, reserved)
  local ordered = {}
  if preferReagentBag and bagAcceptsItem(reagentBagIndex, itemID) then
    ordered[#ordered + 1] = reagentBagIndex
  end
  for _, bag in ipairs(bags) do
    if bag ~= reagentBagIndex then ordered[#ordered + 1] = bag end
  end
  if not preferReagentBag then
    for _, bag in ipairs(bags) do
      if bag == reagentBagIndex then ordered[#ordered + 1] = bag end
    end
  end

  for _, bag in ipairs(ordered) do
    if bagAcceptsItem(bag, itemID) then
      for slot = 1, C_Container.GetContainerNumSlots(bag) do
        local key = slotKey(bag, slot)
        if not reserved[key] and not C_Container.GetContainerItemInfo(bag, slot) then
          reserved[key] = true
          return bag, slot
        end
      end
    end
  end
end

function restocking:FindDestination(itemID, bags, preferReagentBag)
  local maximum = maxStackSize(itemID)
  local ordered = {}
  local reagentBag = reagentBagIndex
  if preferReagentBag and bagAcceptsItem(reagentBag, itemID) then ordered[#ordered + 1] = reagentBag end
  for _, bag in ipairs(bags) do
    if bag ~= reagentBag then ordered[#ordered + 1] = bag end
  end
  if not preferReagentBag then
    for _, bag in ipairs(bags) do
      if bag == reagentBag then ordered[#ordered + 1] = bag end
    end
  end

  for _, bag in ipairs(ordered) do
    if bagAcceptsItem(bag, itemID) then
      local slot = firstFreeSlot(bag)
      if slot then return bag, slot, maximum end
    end
  end

  -- Partial transfers do not need to seek out a matching stack. Prefer an
  -- empty slot and let normal bag/bank cleanup consolidate afterward. A
  -- matching stack remains a fallback when no compatible empty slot exists.
  for _, bag in ipairs(bags) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == itemID and not info.isLocked and (info.stackCount or 0) < maximum then
        return bag, slot, maximum - info.stackCount
      end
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
  local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
  if not location or (location.IsValid and not location:IsValid()) then return false end
  local succeeded, allowed = pcall(C_Bank.IsItemAllowedInBankType, bankType, location)
  if not succeeded or not allowed then return false end
  if bank == "warband" and C_Item and type(C_Item.CanBeRefunded) == "function" then
    local ok, refundable = pcall(C_Item.CanBeRefunded, location)
    if not ok or refundable then return false end
  end
  return true
end
