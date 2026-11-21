-- Store inventory targets, plan bank moves, execute restocking phases, and render rule controls.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrRestocking_store.lua
local _, core = ...
core:RegisterDatabaseRootKey("character", "restocking")

local restocking = core.Restocking or {}
core.Restocking = restocking

local characterDB

local function validateRule(itemID, rule)
  if type(itemID) ~= "number" or itemID < 1 or itemID % 1 ~= 0 or type(rule) ~= "table" then return nil end
  local target = math.floor(tonumber(rule.target) or 0)
  local bank = rule.bank == "personal" and "personal" or rule.bank == "warband" and "warband" or nil
  if target < 1 or not bank then return nil end
  return { target = target, bank = bank }
end

function restocking:InitializeStore()
  if characterDB then return end
  WhatevrOCDCharDB = WhatevrOCDCharDB or {}
  if type(WhatevrOCDCharDB.restocking) ~= "table" then
    WhatevrOCDCharDB.restocking = { rules = {} }
  end
  characterDB = WhatevrOCDCharDB.restocking
  characterDB.enabled = nil
  if type(characterDB.rules) ~= "table" then characterDB.rules = {} end

  local validated = {}
  for itemID, rule in pairs(characterDB.rules) do
    local clean = validateRule(itemID, rule)
    if clean then validated[itemID] = clean end
  end
  characterDB.rules = validated
  core:PruneDatabaseTable(characterDB, { rules=true })

  local bankDeposit = core.AutoBankDeposit
  if bankDeposit and bankDeposit.SetRestockingManaged then
    for itemID in pairs(characterDB.rules) do bankDeposit:SetRestockingManaged(itemID, true) end
  end
end

function restocking:GetRules()
  self:InitializeStore()
  return characterDB.rules
end

function restocking:HasRule(value)
  local itemID = core:ParseItemID(value)
  return itemID and self:GetRules()[itemID] ~= nil or false
end

function restocking:AddRule(value, target, bank)
  local itemID = core:ParseItemID(value)
  target = math.floor(tonumber(target) or 1)
  bank = bank == "personal" and "personal" or "warband"
  if not itemID or target < 1 then return nil end

  local rules = self:GetRules()
  local previous = rules[itemID]
  core.ItemOwnership:Claim(itemID, core.ItemOwnership.Owner.RESTOCKING, function()
    rules[itemID] = { target = target, bank = bank }
    local bankDeposit = core.AutoBankDeposit
    if bankDeposit and bankDeposit.SetRestockingManaged then bankDeposit:SetRestockingManaged(itemID, true) end
  end)
  return itemID, previous ~= nil
end

function restocking:RemoveRule(value)
  local itemID = core:ParseItemID(value)
  if not itemID then return false end
  local rules = self:GetRules()
  local removed = rules[itemID] ~= nil
  rules[itemID] = nil
  local bankDeposit = core.AutoBankDeposit
  if removed and bankDeposit and bankDeposit.SetRestockingManaged then
    bankDeposit:SetRestockingManaged(itemID, false)
  end
  if removed then core.ItemOwnership:Release(itemID, core.ItemOwnership.Owner.RESTOCKING) end
  return removed
end

function restocking:SetTarget(value, target)
  local itemID = core:ParseItemID(value)
  target = math.floor(tonumber(target) or 0)
  local rule = itemID and self:GetRules()[itemID]
  if not rule or target < 1 then return false end
  if rule.target==target then return true end
  rule.target = target
  if core.ItemOwnership.NotifyReconciled then core.ItemOwnership:NotifyReconciled({[itemID]="restocking"}) end
  return true
end

function restocking:SetBank(value, bank)
  local itemID = core:ParseItemID(value)
  local rule = itemID and self:GetRules()[itemID]
  if not rule or (bank ~= "personal" and bank ~= "warband") then return false end
  if rule.bank==bank then return true end
  rule.bank = bank
  if core.ItemOwnership.NotifyReconciled then core.ItemOwnership:NotifyReconciled({[itemID]="restocking"}) end
  return true
end
-- END FEATURE: WhatevrRestocking_store.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrRestocking_model.lua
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

