-- Share the approved account-wide CVar policies and camera preferences.
local _, core = ...
local Sync = {}
core.InterfaceSync = Sync
local policies = {
  { name="calendarShowResets", seed="1" },
  { name="calendarShowHolidays", seed="1" },
  { name="calendarShowWeeklyHolidays", seed="0" },
  { name="calendarShowDarkmoon", seed="1" },
  { name="calendarShowLockouts", seed="1" },
  { name="enableMultiActionBars", seed="127" },
  { name="assistedCombatReduceHighlights", seed="1" },
  { name="missingTransmogSourceInItemTooltips", seed="0" },
  { name="guildRewardsUsable", seed="0" },
  { name="equipmentManager", seed="1" },
  { name="guildRewardsCategory", seed="0" },
  { name="showCustomSetDetails", seed="1" },
  { name="AutoPushSpellToActionBar", seed="0" },
  { name="collapseExpandBuffs", seed="1" },
  { name="showOutfitDetails", seed="1" },
  { name="miniDressUpFrame", seed="1" },
  { name="guildNewsFilter", seed="0" },
  { name="miniCommunitiesFrame", seed="0" },
  { name="blockTrades", seed="0" },
  { name="SoftTargetEnemyArc", seed="2" },
  { name="SoftTargetEnemyRange", seed="45.000000" },
  { name="SoftTargetEnemy", seed="1" },
  { name="SoftTargetFriendRange", seed="45.000000" },
  { name="SoftTargetFriend", seed="0" },
  { name="SoftTargetFriendArc", seed="2" },
  { name="damageMeterResetOnNewInstance", seed="1" },
  { name="damageMeterEnabled", seed="1" },
  { name="blockChannelInvites", seed="0" },
  { name="questPOILocalStory", seed="0" },
  { name="showDungeonEntrancesOnMap", seed="1" },
  { name="mapFade", seed="0" },
  { name="questPOIWQ", seed="1" },
  { name="scrollToLogQuest", seed="0" },
  { name="digSites", seed="0" },
  { name="worldQuestFilterEquipment", seed="1" },
  { name="primaryProfessionsFilter", seed="1" },
  { name="questPOI", seed="1" },
  { name="showDelveEntrancesOnMap", seed="1" },
  { name="dragonRidingRacesFilterWQ", seed="1" },
  { name="contentTrackingFilter", seed="1" },
  { name="miniWorldMap", seed="1" },
  { name="worldQuestFilterReputation", seed="1" },
  { name="worldQuestFilterAnima", seed="1" },
  { name="worldQuestFilterResources", seed="1" },
  { name="secondaryProfessionsFilter", seed="1" },
  { name="showQuestObjectivesInLog", seed="1" },
  { name="worldQuestFilterProfessionMaterials", seed="0" },
  { name="dragonRidingRacesFilter", seed="1" },
  { name="worldQuestFilterGold", seed="1" },
  { name="showTamersWQ", seed="0" },
  { name="questLogOpen", seed="1" },
  { name="showTamers", seed="0" },
  { name="worldQuestFilterArtifactPower", seed="1" },
  { name="autoLootRate", seed="150" },
  { name="enableMouseoverCast", seed="1" },
  { name="displaySpellActivationOverlays", seed="1" },
  { name="lossOfControl", seed="1" },
  { name="threatWarning", seed="3" },
  { name="noBuffDebuffFilterOnTarget", seed="0" },
  { name="closedExtraAbiltyTutorials", seed="\002@nQ@@pL@D@BP@@`A", mode="merge-seen" },
  { name="closedInfoFrames", seed="\002@e\127\127c\127o~SXTfFB~VLA[wz\127w_@zwA", mode="merge-seen" },
  { name="empowerTapControls", seed="0" },
  { name="autoSelfCast", seed="1" },
  { name="cameraSavedDistance", mode="capture-whutevr" },
  { name="cameraSavedPetBattleDistance", mode="capture-whutevr" },
  { name="cameraSavedPitch", mode="capture-whutevr" },
  { name="cameraSavedVehicleDistance", mode="capture-whutevr" },
  { name="externalDefensivesEnabled", seed="1" },
  { name="TargetAutoEnemy", seed="1" },
  { name="TargetAutoLock", seed="0" },
  { name="assistAttack", seed="1" },
  { name="TargetAutoFriend", seed="1" },
  { name="stopAutoAttackOnTargetChange", seed="1" },
  { name="TargetEnemyAttacker", seed="1" },
  { name="nameplateSelectedAlpha", seed="1" },
  { name="nameplateShowSelf", seed="1" },
  { name="nameplateGameObjectMaxDistance", seed="60" },
  { name="minimapZoom", seed="0" },
  { name="minimapInsideZoom", seed="0" },
}
Sync.policies = policies

