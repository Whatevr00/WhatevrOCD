local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local controller,defaults,events
local enabled,mode=true,"3"
local domains={active=true}
function domains:RegisterDomain(_,_,value) defaults=value end
function domains:RegisterController(_,value) controller=value end
function domains:IsEnabled(_,key) return self.active and enabled and key=="combatSelfHighlight" end
function domains:Get(_,key) return key=="combatSelfHighlightMode" and mode or defaults[key] end
CreateFrame=function()
  events={events={},scripts={}}
  function events:SetScript(key,fn) self.scripts[key]=fn end
  function events:RegisterEvent(key) self.events[key]=true end
  function events:UnregisterAllEvents() self.events={} end
  return events
end
local core={FeatureDomains=domains}
function core.SafeCall(fn,...) if type(fn)=="function" then return pcall(fn,...) end return false end
function core.SafeCallValues(fn,...) local ok,value=core.SafeCall(fn,...);if ok then return value end end
function core:RunProtected(_,_,fn) fn() end
local cvars={findYourselfAnywhere="1",findYourselfModeCircle="1",findYourselfModeOutline="0",findYourselfModeIcon="1"}
GetCVar=function(name) return cvars[name] end
SetCVar=function(name,value) cvars[name]=tostring(value) end
local combat=false
UnitAffectingCombat=function(unit) assert(unit=="player");return combat end
InCombatLockdown=function() return combat end
local notifications=0
Settings={NotifyUpdate=function(key) assert(key=="PROXY_SELF_HIGHLIGHT");notifications=notifications+1 end}
assert(loadfile("WhatevrQualityOfLife.lua"))("WhatevrOCD",core)
assert(defaults.combatSelfHighlight and defaults.combatSelfHighlightMode==nil,"style selector must be retired while the feature stays enabled by default")
local function Apply() controller.Apply(controller) end
local function Fire(event) assert(events.events[event]);events.scripts.OnEvent(events,event) end
controller.Initialize(controller)
for _,value in pairs(cvars) do assert(value=="0","highlight must start off outside combat") end
combat=true;Fire("PLAYER_REGEN_DISABLED")
assert(cvars.findYourselfAnywhere=="1" and cvars.findYourselfModeCircle=="1" and cvars.findYourselfModeOutline=="1" and cvars.findYourselfModeIcon=="0","combat must enable circle and outline without the overhead icon")
for selected=1,7 do
  mode=tostring(selected);Apply()
  assert(cvars.findYourselfModeIcon=="0" and cvars.findYourselfModeOutline=="1" and cvars.findYourselfModeCircle=="1",
    "retired style overrides must not change the fixed circle-and-outline style")
end
mode="bad";Apply();assert(cvars.findYourselfModeIcon=="0" and cvars.findYourselfModeOutline=="1" and cvars.findYourselfModeCircle=="1","invalid modes must fall back to the migrated style")
Fire("PLAYER_REGEN_ENABLED")
for _,value in pairs(cvars) do assert(value=="0","combat-end event must turn highlighting off even before the combat API refreshes") end
combat=false;Fire("PLAYER_ENTERING_WORLD");assert(cvars.findYourselfAnywhere=="0")
cvars.findYourselfModeOutline="1"
enabled=false;Apply()
assert(cvars.findYourselfAnywhere=="1" and cvars.findYourselfModeCircle=="1" and cvars.findYourselfModeIcon=="1","disable must restore prior settings still owned by this feature")
assert(cvars.findYourselfModeOutline=="1","disable must preserve a later change by the player or another addon")
assert(not events.events.PLAYER_REGEN_DISABLED and not next(core.QualityOfLife.cvars),"disabled highlighting must release CVar ownership and combat listeners")
enabled=true;mode="3";combat=true;Apply();assert(cvars.findYourselfAnywhere=="1" and cvars.findYourselfModeIcon=="0")
domains.active=false;controller.Disable()
assert(not next(events.events) and cvars.findYourselfModeIcon=="1" and not next(core.QualityOfLife.cvars),"module shutdown must restore the previous native highlight settings")
assert(not events.scripts.OnUpdate and notifications>0,"highlighting must be event-driven and refresh native settings state")
print("Combat self-highlight migration tests passed")
