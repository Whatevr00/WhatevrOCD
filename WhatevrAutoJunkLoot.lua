-- Feature bundle. Sections keep independent local scopes and original load order.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoJunkLoot_store.lua
local _, core = ...
core:RegisterDatabaseRootKey("account", "junkSeller")
core:RegisterDatabaseRootKey("character", "junkSeller")

local junk = core.AutoJunkLoot or {}
core.AutoJunkLoot = junk

local accountDB
local characterDB
local VALID_LIST_SCOPES = { warband=true, character=true }

local function newAccountDB()
  return {
    autoSell = true,
    autoRepair = true,
    repairGuildFunds = true,
    showSummary = true,
    includeArtifactRelics = true,
    includeGreyItems = true,
    protectEquipmentSets = true,
    protectUnboundEquipment = true,
    showMerchantButton = true,
    itemLevelEnabled = false,
    itemLevelThreshold = 10,
    itemLevelMaxQuality = Enum and Enum.ItemQuality and Enum.ItemQuality.Uncommon or 2,
    warbandJunk = {},
  }
end

local function newCharacterDB()
  return { characterJunk = {} }
end

local function validateItemSet(value)
  if type(value) ~= "table" then return {} end
  for itemID, selected in pairs(value) do
    if type(itemID) ~= "number" or itemID < 1 or itemID % 1 ~= 0 or selected ~= true then
      value[itemID] = nil
    end
  end
  return value
end

function junk:InitializeStore()
  if accountDB and characterDB then return end

  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDCharDB = WhatevrOCDCharDB or {}

  if type(WhatevrOCDDB.junkSeller) ~= "table" then
    WhatevrOCDDB.junkSeller = newAccountDB()
  end
  if type(WhatevrOCDCharDB.junkSeller) ~= "table" then
    WhatevrOCDCharDB.junkSeller = newCharacterDB()
  end
  accountDB = WhatevrOCDDB.junkSeller
  characterDB = WhatevrOCDCharDB.junkSeller

  local defaults = newAccountDB()
  for key, defaultValue in pairs(defaults) do
    if type(defaultValue) == "boolean" and type(accountDB[key]) ~= "boolean" then
      accountDB[key] = defaultValue
    end
  end
  accountDB.itemLevelThreshold = math.max(1, math.floor(tonumber(accountDB.itemLevelThreshold) or defaults.itemLevelThreshold))
  local maxQuality = tonumber(accountDB.itemLevelMaxQuality)
  if not maxQuality or maxQuality < 0 or maxQuality > 5 then maxQuality = defaults.itemLevelMaxQuality end
  accountDB.itemLevelMaxQuality = math.floor(maxQuality)
  accountDB.warbandJunk = validateItemSet(accountDB.warbandJunk)
  characterDB.characterJunk = validateItemSet(characterDB.characterJunk)
  core:PruneDatabaseTable(accountDB, {
    autoSell=true,
    autoRepair=true,
    repairGuildFunds=true,
    showSummary=true,
    includeArtifactRelics=true,
    includeGreyItems=true,
    protectEquipmentSets=true,
    protectUnboundEquipment=true,
    showMerchantButton=true,
    itemLevelEnabled=true,
    itemLevelThreshold=true,
    itemLevelMaxQuality=true,
    warbandJunk=true,
  })
  core:PruneDatabaseTable(characterDB, { characterJunk=true })

  for itemID in pairs(accountDB.warbandJunk) do
    characterDB.characterJunk[itemID] = nil
  end
end

function junk:GetDB()
  self:InitializeStore()
  return accountDB, characterDB
end

function junk:GetList(scope)
  self:InitializeStore()
  if not VALID_LIST_SCOPES[scope] then return nil end
  if scope == "character" then return characterDB.characterJunk end
  return accountDB.warbandJunk
end

function junk:IsManualJunk(itemID)
  self:InitializeStore()
  return accountDB.warbandJunk[itemID] == true or characterDB.characterJunk[itemID] == true
end

function junk:AddItem(value, scope)
  local itemID = core:ParseItemID(value)
  if not itemID or not VALID_LIST_SCOPES[scope] then return nil, false, {}, "invalid" end

  local destination = self:GetList(scope)
  local claimed, status, wasPresent, changedScopes = core.ItemOwnership:Claim(itemID, core.ItemOwnership.Owner.JUNK, function()
    local present = destination[itemID] == true
    local scopes = { [scope] = true }
    destination[itemID] = true
    local otherScope = scope == "character" and "warband" or "character"
    local other = self:GetList(otherScope)
    if other[itemID] then scopes[otherScope] = true end
    other[itemID] = nil
    return present, scopes
  end)
  if not claimed then return itemID, false, {}, status end
  return itemID, wasPresent, changedScopes
