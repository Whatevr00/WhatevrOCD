local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local controller,defaults,callback
local enabled=true
local hidePVP=false
local hideHealthBar=false
local classColors=false
local domains={active=true}
function domains:RegisterDomain(_,_,value) defaults=value end
function domains:RegisterController(_,value) controller=value end
function domains:IsEnabled(_,key) return self.active and ((enabled and key=="hideFaction") or (hidePVP and key=="hidePVP") or (hideHealthBar and key=="hideHealthBar") or (classColors and key=="classColors")) end
CreateFrame=function() return {SetScript=function() end,RegisterEvent=function() end,UnregisterAllEvents=function() end} end
local core={FeatureDomains=domains}
function core.SafeCallValues(fn,...)
  if type(fn)~="function" then return end
  local ok,a,b,c,d=pcall(fn,...)
  if ok and a~="secret" and b~="secret" and c~="secret" and d~="secret" then return a,b,c,d end
end
function core.SafeMethod(object,key,...)
  if type(object)=="table" and type(object[key])=="function" then return pcall(object[key],object,...) end
  return false
end
function core:RunProtected(_,_,fn) fn() end
function core.SafeFieldValue(object,key) return object and object[key] end
local installs=0
Enum={TooltipDataType={Unit=1}}
TooltipDataProcessor={AddTooltipPostCall=function(kind,fn) assert(kind==1);callback=fn;installs=installs+1 end}
local player=true
UnitIsPlayer=function() return player end
local faction="Alliance"
UnitFactionGroup=function() return "Alliance",faction end
local tooltip={shown=true,hooks={}}
function tooltip:GetUnit() return "Character","mouseover" end
function tooltip:GetName() return "TestTooltip" end
function tooltip:NumLines() return 5 end
function tooltip:IsShown() return self.shown end
function tooltip:HookScript(key,fn) self.hooks[key]=fn end
local function Line(text)
  return {text=text,shown=true,color={1,1,1,0.9},GetTextColor=function(self) return unpack(self.color) end,
    SetTextColor=function(self,r,g,b,a) self.color={r,g,b,a} end,
    GetText=function(self) return self.text end,SetText=function(self,value) self.text=value end,
    Hide=function(self) self.shown=false end,Show=function(self) self.shown=true end}
end
TestTooltipTextLeft1=Line("Alliance")
TestTooltipTextLeft2=Line("<Alliance Club>")
TestTooltipTextLeft3=Line("Alliance")
TestTooltipTextLeft4=Line("PvP")
TestTooltipTextLeft5=Line("Level 90")
assert(loadfile("WhatevrUnitTooltips.lua"))("WhatevrOCD",core)
assert(defaults.hideFaction==nil,"faction hiding must no longer be configurable")
assert(defaults.hidePVP,"PvP hiding must default on")
assert(defaults.hideHealthBar==nil,"health-bar hiding must no longer be configurable")
assert(defaults.classColors,"class colors must default on")
controller.Initialize();callback(tooltip)
assert(TestTooltipTextLeft3.text=="" and not TestTooltipTextLeft3.shown,"exact player faction line must be hidden")
assert(TestTooltipTextLeft1.text=="Alliance" and TestTooltipTextLeft2.text=="<Alliance Club>" and TestTooltipTextLeft4.text=="PvP","names, guilds and PvP lines must remain intact")
domains.active=false;controller.Apply();assert(TestTooltipTextLeft3.text=="Alliance" and TestTooltipTextLeft3.shown,"module shutdown must restore a currently visible faction line")
domains.active=true
enabled=true;player=false;callback(tooltip);assert(TestTooltipTextLeft3.text=="Alliance","NPC faction lines must not be removed")
player=true;faction="secret";callback(tooltip);assert(TestTooltipTextLeft3.text=="Alliance","restricted faction data must be skipped")
faction="Alliance";callback(tooltip);tooltip.hooks.OnTooltipCleared(tooltip)
TestTooltipTextLeft3.text="";enabled=false;controller.Apply()
assert(TestTooltipTextLeft3.text=="","cleared/recycled tooltips must not regain stale faction text")
enabled=true;TestTooltipTextLeft3.text="Alliance";callback(tooltip)
domains.active=false;controller.Disable();assert(TestTooltipTextLeft3.text=="Alliance" and TestTooltipTextLeft3.shown)
assert(installs==1,"changing the option must not install duplicate processors")
callback(tooltip);assert(TestTooltipTextLeft3.text=="Alliance","module shutdown must gate the persistent processor")
domains.active=true;enabled=true;hidePVP=true
callback(tooltip)
assert(TestTooltipTextLeft3.text=="" and TestTooltipTextLeft4.text=="","both options must work together")
enabled=false;controller.Apply()
assert(TestTooltipTextLeft3.text=="" and TestTooltipTextLeft4.text=="","old faction preferences must not disable fixed faction hiding")
hidePVP=false;controller.Apply();assert(TestTooltipTextLeft4.text=="PvP" and TestTooltipTextLeft4.shown,"disabling PvP hiding must restore its line")
hidePVP=true;faction="secret";callback(tooltip)
assert(TestTooltipTextLeft4.text=="","PvP hiding must work independently of inaccessible faction data")
tooltip.hooks.OnTooltipCleared(tooltip)
PVP="Localized PvP";TestTooltipTextLeft4.text=PVP;TestTooltipTextLeft4.shown=true
callback(tooltip);assert(TestTooltipTextLeft4.text=="","PvP hiding must use the localized label")
tooltip.hooks.OnHide(tooltip);TestTooltipTextLeft4.text="";hidePVP=false;controller.Apply()
assert(TestTooltipTextLeft4.text=="","closed tooltips must not regain stale PvP text")
local function Bar(alpha)
  local bar={alpha=alpha,shown=true,hooks={}}
  function bar:GetAlpha() return self.alpha end
  function bar:SetAlpha(value) self.alpha=value end
  function bar:IsShown() return self.shown end
  function bar:Hide() self.shown=false end
  function bar:Show() self.shown=true;if self.hooks.OnShow then self.hooks.OnShow(self) end end
  function bar:SetShown(value) if value then self:Show() else self:Hide() end end
  function bar:HookScript(key,fn) self.hooks[key]=fn end
  return bar
