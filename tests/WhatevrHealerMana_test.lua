local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local controller,defaults,events
local options={}
local domains={active=true,definitions={}}
function domains:RegisterDomain(id,_,values) defaults=values;self.definitions[id]={defaults=values} end
function domains:RegisterController(_,value) controller=value end
function domains:Get(_,key) if options[key]~=nil then return options[key] end return defaults[key] end
function domains:IsEnabled(_,key) return self.active and self:Get(nil,key)==true end
function domains:Set(_,key,value) options[key]=value end
issecretvalue=function(value) return type(value)=="table" and value.secret==true end
local function W()
  local w={shown=true,scripts={},events={}}
  function w:SetScript(key,fn) self.scripts[key]=fn end
  function w:RegisterEvent(key) self.events[key]=true end
  function w:UnregisterEvent(key) self.events[key]=nil end
  function w:UnregisterAllEvents() self.events={} end
  function w:Show() self.shown=true end
  function w:Hide() self.shown=false end
  function w:IsShown() return self.shown end
  function w:CreateFontString() return W() end
  function w:SetText(value) self.text=value end
  function w:SetFormattedText(format,...)
    self.formattedWrites=(self.formattedWrites or 0)+1
    self.args={...}
    if issecretvalue(self.args[1]) then self.text="<opaque mana>"
    else self.text=string.format(format,...) end
  end
  function w:SetFont(...) self.font={...} end
  function w:SetTextColor(...) self.color={...} end
  function w:SetJustifyH(value) self.alignment=value end
  function w:SetWidth(value) self.width=value end
  function w:SetSize(width,height) self.width,self.height=width,height end
  function w:SetFrameStrata(value) self.strata=value end
  function w:SetPoint(...) self.point={...} end
  function w:GetPoint() return unpack(self.point) end
  function w:EnableMouse(value) self.mouse=value end
  function w:RegisterForDrag(...) self.dragCount=select("#",...) end
  function w:StartMoving() self.moving=true end
  function w:StopMovingOrSizing() self.moving=false end
  for _,key in ipairs({"SetMovable","SetClampedToScreen","SetMaxLines","SetWordWrap","SetNonSpaceWrap","ClearAllPoints"}) do w[key]=function() end end
  return w
end
CreateFrame=function(_,name) local frame=W();if not events then events=frame end;if name then _G[name]=frame end;return frame end
UIParent={};STANDARD_TEXT_FONT="Fonts\\FRIZQT__.TTF"
local callbacks={}
EventRegistry={RegisterCallback=function(_,name,fn) assert(not callbacks[name]);callbacks[name]=fn end}
local core={FeatureDomains=domains}
function core.SafeCall(fn,...) if type(fn)~="function" then return false end;return pcall(fn,...) end
function core.SafeCallValues(fn,...)
  local ok,a,b=core.SafeCall(fn,...)
  if ok and not issecretvalue(a) and not issecretvalue(b) then return a,b end
end
function core.SafeMethod(object,key,...) return core.SafeCall(type(object)=="table" and object[key],object,...) end
function core.SafeFieldValue(object,key) return object and object[key] end
function core:RunProtected(_,_,fn) fn() end
local tasks={}
function core:Defer(key,_,fn) tasks[key]=fn end
function core:CancelDeferredOwner() tasks={} end
local function Flush() local work=tasks;tasks={};for _,fn in pairs(work) do fn() end end
local function Fire(event,unit,power) assert(events.events[event]);events.scripts.OnEvent(events,event,unit,power);Flush() end
local inside,kind,raid=false,"none",false
IsInInstance=function() return inside,kind end
IsInRaid=function() return raid end
GetNumGroupMembers=function() return 2 end
GetNumSubgroupMembers=function() return 3 end
InCombatLockdown=function() return false end
Enum={PowerType={Mana=0}};CurveConstants={ScaleTo100={}}
local roles={player="DAMAGER",party1="HEALER",party2="TANK",party3="HEALER",raid1="HEALER",raid2="HEALER"}
local connected={party3=false}
local names={player="Self",party1="Lumen",party2="Tank",party3="Other",raid1="First",raid2="Second"}
UnitExists=function(unit) return roles[unit]~=nil end
UnitIsConnected=function(unit) return connected[unit]~=false end
local roleReads,powerReads=0,0
UnitGroupRolesAssigned=function(unit) roleReads=roleReads+1;return roles[unit] end
UnitName=function(unit) return names[unit] end
UnitClass=function() return "Priest","PRIEST" end
Ambiguate=function(name) return name end
C_ClassColor={GetClassColor=function(class) assert(class=="PRIEST");return {WrapTextInColorCode=function(_,name) return "|cffffffff"..name.."|r" end} end}
local values={player=90,party1=80,party3=70,raid1=50,raid2=60}
UnitPowerPercent=function(unit,power,unmodified,curve)
  assert(power==0 and unmodified==true and curve==CurveConstants.ScaleTo100)
  powerReads=powerReads+1;return values[unit]
