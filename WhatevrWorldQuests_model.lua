local _, core = ...

local worldQuests = core.worldQuests or {}
core.worldQuests = worldQuests

local Model = {}
worldQuests.Model = Model

local MAX_TIME = math.huge
local ITEM_TEXTURE_COORDS = { 0.08, 0.92, 0.08, 0.92 }
local MONEY_TEXTURE_COORDS = { 0, 0.25, 0, 1 }
local MONEY_TEXTURE = [[Interface\MoneyFrame\UI-MoneyIcons]]

local QUALITY_OFFSETS = {
  [Enum.WorldQuestQuality.Common] = 0,
  [Enum.WorldQuestQuality.Rare] = 3,
  [Enum.WorldQuestQuality.Epic] = 10,
}

local candidateMaps = {}
local preloadRequested = {}
local itemLevels = {}
local pendingItems = {}
local policies={}
if core.CachePolicies then
  policies.maps=core.CachePolicies:Register("quests.maps",candidateMaps,128)
  policies.preloads=core.CachePolicies:Register("quests.preloads",preloadRequested,2048)
  policies.levels=core.CachePolicies:Register("quests.itemLevels",itemLevels,2048)
  policies.pending=core.CachePolicies:Register("quests.pendingItems",pendingItems,256,function() return true end)
end
local function ReadCache(policy,entries,key) if policy then return policy:Get(key) end return entries[key] end
local function StoreCache(policy,entries,key,value) if policy then return policy:Set(key,value) end entries[key]=value; return true end
local function RemoveCached(policy,entries,key) if policy then policy:Remove(key) else entries[key]=nil end end

local SafeCall = assert(core.SafeCallValues, "WhatevrOCD safe value helpers must load first")

local SafeField = assert(core.SafeFieldValue, "WhatevrOCD safe value helpers must load first")

local function IsBroadWorldMap(mapInfo)
  if not mapInfo or not Enum or not Enum.UIMapType then return false end
  local mapType = SafeField(mapInfo, "mapType")
  return mapType == Enum.UIMapType.Cosmic or mapType == Enum.UIMapType.World
end

local function IsQuestBearingMap(mapInfo)
  if not mapInfo or not Enum or not Enum.UIMapType then return true end
  local mapType = SafeField(mapInfo, "mapType")
  return mapType == Enum.UIMapType.Continent or mapType == Enum.UIMapType.Zone
end

