local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local controller,defaults,unitCallback,eventFrame
local options,tasks={},{}
local domains={active=true,definitions={}}
function domains:RegisterDomain(id,_,value) defaults=value;self.definitions[id]={defaults=value} end
function domains:RegisterController(_,value) controller=value end
function domains:Get(_,key) if options[key]~=nil then return options[key] end return defaults[key] end
function domains:IsEnabled(_,key) return self.active and self:Get(nil,key)==true end
local function W(name)
  local w={name=name,shown=true,alpha=1,scale=1,hooks={},color={1,1,1,1},text="",lines=0}
  function w:GetName() return self.name end
  function w:GetText() return self.text end
  function w:SetText(text) self.text=text;self.textWrites=(self.textWrites or 0)+1 end
  function w:GetTextColor() return unpack(self.color) end
  function w:SetTextColor(...) self.color={...};self.colorWrites=(self.colorWrites or 0)+1 end
  function w:IsShown() return self.shown end
  function w:Show() self.shown=true;for _,fn in ipairs(self.hooks.OnShow or {}) do fn(self) end end
  function w:Hide() self.shown=false;for _,fn in ipairs(self.hooks.OnHide or {}) do fn(self) end end
  function w:HookScript(key,fn) self.hooks[key]=self.hooks[key] or {};table.insert(self.hooks[key],fn) end
  function w:GetScale() return self.scale end
  function w:SetScale(value) self.scale=value;self.scaleWrites=(self.scaleWrites or 0)+1 end
  function w:GetOwner() return self.owner end
  function w:GetAnchorType() return self.anchor or "ANCHOR_NONE",self.x or 0,self.y or 0 end
  function w:SetOwner(owner,anchor,x,y) self.owner,self.anchor,self.x,self.y=owner,anchor,x,y end
  function w:NumLines() return self.lines end
  function w:AddDoubleLine(left,right)
    self.lines=self.lines+1
    local l,r=W(),W();l.text,r.text=left,right
    _G[self.name.."TextLeft"..self.lines]=l;_G[self.name.."TextRight"..self.lines]=r
  end
  function w:AddLine(text,_,_,_,wrap)
    self:AddDoubleLine(text,"")
    _G[self.name.."TextLeft"..self.lines].wrapped=wrap
  end
  function w:CreateTexture() self.creations=(self.creations or 0)+1;return W() end
  for _,key in ipairs({"SetTexture","SetSize","ClearAllPoints","SetPoint"}) do w[key]=function() end end
  return w
end
CreateFrame=function()
  eventFrame={events={}}
  function eventFrame:SetScript(_,fn) self.callback=fn end
  function eventFrame:RegisterEvent(event) self.events[event]=true end
  function eventFrame:UnregisterEvent(event) self.events[event]=nil end
  function eventFrame:UnregisterAllEvents() self.events={} end
  return eventFrame
end
local core={FeatureDomains=domains}
function core.SafeCall(fn,...) if type(fn)~="function" then return false end return pcall(fn,...) end
function core.SafeCallValues(fn,...) local ok,a,b,c,d,e=core.SafeCall(fn,...);if ok and a~="secret" and b~="secret" then return a,b,c,d,e end end
function core.SafeMethod(obj,key,...) return core.SafeCall(type(obj)=="table" and obj[key],obj,...) end
local runFieldReads=0
function core.SafeFieldValue(obj,key)
  if key=="challengeModeID" or key=="mapScore" then runFieldReads=runFieldReads+1 end
  if type(obj)=="table" and obj[key]~="secret" then return obj[key] end
end
function core:RunProtected(_,_,fn) fn() end
local now=100
function core:Defer(key,delay,fn)
  if tasks[key] then tasks[key].fn=fn else tasks[key]={at=now+delay,fn=fn} end
