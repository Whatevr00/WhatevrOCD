-- Feature bundle. Sections keep independent local scopes and original load order.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrBankCoordinator.lua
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
local DEFER_OWNER = "bankCoordinator"
local TIMEOUT_KEY = "bankCoordinator.transferTimeout"
local UNLOCK_KEY = "bankCoordinator.unlock"
local START_KEY = "bankCoordinator.start"
local SafeCall = assert(core.SafeCall, "WhatevrOCD safe call helper must load first")
local IsSecretValue = issecretvalue or function() return false end

local function cursorIsEmpty()
  if not GetCursorInfo then return true end
  local succeeded, cursorType = SafeCall(GetCursorInfo)
  return succeeded and cursorType == nil
end

local function isInteger(value)
  return type(value) == "number" and value == math.floor(value)
end

local function isValidAction(action)
  if type(action) ~= "table" or not isInteger(action.sourceBag)
    or not isInteger(action.sourceSlot) or action.sourceSlot < 1
    or not isInteger(action.itemID) or action.itemID < 1 then return false end
  local hasDestination = action.destinationBag ~= nil or action.destinationSlot ~= nil
  if action.mode ~= nil and action.mode ~= "placed" then return false end
  if action.mode == "placed" and not hasDestination then return false end
  if hasDestination then
    if not isInteger(action.destinationBag) or not isInteger(action.destinationSlot)
      or action.destinationSlot < 1 then return false end
    if action.sourceBag == action.destinationBag and action.sourceSlot == action.destinationSlot then return false end
  end
  return true
end

local function reportError(message)
  local handler = geterrorhandler and geterrorhandler()
  if type(handler) == "function" then handler(message) end
end

local function readContainerSlot(bag, slot)
  if not C_Container or type(C_Container.GetContainerItemInfo) ~= "function" then return false end
  local succeeded, info = SafeCall(C_Container.GetContainerItemInfo, bag, slot)
  if not succeeded then return false end
  if info == nil then return true, nil end
  local fieldsRead, itemID, stackCount, isLocked = pcall(function()
    return info.itemID, info.stackCount, info.isLocked
  end)
  if not fieldsRead or IsSecretValue(itemID) or IsSecretValue(stackCount) or IsSecretValue(isLocked) then return false end
  return true, itemID, type(stackCount) == "number" and stackCount or 0, isLocked == true
end

local function invokeCallback(callback, succeeded, reason, serial)
  if type(callback) ~= "function" then return true end
  local callbackSucceeded, errorMessage = xpcall(function()
    callback(succeeded, reason)
  end, function(message)
    return ("WhatevrOCD bank transfer callback failed: %s"):format(tostring(message))
  end)
  if callbackSucceeded then return true end
  reportError(errorMessage)
  if serial and coordinator:IsCycleActive(serial) then coordinator:CancelCycle() end
  return false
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

local function finalizeCycle(cycle, reason)
  if not cycle or cycle.finalized then return end
  cycle.finalized = true
  for _, phase in ipairs(cycle.phaseList or {}) do
    if type(phase.finalizer) == "function" then
      local succeeded, message = xpcall(function()
        phase.finalizer(cycle.serial, reason)
      end, function(errorMessage)
        return ("WhatevrOCD bank phase '%s' finalizer failed: %s"):format(phase.id, tostring(errorMessage))
      end)
      if not succeeded then reportError(message) end
    end
  end
end

function coordinator:IsCycleActive(serial)
  return activeCycle ~= nil and activeCycle.serial == serial and cycleSerial == serial
end

function coordinator:IsBankOpen() return bankOpen end

function coordinator:CancelCycle(reason)
  local cycle = activeCycle
  cycleSerial = cycleSerial + 1
  core:CancelDeferredOwner(DEFER_OWNER)
  if cycle and core.EndInventoryBatch then core:EndInventoryBatch("bankCoordinator") end
  activeCycle = nil
  cancelPending()
  finalizeCycle(cycle, reason or "cancelled")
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
    finalizeCycle(cycle, "complete")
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
  local ownership = core.ItemOwnership
  if ownership and ownership.Reconcile then
    local succeeded, corrected = xpcall(function() return ownership:Reconcile() end, function(message)
      return ("WhatevrOCD ownership reconciliation failed: %s"):format(tostring(message))
    end)
    if not succeeded then reportError(corrected); return end
    if corrected > 0 then
      core:Print(("Corrected %d item ownership conflict%s before bank transfers."):format(
        corrected, corrected == 1 and "" or "s"
      ))
    end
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
  local readable, itemID, stackCount = readContainerSlot(operation.sourceBag, operation.sourceSlot)
  if not readable then return false end
  if itemID ~= operation.itemID then return true end
  return stackCount <= operation.sourceCount - operation.amount
