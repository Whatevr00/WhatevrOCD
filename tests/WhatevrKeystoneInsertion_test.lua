local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local controller,defaults,events
local options={autoInsertKeystone=true,closeBagsOnKeystone=true}
local domains={active=true}
function domains:RegisterDomain(_,_,value) defaults=value end
function domains:RegisterController(_,value) controller=value end
function domains:IsEnabled(_,key) return self.active and options[key]==true end
CreateFrame=function()
  events={registered={}}
  function events:SetScript(_,fn) self.callback=fn end
  function events:RegisterEvent(key) self.registered[key]=true end
  function events:UnregisterAllEvents() self.registered={} end
  return events
end
local tasks={}
local core={FeatureDomains=domains}
function core:Defer(key,_,fn) tasks[key]=fn end
function core:CancelDeferredOwner() tasks={} end
function core:RunProtected(_,_,fn) fn() end
function core.SafeCall(fn,...) if type(fn)=="function" then return pcall(fn,...) end return false end
function core.SafeCallValues(fn,...) local ok,a=core.SafeCall(fn,...);if ok then return a end end
function core.SafeMethod(object,key,...) return core.SafeCall(object and object[key],object,...) end
function core.SafeFieldValue(object,key) return object and object[key] end
local combat,shown,slotted,locked,cursor=false,true,false,false,nil
local map,ownedMap=123,123
local itemID=180653
local uses,closes,starts=0,0,0
InCombatLockdown=function() return combat end
GetCursorInfo=function() return cursor end
ChallengesKeystoneFrame={IsShown=function() return shown end}
GetInstanceInfo=function() return nil,nil,nil,nil,nil,nil,nil,map end
C_MythicPlus={GetOwnedKeystoneMapID=function() return ownedMap end}
C_ChallengeMode={HasSlottedKeystone=function() return slotted end,StartChallengeMode=function() starts=starts+1 end}
BACKPACK_CONTAINER=0;NUM_TOTAL_EQUIPPED_BAG_SLOTS=1
C_Container={
  GetContainerNumSlots=function() return 1 end,
  GetContainerItemID=function(bag) if bag==1 then return itemID end end,
  GetContainerItemInfo=function() return {isLocked=locked} end,
  UseContainerItem=function(bag,slot) assert(bag==1 and slot==1);uses=uses+1 end,
}
C_Item={IsItemKeystoneByID=function(id) return id==180653 end}
CloseAllBags=function() closes=closes+1 end
assert(loadfile("WhatevrAutomation.lua"))("WhatevrOCD",core)
assert(defaults.autoInsertKeystone and defaults.closeBagsOnKeystone,"both migrated settings must default on")
controller.Initialize()
local function Open() events.callback(events,"CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN") end
local function Tick(key) local fn=tasks[key];tasks[key]=nil;if fn then fn() end end
local function Insert() Open();Tick("automation.keystoneInsert") end
Insert();assert(uses==1 and closes==0,"insertion must wait for confirmation before closing bags")
slotted=true;Tick("automation.keystoneConfirm");assert(closes==1 and starts==0,"confirmed insertion must close bags without starting the run")
Insert();assert(uses==1,"an already-slotted key must not be replaced")
slotted=false;map=456;Insert();assert(uses==1,"a key for another dungeon must not be used")
map=123;locked=true;Insert();assert(uses==1,"locked keys must be left alone")
locked=false;cursor="item";Insert();assert(uses==1,"cursor items must not be disturbed")
cursor=nil;combat=true;Insert();assert(uses==1,"combat must prevent insertion")
combat=false;Open();shown=false;Tick("automation.keystoneInsert");assert(uses==1,"closing before the deferred callback must prevent insertion")
shown=true;Open();options.autoInsertKeystone=false;Tick("automation.keystoneInsert");assert(uses==1,"disabling before the callback must prevent insertion")
options.autoInsertKeystone=true;itemID=nil;Insert();assert(uses==1,"missing keys must leave the native UI usable")
itemID=180653;Insert();assert(uses==2)
for i=1,3 do Tick("automation.keystoneConfirm") end
assert(not next(tasks) and closes==1,"unconfirmed insertion must stop after bounded checks and retain open bags")
options.closeBagsOnKeystone=false;Insert();slotted=true;Tick("automation.keystoneConfirm")
assert(closes==1 and starts==0,"the close-bags switch must be independent of insertion")
slotted=false;Open();domains.active=false;controller.Disable();Tick("automation.keystoneInsert")
assert(uses==3 and not next(tasks) and not next(events.registered),"module shutdown must cancel pending insertion")
print("Keystone insertion tests passed")
