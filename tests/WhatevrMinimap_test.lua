local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value,message) assert(value,message) end
local frames={}
local function Frame()
  local frame={scripts={},events={},shown=true,alpha=1,scale=1,clamp=true,points={{"CENTER"}},children={}}
  function frame:SetScript(key,fn) self.scripts[key]=fn end
  function frame:RegisterEvent(key) self.events[key]=true end
  function frame:UnregisterAllEvents() self.events={} end
  function frame:GetParent() return self.parent end
  function frame:SetParent(value) self.parent=value end
  function frame:GetScale() return self.scale end
  function frame:SetScale(value) self.scale=value end
  function frame:IsClampedToScreen() return self.clamp end
  function frame:SetClampedToScreen(value) self.clamp=value end
  function frame:GetMaskTexture() return self.mask end
  function frame:SetMaskTexture(value) self.mask=value end
  function frame:GetNumPoints() return #self.points end
  function frame:GetPoint(index) return unpack(self.points[index]) end
  function frame:ClearAllPoints() self.points={} end
  function frame:SetPoint(...) self.points[#self.points+1]={...} end
  function frame:GetChildren() return unpack(self.children) end
  function frame:GetName() return self.name end
  function frame:IsObjectType(kind) return kind=="Button" end
  function frame:IsProtected() return self.protected end
  function frame:GetAlpha() return self.alpha end
  function frame:SetAlpha(value) self.alpha=value;self.alphaWrites=(self.alphaWrites or 0)+1 end
  function frame:IsShown() return self.shown end
  function frame:IsMouseOver() return self.hovered==true end
  function frame:Show() self.shown=true end
  function frame:Hide() self.shown=false end
  function frame:EnableMouse() end
  function frame:SetBackdrop(value) self.backdrop=value end
  function frame:SetBackdropBorderColor() end
  frames[#frames+1]=frame
  return frame
end
CreateFrame=Frame
hooksecurefunc=function(object,key,callback)
  local old=object[key]
  object[key]=function(...) old(...); callback(...) end
end
MinimapCluster=Frame(); Minimap=Frame(); Minimap.parent=MinimapCluster; Minimap.mask="original-mask"
MinimapCompassTexture=Frame(); MinimapCompassTextureUnderlay=Frame()
local round=function() return "ROUND" end
GetMinimapShape=round
local combat,ltp=false,true
InCombatLockdown=function() return combat end
C_AddOns={IsAddOnLoaded=function() return ltp end}
LeaPlusDB={MinimapModder="On"}
MouseIsOver=nil -- Current client has no legacy global hover helper.
local icon=Frame(); icon.name="LibDBIcon10_Test"
local hidden=Frame(); hidden.shown=false
local custom=Frame(); custom.name="WIM3MinimapButton"
Minimap.children={icon,custom}
local lib={radius=5}
function lib:GetButtonList() return {"Test","Hidden"} end
function lib:GetMinimapButton(name) return name=="Test" and icon or hidden end
function lib:ShowOnEnter(name,value) self:GetMinimapButton(name).showOnMouseover=value end
function lib:SetButtonRadius(value) self.radius=value end
LibStub=function() return lib end
local core={SafeCallValues=function(fn,...) if fn then return fn(...) end end}
local modules={}
function core:RegisterDatabaseRootKey() return true end
function core:RegisterModule(id,module) modules[id]=module end
function core:RunProtected(_,_,fn) fn() end
wipe=function(t) for key in pairs(t) do t[key]=nil end end
assert(loadfile("WhatevrFeatureDomains.lua"))("WhatevrOCD",core)
assert(loadfile("WhatevrMinimap.lua"))("WhatevrOCD",core)
local downstreamInitializations=0
local domains=core.FeatureDomains
domains:RegisterController("minimapInitializationRegression",{Initialize=function() downstreamInitializations=downstreamInitializations+1 end})
WhatevrOCDDB={minimap={scale=2,borderWidth=9}}
modules.featureDomains:OnEnable()
Check(WhatevrOCDDB.minimap.scale==nil and WhatevrOCDDB.minimap.borderWidth==nil,"retired minimap overrides must be discarded")
local function Apply(key,value) domains:Set("minimap",key,value); domains:Apply("minimap") end
Check(Minimap.mask=="original-mask" and MinimapCluster.scale==1,"LTP must retain ownership until disabled")
ltp=false; domains:Apply("minimap")
Check(GetMinimapShape()=="SQUARE" and Minimap.mask:find("ChatFrameBackground"),"handover must apply square mask and shape")
Check(MinimapCluster.scale==1.1 and not MinimapCluster.clamp and lib.radius==0.165,"preset scale, edge positioning and button radius must migrate")
local mapBorder
for _,frame in ipairs(frames) do if frame.backdrop then mapBorder=frame end end
Check(mapBorder and mapBorder.backdrop.edgeSize==3,"minimap border must use the fixed three-pixel default")
Check(icon.alpha==0 and custom.alpha==0 and not hidden.shown,"standard and custom icons must hide without enabling hidden buttons")
Minimap.hovered=true
for _,f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f,0.2) end end
Check(icon.alpha==1 and custom.alpha==1,"hovering the map must show its buttons")
Minimap.hovered=false;custom.hovered=true
for _,f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f,0.2) end end
Check(icon.alpha==1 and custom.alpha==1,"hovering an addon button must keep all buttons visible without the legacy global")
custom.hovered=false
for _,f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f,0.2) end end
Check(icon.alpha==0 and custom.alpha==0,"leaving the map and buttons must hide the icons")
local writes=custom.alphaWrites+icon.alphaWrites
local fadeStops=0
custom.fadeOut={playing=false,IsPlaying=function(self) return self.playing end,Stop=function(self) fadeStops=fadeStops+1;self.playing=false end}
for index=1,10 do for _,f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f,0.2) end end end
Check(custom.alphaWrites+icon.alphaWrites==writes and fadeStops==0,"unchanged hover state must not rewrite alpha or stop idle animations")
custom.alpha=0.7;custom.fadeOut.playing=true
for _,f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f,0.2) end end
Check(custom.alpha==0 and fadeStops==1,"externally changed alpha and active fades must still be corrected")
Minimap:SetMaskTexture("changed-mask"); MinimapCompassTexture:Show()
Check(Minimap.mask:find("ChatFrameBackground") and not MinimapCompassTexture.shown,"rotation and compass updates must retain square appearance")
Minimap.parent={}; Minimap:SetMaskTexture("farmhud-mask")
Check(Minimap.mask=="farmhud-mask","FarmHud must be able to use its own mask when it reparents the map")
Minimap.parent=MinimapCluster
combat=true; Apply("enabled",false)
Check(MinimapCluster.scale==1.1,"frame restoration must defer during combat")
combat=false
for _,f in ipairs(frames) do if f.events.PLAYER_REGEN_ENABLED then f.scripts.OnEvent(f,"PLAYER_REGEN_ENABLED") end end
Check(Minimap.mask=="original-mask" and GetMinimapShape==round and MinimapCluster.scale==1,"disable must restore original map shape and scale")
Check(MinimapCluster.clamp and lib.radius==5 and custom.alpha==1 and not icon.showOnMouseover,"disable must restore clamp, library radius and icon state")
Apply("enabled",true); Apply("square",false)
Check(GetMinimapShape==round and Minimap.mask=="original-mask","square toggle must restore the round map")
Apply("mouseoverButtons",false)
Check(custom.alpha==1,"button toggle must restore custom icons")
combat=true; modules.featureDomains:OnDisable(); combat=false
for _,f in ipairs(frames) do if f.events.PLAYER_REGEN_ENABLED then f.scripts.OnEvent(f,"PLAYER_REGEN_ENABLED") end end
Check(MinimapCluster.scale==1 and MinimapCluster.clamp,"module shutdown during combat must restore after combat")
LibStub=nil
Minimap.hovered=false
WhatevrOCDDB={}
modules.featureDomains:OnEnable()
Check(GetMinimapShape()=="SQUARE" and custom.alpha==0,"migration must work without LTP or any icon library")
Check(downstreamInitializations==2,"minimap initialization without MouseIsOver must allow later feature controllers to initialize")
modules.featureDomains:OnDisable()
print("Minimap migration tests passed")