end
function core:CancelDeferred(key) tasks[key]=nil end
function core:CancelDeferredOwner() tasks={} end
GetTime=function() return now end
local unit="player"
GameTooltip=W("GameTooltip");GameTooltip.lines=3
function GameTooltip:GetUnit() return "Example",unit end
GameTooltipTextLeft1=W();GameTooltipTextLeft1.text="Example"
GameTooltipTextLeft2=W();GameTooltipTextLeft2.text="<Guild>"
GameTooltipTextLeft3=W();GameTooltipTextLeft3.text="Level 90 Warrior"
Enum={TooltipDataType={Unit=1}}
TooltipDataProcessor={AddTooltipPostCall=function(kind,fn) assert(kind==1);unitCallback=fn end}
hooksecurefunc=function(name,fn) local old=_G[name];_G[name]=function(...) old(...);fn(...) end end
local guids={player="Player-11-self",mouseover="Player-11-other",target="Player-11-external"}
UnitGUID=function(token) return guids[token] end
UnitIsPlayer=function() return true end
UnitIsUnit=function(a,b) return a==b end
UnitName=function(token) return token=="playertarget" and "Target" or "Example","Realm" end
UnitExists=function(token) return token=="playertarget" or token=="mouseovertarget" end
UnitClass=function() return "Warrior","WARRIOR" end
GetClassColor=function() return 0.78,0.61,0.43 end
UnitLevel=function() return 90 end
GetMaxLevelForPlayerExpansion=function() return 90 end
UnitCanAttack=function() return false end
GetGuildInfo=function() return "Guild","Member" end
GetAverageItemLevel=function() return 125,123.4 end
GetItemLevelColor=function() return 0.2,1,0.2 end
C_SpecializationInfo={GetSpecialization=function() return 1 end,GetSpecializationInfo=function() return 71,"Arms" end,GetInspectSpecialization=function() return 72 end}
GetSpecializationInfoByID=function() return 72,"Fury" end
local combat=false
InCombatLockdown=function() return combat end
CanInspect=function() return true end
local notified,clears=0,0
local immediateInspect
NotifyInspect=function(token)
  notified=notified+1
  if immediateInspect then eventFrame.callback(eventFrame,"INSPECT_READY",guids[token]) end
end
ClearInspectPlayer=function() clears=clears+1 end
C_PaperDollInfo={GetInspectItemLevel=function() return 130.5 end}
C_PlayerInfo={GetPlayerMythicPlusRatingSummary=function() return {currentSeasonScore=2000,runs={{challengeModeID=1,mapScore=250,bestRunLevel=10,bestRunDurationMS=500000}}} end}
C_ChallengeMode={GetMapTable=function() return {1,2} end,GetMapUIInfo=function(id) return "Dungeon "..id,nil,1000 end,GetDungeonScoreRarityColor=function() return {GetRGB=function() return 0.5,0.2,1 end} end}
core.TooltipRealms={Get=function() return {locale="enUS",rules="PvE",timezone="America/Chicago",connected={"Realm","Other Realm"}} end,Flag=function() return "ourflag.tga" end,FromFullName=function(self) return self:Get() end}
C_LFGList={GetSearchResultInfo=function() return {leaderName="Leader-Realm"} end,GetApplicantMemberInfo=function() return "Applicant-Realm" end}
GameTooltip_SetDefaultAnchor=function(tooltip,parent) tooltip:SetOwner(parent,"ANCHOR_NONE",0,0) end
LFGListUtil_SetSearchEntryTooltip=function() end
LFGListSearchEntry_Update=function() end
LFGListApplicationViewer_UpdateApplicantMember=function() end
assert(loadfile("WhatevrTooltipDetails.lua"))("WhatevrOCD",core)
assert(defaults.enabled and defaults.itemLevel and defaults.mythic and defaults.realm and not defaults.specialization)
assert(defaults.guildRed==nil and defaults.guildGreen==nil and defaults.guildBlue==nil,"removed guild-color settings must not remain in the saved schema")
options.guildRed,options.guildGreen,options.guildBlue=0,0,0
options.specialization=true;options.inspectModifier=true;options.inspectModifierKey="SHIFT"
options.realmLanguage=true;options.realmType=true;options.realmTimezone=true
options.target=false
options.targetColor="NONE";options.targetRealm="HIDE"
options.anchor="DEFAULT"
options.offsetX,options.offsetY,options.scale=-100,50,1.5
local shift=true
IsShiftKeyDown=function() return shift end
options.mythicScore=false;options.mythicDungeons=false;options.mythicModifier=false
controller.Initialize();unitCallback(GameTooltip)
local function Find(label)
  for i=1,GameTooltip.lines do
    local l,r=_G["GameTooltipTextLeft"..i],_G["GameTooltipTextRight"..i]
    if l and l.text==label then return r and r.text end
  end
