-- Discover world quests and render addon-owned map rows, rewards, and tracking controls.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrWorldQuests_model.lua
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

  -- Start expansion discovery at continents and zones. Descending from a
  -- Cosmic or World map would expand the scan across unrelated content.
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
-- END FEATURE: WhatevrWorldQuests_model.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrWorldQuests_ui.lua
local _, core = ...

local worldQuests = core.worldQuests or {}
core.worldQuests = worldQuests

local Adapter = {}
worldQuests.Adapter = Adapter

-- Lay out addon rows from addon-owned dimensions. Reading the protected
-- QuestScrollFrame.Contents dimensions can taint the native map canvas.
local QUEST_ROW_WIDTH = 300

local attached = false
local callbacks
local hookFlags = {}
local hiddenEmptyMessages = {}

local function DispatchCallback(id, field)
  local callback = callbacks and callbacks[field]
  if type(callback) ~= "function" then return end
  core:RunProtected("worldQuests.callback." .. id, "World Quest callback '" .. id .. "'", callback)
end

local function OnQuestLogUpdate()
  -- Replace the saved message visibility after Blizzard recomputes it, so
  -- removing addon rows restores the latest empty/search state.
  wipe(hiddenEmptyMessages)
  DispatchCallback("questLogUpdate", "onQuestLogUpdate")
end

local function OnQuestMapShow()
  DispatchCallback("show", "onShow")
end

local function OnQuestMapHide()
  DispatchCallback("hide", "onHide")
end

local function OnQuestContentsSizeChanged()
  DispatchCallback("sizeChanged", "onSizeChanged")
end

local function InstallHook(id, target, event, callback)
  if hookFlags[id] then return true end
  if not target or type(target.HookScript) ~= "function" then return false end
  local succeeded = pcall(target.HookScript, target, event, callback)
  if succeeded then hookFlags[id] = true end
  return succeeded
end

function Adapter:IsReady()
  return QuestScrollFrame
    and QuestScrollFrame.Contents
    and QuestMapFrame
    and type(QuestLogQuests_Update) == "function"
end

function Adapter:IsVisible()
  return self:IsReady() and QuestMapFrame:IsVisible() and QuestScrollFrame:IsVisible()
end

function Adapter:GetDisplayMapID()
  if not self:IsReady() then return nil end
  local owner = QuestMapFrame:GetParent()
  return owner and owner.GetMapID and owner:GetMapID() or nil
end

function Adapter:GetSearchText()
  local searchBox = self:IsReady() and QuestScrollFrame.SearchBox
  return searchBox and searchBox.GetText and searchBox:GetText() or ""
end

function Adapter:PassesFilters(info)
  if type(WorldMap_DoesWorldQuestInfoPassFilters) ~= "function" then return true end
  return WorldMap_DoesWorldQuestInfoPassFilters(info) == true
end

function Adapter:IsTracked(questID)
  if type(WorldMap_IsWorldQuestEffectivelyTracked) == "function" then
    return WorldMap_IsWorldQuestEffectivelyTracked(questID) == true
  end
  return C_QuestLog.GetQuestWatchType(questID) ~= nil
end

function Adapter:GetContents()
  return self:IsReady() and QuestScrollFrame.Contents or nil
end

function Adapter:GetInsertionLayoutIndex()
  local base = 10000
  local earliestLayoutIndex
  local pool = QuestScrollFrame and QuestScrollFrame.headerFramePool
  if pool and pool.EnumerateActive then
    for questHeader in pool:EnumerateActive() do
      local layoutIndex = questHeader and questHeader.layoutIndex
      if layoutIndex and (not earliestLayoutIndex or layoutIndex < earliestLayoutIndex) then
        earliestLayoutIndex = layoutIndex
      end
    end
  end
  if earliestLayoutIndex then return earliestLayoutIndex - 0.999 end

  local storyHeader = QuestScrollFrame
    and QuestScrollFrame.Contents
    and QuestScrollFrame.Contents.StoryHeader
  local mapID = self:GetDisplayMapID()
  if storyHeader and storyHeader.layoutIndex and mapID and C_QuestLog.GetZoneStoryInfo(mapID) then
    return storyHeader.layoutIndex + 0.001
  end
  return base
end

function Adapter:RequestLayout()
  local contents = self:GetContents()
  if not contents or not contents.Layout then return end

  local scrollOffset = QuestScrollFrame.GetVerticalScroll and QuestScrollFrame:GetVerticalScroll()
  contents:Layout()
  if scrollOffset and QuestScrollFrame.SetVerticalScroll then
    local scrollRange = QuestScrollFrame.GetVerticalScrollRange
      and QuestScrollFrame:GetVerticalScrollRange()
      or scrollOffset
    QuestScrollFrame:SetVerticalScroll(math.min(scrollOffset, scrollRange))
  end
