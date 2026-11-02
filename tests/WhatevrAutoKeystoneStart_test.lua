local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local core={}
local enabled=true
local domains={active=true}
local controller,setting
function domains:RegisterDomain(id,db,defaults) assert((id=="autoKeystoneStart" or id=="keystoneHelper") and db==id and defaults.enabled) end
function domains:RegisterController(id,value) if id=="autoKeystoneStart" then controller=value end end
function domains:Get() return enabled end
function domains:IsEnabled() return self.active and enabled end
function domains:Set(_,_,value) enabled=value end
function domains:Apply() controller.Apply() end
core.FeatureDomains=domains
function core:RegisterGeneralSetting(value) if value.id=="WHATEVROCD_AUTO_KEYSTONE_START" then setting=value end end
local secret={}
function core.SafeCall(fn,...)
  if type(fn)~="function" then return false end
  local ok,a,b,c=pcall(fn,...)
  if not ok or a==secret or b==secret or c==secret then return false end
  return true,a,b,c
end
core.SafeCallValues=function(fn,...) local ok,a,b,c=core.SafeCall(fn,...);if ok then return a,b,c end end
core.SafeMethod=function(object,key,...) return core.SafeCall(object and object[key],object,...) end
function core:RunProtected(_,_,fn) local ok,err=pcall(fn);assert(ok,err) end
local now,tasks=0,{}
function core:CancelDeferredOwner(owner) for key,task in pairs(tasks) do if task.owner==owner then tasks[key]=nil end end end
function core:Defer(key,delay,fn,owner) tasks[key]={at=now+delay,fn=fn,owner=owner} end
local function Advance(seconds)
  now=now+seconds
  local due={};for key,task in pairs(tasks) do if task.at<=now then tasks[key]=nil;due[#due+1]=task.fn end end
  for _,fn in ipairs(due) do fn() end
end
local watcher={events={}}
function watcher:SetScript(_,fn) self.callback=fn end
function watcher:RegisterEvent(event) self.events[event]=true end
function watcher:UnregisterAllEvents() self.events={} end
CreateFrame=function()
  if not watcher.claimed then watcher.claimed=true;return watcher end
  return {SetScript=function() end,RegisterEvent=function() end,UnregisterAllEvents=function() end}
end
local frame={shown=true,hooks={},installs=0}
function frame:IsShown() return self.shown end
function frame:HookScript(event,fn) self.hooks[event]=fn;self.installs=self.installs+1 end
function frame:Hide() self.shown=false;if self.hooks.OnHide then self.hooks.OnHide() end end
ChallengesKeystoneFrame=frame
local combat,encounter,active=false,false,false
InCombatLockdown=function() return combat end
IsEncounterInProgress=function() return encounter end
UnitGUID=function() return "self" end
local map,level=391,10
local starts=0
local fail=false
C_ChallengeMode={
  GetSlottedKeystoneInfo=function() return map,level end,
  IsChallengeModeActive=function() return active end,
  StartChallengeMode=function() if fail then error("start unavailable") end;starts=starts+1 end,
}
assert(loadfile("WhatevrKeystone.lua"))("WhatevrOCD",core)
assert(setting.default and setting.settingsSection=="Instances","one enabled toggle must be available in Instance Automation")
controller.Initialize()
assert(watcher.events.START_PLAYER_COUNTDOWN and watcher.events.CANCEL_PLAYER_COUNTDOWN and not watcher.OnUpdate,"native events must drive this feature without polling")
local function Event(event,...) watcher.callback(watcher,event,...) end
local function Start(guid,seconds) Event("START_PLAYER_COUNTDOWN",guid or "self",seconds or 5) end
Start();Advance(4.9);assert(starts==0,"must not start before the countdown ends")
Advance(0.1);assert(starts==1 and not frame.shown,"local countdown must start its slotted key once and close the window")
Advance(20);assert(starts==1,"finished countdown must not repeat")
frame.shown=true;Start("other",1);Advance(2);assert(starts==1,"another player's countdown must not start our key")
Start(secret,1);Start("self",secret);Advance(2);assert(starts==1,"restricted countdown data must be ignored")
for _,duration in ipairs({0,-1,math.huge,0/0}) do Start("self",duration);assert(not next(tasks),"invalid durations must not schedule a start") end
map=nil;Start();map=391;Advance(6);assert(starts==1,"inserting a key after the timer starts must not arm it")
Start();Event("CANCEL_PLAYER_COUNTDOWN");Advance(6);assert(starts==1,"cancelling must cancel automatic start")
Start();frame:Hide();frame.shown=true;Advance(6);assert(starts==1,"closing and reopening the keystone window must cancel the original timer")
Start();map=392;Advance(6);assert(starts==1,"changing the slotted dungeon must prevent automatic start");map=391
Start();level=11;Advance(6);assert(starts==1,"changing the slotted key level must prevent automatic start");level=10
Start();combat=true;Advance(6);assert(starts==1,"combat must block a pending automatic start");combat=false
Start();active=true;Advance(6);assert(starts==1,"an already active challenge must not be started again");active=false
Start();encounter=true;Advance(6);assert(starts==1,"encounters must block a pending automatic start");encounter=false
for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_REGEN_DISABLED","CHALLENGE_MODE_START"}) do
  Start();Event(event);Advance(6);assert(starts==1 and not next(tasks),event.." must cancel pending start")
end
Start("self",3);Advance(1);Start("self",6);Advance(3);assert(starts==1,"replacing a countdown must cancel the earlier deadline")
Advance(3);assert(starts==2,"replacement timer must use its new duration")
frame.shown=true;Start();fail=true;Advance(6);assert(starts==2 and frame.shown,"API failure must leave the keystone window available for manual start");fail=false
Start();setting.set(false);Advance(6);assert(starts==2 and not next(tasks) and not next(watcher.events),"disabling must cancel timers and unregister events")
Start();Advance(6);assert(starts==2,"disabled callbacks must not start anything")
setting.set(true);Start();assert(frame.installs==1,"frame hide hook must not duplicate after reconfiguration")
domains.active=false;controller.Disable();Advance(6);assert(starts==2 and not next(tasks),"shutdown must cancel pending work")
print("Automatic keystone start migration tests passed")
