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
local pendingTrackingActions = {}
local nextTrackingActionSequence = 0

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

function Controller:RunTrackingAction(key, callback)
  core:Defer(key, 0, function()
    if IsInCombat() then
      nextTrackingActionSequence = nextTrackingActionSequence + 1
      pendingTrackingActions[key] = {
        callback = callback,
        key = key,
        sequence = nextTrackingActionSequence,
      }
      return
    end
    pendingTrackingActions[key] = nil
    core:RunProtected("worldQuests.action." .. key, "World Quest tracking action '" .. key .. "'", callback)
  end, "worldQuests")
end

function Controller:FlushPendingTrackingActions()
  if IsInCombat() or not next(pendingTrackingActions) then return end
  local actions = {}
  for key, action in pairs(pendingTrackingActions) do
    pendingTrackingActions[key] = nil
    actions[#actions + 1] = action
  end
  table.sort(actions, function(left, right) return left.sequence < right.sequence end)
  for _, action in ipairs(actions) do
    core:RunProtected("worldQuests.action." .. action.key,
      "World Quest tracking action '" .. action.key .. "'", action.callback)
  end
end

function Controller:ClearPendingTrackingActions()
  wipe(pendingTrackingActions)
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
  local watchType = C_QuestLog.GetQuestWatchType(questID)
  local superTracked = C_SuperTrack.GetSuperTrackedQuestID() == questID
  local tracked = watchType == Enum.QuestWatchType.Manual
    or (watchType == Enum.QuestWatchType.Automatic and superTracked)
  PlayToggleSound(not tracked)
  self:RunTrackingAction("worldQuests.tracking." .. tostring(questID), function()
    if tracked then
      -- QuestUtil.UntrackWorldQuest also runs ObjectiveTrackerManager:UpdateAll
      -- in the caller's execution context. Let native watch events refresh it.
      C_QuestLog.RemoveWorldQuestWatch(questID)
    else
      C_QuestLog.AddWorldQuestWatch(questID, Enum.QuestWatchType.Manual)
    end
    self:MarkDirty("tracking")
  end)
end

function Controller:ToggleSuperTracking(questID)
  local tracked = C_SuperTrack.GetSuperTrackedQuestID() == questID
  PlayToggleSound(not tracked)
  self:RunTrackingAction("worldQuests.superTracking." .. tostring(questID), function()
    if tracked then
      C_SuperTrack.SetSuperTrackedQuestID(0)
    else
      if C_QuestLog.GetQuestWatchType(questID) ~= Enum.QuestWatchType.Manual then
        -- Avoid QuestUtil's shared last-tracked cache and Lua auto-supertracking
        -- path; the engine APIs dispatch the native tracking events themselves.
        C_QuestLog.AddWorldQuestWatch(questID, Enum.QuestWatchType.Automatic)
      end
      C_SuperTrack.SetSuperTrackedQuestID(questID)
    end
    self:MarkDirty("tracking")
  end)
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
  if self.initialized then return Adapter:Attach(adapterCallbacks) end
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
  if not Adapter:Attach(adapterCallbacks) then return false end

  self.initialized = true
  if self.enabled then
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
      if self.enabled and self:TryInitialize() then
        loader:UnregisterAllEvents(); self:RegisterEvents(); self:StartTicker(); self:MarkDirty("structure")
      end
    end)
  end)
end

function Controller:SetEnabled(value)
  local enabled = value == true
  GetDatabase().enabled = enabled
  self.enabled = enabled
  if enabled then
    if not self:TryInitialize() then
      self:StartLoader()
      return
    end
    self:RegisterEvents()
    self:StartTicker()
    self:MarkDirty("structure")
  else
    core:CancelDeferredOwner("worldQuests")
    Adapter:Detach()
    loader:UnregisterAllEvents()
    eventFrame:UnregisterAllEvents()
    self:StopTicker()
    self:ClearDirtyFlags()
    self:ClearPendingTrackingActions()
    UI:Clear()
    wipe(self.entries)
    wipe(self.byQuestID)
    Model:ClearVolatileCaches()
  end
end

function Controller:Start()
  if self.started then return end
  self.started = true
  self.enabled = GetDatabase().enabled == true
  if not self.enabled then return end
  if self:TryInitialize() then
    self:RegisterEvents()
    self:StartTicker()
    self:MarkDirty("structure")
    return
  end
  self:StartLoader()
end

function Controller:Stop()
  self.started = false
  self.enabled = false
  core:CancelDeferredOwner("worldQuests")
  Adapter:Detach()
  eventFrame:UnregisterAllEvents()
  loader:UnregisterAllEvents()
  self:StopTicker()
  self:ClearDirtyFlags()
  self:ClearPendingTrackingActions()
  UI:Clear()
  wipe(self.entries)
  wipe(self.byQuestID)
  Model:ClearVolatileCaches()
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