end

function Adapter:HideEmptyMessages()
  for _, key in ipairs({ "EmptyText", "NoSearchResultsText" }) do
    local message = QuestScrollFrame[key]
    if message and message:IsShown() then
      hiddenEmptyMessages[message] = true
      message:Hide()
    end
  end
end

function Adapter:ShowTooltip(row)
  local entry = row and row.whatevrEntry
  if not entry or not GameTooltip then return end

  -- Build quest and reward tooltips from addon data. Sending addon row fields
  -- through the native widget builder can taint containers later reused by map POIs.
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(entry.title or "World Quest", 1, 1, 1)
  local succeeded, _, factionID = core.SafeCall(C_TaskQuest and C_TaskQuest.GetQuestInfoByQuestID, entry.questID)
  if succeeded and factionID then
    local readable, faction = core.SafeCall(C_Reputation and C_Reputation.GetFactionDataByID, factionID)
    local nameReadable, name = core.SafeField(readable and faction, "name")
    if nameReadable and type(name) == "string" and name ~= "" then
      GameTooltip:AddLine(name, 1, 0.82, 0, true)
    end
  end
  if entry.timeLeftMinutes and entry.timeLeftMinutes > 0 then
    local readable, timeText = core.SafeCall(SecondsToTime, entry.timeLeftMinutes * 60)
    if readable and type(timeText) == "string" then
      GameTooltip:AddLine("|cffffff00" .. (TIME_LEFT or "Time Left:") .. "|r " .. timeText, 1, 1, 1, true)
    end
  end
  local readable, objectives = core.SafeCall(C_QuestLog and C_QuestLog.GetQuestObjectives, entry.questID)
  if readable and type(objectives) == "table" then
    for _, objective in ipairs(objectives) do
      local textReadable, text = core.SafeField(objective, "text")
      local finishedReadable, finished = core.SafeField(objective, "finished")
      if textReadable and type(text) == "string" and text ~= "" then
        local color = finishedReadable and finished and 0.5 or 1
        GameTooltip:AddLine("- " .. text, color, color, color, true)
      end
    end
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(REWARDS or "Rewards", 1, 0.82, 0)
  local shown = false
  -- List currency and reputation rewards before item rewards.
  for _, kind in ipairs({"currency", "item", "money"}) do
    for _, reward in ipairs(entry.rewards or {}) do
      if reward.kind == kind then
        local label = reward.name
        if kind == "money" then
          local formatted, moneyText = core.SafeCall(C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString, reward.money or 0)
          label = formatted and moneyText or ((reward.text or "0") .. " gold")
        elseif label then
          local quantity = reward.quantity or 1
          local amount = type(BreakUpLargeNumbers) == "function" and BreakUpLargeNumbers(quantity) or tostring(quantity)
          if kind == "item" then
            label = string.format("|cff%02x%02x%02x%s|r",
              math.floor((reward.r or 1) * 255 + 0.5),
              math.floor((reward.g or 1) * 255 + 0.5),
              math.floor((reward.b or 1) * 255 + 0.5), label)
          end
          label = amount .. " " .. label
          if reward.texture then label = string.format("|T%s:20:20:0:0|t %s", tostring(reward.texture), label) end
        end
        if label then
          GameTooltip:AddLine(label, 1, 1, 1, true)
          shown = true
        end
      end
    end
  end
  if not shown then GameTooltip:AddLine("Reward information is loading.", 1, 1, 1, true) end
  GameTooltip:Show()
end

function Adapter:HideTooltip(row)
  if GameTooltip and GameTooltip:GetOwner() == row then GameTooltip:Hide() end
end

function Adapter:TryInsertModifiedQuestLink(questID)
  return type(ChatEdit_TryInsertQuestLinkForQuestID) == "function"
    and ChatEdit_TryInsertQuestLinkForQuestID(questID) == true
end

function Adapter:InsertQuestLink(questID)
  if self:TryInsertModifiedQuestLink(questID) then return end
  local link = type(GetQuestLink) == "function" and GetQuestLink(questID)
  if not link then return end
  if type(ChatEdit_InsertLink) == "function" and ChatEdit_InsertLink(link) then return end
  if type(ChatFrame_OpenChat) == "function" then ChatFrame_OpenChat(link) end
end

function Adapter:ShowQuestOnMap(entry)
  if not entry.mapID or not C_Map or type(C_Map.OpenWorldMap) ~= "function" then return end
  if InCombatLockdown and InCombatLockdown() then return end
  core.SafeCall(C_Map.OpenWorldMap, entry.mapID)