end

local function destinationChanged(operation)
  if type(operation.destinationBag) ~= "number" or type(operation.destinationSlot) ~= "number" then
    return false
  end
  local readable, itemID, stackCount = readContainerSlot(operation.destinationBag, operation.destinationSlot)
  return readable and itemID == operation.itemID
    and stackCount >= operation.destinationCount + operation.amount
end

local function completePending(operation, succeeded, reason)
  if pending ~= operation then return end
  pending = nil
  core:CancelDeferred(TIMEOUT_KEY)
  core:CancelDeferred(UNLOCK_KEY)
  invokeCallback(operation.callback, succeeded, reason, operation.serial)
end

function coordinator:CheckPending()
  local operation = pending
  if not operation or not self:IsCycleActive(operation.serial) then return end

  if operation.waitingForUnlock then
    local readable, itemID, _, isLocked = readContainerSlot(operation.sourceBag, operation.sourceSlot)
    if not readable then return end
    if itemID ~= operation.itemID then
      completePending(operation, false, "moved")
    elseif not isLocked then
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
  core:Defer(TIMEOUT_KEY, delay, function()
    if pending ~= operation or not coordinator:IsCycleActive(operation.serial) then return end
    coordinator:CheckPending()
    if pending ~= operation then return end
    completePending(operation, false, operation.waitingForUnlock and "locked" or "timeout")
  end, DEFER_OWNER)
end

local function placeTransfer(operation)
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
    invokeCallback(callback, false, "inactive", serial)
    return
  end
  if not bankOpen or InCombatLockdown() then
    invokeCallback(callback, false, "unavailable", serial)
    return
  end
  if not cursorIsEmpty() then
    retryAfterCursor = true
    self:CancelCycle()
    return
  end
  if not isValidAction(action) then
    invokeCallback(callback, false, "invalid", serial)
    return
  end

  local sourceReadable, sourceItemID, sourceCount, sourceLocked = readContainerSlot(action.sourceBag, action.sourceSlot)
  local amount = math.floor(tonumber(action.amount) or 0)
  if not sourceReadable then
    invokeCallback(callback, false, "unreadable", serial)
    return
  end
  if sourceItemID ~= action.itemID or amount < 1 or amount > sourceCount then
    invokeCallback(callback, false, "changed", serial)
    return
  end

  local operation = {
    action = action,
    callback = callback,
    serial = serial,
    sourceBag = action.sourceBag,
    sourceSlot = action.sourceSlot,
    itemID = action.itemID,
    sourceCount = sourceCount,
    amount = amount,
  }
  if type(action.destinationBag) == "number" and type(action.destinationSlot) == "number" then
    local destinationReadable, destinationItemID, destinationCount = readContainerSlot(action.destinationBag, action.destinationSlot)
    if not destinationReadable then
      invokeCallback(callback, false, "destination unreadable", serial)
      return
    end
    if destinationItemID and (action.requireEmptyDestination or destinationItemID ~= action.itemID) then
      invokeCallback(callback, false, "destination changed", serial)
      return
    end
    operation.destinationBag = action.destinationBag
    operation.destinationSlot = action.destinationSlot
    operation.destinationCount = destinationItemID == action.itemID and destinationCount or 0
  end
  if sourceLocked then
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
      core:Defer(UNLOCK_KEY, 0.1, awaitUnlock, DEFER_OWNER)
    end
    core:Defer(UNLOCK_KEY, 0.1, awaitUnlock, DEFER_OWNER)
    return
  end

  pending = operation
  local succeeded, reason
  if action.mode == "placed" then
    succeeded, reason = placeTransfer(operation)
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

