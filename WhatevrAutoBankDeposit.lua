local _, core = ...
local bankDeposit = core.AutoBankDeposit
local coordinator = core.BankCoordinator
if not bankDeposit or not coordinator then return end

local runtimeEnabled = false
local slashRegistered = false
local slashHandler = function() bankDeposit:ToggleManager() end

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
  local okView, canView = pcall(C_Bank.CanViewBank, bankType)
  local okUse, canUse = pcall(C_Bank.CanUseBank, bankType)
  local okReason, reason = pcall(C_Bank.FetchBankLockedReason, bankType)
  return okView and canView == true and okUse and canUse == true and okReason and reason == nil
end

local function locationFor(bag, slot)
  if not ItemLocation or not ItemLocation.CreateFromBagAndSlot then return nil end
  local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
  return location and (not location.IsValid or location:IsValid()) and location or nil
end

local function allowedInBank(bankType, location)
  if not location or not C_Bank or type(C_Bank.IsItemAllowedInBankType) ~= "function" then return false end
  local succeeded, allowed = pcall(C_Bank.IsItemAllowedInBankType, bankType, location)
  return succeeded and allowed == true
end

local function refundable(location)
  if not location or not C_Item or type(C_Item.CanBeRefunded) ~= "function" then return nil end
  local succeeded, value = pcall(C_Item.CanBeRefunded, location)
  if not succeeded then return nil end
  return value == true
end

local function collectSlots(itemSet)
  local slots = {}
  for _, bag in ipairs(carriedBags) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and itemSet[info.itemID] then
        slots[#slots + 1] = { bag = bag, slot = slot, itemID = info.itemID }
      end
    end
  end
  return slots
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
  print("|cff80c0ffWhatevrOCD|r: Bank deposits " .. table.concat(parts, "; ") .. ".")
end

local function runDepositPhase(serial, done)
  if not runtimeEnabled then done() return end
  local tasks = {}
  local personalType = Enum and Enum.BankType and Enum.BankType.Character
  local accountType = Enum and Enum.BankType and Enum.BankType.Account
  if bankDeposit:IsDestinationEnabled("personal") and next(bankDeposit:GetItemSet("personal")) then
    tasks[#tasks + 1] = {
      destination = "personal", bankType = personalType, itemSet = bankDeposit:GetItemSet("personal"),
    }
  end
  if bankDeposit:IsDestinationEnabled("warband") and next(bankDeposit:GetItemSet("warband")) then
    tasks[#tasks + 1] = {
      destination = "warband", bankType = accountType, itemSet = bankDeposit:GetItemSet("warband"),
    }
  end
  if #tasks == 0 then done() return end

  local stats = { personal = 0, warband = 0, unavailable = 0, ineligible = 0, refundable = 0, failed = 0 }
  local taskIndex, queue, queueIndex = 1, nil, 1
  local process

  local function finish()
    report(stats)
    done()
  end

  process = function()
    if not coordinator:IsCycleActive(serial) then return end
    local task = tasks[taskIndex]
    if not task then finish() return end
    if not queue then
      queue = collectSlots(task.itemSet)
      queueIndex = 1
      if not canUseBank(task.bankType) then
        stats.unavailable = stats.unavailable + #queue
        taskIndex = taskIndex + 1
        queue = nil
        process()
        return
      end
    end

    local entry = queue[queueIndex]
    if not entry then
      taskIndex = taskIndex + 1
      queue = nil
      process()
      return
    end
    queueIndex = queueIndex + 1
    local info = C_Container.GetContainerItemInfo(entry.bag, entry.slot)
    if not info or info.itemID ~= entry.itemID or not task.itemSet[entry.itemID] then process() return end
    local location = locationFor(entry.bag, entry.slot)
    if not allowedInBank(task.bankType, location) then
      stats.ineligible = stats.ineligible + 1
      process()
      return
    end
    if task.destination == "warband" then
      local value = refundable(location)
      if value == true then
        stats.refundable = stats.refundable + 1
        process()
        return
      elseif value == nil then
        stats.failed = stats.failed + 1
        process()
        return
      end
    end

    coordinator:ExecuteTransfer({
      sourceBag = entry.bag, sourceSlot = entry.slot, itemID = entry.itemID,
      amount = info.stackCount, bankType = task.bankType,
    }, function(succeeded)
      if not coordinator:IsCycleActive(serial) then return end
      if succeeded then
        stats[task.destination] = stats[task.destination] + 1
      else
        stats.failed = stats.failed + 1
      end
      C_Timer.After(0, process)
    end, serial)
  end
  process()
end

coordinator:RegisterPhase("autoBankDeposits", 10, runDepositPhase)

local module = {
  id = "autoBankDeposit",
  name = "Warbank Manager",
  description = "Moves selected items into personal or warband storage.",
  defaultEnabled = true,
}

function module:OnEnable()
  bankDeposit:InitializeStore()
  bankDeposit:SetUIEnabled(true)
  bankDeposit:RegisterSettings()
  runtimeEnabled = true
  coordinator:SetPhaseEnabled("autoBankDeposits", true)
  if not slashRegistered and type(core.RegisterSlashSubcommand) == "function" then
    core:RegisterSlashSubcommand("warbank", slashHandler)
    slashRegistered = true
  end
end

function module:OnDisable()
  runtimeEnabled = false
  coordinator:SetPhaseEnabled("autoBankDeposits", false)
  bankDeposit:SetUIEnabled(false)
  if slashRegistered and core.slashSubcommands and core.slashSubcommands.warbank == slashHandler then
    core.slashSubcommands.warbank = nil
    slashRegistered = false
  end
end

core:RegisterModule(module.id, module)
