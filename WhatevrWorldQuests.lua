local addonName, core = ...

local FEATURE_KEY = "worldQuestsInQuestLog"
local AZEROTH_MAP_ID = 947
local ARGUS_MAP_ID = 905

local REGION_MAPS = {
  [619] = { 627, 630, 634, 641, 646, 650, 680, 790, 830, 882, 885, 905 },
  [905] = { 830, 882, 885 },
  [875] = { 862, 863, 864, 1355 },
  [876] = { 895, 896, 942, 1355, 1462 },
  [1550] = { 1525, 1533, 1536, 1543, 1565 },
  [1978] = { 2022, 2023, 2024, 2025, 2112, 2133, 2151, 2200 },
  [2274] = { 2214, 2215, 2248, 2255, 2346, 2369, 2371 },
}

local CHILD_TO_REGION = {}
for regionID, mapIDs in pairs(REGION_MAPS) do
  for _, mapID in ipairs(mapIDs) do
    CHILD_TO_REGION[mapID] = CHILD_TO_REGION[mapID] or regionID
  end
end
for _, mapID in ipairs(REGION_MAPS[ARGUS_MAP_ID]) do
  CHILD_TO_REGION[mapID] = ARGUS_MAP_ID
end
CHILD_TO_REGION[1355] = 876

local ANIMA_BY_SPELL_ID = {
  [336327] = 35,
  [336456] = 250,
  [345706] = 5,
  [347555] = 3,
}

local FILTER_LOOT = 1
local FILTER_GOLD = 2
local FILTER_DEFS = {
  { mask = FILTER_LOOT, label = BONUS_ROLL_REWARD_ITEM, icon = [[Interface\Icons\inv_misc_lockboxghostiron]] },
  { mask = FILTER_GOLD, label = BONUS_ROLL_REWARD_MONEY, icon = [[Interface\Icons\inv_misc_coin_01]] },
}

local state = {
  collapsed = false,
  filterMask = 0,
  initialized = false,
  rows = {},
  filters = {},
  tagInfo = {},
  itemLevels = {},
  preloaded = {},
}

local rowPool
local header

local function clearCaches()
  wipe(state.tagInfo)
  wipe(state.itemLevels)
  wipe(state.preloaded)
end

local function getTagInfo(questID)
  if state.tagInfo[questID] == nil then
    state.tagInfo[questID] = C_QuestLog.GetQuestTagInfo(questID) or false
  end
  return state.tagInfo[questID] or nil
end

local function getItemLevel(itemID, questID)
  local key = tostring(itemID) .. ":" .. tostring(questID)
  if state.itemLevels[key] ~= nil then
    return state.itemLevels[key] or nil
  end

  local inventoryType = C_Item.GetItemInventoryTypeByID(itemID)
  local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
  if inventoryType == Enum.InventoryType.IndexNonEquipType
    and (classID ~= Enum.ItemClass.Gem or subclassID ~= Enum.ItemGemSubclass.Artifactrelic) then
    state.itemLevels[key] = false
    return nil
  end

  local link = GetQuestLogItemLink("reward", 1, questID)
  local level = link and C_Item.GetDetailedItemLevelInfo(link)
  state.itemLevels[key] = level or false
  return level
end

local function mapSetFor(displayMapID)
  local regionID = REGION_MAPS[displayMapID] and displayMapID or CHILD_TO_REGION[displayMapID]
  local result = {}

  if regionID and REGION_MAPS[regionID] then
    if regionID == 619 and displayMapID == ARGUS_MAP_ID then
      for _, mapID in ipairs(REGION_MAPS[ARGUS_MAP_ID]) do
        result[mapID] = true
      end
    else
      for _, mapID in ipairs(REGION_MAPS[regionID]) do
        result[mapID] = true
      end
    end
  else
    result[displayMapID] = true
  end

  return result
end

local function belongsToDisplayMap(questMapID, displayMapID)
  if displayMapID == AZEROTH_MAP_ID or questMapID == displayMapID then
    return true
  end

  local parent = MapUtil and MapUtil.GetMapParentInfo
    and MapUtil.GetMapParentInfo(questMapID, Enum.UIMapType.Continent)
  return parent and parent.mapID == displayMapID
end