function coordinator:RegisterPhase(id, priority, handler, finalizer)
  if type(id) ~= "string" or id == "" or type(handler) ~= "function"
    or (finalizer ~= nil and type(finalizer) ~= "function") then return end
  if phases[id] then
    reportError(("WhatevrOCD duplicate bank phase registration '%s'"):format(id))
    return false
  end
  phases[id] = { id=id, enabled=false, priority=tonumber(priority) or 100, handler=handler, finalizer=finalizer }
  return true
end

function coordinator:SetPhaseEnabled(id, enabled)
  local phase = phases[id]
  if not phase then
    reportError(("WhatevrOCD cannot set unknown bank phase '%s'"):format(tostring(id)))
    return false
  end
  phase.enabled = enabled == true
  updateRuntime()
  return true
end

eventFrame:SetScript("OnEvent", function(_, event)
  core:RunProtected("bankCoordinator.event." .. tostring(event), "Bank Coordinator event '" .. tostring(event) .. "'", function()
  if event == "BANKFRAME_OPENED" then
    bankOpen = true
    retryAfterCombat = false
    retryAfterCursor = false
    core:Defer(START_KEY, 0.15, function()
      if bankOpen then coordinator:StartCycle() end
    end, DEFER_OWNER)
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
      core:Defer(START_KEY, 0.1, function() if bankOpen then coordinator:StartCycle() end end, DEFER_OWNER)
    end
  elseif event == "CURSOR_CHANGED" then
    if retryAfterCursor and bankOpen and cursorIsEmpty() then
      retryAfterCursor = false
      core:Defer(START_KEY, 0, function() if bankOpen then coordinator:StartCycle() end end, DEFER_OWNER)
    end
  else
    coordinator:CheckPending()
  end
  end)
end)
-- END FEATURE: WhatevrBankCoordinator.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrItemOwnership.lua
local _, core = ...

local Ownership = core.ItemOwnership or {}
core.ItemOwnership = Ownership

Ownership.Owner = Ownership.Owner or {
  RESTOCKING = "restocking",
  BANK = "bank",
  JUNK = "junk",
}
Ownership.Priority = Ownership.Priority or {
  [Ownership.Owner.RESTOCKING] = 300,
  [Ownership.Owner.BANK] = 200,
  [Ownership.Owner.JUNK] = 100,
}
-- Saved ownership remains authoritative while a feature is disabled. Disabling
-- a module pauses its behavior; it does not implicitly rewrite the user's lists.
Ownership.PERSIST_WHEN_DISABLED = true

local pendingClaims = {}
local listeners = {}
local mutationGeneration = 0
local lastReconciledGeneration
local internalMutationDepth = 0
local retryScheduled = false
local retryAttempts = 0
local retryFirstError
local retryLastError
local ClearRetryState
local transactionDepth = 0
local transactionDirty = false
local pendingNotifications = {}
local failedNotifications = {}
local notificationRetryScheduled = false
local notificationRetryAttempts = 0
local notificationFirstError
local notificationLastError
local notificationsDispatching = false

local function Pack(...)
  return { n=select("#", ...), ... }
end

local function Traceback(message)
  if debug and type(debug.traceback) == "function" then return debug.traceback(tostring(message), 2) end
  return tostring(message)
end

local function ReportError(message)
  local errorHandler = geterrorhandler and geterrorhandler()
  if type(errorHandler) == "function" then errorHandler(message) end
end

local function RunInternal(callback)
  internalMutationDepth = internalMutationDepth + 1
  local results
  local succeeded, message = xpcall(function() results = Pack(callback()) end, Traceback)
  internalMutationDepth = math.max(0, internalMutationDepth - 1)
  if not succeeded then error(message, 0) end
  return unpack(results, 1, results.n)
end

function Ownership:MarkDirty()
  if internalMutationDepth > 0 then return mutationGeneration end
  if transactionDepth > 0 then transactionDirty = true; return mutationGeneration + 1 end
  mutationGeneration = mutationGeneration + 1
  return mutationGeneration
end