end
assert(Find("Item level")=="123.4" and Find("Targeting")=="Target-Realm","item level and target must match the hovered unit")
for index=1,GameTooltip.lines do
  if _G["GameTooltipTextLeft"..index].text=="Targeting" then
    local color=_G["GameTooltipTextRight"..index].color
    assert(color[1]==0.78 and color[2]==0.61 and color[3]==0.43,"target must always use class colors despite old saved preferences")
  end
end
assert(Find("Connected realms")=="Realm, Other Realm" and not Find("Realm language") and not Find("Realm type") and not Find("Realm time zone"),"removed realm fields must stay hidden despite old saved values")
assert(Find("Mythic+ score"):find("2000",1,true) and Find("Dungeon 1")=="+++10" and Find("Dungeon 2")=="0","rating, upgrades and missing season runs must be shown")
assert(GameTooltipTextLeft2.color[1]==1 and GameTooltipTextLeft2.color[2]==0.82 and GameTooltipTextLeft2.color[3]==0,"fixed yellow guild tint must ignore removed saved color preferences")
assert(not Find("Specialization") and not Find("Guild rank") and eventFrame.events.MODIFIER_STATE_CHANGED,"inactive profile options must stay off")
local function TooltipWrites()
  local writes=0
  for index=1,GameTooltip.lines do
    local left,right=_G["GameTooltipTextLeft"..index],_G["GameTooltipTextRight"..index]
    writes=writes+(left and left.textWrites or 0)+(right and right.textWrites or 0)+(left and left.colorWrites or 0)+(right and right.colorWrites or 0)
  end
  return writes
end
local textBefore=TooltipWrites()
for index=1,20 do unitCallback(GameTooltip) end
local unchangedTooltipWrites=TooltipWrites()-textBefore
assert(unchangedTooltipWrites==0,"unchanged tooltip lines must not rewrite their text or colors")
-- Restore external edits rather than relying solely on a private render signature.
for index=1,GameTooltip.lines do
  if _G["GameTooltipTextLeft"..index].text=="Targeting" then
    _G["GameTooltipTextRight"..index].text="external change"
    _G["GameTooltipTextRight"..index].color={0,0,0,1}
  end
end
unitCallback(GameTooltip)
assert(Find("Targeting")=="Target-Realm","external edits must still be corrected on refresh")
local scaleBefore=GameTooltip.scaleWrites or 0
for index=1,20 do GameTooltip:Show() end
local unchangedScaleWrites=(GameTooltip.scaleWrites or 0)-scaleBefore
assert(unchangedScaleWrites==0,"showing a correctly scaled tooltip must not rewrite its scale")
GameTooltip.scale=1.25;GameTooltip:Show()
assert(GameTooltip.scale==1,"external scale changes must still be corrected")
local originalPairs=pairs
local inspectCacheScans=0
pairs=function(value)
  if type(value)=="table" and type(rawget(value,guids.player))=="table" then inspectCacheScans=inspectCacheScans+1 end
  return originalPairs(value)
