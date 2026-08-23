local _, core = ...

local coordinator = core.BankCoordinator or {}
core.BankCoordinator = coordinator

local eventFrame = CreateFrame("Frame")
local phases = {}
local bankOpen = false
local runtimeEnabled = false
local cycleSerial = 0
local activeCycle
local pending
local retryAfterCombat = false
local retryAfterCursor = false

local function cursorIsEmpty()
  return not GetCursorInfo or GetCursorInfo() == nil
end

local function reportError(message)
  local handler = geterrorhandler and geterrorhandler()
  if type(handler) == "function" then handler(message) end
end

local function hasEnabledPhase()
  for _, phase in pairs(phases) do
    if phase.enabled then return true end
  end
  return false
end

local function cancelPending()
  if pending and pending.ownsCursor and ClearCursor then ClearCursor() end
  pending = nil
end

function coordinator:IsBankOpen()
  return bankOpen
end

function coordinator:IsCycleActive(serial)
  return activeCycle ~= nil and activeCycle.serial == serial and cycleSerial == serial
end

function coordinator:CancelCycle()
  cycleSerial = cycleSerial + 1
  if activeCycle and core.EndInventoryBatch then core:EndInventoryBatch("bankCoordinator") end
  activeCycle = nil
  cancelPending()
end

local runNextPhase

local function finishPhase(cycle)
  if activeCycle ~= cycle or cycle.serial ~= cycleSerial then return end
  cycle.phaseIndex = cycle.phaseIndex + 1
  runNextPhase(cycle)
end

runNextPhase = function(cycle)
  if activeCycle ~= cycle or cycle.serial ~= cycleSerial then return end
  if not bankOpen or InCombatLockdown() then
    coordinator:CancelCycle()
    return
  end

  local phase = cycle.phaseList[cycle.phaseIndex]
  if not phase then
    activeCycle = nil
    if core.EndInventoryBatch then core:EndInventoryBatch("bankCoordinator") end
    return
  end

  local completed = false
  local function done()
    if completed then return end
    completed = true
    finishPhase(cycle)
  end
  local succeeded, errorMessage = xpcall(function()
    phase.handler(cycle.serial, done)
  end, function(message)
    return ("WhatevrOCD bank phase '%s' failed: %s"):format(phase.id, tostring(message))
  end)
  if not succeeded then
    reportError(errorMessage)
    done()
  end
end