end

function Adapter:ShowContextMenu(row, entry, actions)
  if not MenuUtil or type(MenuUtil.CreateContextMenu) ~= "function" then return end
  MenuUtil.CreateContextMenu(row, function(_, rootDescription)
    rootDescription:CreateTitle(entry.title)
    rootDescription:CreateButton(entry.tracked and "Untrack Quest" or "Track Quest", function()
      core:RunProtected("worldQuests.action.tracking", "World Quest tracking action", function()
        actions.toggleTracking(entry.questID)
      end)
    end)
    local superTracked = C_SuperTrack.GetSuperTrackedQuestID() == entry.questID
    rootDescription:CreateButton(superTracked and "Stop Super Tracking" or "Super Track Quest", function()
      core:RunProtected("worldQuests.action.superTracking", "World Quest super-tracking action", function()
        actions.toggleSuperTracking(entry.questID)
      end)
    end)
    rootDescription:CreateButton("Show on Map", function()
      core:RunProtected("worldQuests.action.showOnMap", "World Quest map action", function()
        self:ShowQuestOnMap(entry)
      end)
    end)
    rootDescription:CreateButton("Link to Chat", function()
      core:RunProtected("worldQuests.action.link", "World Quest chat-link action", function()
        self:InsertQuestLink(entry.questID)
      end)
    end)
  end)
end

function Adapter:Attach(newCallbacks)
  callbacks = newCallbacks
  if attached or not self:IsReady() then return attached end
  if not hookFlags.questUpdate then
    local succeeded = pcall(hooksecurefunc, "QuestLogQuests_Update", OnQuestLogUpdate)
    if not succeeded then return false end
    hookFlags.questUpdate = true
  end
  InstallHook("mapShow", QuestMapFrame, "OnShow", OnQuestMapShow)
  InstallHook("mapHide", QuestMapFrame, "OnHide", OnQuestMapHide)
  InstallHook("contentsSize", QuestScrollFrame.Contents, "OnSizeChanged", OnQuestContentsSizeChanged)
  attached = hookFlags.questUpdate and hookFlags.mapShow and hookFlags.mapHide and hookFlags.contentsSize
  return attached
end

function Adapter:Detach()
  callbacks = nil
end

function Adapter:RestoreEmptyMessages()
  -- When the final quest disappears, restore only visibility changed here.
  -- Blizzard events own rebuilding the native pooled quest rows.
  for message in pairs(hiddenEmptyMessages) do message:Show() end
  wipe(hiddenEmptyMessages)
end

local UI = { rowsByQuestID = {}, order = {} }
worldQuests.UI = UI

local rowPool
local header
local uiActions
local function ResetRow(_, row)
  row:Hide()
  row:ClearAllPoints()
  row.questID = nil
  row.questName = nil
  row.numbObjectives = nil
  row.whatevrEntry = nil
  row.whatevrContentSignature = nil
end

local function MeasureText(fontString, maximum)
  if not fontString:IsShown() or fontString:GetText() == "" then return 0 end
  local width = fontString.GetUnboundedStringWidth and fontString:GetUnboundedStringWidth() or fontString:GetStringWidth()
  return math.min(maximum, math.ceil(width or 0))
end