end
for index=1,20 do unitCallback(GameTooltip) end
pairs=originalPairs
assert(inspectCacheScans==0,"refreshing the player's cached item level must not scan the inspect cache")
assert(not Find("Best Mythic+ run") and not Find("Mythic+ score"):find("(",1,true),"best run details must be removed")
shift=false
IsAltKeyDown=function() return true end
options.mythicModifier=false;options.mythicModifierKey="ALT";options.mythicBest=true
local fieldsBefore=runFieldReads
unitCallback(GameTooltip)
local nonShiftRunReads=runFieldReads-fieldsBefore
assert(nonShiftRunReads==0,"without Shift, score-only tooltips must not traverse dungeon runs")
assert(not Find("Dungeon 1"),"dungeon details must wait for Shift even with an old Alt preference")
shift=true;unitCallback(GameTooltip)
assert(Find("Dungeon 1")=="+++10","Shift must reveal dungeon details")
assert(not Find("Mythic+ score"):find("(",1,true),"old best-run settings must not restore details")
options.mythic=false;controller.Apply();unitCallback(GameTooltip)
assert(not Find("Mythic+ score") and not Find("Dungeon 1") and not eventFrame.events.MODIFIER_STATE_CHANGED,
  "single Mythic+ toggle must disable both score and dungeon details")
options.mythic=true;controller.Apply();unitCallback(GameTooltip)
local count=GameTooltip.lines;unitCallback(GameTooltip);assert(GameTooltip.lines==count,"refreshes must reuse custom lines")
local owner={};GameTooltip_SetDefaultAnchor(GameTooltip,owner)
assert(GameTooltip.anchor=="ANCHOR_CURSOR_RIGHT" and GameTooltip.owner==owner and GameTooltip.x==20 and GameTooltip.y==0,"cursor-right anchoring must use fixed offsets despite old saved values")
assert(GameTooltip.scale==1,"tooltip scale must be fixed at 1 despite old saved values")
local entry=W();entry.Name=W();entry.Name.text="A group";entry.resultID=1
LFGListSearchEntry_Update(entry);LFGListSearchEntry_Update(entry)
assert(entry.Name.text=="      A group","flag hooks must not accumulate indentation")
local applicant=W();applicant.Name=W();applicant.Name.text="Applicant"
LFGListApplicationViewer_UpdateApplicantMember(applicant,1,1);assert(applicant.Name.text=="      Applicant")
unit="mouseover";unitCallback(GameTooltip);assert(notified==1 and tasks["tooltipDetails.inspectTimeout"],"other-player inspection must be requested once")
unitCallback(GameTooltip);assert(notified==1,"pending inspections must not repeat")
eventFrame.callback(eventFrame,"INSPECT_READY",guids.mouseover)
assert(Find("Item level")=="130.5" and clears==1,"matching inspection must update the existing row and release our request")
now=140;NotifyInspect("target");local external=notified
unitCallback(GameTooltip);assert(notified==external,"an external inspect request must be allowed to finish")
eventFrame.callback(eventFrame,"INSPECT_READY",guids.target);unitCallback(GameTooltip)
assert(notified==external+1,"inspection can resume after another owner completes")
NotifyInspect("target");local before=clears;assert(not tasks["tooltipDetails.inspectTimeout"],"another addon must cancel our pending ownership")
options.itemLevel=false;controller.Apply();assert(clears==before,"disabling must not clear another addon's request")
options.itemLevel=true;eventFrame.callback(eventFrame,"INSPECT_READY",guids.target);now=145
InspectFrame=W();InspectFrame.shown=true;unitCallback(GameTooltip);assert(notified==external+2,"native Inspect UI must prevent our request")
InspectFrame.shown=false;combat=true;unitCallback(GameTooltip);assert(notified==external+2,"combat must prevent inspect requests")
combat=false;unitCallback(GameTooltip);assert(tasks["tooltipDetails.inspectTimeout"])
now=148;tasks["tooltipDetails.inspectTimeout"].fn();assert(not tasks["tooltipDetails.inspectTimeout"],"inspect timeouts must clean up")
options.enabled=false;controller.Apply()
assert(entry.Name.text=="A group" and applicant.Name.text=="Applicant","disable must restore Group Finder names")
assert(GameTooltipTextLeft2.color[1]==1 and GameTooltip.anchor=="ANCHOR_NONE" and not next(eventFrame.events),"disable must restore guild styling, anchoring and listeners")
local stopped=notified;unitCallback(GameTooltip);assert(notified==stopped,"disabled processors must be inert")
options.enabled=true;controller.Apply();LFGListSearchEntry_Update(entry)
assert(entry.creations==1,"toggling must reuse flag textures")
options.realm=false;controller.Apply();assert(entry.Name.text=="A group" and not Find("Connected realms"),"realm option must remove its rows and flags")
C_PlayerInfo.GetPlayerMythicPlusRatingSummary=function() return {currentSeasonScore="secret"} end
unitCallback(GameTooltip);assert(not Find("Mythic+ score"),"restricted rating data must be skipped without stale rows")
options.enabled=false;controller.Apply()
options.enabled=true;options.realm=true
core.TooltipRealms.Get=function() return {locale="enUS",connected={"One","Two","Three","Four","Five"}} end
GameTooltip:Hide();GameTooltip:Show();controller.Apply()
local wrapped=false
for index=1,GameTooltip.lines do
  local line=_G["GameTooltipTextLeft"..index]
  if line.wrapped and line.text:find("Connected realms:",1,true) then wrapped=true end
