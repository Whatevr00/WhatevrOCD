local _, core = ...

local worldQuests = core.worldQuests or {}
core.worldQuests = worldQuests

local Adapter = {}
worldQuests.Adapter = Adapter

-- Reading dimensions from QuestScrollFrame.Contents in addon code can taint
-- the World Map canvas in Midnight. Keep the addon-owned rows independent of
-- that protected frame state.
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
  -- Blizzard has just recomputed message visibility. Discard our old snapshot
  -- so clearing addon rows cannot restore an obsolete empty/search state.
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

  -- Keep addon rows out of Blizzard's quest/widget tooltip builder. Reading
  -- our row fields can taint that path even through securecallfunction, and
  -- GameTooltip's widget container is later reused by native map POIs.
  -- Build the quest and rewards presentation without shared widgets.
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
  -- Currency/reputation first, then items, matching the rewards tooltip.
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
  -- Completing the last listed quest reaches this path. A full native quest
  -- rebuild here writes Blizzard's pooled frame state from addon execution.
  -- Only undo our own visibility changes; let Blizzard drive its own refresh.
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
  -- Reserve room for the title, quest marker, and tracking checkbox without
  -- reading protected map dimensions. Measure only our own font string.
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
  -- Blizzard's GameTooltip_AddQuest field retains this historical spelling.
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
  -- Give the layout engine a resolvable initial rect. Once laid out, its
  -- anchor must remain untouched until the next layout pass.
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
