local _, core = ...
local junk = core.AutoJunkLoot
if not junk or not junk.Rules then return end

local seller = {}
junk.Seller = seller
local DEFER_OWNER = "autoJunkSeller"

local sessionSerial = 0
local activeRun
local IsSecretValue = issecretvalue or function() return false end

local safeField = assert(core.SafeFieldValue, "WhatevrOCD safe value helpers must load first")
local function safeNumber(value)
  return type(value) == "number" and value or nil
end

local function readContainerInfo(bagID, slotID)
  if not C_Container or type(C_Container.GetContainerItemInfo) ~= "function" then return false end
  local succeeded, info = pcall(C_Container.GetContainerItemInfo, bagID, slotID)
  if not succeeded or IsSecretValue(info) then return false end
  return true, info
end

local function classifySlot(bagID, slotID, itemInfo)
  return core:RunProtected("autoJunkSeller.classify", "Auto Junk seller classification", function()
    return junk.Rules:Classify(bagID, slotID, itemInfo)
  end)
end

local reasonLabels = {
  ["bank-managed"] = "bank-managed",
  ["bag-excluded"] = "bag-excluded",
  refundable = "refundable",
  ["equipment-set"] = "equipment-set",
  warbound = "Warbound",
  unbound = "unbound",
  ["no-value"] = "without vendor value",
}

local function isMerchantOpen()
  local succeeded, shown = core.SafeMethod(MerchantFrame, "IsShown")
  return succeeded and shown == true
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
  local created, location = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bagID, slotID)
  if not created or not location or IsSecretValue(location) then return nil end
  local succeeded, guid = pcall(C_Item.GetItemGUID, location)
  return succeeded and not IsSecretValue(guid) and guid or nil
end

local function entryStillMatches(entry, itemInfo)
  if not itemInfo or safeField(itemInfo, "itemID") ~= entry.itemID then return false end
  if not entry.guid then return true end
  local guid = getItemGUID(entry.bagID, entry.slotID)
  return guid == nil or guid == entry.guid
end