end
GameTooltip=tooltip
GameTooltipStatusBar=Bar(0.7)
tooltip.StatusBar=GameTooltipStatusBar
GameTooltipStatusBar.Text=Bar(0.8)
GameTooltipStatusBar.Value=123
local pooled=Bar(0.6)
-- WoW frame pools enumerate the object as the first iterator result.
tooltip.statusBarPool={EnumerateActive=function() local done=false;return function() if not done then done=true;return pooled end end end}
hideHealthBar=true;player=false;callback(tooltip)
assert(not GameTooltipStatusBar.shown and GameTooltipStatusBar.alpha==0 and GameTooltipStatusBar.Text.alpha==0,"NPC tooltip health bars and text must be hidden")
assert(not pooled.shown and pooled.alpha==0,"active pooled health bars must be hidden")
GameTooltipStatusBar:Show();assert(not GameTooltipStatusBar.shown,"native health updates must not reshow a hidden bar")
domains.active=false;hideHealthBar=false;controller.Apply()
assert(GameTooltipStatusBar.shown and GameTooltipStatusBar.alpha==0.7 and GameTooltipStatusBar.Text.alpha==0.8 and pooled.shown and pooled.alpha==0.6,"disabling health hiding must restore original visibility and alpha while other options remain enabled")
domains.active=true;hideHealthBar=false;callback(tooltip);tooltip.hooks.OnTooltipCleared(tooltip)
assert(not GameTooltipStatusBar.shown and GameTooltipStatusBar.alpha==0.7,"clearing must restore alpha without reviving the bar in a recycled tooltip")
hideHealthBar=false;controller.Apply();assert(not GameTooltipStatusBar.shown,"disabling after reuse must not restore stale bar visibility")
GameTooltipStatusBar:Show();hideHealthBar=true;callback(tooltip)
domains.active=false;controller.Disable();assert(GameTooltipStatusBar.shown and GameTooltipStatusBar.alpha==0.7,"module shutdown must restore active bar state")
domains.active=true;enabled=false;hidePVP=false;hideHealthBar=false;classColors=true;player=true
UnitClass=function() return "Warrior","WARRIOR" end
GetClassColor=function(class) assert(class=="WARRIOR");return 0.78,0.61,0.43 end
TestTooltipTextLeft5.text="Level 90 Human Warrior"
controller.Apply();callback(tooltip)
assert(TestTooltipTextLeft1.color[1]==0.78 and TestTooltipTextLeft5.color[2]==0.61 and TestTooltipTextLeft1.color[4]==0.9,"player names and class lines must use class colors while preserving alpha")
assert(TestTooltipTextLeft2.color[1]==1 and TestTooltipTextLeft1.text=="Alliance","guild styling and name text must be preserved")
classColors=false;controller.Apply()
assert(TestTooltipTextLeft1.color[1]==1 and TestTooltipTextLeft5.color[1]==1,"disabling must restore the original colors")
classColors=true;player=false;callback(tooltip);assert(TestTooltipTextLeft1.color[1]==1,"NPC names must not receive player class colors")
player=true;UnitClass=function() return "secret","WARRIOR" end;callback(tooltip)
assert(TestTooltipTextLeft1.color[1]==1,"restricted class data must not be used")
UnitClass=function() return "Warrior","WARRIOR" end;callback(tooltip)
tooltip.hooks.OnTooltipCleared(tooltip);assert(TestTooltipTextLeft1.color[1]==1,"clearing a tooltip must restore colors before reuse")
callback(tooltip);TestTooltipTextLeft1:SetTextColor(0.1,0.2,0.3,1)
classColors=false;controller.Apply();assert(TestTooltipTextLeft1.color[1]==0.1,"disabling must preserve a later color change by another owner")
classColors=true;callback(tooltip);domains.active=false;controller.Disable()
assert(TestTooltipTextLeft1.color[1]==0.1 and installs==1,"shutdown must restore colors without installing duplicate callbacks")
print("Unit tooltip appearance tests passed")
