local _, core = ...
local junk = core.AutoJunkLoot
if not junk or not junk.Rules then return end

local seller = {}
junk.Seller = seller

local sessionSerial = 0
local activeRun

local reasonLabels = {
  ["bank-managed"] = "bank-managed",
  ["bag-excluded"] = "bag-excluded",
  ["never-sell"] = "Never Sell",
  refundable = "refundable",
  ["equipment-set"] = "equipment-set",
  warbound = "Warbound",
  unbound = "unbound",
  ["no-value"] = "without vendor value",
}

local function isMerchantOpen()
  return MerchantFrame and MerchantFrame:IsShown()
end

local function getSourceBags()
  local bags, seen = {}, {}
  for bagID = 0, (NUM_BAG_SLOTS or 4) do
    bags[#bags + 1] = bagID
    seen[bagID] = true
  end
  local reagentBag = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  if reagentBag and not seen[reagentBag] then bags[#bags + 1] = reagentBag end
  return bags
end

local sourceBags = getSourceBags()

local function newStats()
  return { sold = 0, value = 0, failed = 0, protected = {} }
end

local function addProtected(stats, reason)
  stats.protected[reason] = (stats.protected[reason] or 0) + 1
end

local function getItemGUID(bagID, slotID)
  if not C_Item or type(C_Item.GetItemGUID) ~= "function" or not ItemLocation then return nil end
  local location = ItemLocation:CreateFromBagAndSlot(bagID, slotID)
  local succeeded, guid = pcall(C_Item.GetItemGUID, location)
  return succeeded and guid or nil
end

local function entryStillMatches(entry, itemInfo)
  if not itemInfo or itemInfo.itemID ~= entry.itemID then return false end
  if not entry.guid then return true end
  local guid = getItemGUID(entry.bagID, entry.slotID)
  return guid == nil or guid == entry.guid
end

local function report(run)
  if not junk:GetSetting("showSummary") then return end
  local stats = run.stats
  local skipped = stats.failed
  for _, count in pairs(stats.protected) do skipped = skipped + count end
  if stats.sold == 0 and skipped == 0 then return end

  local parts = {}
  if stats.sold > 0 then
    local formatter = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetCoinTextureString
    local money = formatter and formatter(stats.value) or (stats.value .. " copper")
    parts[#parts + 1] = ("sold %d junk stack%s for %s"):format(
      stats.sold, stats.sold == 1 and "" or "s", money
    )
  end
  if skipped > 0 then
    local reasons = {}
    local ordered = {
      "bank-managed", "refundable", "warbound", "equipment-set", "unbound",
      "never-sell", "bag-excluded", "no-value",
    }
    for _, reason in ipairs(ordered) do
      local count = stats.protected[reason]
      if count and count > 0 then reasons[#reasons + 1] = count .. " " .. reasonLabels[reason] end
    end
    if stats.failed > 0 then reasons[#reasons + 1] = stats.failed .. " failed or unresolved" end
    parts[#parts + 1] = ("skipped %d (%s)"):format(skipped, table.concat(reasons, ", "))
  end
  print("|cff33ff99WhatevrOCD Auto Junk Loot:|r " .. table.concat(parts, "; ") .. ".")
end

local finishRun
local processNext

local function scanBags(run)
  run.stats = newStats()
  run.queue = {}
  run.unresolvedIDs = {}
  run.unresolvedSlots = 0

  for _, bagID in ipairs(sourceBags) do
    local numSlots = C_Container.GetContainerNumSlots(bagID) or 0
    for slotID = 1, numSlots do
      local itemInfo = C_Container.GetContainerItemInfo(bagID, slotID)
      if itemInfo and itemInfo.itemID then
        local decision, reason = junk.Rules:Classify(bagID, slotID, itemInfo)
        if decision == "sell" then
          local vendorPrice = junk.Rules:GetVendorPrice(itemInfo)
          if type(vendorPrice) == "number" and vendorPrice > 0 then
            run.queue[#run.queue + 1] = {
              bagID = bagID,
              slotID = slotID,
              itemID = itemInfo.itemID,
              guid = getItemGUID(bagID, slotID),
              stackCount = itemInfo.stackCount or 1,
              vendorPrice = vendorPrice,
              reason = reason,
              lockTimeouts = 0,
            }
          else
            run.unresolvedIDs[itemInfo.itemID] = true
            run.unresolvedSlots = run.unresolvedSlots + 1
          end
        elseif decision == "protect" then
          addProtected(run.stats, reason)
        elseif decision == nil then
          run.unresolvedIDs[itemInfo.itemID] = true
          run.unresolvedSlots = run.unresolvedSlots + 1
        end
      end
    end
  end
end

local function beginQueue(run)
  run.waitingForData = nil
  if run.scanPass >= 2 then run.stats.failed = run.stats.failed + run.unresolvedSlots end
  run.queueIndex = 1
  processNext(run)
end

local function rescan(run)
  if activeRun ~= run or run.serial ~= sessionSerial or not isMerchantOpen() then return end
  run.scanPass = run.scanPass + 1
  scanBags(run)
  if run.unresolvedSlots > 0 and run.scanPass == 1 then
    run.waitingForData = {}
    for itemID in pairs(run.unresolvedIDs) do
      run.waitingForData[itemID] = true
      junk.Rules:RequestItemData(itemID)
    end
    C_Timer.After(0.75, function()
      if activeRun == run and run.waitingForData then rescan(run) end
    end)
  else
    beginQueue(run)
  end
end

local function advance(run, sold)
  local pending = run.pending
  if sold and pending then
    run.stats.sold = run.stats.sold + 1
    run.stats.value = run.stats.value + pending.vendorPrice * pending.stackCount
  end
  run.pending = nil
  run.queueIndex = run.queueIndex + 1
  processNext(run)
end

local function pendingChanged(pending)
  local info = C_Container.GetContainerItemInfo(pending.bagID, pending.slotID)
  if not info or info.itemID ~= pending.itemID then return true end
  return info.stackCount ~= pending.stackCount
end

function seller:CheckPending()
  local run, pending = activeRun, activeRun and activeRun.pending
  if not run or not pending or run.serial ~= sessionSerial then return end
  if not isMerchantOpen() then
    self:Cancel()
    return
  end

  if pending.kind == "lock" then
    local info = C_Container.GetContainerItemInfo(pending.bagID, pending.slotID)
    if not entryStillMatches(pending, info) then
      advance(run, false)
    elseif not info.isLocked then
      run.pending = nil
      processNext(run)
    end
    return
  end
  if pendingChanged(pending) then advance(run, true) end
end

local function scheduleTimeout(run, pending, delay)
  C_Timer.After(delay, function()
    if activeRun ~= run or run.pending ~= pending or run.serial ~= sessionSerial then return end
    seller:CheckPending()
    if run.pending ~= pending then return end
    if pending.kind == "lock" then
      local entry = run.queue[run.queueIndex]
      entry.lockTimeouts = entry.lockTimeouts + 1
      run.pending = nil
      if entry.lockTimeouts >= 2 then
        run.stats.failed = run.stats.failed + 1
        run.queueIndex = run.queueIndex + 1
      end
      processNext(run)
    else
      run.stats.failed = run.stats.failed + 1
      advance(run, false)
    end
  end)
end

local function beginSale(run, entry, itemInfo)
  local pending = {
    kind = "sale",
    bagID = entry.bagID,
    slotID = entry.slotID,
    itemID = entry.itemID,
    guid = entry.guid,
    stackCount = itemInfo.stackCount or entry.stackCount,
    vendorPrice = entry.vendorPrice,
  }
  run.pending = pending
  local succeeded = pcall(C_Container.UseContainerItem, entry.bagID, entry.slotID)
  if not succeeded then
    run.stats.failed = run.stats.failed + 1
    advance(run, false)
    return
  end
  seller:CheckPending()
  if run.pending == pending then scheduleTimeout(run, pending, 1.25) end
end

processNext = function(run)
  if activeRun ~= run or run.serial ~= sessionSerial then return end
  if not isMerchantOpen() then
    seller:Cancel()
    return
  end

  while true do
    local entry = run.queue[run.queueIndex]
    if not entry then
      finishRun(run)
      return
    end
    local itemInfo = C_Container.GetContainerItemInfo(entry.bagID, entry.slotID)
    if entryStillMatches(entry, itemInfo) then
      if itemInfo.isLocked then
        local pending = {
          kind = "lock", bagID = entry.bagID, slotID = entry.slotID,
          itemID = entry.itemID, guid = entry.guid,
        }
        run.pending = pending
        scheduleTimeout(run, pending, 0.75)
        return
      end

      local decision, reason = junk.Rules:Classify(entry.bagID, entry.slotID, itemInfo)
      if decision == "sell" then
        beginSale(run, entry, itemInfo)
        return
      elseif decision == "protect" then
        addProtected(run.stats, reason)
      elseif decision == nil then
        run.stats.failed = run.stats.failed + 1
      end
    end
    run.queueIndex = run.queueIndex + 1
  end
end

finishRun = function(run)
  if activeRun ~= run then return end
  activeRun = nil
  report(run)
  junk.Rules:InvalidateEquipmentSets()
  if junk.RequestBaganatorRefresh then junk:RequestBaganatorRefresh() end
  if core.EndInventoryBatch then core:EndInventoryBatch("autoJunkSeller") end
end

function seller:ScheduleStart()
  self:Cancel()
  if not junk:GetSetting("autoSell") then return end
  local serial = sessionSerial
  C_Timer.After(0.35, function()
    if serial ~= sessionSerial or not isMerchantOpen() or not junk.enabled then return end
    local run = { serial = serial, scanPass = 0 }
    activeRun = run
    if core.BeginInventoryBatch then core:BeginInventoryBatch("autoJunkSeller") end
    rescan(run)
  end)
end

function seller:OnItemData(itemID)
  local run = activeRun
  if not run or not run.waitingForData or not run.waitingForData[itemID] then return false end
  junk.Rules:InvalidateItemData(itemID)
  run.waitingForData[itemID] = nil
  if not next(run.waitingForData) then
    run.waitingForData = nil
    C_Timer.After(0, function() rescan(run) end)
  end
  return true
end

function seller:IsActive()
  return activeRun ~= nil
end

function seller:Cancel()
  sessionSerial = sessionSerial + 1
  activeRun = nil
  if core.EndInventoryBatch then core:EndInventoryBatch("autoJunkSeller") end
end