local function report(run)
  if not junk:GetSetting("showSummary") then return end
  local stats = run.stats
  local skipped = stats.failed
  for _, count in pairs(stats.protected) do skipped = skipped + count end
  if stats.sold == 0 and skipped == 0 then
    if core.MerchantRepair then core.MerchantRepair:PublishSales("") end
    return
  end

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
      "bag-excluded", "no-value",
    }
    for _, reason in ipairs(ordered) do
      local count = stats.protected[reason]
      if count and count > 0 then
        local label = reasonLabels[reason] or tostring(reason):gsub("%-", " ")
        reasons[#reasons + 1] = count .. " " .. label
      end
    end
    if stats.failed > 0 then reasons[#reasons + 1] = stats.failed .. " failed or unresolved" end
    parts[#parts + 1] = ("skipped %d (%s)"):format(skipped, table.concat(reasons, ", "))
  end
  local text=table.concat(parts,"; ")
  if core.MerchantRepair and core.MerchantRepair:PublishSales(text) then return end
  core:Print(text .. ".", "Auto Junk Loot")
end

local finishRun
local processNext

local function queueProcess(run)
  core:Defer("autoJunkSeller.process", 0, function() processNext(run) end, DEFER_OWNER)
end

local function scanBags(run)
  run.stats = newStats()
  run.queue = {}
  run.unresolvedIDs = {}
  run.unresolvedSlots = 0

  for _, bagID in ipairs(sourceBags) do
    local slotsRead, numSlots = pcall(C_Container.GetContainerNumSlots, bagID)
    numSlots = slotsRead and not IsSecretValue(numSlots) and type(numSlots) == "number" and numSlots or 0
    for slotID = 1, numSlots do
      local readable, itemInfo = readContainerInfo(bagID, slotID)
      local itemID = readable and safeField(itemInfo, "itemID")
      if not readable then
        run.stats.failed = run.stats.failed + 1
      elseif itemID then
        local classified, decision, reason = classifySlot(bagID, slotID, itemInfo)
        if not classified then decision = nil end
        if decision == "sell" then
          local priced, vendorPrice = core:RunProtected("autoJunkSeller.vendorPrice",
            "Auto Junk seller vendor-price lookup", function() return junk.Rules:GetVendorPrice(itemInfo) end)
          vendorPrice = priced and vendorPrice or nil
          if type(vendorPrice) == "number" and vendorPrice > 0 then
            run.queue[#run.queue + 1] = {
              bagID = bagID,
              slotID = slotID,
              itemID = itemID,
              guid = getItemGUID(bagID, slotID),
              stackCount = safeNumber(safeField(itemInfo, "stackCount")) or 1,
              vendorPrice = vendorPrice,
              reason = reason,
              lockTimeouts = 0,
            }
          else
            run.unresolvedIDs[itemID] = true
            run.unresolvedSlots = run.unresolvedSlots + 1
          end
        elseif decision == "protect" then
          addProtected(run.stats, reason)
        elseif decision == nil then
          run.unresolvedIDs[itemID] = true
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
    core:Defer("autoJunkSeller.dataWait", 0.75, function()
      if activeRun == run and run.waitingForData then rescan(run) end
    end, DEFER_OWNER)
  else
    beginQueue(run)
  end
end

local function advance(run, sold)
  core:CancelDeferred("autoJunkSeller.pending")
  local pending = run.pending
  if sold and pending then
    run.stats.sold = run.stats.sold + 1
    run.stats.value = run.stats.value + pending.vendorPrice * pending.stackCount
  end
  run.pending = nil
  run.queueIndex = run.queueIndex + 1
  -- Yield between confirmed sales, including immediately acknowledged moves.
  queueProcess(run)
end

local function pendingChanged(pending)
  local readable, info = readContainerInfo(pending.bagID, pending.slotID)
  if not readable then return false end
  if not info or safeField(info, "itemID") ~= pending.itemID then return true end
  return safeField(info, "stackCount") ~= pending.stackCount
end

function seller:CheckPending()
  local run, pending = activeRun, activeRun and activeRun.pending
  if not run or not pending or run.serial ~= sessionSerial then return end
  if not isMerchantOpen() then
    self:Cancel()
    return
  end

  if pending.kind == "lock" then
    local readable, info = readContainerInfo(pending.bagID, pending.slotID)
    if not readable then return end
    if not entryStillMatches(pending, info) then
      advance(run, false)
    elseif safeField(info, "isLocked") ~= true then
      core:CancelDeferred("autoJunkSeller.pending")
      run.pending = nil
      queueProcess(run)
    end
    return
  end
  if pendingChanged(pending) then advance(run, true) end
end

local function scheduleTimeout(run, pending, delay)
  core:Defer("autoJunkSeller.pending", delay, function()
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
  end, DEFER_OWNER)
end

local function beginSale(run, entry, itemInfo)
  local pending = {
    kind = "sale",
    bagID = entry.bagID,
    slotID = entry.slotID,
    itemID = entry.itemID,
    guid = entry.guid,
    stackCount = safeNumber(safeField(itemInfo, "stackCount")) or entry.stackCount,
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
    local readable, itemInfo = readContainerInfo(entry.bagID, entry.slotID)
    if not readable then
      run.stats.failed = run.stats.failed + 1
    elseif entryStillMatches(entry, itemInfo) then
      if safeField(itemInfo, "isLocked") == true then
        local pending = {
          kind = "lock", bagID = entry.bagID, slotID = entry.slotID,
          itemID = entry.itemID, guid = entry.guid,
        }
        run.pending = pending
        scheduleTimeout(run, pending, 0.75)
        return
      end

      local classified, decision, reason = classifySlot(entry.bagID, entry.slotID, itemInfo)
      if not classified then decision = nil end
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
  core:CancelDeferredOwner(DEFER_OWNER)
  core:RunProtected("autoJunkSeller.report", "Auto Junk seller summary", function() report(run) end)
  core:RunProtected("autoJunkSeller.cleanup", "Auto Junk seller cleanup", function()
    junk.Rules:InvalidateEquipmentSets()
    if junk.RequestBaganatorRefresh then junk:RequestBaganatorRefresh() end
  end)
  if core.EndInventoryBatch then core:EndInventoryBatch("autoJunkSeller") end
end

function seller:ScheduleStart()
  self:Cancel()
  if not junk:GetSetting("autoSell") then return end
  local serial = sessionSerial
  core:Defer("autoJunkSeller.start", 0.35, function()
    if serial ~= sessionSerial or not isMerchantOpen() or not junk.enabled then return end
    local run = { serial = serial, scanPass = 0 }
    activeRun = run
    if core.BeginInventoryBatch then core:BeginInventoryBatch("autoJunkSeller") end
    rescan(run)
  end, DEFER_OWNER)
end

function seller:OnItemData(itemID)
  local run = activeRun
  if not run or not run.waitingForData or not run.waitingForData[itemID] then return false end
  junk.Rules:InvalidateItemData(itemID)
  run.waitingForData[itemID] = nil
  if not next(run.waitingForData) then
    run.waitingForData = nil
    core:Defer("autoJunkSeller.rescan", 0, function() rescan(run) end, DEFER_OWNER)
  end
  return true
end

function seller:IsActive()
  return activeRun ~= nil
end

function seller:Cancel()
  sessionSerial = sessionSerial + 1
  core:CancelDeferredOwner(DEFER_OWNER)
  activeRun = nil
  if core.EndInventoryBatch then core:EndInventoryBatch("autoJunkSeller") end
end