local function passesRewardFilter(questID)
  if state.filterMask == 0 then
    return true
  end

  if bit.band(state.filterMask, FILTER_GOLD) ~= 0 and GetQuestLogRewardMoney(questID) > 0 then
    return true
  end

  if bit.band(state.filterMask, FILTER_LOOT) ~= 0 and GetNumQuestLogRewards(questID) > 0 then
    local name, texture, _, _, _, itemID = GetQuestLogRewardInfo(1, questID)
    if name and texture and itemID and getItemLevel(itemID, questID)
      and not C_Item.IsAnimaItemByID(itemID) then
      return true
    end
  end

  return false
end

local function refreshQuestLog()
  if type(QuestMapFrame_UpdateAll) == "function" then
    QuestMapFrame_UpdateAll()
  end
end

local function questColor(questID, tagInfo, hovered)
  if C_QuestLog.QuestContainsFirstTimeRepBonusForPlayer(questID) then
    if hovered then
      return QUEST_REWARD_CONTEXT_FONT_COLOR.r, QUEST_REWARD_CONTEXT_FONT_COLOR.g, QUEST_REWARD_CONTEXT_FONT_COLOR.b
    end
    return 1, 0.82, 0
  end

  local qualityOffsets = {
    [Enum.WorldQuestQuality.Common] = 0,
    [Enum.WorldQuestQuality.Rare] = 3,
    [Enum.WorldQuestQuality.Epic] = 10,
  }
  local offset = tagInfo and qualityOffsets[tagInfo.quality] or 0
  local color = GetQuestDifficultyColor(UnitLevel("player") + offset)
  return color.r, color.g, color.b
end

local function toggleQuestTracking(questID)
  local watchType = C_QuestLog.GetQuestWatchType(questID)
  local superTracked = C_SuperTrack.GetSuperTrackedQuestID() == questID
  if watchType == Enum.QuestWatchType.Manual
    or (watchType == Enum.QuestWatchType.Automatic and superTracked) then
    QuestUtil.UntrackWorldQuest(questID)
  else
    QuestUtil.TrackWorldQuest(questID, Enum.QuestWatchType.Manual)
  end
end

local function onQuestClick(button, mouseButton)
  local questID = button.questID
  if ChatEdit_TryInsertQuestLinkForQuestID(questID) or mouseButton ~= "LeftButton" then
    return
  end

  if IsShiftKeyDown() then
    toggleQuestTracking(questID)
    return
  end

  if C_SuperTrack.GetSuperTrackedQuestID() == questID then
    C_SuperTrack.SetSuperTrackedQuestID(0)
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    return
  end

  if C_QuestLog.GetQuestWatchType(questID) ~= Enum.QuestWatchType.Manual then
    QuestUtil.TrackWorldQuest(questID, Enum.QuestWatchType.Automatic)
  end
  C_SuperTrack.SetSuperTrackedQuestID(questID)
  PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
end

local function initializeRow(button)
  if button.whatevrWorldQuest then
    return
  end

  button.whatevrWorldQuest = true
  button.worldQuest = true
  button.questRewardTooltipStyle = TOOLTIP_QUEST_REWARDS_STYLE_WORLD_QUEST
  button.OnLegendPinMouseEnter = function() end
  button.OnLegendPinMouseLeave = function() end

  button:SetScript("OnClick", onQuestClick)
  button:SetScript("OnEnter", function(self)
    local tagInfo = getTagInfo(self.questID)
    self.Text:SetTextColor(questColor(self.questID, tagInfo, true))
    self.HighlightTexture:Show()
    TaskPOI_OnEnter(self)
  end)
  button:SetScript("OnLeave", function(self)
    local tagInfo = getTagInfo(self.questID)
    self.Text:SetTextColor(questColor(self.questID, tagInfo, false))
    self.HighlightTexture:Hide()
    TaskPOI_OnLeave(self)
  end)

  button.TagTexture:SetSize(16, 16)
  button.StorylineTexture:Hide()

  button.WhatevrRewardText = button:CreateFontString(nil, nil, "GameFontNormalLeft")
  button.WhatevrRewardText:SetJustifyH("RIGHT")
  button.WhatevrRewardText:SetPoint("RIGHT", button.TagTexture, "LEFT", -2, 0)
  button.WhatevrRewardText:SetWidth(34)

  button.Text:ClearPoint("RIGHT")
  button.Text:SetPoint("RIGHT", button.WhatevrRewardText, "LEFT", -4, 0)
  button.Text:SetWidth(194)
  button.TaskIcon:ClearAllPoints()
  button.TaskIcon:SetPoint("RIGHT", button.Text, "LEFT", -4, 0)

  button.WhatevrTimeIcon = button:CreateTexture(nil, "OVERLAY")
  button.WhatevrTimeIcon:SetAtlas("worldquest-icon-clock")
  button.ToggleTracking = function(self)
    toggleQuestTracking(self.questID)
  end