local safeCall = assert(core.SafeCallValues, "WhatevrOCD safe value helpers must load first")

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
-- END FEATURE: WhatevrRestocking_model.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrRestocking_engine.lua
local _, core = ...
local restocking = core.Restocking
local coordinator = core.BankCoordinator
if not restocking or not coordinator then return end

local runtimeEnabled = false
local runs = {}

local function scheduleContinuation(serial, label, callback)
  core:Defer("restocking." .. label .. ".continuation", 0, function()
    if not coordinator:IsCycleActive(serial) then return end
    local succeeded, errorMessage = xpcall(callback, function(message)
      return ("WhatevrOCD restocking %s callback failed: %s"):format(label, tostring(message))
    end)
    if succeeded then return end
    local errorHandler = geterrorhandler and geterrorhandler()
    if type(errorHandler) == "function" then errorHandler(errorMessage) end
    runs[serial] = nil
    coordinator:CancelCycle()
  end, "inventoryAutomation")
end

local function markReason(stats, reason, itemID)
  stats.reasons[reason] = stats.reasons[reason] or {}
  stats.reasons[reason][itemID] = true
end

local function countSet(values)
  local count = 0
  for _ in pairs(values or {}) do count = count + 1 end
  return count
end

local function sumValues(values)
  local total = 0
  for _, value in pairs(values or {}) do total = total + value end
  return total
end

local function newStats()
  return {
    deposited = 0, withdrawn = 0, depositedItems = {}, withdrawnItems = {},
    shortages = {}, excesses = {}, reasons = {}, failureReasons = {},
  }
end

local function markFailure(stats, itemID, reason)
  markReason(stats, "failed", itemID)
  reason = reason or "unknown"
  stats.failureReasons[reason] = (stats.failureReasons[reason] or 0) + 1
end

