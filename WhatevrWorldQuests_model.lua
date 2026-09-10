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
local IsSecretValue = issecretvalue or function() return false end

local function SafeCall(func, ...)
  if type(func) ~= "function" then return nil end
  local succeeded, first, second, third, fourth, fifth, sixth, seventh, eighth = pcall(func, ...)
  if not succeeded
    or IsSecretValue(first) or IsSecretValue(second) or IsSecretValue(third) or IsSecretValue(fourth)
    or IsSecretValue(fifth) or IsSecretValue(sixth) or IsSecretValue(seventh) or IsSecretValue(eighth) then
    return nil
  end
  return first, second, third, fourth, fifth, sixth, seventh, eighth
end

local function SafeField(value, key)
  if (type(value) ~= "table" and type(value) ~= "userdata") or IsSecretValue(value) then return nil end
  return SafeCall(function() return value[key] end)
end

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
  if candidateMaps[displayMapID] then return candidateMaps[displayMapID] end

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
  candidateMaps[displayMapID] = result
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
    if succeeded then preloadRequested[questID] = true end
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

local function GetRewardItemLevel(questID, rewardIndex, itemID)
  if not IsEquippableReward(itemID) then return nil end
  local key = string.format("%d:%d:%d", questID, rewardIndex, itemID)
  if itemLevels[key] ~= nil then return itemLevels[key] or nil end

  local link = SafeCall(GetQuestLogItemLink, "reward", rewardIndex, questID)
  local level = link and SafeCall(C_Item.GetDetailedItemLevelInfo, link)
  if level then
    itemLevels[key] = level
  else
    pendingItems[itemID] = true
    if C_Item.RequestLoadItemDataByID then SafeCall(C_Item.RequestLoadItemDataByID, itemID) end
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
      local itemLevel = GetRewardItemLevel(questID, index, itemID)
      local r, g, b = GetQualityColor(quality)
      rewards[#rewards + 1] = {
        kind = "item",
        priority = equippable and 1 or 2,
        sourceIndex = index,
        texture = texture,
        textureCoords = ITEM_TEXTURE_COORDS,
        text = itemLevel or ((quantity or 0) > 1 and quantity or nil),
        r = r, g = g, b = b,
        name = name,
      }
    else
      pending = true
      if itemID and C_Item and C_Item.RequestLoadItemDataByID then
        pendingItems[itemID] = true
        SafeCall(C_Item.RequestLoadItemDataByID, itemID)
      end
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

  local primary = rewards[1]
  if primary then
    primary.additionalCount = #rewards - 1
    local primaryText = primary.text and tostring(primary.text) or ""
    if primary.additionalCount > 0 then
      primary.displayText = primaryText ~= ""
        and string.format("%s +%d", primaryText, primary.additionalCount)
        or string.format("+%d", primary.additionalCount)
    else
      primary.displayText = primaryText
    end
  end

  return primary, rewards, pending or #rewards == 0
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

  for _, queryMapID in ipairs(self:GetCandidateMaps(displayMapID)) do
    local quests = SafeCall(C_TaskQuest.GetQuestsOnMap, queryMapID) or {}
    for _, info in ipairs(quests) do
      local questID = SafeField(info, "questID")
      if questID and not byQuestID[questID] then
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
    preloadRequested[questID] = nil
    for key in pairs(itemLevels) do
      if string.find(key, "^" .. questID .. ":") then itemLevels[key] = nil end
    end
  end
end

function Model:ConsumePendingItem(itemID)
  if not itemID or not pendingItems[itemID] then return false end
  pendingItems[itemID] = nil
  for key in pairs(itemLevels) do
    if string.find(key, ":" .. itemID .. "$") then itemLevels[key] = nil end
  end
  return true
end

function Model:ClearVolatileCaches()
  wipe(candidateMaps)
  wipe(preloadRequested)
  wipe(itemLevels)
  wipe(pendingItems)
end