function Model:GetCandidateMaps(displayMapID)
  if not displayMapID then return {} end
  local cached=ReadCache(policies.maps,candidateMaps,displayMapID)
  if cached then return cached end

  local result = { displayMapID }
  local added = { [displayMapID] = true }
  local mapInfo = C_Map and SafeCall(C_Map.GetMapInfo, displayMapID)

  -- Recursing from Cosmic or World maps would scan nearly the entire game.
  -- Continent and zone descendants are bounded and describe expansion maps
  -- without maintaining a list that must be updated every patch.
  if C_Map and C_Map.GetMapChildrenInfo and not IsBroadWorldMap(mapInfo) then
    local children = SafeCall(C_Map.GetMapChildrenInfo, displayMapID, nil, true) or {}
    for _, childInfo in ipairs(children) do
      local mapID = SafeField(childInfo, "mapID")
      if mapID and not added[mapID] and IsQuestBearingMap(childInfo) then
        added[mapID] = true
        result[#result + 1] = mapID
      end
    end
  end

  table.sort(result)
  StoreCache(policies.maps,candidateMaps,displayMapID,result)
  return result
end

local function RequestQuestData(questID)
  if InCombatLockdown and InCombatLockdown() then return end
  if C_QuestLog and C_QuestLog.RequestLoadQuestByID then
    SafeCall(C_QuestLog.RequestLoadQuestByID, questID)
  end
end

local function RequestRewardData(questID)
  if preloadRequested[questID] then return end
  if InCombatLockdown and InCombatLockdown() then return end
  if C_TaskQuest and C_TaskQuest.RequestPreloadRewardData then
    local succeeded = pcall(C_TaskQuest.RequestPreloadRewardData, questID)
    if succeeded then StoreCache(policies.preloads,preloadRequested,questID,true) end
  end
end

local function IsEquippableReward(itemID)
  if not itemID or not C_Item then return false end
  local inventoryType = C_Item.GetItemInventoryTypeByID and SafeCall(C_Item.GetItemInventoryTypeByID, itemID)
  if inventoryType and inventoryType ~= Enum.InventoryType.IndexNonEquipType then
    return true
  end

  local _, _, _, _, _, classID, subclassID = SafeCall(C_Item.GetItemInfoInstant, itemID)
  return classID == Enum.ItemClass.Gem and subclassID == Enum.ItemGemSubclass.Artifactrelic
end

local function RequestItemData(itemID)
  if not itemID or pendingItems[itemID] then return end
  if C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
    if not StoreCache(policies.pending,pendingItems,itemID,true) then return end
    if not pcall(C_Item.RequestLoadItemDataByID, itemID) then RemoveCached(policies.pending,pendingItems,itemID) end
  end
end

local function GetRewardItemLevel(questID, rewardIndex, itemID, equippable)
  if not equippable then return nil end
  local key = string.format("%d:%d:%d", questID, rewardIndex, itemID)
  local cached=ReadCache(policies.levels,itemLevels,key)
  if cached~=nil then return cached or nil end

  local link = SafeCall(GetQuestLogItemLink, "reward", rewardIndex, questID)
  local level = link and SafeCall(C_Item.GetDetailedItemLevelInfo, link)
  if level then
    StoreCache(policies.levels,itemLevels,key,level)
  else
    RequestItemData(itemID)
  end
  return level
end

local function GetQualityColor(quality)
  local color = quality and BAG_ITEM_QUALITY_COLORS and BAG_ITEM_QUALITY_COLORS[quality]
  if color then return color.r, color.g, color.b end
  return 1, 1, 1
end

local function AddItemRewards(rewards, questID)
  local count = SafeCall(GetNumQuestLogRewards, questID) or 0
  local pending = false
  for index = 1, count do
    local name, texture, quantity, quality, _, itemID = SafeCall(GetQuestLogRewardInfo, index, questID)
    if name and texture then
      local equippable = IsEquippableReward(itemID)
      local itemLevel = GetRewardItemLevel(questID, index, itemID, equippable)
      local r, g, b = GetQualityColor(quality)
      rewards[#rewards + 1] = {
        kind = "item",
        priority = equippable and 1 or 2,
        sourceIndex = index,
        texture = texture,
        textureCoords = ITEM_TEXTURE_COORDS,
        quantity = quantity or 1,
        text = itemLevel or ((quantity or 0) > 1 and quantity or nil),
        r = r, g = g, b = b,
        name = name,
      }
    else
      pending = true
      RequestItemData(itemID)
    end
  end
  return pending
end

local function AddCurrencyRewards(rewards, questID)
  local currencies = SafeCall(C_QuestLog.GetQuestRewardCurrencies, questID) or {}
  for index, currency in ipairs(currencies) do
    local texture = SafeField(currency, "texture")
    local amount = SafeField(currency, "totalRewardAmount")
    if texture and type(amount) == "number" and amount > 0 then
      rewards[#rewards + 1] = {
        kind = "currency",
        priority = 3,
        sourceIndex = index,
        texture = texture,
        textureCoords = ITEM_TEXTURE_COORDS,
        quantity = amount,
        text = amount,
        r = 1, g = 1, b = 1,
        name = SafeField(currency, "name"),
      }
    end
  end
end

local function AddMoneyReward(rewards, questID)
  local money = SafeCall(GetQuestLogRewardMoney, questID) or 0
  if money <= 0 then return end
  rewards[#rewards + 1] = {
    kind = "money",
    priority = 4,
    sourceIndex = 1,
    texture = MONEY_TEXTURE,
    textureCoords = MONEY_TEXTURE_COORDS,
    text = BreakUpLargeNumbers(math.max(1, math.floor(money / COPPER_PER_GOLD))),
    r = 1, g = 1, b = 1,
    money = money,
  }
end

local function BuildReward(questID)
  RequestRewardData(questID)

  local rewards = {}
  local pending = AddItemRewards(rewards, questID)
  AddCurrencyRewards(rewards, questID)
  AddMoneyReward(rewards, questID)

  table.sort(rewards, function(left, right)
    if left.priority ~= right.priority then return left.priority < right.priority end
    if left.sourceIndex ~= right.sourceIndex then return left.sourceIndex < right.sourceIndex end
    return (left.name or left.kind) < (right.name or right.kind)
  end)

  return rewards[1], rewards, pending or #rewards == 0
end

local function GetQuestColor(questID, tagInfo, hovered)
  if SafeCall(C_QuestLog.QuestContainsFirstTimeRepBonusForPlayer, questID) == true then
    if hovered and QUEST_REWARD_CONTEXT_FONT_COLOR then
      local color = QUEST_REWARD_CONTEXT_FONT_COLOR
      return color.r, color.g, color.b
    end
    return 1, 0.82, 0
  end

  local offset = QUALITY_OFFSETS[SafeField(tagInfo, "quality")] or 0
  local level = SafeCall(UnitLevel, "player") or 1
  local color = SafeCall(GetQuestDifficultyColor, level + offset)
  return SafeField(color, "r") or 1, SafeField(color, "g") or 1, SafeField(color, "b") or 1
end

local function SetSortKeys(entry)
  local minutes = entry.timeLeftMinutes
  entry.expiringRank = minutes and minutes > 0 and minutes <= WORLD_QUESTS_TIME_LOW_MINUTES and 0 or 1
  entry.timeBucket = minutes and minutes > 0 and math.floor(minutes / 5) or MAX_TIME
  entry.sortTitle = string.lower(entry.title or "")
end

local function CompareEntries(left, right)
  if left.expiringRank ~= right.expiringRank then return left.expiringRank < right.expiringRank end
  if left.timeBucket ~= right.timeBucket then return left.timeBucket < right.timeBucket end
  if left.sortTitle ~= right.sortTitle then return left.sortTitle < right.sortTitle end
  return left.questID < right.questID
end

local function BuildEntry(info, queryMapID, searchText, adapter)
  local questID = SafeField(info, "questID")
  if not questID then return nil end

  if type(HaveQuestData) == "function" and SafeCall(HaveQuestData, questID) ~= true then
    RequestQuestData(questID)
    return nil
  end
  if type(QuestUtils_IsQuestWorldQuest) == "function" and SafeCall(QuestUtils_IsQuestWorldQuest, questID) ~= true then
    return nil
  end
  if adapter and SafeCall(adapter.PassesFilters, adapter, info) ~= true then return nil end

  local title = SafeCall(C_TaskQuest.GetQuestInfoByQuestID, questID)
  local tagInfo = SafeCall(C_QuestLog.GetQuestTagInfo, questID)
  if not title or not tagInfo then
    RequestQuestData(questID)
    return nil
  end
  if searchText ~= "" and not string.find(string.lower(title), searchText, 1, true) then return nil end

  local timeLeftMinutes = SafeCall(C_TaskQuest.GetQuestTimeLeftMinutes, questID)
  if timeLeftMinutes and timeLeftMinutes <= 0 then return nil end

  local reward, rewards, rewardPending = BuildReward(questID)
  local r, g, b = GetQuestColor(questID, tagInfo, false)
  local hoverR, hoverG, hoverB = GetQuestColor(questID, tagInfo, true)
  local entry = {
    questID = questID,
    mapID = SafeField(info, "mapID") or queryMapID,
    x = SafeField(info, "x"),
    y = SafeField(info, "y"),
    numObjectives = SafeField(info, "numObjectives"),
    inProgress = SafeField(info, "inProgress") == true,
    title = title,
    tagInfo = tagInfo,
    timeLeftMinutes = timeLeftMinutes,
    reward = reward,
    rewards = rewards,
    rewardPending = rewardPending,
    tracked = adapter and SafeCall(adapter.IsTracked, adapter, questID) == true or false,
    r = r, g = g, b = b,
    hoverR = hoverR, hoverG = hoverG, hoverB = hoverB,
  }
  SetSortKeys(entry)
  return entry
end

function Model:Collect(displayMapID, searchText, adapter)
  searchText = string.lower(searchText or "")
  local entries = {}
  local byQuestID = {}
  local seenQuestIDs = {}

  for _, queryMapID in ipairs(self:GetCandidateMaps(displayMapID)) do
    local quests = SafeCall(C_TaskQuest.GetQuestsOnMap, queryMapID) or {}
    for _, info in ipairs(quests) do
      local questID = SafeField(info, "questID")
      if questID and not seenQuestIDs[questID] then
        seenQuestIDs[questID] = true
        local entry = BuildEntry(info, queryMapID, searchText, adapter)
        if entry then
          byQuestID[questID] = entry
          entries[#entries + 1] = entry
        end
      end
    end
  end

  table.sort(entries, CompareEntries)
  return entries, byQuestID
end

function Model:RefreshTracking(entries, adapter)
  for _, entry in ipairs(entries) do
    entry.tracked = SafeCall(adapter.IsTracked, adapter, entry.questID) == true
  end
end

function Model:RefreshTimes(entries)
  local previousOrder = {}
  for index, entry in ipairs(entries) do
    previousOrder[index] = entry.questID
    local minutes = SafeCall(C_TaskQuest.GetQuestTimeLeftMinutes, entry.questID)
    entry.timeLeftMinutes = minutes
    SetSortKeys(entry)
  end

  for index = #entries, 1, -1 do
    local minutes = entries[index].timeLeftMinutes
    if minutes and minutes <= 0 then
      table.remove(entries, index)
    end
  end
  table.sort(entries, CompareEntries)

  local orderChanged = #previousOrder ~= #entries
  if not orderChanged then
    for index, entry in ipairs(entries) do
      if previousOrder[index] ~= entry.questID then
        orderChanged = true
        break
      end
    end
  end
  return orderChanged
end

function Model:InvalidateQuest(questID)
  if questID then
    RemoveCached(policies.preloads,preloadRequested,questID)
    for key in pairs(itemLevels) do
      if string.find(key, "^" .. questID .. ":") then RemoveCached(policies.levels,itemLevels,key) end
    end
  end
end

function Model:ConsumePendingItem(itemID)
  if not itemID or not pendingItems[itemID] then return false end
  RemoveCached(policies.pending,pendingItems,itemID)
  for key in pairs(itemLevels) do
    if string.find(key, ":" .. itemID .. "$") then RemoveCached(policies.levels,itemLevels,key) end
  end
  return true
end

function Model:ClearVolatileCaches()
  if policies.maps then
    for _,policy in pairs(policies) do policy:Clear() end
    return
  end
  wipe(candidateMaps)
  wipe(preloadRequested)
  wipe(itemLevels)
  wipe(pendingItems)
end