end
assert(loadfile("WhatevrHealerMana.lua"))("WhatevrOCD",core)
assert(defaults.enabled and defaults.dungeons and not defaults.raids and defaults.showName and not defaults.growUp,"migration must retain dungeon-only defaults and names")
controller.Initialize();assert(not core.HealerMana.frame and not events.events.UNIT_POWER_UPDATE,"outside-instance display must be idle")
inside=true;kind="party";Fire("PLAYER_ENTERING_WORLD")
local frame=core.HealerMana.frame
assert(frame.shown and frame.texts[1].text=="80% - |cffffffffLumen|r" and not frame.texts[2],"only connected assigned healers should be listed")
assert(frame.point[1]=="LEFT" and frame.point[4]==396 and frame.point[5]==-55 and frame.strata=="MEDIUM","saved position and layer must migrate")
assert(frame.texts[1].font[2]==14 and frame.texts[1].font[3]=="OUTLINE" and frame.texts[1].alignment=="LEFT","saved typography must migrate")
local unchangedBefore=frame.texts[1].formattedWrites
for index=1,20 do Fire("UNIT_POWER_UPDATE","party1","MANA") end
local unchangedRedraws=frame.texts[1].formattedWrites-unchangedBefore
assert(unchangedRedraws==0,"unchanged readable mana must not rewrite its text")
values.party1=80.4;Fire("UNIT_POWER_UPDATE","party1","MANA")
assert(frame.texts[1].formattedWrites==unchangedBefore,"unchanged rounded mana must reuse its text")
values.party1=80.6;Fire("UNIT_POWER_UPDATE","party1","MANA")
assert(frame.texts[1].text:find("81%%") and frame.texts[1].formattedWrites==unchangedBefore+1,"a changed displayed percentage must redraw")
values.party1=80;Fire("UNIT_POWER_UPDATE","party1","MANA")
local before=powerReads
Fire("UNIT_POWER_UPDATE","party2","MANA");Fire("UNIT_POWER_UPDATE","party1","RAGE");assert(powerReads==before,"untracked units and unrelated power types must not cause reads")
values.party1=45.7;local rolesBefore=roleReads
events.scripts.OnEvent(events,"UNIT_POWER_UPDATE","party1","MANA")
events.scripts.OnEvent(events,"UNIT_POWER_UPDATE","party1","MANA");Flush()
assert(powerReads==before+1 and roleReads==rolesBefore and frame.texts[1].text:find("46%%"),"mana events must coalesce without rebuilding the roster")
connected.party1=false;Fire("UNIT_CONNECTION","party1")
assert(not frame.shown and not events.events.UNIT_POWER_UPDATE and frame.texts[1].text=="","disconnecting the last healer must clear the display and power listener")
connected.party3=true;Fire("GROUP_ROSTER_UPDATE");assert(frame.texts[1].text:find("Other",1,true),"recycled rows must track the new healer")
kind="raid";raid=true;Fire("PLAYER_ENTERING_WORLD");assert(not frame.shown and not events.events.UNIT_POWER_UPDATE,"raids must remain disabled by default")
options.raids=true;controller.Apply();assert(frame.shown and frame.texts[2].shown,"optional raid display must support multiple healers")
options.showName=false;controller.Apply();assert(frame.texts[1].text=="50%" and frame.width==54,"name visibility must be configurable independently")
options.showName=true;inside=false;kind="none";Fire("PLAYER_ENTERING_WORLD")
before=powerReads;callbacks["EditMode.Enter"]();Flush()
assert(frame.shown and frame.mouse and frame.dragCount==1 and frame.texts[1].text:find("69%%") and powerReads==before,"Edit Mode preview must not read live mana")
frame.scripts.OnDragStart(frame);frame:SetPoint("CENTER",UIParent,"CENTER",50,100);frame.scripts.OnDragStop(frame)
assert(options.x==50 and options.y==100 and options.point=="CENTER","dragging must persist the display position")
callbacks["EditMode.Exit"]();Flush();assert(not frame.shown,"leaving Edit Mode must restore scope visibility")
inside=true;kind="party";raid=false
local opaque=setmetatable({secret=true},{__tostring=function() error("opaque mana must not be converted in Lua") end})
local opaqueText={secret=true}
local formatted=0
C_StringUtil={RoundToNearestString=function(value) assert(value==opaque);formatted=formatted+1;return opaqueText end}
values.party3=opaque;Fire("PLAYER_ENTERING_WORLD")
assert(formatted==1 and frame.texts[1].args[1]==opaqueText and frame.texts[1].text=="<opaque mana>","restricted percentages must flow through Blizzard's formatter directly to the UI")
local opaqueWrites=frame.texts[1].formattedWrites
local opaqueFormats=formatted
for index=1,20 do Fire("UNIT_POWER_UPDATE","party3","MANA") end
assert(frame.texts[1].formattedWrites==opaqueWrites+20 and formatted==opaqueFormats+20,
  "opaque values must always pass through Blizzard's formatter and UI sink")
values.party3=70;Fire("UNIT_POWER_UPDATE","party3","MANA")
assert(frame.texts[1].text:find("70%%"),"returning from opaque to readable mana must redraw normally")
values.party3=opaque;Fire("UNIT_POWER_UPDATE","party3","MANA")
C_StringUtil=nil;Fire("UNIT_POWER_UPDATE","party3","MANA")
assert(frame.texts[1].text:find("--%%") and not frame.texts[1].text:find("0%%"),"unavailable restricted formatting must not fabricate zero mana")
roles.party3={secret=true};Fire("PLAYER_ROLES_ASSIGNED");assert(not frame.shown,"restricted role metadata must not be used for healer selection")
roles.party3="HEALER";values.party3=0;Fire("PLAYER_ROLES_ASSIGNED");assert(frame.texts[1].text:find("0%%"),"real zero mana must still display")
events.scripts.OnEvent(events,"UNIT_POWER_UPDATE","party3","MANA");options.enabled=false;controller.Apply();Flush()
assert(not frame.shown and not next(events.events) and not next(tasks) and not frame.scripts.OnUpdate,"disable must remove listeners and pending work without background polling")
callbacks["EditMode.Enter"]();Flush();assert(not frame.shown)
print("Healer mana migration tests passed")