function Ownership:GetOwner(itemID)
  if type(itemID) ~= "number" or itemID < 1 or itemID ~= math.floor(itemID) then return nil end
  local restocking = core.Restocking
  if restocking and restocking.HasRule and restocking:HasRule(itemID) then
    return self.Owner.RESTOCKING
  end
  local bankDeposit = core.AutoBankDeposit
  if bankDeposit and bankDeposit.IsItemManaged and bankDeposit:IsItemManaged(itemID) then
    return self.Owner.BANK
  end
  local junk = core.AutoJunkLoot
  if junk and junk.IsManualJunk and junk:IsManualJunk(itemID) then
    return self.Owner.JUNK
  end
end

function Ownership:GetExplanation(value)
  local itemID=core:ParseItemID(value)
  if not itemID then return nil end
  local owner=self:GetOwner(itemID)
  local detail={itemID=itemID,owner=owner,label="Unassigned",text="No saved assignment. Automatic junk rules are evaluated at the item's bag slot."}
  if owner==self.Owner.RESTOCKING then
    local rule=core.Restocking:GetRules()[itemID]
    detail.label,detail.tab="Restocking","restocking"
    detail.text=("Keep %d carried; use %s bank. Protected from junk sales and deposit-list reassignment."):format(rule.target,rule.bank=="personal" and "personal" or "Warband")
  elseif owner==self.Owner.BANK then
    local bank=core.AutoBankDeposit:GetItemSet("warband")[itemID] and "warband" or "personal"
    detail.label,detail.tab="Deposits","deposits"
    detail.text=(bank=="warband" and "Warband" or "Personal").." deposit list. Protected from junk sales."
    if not core.AutoBankDeposit:IsDestinationEnabled(bank) then detail.text=detail.text.." This destination is paused." end
  elseif owner==self.Owner.JUNK then
    local scope=core.AutoJunkLoot:GetList("warband")[itemID] and "Warband" or "Character"
    detail.label,detail.tab="Junk","junk"
    detail.text=scope.." manual junk list. Refund, bag-exclusion, and equipment-set protections still apply."
  end
  if owner and core.InventoryManager and not core.InventoryManager:IsEnabled() then
    detail.text=detail.text.." Inventory automation is paused; the saved assignment still takes priority."
  end
  return detail
end

function Ownership:Release(itemID, owner)
  self:MarkDirty()
  if pendingClaims[itemID] == owner and self:GetOwner(itemID) ~= owner then pendingClaims[itemID] = nil end
  if not next(pendingClaims) then ClearRetryState() end
  if internalMutationDepth == 0 then self:NotifyReconciled({ [itemID]=self:GetOwner(itemID) or false }) end
end

function Ownership:CanClaim(itemID, owner)
  if type(itemID) ~= "number" or itemID < 1 or itemID ~= math.floor(itemID) or not self.Priority[owner] then
    return false, "invalid"
  end
  local currentOwner = self:GetOwner(itemID)
  if currentOwner and self.Priority[currentOwner] > self.Priority[owner] then
    return false, currentOwner == self.Owner.RESTOCKING and "restocking" or "bank-managed"
  end
  return true
end

function Ownership:Enforce(itemID, owner)
  return RunInternal(function()
    local changes = 0
    if owner == self.Owner.RESTOCKING then
      local bankDeposit = core.AutoBankDeposit
      if bankDeposit and bankDeposit.RemoveItem then
        if bankDeposit:RemoveItem(itemID, "personal") then changes = changes + 1 end
        if bankDeposit:RemoveItem(itemID, "warband") then changes = changes + 1 end
      end
    end
    if owner == self.Owner.RESTOCKING or owner == self.Owner.BANK then
      local junk = core.AutoJunkLoot
      if junk and junk.RemoveItemFromAllLists then
        local changedScopes = junk:RemoveItemFromAllLists(itemID)
        for _ in pairs(changedScopes or {}) do changes = changes + 1 end
      end
    end
    return changes
  end)
end

local function RecordRetryFailure(message)
  retryLastError = tostring(message)
  if not retryFirstError then
    retryFirstError = retryLastError
    ReportError("WhatevrOCD ownership cleanup is pending: " .. retryFirstError)
  end
end

ClearRetryState = function()
  retryAttempts = 0
  retryFirstError = nil
  retryLastError = nil
end

