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
