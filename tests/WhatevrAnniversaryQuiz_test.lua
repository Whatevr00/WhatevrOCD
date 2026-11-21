local loadfile = dofile("tests/helpers/AddonSource.lua").LoadFile
local secret = {}
local core = {}
function core.SafeCall(fn, ...)
  if type(fn) ~= "function" then return false end
  local ok, result = pcall(fn, ...)
  if not ok or result == secret then return false end
  return true, result
end
function core.SafeCallValues(fn, ...)
  local ok, result = core.SafeCall(fn, ...)
  if ok then return result end
end
function core.SafeFieldValue(object, key)
  if type(object) ~= "table" or object == secret then return end
  return core.SafeCallValues(function() return object[key] end)
end
assert(loadfile("WhatevrAnniversaryQuiz.lua"))("WhatevrOCD", core)
local quiz = core.AnniversaryQuiz
local options, selections = {}, {}
C_GossipInfo = {
  GetOptions = function() return options end,
  SelectOption = function(id) selections[#selections + 1] = id end,
}
local function Answer(npcID, expected)
  local before = #selections
  assert(quiz:TryAnswer(npcID) == (expected ~= nil))
  assert(#selections == before + (expected and 1 or 0))
  if expected then assert(selections[#selections] == expected) end
end
options = {{gossipOptionID=900001}, {gossipOptionID=111336,name="Localized answer"}, {gossipOptionID=900002}}
Answer(110034, 111336)
options = {options[2], options[3], options[1]}
Answer(110035, 111336)
options = {{gossipOptionID=41523,name="A classic question"}}
Answer(110034, 41523)
Answer(12345)
Answer(nil)
options = {{gossipOptionID=0}, {gossipOptionID=900001}}
Answer(110034)
options = {{gossipOptionID=111336}, {gossipOptionID=41523}}
Answer(110034)
options = {{gossipOptionID=111336}, {gossipOptionID=111336}}
Answer(110034)
options = {secret, {gossipOptionID=secret}, {gossipOptionID="111336"}}
Answer(110034)
options = {setmetatable({}, {__index=function() error("unreadable field") end})}
Answer(110034)
for _, value in ipairs({false, secret, "unavailable"}) do options=value; Answer(110034) end
options = nil
Answer(110034)
C_GossipInfo.GetOptions = function() error("options unavailable") end
Answer(110034)
C_GossipInfo.GetOptions = function() return {{gossipOptionID=111336}} end
C_GossipInfo.SelectOption = nil
Answer(110034)
C_GossipInfo.SelectOption = function() error("selection unavailable") end
Answer(110034)
C_GossipInfo = nil
Answer(110034)

-- Generic gossip must leave historian menus to Auto Quest, even with a different target.
local events, controller, deferred
local domains = {active=true}
function domains:RegisterDomain() end
function domains:RegisterController(_, value) controller=value end
function domains:IsEnabled(_, key) return self.active and key == "autoGossip" end
core.FeatureDomains = domains
function core:Defer(_, _, callback) deferred=callback end
function core:RunProtected(_, _, callback) return callback() end
CreateFrame = function()
  events = {}
  function events:SetScript(_, callback) self.callback=callback end
  function events:UnregisterAllEvents() end
  function events:RegisterEvent() end
  return events
end
local npcID, targetID = 110034, 12345
UnitGUID = function(unit)
  local id = unit == "npc" and npcID or unit == "target" and targetID
  return id and ("Creature-0-1-2-3-" .. id .. "-000001")
end
IsModifierKeyDown = function() return false end
C_GossipInfo = {
  GetOptions=function() return options end,
  SelectOption=function(id) selections[#selections + 1]=id end,
}
assert(loadfile("WhatevrAutomation.lua"))("WhatevrOCD", core)
controller.Initialize()
local function Gossip(expected)
  local before = #selections
  events.callback(events, "GOSSIP_SHOW")
  assert(deferred); local callback=deferred; deferred=nil; callback()
  assert(#selections == before + (expected and 1 or 0))
end
options = {{gossipOptionID=900001}}
Gossip(false)
npcID = 110035
Gossip(false)
npcID, targetID = 12345, 110034
Gossip(true)
options = {{gossipOptionID=111336}}
npcID = 110034
Gossip(false)
print("Anniversary quiz answer and gossip coordination tests passed")