end

function junk:RemoveItemFromAllLists(value)
  local itemID = core:ParseItemID(value)
  if not itemID then return nil end
  self:InitializeStore()

  local changedScopes = {}
  if accountDB.warbandJunk[itemID] then changedScopes.warband = true end
  if characterDB.characterJunk[itemID] then changedScopes.character = true end
  accountDB.warbandJunk[itemID] = nil
  characterDB.characterJunk[itemID] = nil

  return changedScopes
end

function junk:RemoveItem(value, scope)
  local itemID = core:ParseItemID(value)
  if not itemID or not VALID_LIST_SCOPES[scope] then return false end
  local list = self:GetList(scope)
  local removed = list[itemID] == true
  list[itemID] = nil
  if removed then core.ItemOwnership:Release(itemID, core.ItemOwnership.Owner.JUNK) end
  return removed
end

function junk:ExportItems(scope)
  if not VALID_LIST_SCOPES[scope] then return "" end
  local itemIDs = {}
  for itemID in pairs(self:GetList(scope)) do itemIDs[#itemIDs + 1] = itemID end
  table.sort(itemIDs)
  return table.concat(itemIDs, "\n")
end

function junk:GetSetting(key)
  self:InitializeStore()
  return accountDB[key]
end

function junk:SetSetting(key, value)
  self:InitializeStore()
  accountDB[key] = value
end
-- END FEATURE: WhatevrAutoJunkLoot_store.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoJunkLoot_rules.lua
local _, core = ...
local junk = core.AutoJunkLoot
if not junk then return end

local rules = {}
junk.Rules = rules

local staticCache = {}
local staticCacheByItemID = {}
local staticPolicy=core.CachePolicies and core.CachePolicies:Register("junk.itemLinks",staticCache,2048,
  function(value) return not value.resolved end,function(link,value)
    local links=value.itemID and staticCacheByItemID[value.itemID]
    if links then links[link]=nil; if not next(links) then staticCacheByItemID[value.itemID]=nil end end
  end)
local function RemoveStatic(link)
  if staticPolicy then staticPolicy:Remove(link) else staticCache[link]=nil end
end
local equipmentSetSlots = {}
local equipmentSetsDirty = true

local function getLocation(bagID, slotID)
  if not ItemLocation or type(ItemLocation.CreateFromBagAndSlot) ~= "function" then return nil end
  local created,location=pcall(ItemLocation.CreateFromBagAndSlot,ItemLocation,bagID,slotID)
  if not created or not location then return nil end
  if type(location.IsValid)~="function" then return location end
  local checked,valid=pcall(location.IsValid,location)
  if checked and valid==true then return location end
  return nil
end

local function getStaticInfo(itemInfo)
  local link = itemInfo and itemInfo.hyperlink
  if not link then return nil end
  local cached = staticPolicy and staticPolicy:Get(link) or staticCache[link]
  if cached then return cached end

  local name, _, quality, _, _, _, _, _, equipLocation, icon, sellPrice, classID, subClassID
  if C_Item and C_Item.GetItemInfo then
    local ok
    ok,name,_,quality,_,_,_,_,_,equipLocation,icon,sellPrice,classID,subClassID=pcall(C_Item.GetItemInfo,link)
    if not ok then name,quality,equipLocation,icon,sellPrice,classID,subClassID=nil,nil,nil,nil,nil,nil,nil end
  end
  if C_Item and C_Item.GetItemInfoInstant then
    local ok,_,_,_,instantEquipLocation,_,instantClassID,instantSubClassID=pcall(C_Item.GetItemInfoInstant,link)
    if not ok then instantEquipLocation,instantClassID,instantSubClassID=nil,nil,nil end
    equipLocation = equipLocation or instantEquipLocation
    classID = classID or instantClassID
    subClassID = subClassID or instantSubClassID
  end

  local itemClass = Enum and Enum.ItemClass
  local isEquipment = equipLocation ~= nil and equipLocation ~= "" and itemClass and (
    classID == itemClass.Weapon or classID == itemClass.Armor or classID == itemClass.Profession
  )
  local isArtifactRelic = itemClass and Enum.ItemGemSubclass
    and classID == itemClass.Gem
    and subClassID == Enum.ItemGemSubclass.Artifactrelic
  local itemLevel
  if C_Item and C_Item.GetDetailedItemLevelInfo then
    local ok,value=pcall(C_Item.GetDetailedItemLevelInfo,link); if ok then itemLevel=value end
  end

  cached = {
    itemID = itemInfo.itemID,
    resolved = name ~= nil and quality ~= nil and sellPrice ~= nil,
    name = name or itemInfo.itemName,
    quality = quality or itemInfo.quality,
    icon = icon or itemInfo.iconFileID,
    sellPrice = sellPrice,
    isEquipment = isEquipment == true,
    isArtifactRelic = isArtifactRelic == true,
    itemLevel = itemLevel,
  }
  if staticPolicy then
    if not staticPolicy:Set(link,cached) then return cached end
  else staticCache[link]=cached end
  local itemID = itemInfo.itemID
  if itemID then
    staticCacheByItemID[itemID] = staticCacheByItemID[itemID] or {}
    staticCacheByItemID[itemID][link] = true
  end
  return cached
end

local function unpackEquipmentLocation(packedLocation)
  if type(EquipmentManager_GetLocationData) == "function" then
    local data = EquipmentManager_GetLocationData(packedLocation)
    if data then return data.isPlayer, data.isBags, data.bag, data.slot end
  elseif type(EquipmentManager_UnpackLocation) == "function" then
    local player, _, bags, _, slot, bag = EquipmentManager_UnpackLocation(packedLocation)
    return player, bags, bag, slot
  end
  if not bit then return false end
  local player = bit.band(packedLocation, ITEM_INVENTORY_LOCATION_PLAYER) ~= 0
  local bags = bit.band(packedLocation, ITEM_INVENTORY_LOCATION_BAGS) ~= 0
  local unpacked = packedLocation - ITEM_INVENTORY_LOCATION_PLAYER - ITEM_INVENTORY_LOCATION_BAGS
  local bag = bit.rshift(unpacked, ITEM_INVENTORY_BAG_BIT_OFFSET)
  local slot = unpacked - bit.lshift(bag, ITEM_INVENTORY_BAG_BIT_OFFSET)
  return player, bags, bag, slot
end

local function rebuildEquipmentSets()
  equipmentSetSlots = {}
  equipmentSetsDirty = false
  if not C_EquipmentSet or not C_EquipmentSet.GetEquipmentSetIDs or not C_EquipmentSet.GetItemLocations then
    return
  end
  local gotSets,setIDs=pcall(C_EquipmentSet.GetEquipmentSetIDs)
  for _, setID in ipairs(gotSets and type(setIDs)=="table" and setIDs or {}) do
    local gotLocations,locations=pcall(C_EquipmentSet.GetItemLocations,setID)
    locations=gotLocations and type(locations)=="table" and locations or {}
    for _, packedLocation in pairs(locations or {}) do
      if packedLocation and packedLocation > 1 then
        local onPlayer, inBags, bagID, slotID = unpackEquipmentLocation(packedLocation)
        if onPlayer and inBags and bagID and slotID then
          equipmentSetSlots[bagID] = equipmentSetSlots[bagID] or {}
          equipmentSetSlots[bagID][slotID] = true
        end
      end
    end
  end
end

local function isEquipmentSetItem(bagID, slotID)
  if equipmentSetsDirty then rebuildEquipmentSets() end
  return equipmentSetSlots[bagID] and equipmentSetSlots[bagID][slotID] == true
end

local function safeItemBoolean(func, location)
  if type(func) ~= "function" or not location then return nil end
  local succeeded, result = pcall(func, location)
  if not succeeded then return nil end
  return result == true
end

function rules:IsBagExcluded(bagID)
  if not C_Container then return true end
  if bagID == (Enum and Enum.BagIndex and Enum.BagIndex.Backpack or 0) then
    if type(C_Container.GetBackpackSellJunkDisabled) ~= "function" then return true end
    local succeeded, excluded = pcall(C_Container.GetBackpackSellJunkDisabled)
    return not succeeded or excluded == true
  end
  if not Enum or not Enum.BagSlotFlags or type(C_Container.GetBagSlotFlag) ~= "function" then return true end
  local succeeded, excluded = pcall(C_Container.GetBagSlotFlag, bagID, Enum.BagSlotFlags.ExcludeJunkSell)
  return not succeeded or excluded == true
end

function rules:Classify(bagID, slotID, suppliedInfo)
  local itemInfo=suppliedInfo
  if not itemInfo and C_Container and type(C_Container.GetContainerItemInfo)=="function" then
    local readable,value=pcall(C_Container.GetContainerItemInfo,bagID,slotID); if readable then itemInfo=value end
  end
  if not itemInfo or not itemInfo.itemID then return "ignore", "empty" end
  local itemID = itemInfo.itemID
  local bankDeposit = core.AutoBankDeposit
  if bankDeposit and bankDeposit.IsItemManaged and bankDeposit:IsItemManaged(itemID) then
    return "protect", "bank-managed"
  end
  local manual = junk:IsManualJunk(itemID)
  local static = getStaticInfo(itemInfo)
  local db = junk:GetDB()

  local matchReason
  if manual then
    matchReason = "manual"
  elseif itemInfo.hasNoValue then
    return "ignore", "no-value"
  elseif itemInfo.quality == Enum.ItemQuality.Poor and db.includeGreyItems then
    matchReason = "poor-quality"
  else
    if not static or not static.resolved then return nil, "unresolved" end
    if db.includeArtifactRelics and static.isArtifactRelic then
      matchReason = "artifact-relic"
    elseif db.itemLevelEnabled
      and static.isEquipment
      and type(static.itemLevel) == "number"
      and static.itemLevel > 0
      and static.itemLevel < db.itemLevelThreshold
      and type(static.quality) == "number"
      and static.quality <= db.itemLevelMaxQuality then
      matchReason = "item-level"
    else
      return "ignore", "not-junk"
    end
  end

  if itemInfo.hasNoValue then return "protect", "no-value", matchReason, static end
  if self:IsBagExcluded(bagID) then return "protect", "bag-excluded", matchReason, static end
  local location = getLocation(bagID, slotID)
  local refundable = safeItemBoolean(C_Item and C_Item.CanBeRefunded, location)
  if refundable == nil then return nil, "unresolved" end
  if refundable then return "protect", "refundable", matchReason, static end

  if db.protectEquipmentSets and isEquipmentSetItem(bagID, slotID) then
    return "protect", "equipment-set", matchReason, static
  end
  if not manual and static and static.isEquipment then
    local warbound = safeItemBoolean(C_Item and C_Item.IsBoundToAccountUntilEquip, location)
    if warbound == nil then return nil, "unresolved" end
    if warbound then return "protect", "warbound", matchReason, static end
    if matchReason ~= "poor-quality" and db.protectUnboundEquipment and itemInfo.isBound ~= true then
      return "protect", "unbound", matchReason, static
    end
  end
  return "sell", matchReason, matchReason, static
end

function rules:GetVendorPrice(itemInfo)
  local static = getStaticInfo(itemInfo)
  return static and static.sellPrice or nil
end

function rules:RequestItemData(itemID)
  if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID,itemID) end
