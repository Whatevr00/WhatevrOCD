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