function coordinator:StartCycle()
  self:CancelCycle()
  if not bankOpen or InCombatLockdown() or not hasEnabledPhase() then return end
  if not cursorIsEmpty() then
    retryAfterCursor = true
    return
  end

  local phaseList = {}
  for _, phase in pairs(phases) do
    if phase.enabled then phaseList[#phaseList + 1] = phase end
  end
  table.sort(phaseList, function(left, right)
    if left.priority == right.priority then return left.id < right.id end
    return left.priority < right.priority
  end)
  if #phaseList == 0 then return end

  local cycle = { serial = cycleSerial, phaseList = phaseList, phaseIndex = 1 }
  activeCycle = cycle
  if core.BeginInventoryBatch then core:BeginInventoryBatch("bankCoordinator") end
  runNextPhase(cycle)
end

local function sourceChanged(operation)
  local info = C_Container.GetContainerItemInfo(operation.sourceBag, operation.sourceSlot)
  if not info or info.itemID ~= operation.itemID then return true end
  return (info.stackCount or 0) <= operation.sourceCount - operation.amount
end

local function destinationChanged(operation)
  if type(operation.destinationBag) ~= "number" or type(operation.destinationSlot) ~= "number" then
    return false
  end
  local info = C_Container.GetContainerItemInfo(operation.destinationBag, operation.destinationSlot)
  return info and info.itemID == operation.itemID
    and (info.stackCount or 0) >= operation.destinationCount + operation.amount
end

local function completePending(operation, succeeded, reason)
  if pending ~= operation then return end
  pending = nil
  if operation.callback then operation.callback(succeeded, reason) end
end

function coordinator:CheckPending()
  local operation = pending
  if not operation or not self:IsCycleActive(operation.serial) then return end

  if operation.waitingForUnlock then
    local info = C_Container.GetContainerItemInfo(operation.sourceBag, operation.sourceSlot)
    if not info or info.itemID ~= operation.itemID then
      completePending(operation, false, "moved")
    elseif not info.isLocked then
      pending = nil
      self:ExecuteTransfer(operation.action, operation.callback, operation.serial)
    end
    return
  end

  if operation.waitingForCursorPlacement then return end

  local completed = sourceChanged(operation)
  if operation.action.mode ~= "placed" then
    completed = completed or destinationChanged(operation)
  end
  if completed then completePending(operation, true) end
end

local function scheduleTimeout(operation, delay)
  C_Timer.After(delay, function()
    if pending ~= operation or not coordinator:IsCycleActive(operation.serial) then return end
    coordinator:CheckPending()
    if pending ~= operation then return end
    completePending(operation, false, operation.waitingForUnlock and "locked" or "timeout")
  end)
end

local function placeTransfer(operation, info)
  local action = operation.action
  if not action.destinationBag or not action.destinationSlot then return false, "destination" end

  operation.ownsCursor = true
  local succeeded = pcall(C_Container.SplitContainerItem, action.sourceBag, action.sourceSlot, action.amount)
  if not succeeded or cursorIsEmpty() then
    operation.ownsCursor = false
    return false, "pickup"
  end

  succeeded = pcall(C_Container.PickupContainerItem, action.destinationBag, action.destinationSlot)
  if not succeeded or not cursorIsEmpty() then
    if ClearCursor then ClearCursor() end
    operation.ownsCursor = false
    return false, "placement"
  end
  operation.ownsCursor = false
  return true
end

function coordinator:ExecuteTransfer(action, callback, serial)
  serial = serial or (activeCycle and activeCycle.serial)
  if not serial or not self:IsCycleActive(serial) or pending then
    if callback then callback(false, "inactive") end
    return
  end
  if not bankOpen or InCombatLockdown() then
    if callback then callback(false, "unavailable") end
    return
  end
  if not cursorIsEmpty() then
    retryAfterCursor = true
    self:CancelCycle()
    return
  end
  if type(action) ~= "table" or type(action.sourceBag) ~= "number"
    or type(action.sourceSlot) ~= "number" or type(action.itemID) ~= "number" then
    if callback then callback(false, "invalid") end
    return
  end

  local info = C_Container.GetContainerItemInfo(action.sourceBag, action.sourceSlot)
  local amount = math.floor(tonumber(action.amount) or 0)
  if not info or info.itemID ~= action.itemID or amount < 1 or amount > (info.stackCount or 0) then
    if callback then callback(false, "changed") end
    return
  end

  local operation = {
    action = action,
    callback = callback,
    serial = serial,
    sourceBag = action.sourceBag,
    sourceSlot = action.sourceSlot,
    itemID = action.itemID,
    sourceCount = info.stackCount,
    amount = amount,
  }
  if type(action.destinationBag) == "number" and type(action.destinationSlot) == "number" then
    local destinationInfo = C_Container.GetContainerItemInfo(action.destinationBag, action.destinationSlot)
    if action.requireEmptyDestination and destinationInfo then
      if callback then callback(false, "destination changed") end
      return
    end
    operation.destinationBag = action.destinationBag
    operation.destinationSlot = action.destinationSlot
    operation.destinationCount = destinationInfo and destinationInfo.itemID == action.itemID
      and (destinationInfo.stackCount or 0) or 0
  end
  if info.isLocked then
    operation.waitingForUnlock = true
    pending = operation
    operation.unlockAttemptsRemaining = 100
    local function awaitUnlock()
      if pending ~= operation or not coordinator:IsCycleActive(operation.serial) then return end
      coordinator:CheckPending()
      if pending ~= operation then return end
      operation.unlockAttemptsRemaining = operation.unlockAttemptsRemaining - 1
      if operation.unlockAttemptsRemaining <= 0 then
        completePending(operation, false, "locked")
        return
      end
      C_Timer.After(0.1, awaitUnlock)
    end
    C_Timer.After(0.1, awaitUnlock)
    return
  end

  pending = operation
  local succeeded, reason
  if action.mode == "placed" then
    succeeded, reason = placeTransfer(operation, info)
  else
    succeeded = pcall(
      C_Container.UseContainerItem,
      action.sourceBag,
      action.sourceSlot,
      nil,
      action.bankType,
      false
    )
    if not succeeded then reason = "transfer" end
  end
  if not succeeded then
    completePending(operation, false, reason)
    return
  end

  self:CheckPending()
  if pending == operation then scheduleTimeout(operation, 2) end
end

local function updateRuntime()
  local shouldEnable = hasEnabledPhase()
  if shouldEnable == runtimeEnabled then return end
  runtimeEnabled = shouldEnable
  if shouldEnable then
    eventFrame:RegisterEvent("BANKFRAME_OPENED")
    eventFrame:RegisterEvent("BANKFRAME_CLOSED")
    eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
    eventFrame:RegisterEvent("ITEM_UNLOCKED")
    eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    eventFrame:RegisterEvent("CURSOR_CHANGED")
  else
    coordinator:CancelCycle()
    bankOpen = false
    eventFrame:UnregisterAllEvents()
  end
end

function coordinator:RegisterPhase(id, priority, handler)
  if type(id) ~= "string" or id == "" or type(handler) ~= "function" then return end
  local phase = phases[id] or { id = id, enabled = false }
  phase.priority = tonumber(priority) or 100
  phase.handler = handler
  phases[id] = phase
end

function coordinator:SetPhaseEnabled(id, enabled)
  local phase = phases[id]
  if not phase then return end
  phase.enabled = enabled == true
  updateRuntime()
end

eventFrame:SetScript("OnEvent", function(_, event)
  if event == "BANKFRAME_OPENED" then
    bankOpen = true
    retryAfterCombat = false
    retryAfterCursor = false
    C_Timer.After(0.15, function()
      if bankOpen then coordinator:StartCycle() end
    end)
  elseif event == "BANKFRAME_CLOSED" then
    bankOpen = false
    retryAfterCombat = false
    retryAfterCursor = false
    coordinator:CancelCycle()
  elseif event == "PLAYER_REGEN_DISABLED" then
    retryAfterCombat = bankOpen
    coordinator:CancelCycle()
  elseif event == "PLAYER_REGEN_ENABLED" then
    if retryAfterCombat and bankOpen then
      retryAfterCombat = false
      C_Timer.After(0.1, function() if bankOpen then coordinator:StartCycle() end end)
    end
  elseif event == "CURSOR_CHANGED" then
    if retryAfterCursor and bankOpen and cursorIsEmpty() then
      retryAfterCursor = false
      C_Timer.After(0, function() if bankOpen then coordinator:StartCycle() end end)
    end
  else
    coordinator:CheckPending()
  end
end)
