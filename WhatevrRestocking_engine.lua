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
        -- Only partial-stack placement needs a bank snapshot. Invalidate it
        -- after a move and rebuild on demand instead of scanning every tab.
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

  -- Build one immutable move plan from the post-deposit inventory state. Every
  -- source is used at most once and every destination is reserved up front.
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