end

local function setRewardDisplay(button, questID)
  local rewardText
  local rewardTexture
  local rewardCoords
  local r, g, b = 1, 1, 1

  local money = GetQuestLogRewardMoney(questID)
  if money > 0 then
    rewardText = BreakUpLargeNumbers(math.floor(money / COPPER_PER_GOLD))
    rewardTexture = [[Interface\MoneyFrame\UI-MoneyIcons]]
    rewardCoords = { 0, 0.25, 0, 1 }
  end

  for _, currency in ipairs(C_QuestLog.GetQuestRewardCurrencies(questID) or {}) do
    if currency.currencyID ~= 1226 and currency.currencyID ~= 1342 then
      rewardText = currency.totalRewardAmount
      rewardTexture = currency.texture
      rewardCoords = nil
      if currency.currencyID == 1553 then
        local color = BAG_ITEM_QUALITY_COLORS[Enum.ItemQuality.Artifact]
        r, g, b = color.r, color.g, color.b
      end
    end
  end

  if GetNumQuestLogRewards(questID) > 0 then
    local name, texture, quantity, quality, _, itemID = GetQuestLogRewardInfo(1, questID)
    if name and texture then
      rewardTexture = texture
      rewardCoords = nil
      local itemLevel = getItemLevel(itemID, questID)
      if itemLevel then
        rewardText = itemLevel
        local color = BAG_ITEM_QUALITY_COLORS[quality]
        r, g, b = color.r, color.g, color.b
      else
        rewardText = quantity > 1 and quantity or nil
      end

      if C_Item.IsAnimaItemByID(itemID) then
        local _, spellID = C_Item.GetItemSpell(itemID)
        rewardTexture = 3528288
        rewardText = quantity * (ANIMA_BY_SPELL_ID[spellID] or 1)
        r, g, b = 0.6, 0.8, 1
      end
    end
  end

  button.TagTexture:SetShown(rewardTexture ~= nil)
  button.WhatevrRewardText:SetShown(rewardText ~= nil)
  if rewardTexture then
    button.TagTexture:SetTexture(rewardTexture)
    button.TagTexture:SetTexCoord(unpack(rewardCoords or { 0.08, 0.92, 0.08, 0.92 }))
  end
  if rewardText then
    button.WhatevrRewardText:SetText(rewardText)
    button.WhatevrRewardText:SetTextColor(r, g, b)
  else
    button.WhatevrRewardText:SetText("")
  end
end

local function acquireQuestRow(info, searchText)
  local questID = info.questID
  local title = C_TaskQuest.GetQuestInfoByQuestID(questID)
  local tagInfo = getTagInfo(questID)
  if not title or not tagInfo or (searchText ~= "" and not title:lower():find(searchText, 1, true)) then
    return nil
  end

  if not state.preloaded[questID] then
    C_TaskQuest.RequestPreloadRewardData(questID)
    state.preloaded[questID] = true
  end

  local button = rowPool:Acquire()
  initializeRow(button)
  button.questID = questID
  button.mapID = info.mapID
  button.timeLeftMinutes = C_TaskQuest.GetQuestTimeLeftMinutes(questID)
  button.numObjectives = info.numObjectives
  button.infoX = info.x
  button.infoY = info.y
  button.Text:SetText(title)
  button.Text:SetTextColor(questColor(questID, tagInfo, false))
  button.HighlightTexture:Hide()

  if WorldMap_IsWorldQuestEffectivelyTracked(questID) then
    button.Checkbox.CheckMark:Show()
  else
    button.Checkbox.CheckMark:Hide()
  end

  local hasQuestIcon = false
  if info.inProgress then
    button.TaskIcon:SetAtlas("worldquest-questmarker-questionmark")
    button.TaskIcon:SetSize(10, 15)
    button.TaskIcon:Show()
    hasQuestIcon = true
  else
    local atlas, width, height = QuestUtil.GetWorldQuestAtlasInfo(questID, tagInfo, false)
    if atlas and atlas ~= "Worldquest-icon" then
      button.TaskIcon:SetAtlas(atlas)
      button.TaskIcon:SetSize(math.min(width, 16), math.min(height, 16))
      button.TaskIcon:Show()
      hasQuestIcon = true
    elseif tagInfo.isElite then
      button.TaskIcon:SetAtlas("questlog-questtypeicon-heroic")
      button.TaskIcon:SetSize(16, 16)
      button.TaskIcon:Show()
      hasQuestIcon = true
    else
      button.TaskIcon:Hide()
    end
  end

  local expiringSoon = button.timeLeftMinutes and button.timeLeftMinutes > 0
    and button.timeLeftMinutes <= WORLD_QUESTS_TIME_LOW_MINUTES
  button.WhatevrTimeIcon:SetShown(expiringSoon)
  if expiringSoon then
    button.WhatevrTimeIcon:ClearAllPoints()
    if hasQuestIcon then
      button.WhatevrTimeIcon:SetSize(14, 14)
      button.WhatevrTimeIcon:SetPoint("CENTER", button.TaskIcon, "BOTTOMLEFT")
    else
      button.WhatevrTimeIcon:SetSize(16, 16)
      button.WhatevrTimeIcon:SetPoint("CENTER", button.Text, "LEFT", -15, 0)
    end
  end

  setRewardDisplay(button, questID)
  button:SetHeight(8 + button.Text:GetHeight())
  button:Show()
  return button