end

function rules:InvalidateItemData(itemID)
  if not itemID then
    local hadEntries = next(staticCache) ~= nil
    if staticPolicy then staticPolicy:Clear() else wipe(staticCache) end
    wipe(staticCacheByItemID)
    return hadEntries
  end
  local links = staticCacheByItemID[itemID]
  if not links then return false end
  local snapshot={}; for link in pairs(links) do snapshot[#snapshot+1]=link end
  for _,link in ipairs(snapshot) do RemoveStatic(link) end
  staticCacheByItemID[itemID] = nil
  return true
end

function rules:InvalidatePendingItemData(itemID)
  if not itemID then return false end
  local links = staticCacheByItemID[itemID]
  if not links then return false end

  local removed = false
  for link in pairs(links) do
    local cached = staticCache[link]
    if cached and not cached.resolved then
      RemoveStatic(link)
      links[link] = nil
      removed = true
    end
  end
  if not next(links) then staticCacheByItemID[itemID] = nil end
  return removed
end

function rules:InvalidateEquipmentSets()
  equipmentSetsDirty = true
end

function rules:RefreshAll()
  if staticPolicy then staticPolicy:Clear() else wipe(staticCache) end
  wipe(staticCacheByItemID)
  equipmentSetsDirty = true
  if junk.RequestBaganatorRefresh then junk:RequestBaganatorRefresh() end
end
-- END FEATURE: WhatevrAutoJunkLoot_rules.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrMerchantRepair.lua
local _,core=...
local Repair={}
core.MerchantRepair=Repair
local visit
local Read=core.SafeCallValues
local function Money(value)
  return Read(C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetMoneyString,value) or (value.." copper")
end
local function Publish()
  if not visit or visit.reported or not visit.resolved or not visit.salesReady then return end
  visit.reported=true
  local parts={}
  if visit.sales and visit.sales~="" then parts[#parts+1]=visit.sales:gsub("%.$","") end
  if visit.message then parts[#parts+1]=visit.message end
  if #parts>0 and core.AutoJunkLoot:GetSetting("showSummary") then core:Print(table.concat(parts,"; ")..".","Merchant") end
end
function Repair:PublishSales(text)
  if not visit then return false end
  visit.sales=text; visit.salesReady=true; Publish(); return true
end
function Repair:EndVisit()
  if visit then visit.salesReady=true; Publish() end
  core:CancelDeferredOwner("merchantRepair"); visit=nil
end
function Repair:StartVisit()
  if visit then return end -- Repeated MERCHANT_SHOW is still the same visit.
  local session={salesReady=not core.AutoJunkLoot:GetSetting("autoSell"),resolved=true}
  visit=session
  if not core.AutoJunkLoot:GetSetting("autoRepair") or (InCombatLockdown and InCombatLockdown())
    or Read(CanMerchantRepair)~=true then Publish(); return end
  local cost,needed=Read(GetRepairAllCost)
  if type(cost)~="number" or cost<=0 or needed==false then Publish(); return end
  local personal=Read(GetMoney)
  local allowance,balance=Read(GetGuildBankWithdrawMoney),Read(GetGuildBankMoney)
  local guild=core.AutoJunkLoot:GetSetting("repairGuildFunds") and Read(CanGuildBankRepair)==true
    and type(allowance)=="number" and (allowance==-1 or allowance>=cost) and type(balance)=="number" and balance>=cost
  local attemptedPersonal=false
  local function Complete(message)
    if visit~=session then return end
    session.resolved=true; session.message=message; Publish()
  end
  local Attempt
  Attempt=function(useGuild)
    if not useGuild then
      personal=Read(GetMoney)
      if type(personal)~="number" or personal<cost then Complete("repair skipped: insufficient personal funds"); return end
      attemptedPersonal=true
    end
    local ok,result=core.SafeCall(RepairAllItems,useGuild==true)
    if not ok or result==false then
      if useGuild and not attemptedPersonal then Attempt(false) else Complete("repair unavailable") end
      return
    end
    local tries=0
    local function Verify()
      if visit~=session then return end
      local remaining=Read(GetRepairAllCost)
      if type(remaining)=="number" and remaining==0 then
        Complete("repaired for "..Money(cost)..(useGuild and " using guild funds" or " using personal funds"))
        return
      end
      tries=tries+1
      if tries<3 then core:Defer("merchantRepair.verify",0.1,Verify,"merchantRepair")
      elseif useGuild and not attemptedPersonal then Attempt(false)
      else Complete("repair could not be confirmed") end
    end
    Verify()
  end
  session.resolved=false
  Attempt(guild)
end
-- END FEATURE: WhatevrMerchantRepair.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoJunkLoot_seller.lua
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
-- END FEATURE: WhatevrAutoJunkLoot_seller.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoJunkLoot_ui.lua
local _, core = ...
local junk = core.AutoJunkLoot
local manager = core.InventoryManager
if not junk or not manager then return end

local merchantButton

local function FailureText(reason)
  return reason == "bank-managed"
    and "|cffff6060Item is managed on the Deposits or Restocking tab.|r"
    or "|cffff6060Enter a valid item ID or item link.|r"
end

local function CreatePage(parent)
  local page = CreateFrame("Frame", nil, parent)
  page.lists = {}
  local function Create(scope, title, note)
    return manager:CreateItemList(page, {
      title=title, note=note,
      emptyText=scope == "character" and "No character-only junk" or "No Warband junk",
      emptyHint="Add an item above or drag one into this list.",
      placeholder="Item ID or item link", dragHint="",
      quietRemove=true, removeText="Remove", feedbackDuration=2,
      getItems=function() return junk:GetList(scope) end,
      add=function(value)
        local itemID, duplicate, _, reason = junk:AddItem(value, scope)
        return itemID ~= nil and reason == nil, duplicate, reason, itemID
      end,
      remove=function(itemID) return junk:RemoveItem(itemID, scope) end,
      failureText=FailureText,
      successText=function(duplicate)
        return duplicate and "|cffffcc00Item is already on this list.|r"
          or "|cff80ff80Item marked as junk; the other junk assignment was removed.|r"
      end,
      externalRefresh=true,
    })
  end
  page.lists.warband = Create("warband", "Warband Junk", "Shared across your Warband.")
  page.lists.warband:SetPoint("TOPLEFT", 0, 0); page.lists.warband:SetPoint("BOTTOMRIGHT", page, "BOTTOM", -14, 0)
  page.lists.character = Create("character", function() return manager:GetCharacterListTitle("Junk") end, "Saved for this character only.")
  page.lists.character:ClearAllPoints(); page.lists.character:SetPoint("TOPLEFT", page, "TOP", 14, 0)
  page.lists.character:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
  function page:Refresh()
    self.lists.warband:Refresh()
    self.lists.character:Refresh()
  end
  function page:ContainsItem(itemID) return junk:IsManualJunk(itemID) end
  return page
end

manager:RegisterPage("junk", 10, CreatePage)

function junk:ShowExport(scope)
  if not manager:IsEnabled() then return end
  local label = scope == "warband" and "Warband Junk" or "Character Junk"
  manager:ShowExport({ title="Export " .. label, instructions="One item ID per line. Press Ctrl+C to copy the selected list.", text=self:ExportItems(scope) })
end

function junk:UpdateMerchantButton()
  if not MerchantFrame then return end
  if not manager:IsEnabled() then
    if merchantButton then merchantButton:Hide() end
    return
  end
  if not merchantButton then
    merchantButton = CreateFrame("Button", nil, MerchantFrame, "SharedButtonTemplate")
    merchantButton:SetSize(128, 32)
    merchantButton:SetText("Junk List")
    merchantButton:SetScript("OnClick", function() manager:Toggle("junk") end)
  end
  merchantButton:ClearAllPoints()
  local dropdown = MerchantFrame.FilterDropdown or MerchantFrameLootFilter
  if dropdown then merchantButton:SetPoint("RIGHT", dropdown, "LEFT", -8, 0)
  else merchantButton:SetPoint("TOPRIGHT", MerchantFrame, "TOPRIGHT", -292, -58) end
  merchantButton:SetShown(self:GetSetting("showMerchantButton"))
end
-- END FEATURE: WhatevrAutoJunkLoot_ui.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoJunkLoot_options.lua
local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel
local junk = core.AutoJunkLoot
if not junk then return end

local settingsRegistered = false

local function addButtonRow(category, data)
  core.SettingsHelpers:AddButtonRow(category, data)
end

local function initializeNumberRow(frame, data)
  if not frame.cbrHandles then frame.cbrHandles = Settings.CreateCallbackHandleContainer() end
  local controls = frame.autoJunkNumberControls
  if not controls then
    controls = {}
    frame.autoJunkNumberControls = controls
    controls.label = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    controls.label:SetPoint("LEFT", 16, 0)
    controls.edit = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    controls.edit:SetSize(92, 26)
    controls.edit:SetPoint("RIGHT", -22, 0)
    controls.edit:SetAutoFocus(false)
    controls.edit:SetNumeric(true)
    controls.edit:SetMaxLetters(9)
    controls.edit:SetScript("OnEscapePressed", function(self)
      self:SetText(tostring(junk:GetSetting("itemLevelThreshold")))
      self:ClearFocus()
    end)
    controls.edit:SetScript("OnEnterPressed", function(self)
      if junk:GetSetting("itemLevelEnabled")~=true then
        self:SetText(tostring(junk:GetSetting("itemLevelThreshold")));self:ClearFocus();return
      end
      local value = math.floor(tonumber(self:GetText()) or 0)
      if value < 1 then value = 1 end
      junk:SetSetting("itemLevelThreshold", value)
      self:SetText(tostring(value))
      self:ClearFocus()
      if junk.Rules then junk.Rules:RefreshAll() end
    end)
  end
  controls.label:Show()
  controls.edit:Show()
  controls.label:SetText(data.label)
  controls.edit:SetText(tostring(junk:GetSetting("itemLevelThreshold")))
  local enabled=junk:GetSetting("itemLevelEnabled")==true
  if controls.edit.SetEnabled then controls.edit:SetEnabled(enabled) end
  controls.edit:EnableMouse(enabled)
  if not enabled then controls.edit:ClearFocus() end
end

local function addNumberRow(category, label)
  local initializer = Settings.CreateElementInitializer("WhatevrOCD_AutoJunkNumberRowTemplate", { label = label })
  function initializer:GetExtent() return 38 end
  function initializer:InitFrame(frame) initializeNumberRow(frame, self:GetData()) end
  SettingsPanel:GetLayout(category):AddInitializer(initializer)
  return initializer
end

local function qualityLabel(quality)
  local label = _G["ITEM_QUALITY" .. quality .. "_DESC"] or tostring(quality)
  local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
  return color and color.hex and (color.hex .. label .. "|r") or label
end

function junk:RegisterSettings()
  if settingsRegistered then return true end
  if not core.SettingsHelpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox",
      "CreateDropdown", "CreateElementInitializer", "RegisterAddOnCategory"
    )
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return false
  end
  local parentCategory = core.InventoryManager and core.InventoryManager:GetSettingsCategory()
  if not parentCategory then return false end

  local category = Settings.RegisterVerticalLayoutSubcategory(parentCategory, "Junk")

  local function settingChanged()
    if junk.Rules then junk.Rules:RefreshAll() end
  end

  local function addCheckbox(id, label, key, defaultValue, tooltip, callback)
    return core.SettingsHelpers:AddCheckbox(
      category, id, label, defaultValue,
      function() return junk:GetSetting(key) == true end,
      function(value)
        junk:SetSetting(key, value == true)
        settingChanged()
        if callback then callback() end
      end,
      tooltip
    )
  end

  core.SettingsHelpers:AddHeader(category, "General")
  addCheckbox("WHATEVROCD_MERCHANT_REPAIR", "Automatically Repair", "autoRepair", true,
    "Repairs once per merchant visit and combines the result with the junk-sale summary.")
  addCheckbox("WHATEVROCD_MERCHANT_GUILD_REPAIR", "Prefer Guild Repair Funds", "repairGuildFunds", true,
    "Uses guild funds when the balance and allowance cover the repair; otherwise uses personal gold.")
  addCheckbox(
    "WHATEVROCD_JUNK_AUTO_SELL", "Auto Sell Marked Junk", "autoSell", true,
    "Automatically sells items selected by these rules when you visit a merchant."
  )
  addCheckbox(
    "WHATEVROCD_JUNK_SUMMARY", "Show Chat Summary", "showSummary", true,
    "Reports confirmed sales and meaningful reasons that matching items were protected."
  )
  addCheckbox(
    "WHATEVROCD_JUNK_ARTIFACT_RELICS", "Include Artifact Relics", "includeArtifactRelics", true,
    "Automatically includes artifact relic gems unless another protection applies."
  )
  addCheckbox(
    "WHATEVROCD_JUNK_GREY_ITEMS", "Include Grey Items", "includeGreyItems", true,
    "Automatically includes poor-quality items unless another protection applies."
  )
  addCheckbox(
    "WHATEVROCD_JUNK_EQUIPMENT_SETS", "Exclude Equipment Sets", "protectEquipmentSets", true,
    "Never automatically sells an item assigned to an equipment set."
  )
  addCheckbox(
    "WHATEVROCD_JUNK_UNBOUND", "Exclude Unbound Equipment", "protectUnboundEquipment", true,
    "Protects ordinary unbound equipment selected by automatic rules. Manual junk and grey items are unaffected."
  )
  addCheckbox(
    "WHATEVROCD_JUNK_MERCHANT_BUTTON", "Add Button to Merchants", "showMerchantButton", true,
    "Adds an Inventory Manager button beside the merchant filter.",
    function() junk:UpdateMerchantButton() end
  )

  core.SettingsHelpers:AddHeader(category, "Mass Auto Include")
  local massInclude=addCheckbox(
    "WHATEVROCD_JUNK_ITEM_LEVEL_ENABLED", "Enable Mass Auto Include", "itemLevelEnabled", false,
    "Automatically includes equipment below the configured item level and at or below the selected rarity."
  )
  local threshold=addNumberRow(category, "Include Below Item Level")

  local raritySetting = core.SettingsHelpers:RegisterProxy(
    category,
    "WHATEVROCD_JUNK_MAX_RARITY",
    Settings.VarType.Number,
    "Maximum Rarity",
    Enum and Enum.ItemQuality and Enum.ItemQuality.Uncommon or 2,
    function() return junk:GetSetting("itemLevelMaxQuality") end,
    function(value)
      junk:SetSetting("itemLevelMaxQuality", math.floor(tonumber(value) or 2))
      settingChanged()
    end
  )
  local rarity=Settings.CreateDropdown(category, raritySetting, function()
    local options = Settings.CreateControlTextContainer()
    for quality = 0, 5 do options:Add(quality, qualityLabel(quality)) end
    return options:GetData()
  end, "Highest rarity included by Mass Auto Include.")
  for _,child in ipairs({threshold,rarity}) do
    if child and massInclude then child:SetParentInitializer(massInclude,function() return junk:GetSetting("itemLevelEnabled")==true end) end
  end

  core.SettingsHelpers:AddHeader(category, "Manage Lists")
  addButtonRow(category, {
    leftText = "Export Warband List",
    leftCallback = function() junk:ShowExport("warband") end,
    rightText = "Export Character List",
    rightCallback = function() junk:ShowExport("character") end,
  })
  Settings.RegisterAddOnCategory(category)
  settingsRegistered = true
  return true
end
-- END FEATURE: WhatevrAutoJunkLoot_options.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoJunkLoot.lua
local _, core = ...
local junk = core.AutoJunkLoot
if not junk or not junk.Rules or not junk.Seller then return end

local eventFrame = CreateFrame("Frame")
local runtimeEnabled = false

local function onEventUnsafe(self, event, ...)
  if event == "ADDON_LOADED" then
    local loadedAddon = ...
    if loadedAddon == "Baganator" and junk:RegisterBaganatorPlugin() then
      self:UnregisterEvent("ADDON_LOADED")
      junk:RequestBaganatorRefresh()
    end
    return
  end

  if event == "MERCHANT_SHOW" then
    if core.MerchantRepair then core.MerchantRepair:StartVisit() end
    junk:UpdateMerchantButton()
    if not InCombatLockdown() then junk.Seller:ScheduleStart() end
  elseif event == "MERCHANT_CLOSED" or event == "PLAYER_REGEN_DISABLED" then
    if core.MerchantRepair then core.MerchantRepair:EndVisit() end
    junk.Seller:Cancel()
  elseif event == "BAG_UPDATE_DELAYED" or event == "ITEM_UNLOCKED" then
    junk.Seller:CheckPending()
    if event == "BAG_UPDATE_DELAYED" and not junk.Seller:IsActive() then
      junk.Rules:InvalidateEquipmentSets()
    end
  elseif event == "EQUIPMENT_SETS_CHANGED" then
    junk.Rules:InvalidateEquipmentSets()
    junk:RequestBaganatorRefresh()
  elseif event == "BAG_SLOT_FLAGS_UPDATED" then
    junk:RequestBaganatorRefresh()
  elseif event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
    local itemID, succeeded = ...
    if succeeded == false then return end
    local relevant = junk.Rules:InvalidatePendingItemData(itemID)
    relevant = junk.Seller:OnItemData(itemID) or relevant
    if relevant then junk:RequestBaganatorRefresh() end
  end
end

local function onEvent(frame,event,...)
  local arguments={ n=select("#",...), ... }
  core:RunProtected("autoJunk.event." .. tostring(event),"Auto Junk event '" .. tostring(event) .. "'",function()
    onEventUnsafe(frame,event,(unpack or table.unpack)(arguments,1,arguments.n))
  end)
end

local function enableRuntime()
  if runtimeEnabled then return end
  runtimeEnabled = true
  junk.enabled = true
  eventFrame:RegisterEvent("MERCHANT_SHOW")
  eventFrame:RegisterEvent("MERCHANT_CLOSED")
  eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
  eventFrame:RegisterEvent("ITEM_UNLOCKED")
  eventFrame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
  eventFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  eventFrame:RegisterEvent("EQUIPMENT_SETS_CHANGED")
  eventFrame:RegisterEvent("BAG_SLOT_FLAGS_UPDATED")
  eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
  if not junk:RegisterBaganatorPlugin() then eventFrame:RegisterEvent("ADDON_LOADED") end
  eventFrame:SetScript("OnEvent", onEvent)
end

local function disableRuntime()
  if not runtimeEnabled then return end
  runtimeEnabled = false
  junk.enabled = false
  if core.MerchantRepair then core.MerchantRepair:EndVisit() end
  junk.Seller:Cancel()
  eventFrame:UnregisterAllEvents()
  eventFrame:SetScript("OnEvent", nil)
  junk:RequestBaganatorRefresh()
end

function junk:EnableIntegration()
  junk:InitializeStore()
  enableRuntime()
end

function junk:DisableIntegration()
  disableRuntime()
  junk:UpdateMerchantButton()
end

-- Baganator integration shares the junk feature lifecycle.
do
  local pluginID = "whatevrocd_auto_junk_loot"
  local registered = false

  local function ClassifyForBaganator(bagID, slotID)
    if not junk.enabled then return false end
    local succeeded, decision = core:RunProtected("baganator.junkClassification",
      "Baganator junk classification", function() return junk.Rules:Classify(bagID, slotID) end)
    return succeeded and decision == "sell" or false
  end

  function junk:RegisterBaganatorPlugin()
    if registered then return true end
    if not Baganator or not Baganator.API or type(Baganator.API.RegisterJunkPlugin) ~= "function" then
      return false
    end
    registered = pcall(Baganator.API.RegisterJunkPlugin, "WhatevrOCD Auto Junk Loot", pluginID, ClassifyForBaganator)
    return registered
  end

  function junk:RequestBaganatorRefresh()
    if registered and core.RequestBaganatorRefresh then core:RequestBaganatorRefresh() end
  end
end
-- END FEATURE: WhatevrAutoJunkLoot.lua
  end
  InitializeFeature(...)
end
