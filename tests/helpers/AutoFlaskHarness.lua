-- Real core/deferred-work logic with a small simulated player and macro API.
local LoadFile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function New(saved)
  local H={core={},frames={},timers={},counts={},account={},character={},actions={},errors={},messages={},now=0,
    specID=250,initialized=true,creates=0,edits=0,deletes=0,placements=0,reads=0}
  WhatevrOCDDB=saved or {}; WhatevrOCDCharDB={}; SlashCmdList={}
  WhatevrOCDDB.core=WhatevrOCDDB.core or {modulesEnabled={}}
  Constants={MacroConsts={MAX_ACCOUNT_MACROS=120,MAX_CHARACTER_MACROS=30}}
  issecretvalue=function(value) return type(value)=="table" and value.secret==true end
  wipe=function(value) for key in pairs(value) do value[key]=nil end end
  geterrorhandler=function() return function(message) H.errors[#H.errors+1]=message end end
  CreateFrame=function()
    local frame={events={},scripts={}}
    function frame:RegisterEvent(event) self.events[event]=true end
    function frame:UnregisterEvent(event) self.events[event]=nil end
    function frame:UnregisterAllEvents() self.events={} end
    function frame:SetScript(event,callback) self.scripts[event]=callback end
    H.frames[#H.frames+1]=frame
    return frame
  end
  C_Timer={After=function(delay,callback) H.timers[#H.timers+1]={at=H.now+delay,callback=callback} end}
  IsLoggedIn=function() return not H.loggedOut end
  InCombatLockdown=function() return H.combat==true end
  UnitClass=function() return "Death Knight","DEATHKNIGHT",6 end
  UnitLevel=function() return H.level or 90 end
  local names={[250]="Blood",[251]="Frost",[252]="Unholy"}
  C_SpecializationInfo={
    IsInitialized=function() return H.initialized end,
    GetSpecialization=function() return H.specID and H.specID-249 end,
    GetSpecializationInfo=function(index)
      if H.badSpec then return {secret=true} end
      if names[index+249] then return index+249,names[index+249] end
    end,
    GetNumSpecializationsForClassID=function() return 3 end,
  }
  C_Item={GetItemCount=function(id,bank,uses,reagentBank,accountBank)
    H.reads=H.reads+1
    assert(bank==false and uses==false and reagentBank==false and accountBank==false,"only carried flask stacks must be counted")
    if H.unreadable==id then return {secret=true} end
    if H.countError==id then error("unreadable count") end
    return H.counts[id] or 0
  end}
  local function At(index) return index>120 and H.character[index-120] or H.account[index] end
  local function Index(macro)
    for index,entry in ipairs(H.account) do if entry==macro then return index end end
    for index,entry in ipairs(H.character) do if entry==macro then return index+120 end end
  end
  GetNumMacros=function()
    if H.badMacroCounts then return {secret=true} end
    return #H.account,#H.character
  end
  GetMacroInfo=function(index)
    if H.badMetadata==index then error("unreadable macro") end
    local macro=At(index)
    if macro then return macro.name,1,macro.body end
  end
  CreateMacro=function(name,_,body,perCharacter)
    assert(not perCharacter,"AutoFlask must be an account macro")
    if H.failCreate then return nil end
    H.creates=H.creates+1; H.account[#H.account+1]={name=name,body=body}
    return #H.account
  end
  EditMacro=function(index,_,_,body)
    if H.failEdit then return nil end
    H.edits=H.edits+1
    if not H.silentEdit then At(index).body=body end
    return index
  end
  DeleteMacro=function(index)
    if H.failDelete then return end
    local macro=At(index)
    assert(macro,"duplicate deletion must resolve the current index")
    H.deletes=H.deletes+1
    if index>120 then table.remove(H.character,index-120) else table.remove(H.account,index) end
    for slot,entry in pairs(H.actions) do if entry.kind=="macro" and entry.macro==macro then H.actions[slot]=nil end end
  end
  GetActionInfo=function(slot)
    if H.badAction==slot then return {secret=true} end
    local entry=H.actions[slot]
    if entry then return entry.kind,entry.kind=="macro" and Index(entry.macro) or entry.id end
  end
  GetCursorInfo=function()
    if H.cursor then return H.cursor.kind,H.cursor.macro and Index(H.cursor.macro) or H.cursor.id end
  end
  PickupMacro=function(index) if not H.failPickup then H.cursor={kind="macro",macro=At(index)} end end
  PlaceAction=function(slot)
    if not H.failPlace then H.placements=H.placements+1; H.actions[slot],H.cursor=H.cursor,H.actions[slot] end
  end
  ClearCursor=function() H.cursor=nil end
  assert(LoadFile("WhatevrOCD.lua"))("WhatevrOCD",H.core)
  function H.core:Print(message) H.messages[#H.messages+1]=message end
  assert(LoadFile("WhatevrAutoFlask.lua"))("WhatevrOCD",H.core)
  H.flask=H.core.AutoFlask
  function H:Emit(event,...)
    for _,frame in ipairs(self.frames) do
      if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
    end
  end
  function H:Flush()
    local steps=0
    while #self.timers>0 do
      table.sort(self.timers,function(a,b) return a.at<b.at end)
      local timer=table.remove(self.timers,1)
      self.now=timer.at; timer.callback(); steps=steps+1
      assert(steps<100,"flask readiness retries must be bounded")
    end
  end
  function H:Enable() assert(self.core:SetModuleEnabled("autoflask",true)); self:Flush() end
  function H:Body() return self.account[1] and self.account[1].body end
  return H
end
return New