local function LayoutRow(row)
  -- Measure the addon title font string and reserve space for its quest marker
  -- and checkbox without reading protected map dimensions.
  local maximum = QUEST_ROW_WIDTH - 190
  local text = row.WhatevrRewardText
  local parts = {}
  for _, reward in ipairs(row.whatevrEntry and row.whatevrEntry.rewards or {}) do
    local amount = reward.text or reward.quantity or ""
    if type(amount) == "number" then amount = BreakUpLargeNumbers(amount) end
    local label = string.format("|cff%02x%02x%02x%s|r",
      math.floor((reward.r or 1) * 255 + 0.5),
      math.floor((reward.g or 1) * 255 + 0.5),
      math.floor((reward.b or 1) * 255 + 0.5), tostring(amount))
    if reward.texture then
      local coords = reward.textureCoords or {0, 1, 0, 1}
      label = label .. string.format(" |T%s:16:16:0:0:64:64:%d:%d:%d:%d|t",
        tostring(reward.texture), coords[1] * 64, coords[2] * 64, coords[3] * 64, coords[4] * 64)
    end
    parts[#parts + 1] = label
  end
  local count = #parts
  text:Show()
  text:SetTextColor(1, 1, 1)
  for visible = count, 0, -1 do
    local label = table.concat(parts, "  ", 1, visible)
    if visible < count then
      label = label .. (visible > 0 and "  " or "") .. "|cff999999+" .. (count - visible) .. "|r"
    end
    text:SetText(label)
    local width = MeasureText(text, math.huge)
    if width <= maximum or visible == 0 then
      text:SetWidth(math.min(width, maximum))
      text:SetShown(label ~= "")
      break
    end
  end
end

local function ToggleTracking(questID)
  if uiActions and uiActions.toggleTracking then uiActions.toggleTracking(questID) end
end

local function InitializeRow(row)
  if row.whatevrWorldQuest then return end
  row.whatevrWorldQuest = true
  row.worldQuest = true
  row.questRewardTooltipStyle = TOOLTIP_QUEST_REWARDS_STYLE_WORLD_QUEST
  row.OnLegendPinMouseEnter = function() end
  row.OnLegendPinMouseLeave = function() end
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

  row:SetScript("OnClick", function(self, mouseButton)
    core:RunProtected("worldQuests.rowClick", "World Quest row click", function()
      local entry = self.whatevrEntry
      if not entry then return end
      if mouseButton == "RightButton" then Adapter:ShowContextMenu(self, entry, uiActions); return end
      if Adapter:TryInsertModifiedQuestLink(entry.questID) then return end
      if IsShiftKeyDown() then
        ToggleTracking(entry.questID)
      elseif uiActions and uiActions.toggleSuperTracking then
        uiActions.toggleSuperTracking(entry.questID)
      end
    end)
  end)
  row:SetScript("OnEnter", function(self)
    local entry = self.whatevrEntry
    if not entry then return end
    self.Text:SetTextColor(entry.hoverR, entry.hoverG, entry.hoverB)
    self.HighlightTexture:Show()
    Adapter:ShowTooltip(self)
  end)
  row:SetScript("OnLeave", function(self)
    local entry = self.whatevrEntry
    if entry then self.Text:SetTextColor(entry.r, entry.g, entry.b) end
    self.HighlightTexture:Hide()
    Adapter:HideTooltip(self)
  end)

  row.TagTexture:SetSize(16, 16)
  row.StorylineTexture:Hide()
  row.WhatevrRewardText = row:CreateFontString(nil, nil, "GameFontNormalSmall")
  row.WhatevrRewardText:SetJustifyH("RIGHT")
  row.WhatevrRewardText:SetPoint("RIGHT", row.Checkbox, "LEFT", -4, 0)

  row.Text:ClearPoint("RIGHT")
  row.Text:SetPoint("RIGHT", row.WhatevrRewardText, "LEFT", -4, 0)
  row.TaskIcon:ClearAllPoints()
  row.TaskIcon:SetPoint("RIGHT", row.Text, "LEFT", -4, 0)

  row.ToggleTracking = function(self) ToggleTracking(self.questID) end
end

local function SetQuestIcon(row, entry)
  local shown = false
  if entry.inProgress then
    row.TaskIcon:SetAtlas("worldquest-questmarker-questionmark")
    row.TaskIcon:SetSize(10, 15)
    shown = true
  elseif QuestUtil and QuestUtil.GetWorldQuestAtlasInfo then
    local atlas, width, height = QuestUtil.GetWorldQuestAtlasInfo(entry.questID, entry.tagInfo, false)
    if atlas and atlas ~= "Worldquest-icon" then
      row.TaskIcon:SetAtlas(atlas)
      row.TaskIcon:SetSize(math.min(width or 16, 16), math.min(height or 16, 16))
      shown = true
    end
  end
  if not shown and entry.tagInfo.isElite then
    row.TaskIcon:SetAtlas("questlog-questtypeicon-heroic")
    row.TaskIcon:SetSize(16, 16)
    shown = true
  end
  row.TaskIcon:SetShown(shown)
  return shown
end

local function ContentSignature(entry, row)
  return table.concat({
    entry.title or "",
    entry.inProgress and "1" or "0",
    row.WhatevrRewardText:GetText() or "",
  }, ":")
end

local function ApplyEntry(row, entry)
  local oldSignature = row.whatevrContentSignature
  row.whatevrEntry = entry
  row.questID = entry.questID
  row.questName = entry.title
  row.mapID = entry.mapID
  row.numObjectives = entry.numObjectives
  -- Use the field spelling expected by Blizzard's GameTooltip_AddQuest.
  row.numbObjectives = entry.numObjectives
  row.infoX = entry.x
  row.infoY = entry.y
  row.Text:SetText(entry.title)
  row.Text:SetTextColor(entry.r, entry.g, entry.b)
  row.HighlightTexture:Hide()
  row.Checkbox.CheckMark:SetShown(entry.tracked)
  SetQuestIcon(row, entry)
  row.TagTexture:Hide()
  LayoutRow(row)
  row:SetHeight(math.max(20, 8 + row.Text:GetStringHeight()))
  row.whatevrContentSignature = ContentSignature(entry, row)
  row:Show()
  if GameTooltip and GameTooltip:GetOwner() == row and GameTooltip:IsShown() then
    Adapter:ShowTooltip(row)
  end
  return oldSignature ~= row.whatevrContentSignature
end

local function CreateHeader(pool)
  local contents = Adapter:GetContents()
  local newHeader = CreateFrame("Button", nil, contents, "QuestLogHeaderTemplate")
  newHeader:Hide()
  -- Seed a usable rectangle before layout, then leave its anchor alone until
  -- the next layout pass.
  newHeader:SetPoint("TOPLEFT")
  newHeader:SetText(TRACKER_HEADER_WORLD_QUESTS)
  newHeader.topPadding = 6
  newHeader.titleFramePool = pool
  newHeader:SetScript("OnClick", function(_, mouseButton)
    if mouseButton == "LeftButton" and uiActions and uiActions.toggleCollapsed then
      uiActions.toggleCollapsed()
    end
  end)
  return newHeader
end

function UI:Initialize(actions)
  if rowPool or not Adapter:IsReady() then return rowPool ~= nil end
  local succeeded, newPool, newHeader = core:RunProtected(
    "worldQuests.ui.initialize", "World Quest UI initialization", function()
      local pool = CreateFramePool("Button", Adapter:GetContents(), "QuestLogTitleTemplate", ResetRow)
      return pool, CreateHeader(pool)
    end)
  if not succeeded or not newPool or not newHeader then return false end
  uiActions, rowPool, header = actions, newPool, newHeader
  return true
end

local function SameOrder(entries)
  if #UI.order ~= #entries then return false end
  for index, entry in ipairs(entries) do
    if UI.order[index] ~= entry.questID then return false end
  end
  return true
end

function UI:Render(entries, collapsed)
  if not rowPool then return end
  if #entries == 0 then
    self:Clear()
    return
  end

  local needsLayout = not header:IsShown() or not SameOrder(entries)
  local present = {}
  for _, entry in ipairs(entries) do present[entry.questID] = true end
  for questID, row in pairs(self.rowsByQuestID) do
    if collapsed or not present[questID] then
      rowPool:Release(row)
      self.rowsByQuestID[questID] = nil
      needsLayout = true
    end
  end

  local layoutIndex = Adapter:GetInsertionLayoutIndex()
  if header.layoutIndex ~= layoutIndex then needsLayout = true end
  header.layoutIndex = layoutIndex
  header:Show()
  layoutIndex = layoutIndex + 0.001
  wipe(self.order)

  if not collapsed then
    Adapter:HideEmptyMessages()
    for _, entry in ipairs(entries) do
      local row = self.rowsByQuestID[entry.questID]
      if not row then
        row = rowPool:Acquire()
        InitializeRow(row)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT")
        self.rowsByQuestID[entry.questID] = row
        needsLayout = true
      end
      if ApplyEntry(row, entry) then needsLayout = true end
      row.layoutIndex = layoutIndex
      layoutIndex = layoutIndex + 0.001
      self.order[#self.order + 1] = entry.questID
    end
  end

  header.CollapseButton:UpdateCollapsedState(collapsed)
  header.CollapseButton.layoutIndex = layoutIndex
  header.CollapseButton:Show()
  if needsLayout then Adapter:RequestLayout() end
end

function UI:UpdateTracking(entries)
  for _, entry in ipairs(entries) do
    local row = self.rowsByQuestID[entry.questID]
    if row then row.Checkbox.CheckMark:SetShown(entry.tracked) end
  end
end

function UI:Relayout()
  for _, row in pairs(self.rowsByQuestID) do LayoutRow(row) end
  Adapter:RequestLayout()
end

function UI:Clear()
  if not rowPool then return end
  local hadContent = header and header:IsShown() or next(self.rowsByQuestID) ~= nil
  rowPool:ReleaseAll()
  wipe(self.rowsByQuestID)
  wipe(self.order)
  if header then header:Hide() end
  if hadContent then
    Adapter:RestoreEmptyMessages()
    Adapter:RequestLayout()
  end
end
-- END FEATURE: WhatevrWorldQuests_ui.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrWorldQuests.lua
local _, core = ...
local Unpack = unpack or table.unpack
core:RegisterDatabaseRootKey("account", "worldQuests")

local worldQuests = core.worldQuests
local Model = worldQuests.Model
local UI = worldQuests.UI
local Adapter = worldQuests.Adapter

local DB_KEYS = { enabled=true, collapsed=true }

local function GetDatabase()
  WhatevrOCDDB = WhatevrOCDDB or {}
  local db = WhatevrOCDDB.worldQuests
  if type(db) ~= "table" then
    db = {}
    WhatevrOCDDB.worldQuests = db
  end
  if type(db.enabled) ~= "boolean" then db.enabled = true end
  if type(db.collapsed) ~= "boolean" then db.collapsed = false end
  core:PruneDatabaseTable(db, DB_KEYS)
  return db
end

local Controller = {
  initialized = false,
  started = false,
  enabled = false,
  dirty = {},
  entries = {},
  byQuestID = {},
}
worldQuests.Controller = Controller

local eventFrame = CreateFrame("Frame")
local loader = CreateFrame("Frame")
local ticker
local adapterCallbacks
local TRACKING_KEY = "worldQuests.trackingActions"
local trackingRequests = {}
local trackingPhase = "idle"

local DATA_EVENTS = {
  "PLAYER_ENTERING_WORLD",
  "PLAYER_REGEN_ENABLED",
  "QUEST_DATA_LOAD_RESULT",
  "QUEST_LOG_UPDATE",
  "QUEST_POI_UPDATE",
  "QUEST_WATCH_UPDATE",
  "TASK_PROGRESS_UPDATE",
  "UNIT_QUEST_LOG_CHANGED",
  "GET_ITEM_INFO_RECEIVED",
  "ITEM_DATA_LOAD_RESULT",
}

local TRACKING_EVENTS = {
  "QUEST_WATCH_LIST_CHANGED",
  "SUPER_TRACKING_CHANGED",
}

local function IsEventValid(eventName)
  if C_EventUtils and C_EventUtils.IsEventValid then
    return C_EventUtils.IsEventValid(eventName)
  end
  return true
end

local function RegisterEvent(eventName)
  if IsEventValid(eventName) then pcall(eventFrame.RegisterEvent, eventFrame, eventName) end
end

local function PlayToggleSound(enabled)
  if not PlaySound or not SOUNDKIT then return end
  PlaySound(enabled and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
end

local function IsInCombat()
  return InCombatLockdown and InCombatLockdown()
end

local function IsEffectivelyWatched(watchType, hasWaypoint)
  return watchType == Enum.QuestWatchType.Manual
    or (watchType == Enum.QuestWatchType.Automatic and hasWaypoint)
end

local function ProjectTracking(questID)
  local watchType = C_QuestLog.GetQuestWatchType(questID)
  local waypoint = C_SuperTrack.GetSuperTrackedQuestID()
  for _, request in ipairs(trackingRequests) do
    if request.kind == "watch" then
      if request.questID == questID then
        watchType = request.enabled and Enum.QuestWatchType.Manual or nil
      end
    elseif request.enabled then
      waypoint = request.questID
      if waypoint == questID and watchType ~= Enum.QuestWatchType.Manual then
        watchType = Enum.QuestWatchType.Automatic
      end
    elseif waypoint == request.questID then
      waypoint = 0
    end
  end
  return IsEffectivelyWatched(watchType, waypoint == questID), waypoint == questID
end

local function QueueTrackingToggle(controller, kind, questID)
  if not controller.enabled then return end
  local last = trackingRequests[#trackingRequests]
  if last and last.kind == kind and last.questID == questID then
    -- Two adjacent toggles restore the original state without rewriting it.
    trackingRequests[#trackingRequests] = nil
    if #trackingRequests == 0 and trackingPhase ~= "flushing" then
      core:CancelDeferred(TRACKING_KEY)
      trackingPhase = "idle"
    end
    PlayToggleSound(not last.enabled)
    return
  end

  local watched, hasWaypoint = ProjectTracking(questID)
  local enabled = not hasWaypoint
  if kind == "watch" then enabled = not watched end
  trackingRequests[#trackingRequests + 1] = { kind=kind, questID=questID, enabled=enabled }
  if trackingPhase == "idle" or (trackingPhase == "waitingForCombat" and not IsInCombat()) then
    trackingPhase = "scheduled"
    core:Defer(TRACKING_KEY, 0, function() controller:FlushPendingTrackingActions() end, "worldQuests")
  end
  PlayToggleSound(enabled)
end

local function ApplyTrackingRequest(controller, queue, request)
  local questID = request.questID
  if request.kind == "watch" then
    -- Use native watch APIs without rebuilding the shared objective tracker in addon code.
    if request.enabled then
      C_QuestLog.AddWorldQuestWatch(questID, Enum.QuestWatchType.Manual)
    else
      C_QuestLog.RemoveWorldQuestWatch(questID)
    end
  elseif request.enabled then
    local watchType = C_QuestLog.GetQuestWatchType(questID)
    if watchType ~= Enum.QuestWatchType.Manual and watchType ~= Enum.QuestWatchType.Automatic then
      C_QuestLog.AddWorldQuestWatch(questID, Enum.QuestWatchType.Automatic)
    end
    -- Adding the watch can dispatch events before the waypoint is set.
    if queue ~= trackingRequests or not controller.enabled or IsInCombat() then return false end
    C_SuperTrack.SetSuperTrackedQuestID(questID)
  elseif C_SuperTrack.GetSuperTrackedQuestID() == questID then
    C_SuperTrack.SetSuperTrackedQuestID(0)
  end
  controller:MarkDirty("tracking")
  return true
end

function Controller:FlushPendingTrackingActions()
  if not self.enabled or trackingPhase == "flushing" or #trackingRequests == 0 then return end
  core:CancelDeferred(TRACKING_KEY)
  trackingPhase = "flushing"
  local queue = trackingRequests
  while self.enabled and queue == trackingRequests and #queue > 0 and not IsInCombat() do
    local request = table.remove(queue, 1)
    local succeeded, complete = core:RunProtected("worldQuests.action." .. request.kind .. "." .. request.questID,
      "World Quest tracking action", function() return ApplyTrackingRequest(self, queue, request) end)
    if succeeded and complete == false then
      if queue == trackingRequests then table.insert(queue, 1, request) end
      break
    end
  end
  if queue == trackingRequests then
    trackingPhase = #queue == 0 and "idle" or "waitingForCombat"
  end
end

function Controller:ClearPendingTrackingActions()
  core:CancelDeferred(TRACKING_KEY)
  trackingRequests = {}
  trackingPhase = "idle"
end

function Controller:StopTicker()
  if ticker then ticker:Cancel() end
  ticker = nil
end

function Controller:StartTicker()
  self:StopTicker()
  if not self.enabled or not Adapter:IsVisible() or not C_Timer.NewTicker then return end
  ticker = C_Timer.NewTicker(60, function()
    core:RunProtected("worldQuests.ticker","World Quest timer",function()
      if self.enabled and Adapter:IsVisible() then self:MarkDirty("time") end
    end)
  end)
end

function Controller:RegisterEvents()
  eventFrame:UnregisterAllEvents()
  for _, eventName in ipairs(DATA_EVENTS) do RegisterEvent(eventName) end
  for _, eventName in ipairs(TRACKING_EVENTS) do RegisterEvent(eventName) end
end

function Controller:ClearDirtyFlags()
  wipe(self.dirty)
end

function Controller:MarkDirty(reason)
  if not self.enabled then return end
  self.dirty[reason] = true
  core:Defer("worldQuests.refresh", 0, function() self:Flush() end, "worldQuests")
end

function Controller:Rebuild()
  local mapID = Adapter:GetDisplayMapID()
  if not mapID then
    wipe(self.entries)
    wipe(self.byQuestID)
    UI:Clear()
    return
  end
  self.entries, self.byQuestID = Model:Collect(mapID, Adapter:GetSearchText(), Adapter)
  UI:Render(self.entries, GetDatabase().collapsed)
end

function Controller:Flush()
  if not self.enabled or not self.initialized or not Adapter:IsVisible() then
    self:ClearDirtyFlags()
    return
  end

  local dirty = self.dirty
  self.dirty = {}
  if dirty.structure or dirty.data then
    self:Rebuild()
    if dirty.layout then UI:Relayout() end
    return
  end
  if dirty.tracking then
    Model:RefreshTracking(self.entries, Adapter)
    UI:UpdateTracking(self.entries)
  end
  if dirty.time then
    local orderChanged = Model:RefreshTimes(self.entries)
    if orderChanged then
      wipe(self.byQuestID)
      for _, entry in ipairs(self.entries) do self.byQuestID[entry.questID] = entry end
      UI:Render(self.entries, GetDatabase().collapsed)
    end
  end
  if dirty.layout then UI:Relayout() end
end

function Controller:ToggleTracking(questID)
  QueueTrackingToggle(self, "watch", questID)
end

function Controller:ToggleSuperTracking(questID)
  QueueTrackingToggle(self, "waypoint", questID)
end

function Controller:ToggleCollapsed()
  local db = GetDatabase()
  db.collapsed = not db.collapsed
  PlayToggleSound(not db.collapsed)
  UI:Render(self.entries, db.collapsed)
end

function Controller:OnShow()
  if not self.enabled then return end
  self:StartTicker()
  self:MarkDirty("structure")
end

function Controller:OnHide()
  self:StopTicker()
  UI:Clear()
  wipe(self.entries)
  wipe(self.byQuestID)
end

function Controller:TryInitialize()
  if not self.initialized then
    if not Adapter:IsReady() then return false end

    local actions = {
      toggleTracking = function(questID) self:ToggleTracking(questID) end,
      toggleSuperTracking = function(questID) self:ToggleSuperTracking(questID) end,
      toggleCollapsed = function() self:ToggleCollapsed() end,
    }
    if not UI:Initialize(actions) then return false end
    adapterCallbacks = adapterCallbacks or {
      onQuestLogUpdate = function() self:MarkDirty("structure") end,
      onShow = function() self:OnShow() end,
      onHide = function() self:OnHide() end,
      onSizeChanged = function() self:MarkDirty("layout") end,
    }
  end
  if not Adapter:Attach(adapterCallbacks) then return false end

  self.initialized = true
  if self.enabled then
    loader:UnregisterAllEvents()
    self:RegisterEvents()
    self:StartTicker()
    self:MarkDirty("structure")
  end
  return true
end

function Controller:StartLoader()
  loader:RegisterEvent("PLAYER_LOGIN")
  loader:RegisterEvent("ADDON_LOADED")
  loader:SetScript("OnEvent", function(_, event, loadedAddon)
    core:RunProtected("worldQuests.loader." .. tostring(event),"World Quest loader event '" .. tostring(event) .. "'",function()
      if event == "ADDON_LOADED" and loadedAddon ~= "Blizzard_WorldMap"
        and loadedAddon ~= "Blizzard_QuestMap" and loadedAddon ~= "Blizzard_UIPanels_Game" then return end
      if self.enabled then self:TryInitialize() end
    end)
  end)
end

local function DetachRuntime(controller)
  core:CancelDeferredOwner("worldQuests")
  Adapter:Detach()
  loader:UnregisterAllEvents()
  eventFrame:UnregisterAllEvents()
  controller:StopTicker()
  controller:ClearDirtyFlags()
  controller:ClearPendingTrackingActions()
  UI:Clear()
  wipe(controller.entries)
  wipe(controller.byQuestID)
  Model:ClearVolatileCaches()
end

function Controller:SetEnabled(value)
  local enabled = value == true
  GetDatabase().enabled = enabled
  self.enabled = enabled
  if enabled then
    if not self:TryInitialize() then self:StartLoader() end
  else
    DetachRuntime(self)
  end
end

function Controller:Start()
  if self.started then return end
  self.started = true
  self.enabled = GetDatabase().enabled == true
  if self.enabled and not self:TryInitialize() then self:StartLoader() end
end

function Controller:Stop()
  self.started = false
  self.enabled = false
  DetachRuntime(self)
end

local function DispatchEvent(_, event, ...)
  if event == "PLAYER_REGEN_ENABLED" then
    Controller:FlushPendingTrackingActions()
  end

  if event == "QUEST_WATCH_LIST_CHANGED" or event == "SUPER_TRACKING_CHANGED" then
    Controller:MarkDirty("tracking")
    return
  end

  if event == "UNIT_QUEST_LOG_CHANGED" then
    local unit = ...
    if unit and unit ~= "player" then return end
  end

  local questID = ...
  if event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
    if not Model:ConsumePendingItem(type(questID) == "number" and questID or nil) then return end
  elseif event == "QUEST_DATA_LOAD_RESULT" or event == "TASK_PROGRESS_UPDATE" then
    Model:InvalidateQuest(type(questID) == "number" and questID or nil)
  elseif event == "PLAYER_ENTERING_WORLD" then
    Model:ClearVolatileCaches()
  end
  Controller:MarkDirty("data")
end

eventFrame:SetScript("OnEvent",function(frame,event,...)
  local arguments={ n=select("#",...), ... }
  core:RunProtected("worldQuests.event." .. tostring(event),"World Quest event '" .. tostring(event) .. "'",function()
    DispatchEvent(frame,event,Unpack(arguments,1,arguments.n))
  end)
end)

core:RegisterGeneralSetting({
  id = "WHATEVROCD_FEATURE_WORLDQUESTSINQUESTLOG",
  label = "World Quests listed in Quest Log",
  tooltip = "Adds active world quests to the Quest Log. Applies immediately.",
  default = true,
  order = 90,
  settingsCategory = "blizzardUI",
  settingsSection = "Quest Log",
  get = function() return GetDatabase().enabled end,
  set = function(value) Controller:SetEnabled(value) end,
})

local module = {
  id = "worldquests",
  name = "World Quests listed in Quest Log",
  defaultEnabled = true,
  showInModules = false,
}

function module:OnEnable()
  Controller:Start()
end

function module:OnDisable()
  Controller:Stop()
end

core:RegisterModule(module.id, module)
-- END FEATURE: WhatevrWorldQuests.lua
  end
  InitializeFeature(...)
end