end
assert(wrapped,"large connected-realm groups must wrap instead of widening the tooltip")
-- The O(1) refresh path must keep the same bounded eviction and reset behavior.
options.enabled=false;controller.Apply()
options.enabled=true;options.mythic=false;controller.Apply();unit="mouseover"
local cachePairs=pairs
local observedInspectCache
pairs=function(value)
  if type(value)=="table" then
    local key=next(value)
    if type(key)=="string" and key:find("^Player%-11%-cache") then observedInspectCache=value end
  end
  return cachePairs(value)
end
for index=1,70 do
  now=200+index*2;guids.mouseover="Player-11-cache"..index
  unitCallback(GameTooltip)
  assert(tasks["tooltipDetails.inspectTimeout"],"new players must still be inspected")
  eventFrame.callback(eventFrame,"INSPECT_READY",guids.mouseover)
end
pairs=cachePairs
local retained=0
for _ in pairs(assert(observedInspectCache,"capacity test must observe the inspect cache")) do retained=retained+1 end
assert(retained==64,"inspection cache must retain exactly its bounded capacity")
local recentRequests=notified
unitCallback(GameTooltip)
assert(notified==recentRequests,"most recent cache entry must remain usable")
now=now+2;guids.mouseover="Player-11-cache1";unitCallback(GameTooltip)
assert(notified==recentRequests+1,"oldest entries must still be evicted at the 64-player limit")
eventFrame.callback(eventFrame,"INSPECT_READY",guids.mouseover)
options.enabled=false;controller.Apply()
options.enabled=true;controller.Apply();now=now+2;guids.mouseover="Player-11-after-cleanup"
local afterCleanup=notified;unitCallback(GameTooltip)
assert(notified==afterCleanup+1,"cache size must reset with cleanup")
eventFrame.callback(eventFrame,"INSPECT_READY",guids.mouseover)
options.enabled=false;controller.Apply()

unit="player";now=400;options.enabled=true;controller.Apply()
unit="mouseover";guids.mouseover="Player-11-immediate";immediateInspect=true
local beforeImmediate=clears
unitCallback(GameTooltip)
local inspectKey="tooltipDetails.inspectTimeout"
assert(Find("Item level")=="130.5" and clears==beforeImmediate+1 and not tasks[inspectKey],
  "an inspection completed during NotifyInspect must show its result and leave no timeout")

immediateInspect=false;now=401.5;guids.mouseover="Player-11-next"
unitCallback(GameTooltip)
local previousTimeout=assert(tasks[inspectKey],"the next request must have a timeout")
assert(previousTimeout.at==403.5,"the next inspection must get its own full timeout")
eventFrame.callback(eventFrame,"INSPECT_READY",guids.mouseover)
now=403;guids.mouseover="Player-11-later";unitCallback(GameTooltip)
local currentTimeout=assert(tasks[inspectKey],"a later request must have its own timeout")
local clearedBeforeOldTimeout=clears
previousTimeout.fn()
assert(tasks[inspectKey]==currentTimeout and clears==clearedBeforeOldTimeout,
  "a stale timeout must never clear a newer inspection")
options.enabled=false;controller.Apply()
print("Tooltip details migration tests passed")
