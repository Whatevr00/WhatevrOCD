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

DispatchNotifications = function(affectedItems, retryNotifications)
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
    local succeeded, message = xpcall(function() listener.callback(listener.items) end, Traceback)
    if not succeeded then
      notificationLastError = tostring(message)
      if not notificationFirstError then notificationFirstError = notificationLastError; ReportError(notificationFirstError) end
      local queuedItems = failedNotifications[listener.key] or {}
      for itemID, owner in pairs(listener.items) do queuedItems[itemID] = owner end
      failedNotifications[listener.key] = queuedItems
    end
  end
  if next(failedNotifications) then
    ScheduleNotificationRetry()
  else
    notificationRetryAttempts, notificationFirstError, notificationLastError = 0, nil, nil
  end
end

function Ownership:NotifyReconciled(affectedItems)
  if not next(affectedItems or {}) then return end
  if transactionDepth > 0 then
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