local ScheduleRetry
ScheduleRetry = function()
  if retryScheduled or retryAttempts >= 3 or not next(pendingClaims) then return end
  retryScheduled = true
  core:Defer("itemOwnership.cleanupRetry", 0.25, function()
    retryScheduled = false
    if not next(pendingClaims) then ClearRetryState(); return end
    retryAttempts = retryAttempts + 1
    local affectedItems = {}
    for itemID, owner in pairs(pendingClaims) do
      local succeeded, message = xpcall(function() Ownership:Enforce(itemID, owner) end, Traceback)
      if succeeded then pendingClaims[itemID] = nil; affectedItems[itemID] = owner else RecordRetryFailure(message) end
    end
    Ownership:NotifyReconciled(affectedItems)
    if next(pendingClaims) then
      if retryAttempts >= 3 then
        ReportError(("WhatevrOCD ownership cleanup failed after %d retries; it will retry when the bank opens. Last error: %s")
          :format(retryAttempts, retryLastError or retryFirstError or "unknown error"))
      else
        ScheduleRetry()
      end
    else
      ClearRetryState()
    end
  end, "itemOwnership")
end

function Ownership:Claim(itemID, owner, assign)
  local allowed, reason = self:CanClaim(itemID, owner)
  if not allowed then return false, reason end
  local results = { n=0 }
  if type(assign) == "function" then
    local succeeded, message = xpcall(function() results = Pack(assign()) end, Traceback)
    if not succeeded then error(message, 0) end
  end
  self:MarkDirty()
  local succeeded, message = xpcall(function() self:Enforce(itemID, owner) end, Traceback)
  if not succeeded then
    pendingClaims[itemID] = owner
    RecordRetryFailure(message)
    ScheduleRetry()
    self:NotifyReconciled({ [itemID]=owner })
    return true, "claimed-pending-reconciliation", unpack(results, 1, results.n)
  end
  pendingClaims[itemID] = nil
  if not next(pendingClaims) then ClearRetryState() end
  self:NotifyReconciled({ [itemID]=owner })
  return true, "claimed", unpack(results, 1, results.n)
end

function Ownership:RegisterListener(key, callback)
  if type(key) ~= "string" or key == "" or type(callback) ~= "function" or listeners[key] then return false end
  listeners[key] = callback
  return true
end

function Ownership:UnregisterListener(key, callback)
  if callback ~= nil and listeners[key] ~= callback then return false end
  if listeners[key] == nil then return false end
  listeners[key] = nil
  failedNotifications[key] = nil
  return true
end

local DispatchNotifications
local function ScheduleNotificationRetry()
  if notificationRetryScheduled or notificationRetryAttempts >= 3 or not next(failedNotifications) then return end
  notificationRetryScheduled = true
  core:Defer("itemOwnership.notificationRetry", 0.25, function()
    notificationRetryScheduled = false
    notificationRetryAttempts = notificationRetryAttempts + 1
    local notifications = failedNotifications
    failedNotifications = {}
    DispatchNotifications(nil, notifications)
    if next(failedNotifications) and notificationRetryAttempts >= 3 then
      ReportError(("WhatevrOCD ownership notification failed after %d retries. Last error: %s")
        :format(notificationRetryAttempts, notificationLastError or notificationFirstError or "unknown error"))
      failedNotifications = {}
      notificationRetryAttempts, notificationFirstError, notificationLastError = 0, nil, nil
    end
  end, "itemOwnership")
end

