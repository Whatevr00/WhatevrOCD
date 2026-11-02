local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value, message) assert(value, message) end
local frames, deferred, modules = {}, {}, {}
local now, combat, resting, petBattle, zone, channeling, secretAuras = 100, false, false, false, "", false, false
local cvars = {cameraDistanceMaxZoomFactor="1.9", WeatherDensity="2", RAIDweatherDensity="1", Sound_EnableEmoteSounds="1", Sound_OutputDriverIndex="2"}
local muted, muteCalls, unmuteCalls, restarts, zooms = {}, 0, 0, 0, 0
local function Widget(kind, parent)
  local f = {kind=kind, parent=parent, shown=true, scripts={}, hooks={}}
  function f:SetScript(key, fn) self.scripts[key]=fn end
  function f:GetScript(key) return self.scripts[key] end
  function f:HookScript(key, fn)
    self.hooks[key]=self.hooks[key] or {}; table.insert(self.hooks[key], fn)
  end
  function f:Fire(key, ...)
    if self.scripts[key] then self.scripts[key](self, ...) end
    for _, fn in ipairs(self.hooks[key] or {}) do fn(self, ...) end
  end
  function f:Show() local changed=not self.shown; self.shown=true; if changed then self:Fire("OnShow") end end
  function f:Hide() local changed=self.shown; self.shown=false; if changed then self:Fire("OnHide") end end
  function f:IsShown() return self.shown end
  function f:SetShown(value) if value then self:Show() else self:Hide() end end
  function f:RegisterEvent(event) self.events=self.events or {}; self.events[event]=true end
  function f:RegisterUnitEvent(event) self:RegisterEvent(event) end
  function f:UnregisterAllEvents() self.events={} end
  function f:CreateTexture() return Widget("Texture", self) end
  function f:CreateFontString() return Widget("FontString", self) end
  function f:SetTexture(value) self.texture=value end
  function f:SetText(value) self.text=value end
  function f:SetChecked(value) self.checked=value end
  function f:GetChecked() return self.checked end
  function f:Click() self.clicks=(self.clicks or 0)+1; self:SetChecked(not self.checked) end
  function f:SetValue(value) self.value=value end
  for _, name in ipairs({"SetPoint", "SetSize", "SetHeight", "SetStatusBarTexture", "SetStatusBarColor", "SetMinMaxValues", "SetAllPoints", "SetAtlas", "SetHighlightAtlas", "SetHighlightTexture", "RegisterForClicks"}) do f[name]=function() end end
  frames[#frames+1]=f
  return f
end
CreateFrame=function(kind, _, parent) return Widget(kind, parent) end
wipe=function(t) for key in pairs(t) do t[key]=nil end end
issecretvalue=function(value) return type(value)=="table" and value.secret == true end
GetCVar=function(name) return cvars[name] end
SetCVar=function(name,value) cvars[name]=tostring(value) end
GetTime=function() return now end
InCombatLockdown=function() return combat end
IsResting=function() return resting end
GetSubZoneText=function() return zone end
C_PetBattles={IsInBattle=function() return petBattle end}
MuteSoundFile=function(id) muted[id]=true; muteCalls=muteCalls+1 end
UnmuteSoundFile=function(id) muted[id]=nil; unmuteCalls=unmuteCalls+1 end
Sound_GameSystem_RestartSoundSystem=function() restarts=restarts+1 end
CinematicFrame, MovieFrame=Widget(), Widget()
CinematicFrame:Hide(); MovieFrame:Hide()
hooksecurefunc=function(object, method, callback)
  if type(object)=="string" then
    local name, fn=object, method
    local original=_G[name]
    _G[name]=function(...) original(...); fn(...) end
  else
    local original=object[method]
    object[method]=function(...) original(...); callback(...) end
  end
end
PerksProgramFrame={FooterFrame={ToggleAttackAnimation=Widget()}}
PerksProgramFrame.FooterFrame.ToggleAttackAnimation:SetChecked(true)
LFGDungeonReadyPopup, PVPReadyDialog=Widget(), Widget()
PVPReadyDialog_Display=function(frame) frame:Show() end
GetBattlefieldPortExpiration=function() return 17 end
local actor={UndressSlot=function(self,id) self.removed=id end, SetSheathed=function() end, GetItemTransmogInfo=function() return nil end}
local function Scene()
  local scene=Widget()
  scene.ControlFrame=Widget()
  scene:SetScript("OnMouseWheel", function() zooms=zooms+1 end)
  scene.GetPlayerActor=function() return actor end
  return scene
end
DressUpFrame=Widget(); DressUpFrame.ModelScene=Scene()
DressUpFrame.CustomSetDropdown={UpdateSaveButton=function() end}
DressUpFrameResetButton=Widget()
CharacterModelScene=Scene()
local slot=0
C_PaperDollInfo={GetInventorySlotInfo=function() slot=slot+1; return slot, "slot-icon" end}
local auras={}
C_Secrets={ShouldAurasBeSecret=function() return secretAuras end}
C_UnitAuras={GetBuffDataByIndex=function(_, index) return auras[index] end}
UnitChannelInfo=function() if channeling then return "Fishing" end end
local canceled={}
CancelUnitBuff=function(_, index) canceled[#canceled+1]=auras[index].spellId; table.remove(auras,index) end
local core={}
function core:RegisterDatabaseRootKey() return true end
function core:RegisterModule(id,module) modules[id]=module end
function core:RegisterGeneralSetting(definition) self.queueSetting=definition end
function core:TryOptionalRegistration(_,fn) return fn() end
function core:RunProtected(_,_,fn) return fn() end
function core:Defer(key,_,fn,owner) deferred[key]={fn=fn,owner=owner}; return true end
function core:CancelDeferredOwner(owner) for key,value in pairs(deferred) do if value.owner==owner then deferred[key]=nil end end end
function core.SafeCall(fn,...)
  if type(fn)~="function" then return false end
  local ok,a,b=pcall(fn,...)
  if not ok or issecretvalue(a) or issecretvalue(b) then return false end
  return true,a,b
end
function core.SafeCallValues(fn,...)
  local ok,a,b=core.SafeCall(fn,...); if ok then return a,b end
end
function core.SafeFieldValue(object,key)
  if type(object)~="table" then return end
  local value=object[key]; if not issecretvalue(value) then return value end
end
local function Load(file) assert(loadfile(file))("WhatevrOCD", core) end
Load("WhatevrFeatureDomains.lua")
local domains=core.FeatureDomains
domains:RegisterDomain("combatIndicators","combatIndicators",{})
Load("WhatevrPresets.lua")
Load("WhatevrQualityOfLife.lua")
Load("WhatevrAudio.lua")
Load("WhatevrAppearance.lua")
Load("WhatevrDressingRoom.lua")
Load("WhatevrQueueTimers.lua")
WhatevrOCDDB={}
modules.featureDomains:OnEnable()
local function Set(domain,key,value) domains:Set(domain,key,value); domains:Apply(domain) end
local function Fire(event,...)
  for _,f in ipairs(frames) do if f.events and f.events[event] then f:Fire("OnEvent",event,...) end end
end
local function Flush()
  local work=deferred; deferred={}
  for _,entry in pairs(work) do entry.fn() end
end

Check(#core.LeatrixPreset.sounds==67 and #core.LeatrixPreset.transforms==24, "The selected sound categories, DK Horsemen, and transform categories must be included")
Check(domains.definitions.minimap==nil, "This migration must not add minimap features")
Check(cvars.cameraDistanceMaxZoomFactor=="2.6" and cvars.WeatherDensity=="3" and cvars.RAIDweatherDensity=="3", "Camera and weather must match the preset")
Set("qualityOfLife","weatherDensity",2)
Set("qualityOfLife","weather",false)
Check(cvars.WeatherDensity=="2" and cvars.RAIDweatherDensity=="1", "Disabling weather must restore both original values")
local trading=PerksProgramFrame.FooterFrame.ToggleAttackAnimation
Check(not trading:GetChecked(), "Trading Post preview must start without combat animation")
Set("qualityOfLife","tradingPost",false)
trading:SetChecked(true)
Check(trading:GetChecked(), "Disabled Trading Post feature must leave its checkbox alone")
Set("qualityOfLife","tradingPost",true)
Check(not trading:GetChecked(), "Trading Post setting must apply immediately")

Check(next(muted) and muteCalls>0, "The selected sound IDs must be muted")
local initialMuteCalls=muteCalls
domains:Apply("audio")
Check(muteCalls==initialMuteCalls, "Unchanged settings must not mute the same files again")
local group=core.LeatrixPreset.sounds[1]
Set("audio",group.key,false)
local expected={}
for _,g in ipairs(core.LeatrixPreset.sounds) do
  if domains:Get("audio",g.key) then for _,id in ipairs(g.ids) do expected[id]=true end end
end
for id in pairs(muted) do Check(expected[id], "Sound updates must unmute IDs no longer selected") end
for id in pairs(expected) do Check(muted[id], "Overlapping sound groups must retain shared IDs") end
resting=true; Fire("PLAYER_UPDATE_RESTING")
Check(cvars.Sound_EnableEmoteSounds=="0", "Resting must silence emotes")
resting=false; Fire("PLAYER_UPDATE_RESTING")
Check(cvars.Sound_EnableEmoteSounds=="1", "Leaving rest must restore emotes")
zone="The Halfhill Market"; Fire("ZONE_CHANGED")
Check(cvars.Sound_EnableEmoteSounds=="0", "Selected social areas must silence emotes")
zone=""; petBattle=true; Fire("PET_BATTLE_OPENING_START")
Check(cvars.Sound_EnableEmoteSounds=="0", "Pet battles must silence emotes")
petBattle=false; Fire("PET_BATTLE_CLOSE")
Check(cvars.Sound_EnableEmoteSounds=="1", "Closing a pet battle must restore emotes")
MovieFrame:Show(); Fire("VOICE_CHAT_OUTPUT_DEVICES_UPDATED")
Check(restarts==0, "Output changes must not restart sound during a movie")
MovieFrame:Hide()
Check(restarts==1, "A deferred output restart must run after the movie closes")
Fire("VOICE_CHAT_OUTPUT_DEVICES_UPDATED")
Check(restarts==2 and cvars.Sound_OutputDriverIndex=="0", "Audio must follow the default output device")

local spell=core.LeatrixPreset.transforms[1].ids[1]
auras={{spellId=spell},{spellId=465},{spellId=394009}}
channeling=true; Flush()
Check(#auras==2 and auras[1].spellId==465 and auras[2].spellId==394009, "Only selected transforms must be canceled; fishing gear must remain while channeling")
channeling=false
Fire("UNIT_SPELLCAST_CHANNEL_STOP","player","cast",131476); Flush()
Check(#auras==1 and auras[1].spellId==465, "Fishing appearance must be removed after fishing stops")
combat=true; auras={{spellId=spell}}; Fire("UNIT_AURA","player"); Flush()
Check(#auras==1, "Aura cancellation must be deferred during combat")
combat=false; Fire("PLAYER_REGEN_ENABLED"); Flush()
Check(#auras==0, "Combat-delayed transforms must be removed after combat")
auras={{spellId=spell}}; secretAuras=true; Fire("UNIT_AURA","player"); Flush()
Check(#auras==1, "Secret aura lists must not be processed")
secretAuras=false; auras={{spellId={secret=true}}}; Fire("UNIT_AURA","player"); Flush()
Check(#auras==1, "Secret spell IDs must not be compared or canceled")

DressUpFrame.ModelScene:Fire("OnMouseWheel",1)
Check(zooms==3, "Model zoom must use the migrated 300% speed")
local itemButtons={}
for _,f in ipairs(frames) do if f.slotID then itemButtons[#itemButtons+1]=f end end
Check(#itemButtons==13, "Dressing room must provide individual item-removal buttons")
itemButtons[1]:Fire("OnClick")
Check(actor.removed==itemButtons[1].slotID, "Item buttons must remove the selected preview slot")
domains:Apply("dressingRoom"); Fire("ADDON_LOADED","TestAddon")
Set("dressingRoom","enabled",false)
Check(DressUpFrame.ModelScene.ControlFrame:IsShown(), "Model controls must be restored even after repeated refreshes")
DressUpFrame.ModelScene:Fire("OnMouseWheel",1)
Check(zooms==4 and not itemButtons[1]:IsShown(), "Disabling dressing enhancements must restore original zoom and hide buttons")
Set("dressingRoom","enabled",true)
Check(not DressUpFrame.ModelScene.ControlFrame:IsShown(), "Re-enabling must hide model controls again")

Fire("LFG_PROPOSAL_SHOW")
local lfgBar
for _,f in ipairs(frames) do if f.kind=="StatusBar" and f.parent==LFGDungeonReadyPopup then lfgBar=f end end
Check(lfgBar and lfgBar.text.text=="40s", "LFG proposal must display its countdown")
now=111.2; lfgBar:Fire("OnUpdate")
Check(lfgBar.text.text=="29s", "Countdowns must follow elapsed game time")
Fire("LFG_PROPOSAL_FAILED")
Check(not lfgBar:IsShown() and not lfgBar:GetScript("OnUpdate"), "Completed countdowns must stop their OnUpdate handler")
PVPReadyDialog_Display(PVPReadyDialog,1)
local pvpBar
for _,f in ipairs(frames) do if f.kind=="StatusBar" and f.parent==PVPReadyDialog then pvpBar=f end end
Check(pvpBar and pvpBar.text.text=="17s", "PvP countdown must use the game's port expiration")
core.queueSetting.set(false)
Check(not pvpBar:IsShown() and not pvpBar:GetScript("OnUpdate"), "The HUD setting must stop the queue controller immediately")

-- Settings persist across initialization; cleanup must restore only owned values.
cvars.cameraDistanceMaxZoomFactor="3.1"
Fire("UNIT_AURA","player")
modules.featureDomains:OnDisable()
Check(not next(muted) and unmuteCalls>0, "Disabling must unmute all sound files owned by this addon")
Check(cvars.cameraDistanceMaxZoomFactor=="3.1", "Cleanup must preserve a camera value changed elsewhere")
Check(cvars.Sound_OutputDriverIndex=="2" and not next(deferred), "Cleanup must restore output selection and cancel pending work")
modules.featureDomains:OnEnable()
Check(domains:Get("audio",group.key)==false and domains:Get("qualityOfLife","weather")==false, "Reinitializing the preset must preserve later user changes")
local count=#itemButtons
itemButtons={}; for _,f in ipairs(frames) do if f.slotID then itemButtons[#itemButtons+1]=f end end
Check(#itemButtons==count, "Re-enabling must reuse dressing-room buttons")
print("Leatrix migration regression tests passed")
