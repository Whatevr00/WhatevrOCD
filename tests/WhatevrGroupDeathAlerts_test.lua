local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local core={}
local controller,setting
local enabled=true
local domains={active=true}
function domains:RegisterDomain(id,db,defaults)
  assert(id=="groupDeathAlerts" and db==id and defaults.enabled==true)
  local count=0;for _ in pairs(defaults) do count=count+1 end
  assert(count==1,"only the enable toggle may be configurable")
end
function domains:RegisterController(_,value) controller=value end
function domains:IsEnabled() return self.active and enabled end
function domains:Get() return enabled end
function domains:Set(_,_,value) enabled=value end
function domains:Apply() controller.Apply() end
core.FeatureDomains=domains
function core:RegisterGeneralSetting(value) assert(not setting);setting=value end
local secret={}
local function Safe(fn,...)
  if type(fn)~="function" then return false end
  local ok,a,b,c=pcall(fn,...)
  if not ok or a==secret or b==secret or c==secret then return false end
  return true,a,b,c
end
core.SafeCallValues=function(fn,...) local ok,a,b,c=Safe(fn,...);if ok then return a,b,c end end
core.SafeMethod=function(object,key,...) return Safe(object[key],object,...) end
function core:RunProtected(_,_,fn) local ok,err=pcall(fn);assert(ok,err) end
local time,tasks=0,{}
function core:Defer(key,delay,fn,owner) tasks[key]={at=time+delay,fn=fn,owner=owner} end
function core:CancelDeferredOwner(owner) for key,task in pairs(tasks) do if task.owner==owner then tasks[key]=nil end end end
local function Advance(seconds)
  time=time+seconds
  local due={}
  for key,task in pairs(tasks) do if task.at<=time then tasks[key]=nil;due[#due+1]=task.fn end end
  for _,fn in ipairs(due) do fn() end
end
local frames={}
local function Widget()
  local frame={shown=false,events={}}
  function frame:SetScript(key,fn) self[key]=fn end
  function frame:RegisterEvent(event) self.events[event]=true end
  function frame:UnregisterAllEvents() self.events={} end
  function frame:SetPoint(...) self.point={...} end
  function frame:SetSize(...) self.size={...} end
  function frame:SetFrameStrata(value) self.strata=value end
  function frame:EnableMouse(value) self.mouse=value end
  function frame:SetJustifyH(value) self.justify=value end
  function frame:SetFont(...) self.font={...} end
  function frame:SetTextColor(...) self.color={...} end
  function frame:SetText(value) self.value=value end
  function frame:Show() self.shown=true end
  function frame:Hide() self.shown=false end
  function frame:CreateFontString() return Widget() end
  return frame
end
CreateFrame=function() local f=Widget();frames[#frames+1]=f;return f end
UIParent={}
local raid=false
local roster={player={guid="self",name="Me",dead=true},party1={guid="tank",name="Tank",dead=true},party2={guid="healer",name="Healer",dead=true},party3={guid="dps",name="Damage",dead=true}}
IsInRaid=function() return raid end
GetNumSubgroupMembers=function() return 3 end
GetNumGroupMembers=function() return 40 end
UnitGUID=function(unit) return roster[unit] and roster[unit].guid end
UnitName=function(unit) return roster[unit] and roster[unit].name,"Realm" end
UnitClass=function() return "Warrior","WARRIOR" end
GetClassColor=function() return 0.78,0.61,0.43 end
UnitIsDeadOrGhost=function(unit) return roster[unit] and roster[unit].dead end
UnitIsFeignDeath=function(unit) return roster[unit] and roster[unit].feign or false end
PlaySoundFile=function() error("sound must never play") end
C_VoiceChat={SpeakText=function() error("TTS must never play") end}
assert(loadfile("WhatevrGroupDeathAlerts.lua"))("WhatevrOCD",core)
assert(setting.label=="Group Death Alerts" and setting.default and setting.settingsSection=="Group Finder")
controller.Initialize()
local watcher=frames[1]
assert(watcher.events.UNIT_DIED and #frames==1,"idle feature must register only a death watcher without creating a display")
local count=0;for _ in pairs(watcher.events) do count=count+1 end
assert(count==1 and not watcher.OnUpdate,"alerts must not poll or use extra event streams")
local function Death(guid) watcher.OnEvent(watcher,"UNIT_DIED",guid) end
Death("tank")
local display=core.GroupDeathAlerts.frame
assert(display.shown and display.text.value=="|cffc79c6eTank|r died","text must use the class-colored short name and current suffix")
assert(display.point[1]=="CENTER" and display.point[4]==17 and display.point[5]==232,"captured position must be preserved")
assert(display.text.font[1]=="Fonts\\FRIZQT__.TTF" and display.text.font[2]==28 and display.text.font[3]=="OUTLINE","captured font must be preserved")
assert(display.strata=="HIGH" and display.text.color[1]==1 and display.text.color[4]==1 and not display.mouse,"captured white overlay must be click-through")
Advance(1);Death("healer");Advance(1.5)
assert(display.shown and display.text.value:find("Healer",1,true),"new deaths must replace the message and restart its two-second lifetime")
Advance(0.5);assert(not display.shown,"alert must hide after two seconds")
Death("dps");assert(display.shown,"damage role must be included")
controller.Apply();assert(not display.shown and not next(tasks),"apply must cancel the previous display")
for _,guid in ipairs({"outsider","pet",secret}) do Death(guid);assert(not display.shown,"outsider, pet and restricted GUIDs must not alert") end
roster.party1.feign=true;Death("tank");assert(not display.shown,"feign death must be ignored");roster.party1.feign=false
roster.party1.dead=false;Death("tank");assert(not display.shown,"living units must be ignored");roster.party1.dead=true
roster.party1.name=secret;Death("tank");assert(not display.shown,"restricted names must be skipped");roster.party1.name="Tank"
raid=true;roster.raid39={guid="raid39",name="Raider",dead=true};Death("raid39")
assert(display.shown and display.text.value:find("Raider",1,true),"all forty raid slots must be supported")
raid=false;Death("self");assert(display.text.value:find("Me",1,true),"player deaths must preserve the source behavior")
setting.set(false);assert(not display.shown and not next(watcher.events) and not next(tasks),"disabling must cancel the timer, hide text and unregister events")
Death("tank");assert(not display.shown,"persistent callbacks must honor disabled settings")
setting.set(true);Death("tank");assert(display.shown,"reenabling must resume text alerts")
domains.active=false;controller.Disable();assert(not display.shown and not next(tasks) and not next(watcher.events),"shutdown must clean up all work")
print("Text-only Group Death Alerts tests passed")
