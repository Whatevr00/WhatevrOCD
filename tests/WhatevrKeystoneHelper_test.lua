local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local H=dofile("tests/helpers/InventoryHarness.lua")
local core=H.core
local definitions,controllers,values={},{},{}
local domains={active=true}
function domains:RegisterDomain(id,_,defaults) definitions[id]=defaults;values[id]={} end
function domains:RegisterController(id,value) controllers[id]=value end
function domains:Get(id,key) if values[id][key]~=nil then return values[id][key] end return definitions[id][key] end
function domains:Set(id,key,value) values[id][key]=value end
function domains:IsEnabled(id,key) return self.active and self:Get(id,key)==true end
function domains:Apply(id) controllers[id].Apply() end
core.FeatureDomains=domains
local watchers={}
local originalCreate=CreateFrame
CreateFrame=function(...)
  local frame=originalCreate(...);watchers[#watchers+1]=frame;return frame
end
local function Event(event,...)
  for _,frame in ipairs(watchers) do if frame.events[event] then frame:Fire("OnEvent",event,...) end end
end
local party,leader,raid=true,true,false
IsInGroup=function(category) return party and category~=2 end
IsInRaid=function() return raid end
UnitIsGroupLeader=function() return leader end
UnitGUID=function() return "self" end
IsEncounterInProgress=function() return false end
GetInstanceInfo=function() return "Dungeon","party",8,0,5,0,0,2526 end
local prefix,addons,messages,countdowns,readyChecks={}, {}, {}, {},0
C_ChatInfo={
 RegisterAddonMessagePrefix=function(value) prefix[value]=true end,
 SendAddonMessage=function(...) addons[#addons+1]={...} end,
 SendChatMessage=function(...) messages[#messages+1]={...} end,
}
C_PartyInfo={
 DoCountdown=function(seconds)
  countdowns[#countdowns+1]=seconds
  if seconds==0 then Event("CANCEL_PLAYER_COUNTDOWN","self") else Event("START_PLAYER_COUNTDOWN","self",seconds,seconds) end
 end,
 DoReadyCheck=function() readyChecks=readyChecks+1;Event("READY_CHECK","self",35) end,
}
local starts=0
C_ChallengeMode={
 GetSlottedKeystoneInfo=function() return 391,10 end,
 IsChallengeModeActive=function() return false end,
 StartChallengeMode=function() starts=starts+1;Event("CHALLENGE_MODE_START") end,
}
ChallengesKeystoneFrame=CreateFrame("Frame")
ChallengesKeystoneFrame:Hide()
for _,file in ipairs({"WhatevrKeystone.lua"}) do assert(loadfile(file))("WhatevrOCD",core) end
controllers.autoKeystoneStart.Initialize();controllers.keystoneHelper.Initialize()
local helper=core.KeystoneHelper
assert(not helper.pull:IsShown() and not helper.ready:IsShown(),"helper must stay hidden outside the keystone window")
ChallengesKeystoneFrame:Show()
assert(helper.pull:IsShown() and helper.ready:IsShown() and prefix.D4,"party leader must have both controls and the DBM prefix")
helper.ready:Click();helper.ready:Click()
assert(readyChecks==1 and helper.ready:GetText()=="Checking..." and not helper.ready:IsEnabled(),"ready check must not repeat while pending")
Event("READY_CHECK_FINISHED");assert(helper.ready:IsEnabled() and helper.ready:GetText()=="Ready Check")
local function Click(button) helper.pull:Fire("OnClick",button) end
Click("LeftButton")
assert(countdowns[#countdowns]==10 and addons[#addons][1]=="D4" and addons[#addons][2]=="PT\t10\t2526" and addons[#addons][3]=="PARTY", "left click must broadcast captured 10-second Blizzard/DBM countdown")
assert(messages[#messages][1]=="Pull in 10 seconds." and messages[#messages][2]=="PARTY","current party announcements must be preserved")
H:Flush(H.now+5)
assert(starts==0 and helper.pull:GetText()=="Cancel (5s)","helper must show active remaining time without early start")
Click("RightButton")
assert(countdowns[#countdowns]==0 and addons[#addons][2]=="PT\t0\t2526" and helper.pull:GetText()=="Pull Timer","either click must cancel both countdown formats")
H:Flush(H.now+10);assert(starts==0,"cancelled helper countdown must never start the key")
Click("RightButton");assert(countdowns[#countdowns]==5,"right click must use saved 5-second duration")
H:Flush(H.now+5)
assert(starts==1 and not ChallengesKeystoneFrame:IsShown(),"helper countdown must integrate with the automatic keystone start module")
assert(messages[#messages][1]=="Pull now!","finishing and automatic window closure must announce completion, not cancellation")
ChallengesKeystoneFrame:Show();Click("LeftButton");ChallengesKeystoneFrame:Hide();H:Flush(H.now+12)
assert(starts==1 and countdowns[#countdowns]==0,"closing the window must cancel a pending countdown and key start")
ChallengesKeystoneFrame:Show();Click("LeftButton");core.generalSettings.WHATEVROCD_KEYSTONE_HELPER.set(false);H:Flush(H.now+12)
assert(starts==1 and not helper.pull:IsShown() and countdowns[#countdowns]==0,"disabling must cancel local countdown and automatic key start")
core.generalSettings.WHATEVROCD_KEYSTONE_HELPER.set(true)
leader=false;Event("GROUP_ROSTER_UPDATE");assert(not helper.pull:IsShown(),"non-leaders must not receive actionable helper buttons")
local before=#countdowns;Click("LeftButton");assert(#countdowns==before,"cached click callbacks must honor permission changes")
leader=true;Event("GROUP_ROSTER_UPDATE");H.combat=true;Event("PLAYER_REGEN_DISABLED")
assert(not helper.pull:IsShown(),"combat must hide actionable controls");Click("LeftButton");assert(#countdowns==before)
H.combat=false;Event("PLAYER_REGEN_ENABLED");raid=true;Event("GROUP_ROSTER_UPDATE");assert(not helper.pull:IsShown(),"helper must preserve party-only behavior")
raid=false;party=false;Event("GROUP_ROSTER_UPDATE");assert(not helper.pull:IsShown(),"solo players must not have group actions")
party=true;Event("GROUP_ROSTER_UPDATE")
values.autoKeystoneStart.enabled=false;controllers.autoKeystoneStart.Apply()
Click("RightButton");H:Flush(H.now+5)
assert(starts==1 and ChallengesKeystoneFrame:IsShown() and helper.pull:GetText()=="Pull Timer","helper must still finish normally with automatic start disabled")
local hooks=#ChallengesKeystoneFrame.hooks.OnHide
controllers.keystoneHelper.Apply();assert(#ChallengesKeystoneFrame.hooks.OnHide==hooks,"settings changes must not duplicate window hooks")
Click("RightButton");domains.active=false;controllers.keystoneHelper.Disable();controllers.autoKeystoneStart.Disable();H:Flush(H.now+10)
assert(starts==1 and not helper.pull:IsShown() and not helper.ready:IsShown(),"shutdown must cancel work and hide controls")
assert(core.generalSettings.WHATEVROCD_KEYSTONE_HELPER.default,"helper must default enabled")
print("Keystone Helper and automatic-start integration tests passed")