end

local function setFilterButtonAppearance(button)
  local selected = bit.band(state.filterMask, button.filterMask) ~= 0
  button:SetNormalAtlas(selected and "worldquest-tracker-ring-selected" or "worldquest-tracker-ring")
end

local function createFilterButtons()
  for index, definition in ipairs(FILTER_DEFS) do
    local button = CreateFrame("Button", nil, QuestScrollFrame.Contents)
    button.filterMask = definition.mask
    button:SetSize(24, 24)
    button:SetHighlightAtlas("worldquest-tracker-ring")
    button:GetHighlightTexture():SetAlpha(0.4)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local icon = button:CreateTexture(nil, "BACKGROUND", nil, -1)
    icon:SetMask([[Interface\CharacterFrame\TempPortraitAlphaMask]])
    icon:SetSize(16, 16)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexture(definition.icon)

    button:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(definition.label)
      GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
    button:SetScript("OnClick", function(self)
      if IsShiftKeyDown() then
        state.filterMask = bit.bxor(state.filterMask, self.filterMask)
      elseif state.filterMask == self.filterMask then
        state.filterMask = 0
      else
        state.filterMask = self.filterMask
      end
      PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
      refreshQuestLog()
    end)

    state.filters[index] = button
    setFilterButtonAppearance(button)
  end
end

local function createHeader()
  header = CreateFrame("Button", "WhatevrOCDWorldQuestHeader", QuestScrollFrame.Contents, "QuestLogHeaderTemplate")
  header:SetText(TRACKER_HEADER_WORLD_QUESTS)
  header.topPadding = 6
  header.titleFramePool = rowPool
  header:SetScript("OnClick", function(_, mouseButton)
    if mouseButton == "LeftButton" then
      state.collapsed = not state.collapsed
      PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
      refreshQuestLog()
    end
  end)
end

local function hideWorldQuestElements()
  if header then
    header:Hide()
  end
  for _, button in ipairs(state.filters) do
    button:Hide()
  end
end

