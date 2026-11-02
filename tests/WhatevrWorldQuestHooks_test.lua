local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

wipe = function(value) for key in pairs(value) do value[key] = nil end end
unpack = unpack or table.unpack
issecretvalue = function(value) return type(value) == "table" and value.secret == true end
Enum = {
  WorldQuestQuality={ Common=1, Rare=2, Epic=3 },
  UIMapType={ Cosmic=0, World=1, Continent=2, Zone=3 },
  InventoryType={ IndexNonEquipType=0 }, ItemClass={ Gem=3 }, ItemGemSubclass={ Artifactrelic=11 },
}
QuestLogQuests_Update = function() end
local secureHooks = 0
local secureCallback
hooksecurefunc = function(_, callback)
  secureHooks = secureHooks + 1
  secureCallback = callback
end

local mapHooks = {}
local mapCallbacks = {}
local failHide = true
QuestMapFrame = {
  HookScript=function(_, event, callback)
    mapHooks[event] = (mapHooks[event] or 0) + 1
    if event == "OnHide" and failHide then error("simulated map hook failure") end
    mapCallbacks[event] = callback
  end,
}
local contentsHooks = 0
QuestScrollFrame = {
  Contents={ HookScript=function() contentsHooks = contentsHooks + 1 end },
}

local core = { worldQuests={} }
local errors = {}
geterrorhandler = function() return function(message) errors[#errors + 1] = message end end
local protectedErrors = {}
function core:RunProtected(key, label, callback)
  local results = { pcall(callback) }
  local succeeded, result = results[1], results[2]
  if succeeded then protectedErrors[key] = nil; return unpack(results) end
  if not protectedErrors[key] then
    protectedErrors[key] = true
    geterrorhandler()(("WhatevrOCD %s failed: %s"):format(label, tostring(result)))
  end
  return false, result
end
function core.SafeCall(callback, ...)
  if type(callback) ~= "function" then return false end
  local results = { pcall(callback, ...) }
  if not results[1] then return false, results[2] end
  for index = 2, #results do if issecretvalue(results[index]) then return false, "secret value" end end
  return unpack(results)
end
function core.SafeCallValues(callback, ...)
  local succeeded, a, b, c, d, e, f, g, h = core.SafeCall(callback, ...)
  if succeeded then return a, b, c, d, e, f, g, h end
end
function core.SafeFieldValue(object, field)
  local succeeded, result = core.SafeField(object, field)
  if succeeded then return result end
end
function core.SafeField(value, key)
  if type(value) ~= "table" or issecretvalue(value) then return false end
  local succeeded, field = pcall(function() return value[key] end)
  if not succeeded or issecretvalue(field) then return false end
  return true, field
end
assert(loadfile("WhatevrWorldQuests_ui.lua"))("WhatevrOCD", core)
local adapter = core.worldQuests.Adapter

local nativeTooltipCalls = 0
local tooltipLines = {}
GameTooltip = {
  SetOwner=function(self, owner, anchor) self.owner, self.anchor = owner, anchor end,
  GetOwner=function(self) return self.owner end,
  SetText=function(self, text) self.title = text; tooltipLines = {} end,
  AddLine=function(_, text) tooltipLines[#tooltipLines + 1] = text end,
  Show=function(self) self.shown = true end,
  IsShown=function(self) return self.shown end,
  Hide=function(self) self.shown = false end,
}
TaskPOI_OnEnter = function() nativeTooltipCalls = nativeTooltipCalls + 1 end
securecallfunction = function(callback, ...) return callback(...) end
SecondsToTime = function(seconds) return tostring(seconds) .. " seconds" end
TIME_REMAINING = "Time Remaining:"
local tooltipRow = { whatevrEntry={
  questID=101, title="A Scorched Mirror", timeLeftMinutes=5,
  rewards={
    {kind="item", name="Ossified Relic", quantity=10, texture=123, r=0.64,g=0.21,b=0.93},
    {kind="currency", name="Zul'jarra's Forces", quantity=150, texture=456},
  },
} }
adapter:ShowTooltip(tooltipRow)
Check(nativeTooltipCalls == 0,
  "addon rows must not enter Blizzard's shared quest/widget tooltip builder, even with securecallfunction")
Check(GameTooltip.owner == tooltipRow and GameTooltip.anchor == "ANCHOR_RIGHT" and GameTooltip.shown,
  "World Quest summaries must be anchored to the hovered row")
Check(GameTooltip.title == "A Scorched Mirror" and #tooltipLines == 5
  and tooltipLines[1] == "|cffffff00Time Left:|r 300 seconds"
  and tooltipLines[4] == "|T456:20:20:0:0|t 150 Zul'jarra's Forces"
  and tooltipLines[5] == "|T123:20:20:0:0|t 10 |cffa336edOssified Relic|r",
  "reward tooltip must include description, currency-first icons and counts, and quality-colored item names")
tooltipRow.whatevrEntry.rewards = {{kind="item", name="Equipment", quantity=1, text=246, texture=789}}
adapter:ShowTooltip(tooltipRow)
Check(tooltipLines[4] == "|T789:20:20:0:0|t 1 |cffffffffEquipment|r",
  "equipment quantity must not be confused with its item level")
GetCoinTextureString = nil
C_CurrencyInfo = {GetCoinTextureString=function(copper)
  Check(copper == 12345, "coin formatter must receive copper rather than rounded gold")
  return "1 gold 23 silver 45 copper"
end}
tooltipRow.whatevrEntry.rewards = {{kind="money", money=12345, text="1", texture=789}}
adapter:ShowTooltip(tooltipRow)
Check(tooltipLines[4] == "1 gold 23 silver 45 copper",
  "money tooltips must use the namespaced formatter without the removed global")
adapter:HideTooltip({})
Check(GameTooltip.shown, "leaving another row must not hide the current tooltip")
adapter:HideTooltip(tooltipRow)
Check(not GameTooltip.shown, "leaving the owning row must hide its tooltip")
tooltipRow.whatevrEntry = { title="No rewards yet" }
adapter:ShowTooltip(tooltipRow)
Check(GameTooltip.title == "No rewards yet" and tooltipLines[3] == "Reward information is loading.",
  "uncached rewards must show a loading message instead of a misleading empty summary")
C_TaskQuest = {GetQuestInfoByQuestID=function() return "Predators and Prey", 42 end}
C_Reputation = {GetFactionDataByID=function() return {name="Zul'jarra's Forces"} end}
C_QuestLog = {GetQuestObjectives=function() return {
  {text="0/10 Ravenous Predators slain", finished=false},
  {text="0/6 Wildlife Resuscitated", finished=false},
  {text={secret=true}},
} end}
tooltipRow.whatevrEntry = {questID=101, title="Predators and Prey", timeLeftMinutes=3600}
adapter:ShowTooltip(tooltipRow)
Check(GameTooltip.title == "Predators and Prey" and tooltipLines[1] == "Zul'jarra's Forces"
  and tooltipLines[3] == "- 0/10 Ravenous Predators slain"
  and tooltipLines[4] == "- 0/6 Wildlife Resuscitated" and tooltipLines[6] == "Rewards",
  "quest faction, time, and readable objective progress must precede rewards")

Check(not adapter:Attach({}), "World Quest attachment must remain incomplete when one hook fails")
failHide = false
Check(adapter:Attach({}) == true, "World Quest attachment must retry its missing hook")
Check(secureHooks == 1 and mapHooks.OnShow == 1 and mapHooks.OnHide == 2 and contentsHooks == 1,
  "World Quest attachment must not duplicate hooks that already succeeded")

adapter:Attach({ onShow=function() error("simulated callback failure") end })
Check(pcall(mapCallbacks.OnShow), "World Quest hook callback failures must be contained")
Check(#errors == 1, "a World Quest hook callback failure must be reported")
Check(pcall(mapCallbacks.OnShow) and #errors == 1, "repeated World Quest callback failures must be suppressed")

-- Completing the last world quest clears our rows. It must not rebuild
-- Blizzard's pooled quest frames merely to restore an empty-list message.
local nativeRefreshes = 0
QuestLogQuests_Update = function() nativeRefreshes = nativeRefreshes + 1 end
local function Message(shown)
  return {
    shown=shown,
    IsShown=function(self) return self.shown end,
    Hide=function(self) self.shown = false end,
    Show=function(self) self.shown = true end,
  }
end
local empty, noResults = Message(true), Message(false)
QuestScrollFrame.EmptyText, QuestScrollFrame.NoSearchResultsText = empty, noResults
adapter:HideEmptyMessages()
adapter:HideEmptyMessages()
Check(not empty.shown and not noResults.shown, "addon rows must hide native empty messages")
local header = Message(false)
header.SetPoint = function() end
header.SetText = function() end
header.SetScript = function() end
CreateFrame = function() return header end
local releases, layouts = 0, 0
CreateFramePool = function() return { ReleaseAll=function() releases = releases + 1 end } end
QuestScrollFrame.Contents.Layout = function() layouts = layouts + 1 end
local ui = core.worldQuests.UI
Check(ui:Initialize({}), "completion fixture must initialize the world-quest UI")
header:Show()
ui.rowsByQuestID[101] = {}
ui.order[1] = 101
ui:Render({}, false)
Check(releases == 1 and layouts == 1 and not header.shown and next(ui.rowsByQuestID) == nil,
  "completing the last quest must release rows, hide the header, and update layout")
Check(empty.shown and not noResults.shown and nativeRefreshes == 0,
  "completion must restore only hidden messages without calling the native quest rebuild")
ui:Clear()
Check(layouts == 1 and nativeRefreshes == 0, "repeated cleanup must not rebuild native quests")
adapter:HideEmptyMessages()
-- Simulate a native refresh replacing empty text with a search result message.
empty:Hide()
noResults:Show()
secureCallback()
adapter:HideEmptyMessages()
adapter:RestoreEmptyMessages()
Check(not empty.shown and noResults.shown, "native refreshes must invalidate stale visibility snapshots")
adapter:RestoreEmptyMessages()
Check(nativeRefreshes == 0, "restoring messages must never trigger a native quest rebuild")

C_Map = { GetMapInfo=function() return { mapType=Enum.UIMapType.Zone } end }
C_TaskQuest = { GetQuestsOnMap=function() return { secret=true } end }
assert(loadfile("WhatevrWorldQuests_model.lua"))("WhatevrOCD", core)
local entries = core.worldQuests.Model:Collect(1, "", adapter)
Check(type(entries) == "table" and #entries == 0, "secret World Quest query data must be skipped without aborting collection")

-- Exercise reward layout on addon-owned text, without native frame geometry.
local layoutRow
for index = 1, 20 do
  local name, value = debug.getupvalue(ui.Relayout, index)
  if not name then break end
  if name == "LayoutRow" then layoutRow = value; break end
end
Check(type(layoutRow) == "function", "reward layout must be available")
BreakUpLargeNumbers = tostring
local rewardText = {
  Show=function(self) self.shown=true end,
  SetShown=function(self, value) self.shown=value end,
  IsShown=function(self) return self.shown end,
  SetTextColor=function() end,
  SetText=function(self, value) self.text=value end,
  GetText=function(self) return self.text end,
  SetWidth=function(self, value) self.width=value end,
  GetUnboundedStringWidth=function(self)
    local plain = self.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "####")
    return #plain * 5
  end,
}
local rewards = {
  {kind="item", text=10, quantity=10, texture=123},
  {kind="currency", text=150, quantity=150, texture=456},
}
local rewardRow = {WhatevrRewardText=rewardText, whatevrEntry={rewards=rewards}}
layoutRow(rewardRow)
Check(rewardText.text:find("10|r", 1, true) and rewardText.text:find("150|r", 1, true)
  and rewardText.text:find("|T123:", 1, true) and rewardText.text:find("|T456:", 1, true)
  and not rewardText.text:find("+", 1, true), "two rewards must each show their own amount and icon")
rewards[3] = {kind="money", text="123456789", texture=789}
layoutRow(rewardRow)
Check(rewardText.width <= 110 and rewardText.text:find("|cff999999+", 1, true),
  "overflow must be separately muted and remain inside the reward budget")
rewardRow.whatevrEntry.rewards = {{kind="item", text=246, quantity=1, texture=123}}
layoutRow(rewardRow)
Check(rewardText.text:find("246|r", 1, true), "equipment must retain item level in the list")
rewardRow.whatevrEntry.rewards = {}
layoutRow(rewardRow)
Check(rewardText.text == "" and not rewardText.shown and rewardText.width == 0,
  "pooled rows must clear stale rewards")

print("WhatevrWorldQuest hook tests passed")