core:RegisterDatabaseRootKey("account", "interfaceSync")
core:RegisterDatabaseRootKey("character", "interfaceSync")
local Read = core.SafeCallValues
local byName, byLower = {}, {}
for _, policy in ipairs(policies) do
  byName[policy.name], byLower[policy.name:lower()] = policy, policy
end
local db, character, frame
local runtimePhase = "disabled"
local applying, pending, initialized = false, false, false
local enteredWorld=false
local eligible, dirty, observed = {}, {}, {}
Sync.issues = {}

local function ValidMask(value)
  return type(value)=="string" and #value<=256 and value:byte(1)==2
    and not value:sub(2):find("[^\064-\127]")
end

-- Decode the CvarUtil.lua bitfield as a version byte followed by six-bit bytes.
-- Merge seen tutorial bits monotonically through native SetCVarBitfield calls.
local function MergeSeen(left, right)
  if not ValidMask(left) or not ValidMask(right) then return nil end
  local result = { string.char(2) }
  for index=2, math.max(#left, #right) do
    result[index] = string.char(bit.bor(left:byte(index) or 64, right:byte(index) or 64))
  end
  while #result>1 and result[#result]=="@" do result[#result]=nil end
  return table.concat(result)
end
Sync.MergeSeen = MergeSeen

local function ValidValue(policy, value)
  if type(value)~="string" or #value>1024 then return false end
  if policy.mode=="merge-seen" then return ValidMask(value) end
  if policy.mode=="capture-whutevr" or tonumber(policy.seed) then
    local number=tonumber(value)
    return number~=nil and number==number and math.abs(number)<100000000
  end
  return value~="" and not value:find("[%c]")
end

local function Database()
  if initialized then return end
  WhatevrOCDDB = type(WhatevrOCDDB)=="table" and WhatevrOCDDB or {}
  WhatevrOCDCharDB = type(WhatevrOCDCharDB)=="table" and WhatevrOCDCharDB or {}
  db = type(WhatevrOCDDB.interfaceSync)=="table" and WhatevrOCDDB.interfaceSync or {}
  character = type(WhatevrOCDCharDB.interfaceSync)=="table" and WhatevrOCDCharDB.interfaceSync or {}
  WhatevrOCDDB.interfaceSync, WhatevrOCDCharDB.interfaceSync = db, character
  if db.version~=nil and db.version~=1 then
    Sync.incompatibleVersion=true
    initialized=true
    return
  end
  core:PruneDatabaseTable(db, {version=true, enabled=true, values=true})
  core:PruneDatabaseTable(character, {excluded=true})
  if db.enabled~=false then db.enabled=nil end
  if character.excluded~=true then character.excluded=nil end
  db.values = type(db.values)=="table" and db.values or {}
  for name, value in pairs(db.values) do
    if not byName[name] or not ValidValue(byName[name], value) then db.values[name]=nil end
  end
  for _, policy in ipairs(policies) do
    if db.values[policy.name]==nil and policy.seed then db.values[policy.name]=policy.seed end
  end
  db.version=1
  initialized=true
end

local function SourceLoaded()
  return Read(C_AddOns and C_AddOns.IsAddOnLoaded, "AccWideUILayoutSelection")==true
    or Read(IsAddOnLoaded, "AccWideUILayoutSelection")==true
end

function Sync:IsActive()
  Database()
  return runtimePhase~="disabled" and not self.incompatibleVersion and db.enabled~=false and not character.excluded and not SourceLoaded()
end

local function Busy()
  return Read(InCombatLockdown)==true or Read(IsEncounterInProgress)==true
    or Read(UnitAffectingCombat, "player")==true
end

local function CameraContext()
  return not Busy() and Read(UnitInVehicle,"player")~=true and Read(UnitOnTaxi,"player")~=true
    and Read(C_PetBattles and C_PetBattles.IsInBattle)~=true and Read(IsFlying)~=true
end

local function IsWhutevr()
  local name, realm = Read(UnitFullName, "player")
  realm = realm or Read(GetRealmName)
  return name=="Whutevr" and type(realm)=="string" and realm:gsub("[%s%-]", "")=="Tichondrius"
end

local function Info(policy)
  local api = C_CVar and C_CVar.GetCVarInfo or GetCVarInfo
  local value, _, account, perCharacter, locked, secure, readOnly = Read(api, policy.name)
  if not ValidValue(policy, value) then return nil, "unavailable or invalid value" end
  if account or perCharacter~=true then return nil, "native storage scope changed" end
  return { value=value, locked=locked, secure=secure, readOnly=readOnly }
end

local function Equal(left, right)
  if left==right then return true end
  local a,b=tonumber(left),tonumber(right)
  return a~=nil and b~=nil and math.abs(a-b)<0.000001
end

local function SetValue(policy, value)
  local info, reason = Info(policy)
  if not info then return false, reason end
  if Equal(info.value, value) then return true end
  if info.locked or info.readOnly then return false, "locked or read-only" end
  local api = C_CVar and C_CVar.SetCVar or SetCVar
  local ok, result = core.SafeCall(api, policy.name, value)
  if not ok or result==false then return false, "client rejected the write" end
  local after = Info(policy)
  return after~=nil and Equal(after.value, value), "client did not retain the requested value"
end

local function ApplyProgress(policy)
  local info, reason=Info(policy)
  if not info then return false,reason end
  local union=MergeSeen(db.values[policy.name],info.value)
  if not union then return false,"unrecognized tutorial encoding" end
  db.values[policy.name]=union
  if union==info.value then return true end
  if info.locked or info.readOnly then return false,"locked or read-only" end
  local setter=C_CVar and C_CVar.SetCVarBitfield or SetCVarBitfield
  if type(setter)~="function" then return false,"tutorial bitfield API unavailable" end
  for byteIndex=2,#union do
    local wanted,existing=union:byte(byteIndex),info.value:byte(byteIndex) or 64
    for bitIndex=0,5 do
      local mask=2^bitIndex
      if bit.band(wanted,mask)~=0 and bit.band(existing,mask)==0 then
        local ok,result=core.SafeCall(setter,policy.name,(byteIndex-2)*6+bitIndex+1,true)
        if not ok or result==false then return false,"tutorial completion write rejected" end
      end
    end
  end
  local after=Info(policy)
  return after~=nil and MergeSeen(union,after.value)==MergeSeen(after.value,after.value),"tutorial completion did not persist"
end

function Sync:CaptureCamera(replace)
  Database()
  if not self:IsActive() or runtimePhase~="ready" or not IsWhutevr() or not CameraContext() then return false end
  local captured=false
  for _,policy in ipairs(policies) do
    if policy.mode=="capture-whutevr" and (replace or db.values[policy.name]==nil) then
      local info=Info(policy)
      local value=info and info.value
      if policy.name=="cameraSavedDistance" then
        local zoom=Read(GetCameraZoom)
        if type(zoom)=="number" then value=tostring(zoom) end
      end
      if ValidValue(policy,value) then db.values[policy.name]=value; captured=true end
    end
  end
  return captured
end

function Sync:Capture()
  if not self:IsActive() or runtimePhase~="ready" or applying then return end
  for name in pairs(dirty) do
    dirty[name]=nil
    local policy=byName[name]
    if eligible[name] and (policy.mode~="capture-whutevr" or CameraContext()) then
      local info=Info(policy)
      local current=info and info.value
      if name=="cameraSavedDistance" then
        local zoom=Read(GetCameraZoom)
        if type(zoom)=="number" then current=tostring(zoom) end
      end
      if info and ValidValue(policy,current) and not Equal(current,observed[name]) then
        local value=policy.mode=="merge-seen" and MergeSeen(db.values[name],current) or current
        if value then db.values[name]=value; observed[name]=current end
      end
    end
  end
end

function Sync:Apply()
  if not self:IsActive() or runtimePhase~="ready" then return false end
  if Busy() then pending=true; return false end
  pending=false
  self:Capture()
  self:CaptureCamera(false)
  applying=true
  for _,policy in ipairs(policies) do
    local name=policy.name
    local value=db.values[name]
    eligible[name]=nil
    if value and (policy.mode~="capture-whutevr" or CameraContext()) then
      local ok,reason
      if policy.mode=="merge-seen" then ok,reason=ApplyProgress(policy)
      else ok,reason=SetValue(policy,value) end
      if ok then
        local info=Info(policy)
        observed[name]=info and info.value
        eligible[name]=true
        self.issues[name]=nil
      else self.issues[name]=reason end
    elseif value then pending=true
    else self.issues[name]="awaiting fresh Whutevr camera capture" end
  end
  if eligible.cameraSavedDistance and CameraContext() then
    local current,target=Read(GetCameraZoom),tonumber(db.values.cameraSavedDistance)
    if type(current)=="number" and target and math.abs(target-current)>0.01 then
      core.SafeCall(target>current and CameraZoomOut or CameraZoomIn,math.abs(target-current))
    end
  end
  -- Let native world and action-bar events update visibility; calling
  -- MultiActionBar_Update here would taint protected action-bar state.
  if eligible.minimapZoom or eligible.minimapInsideZoom then
    core.SafeMethod(Minimap,"SetZoom",tonumber(db.values[Read(IsIndoors) and "minimapInsideZoom" or "minimapZoom"]))
  end
  applying=false
  return true
end

function Sync:RequestApply(delay)
  if not self:IsActive() then return false end
  core:Defer("interfaceSync.apply",delay or 0,function() self:Apply() end,"interfaceSync")
  return true
end

function Sync:GetStatus()
  Database()
  if self.incompatibleVersion then return "Interface Sync saved data uses an unsupported version; it has been left untouched." end
  if runtimePhase=="disabled" or db.enabled==false then return "Interface Sync is disabled." end
  if character.excluded then return "This character is excluded from Interface Sync." end
  if SourceLoaded() then return "Waiting: disable Account Wide Interface Settings and reload to use Interface Sync." end
  if runtimePhase~="ready" then return "Waiting for the character to finish loading." end
  local count=0
  for _ in pairs(self.issues) do count=count+1 end
  return ("Interface Sync: %d sharing policies; %d need attention%s."):format(#policies,count,pending and "; application deferred" or "")
end

local function Report()
  core:Print(Sync:GetStatus())
  local names={}
  for name in pairs(Sync.issues) do names[#names+1]=name end
  table.sort(names)
  for _,name in ipairs(names) do core:Print(name..": "..Sync.issues[name]) end
end

local function SetEnabled(value)
  Database()
  if Sync.incompatibleVersion then return end
  if value==false then db.enabled=false else db.enabled=nil end
  if db.enabled==false then
    core:CancelDeferredOwner("interfaceSync"); wipe(dirty)
  elseif runtimePhase~="disabled" then Sync:RequestApply() end
end

local function SetIncluded(value)
  Database(); character.excluded=value==false and true or nil
  wipe(dirty); wipe(eligible)
  core:CancelDeferredOwner("interfaceSync")
  if value then Sync:RequestApply() end
end

local module={name="Interface Sync",defaultEnabled=true,showInModules=false,lifecyclePriority=20}
local function ScheduleReadiness()
  runtimePhase="settling"
  core:Defer("interfaceSync.ready",5,function()
    runtimePhase="ready"
    Sync:RequestApply()
  end,"interfaceSync.lifecycle")
end

function module:OnEnable()
  Database(); runtimePhase="settling"
  enteredWorld=Read(IsLoggedIn)==true
  frame=frame or CreateFrame("Frame")
  frame:SetScript("OnEvent",function(_,event,name)
    if event=="PLAYER_LOGIN" or event=="PLAYER_ENTERING_WORLD" then
      if event=="PLAYER_ENTERING_WORLD" and enteredWorld then
        if pending then Sync:RequestApply() end
        return
      end
      if event=="PLAYER_ENTERING_WORLD" then enteredWorld=true end
      core:CancelDeferredOwner("interfaceSync")
      core:CancelDeferred("interfaceSync.ready")
      ScheduleReadiness()
    elseif event=="CVAR_UPDATE" then
      if not applying and runtimePhase=="ready" and type(name)=="string" then
        local policy=byLower[name:lower()]
        if policy and Sync:IsActive() then dirty[policy.name]=true; core:Defer("interfaceSync.capture",0.2,function() Sync:Capture() end,"interfaceSync") end
      end
    elseif event=="PLAYER_LOGOUT" then
      if runtimePhase=="ready" and Sync:IsActive() then
        for name in pairs(eligible) do dirty[name]=true end
        Sync:Capture()
      end
    elseif event=="ADDON_LOADED" then
      if SourceLoaded() then core:CancelDeferredOwner("interfaceSync"); wipe(eligible); wipe(dirty) end
    elseif pending then Sync:RequestApply()
    elseif IsWhutevr() and Sync:IsActive() then
      for _,policy in ipairs(policies) do
        if policy.mode=="capture-whutevr" and db.values[policy.name]==nil then Sync:RequestApply(); break end
      end
    end
  end)
  for _,event in ipairs({"PLAYER_LOGIN","PLAYER_ENTERING_WORLD","PLAYER_LOGOUT","CVAR_UPDATE","PLAYER_REGEN_ENABLED","ENCOUNTER_END","ADDON_LOADED","UNIT_EXITED_VEHICLE","PET_BATTLE_CLOSE","PLAYER_CONTROL_GAINED","PLAYER_MOUNT_DISPLAY_CHANGED"}) do frame:RegisterEvent(event) end
  if Read(IsLoggedIn)==true then
    ScheduleReadiness()
  end
end
function module:OnDisable()
  Sync:Capture()
  runtimePhase="disabled"; pending=false; enteredWorld=false
  core:CancelDeferredOwner("interfaceSync")
  core:CancelDeferredOwner("interfaceSync.lifecycle")
  if frame then frame:UnregisterAllEvents() end
  wipe(eligible); wipe(dirty); wipe(observed)
end
core:RegisterModule("interfaceSync",module)

core:RegisterGeneralSetting({
  id="WHATEVROCD_INTERFACE_SYNC",label="Interface Sync",default=true,section="Interface Sync",order=10,
  get=function() Database(); return db.enabled~=false end,set=SetEnabled,
  create=function(category)
    local helpers=core.SettingsHelpers
    local master=helpers:AddCheckbox(category,"WHATEVROCD_INTERFACE_SYNC","Share Interface Settings",true,
      function() Database(); return db.enabled~=false end,SetEnabled,
      "Shares your selected interface preferences across characters. Waits while Account Wide Interface Settings is loaded. Change shared preferences in Blizzard's normal settings.")
    local child=helpers:AddCheckbox(category,"WHATEVROCD_INTERFACE_SYNC_CHARACTER","Include This Character",true,
      function() Database(); return not character.excluded end,SetIncluded,
      "Applies shared preferences and contributes later changes. Turn this off to keep this character independent.")
    if child and master and child.SetParentInitializer then child:SetParentInitializer(master,function() return db.enabled~=false end) end
    core:AddSettingsSummary(category,"Shares the selected gameplay and interface preferences. Party and raid frames, PvP preferences, graphics, audio, chat windows and Edit Mode remain under their existing controls.")
  end,
})
core:RegisterSlashSubcommand("interfacesync",function(message)
  local action=type(message)=="string" and message:match("^%S+%s+(%S+)")
  if action=="apply" then Sync:RequestApply()
  elseif action=="camera" then Sync:CaptureCamera(true); Sync:RequestApply()
  elseif action=="save" then for name in pairs(eligible) do dirty[name]=true end; Sync:Capture() end
  Report()
end)