local function updateWorldQuestRows()
  rowPool:ReleaseAll()
  wipe(state.rows)
  wipe(state.preloaded)

  local mapID = QuestMapFrame:GetParent():GetMapID()
  if not mapID then
    hideWorldQuestElements()
    return
  end

  local displayLocation, lockedQuestID = C_QuestLog.GetBountySetInfoForMapID(mapID)
  local localTasks = C_TaskQuest.GetQuestsOnMap(mapID)
  if (not displayLocation or lockedQuestID) and not (localTasks and #localTasks > 0) and mapID ~= ARGUS_MAP_ID then
    hideWorldQuestElements()
    return
  end

  local layoutIndex = 10000
  local earliestHeader
  for questHeader in QuestScrollFrame.headerFramePool:EnumerateActive() do
    if not earliestHeader or questHeader.layoutIndex < earliestHeader.layoutIndex then
      earliestHeader = questHeader
    end
  end
  if earliestHeader then
    layoutIndex = earliestHeader.layoutIndex - 0.999
  elseif QuestScrollFrame.Contents.StoryHeader and C_QuestLog.GetZoneStoryInfo(mapID) then
    layoutIndex = QuestScrollFrame.Contents.StoryHeader.layoutIndex + 0.001
  end

  header:ClearAllPoints()
  header:SetPoint("TOPLEFT", QuestScrollFrame.Contents, "TOPLEFT", 1, -6)
  header.layoutIndex = layoutIndex
  header:Show()
  layoutIndex = layoutIndex + 0.001

  for index, button in ipairs(state.filters) do
    button:SetFrameLevel(50 + index)
    button:ClearAllPoints()
    if index == 1 then
      button:SetPoint("RIGHT", header.ButtonText, 22, 0)
    else
      button:SetPoint("RIGHT", state.filters[index - 1], "LEFT", 5, 0)
    end
    button:SetPoint("TOP", header, "TOP", 0, 2)
    button:SetShown(not state.collapsed)
    setFilterButtonAppearance(button)
  end

  if not state.collapsed then
    local searchText = QuestScrollFrame.SearchBox:GetText():lower()
    local added = {}
    for questMapID in pairs(mapSetFor(mapID)) do
      for _, info in ipairs(C_TaskQuest.GetQuestsOnMap(questMapID) or {}) do
        local questID = info.questID
        if not added[questID]
          and HaveQuestData(questID)
          and QuestUtils_IsQuestWorldQuest(questID)
          and WorldMap_DoesWorldQuestInfoPassFilters(info)
          and belongsToDisplayMap(info.mapID, mapID)
          and passesRewardFilter(questID) then
          local row = acquireQuestRow(info, searchText)
          if row then
            added[questID] = true
            state.rows[#state.rows + 1] = row
          end
        end
      end
    end

    table.sort(state.rows, function(left, right)
      local leftTime = left.timeLeftMinutes or math.huge
      local rightTime = right.timeLeftMinutes or math.huge
      if math.abs(leftTime - rightTime) > 2 then
        return leftTime < rightTime
      end
      return (left.Text:GetText() or "") < (right.Text:GetText() or "")
    end)

    if #state.rows == 0 and state.filterMask == 0 then
      hideWorldQuestElements()
      QuestScrollFrame.Contents:Layout()
      return
    end

    if #state.rows > 0 then
      QuestScrollFrame.EmptyText:Hide()
      QuestScrollFrame.NoSearchResultsText:Hide()
    end

    for _, row in ipairs(state.rows) do
      row.layoutIndex = layoutIndex
      layoutIndex = layoutIndex + 0.001
    end
  end

  header.CollapseButton:UpdateCollapsedState(state.collapsed)
  header.CollapseButton.layoutIndex = layoutIndex
  header.CollapseButton:Show()
  QuestScrollFrame.Contents:Layout()
end

local function initialize()
  if state.initialized
    or not QuestScrollFrame
    or not QuestMapFrame
    or type(QuestLogQuests_Update) ~= "function" then
    return false
  end

  state.initialized = true
  rowPool = CreateFramePool("Button", QuestScrollFrame.Contents, "QuestLogTitleTemplate")
  createHeader()
  createFilterButtons()
  hooksecurefunc("QuestLogQuests_Update", updateWorldQuestRows)
  QuestMapFrame:HookScript("OnHide", clearCaches)

  local events = CreateFrame("Frame")
  events:RegisterEvent("UNIT_QUEST_LOG_CHANGED")
  events:RegisterEvent("PLAYER_ENTERING_WORLD")
  events:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_ENTERING_WORLD" or unit == "player" then
      clearCaches()
    end
  end)
  return true
end

local module = {
  id = "worldquests",
  name = "World Quests listed in Quest Log",
  defaultEnabled = true,
  showInModules = false,
}

function module:OnEnable()
  if not (WhatevrOCDDB and WhatevrOCDDB.features and WhatevrOCDDB.features[FEATURE_KEY] == true) then
    return
  end

  if initialize() then
    return
  end

  local loader = CreateFrame("Frame")
  loader:RegisterEvent("PLAYER_LOGIN")
  loader:RegisterEvent("ADDON_LOADED")
  loader:SetScript("OnEvent", function(self)
    if initialize() then
      self:UnregisterAllEvents()
    end
  end)
end

if core and type(core.RegisterModule) == "function" then
  core:RegisterModule(module.id, module)
end