local function DispatchNotificationBatch(affectedItems, retryNotifications)
  local snapshot = {}
  if retryNotifications then
    for key, notificationItems in pairs(retryNotifications) do
      if listeners[key] then
        snapshot[#snapshot + 1] = { key=key, callback=listeners[key], items=notificationItems }
      end
    end
  else
    for key, callback in pairs(listeners) do
      snapshot[#snapshot + 1] = { key=key, callback=callback, items=affectedItems }
    end
  end
  table.sort(snapshot, function(left, right) return left.key < right.key end)
  for _, listener in ipairs(snapshot) do
    -- A fresh notification supersedes older failures for the same items, but
    -- must retain failed changes to other items until they are delivered.
    if listeners[listener.key] == listener.callback then
      local items = {}
      for itemID, owner in pairs(failedNotifications[listener.key] or {}) do items[itemID] = owner end
      for itemID, owner in pairs(listener.items) do items[itemID] = owner end
      failedNotifications[listener.key] = nil
      local succeeded, message = xpcall(function() listener.callback(items) end, Traceback)
      if not succeeded and listeners[listener.key] == listener.callback then
        notificationLastError = tostring(message)
        if not notificationFirstError then notificationFirstError = notificationLastError; ReportError(notificationFirstError) end
        failedNotifications[listener.key] = items
      end
    end
  end
  if next(failedNotifications) then
    ScheduleNotificationRetry()
  else
    notificationRetryAttempts, notificationFirstError, notificationLastError = 0, nil, nil
  end
end

DispatchNotifications = function(affectedItems, retryNotifications)
  notificationsDispatching = true
  DispatchNotificationBatch(affectedItems, retryNotifications)
  -- Deliver reentrant changes after the current batch reaches every listener,
  -- so a later listener never sees old ownership after receiving newer state.
  while transactionDepth == 0 and next(pendingNotifications) do
    local items = pendingNotifications
    pendingNotifications = {}
    DispatchNotificationBatch(items)
  end
  notificationsDispatching = false
end

function Ownership:NotifyReconciled(affectedItems)
  if not next(affectedItems or {}) then return end
  if transactionDepth > 0 or notificationsDispatching then
    for itemID, owner in pairs(affectedItems) do pendingNotifications[itemID] = owner end
    return
  end
  DispatchNotifications(affectedItems)
end

function Ownership:BeginTransaction()
  transactionDepth = transactionDepth + 1
end

function Ownership:EndTransaction()
  if transactionDepth == 0 then return false end
  transactionDepth = transactionDepth - 1
  if transactionDepth > 0 then return true end
  if transactionDirty then mutationGeneration = mutationGeneration + 1 end
  transactionDirty = false
  local affectedItems = pendingNotifications
  pendingNotifications = {}
  self:NotifyReconciled(affectedItems)
  return true
end

function Ownership:WithTransaction(callback)
  self:BeginTransaction()
  local results
  local succeeded, message = xpcall(function() results = Pack(callback()) end, Traceback)
  self:EndTransaction()
  if not succeeded then error(message, 0) end
  return unpack(results, 1, results.n)
end

function Ownership:Reconcile()
  if lastReconciledGeneration == mutationGeneration and not next(pendingClaims) then return 0 end
  local restocking = core.Restocking
  local bankDeposit = core.AutoBankDeposit
  local junk = core.AutoJunkLoot
  if not (restocking and bankDeposit and junk) then return 0 end
  -- A bank-open reconciliation is an explicit new recovery opportunity. Once
  -- the bounded background retries are exhausted, reopen their retry window.
  if next(pendingClaims) and retryAttempts >= 3 and not retryScheduled then ClearRetryState() end

  local corrected = 0
  local affectedItems = {}
  local function ReconcileItem(itemID, owner)
    local succeeded, changesOrMessage = xpcall(function() return self:Enforce(itemID, owner) end, Traceback)
    if succeeded then
      pendingClaims[itemID] = nil
      if changesOrMessage > 0 then
        corrected = corrected + changesOrMessage
        affectedItems[itemID] = owner
      end
    else
      pendingClaims[itemID] = owner
      RecordRetryFailure(changesOrMessage)
    end
  end
  local function ReconcileAll()
    for itemID in pairs(restocking:GetRules()) do ReconcileItem(itemID, self.Owner.RESTOCKING) end
    for itemID in pairs(bankDeposit:GetItemSet("warband")) do ReconcileItem(itemID, self.Owner.BANK) end
    for itemID in pairs(bankDeposit:GetItemSet("personal")) do ReconcileItem(itemID, self.Owner.BANK) end
  end
  self:WithTransaction(ReconcileAll)
  if next(pendingClaims) then ScheduleRetry() else ClearRetryState() end
  if not next(pendingClaims) then lastReconciledGeneration = mutationGeneration end
  self:NotifyReconciled(affectedItems)
  return corrected
end
-- END FEATURE: WhatevrItemOwnership.lua
  end
  InitializeFeature(...)
end
