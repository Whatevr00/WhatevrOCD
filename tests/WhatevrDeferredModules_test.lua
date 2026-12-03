local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

wipe = function(value) for key in pairs(value) do value[key] = nil end end
issecretvalue = function() return false end

local function SchedulerCore()
  local core = { deferred={}, protectedErrors={} }
  function core:Defer(key, _, callback, owner)
    local existing = self.deferred[key]
    if existing then existing.callback, existing.owner = callback, owner; return true end
    self.deferred[key] = { callback=callback, owner=owner }
    return true
  end
  function core:CancelDeferred(key)
    local found = self.deferred[key] ~= nil
    self.deferred[key] = nil
    return found
  end
  function core:CancelDeferredOwner(owner)
    local count = 0
    for key, entry in pairs(self.deferred) do
      if entry.owner == owner then self.deferred[key] = nil; count = count + 1 end
    end
    return count
  end
  function core:RunProtected(_, _, callback) return pcall(callback) end
  return core
end

local function Count(values)
  local count = 0
  for _ in pairs(values) do count = count + 1 end
  return count
end

-- Auto Potion: repeated inventory signals coalesce and disabling removes the pending update.
local potionCore = SchedulerCore()
potionCore.AutoPotion = { enabled=true, Catalog={} }
function potionCore:Print() end
assert(loadfile("WhatevrAutoPotion_macros.lua"))("WhatevrOCD", potionCore)
local reconciles = 0
potionCore.AutoPotion.ReconcileMacros = function() reconciles = reconciles + 1 end
potionCore.AutoPotion:ScheduleMacroUpdate()
potionCore.AutoPotion:ScheduleMacroUpdate()
Check(Count(potionCore.deferred) == 1, "Auto Potion updates must coalesce")
potionCore.AutoPotion:StopMacroUpdates()
Check(Count(potionCore.deferred) == 0 and reconciles == 0, "stopping Auto Potion must cancel its queued macro update")

-- World Quest tracking requests retain click intent across deferred work and combat.
local worldCore = SchedulerCore()
function worldCore:RunDeferred(key)
  local entry = self.deferred[key]
  self.deferred[key] = nil
  if entry then entry.callback() end
