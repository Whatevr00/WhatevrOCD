local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local H=dofile("tests/helpers/InventoryHarness.lua")
local core=H.core
local function Check(value,message) assert(value,message) end
bit=bit or {}
bit.band=bit.band or function(a,b)
  local result,power=0,1
  while a>0 and b>0 do
    if a%2==1 and b%2==1 then result=result+power end
    a,b,power=math.floor(a/2),math.floor(b/2),power*2
  end
  return result
end
bit.bor=bit.bor or function(a,b) return a+b-bit.band(a,b) end
local player,realm="Other","Tichondrius"
UnitFullName=function() return player,realm end
GetRealmName=function() return realm end
IsLoggedIn=function() return true end
IsEncounterInProgress=function() return H.encounter==true end
UnitInVehicle=function() return H.vehicle==true end
IsFlying=function() return H.flying==true end
local zoom=12
GetCameraZoom=function() return zoom end
CameraZoomOut=function(amount) zoom=zoom+amount end
CameraZoomIn=function(amount) zoom=zoom-amount end
Minimap={SetZoom=function(self,value) self.zoom=value end}
local barRefreshes=0
MultiActionBar_Update=function() barRefreshes=barRefreshes+1 end
-- Any attempt to use the removed frame integration must fail this test.
local function ForbiddenFrameAccess() error("party/raid frames and Edit Mode must never be accessed by Interface Sync") end
local blocked={__index=ForbiddenFrameAccess,__newindex=ForbiddenFrameAccess}
EditModeManagerFrame=setmetatable({},blocked)
EditModePresetLayoutManager=setmetatable({},blocked)
C_EditMode=setmetatable({},blocked)
CompactPartyFrame=setmetatable({},blocked)
CompactRaidFrameContainer=setmetatable({},blocked)
BattlefieldMapFrame=setmetatable({},blocked)
hooksecurefunc=ForbiddenFrameAccess
local emit

local values,flags,writes,bitWrites={}, {}, {},0
WhatevrOCDDB.interfaceSync={version=1,obsolete=true,values={graphicsQuality="1",assistAttack=false,mapFade="0",raidFramesWidth="110",raidFramesDisplayClassColor="0",raidOptionSortMode="role",showPartyPets="1"}}
local pvpValues={
  showBattlefieldMinimap="1",calendarShowBattlegrounds="1",showHonorAsExperience="1",
  spellDiminishPVPOnlyTriggerableByMe="0",pvpFramesDisplayOnlyHealerPowerBars="1",pvpFramesHealthText="health",
  showArenaEnemyCastbar="0",pvpOptionDisplayPets="0",spellDiminishPVPEnemiesEnabled="0",
  showArenaEnemyFrames="1",pvpFramesDisplayPowerBars="0",showArenaEnemyPets="0",pvpFramesDisplayClassColor="0",
}
for name,value in pairs(pvpValues) do WhatevrOCDDB.interfaceSync.values[name]=value end
C_CVar={}
function C_CVar.GetCVarInfo(name)
  if not values[name] then return nil end
  local f=flags[name] or {}
  return values[name],values[name],f.account==true,f.character~=false,f.locked==true,f.secure==true,f.readOnly==true