local function report(stats)
  local depositedItems, withdrawnItems = countSet(stats.depositedItems), countSet(stats.withdrawnItems)
  local short, excess = sumValues(stats.shortages), sumValues(stats.excesses)
  if stats.deposited == 0 and stats.withdrawn == 0 and short == 0 and excess == 0 and not next(stats.reasons) then return end
  local parts = {
    ("deposited %d across %d item%s"):format(stats.deposited, depositedItems, depositedItems == 1 and "" or "s"),
    ("withdrew %d across %d item%s"):format(stats.withdrawn, withdrawnItems, withdrawnItems == 1 and "" or "s"),
  }
  if short > 0 then parts[#parts + 1] = ("remaining short by %d"):format(short) end
  if excess > 0 then parts[#parts + 1] = ("remaining excess %d"):format(excess) end
  local labels = {
    unavailable = "bank unavailable", insufficient = "insufficient bank stock", bagsFull = "bags full",
    bankFull = "bank full", ineligible = "ineligible", failed = "transfer failed",
  }
  local reasonParts = {}
  for _, reason in ipairs({ "unavailable", "insufficient", "bagsFull", "bankFull", "ineligible", "failed" }) do
    local count = countSet(stats.reasons[reason])
    if count > 0 then reasonParts[#reasonParts + 1] = count .. " " .. labels[reason] end
  end
  if #reasonParts > 0 then parts[#parts + 1] = "skipped " .. table.concat(reasonParts, ", ") end
  local failureParts = {}
  for reason, count in pairs(stats.failureReasons) do
    failureParts[#failureParts + 1] = count .. " " .. reason
  end
  table.sort(failureParts)
  if #failureParts > 0 then parts[#parts + 1] = "failure details: " .. table.concat(failureParts, ", ") end
  core:Print("Restocking " .. table.concat(parts, "; ") .. ".")
end

local function currentRule(itemID)
  return restocking:GetRules()[itemID]
end

local function runDepositPhase(serial, done)
  local stats = runs[serial] or newStats()
  runs[serial] = stats
  if not runtimeEnabled then runs[serial] = nil done() return end
  local itemIDs, index, processRule = restocking:GetSortedRuleIDs(), 1
  if #itemIDs == 0 then runs[serial] = nil; report(stats); done(); return end
  local carriedSnapshot = restocking:BuildInventorySnapshot(restocking:GetCarriedBags())
  local bankSnapshots = {}
  local function getBankSnapshot(bank)
    if not bankSnapshots[bank] then
      bankSnapshots[bank] = restocking:BuildInventorySnapshot(restocking:GetBankBags(bank))
    end
    return bankSnapshots[bank]
  end
  local function finishRule()
    index = index + 1
    processRule()
  end
  local function finishPhase()
    runs[serial] = nil
    report(stats)
    done()
  end

  processRule = function()
    if not coordinator:IsCycleActive(serial) then return end
    if not runtimeEnabled then runs[serial] = nil done() return end
    local itemID = itemIDs[index]
    if not itemID then finishPhase() return end
    local rule = currentRule(itemID)
    if not rule then finishRule() return end
    local excess = restocking:GetSnapshotCount(carriedSnapshot, itemID) - rule.target
    if excess <= 0 then
      stats.excesses[itemID] = nil
      finishRule()
      return
    end
    if not restocking:IsBankUsable(rule.bank) then
      stats.excesses[itemID] = excess
      markReason(stats, "unavailable", itemID)
      finishRule()
      return
    end
    local sourceBag, sourceSlot, sourceInfo = restocking:FindSnapshotSource(carriedSnapshot, itemID)
    if not sourceInfo then
      stats.excesses[itemID] = excess
      markReason(stats, "failed", itemID)
      finishRule()
      return
    end
    if not restocking:IsItemAllowedInBank(itemID, sourceBag, sourceSlot, rule.bank) then
      stats.excesses[itemID] = excess
      markReason(stats, "ineligible", itemID)
      finishRule()
      return
    end
    local sourceCount = sourceInfo.count or 0
    local amount = math.min(excess, sourceCount)
    if amount < 1 then
      stats.excesses[itemID] = excess
      markReason(stats, "bankFull", itemID)
      finishRule()
      return
    end
    local action = {
      sourceBag = sourceBag, sourceSlot = sourceSlot, itemID = itemID,
      amount = amount, bankType = restocking:GetBankType(rule.bank),
    }
    if amount < sourceCount then
      local destinationBag, destinationSlot, capacity = restocking:FindSnapshotDestination(itemID, getBankSnapshot(rule.bank))
      if not destinationBag then
        stats.excesses[itemID] = excess
        markReason(stats, "bankFull", itemID)
        finishRule()
        return
      end
      amount = math.min(amount, capacity or 0)
      if amount < 1 then
        stats.excesses[itemID] = excess
        markReason(stats, "bankFull", itemID)
        finishRule()
        return
      end
      action.mode = "placed"
      action.destinationBag = destinationBag
      action.destinationSlot = destinationSlot
      action.amount = amount
    end
    coordinator:ExecuteTransfer(action, function(succeeded, reason)
      if not coordinator:IsCycleActive(serial) then return end
      if succeeded then
        stats.deposited = stats.deposited + amount
        stats.depositedItems[itemID] = true
        carriedSnapshot = restocking:BuildInventorySnapshot(restocking:GetCarriedBags())
        -- Cache bank contents only when finding partial stacks; invalidate that
        -- snapshot after a move and rebuild it when next needed.
        bankSnapshots[rule.bank] = nil
        scheduleContinuation(serial, "deposit", processRule)
      else
        carriedSnapshot = restocking:BuildInventorySnapshot(restocking:GetCarriedBags())
        stats.excesses[itemID] = math.max(0, restocking:GetSnapshotCount(carriedSnapshot, itemID) - rule.target)
        markFailure(stats, itemID, reason)
        finishRule()
      end
    end, serial)
  end
  processRule()
end

local function buildWithdrawalPlan(itemIDs, stats, carriedSnapshot)
  local actions, reservedDestinations = {}, {}
  local bankSnapshots = {}
  local function getBankSnapshot(bank)
    if not bankSnapshots[bank] then bankSnapshots[bank] = restocking:BuildInventorySnapshot(restocking:GetBankBags(bank)) end
    return bankSnapshots[bank]
  end

  -- Plan withdrawals from the post-deposit snapshot, consuming each source
  -- once and reserving each destination before transfers begin.
  for _, itemID in ipairs(itemIDs) do
    local rule = currentRule(itemID)
    local shortage = rule and math.max(0, rule.target - restocking:GetSnapshotCount(carriedSnapshot, itemID)) or 0
    if shortage > 0 then
      stats.shortages[itemID] = shortage
      if not restocking:IsBankUsable(rule.bank) then
        markReason(stats, "unavailable", itemID)
      else
        local sources = restocking:GetSnapshotSources(getBankSnapshot(rule.bank), itemID)
        if #sources == 0 then
          markReason(stats, "insufficient", itemID)
        else
          local remaining = shortage
          local destinationUnavailable = false
          for _, source in ipairs(sources) do
            if remaining <= 0 then break end
            local destinationBag, destinationSlot = restocking:FindSnapshotEmptyDestination(
              itemID, carriedSnapshot, reservedDestinations
            )
            if not destinationBag then
              markReason(stats, "bagsFull", itemID)
              destinationUnavailable = true
              break
            end
            local amount = math.min(source.count, remaining)
            actions[#actions + 1] = {
              mode = "placed",
              sourceBag = source.bag,
              sourceSlot = source.slot,
              destinationBag = destinationBag,
              destinationSlot = destinationSlot,
              requireEmptyDestination = true,
              itemID = itemID,
              amount = amount,
              bankType = restocking:GetBankType(rule.bank),
              ruleBank = rule.bank,
              ruleTarget = rule.target,
            }
            remaining = remaining - amount
          end
          if remaining > 0 and not destinationUnavailable then
            markReason(stats, "insufficient", itemID)
          end
        end
      end
    end
  end

  return actions
end

local function runWithdrawalPhase(serial, done)
  for oldSerial in pairs(runs) do
    if oldSerial ~= serial then runs[oldSerial] = nil end
  end
  local stats = newStats()
  runs[serial] = stats
  if not runtimeEnabled then runs[serial] = nil done() return end
  local itemIDs = restocking:GetSortedRuleIDs()
  if #itemIDs == 0 then done(); return end
  local carriedSnapshot = restocking:BuildInventorySnapshot(restocking:GetCarriedBags())
  local actions = buildWithdrawalPlan(itemIDs, stats, carriedSnapshot)

  local actionIndex = 1
  local function finishPhase()
    local finalCounts = restocking:BuildCounts(restocking:GetCarriedBags())
    for _, itemID in ipairs(itemIDs) do
      local rule = currentRule(itemID)
      local shortage = rule and math.max(0, rule.target - (finalCounts[itemID] or 0)) or 0
      stats.shortages[itemID] = shortage > 0 and shortage or nil
    end
    done()
  end
  local processAction
  processAction = function()
    if not coordinator:IsCycleActive(serial) then return end
    if not runtimeEnabled then runs[serial] = nil done() return end
    local action = actions[actionIndex]
    if not action then finishPhase() return end
    local rule = currentRule(action.itemID)
    if not rule or rule.bank ~= action.ruleBank or rule.target ~= action.ruleTarget then
      actionIndex = actionIndex + 1
      scheduleContinuation(serial, "withdrawal", processAction)
      return
    end
    coordinator:ExecuteTransfer(action, function(succeeded, reason)
      if not coordinator:IsCycleActive(serial) then return end
      if succeeded then
        stats.withdrawn = stats.withdrawn + action.amount
        stats.withdrawnItems[action.itemID] = true
      else
        markFailure(stats, action.itemID, reason)
      end
      actionIndex = actionIndex + 1
      scheduleContinuation(serial, "withdrawal", processAction)
    end, serial)
  end
  processAction()
end

local function finalizeRun(serial)
  runs[serial] = nil
end

coordinator:RegisterPhase("restockingWithdrawals", 20, runWithdrawalPhase, finalizeRun)
coordinator:RegisterPhase("restockingDeposits", 30, runDepositPhase, finalizeRun)

function restocking:RefreshRuntime()
  coordinator:SetPhaseEnabled("restockingDeposits", runtimeEnabled)
  coordinator:SetPhaseEnabled("restockingWithdrawals", runtimeEnabled)
end

function restocking:SetRuntimeEnabled(value)
  runtimeEnabled = value == true
  self:RefreshRuntime()
end

-- Register and remove the restocking phases with the bank coordinator.
do
  function restocking:EnableIntegration()
    restocking:InitializeStore()
    restocking:SetRuntimeEnabled(true)
    if restocking.SetManagerEventsEnabled then restocking:SetManagerEventsEnabled(true) end
  end

  function restocking:DisableIntegration()
    restocking:SetRuntimeEnabled(false)
    if restocking.SetManagerEventsEnabled then restocking:SetManagerEventsEnabled(false) end
  end
end
-- END FEATURE: WhatevrRestocking_engine.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrRestocking_ui.lua
local _, core = ...
local restocking = core.Restocking
if not restocking then return end

local page
local inventoryListenerRegistered = false
local eventFrame = CreateFrame("Frame")
local inventoryRefreshPending = false
local HandleInventoryBatch
local SafeCall = assert(core.SafeCall, "WhatevrOCD safe call helper must load first")

local function RunAction(id, callback)
  return core:RunProtected("restocking.ui." .. id, "Restocking UI action '" .. id .. "'", callback)
end

local function refreshManager()
  if core.InventoryManager then core.InventoryManager:RefreshSelected() end
end

local function addRule(value)
  local parsedItemID = core:ParseItemID(value)
  if parsedItemID and restocking:HasRule(parsedItemID) then return true, true end
  local itemID, duplicate = restocking:AddRule(value, 1, "warband")
  if not itemID then return false end
  core.InventoryManager:InvalidateItem(itemID)
  return true, duplicate
end

local function setBankDropdown(row, bank)
  row.bankDropdown:SetText(bank == "personal" and "Personal" or "Warband")
  row.bankDropdown:GenerateMenu()
end

function restocking:CreateManagerPage(parent)
  if page then return page end
  local frame = CreateFrame("Frame", nil, parent)
  local targetDrafts, activeTarget, refreshPending = {}, nil, false
  local manager=core.InventoryManager
  local _,subtitle=manager:CreatePageHeading(frame,"Restocking",
    "Keep a target quantity of each item in your bags. Choose which bank supplies it. Rules are Character-Specific.")
  local entryRow=manager:CreateEntryRow(frame,subtitle)
  local input,addButton=manager:CreateItemEntry(frame,entryRow)
  local feedback=manager:CreateListFeedback(frame,entryRow,true)
  local feedbackKey = "restocking.ui.feedback"
  local function SetFeedback(text, temporary)
    core:CancelDeferred(feedbackKey)
    feedback:SetText(text)
    if temporary then
      core:Defer(feedbackKey, 2, function() feedback:SetText("") end, "inventoryAutomation")
    end
  end
  frame:HookScript("OnHide", function()
    core:CancelDeferred(feedbackKey); feedback:SetText("")
  end)

  local function submit(value)
    local accepted, duplicate = addRule(value)
    if not accepted then SetFeedback("|cffff6060Enter a valid item ID or item link.|r") return end
    input:SetText("")
    input:ClearFocus()
    SetFeedback(duplicate and "|cffffcc00Rule already exists.|r" or "|cff80ff80Rule added with target 1.|r", true)
  end
  local function receiveItemUnsafe()
    local readCursor, cursorType, itemID, itemLink = SafeCall(GetCursorInfo)
    if not readCursor then return end
    if cursorType == "item" then
      local accepted, duplicate = addRule(itemLink or itemID)
      if accepted then
        SafeCall(ClearCursor)
        input:SetText("")
        SetFeedback(duplicate and "|cffffcc00Rule already exists.|r" or "|cff80ff80Rule added with target 1.|r", true)
      end
    end
  end
  local function receiveItem() RunAction("receiveItem", receiveItemUnsafe) end
  input:SetScript("OnEnterPressed", function(self) RunAction("submit", function() submit(self:GetText()) end) end)
  input:SetScript("OnReceiveDrag", receiveItem)
  addButton:SetScript("OnClick", function() RunAction("submit", function() submit(input:GetText()) end) end)
  addButton:SetScript("OnReceiveDrag", receiveItem)

  local header,inset,scrollBox,scrollBar=manager:CreateListInset(frame,entryRow)
  manager:CreateListColumns(frame,header,scrollBox,{
    {text="Carried",width=64,x=-358},
    {text="Target",width=64,x=-284},
    {text="Bank",width=90,x=-210},
  })
  inset:EnableMouse(true)
  inset:SetScript("OnReceiveDrag", receiveItem)
  scrollBox:EnableMouse(true)
  scrollBox:SetScript("OnReceiveDrag", receiveItem)
  local emptyText = inset:CreateFontString(nil, "ARTWORK", "GameFontDisable")
  emptyText:SetPoint("BOTTOM", inset, "CENTER", 0, 4)
  emptyText:SetText("No restocking rules")
  local emptyHint = inset:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  emptyHint:SetPoint("TOPLEFT", inset, "LEFT", 14, -4)
  emptyHint:SetPoint("TOPRIGHT", inset, "RIGHT", -14, -4)
  emptyHint:SetJustifyH("CENTER")
  emptyHint:SetText("Add an item above, then set how many to keep.")

  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(40)
  view:SetElementInitializer("Button", function(row, elementData)
    if not row.restockingInitialized then
      row.restockingInitialized = true
      row:RegisterForClicks("LeftButtonUp")
      row:SetScript("OnReceiveDrag", receiveItem)
      if row.SetHighlightAtlas then row:SetHighlightAtlas("auctionhouse-ui-row-highlight") end
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(30, 30)
      row.icon:SetPoint("LEFT", 2, 0)
      row.iconBorder=core.InventoryManager:AddItemBorder(row,row.icon,34)
      row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
      row.name:SetJustifyH("LEFT")
      row.name:SetWordWrap(false)
      row.carried = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      row.carried:SetPoint("RIGHT", row, "RIGHT", -294, 0)
      row.carried:SetWidth(64); row.carried:SetJustifyH("CENTER")
      row.name:SetPoint("RIGHT", row.carried, "LEFT", -12, 0)
      row.target = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
      row.target:SetSize(52, 24)
      row.target:SetPoint("RIGHT", row, "RIGHT", -226, 0)
      row.target:SetAutoFocus(false)
      row.target:SetNumeric(true)
      row.target:SetMaxLetters(7)
      row.target:SetJustifyH("CENTER")
      row.target:SetScript("OnReceiveDrag", receiveItem)
      row.target:SetScript("OnEditFocusGained", function(self) activeTarget=self end)
      row.target:SetScript("OnTextChanged", function(self)
        if not self.binding and row.itemID then targetDrafts[row.itemID]=self:GetText() end
      end)
      row.target:SetScript("OnEscapePressed", function(self)
        targetDrafts[row.itemID]=nil
        self.binding=true; self:SetText(row.savedTarget or 1); self.binding=false
        self.cancelled=true; self:ClearFocus(); self.cancelled=false
      end)
      row.target:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
      row.target:SetScript("OnEditFocusLost", function(self)
        if activeTarget==self then activeTarget=nil end
        RunAction("target", function()
          if not self.cancelled then
            local value = math.floor(tonumber(self:GetText()) or 0)
            if value < 1 or not restocking:SetTarget(row.itemID, value) then
              self.binding=true; self:SetText(row.savedTarget or 1); self.binding=false
            else row.savedTarget=value end
          end
          targetDrafts[row.itemID]=nil
          if refreshPending then refreshPending=false; refreshManager() end
        end)
      end)
      row.bankDropdown = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
      row.bankDropdown:SetPoint("RIGHT", row, "RIGHT", -80, -2)
      row.bankDropdown:SetScript("OnReceiveDrag", receiveItem)
      row.bankDropdown:SetWidth(110)
      row.bankDropdown:SetupMenu(function(_, root)
        for _, value in ipairs({ "warband", "personal" }) do
          root:CreateRadio(value == "personal" and "Personal" or "Warband", function()
            local rule = restocking:GetRules()[row.itemID]
            return rule and rule.bank == value or false
          end, function()
            RunAction("bank", function()
              if restocking:SetBank(row.itemID, value) then refreshManager() end
            end)
          end)
        end
      end)
      row.remove = CreateFrame("Button", nil, row)
      local removeLabel = row.remove:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
      removeLabel:SetPoint("CENTER"); row.remove:SetFontString(removeLabel)
      row.remove:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      row.remove:SetSize(66, 22)
      row.remove:SetPoint("RIGHT", -2, 0)
      row.remove:SetText("Remove")
      row.remove:SetScript("OnReceiveDrag", receiveItem)
      row.remove:SetScript("OnClick", function()
        RunAction("remove", function()
          if restocking:RemoveRule(row.itemID) then refreshManager() end
        end)
      end)
      row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.itemLink then GameTooltip:SetHyperlink(self.itemLink) elseif GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemID) end
        GameTooltip:Show()
      end)
      row:SetScript("OnLeave", GameTooltip_Hide)
      row:SetScript("OnClick", function(self)
        core.InventoryManager:HandleItemClick(self.itemID,self.itemLink)
      end)
    end

    row.itemID = elementData.itemID
    row.itemLink = elementData.link
    row.savedTarget = elementData.target
    row.icon:SetTexture(elementData.icon)
    row.name:SetText((elementData.link or (elementData.name .. " |cff888888(" .. elementData.itemID .. ")|r")))
    local countColor = elementData.carried == 0 and "|cff999999"
      or elementData.carried < elementData.target and "|cffffcc00" or "|cff80ff80"
    row.carried:SetText(countColor .. elementData.carried .. "|r")
    row.target.binding=true
    row.target:SetText(targetDrafts[elementData.itemID] or elementData.target)
    row.target.binding=false
    setBankDropdown(row, elementData.bank)
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
  if ScrollUtil.AddManagedScrollBarVisibilityBehavior then ScrollUtil.AddManagedScrollBarVisibilityBehavior(scrollBox, scrollBar) end

  function frame:Refresh()
    -- Update surrounding rows without replacing the focused target edit box.
    if activeTarget and activeTarget:HasFocus() then refreshPending=true; return end
    local rules = restocking:GetRules()
    for id in pairs(targetDrafts) do if not rules[id] then targetDrafts[id]=nil end end
    local carriedCounts = restocking:BuildCounts(restocking:GetCarriedBags(), rules)
    local entries = {}
    for itemID, rule in pairs(rules) do
      local display = core.InventoryManager:GetItemDisplay(itemID)
      entries[#entries + 1] = {
        itemID = itemID, target = rule.target, bank = rule.bank,
        name = display.name, link = display.link, icon = display.icon,
        carried = carriedCounts[itemID] or 0,
      }
    end
    table.sort(entries, function(left, right)
      local leftName, rightName = left.name:lower(), right.name:lower()
      return leftName == rightName and left.itemID < right.itemID or leftName < rightName
    end)
    emptyText:SetShown(#entries == 0)
    emptyHint:SetShown(#entries == 0)
    scrollBox:SetDataProvider(CreateDataProvider(entries), true)
  end
  function frame:ContainsItem(itemID) return restocking:HasRule(itemID) end
  page = frame
  return page
end

function restocking:SetManagerEventsEnabled(value)
  if value == true then
    if not inventoryListenerRegistered then
      inventoryListenerRegistered = core:RegisterInventoryBatchListener("restockingUI", HandleInventoryBatch) == true
    end
    eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
    eventFrame:RegisterEvent("BANKFRAME_OPENED")
    eventFrame:RegisterEvent("BANKFRAME_CLOSED")
  else
    inventoryRefreshPending = false
    if inventoryListenerRegistered then
      inventoryListenerRegistered = not core:UnregisterInventoryBatchListener("restockingUI", HandleInventoryBatch)
    end
    eventFrame:UnregisterAllEvents()
  end
end

HandleInventoryBatch = function(active)
  if not active and inventoryRefreshPending then
    inventoryRefreshPending = false
    if core.InventoryManager:IsEnabled() and page and page:IsShown() then core.InventoryManager:RefreshSelected() end
  end
end

eventFrame:SetScript("OnEvent", function(_, event)
  core:RunProtected("restockingUI.event." .. tostring(event), "Restocking UI event '" .. tostring(event) .. "'", function()
    if core.InventoryManager:IsEnabled() and page and page:IsShown() then
      if event == "BAG_UPDATE_DELAYED" and core.IsInventoryBatchActive and core:IsInventoryBatchActive() then
        inventoryRefreshPending = true
      else
        core.InventoryManager:RefreshSelected()
      end
    end
  end)
end)

core.InventoryManager:RegisterPage("restocking", 30, function(parent)
  local managerPage = restocking:CreateManagerPage(parent)
  page = managerPage
  return managerPage
end)
-- END FEATURE: WhatevrRestocking_ui.lua
  end
  InitializeFeature(...)
end
