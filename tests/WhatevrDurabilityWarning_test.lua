local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local controller,defaults,events
local options={}
local domains={active=true,definitions={}}
function domains:RegisterDomain(id,_,values) defaults=values;self.definitions[id]={defaults=values} end
function domains:RegisterController(_,value) controller=value end
function domains:Get(_,key) if options[key]~=nil then return options[key] end return defaults[key] end
function domains:IsEnabled(_,key) return self.active and self:Get(nil,key)==true end
function domains:Set(_,key,value) options[key]=value end
local function Widget()
  local w={shown=true,scripts={},alpha=1}
  function w:SetScript(key,fn) self.scripts[key]=fn end
  function w:RegisterEvent(key) self.events=self.events or {};self.events[key]=true end
  function w:UnregisterAllEvents() self.events={} end
  function w:Show() self.shown=true end
  function w:Hide() self.shown=false end
  function w:IsShown() return self.shown end
  function w:SetAlpha(value) self.alpha=value end
  function w:CreateFontString() return Widget() end
  function w:SetFont(...) self.font={...} end
  function w:SetTextColor(...) self.color={...} end
  function w:SetText(value) self.text=value end
  function w:GetStringWidth() return 200 end
  function w:GetStringHeight() return 32 end
  function w:SetPoint(...) self.point={...} end
  function w:GetPoint() return unpack(self.point) end
  function w:EnableMouse(value) self.mouse=value end
  function w:RegisterForDrag(...) self.dragCount=select("#",...) end
  function w:StartMoving() self.moving=true end
  function w:StopMovingOrSizing() self.moving=false end
  for _,key in ipairs({"SetFrameStrata","SetClampedToScreen","SetMovable","SetJustifyH","SetJustifyV","SetSize","ClearAllPoints"}) do w[key]=function() end end
  return w
end
CreateFrame=function(_,name)
  local frame=Widget()
  if not events then events=frame end
  if name then _G[name]=frame end
  return frame
end
UIParent={}
STANDARD_TEXT_FONT="Fonts\\FRIZQT__.TTF"
local now=100
GetTime=function() return now end
InCombatLockdown=function() return false end
local timerunner=false
PlayerIsTimerunning=function() return timerunner end
local gear={
  [1]={current=40,max=100,link="item:1"},[5]={current=60,max=400,link="item:5"},
  [10]={current=0,max=100,link="item:1000:0:0:0:0:0:0:0:90:0:0:0:1:43"},
}
local reads=0
GetInventoryItemLink=function(_,slot) return gear[slot] and gear[slot].link end
GetInventoryItemDurability=function(slot) reads=reads+1;return gear[slot].current,gear[slot].max end
local callbacks={}
EventRegistry={RegisterCallback=function(_,event,fn) assert(not callbacks[event]);callbacks[event]=fn end}
local tasks={}
local core={FeatureDomains=domains}
function core.SafeCallValues(fn,...) if type(fn)=="function" then local ok,a,b=pcall(fn,...);if ok and a~="secret" and b~="secret" then return a,b end end end
function core.SafeMethod(object,key,...) if type(object)=="table" and type(object[key])=="function" then return pcall(object[key],object,...) end return false end
function core:Defer(key,delay,fn) tasks[key]={at=now+delay,fn=fn} end
function core:CancelDeferred(key) tasks[key]=nil end
function core:CancelDeferredOwner() tasks={} end
function core:RunProtected(_,_,fn) fn() end
local function Flush()
  for _=1,10 do
    local work={}
    for key,task in pairs(tasks) do if task.at<=now then work[#work+1]=task.fn;tasks[key]=nil end end
    if #work==0 then return end
    for _,fn in ipairs(work) do fn() end
  end
  error("unexpected deferred loop")
end
local function Fire(event) assert(events.events[event]);events.scripts.OnEvent(events,event);Flush() end
assert(loadfile("WhatevrDurabilityWarning.lua"))("WhatevrOCD",core)
assert(defaults.enabled and defaults.threshold==20 and defaults.blink and defaults.blinkRate==0.7 and not defaults.readyCheck)
controller.Initialize()
local warning=core.DurabilityWarning
local frame=warning.frame
assert(warning.percent==20 and frame.shown and frame.text.text=="20% Durability","weighted overall durability must include 20% and exclude indestructible gear")
assert(frame.text.font[2]==32 and frame.text.font[3]=="OUTLINE" and frame.text.color[1]==1 and frame.text.color[2]==0.1,"saved styling must migrate")
assert(frame.point[1]=="TOP" and frame.point[4]==19 and frame.point[5]==-240,"saved anchor position must migrate")
local before=reads
for _=1,60 do now=now+1/30;frame.scripts.OnUpdate(frame,1/30);assert(frame.alpha>=0.25 and frame.alpha<=1) end
assert(reads==before,"blinking must not rescan equipment every frame")
gear[1].current=100;gear[5].current=400;Fire("UPDATE_INVENTORY_DURABILITY")
assert(warning.percent==100 and not frame.shown and not frame.scripts.OnUpdate,"repairs must hide the warning and stop animation")
gear={};Fire("PLAYER_EQUIPMENT_CHANGED");assert(warning.percent==100 and not frame.shown,"no durability-bearing gear must not produce a warning")
gear={[1]={current=30,max=100,link="item:1"}}
Fire("PLAYER_EQUIPMENT_CHANGED");assert(not frame.shown and not events.events.READY_CHECK,"ready-check warnings must remain off initially")
options.readyCheck=true;controller.Apply();Fire("READY_CHECK");assert(frame.shown,"optional ready-check threshold must temporarily show the warning")
now=now+12;Flush();assert(not frame.shown,"ready-check warning must expire without polling")
callbacks["EditMode.Enter"]();Flush();assert(frame.shown and frame.mouse and frame.dragCount==1,"Edit Mode must preview the warning and enable dragging")
frame.scripts.OnDragStart(frame);assert(frame.moving)
frame:SetPoint("CENTER",UIParent,"CENTER",50,100);frame.scripts.OnDragStop(frame)
assert(options.x==50 and options.y==100 and options.point=="CENTER","dragging must save the new position")
callbacks["EditMode.Exit"]();Flush();assert(not frame.shown,"leaving Edit Mode must return to normal visibility")
gear[1].current=10;options.blink=false;controller.Apply()
assert(frame.shown and frame.alpha==1 and not frame.scripts.OnUpdate,"steady mode must stop the blink callback")
timerunner=true;Fire("UPDATE_INVENTORY_DURABILITY");assert(not frame.shown,"Timerunning must suppress durability warnings")
timerunner=false;gear[1].current="secret";Fire("UPDATE_INVENTORY_DURABILITY");assert(not frame.shown,"restricted durability values must be ignored")
gear[1].current=0;Fire("UPDATE_INVENTORY_DURABILITY");assert(frame.shown and warning.percent==0,"broken gear must still warn")
options.enabled=false;controller.Apply()
assert(not frame.shown and not frame.scripts.OnUpdate and not next(events.events) and not next(tasks),"disable must remove animation, events and pending work")
callbacks["EditMode.Enter"]();Flush();assert(not frame.shown,"disabled Edit Mode callbacks must remain inert")
print("Durability warning migration tests passed")
