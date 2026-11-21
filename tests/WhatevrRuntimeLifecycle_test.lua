local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

wipe = function(value) for key in pairs(value) do value[key] = nil end end
local frames = {}
local function NewRegion()
  local value = { shown=true }
  function value:Show() self.shown = true end
  function value:Hide() self.shown = false end
  function value:IsShown() return self.shown end
  function value:SetShown(shown) self.shown = shown == true end
  function value:GetStringWidth() return 70 end
  function value:GetWidth() return 26 end
  function value:GetHeight() return 30 end
  function value:GetSize() return 108, 30 end
  function value:GetCenter() return 500, 400 end
  function value:RegisterForClicks(...) self.clicks = {...} end
  function value:SetChecked(checked) self.checked = checked end
  function value:GetChecked() return self.checked end
  for _, method in ipairs({
    "SetSize", "SetPoint", "SetClampedToScreen", "SetMovable", "SetFrameStrata", "SetTexture", "SetWidth",
    "SetGradient", "SetColorTexture", "SetFontObject", "SetText", "ClearAllPoints", "SetTextColor", "SetHitRectInsets",
    "EnableMouse", "RegisterForDrag", "StartMoving", "StopMovingOrSizing", "SetScript", "SetAlpha", "SetChecked",
  }) do value[method] = value[method] or function() end end
  return value
end

