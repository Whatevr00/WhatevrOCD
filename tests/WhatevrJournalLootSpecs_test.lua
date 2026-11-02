local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local controller,defaults,events,pending
local options={enabled=true,showAll=true,scale=2}
local domains={active=true}
function domains:RegisterDomain(_,_,value) defaults=value end
function domains:RegisterController(_,value) controller=value end
function domains:IsEnabled(_,key) return self.active and options[key] end
function domains:Get(_,key) return options[key] end
local function Widget()
  local w={shown=true,hooks={},textures={}}
  function w:IsShown() return self.shown end
  function w:IsVisible() return self.shown end
  function w:Show() self.shown=true; if self.hooks.OnShow then self.hooks.OnShow(self) end end
  function w:Hide() self.shown=false; if self.hooks.OnHide then self.hooks.OnHide(self) end end
  function w:HookScript(key,fn) self.hooks[key]=fn end
  function w:CreateTexture() local t=Widget(); self.textures[#self.textures+1]=t; return t end
  function w:SetTexture(value) self.texture=value end
  function w:SetSize(width,height) self.width,self.height=width,height end
  function w:SetTexCoord() end
  function w:ClearAllPoints() end
  function w:SetPoint() end
  return w
end
CreateFrame=function()
  events={registered={}}
  function events:SetScript(_,fn) self.callback=fn end
  function events:RegisterEvent(key) self.registered[key]=true end
  function events:UnregisterAllEvents() self.registered={} end
  return events
end
hooksecurefunc=function(name,fn) local old=_G[name]; _G[name]=function(...) old(...);fn(...) end end
local core={FeatureDomains=domains}
function core.SafeCall(fn,...) if type(fn)=="function" then return pcall(fn,...) end return false end
function core.SafeCallValues(fn,...) local ok,a,b,c,d,e=core.SafeCall(fn,...); if ok then return a,b,c,d,e end end
function core.SafeFieldValue(object,key) return object and object[key] end
function core.SafeMethod(object,key,...) return core.SafeCall(object and object[key],object,...) end
function core:Defer(_,_,fn) pending=fn end
function core:CancelDeferredOwner() pending=nil end
function core:RunProtected(_,_,fn) fn() end
local function Flush() local fn=pending; pending=nil; if fn then fn() end end
local function Fire(event,item) events.callback(events,event,item) end
local a,b=Widget(),Widget();a.itemID=100;b.itemID=200
local box={callbacks={}}
function box:GetFrames() return {a,b} end
function box:RegisterCallback(event,fn) self.callbacks[event]=fn end
function box:UnregisterCallback(event,fn) if self.callbacks[event]==fn then self.callbacks[event]=nil end end
ScrollBoxListMixin={Event={OnAcquiredFrame="acquired",OnReleasedFrame="released",OnDataRangeChanged="range"}}
EncounterJournal=Widget();EncounterJournal.shown=false
EncounterJournal.instanceID=10;EncounterJournal.encounterID=20
EncounterJournal.encounter={info={LootContainer={ScrollBox=box}}}
GetNumClasses=function() return 2 end
C_CreatureInfo={GetClassInfo=function(id) return {classID=id,classFile=id==1 and "WARRIOR" or "PALADIN"} end}
C_SpecializationInfo={GetNumSpecializationsForClassID=function() return 2 end}
GetSpecializationInfoForClassID=function(class,slot) return class*10+slot,"Spec"..slot,nil,class*100+slot,"DAMAGER" end
UnitClass=function() return "Warrior","WARRIOR",1 end
CLASS_ICON_TCOORDS={WARRIOR={0,1,0,1},PALADIN={0,1,0,1}}
local currentClass,currentSpec=0,0
local currentEncounter=20
local scans=0
local fail=false
EJ_GetLootFilter=function() return currentClass,currentSpec end
EJ_SetLootFilter=function(class,spec) currentClass,currentSpec=class,spec;EncounterJournal_LootUpdate() end
EJ_SelectInstance=function() currentEncounter=nil;scans=scans+1 end
EJ_SelectEncounter=function(id) currentEncounter=id end
EJ_GetDifficulty=function() return 16 end
EJ_GetNumLoot=function() if fail then error("scan failed") end;return 2 end
C_EncounterJournal={GetLootInfoByIndex=function(index)
  if index==1 and (currentSpec==11 or currentSpec==21) then return {itemID=100} end
  if index==2 then return {itemID=200} end
end}
EncounterJournal_LootUpdate=function() end
assert(loadfile("WhatevrJournalLootSpecs.lua"))("WhatevrOCD",core)
assert(defaults.enabled and defaults.scale==nil and defaults.showAll==nil)
controller.Initialize();Flush();assert(scans==0,"hidden journal must never scan")
EncounterJournal:Show();Flush()
assert(currentClass==0 and currentSpec==0 and currentEncounter==20,"scanning must restore filter and encounter")
assert(a.textures[1].texture==101 and b.textures[1].texture==922035,"spec-specific and universal items must show matching icons")
assert(a.textures[1].width==20 and #a.textures==1,"icons must stay at 125% for the player's class regardless of retired overrides")
local before=scans
box.callbacks.range();Flush();assert(scans==before,"scrolling must reuse cached eligibility")
a.itemID=999;box.callbacks.acquired(nil,a);Flush();assert(not a.textures[1].shown,"recycled rows must not retain icons")
a.itemID=100;box.callbacks.range();Flush();box.callbacks.released(nil,a);assert(not a.textures[1].shown)
Fire("EJ_LOOT_DATA_RECIEVED",100);Flush();assert(scans==before+1)
Fire("EJ_LOOT_DATA_RECIEVED",100);Flush();assert(scans==before+1,"repeated metadata events must not start a scan loop")
fail=true;EncounterJournal.encounterID=21;currentEncounter=21
EncounterJournal_LootUpdate();local ok=pcall(Flush)
assert(not ok and currentClass==0 and currentSpec==0 and currentEncounter==21,"scan errors must restore native journal state")
assert(not a.textures[1].shown and not b.textures[1].shown,"failed scans must clear the previous selection's icons")
fail=false
EncounterJournal_LootUpdate();Flush()
EncounterJournal:Hide();assert(not a.textures[1].shown and not b.textures[1].shown,"journal close must clear icons")
EncounterJournal:Show();Flush();options.enabled=false;controller.Apply()
assert(not next(box.callbacks) and not next(events.registered) and not a.textures[1].shown,"disable must remove callbacks, listeners and icons")
options.enabled=true;controller.Apply();Flush();assert(a.textures[1].shown,"reenabling must restore icons")
domains.active=false;controller.Disable();assert(not a.textures[1].shown and not next(box.callbacks))
print("Dungeon Journal loot-spec tests passed")