end
function C_CVar.SetCVar(name,value)
  local f=flags[name] or {}
  if f.reject then return false end
  writes[#writes+1]={name=name,value=value}
  values[name]=tonumber(value) and tostring(tonumber(value)) or value
  if emit then emit("CVAR_UPDATE",name,value) end
  return true
end
function C_CVar.SetCVarBitfield(name,index,value)
  Check(value==true,"tutorial application must never clear another writer's bit")
  bitWrites=bitWrites+1
  local byteIndex=2+math.floor((index-1)/6)
  local raw=values[name]
  while #raw<byteIndex do raw=raw.."@" end
  local byte=bit.bor(raw:byte(byteIndex),2^((index-1)%6))
  values[name]=raw:sub(1,byteIndex-1)..string.char(byte)..raw:sub(byteIndex+1)
  if emit then emit("CVAR_UPDATE",name,values[name]) end
  return true
end

H.addons.AccWideUILayoutSelection=true
assert(loadfile("WhatevrInterfaceSync.lua"))("WhatevrOCD",core)
local sync=core.InterfaceSync
Check(#sync.policies==79,"the selected policy count must remain complete")
local names={}
for _,policy in ipairs(sync.policies) do
  names[policy.name]=true
  values[policy.name]=policy.mode=="merge-seen" and string.char(2).."C" or policy.seed and "0" or "25"
end
values.assistedCombatHighlight="1"; values.nameplateMaxDistance="80"; values.Sound_MasterVolume="0.25"
values.raidFramesWidth="110"; values.raidFramesDisplayClassColor="0"; values.raidOptionSortMode="role"; values.showPartyPets="1"
for name,value in pairs(pvpValues) do values[name]=value end
local module=core.modules.interfaceSync
module:OnEnable()
local frame
for _,candidate in ipairs(H.frames) do if candidate.events.CVAR_UPDATE then frame=candidate end end
Check(frame,"the controller must listen for selected preference changes")
emit=function(event,...) frame:Fire("OnEvent",event,...) end
H:Flush()
Check(not WhatevrOCDDB.interfaceSync.obsolete and not WhatevrOCDDB.interfaceSync.values.graphicsQuality,
  "unapproved saved fields must not enter the allowlist")
Check(#writes==0 and bitWrites==0,"the original addon must remain the sole owner while loaded")
Check(WhatevrOCDDB.interfaceSync.values.assistAttack=="1","reviewed overrides must be seeded before any alt capture")
Check(WhatevrOCDDB.interfaceSync.values.cameraSavedDistance==nil,"an alt must never supply a camera seed")

H.addons.AccWideUILayoutSelection=false
flags.autoLootRate={character=false,account=true}
flags.equipmentManager={readOnly=true}
flags.enableMouseoverCast={secure=true,reject=true}
sync:RequestApply(); H:Flush()
Check(values.assistAttack=="1" and values.stopAutoAttackOnTargetChange=="1","explicit combat overrides must apply")
Check(values.calendarShowResets=="1" and values.showTamersWQ=="0","map/calendar overrides must apply")
Check(values.assistedCombatHighlight=="1" and values.nameplateMaxDistance=="80" and values.Sound_MasterVolume=="0.25",
  "omitted, permanently owned and local preferences must remain untouched")
for _,write in ipairs(writes) do Check(names[write.name],"all writes must belong to the approved allowlist") end
Check(values.equipmentManager=="0" and sync.issues.equipmentManager,"read-only values must be reported and skipped")
Check(values.enableMouseoverCast=="0" and sync.issues.enableMouseoverCast,"a rejected secure write must be reported")
Check(sync.issues.autoLootRate,"a native scope change must not produce character replay")
Check(bitWrites>0 and values.closedInfoFrames:byte(2)%4==3,"tutorial merging must retain the current character's seen bits")
Check(Minimap.zoom==0,"applied minimap preferences must refresh their visible state")
Check(values.enableMultiActionBars=="127" and barRefreshes==0,
  "bar preferences must sync without calling Blizzard's protected bar rebuild from addon code")
Check(not frame.events.EDIT_MODE_LAYOUTS_UPDATED,"removed frame integration must not listen for Edit Mode changes")
for _,name in ipairs({"raidFramesWidth","raidFramesDisplayClassColor","raidOptionSortMode","showPartyPets"}) do
  Check(WhatevrOCDDB.interfaceSync.values[name]==nil,"obsolete shared frame preferences must be removed from this controller's store")
end
Check(values.raidFramesWidth=="110" and values.raidFramesDisplayClassColor=="0" and values.raidOptionSortMode=="role" and values.showPartyPets=="1",
  "applying shared settings must not touch current party/raid preferences")
values.raidFramesWidth="130"; emit("CVAR_UPDATE","raidFramesWidth"); H:Flush(); emit("PLAYER_LOGOUT")
Check(WhatevrOCDDB.interfaceSync.values.raidFramesWidth==nil and values.raidFramesWidth=="130",
  "frame changes and logout must neither capture nor overwrite excluded frame settings")
for name,value in pairs(pvpValues) do
  Check(values[name]==value and WhatevrOCDDB.interfaceSync.values[name]==nil,
    "PvP settings must remain untouched and stale shared values must be discarded: "..name)
  values[name]=value=="1" and "0" or "1"
  emit("CVAR_UPDATE",name)
end
H:Flush(); emit("PLAYER_LOGOUT"); sync:RequestApply(); H:Flush()
for name,value in pairs(pvpValues) do
  Check(values[name]==(value=="1" and "0" or "1") and WhatevrOCDDB.interfaceSync.values[name]==nil,
    "PvP changes must neither contribute nor be overwritten on reapply/logout: "..name)
end

local db=WhatevrOCDDB.interfaceSync
values.enableMouseoverCast="0"; emit("CVAR_UPDATE","enableMouseoverCast"); H:Flush()
Check(db.values.enableMouseoverCast=="1","a failed initial apply must not let an alt overwrite the reviewed seed")
flags.autoLootRate=nil; flags.equipmentManager=nil; flags.enableMouseoverCast=nil
sync:RequestApply(); H:Flush()
Check(not sync.issues.enableMouseoverCast and values.enableMouseoverCast=="1","an explicit reapply must recover a now-writable setting")
values.mapFade="1"; emit("CVAR_UPDATE","MAPFADE"); H:Flush()
Check(db.values.mapFade=="1","later native settings edits must update the shared value, including case-insensitive events")
sync:RequestApply(); H:Flush()
Check(values.mapFade=="1","reapplying must respect later user changes instead of hard-coding the seed")

local before=#writes
H.combat=true; sync:RequestApply(); H:Flush()
Check(#writes==before,"application must defer during combat")
H.combat=false; emit("PLAYER_REGEN_ENABLED"); H:Flush()
H.encounter=true; values.mapFade="0"; sync:RequestApply(); H:Flush()
Check(values.mapFade=="0","application must defer during encounters")
H.encounter=false; emit("ENCOUNTER_END"); H:Flush()
Check(values.mapFade=="1","deferred application must resume without a polling loop")

-- All four camera seeds must originate from the correct character and realm.
module:OnDisable(); player="Whutevr"; realm="Proudmoore"; module:OnEnable(); H:Flush()
Check(db.values.cameraSavedDistance==nil,"the older same-name realm must not seed the camera")
module:OnDisable(); realm="Tichondrius"
values.cameraSavedPitch="51"; values.cameraSavedPetBattleDistance="22"; values.cameraSavedVehicleDistance="44"; zoom=28
module:OnEnable(); H:Flush()
Check(db.values.cameraSavedDistance=="28" and db.values.cameraSavedPitch=="51" and db.values.cameraSavedPetBattleDistance=="22" and db.values.cameraSavedVehicleDistance=="44",
  "fresh Whutevr runtime camera values must replace no historical fallback")
zoom=33; emit("PLAYER_LOGOUT")
Check(db.values.cameraSavedDistance=="33","normal camera movement must be saved without relying on CVAR_UPDATE")
H.vehicle=true; zoom=5; values.cameraSavedDistance="5"; emit("PLAYER_LOGOUT")
Check(db.values.cameraSavedDistance=="33","vehicle camera state must not contaminate the normal camera")
H.vehicle=false; sync:RequestApply(); H:Flush()
Check(zoom==33,"saved normal zoom must also update the visible camera distance")

-- General controls must be reversible and must not restore excluded data.
local definition=core.generalSettings.WHATEVROCD_INTERFACE_SYNC
definition.set(false)
Check(db.enabled==false and not sync:IsActive(),"the master checkbox must store false correctly")
before=#writes; values.mapFade="0"; emit("CVAR_UPDATE","mapFade"); emit("PLAYER_LOGOUT"); H:Flush()
Check(#writes==before and db.values.mapFade=="1","disabled syncing must neither capture nor apply")
definition.set(true); H:Flush()
Check(db.enabled==nil and sync:IsActive() and values.mapFade=="1","reenabling must resume shared preferences")
local controls={}
local oldHelpers,oldSummary=core.SettingsHelpers,core.AddSettingsSummary
core.SettingsHelpers={AddCheckbox=function(_,_,id,_,_,getter,setter) controls[id]={get=getter,set=setter}; return {} end,AddButtonRow=function() end}
core.AddSettingsSummary=function() end
definition.create({})
controls.WHATEVROCD_INTERFACE_SYNC_CHARACTER.set(false)
Check(WhatevrOCDCharDB.interfaceSync.excluded and not sync:IsActive(),"character exclusions must be stored separately")
values.mapFade="0"; emit("CVAR_UPDATE","mapFade"); emit("PLAYER_LOGOUT"); H:Flush()
Check(db.values.mapFade=="1","an excluded character must not contribute preferences")
controls.WHATEVROCD_INTERFACE_SYNC_CHARACTER.set(true); H:Flush()
Check(values.mapFade=="1","rejoining must apply the shared values before accepting edits")
core.SettingsHelpers,core.AddSettingsSummary=oldHelpers,oldSummary

-- Changing the master during the load delay must not cancel readiness forever.
module:OnDisable(); module:OnEnable(); definition.set(false); H:Flush(); definition.set(true); H:Flush()
Check(sync:IsActive() and sync:GetStatus():find("Interface Sync: 79",1,true),"a load-delay toggle must recover without another login")

-- A later zone loading screen must not enforce settings or snap the camera.
emit("PLAYER_ENTERING_WORLD"); H:Flush()
before=#writes; zoom=35; emit("PLAYER_ENTERING_WORLD"); H:Flush()
Check(#writes==before and zoom==35,"ordinary zone transitions must not reapply login preferences")

H.addons.AccWideUILayoutSelection=true; emit("ADDON_LOADED","AccWideUILayoutSelection")
before=#writes; values.mapFade="0"; emit("CVAR_UPDATE","mapFade"); emit("PLAYER_LOGOUT"); H:Flush()
Check(#writes==before and db.values.mapFade=="1","a late source-addon load must stop writes and capture immediately")
H.addons.AccWideUILayoutSelection=false
module:OnDisable()
Check(not next(frame.events),"disabling must unregister events")
before=#writes; H:Flush(H.now+60)
Check(#writes==before,"disabled controller must leave no recurring work")
Check(sync.MergeSeen(string.char(2).."A",string.char(2).."B")==string.char(2).."C","six-bit merge must union bits")
Check(sync.MergeSeen("unsupported",string.char(2).."A")==nil,"unknown encodings must not be overwritten")
Check(barRefreshes==0,"reapply, recovery and lifecycle events must never rebuild Blizzard's protected bars")
print("Interface Sync lifecycle, ownership, seed, merge, camera, frame and PvP exclusion tests passed")