end
local frames = {}
CreateFrame = function()
  local frame = { events={} }
  function frame:SetScript(_, callback) self.callback = callback end
  function frame:RegisterEvent(event) self.events[event] = true end
  function frame:UnregisterAllEvents() wipe(self.events) end
  frames[#frames + 1] = frame
  return frame
end
C_Timer = { NewTicker=function() return { Cancel=function() end } end }
local adapter = {
  IsVisible=function() return true end, IsReady=function() return true end,
  Attach=function() return true end, Detach=function() end, GetDisplayMapID=function() return nil end,
}
worldCore.worldQuests = {
  Model={ ClearVolatileCaches=function() end },
  UI={ Clear=function() end, Initialize=function() return true end },
  Adapter=adapter,
}
function worldCore:RegisterDatabaseRootKey() return true end
function worldCore:PruneDatabaseTable() end
function worldCore:RegisterGeneralSetting() end
function worldCore:RegisterModule(_, module) self.module = module end
local inCombat = false
local trackedQuests = {}
local superTrackedQuestID = 0
local waypoints, sounds = {}, {}
local onAddWatch
InCombatLockdown = function() return inCombat end
SOUNDKIT = { IG_MAINMENU_OPTION_CHECKBOX_ON=1, IG_MAINMENU_OPTION_CHECKBOX_OFF=2 }
PlaySound = function(sound) sounds[#sounds + 1] = sound end
local watchTypes = {}
C_QuestLog = {
  GetQuestWatchType=function(questID) return watchTypes[questID] end,
  AddWorldQuestWatch=function(questID, watchType)
    Check(not inCombat, "Quest-watch APIs must not run during combat")
    trackedQuests[#trackedQuests + 1] = questID
    watchTypes[questID] = watchType
    if onAddWatch then onAddWatch(questID) end
  end,
  RemoveWorldQuestWatch=function(questID)
    Check(not inCombat, "Quest-watch APIs must not run during combat")
    trackedQuests[#trackedQuests + 1] = -questID
    watchTypes[questID] = nil
  end,
}
C_SuperTrack = {
  GetSuperTrackedQuestID=function() return superTrackedQuestID end,
  SetSuperTrackedQuestID=function(questID)
    Check(not inCombat, "Waypoint APIs must not run during combat")
    waypoints[#waypoints + 1] = questID
    superTrackedQuestID = questID
  end,
}
Enum = { QuestWatchType={ Manual=1, Automatic=2 } }
QuestUtil = {
  TrackWorldQuest=function() error("Must not enter shared native tracking helpers") end,
  UntrackWorldQuest=function() error("Must not rebuild native objective trackers from addon code") end,
}
assert(loadfile("WhatevrWorldQuests.lua"))("WhatevrOCD", worldCore)
local world = worldCore.worldQuests.Controller
local trackingKey = "worldQuests.trackingActions"
local function RunTracking() worldCore:RunDeferred(trackingKey) end
local function LeaveCombat()
  inCombat = false
  Check(frames[1].events.PLAYER_REGEN_ENABLED, "the active controller must subscribe to combat end")
  frames[1].callback(frames[1], "PLAYER_REGEN_ENABLED")
end
worldCore.module:OnEnable()
worldCore:RunDeferred("worldQuests.refresh")

world:ToggleTracking(101)
world:ToggleTracking(101)
RunTracking()
Check(#trackedQuests == 0 and sounds[1] == 1 and sounds[2] == 2,
  "two same-frame watch toggles must cancel and play the intended sounds")
inCombat = true
world:ToggleTracking(101)
RunTracking()
Check(#trackedQuests == 0, "World Quest tracking must not invoke Blizzard tracking APIs during combat")
world:ToggleTracking(101)
world:ToggleTracking(102)
world:ToggleTracking(101)
Check(Count(worldCore.deferred) == 1, "queued tracking actions must share a deferred flush")
LeaveCombat()
Check(trackedQuests[1] == 102 and trackedQuests[2] == 101,
  "queued changes after a cancelled watch must resume in click order")
world:ToggleTracking(101)
RunTracking()
Check(trackedQuests[3] == -101 and watchTypes[101] == nil,
  "Untracking must remove the watch through the engine API without native Lua helpers")
world:ToggleSuperTracking(103)
RunTracking()
Check(superTrackedQuestID == 103 and watchTypes[103] == Enum.QuestWatchType.Automatic,
  "Supertracking must add an automatic watch and set the engine's supertracked quest")
world:ToggleSuperTracking(104)
world:ToggleSuperTracking(104)
RunTracking()
Check(superTrackedQuestID == 103 and #waypoints == 1 and watchTypes[104] == nil,
  "two waypoint toggles must preserve the previous waypoint and avoid adding a watch")
inCombat = true
world:ToggleSuperTracking(103)
RunTracking()
superTrackedQuestID = 202
LeaveCombat()
Check(superTrackedQuestID == 202 and #waypoints == 1, "a stale waypoint clear must leave a replacement waypoint alone")
world:ToggleSuperTracking(202)
RunTracking()
Check(superTrackedQuestID == 0, "Clicking the supertracked quest again must clear navigation")

world:ToggleSuperTracking(106)
world:ToggleTracking(106)
RunTracking()
Check(trackedQuests[#trackedQuests - 1] == 106 and trackedQuests[#trackedQuests] == -106,
  "a queued waypoint must be visible to a subsequent watch toggle for that quest")

inCombat = true
world:ToggleTracking(107)
world:ToggleTracking(108)
RunTracking()
onAddWatch = function() inCombat = true; onAddWatch = nil end
LeaveCombat()
Check(watchTypes[107] and not watchTypes[108], "combat resuming during a flush must leave subsequent actions pending")
LeaveCombat()
Check(watchTypes[108] == Enum.QuestWatchType.Manual, "remaining actions must run at the next combat end")

local watchCount = #trackedQuests
onAddWatch = function() inCombat = true; onAddWatch = nil end
world:ToggleSuperTracking(109)
RunTracking()
Check(watchTypes[109] == Enum.QuestWatchType.Automatic and superTrackedQuestID ~= 109,
  "combat after setting an automatic watch must defer the waypoint itself")
LeaveCombat()
Check(superTrackedQuestID == 109 and #trackedQuests == watchCount + 1,
  "resuming an interrupted waypoint request must not repeat the automatic watch")

world:ToggleTracking(110)
world:ToggleTracking(111)
onAddWatch = function() world:SetEnabled(false); onAddWatch = nil end
RunTracking()
Check(watchTypes[110] and not watchTypes[111], "disabling during a flush must discard remaining tracking actions")
world:SetEnabled(true)
LeaveCombat()
world:ToggleTracking(112)
world:Stop()
RunTracking()
Check(not watchTypes[111] and not watchTypes[112], "re-enabling must not bring back cancelled tracking actions")
Check(Count(worldCore.deferred) == 0, "stopping World Quests must cancel owned actions")

-- Combat Indicators: repeated dispel checks for a spell share one verification chain.
local combatCore = SchedulerCore()
local combatFrame
CreateFrame = function()
  local frame = { events={} }
  function frame:SetScript(_, callback) self.callback = callback end
  function frame:UnregisterAllEvents() wipe(self.events) end
  combatFrame = combatFrame or frame
  return frame
end
local values = { failedActionAlerts=true, failedDispelEnabled=true, spellCooldownIndicator=false }
local combatController
combatCore.FeatureDomains = {
  active=true,
  RegisterDomain=function() return true end,
  RegisterController=function(_, _, controller) combatController = controller; return true end,
  IsEnabled=function(_, _, key) return values[key] == true end,
  Get=function(_, _, key) return values[key] end,
}
GetTime = function() return 10 end
assert(loadfile("WhatevrCombatIndicators.lua"))("WhatevrOCD", combatCore)
combatFrame.callback(combatFrame, "UNIT_SPELLCAST_SUCCEEDED", "player", nil, 475)
combatFrame.callback(combatFrame, "UNIT_SPELLCAST_SUCCEEDED", "player", nil, 475)
combatFrame.callback(combatFrame, "UNIT_SPELLCAST_SUCCEEDED", "player", nil, 527)
Check(Count(combatCore.deferred) == 2, "dispel verification must coalesce per spell")
combatController.Disable()
Check(Count(combatCore.deferred) == 0, "disabling Combat Indicators must cancel all verification work")

print("WhatevrDeferredModules tests passed")