CreateColor = function() return {} end
UIParent = NewRegion()
function UIParent:GetSize() return 1000, 800 end
CreateFrame = function(_, _, _, template)
  local frame = NewRegion()
  frame.events, frame.scripts = {}, {}
  function frame:RegisterEvent(event) self.events[event] = true end
  function frame:IsEventRegistered(event) return self.events[event] == true end
  function frame:RegisterUnitEvent(event, ...)
    self.events[event] = true
    self.unitEvents = self.unitEvents or {}
    self.unitEvents[event] = { ... }
  end
  function frame:UnregisterEvent(event) self.events[event] = nil end
  function frame:UnregisterAllEvents() wipe(self.events) end
  function frame:SetScript(event, callback) self.scripts[event] = callback end
  function frame:CreateTexture() return NewRegion() end
  function frame:CreateFontString() return NewRegion() end
  if template == "UICheckButtonTemplate" then frame.Text = NewRegion() end
  frames[#frames + 1] = frame
  return frame
end

local function BaseCore()
  local value = { deferred={} }
  function value:Defer(key, _, callback, owner) self.deferred[key] = { callback=callback, owner=owner }; return true end
  function value:CancelDeferred(key) local found=self.deferred[key]~=nil; self.deferred[key]=nil; return found end
  function value:CancelDeferredOwner(owner)
    local count=0
    for key, entry in pairs(self.deferred) do if entry.owner==owner then self.deferred[key]=nil; count=count+1 end end
    return count
  end
  function value:RegisterDatabaseRootKey() end
  function value:PruneDatabaseTable(database, allowed) for key in pairs(database) do if not allowed[key] then database[key] = nil end end end
  function value:RegisterGeneralSetting() end
  function value:RegisterModule(_, module) value.module = module end
  function value:TryOptionalRegistration(_, callback) return callback() end
  function value:RunProtected(_, _, callback) return pcall(callback) end
  function value.SafeCall(callback, ...) if type(callback)~="function" then return false end return pcall(callback, ...) end
  function value.SafeCallValues(callback, ...)
    local succeeded, a, b, c, d, e, f, g, h = value.SafeCall(callback, ...)
    if succeeded then return a, b, c, d, e, f, g, h end
  end
  function value.SafeFieldValue(object, field)
    local succeeded, result = value.SafeField(object, field)
    if succeeded then return result end
  end
  function value.SafeField(object,field) if type(object)~="table" then return false end return pcall(function() return object[field] end) end
  function value.SafeMethodResults(object, method)
    local results = { value.SafeMethod(object, method) }
    local succeeded = table.remove(results, 1)
    results.n = #results
    return succeeded, results
  end
  function value.SafeMethod(object,method,...) if type(object)~="table" or type(object[method])~="function" then return false end return pcall(object[method],object,...) end
  return value
end

-- Auto Quest: the emergency module switch must stop quest events and hide its control without changing its saved feature setting.
frames = {}
WhatevrOCDDB = { autoQuest={ enabled=true, x=0, y=-180 } }
IsLoggedIn = function() return true end
local questCore = BaseCore()
local questSetting
local questSlash, questMessages = nil, {}
function questCore:RegisterSlashSubcommand(command, handler)
  Check(command == "autoquest", "Auto Quest must register its NPC exclusion command")
  questSlash = handler
  return true
end
function questCore:Print(message) questMessages[#questMessages + 1] = message end
function questCore:RegisterGeneralSetting(definition) questSetting = definition end
assert(loadfile("WhatevrAnniversaryQuiz.lua"))("WhatevrOCD", questCore)
assert(loadfile("WhatevrAutoQuest.lua"))("WhatevrOCD", questCore)
questCore.module:OnEnable()
local questEvents, questToggle = frames[1], frames[2]
Check(questEvents.events.GOSSIP_SHOW and questToggle.shown, "Auto Quest must enable events and show its toggle")
local selectedQuest
C_GossipInfo = {
  GetActiveQuests=function() return {} end,
  GetAvailableQuests=function() return { { questID=123, isIgnored=false } } end,
  SelectAvailableQuest=function(id) selectedQuest = id end,
}
questEvents.scripts.OnEvent(questEvents, "GOSSIP_SHOW")
Check(selectedQuest == 123, "Auto Quest must preserve false isIgnored fields when selecting available quests")
questCore.module:OnDisable()
Check(not next(questEvents.events) and not questToggle.shown and WhatevrOCDDB.autoQuest.enabled == true, "Auto Quest disable must preserve settings while stopping runtime UI and events")
questSetting.set(false)
questSetting.set(true)
Check(not next(questEvents.events) and WhatevrOCDDB.autoQuest.enabled,
  "changing the Auto Quest preference must not bypass the disabled module")
for _, frame in ipairs(frames) do Check(not next(frame.events), "Auto Quest disable must also stop pending loader events") end
questCore.module:OnEnable()
Check(questEvents.events.GOSSIP_SHOW and questToggle.shown, "Auto Quest must re-enable using its existing frames")
Check(frames[4].events.ADDON_LOADED, "Auto Quest must restore its pending Edit Mode loader")

-- NPC exclusions apply to the interacting NPC across every automatic quest action.
local npcGUID = "Creature-0-1-2-3-12345-000001"
local targetGUID = npcGUID
UnitGUID = function(unit) return unit == "npc" and npcGUID or unit == "target" and targetGUID or nil end
UnitName = function() return "Excluded Quest Giver" end
local questCheck = questToggle.CheckButton
Check(questCheck.clicks[1] == "LeftButtonUp" and questCheck.clicks[2] == "RightButtonUp", "Auto Quest must receive both mouse buttons")
-- CheckButtons may change their checked state before invoking OnClick.
questCheck:SetChecked(false)
questCheck.scripts.OnClick(questCheck, "RightButton")
Check(questCheck:GetChecked() and WhatevrOCDDB.autoQuest.enabled, "Right-click must preserve the enabled Auto Quest state")
Check(WhatevrOCDDB.autoQuest.ignoredNPCs[12345] == "Excluded Quest Giver", "Targeted NPC exclusions must store the NPC ID and name")
local actions = 0
local function QuestAction() actions = actions + 1 end
C_GossipInfo.GetActiveQuests = function() return {{ questID=123, isComplete=true }} end
C_GossipInfo.SelectActiveQuest = QuestAction
C_GossipInfo.SelectAvailableQuest = QuestAction
AcceptQuest, AcknowledgeAutoAcceptQuest, CompleteQuest, GetQuestReward, ConfirmAcceptQuest = QuestAction, QuestAction, QuestAction, QuestAction, QuestAction
QuestGetAutoAccept = function() return false end
IsQuestCompletable = function() return true end
GetNumQuestChoices = function() return 1 end
local questEventNames = { "GOSSIP_SHOW", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_ACCEPT_CONFIRM" }
local function FireQuestEvents()
  for _, event in ipairs(questEventNames) do questEvents.scripts.OnEvent(questEvents, event) end
end
FireQuestEvents()
Check(actions == 0, "Excluded NPCs must block gossip, accepting, completing, rewards, and confirmations")
questCore.module:OnDisable()
questCore.module:OnEnable()
FireQuestEvents()
Check(actions == 0 and WhatevrOCDDB.autoQuest.ignoredNPCs[12345], "NPC exclusions must survive database initialization and module re-enable")
npcGUID = "Creature-0-1-2-3-67890-000001"
FireQuestEvents()
Check(actions == 5, "An excluded target must not block a different interacting NPC")
questSlash("autoquest ignore 67890")
FireQuestEvents()
Check(actions == 5, "Numeric NPC exclusions must take effect immediately")
questSlash("autoquest list")
Check(questMessages[#questMessages]:find("67890", 1, true), "The exclusion list must show saved NPC IDs")
questSlash("autoquest allow 67890")
FireQuestEvents()
Check(actions == 10, "Removing an NPC exclusion must restore automation immediately")
npcGUID = "Vehicle-0-1-2-3-12345-000002"
FireQuestEvents()
Check(actions == 10, "Vehicle NPCs and different spawns must match by NPC ID")
questSlash("autoquest allow")
FireQuestEvents()
Check(actions == 15, "Targeted allow must remove the saved exclusion")
for _, invalid in ipairs({ "-1", "0", "1.5", "inf", "not-an-id" }) do questSlash("autoquest ignore " .. invalid) end
targetGUID = "Player-1-12345"
questSlash("autoquest ignore")
targetGUID = nil
questCheck:SetChecked(false)
questCheck.scripts.OnClick(questCheck, "RightButton")
Check(questCheck:GetChecked() and WhatevrOCDDB.autoQuest.enabled, "Right-click without an NPC must preserve Auto Quest state")
Check(not next(WhatevrOCDDB.autoQuest.ignoredNPCs), "Invalid IDs, players, and missing targets must not create exclusions")
npcGUID = nil
FireQuestEvents()
Check(actions == 20, "Quest events without an NPC must retain existing automation")
questCheck:SetChecked(false)
questCheck.scripts.OnClick(questCheck, "LeftButton")
Check(not WhatevrOCDDB.autoQuest.enabled and not next(questEvents.events), "Left-click must still disable Auto Quest")
local disabledActions = actions
FireQuestEvents()
Check(actions == disabledActions, "Dispatched quest events must not act after the checkbox is unchecked")
questSlash("autoquest status")
Check(questMessages[#questMessages]:find("saved off; floating checkbox off; module on; quest listener off", 1, true),
  "Status must report the live preference, floating checkbox, module, and event subscription")
Check(not WhatevrOCDDB.autoQuest.enabled and actions == disabledActions, "Status must not change quest automation")
local settingsRefreshes = 0
questCore.SettingsPanel = { RefreshValues=function() settingsRefreshes = settingsRefreshes + 1 end }
questSetting.set(true)
Check(questCheck:GetChecked() and questEvents.events.QUEST_DETAIL,
  "Settings must update the floating checkbox and quest subscriptions")
questSetting.set(false)
FireQuestEvents()
Check(actions == disabledActions and not questCheck:GetChecked() and not next(questEvents.events),
  "The settings checkbox must block every quest action immediately")
Check(settingsRefreshes == 2, "Auto Quest changes must refresh the visible settings checkbox")
questSetting.set(true)
local retainedQuestCallback = questEvents.scripts.OnEvent
questCore.module:OnDisable()
for _, event in ipairs(questEventNames) do retainedQuestCallback(questEvents, event) end
Check(actions == disabledActions, "Retained quest callbacks must honor module disable")
questCore.module:OnEnable()
questSetting.set(false)
targetGUID = "Creature-0-1-2-3-98765-000001"
questCheck:SetChecked(true)
questCheck.scripts.OnClick(questCheck, "RightButton")
Check(not questCheck:GetChecked() and not WhatevrOCDDB.autoQuest.enabled and WhatevrOCDDB.autoQuest.ignoredNPCs[98765],
  "Right-click must also exclude NPCs while preserving disabled Auto Quest state")
questCheck:SetChecked(true)
questCheck.scripts.OnClick(questCheck, "LeftButton")
Check(WhatevrOCDDB.autoQuest.enabled and questEvents.events.GOSSIP_SHOW, "Left-click must still enable Auto Quest")
WhatevrOCDDB.autoQuest.ignoredNPCs = { ["12345"]=true, [0]=true, invalid=true, [55]=false }
questCore.module:OnDisable()
questCore.module:OnEnable()
Check(WhatevrOCDDB.autoQuest.ignoredNPCs[12345] == true and WhatevrOCDDB.autoQuest.ignoredNPCs[0] == nil
  and WhatevrOCDDB.autoQuest.ignoredNPCs.invalid == nil and WhatevrOCDDB.autoQuest.ignoredNPCs[55] == nil,
  "Saved exclusions must normalize valid IDs and discard malformed entries")

-- Anniversary answers share Auto Quest's live toggle, quest priority, and exclusions.
local quizSelections = {}
npcGUID = "Creature-0-1-2-3-110034-000001"
targetGUID = "Creature-0-1-2-3-12345-000001"
C_GossipInfo.GetActiveQuests = function() return {} end
C_GossipInfo.GetAvailableQuests = function() return {} end
C_GossipInfo.GetOptions = function() return {{gossipOptionID=900001},{gossipOptionID=111336}} end
C_GossipInfo.SelectOption = function(id) quizSelections[#quizSelections + 1] = id end
local function ShowQuiz() questEvents.scripts.OnEvent(questEvents, "GOSSIP_SHOW") end
ShowQuiz()
Check(#quizSelections == 1 and quizSelections[1] == 111336, "Auto Quest must answer the interacting historian even with another NPC targeted")
npcGUID = "Creature-0-1-2-3-110035-000001"
questSlash("autoquest ignore 110035")
ShowQuiz()
Check(#quizSelections == 1, "Ignored historians must not be answered")
questSlash("autoquest allow 110035")
ShowQuiz()
Check(#quizSelections == 2, "Removing a historian exclusion must restore answers")
questSetting.set(false)
ShowQuiz()
Check(#quizSelections == 2, "Disabling Auto Quest must immediately stop quiz answers")
questSetting.set(true)
local quizCallback = questEvents.scripts.OnEvent
questCore.module:OnDisable()
quizCallback(questEvents, "GOSSIP_SHOW")
Check(#quizSelections == 2, "Retained callbacks must not answer after module disable")
questCore.module:OnEnable()
C_GossipInfo.GetActiveQuests = function() return {{questID=43461,isComplete=true}} end
ShowQuiz()
Check(#quizSelections == 2, "Completed quest turn-ins must take priority over quiz answers")
C_GossipInfo.GetActiveQuests = function() return {} end
C_GossipInfo.GetAvailableQuests = function() return {{questID=43461,isIgnored=false}} end
ShowQuiz()
Check(#quizSelections == 2, "Available quest acceptance must take priority over quiz answers")
C_GossipInfo.GetAvailableQuests = function() return {} end
ShowQuiz()
Check(#quizSelections == 3, "Re-enabled Auto Quest must resume answering")
npcGUID = "Creature-0-1-2-3-12345-000001"
ShowQuiz()
Check(#quizSelections == 3, "Other NPCs must never be answered even when a known option ID is present")

-- Auto Potion: inventory listeners, macro work, and events must be reversible.
frames = {}
local potionCore = BaseCore()
local potionCalls = {}
local potionUpdates = 0
potionCore.AutoPotion = {
  InitializeStore=function() end, RegisterSettings=function() end,
  HaveCatalogCountsChanged=function() return false end,
  ScheduleMacroUpdate=function() potionUpdates = potionUpdates + 1 end,
  HasPendingMacroUpdate=function() return false end, InvalidateMacroIndexes=function() end,
  StopMacroUpdates=function() potionCalls[#potionCalls + 1] = "stop" end,
}
function potionCore:RegisterInventoryBatchListener() potionCalls[#potionCalls + 1] = "listen"; return true end
function potionCore:UnregisterInventoryBatchListener() potionCalls[#potionCalls + 1] = "unlisten"; return true end
assert(loadfile("WhatevrAutoPotion.lua"))("WhatevrOCD", potionCore)
potionCore.module:OnEnable()
Check(frames[1].events.BAG_UPDATE_DELAYED and potionCore.AutoPotion.enabled, "Auto Potion must enable runtime events")
Check(potionUpdates == 1, "enabling Auto Potion after login must reconcile macros immediately")
potionCore.module:OnDisable()
Check(not next(frames[1].events) and not potionCore.AutoPotion.enabled and table.concat(potionCalls, ",") == "listen,stop,unlisten", "Auto Potion must fully stop and unregister")
potionCore.module:OnEnable()
Check(potionUpdates == 2, "re-enabling Auto Potion must reconcile without waiting for a bag change")
potionCore.module:OnDisable()

-- Pet Reminder: watcher events remain available after an emergency disable/re-enable.
frames = {}
local petCore = BaseCore()
petCore.PetReminder = {
  InitializeStore=function() end, InitializeUI=function() end, RegisterSettings=function() end,
  IsSupportedSpecialization=function() return true end, HideReminder=function() end,
  InvalidateSpellModel=function() end,
  EvaluateState=function() return {} end, RenderState=function() end,
}
assert(loadfile("WhatevrPetReminder.lua"))("WhatevrOCD", petCore)
petCore.module:OnEnable()
Check(frames[1].events.PLAYER_ENTERING_WORLD and petCore.PetReminder.enabled, "Pet Reminder must enable watcher events")
Check(petCore.deferred["petReminder.evaluation"], "enabling Pet Reminder after login must evaluate immediately")
Check(table.concat(frames[1].unitEvents.UNIT_HEALTH, ",") == "player,pet",
  "Pet Reminder must filter health events to the player and pet")
frames[1].scripts.OnEvent(frames[1], "PLAYER_ENTERING_WORLD")
Check(next(petCore.deferred) ~= nil, "Pet Reminder must schedule evaluation through its owned queue")
petCore.module:OnDisable()
Check(not next(frames[1].events) and not petCore.PetReminder.enabled and not next(petCore.deferred), "Pet Reminder must stop events and owned deferred work")
petCore.module:OnEnable()
Check(frames[1].events.PLAYER_ENTERING_WORLD, "Pet Reminder must restore watcher events")
Check(petCore.deferred["petReminder.evaluation"], "Pet Reminder must evaluate immediately after re-enabling")

-- Currency: event/listener/slash registrations must all be paired on disable.
frames = {}
WhatevrOCDCharDB = {}
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TT"
CreateFont = function() local font = NewRegion(); function font:SetFont() end; return font end
local currencyCore = BaseCore()
currencyCore.CurrencyData = {}
local currencyCalls = {}
function currencyCore:RegisterInventoryBatchListener() currencyCalls[#currencyCalls + 1] = "listen"; return true end
function currencyCore:UnregisterInventoryBatchListener() currencyCalls[#currencyCalls + 1] = "unlisten"; return true end
function currencyCore:RegisterSlashSubcommand() currencyCalls[#currencyCalls + 1] = "slash"; return true end
function currencyCore:UnregisterSlashSubcommand() currencyCalls[#currencyCalls + 1] = "unslash"; return true end
assert(loadfile("WhatevrCurrency.lua"))("WhatevrOCD", currencyCore)
currencyCore.module:OnEnable()
local currencyEvents
for _, frame in ipairs(frames) do if frame.events.PLAYER_ENTERING_WORLD then currencyEvents = frame end end
Check(currencyEvents and currencyCalls[1] == "listen" and currencyCalls[2] == "slash", "Currency must register runtime inputs")
currencyEvents.scripts.OnEvent(currencyEvents, "PLAYER_UPDATE_RESTING")
Check(next(currencyCore.deferred) ~= nil, "Currency must schedule refresh work through its owned queue")
currencyCore.module:OnDisable()
Check(not next(currencyEvents.events) and not next(currencyCore.deferred) and table.concat(currencyCalls, ",") == "listen,slash,unlisten,unslash", "Currency must unregister runtime inputs and cancel deferred work")

-- Favorite Contacts: its command exists only while the emergency module switch is enabled.
frames = {}
local contactsCore = BaseCore()
local contactsSlash, contactsOpened
contactsCore.FavoriteContacts = {
  Store={ Initialize=function() end, RecordPlayer=function() end },
  UI={ Initialize=function() end, RefreshAll=function() end, Shutdown=function() end, OpenManager=function() contactsOpened = true end },
  Integrations={ Initialize=function() end, Shutdown=function() end },
}
function contactsCore:RegisterSlashSubcommand(command, handler) contactsSlash = { command=command, handler=handler }; return true end
function contactsCore:UnregisterSlashSubcommand(command, handler)
  if contactsSlash and contactsSlash.command == command and contactsSlash.handler == handler then contactsSlash = nil; return true end
  return false
end
assert(loadfile("WhatevrFavoriteContacts.lua"))("WhatevrOCD", contactsCore)
contactsCore.module:OnEnable()
Check(contactsSlash and contactsSlash.command == "contacts", "Favorite Contacts must register its command on enable")
contactsSlash.handler()
Check(contactsOpened == true, "the Favorite Contacts command must open its manager")
contactsCore.module:OnDisable()
Check(contactsSlash == nil, "Favorite Contacts must unregister its command on disable")
contactsCore.module:OnEnable()
Check(contactsSlash and contactsSlash.command == "contacts", "Favorite Contacts must restore its command on re-enable")

-- An incomplete Contacts initialization must not open a partially built UI.
do
  local recoveryCore = BaseCore()
  local command, failUI, failIntegration, opened, shutdowns = nil, true, false, 0, 0
  recoveryCore.FavoriteContacts = {
    Store={ Initialize=function() end, RecordPlayer=function() end },
    UI={
      Initialize=function() if failUI then error("unavailable contacts UI") end end,
      OpenManager=function() opened = opened + 1 end,
      RefreshAll=function() end, Shutdown=function() end,
    },
    Integrations={
      Initialize=function() if failIntegration then error("incomplete contacts integration") end end,
      Shutdown=function() shutdowns = shutdowns + 1 end,
    },
  }
  function recoveryCore:RegisterSlashSubcommand(_, handler) command = handler; return true end
  function recoveryCore:UnregisterSlashSubcommand() return true end
  assert(loadfile("WhatevrFavoriteContacts.lua"))("WhatevrOCD", recoveryCore)
  recoveryCore.module:OnEnable()
  command()
  Check(opened == 0, "Contacts must not open until UI initialization succeeds")
  failUI, failIntegration = false, true
  command()
  Check(opened == 0, "Contacts must also wait for integration initialization")
  recoveryCore.module:OnDisable()
  Check(shutdowns == 1, "disabling Contacts must clean up a partially initialized integration")
  failIntegration = false
  recoveryCore.module:OnEnable()
  command()
  Check(opened == 1, "Contacts initialization must recover on a later attempt")
  recoveryCore.module:OnDisable()
end

-- Stack Tracker must retry initialization and honor its emergency module switch.
do
  local stackCore = BaseCore()
  local createFrame = CreateFrame
  CreateFrame = function() error("temporary tracker frame failure") end
  assert(loadfile("WhatevrStackTracker.lua"))("WhatevrOCD", stackCore)
  Check(not pcall(function() stackCore.StackTracker:Initialize() end), "the initial tracker frame failure must be visible")
  CreateFrame = createFrame
  local before = #frames
  stackCore.StackTracker:Initialize()
  Check(#frames == before + 1 and frames[#frames].scripts.OnEvent,
    "Stack Tracker must retry failed initialization instead of retaining a false ready flag")
  stackCore.StackTracker:SetEnabled(true)
  Check(stackCore.StackTracker:IsEnabled() and not next(frames[#frames].events),
    "changing the Stack Tracker preference must not start a disabled module")
end

print("WhatevrRuntimeLifecycle tests passed")
