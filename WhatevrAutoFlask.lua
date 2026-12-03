-- Generate the flask macro from shared defaults or the active specialization's priority list.
local _, core = ...
local flask = { enabled=false }
core.AutoFlask = flask
core:RegisterDatabaseRootKey("account", "flaskMacros")

local OWNER, MACRO, VERSION = "autoFlask", "AutoFlask", 1
local Settings, Panel = core.SettingsAPI, core.SettingsPanel
local macroConstants = Constants and Constants.MacroConsts or {}
local ACCOUNT_MACROS = macroConstants.MAX_ACCOUNT_MACROS or MAX_ACCOUNT_MACROS or 120
local CHARACTER_MACROS = macroConstants.MAX_CHARACTER_MACROS or MAX_CHARACTER_MACROS or 30
local db, eventFrame, category, statusFrame, itemRows, editorSpecID, navigationDirty
local blockedOn
local inventoryPending, listening, generation, retries = false, false, 0, 0
local status, lastApplied, lastCounts, reportedIssue, lastKnownSpecID

-- Quality and source order follows live tooltips checked on 2026-11-06;
-- fleeting item IDs do not consistently increase with rank.
flask.Catalog = {{ name=MACRO, label="Auto Flask", items={
  {id=245931, name="Fleeting Flask of the Blood Knights (Rank 2)"},
  {id=245930, name="Fleeting Flask of the Blood Knights (Rank 1)"},
  {id=241324, name="Flask of the Blood Knights (Rank 2)"},
  {id=241325, name="Flask of the Blood Knights (Rank 1)"},
  {id=245933, name="Fleeting Flask of the Magisters (Rank 2)"},
  {id=245932, name="Fleeting Flask of the Magisters (Rank 1)"},
  {id=241322, name="Flask of the Magisters (Rank 2)"},
  {id=241323, name="Flask of the Magisters (Rank 1)"},
  {id=245929, name="Fleeting Flask of the Shattered Sun (Rank 2)"},
  {id=245928, name="Fleeting Flask of the Shattered Sun (Rank 1)"},
  {id=241326, name="Flask of the Shattered Sun (Rank 2)"},
  {id=241327, name="Flask of the Shattered Sun (Rank 1)"},
  {id=245926, name="Fleeting Flask of Thalassian Resistance (Rank 2)"},
  {id=245927, name="Fleeting Flask of Thalassian Resistance (Rank 1)"},
  {id=241320, name="Flask of Thalassian Resistance (Rank 2)"},
  {id=241321, name="Flask of Thalassian Resistance (Rank 1)"},
}}}
local items, byID = flask.Catalog[1].items, {}
flask.CatalogItemIDs = {}
for _, item in ipairs(items) do byID[item.id]=item; flask.CatalogItemIDs[item.id]=true end

local function Integer(value, maximum)
  return type(value)=="number" and value>0 and value<=maximum and value==math.floor(value)
end

local function Read(callback, ...)
  local ok, a, b, c, d, e = core.SafeCall(callback, ...)
  if ok then return a, b, c, d, e end
end

local function SpecAPI(name)
  return C_SpecializationInfo and C_SpecializationInfo[name] or _G[name]
end

local function NormalizeProfile(profile)
  profile = type(profile)=="table" and profile or {}
  local order, seen, disabled = {}, {}, {}
  local saved = type(profile.itemOrder)=="table" and profile.itemOrder or {}
  local flags = type(profile.disabledItems)=="table" and profile.disabledItems or {}
  for _, id in ipairs(saved) do
    if byID[id] and not seen[id] then
      seen[id]=true; order[#order+1]=id
      if flags[id]==true then disabled[id]=true end
    end
  end
  for _, item in ipairs(items) do
    if not seen[item.id] then order[#order+1]=item.id; disabled[item.id]=true end
  end
  profile.itemOrder, profile.disabledItems = order, disabled
  core:PruneDatabaseTable(profile, {itemOrder=true, disabledItems=true, useCustom=true})
  return profile
end

local function CopyProfile(profile)
  local copy = {itemOrder={}, disabledItems={}}
  for index, id in ipairs(profile.itemOrder) do copy.itemOrder[index]=id end
  for id in pairs(profile.disabledItems) do copy.disabledItems[id]=true end
  return copy
end

function flask:InitializeStore()
  WhatevrOCDDB = type(WhatevrOCDDB)=="table" and WhatevrOCDDB or {}
  local saved = WhatevrOCDDB.flaskMacros
  if type(saved)=="table" and saved.version~=nil and saved.version~=VERSION then
    return false, "Saved Flask Priorities Use An Unsupported Version."
  end
  if db and db==saved then return true end
  db = type(saved)=="table" and saved or {}
  WhatevrOCDDB.flaskMacros = db
  db.version = VERSION
  db.defaultProfile = NormalizeProfile(db.defaultProfile)
  db.defaultProfile.useCustom = nil
  db.specProfiles = type(db.specProfiles)=="table" and db.specProfiles or {}
  for id, profile in pairs(db.specProfiles) do
    if not Integer(id,10000) or type(profile)~="table" then db.specProfiles[id]=nil
    else
      db.specProfiles[id]=NormalizeProfile(profile)
      profile.useCustom=profile.useCustom==true
    end
  end
  db.ownedMacros = type(db.ownedMacros)=="table" and db.ownedMacros or {}
  for name, ownership in pairs(db.ownedMacros) do
    if name~=MACRO or type(ownership)~="table" or type(ownership.body)~="string"
      or #ownership.body>(MAX_MACRO_LENGTH or 255) then db.ownedMacros[name]=nil
    else core:PruneDatabaseTable(ownership,{body=true}) end
  end
  core:PruneDatabaseTable(db,{version=true,defaultProfile=true,specProfiles=true,ownedMacros=true})
  return true
end

function flask:GetProfile(specID)
  if not self:InitializeStore() then return nil end
  local custom = db.specProfiles[specID]
  if custom and custom.useCustom then return custom, true end
  return db.defaultProfile, false
end

function flask:UsesCustomPriorities(specID)
  local _, custom = self:GetProfile(specID)
  return custom==true
end

local function PreferencesChanged()
  flask:ScheduleMacroUpdate()
  flask:RefreshSettings()
end

function flask:SetUseCustom(specID, enabled)
  if not Integer(specID,10000) or not self:InitializeStore() then return false end
  local profile = db.specProfiles[specID]
  if not profile and enabled then profile=CopyProfile(db.defaultProfile); db.specProfiles[specID]=profile end
  if profile then profile.useCustom=enabled==true end
  PreferencesChanged()
  return true
end

function flask:CopyDefault(specID)
  if not self:UsesCustomPriorities(specID) then return false end
  local profile = CopyProfile(db.defaultProfile)
  profile.useCustom=true; db.specProfiles[specID]=profile
  PreferencesChanged()
  return true
end

function flask:IsItemEnabled(specID, itemID)
  local profile = self:GetProfile(specID)
  return profile~=nil and byID[itemID]~=nil and not profile.disabledItems[itemID]
end

local function EditableProfile(specID)
  local profile, custom = flask:GetProfile(specID)
  if specID==0 or custom then return profile end
end

function flask:SetItemEnabled(specID, itemID, enabled)
  local profile = EditableProfile(specID)
  if not profile or not byID[itemID] then return false end
  profile.disabledItems[itemID]=enabled~=true or nil
  PreferencesChanged()
  return true
end

function flask:GetItemPriority(specID, itemID)
  local profile = self:GetProfile(specID)
  if profile then
    for index, id in ipairs(profile.itemOrder) do if id==itemID then return index,#profile.itemOrder end end
  end
end

function flask:MoveItem(specID, itemID, direction)
  local profile = EditableProfile(specID)
  if not profile or (direction~=-1 and direction~=1) then return false end
  local index, count = self:GetItemPriority(specID,itemID)
  if not index or index+direction<1 or index+direction>count then return false end
  local order=profile.itemOrder
  order[index],order[index+direction]=order[index+direction],order[index]
  PreferencesChanged()
  return true
end

function flask:GetMacroOwnership(name)
  if name==MACRO and self:InitializeStore() then return db.ownedMacros[name] end
end

function flask:GetActiveContext()
  local initialized = SpecAPI("IsInitialized")
  if initialized and Read(initialized)~=true then return nil end
  local ok, index = core.SafeCall(SpecAPI("GetSpecialization"))
  if not ok then return nil end
  if index==nil or index==0 then
    -- Accept an unspecced context only after spec data initializes or for a
    -- low-level character; retain the previous context during transient spec changes.
    local level=Read(UnitLevel,"player")
    if lastKnownSpecID then return nil end
    if initialized or (type(level)=="number" and level>0 and level<10) then
      return {specID=0,specName="No Specialization"}
    end
    return nil
  end
  if not Integer(index,10) then return nil end
  local specID, name = Read(SpecAPI("GetSpecializationInfo"),index)
  if not Integer(specID,10000) or type(name)~="string" then return nil end
  lastKnownSpecID=specID
  return {specID=specID,specName=name}
end

function flask:GetSpecOptions()
  local options = {{value=0,label="Default (All Specs)"}}
  local _, _, classID = Read(UnitClass,"player")
  local count = classID and Read(SpecAPI("GetNumSpecializationsForClassID"),classID)
    or Read(SpecAPI("GetNumSpecializations"))
  if not Integer(count,10) then return options end
  for index=1,count do
    local id, name = Read(SpecAPI("GetSpecializationInfo"),index)
    if Integer(id,10000) and type(name)=="string" then options[#options+1]={value=id,label=name} end
  end
  return options
end

function flask:GetEditingSpecID()
  if editorSpecID==nil then
    local context=self:GetActiveContext()
    if context then editorSpecID=context.specID end
  end
  return editorSpecID or 0
end

function flask:SetEditingSpecID(specID)
  for _, option in ipairs(self:GetSpecOptions()) do
    if option.value==specID then editorSpecID=specID; self:RefreshSettings(); return true end
  end
  return false
end

function flask:GetBagCount(itemID)
  local count=Read(C_Item and C_Item.GetItemCount or GetItemCount,itemID,false,false,false,false)
  if type(count)=="number" and count>=0 and count<math.huge then return count end
end

function flask:BuildSelection()
  local valid, reason=self:InitializeStore()
  if not valid then return nil,"error",reason end
  local context=self:GetActiveContext()
  if not context then return nil,"waiting","Waiting For Specialization Data." end
  local profile, custom=self:GetProfile(context.specID)
  local first, selected, selectedCount
  for _, id in ipairs(profile.itemOrder) do
    if not profile.disabledItems[id] then
      first=first or id
      local count=self:GetBagCount(id)
      if count==nil then return nil,"waiting","Waiting For Flask Bag Counts." end
      if count>0 then selected,selectedCount=id,count; break end
    end
  end
  local id=selected or first
  return {
    specID=context.specID, specName=context.specName, custom=custom,
    itemID=id, count=selectedCount or 0,
    state=selected and "ready" or first and "missing" or "empty",
    message=selected and "Ready" or first and "No Allowed Flasks In Bags" or "No Flasks Enabled",
    body=id and ("#showtooltip item:%d\n/use item:%d"):format(id,id) or "#showtooltip",
  }
end

local function NormalizeBody(body)
  if type(body)~="string" then return nil end
  body=body:gsub("\r\n","\n"):gsub("\r","\n"):gsub("[ \t]+\n","\n"):gsub("[ \t]+$","")
  return body:gsub("^\n+",""):gsub("\n+$","")
end

local function OwnedBody(body)
  body=NormalizeBody(body)
  if not body then return false end
  local ownership=flask:GetMacroOwnership(MACRO)
  if ownership and (body==NormalizeBody(ownership.body) or body=="#showtooltip") then return true end
  local tooltip, use=body:match("^#showtooltip item:(%d+)\n/use item:(%d+)$")
  return tooltip~=nil and tooltip==use and byID[tonumber(use)]~=nil
end

local function MacroCounts()
  local account, character=Read(GetNumMacros)
  if type(account)~="number" or account<0 or account>ACCOUNT_MACROS or account~=math.floor(account)
    or type(character)~="number" or character<0 or character>CHARACTER_MACROS or character~=math.floor(character) then
    error("Macro Counts Are Unavailable.",0)
  end
  return account,character
end

local function MacroInfo(index)
  local ok, name, _, body=core.SafeCall(GetMacroInfo,index)
  if not ok or type(name)~="string" or type(body)~="string" then error("Macro Metadata Is Unavailable.",0) end
  return name,body
end

local function FindMacros()
  local account, character=MacroCounts()
  local matches={}
  local function Add(index)
    local name, body=MacroInfo(index)
    if name==MACRO then matches[#matches+1]={index=index,body=body} end
  end
  for index=1,account do Add(index) end
  for index=1,character do Add(ACCOUNT_MACROS+index) end
  return matches,account
end

local function ActionInfo(slot)
  local ok, kind, id=core.SafeCall(GetActionInfo,slot)
  if not ok then error("Action Bar Metadata Is Unavailable.",0) end
  return kind,id
end

local function RemoveDuplicates(matches)
  if #matches<2 then return true end
  local ok, cursor=core.SafeCall(GetCursorInfo)
  if not ok or cursor~=nil then return false end
  local keeper, duplicates, slots=matches[1].index,{},{}
  for index=2,#matches do duplicates[matches[index].index]=true end
  for slot=1,180 do
    local kind,id=ActionInfo(slot)
    if kind=="macro" and duplicates[id] then slots[#slots+1]=slot end
  end
  for _,slot in ipairs(slots) do
    local placed, reason=pcall(function()
      PickupMacro(keeper)
      local kind,id=Read(GetCursorInfo)
      if kind~="macro" or id~=keeper then error("Could Not Pick Up The Retained Flask Macro.",0) end
      PlaceAction(slot)
    end)
    ClearCursor()
    if not placed then error(reason,0) end
    local kind,id=ActionInfo(slot)
    if kind~="macro" or id~=keeper then error("Could Not Restore The Flask Macro's Action Slot.",0) end
  end
  for index=#matches,2,-1 do
    local beforeAccount,beforeCharacter=MacroCounts()
    DeleteMacro(matches[index].index)
    local afterAccount,afterCharacter=MacroCounts()
    if beforeAccount+beforeCharacter~=afterAccount+afterCharacter+1 then
      error("A Duplicate Flask Macro Could Not Be Deleted.",0)
    end
  end
  return true
end

local function SetStatus(state, message, selection)
  status={state=state,message=message,selection=selection or lastApplied}
  if (state=="error" or state=="conflict") and reportedIssue~=message then
    reportedIssue=message; core:Print(message,"Auto Flask")
  elseif state~="error" and state~="conflict" then reportedIssue=nil end
end

function flask:GetMacroStatus()
  if not self.enabled then return {state="disabled",message="Auto Flask Is Disabled.",selection=lastApplied} end
  return status or {state="waiting",message="Waiting For Player Login."}
end

function flask:GetMacroStatuses() return {[MACRO]=self:GetMacroStatus()} end
function flask:HasPendingMacroUpdate() return blockedOn ~= nil end

local function ReconcileSelection(selection)
  local matches,account=FindMacros()
  for _, match in ipairs(matches) do
    if not OwnedBody(match.body) then
      SetStatus("conflict","AutoFlask Already Exists And Is Not Owned By WhatevrOCD; It Was Left Unchanged.")
      return
    end
  end
  if #matches==0 or matches[1].index>ACCOUNT_MACROS then
    if account>=ACCOUNT_MACROS then SetStatus("error","AutoFlask Could Not Be Created Because The Account Macro List Is Full."); return end
    local index=Read(CreateMacro,MACRO,"INV_MISC_QUESTIONMARK",selection.body,false)
    if not Integer(index,ACCOUNT_MACROS) then error("AutoFlask Could Not Be Created.",0) end
    table.insert(matches,1,{index=index,body=selection.body})
  elseif NormalizeBody(matches[1].body)~=NormalizeBody(selection.body) then
    local index=Read(EditMacro,matches[1].index,MACRO,nil,selection.body)
    if index~=matches[1].index then error("AutoFlask Could Not Be Updated.",0) end
  end
  local name, body=MacroInfo(matches[1].index)
  if name~=MACRO or NormalizeBody(body)~=NormalizeBody(selection.body) then
    error("AutoFlask's Updated Contents Could Not Be Verified.",0)
  end
  db.ownedMacros[MACRO]={body=selection.body}
  lastApplied=selection
  if not RemoveDuplicates(matches) then
    blockedOn="cursor"; SetStatus("waiting","Duplicate Cleanup Deferred Until The Cursor Is Empty."); return
  end
  SetStatus(selection.state,selection.message,selection)
end

function flask:ReconcileMacros()
  if not self.enabled then return end
  local combat=Read(InCombatLockdown)
  if combat~=false then
    blockedOn="combat"; SetStatus("waiting","Update Deferred Until Combat Ends.")
  elseif core:IsInventoryBatchActive() then
    blockedOn="inventoryBatch"; inventoryPending=true; SetStatus("waiting","Waiting For Inventory Changes To Finish.")
  else
    blockedOn=nil
    local selection,state,reason=self:BuildSelection()
    if not selection then
      SetStatus(state,reason)
      if state=="waiting" then blockedOn="selection" end
      if blockedOn=="selection" and retries<3 then
        retries=retries+1
        local currentGeneration=generation
        core:Defer(OWNER..".retry",0.25*2^(retries-1),function()
          if flask.enabled and generation==currentGeneration then flask:ReconcileMacros() end
        end,OWNER)
      end
    else
      retries=0
      core:CancelDeferred(OWNER..".retry")
      local ok,message=core:RunProtected(OWNER..".macro","Auto Flask Macro",function() ReconcileSelection(selection) end)
      if not ok then SetStatus("error","AutoFlask Could Not Be Reconciled: "..tostring(message)) end
    end
  end
  self:RefreshSettings()
end

function flask:ScheduleMacroUpdate(delay)
  if not self.enabled then return end
  retries=0
  local currentGeneration=generation
  core:Defer(OWNER..".update",delay or 0,function()
    if flask.enabled and generation==currentGeneration then flask:ReconcileMacros() end
  end,OWNER)
end

function flask:ForceMacroRebuild() self:ScheduleMacroUpdate() end

function flask:HaveCatalogCountsChanged()
  local current,changed={},lastCounts==nil
  for _,item in ipairs(items) do
    local count=self:GetBagCount(item.id)
    current[item.id]=count or false
    if not lastCounts or current[item.id]~=lastCounts[item.id] then changed=true end
  end
  lastCounts=current
  return changed
end

local function ItemLabel(item, priority, includeCount)
  local _,link=Read(C_Item and C_Item.GetItemInfo or GetItemInfo,item.id)
  local icon=Read(C_Item and C_Item.GetItemIconByID,item.id) or 134400
  local rank=link and item.name:match("%(Rank (%d+)%)$")
  link=link or ("|cffffffff|Hitem:%d|h[%s]|h|r"):format(item.id,item.name)
  local label=(priority and (priority..". ") or "")..("|T%s:32:32:0:0|t %s"):format(tostring(icon),link)
  if rank then label=label.." (Rank "..rank..")" end
  if includeCount then
    local count=flask:GetBagCount(item.id)
    label=label..(" |cff888888(%s In Bags)|r"):format(count and tostring(count) or "?")
  end
  return label,link
end

local function StatusLines()
  local context=flask:GetActiveContext()
  local first="Active Spec: "..(context and context.specName or "Waiting For Specialization")
  if context then first=first.."    Priorities: "..(flask:UsesCustomPriorities(context.specID) and context.specName.." Override" or "Default") end
  local current=flask:GetMacroStatus()
  local color=(current.state=="ready" and "|cff80ff80") or ((current.state=="error" or current.state=="conflict") and "|cffff6060") or "|cffffcc00"
  local second=color..MACRO..": "..current.message.."|r"
  if current.selection and current.selection.itemID then
    local _,link=ItemLabel(byID[current.selection.itemID])
    second=second.."\nMacro Target: "..link.." ("..current.selection.count.." In Bags)"
  end
  local editing=flask:GetEditingSpecID()
  local third="Editing Default Priorities For All Specs."
  if editing~=0 then
    local name=tostring(editing)
    for _,option in ipairs(flask:GetSpecOptions()) do if option.value==editing then name=option.label end end
    third="Editing "..name..": "..(flask:UsesCustomPriorities(editing) and "Custom Priorities" or "Using Default (Select Default To Edit)")
  end
  return first,second,third
end

function flask:RefreshSettings()
  if not category then return end
  if itemRows then
    local slots={}
    for index,row in ipairs(category.rows) do if row.data.flaskItem then slots[#slots+1]=index end end
    local profile=self:GetProfile(self:GetEditingSpecID())
    if profile then for index,id in ipairs(profile.itemOrder) do category.rows[slots[index]]=itemRows[id] end end
  end
  local window=_G.WhatevrOCD_Settings
  if not window or not window:IsShown() then return end
  if navigationDirty then
    if Panel.GetDisplayPages then Panel:GetDisplayPages() end
    if Panel.RefreshNavigation then Panel:RefreshNavigation() end
    navigationDirty=false
  end
  if not statusFrame or not statusFrame:IsShown() then return end
  if statusFrame then
    local first,second,third=StatusLines()
    statusFrame.flaskStatus:SetText(first.."\n\n"..second.."\n\n"..third)
  end
  if Panel.GetDisplayPages then Panel:GetDisplayPages() end
  if Panel.Layout then Panel:Layout(); Panel:RefreshValues() end
end

function flask:RegisterSettings()
  if category then return true end
  if not core.SettingsHelpers:CanRegister("RegisterVerticalLayoutSubcategory","RegisterProxySetting","CreateCheckbox","CreateDropdown","CreateElementInitializer") then return false end
  local root=core.GetRootCategory and core:GetRootCategory()
  if not root then return false end
  category=Settings.RegisterVerticalLayoutSubcategory(root,"Auto Flask")
  local header=core.SettingsHelpers:AddHeader(category,"Macro Status")
  header.layoutFullWidth=true
  header.data.action={label="Rebuild Macro",callback=function() flask:ForceMacroRebuild() end}
  local summary=Settings.CreateElementInitializer(nil,{})
  function summary:GetExtent() return statusFrame and statusFrame.flaskStatus:GetStringHeight()+24 or 130 end
  function summary:InitFrame(frame)
    if not frame.flaskStatus then
      frame.flaskStatus=frame:CreateFontString(nil,"ARTWORK","GameFontHighlight")
      frame.flaskStatus:SetPoint("TOPLEFT",16,-12); frame.flaskStatus:SetPoint("RIGHT",-16,0)
      frame.flaskStatus:SetJustifyH("LEFT"); frame.flaskStatus:SetWordWrap(true)
      frame:EnableMouse(true); frame:SetHyperlinksEnabled(true)
      frame:SetScript("OnHyperlinkEnter",function(self,link) GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetHyperlink(link); GameTooltip:Show() end)
      frame:SetScript("OnHyperlinkLeave",GameTooltip_Hide)
      frame:SetScript("OnHyperlinkClick",function(_,link,text,button)
        if HandleModifiedItemClick and HandleModifiedItemClick(text or link) then return end
        if SetItemRef then SetItemRef(link,text,button) end
      end)
    end
    statusFrame=frame
    local first,second,third=StatusLines()
    local previousHeight=frame.flaskStatus:GetStringHeight()
    frame.flaskStatus:SetText(first.."\n\n"..second.."\n\n"..third)
    if frame.flaskStatus:GetStringHeight()~=previousHeight then Panel:Layout() end
  end
  Panel:GetLayout(category):AddInitializer(summary)
  header=core.SettingsHelpers:AddHeader(category,"Flask Priorities")
  header.layoutFullWidth=true
  header.layoutSingleColumn=true
  local setting=core.SettingsHelpers:RegisterProxy(category,"WHATEVROCD_AUTO_FLASK_EDITOR",Settings.VarType.Number,"Edit Priorities For",0,
    function() return flask:GetEditingSpecID() end,function(value) flask:SetEditingSpecID(value) end)
  local dropdown=Settings.CreateDropdown(category,setting,function() return flask:GetSpecOptions() end,
    "Choose Default or a spec to edit. The macro always uses your active spec's priorities.")
  dropdown:SetParentInitializer(nil,function() return flask.enabled end)
  local custom=core.SettingsHelpers:AddCheckbox(category,"WHATEVROCD_AUTO_FLASK_CUSTOM","Use Custom Priorities For This Spec",false,
    function() return flask:UsesCustomPriorities(flask:GetEditingSpecID()) end,
    function(value) flask:SetUseCustom(flask:GetEditingSpecID(),value) end,
    "Start with a copy of Default. Switching this off uses Default and retains your custom list.")
  custom:SetParentInitializer(nil,function() return flask.enabled and flask:GetEditingSpecID()~=0 end)
  local copy=core.SettingsHelpers:AddButtonRow(category,{leftText="Copy Default",leftCallback=function() flask:CopyDefault(flask:GetEditingSpecID()) end,
    hint="Replace this spec's custom priorities with Default."})
  copy:SetParentInitializer(nil,function() return flask.enabled and flask:UsesCustomPriorities(flask:GetEditingSpecID()) end)
  itemRows={}
  for _,item in ipairs(items) do
    local currentItem=item
    local row=core.SettingsHelpers:AddCheckbox(category,"WHATEVROCD_AUTO_FLASK_"..item.id,item.name,false,
      function() return flask:IsItemEnabled(flask:GetEditingSpecID(),currentItem.id) end,
      function(value) flask:SetItemEnabled(flask:GetEditingSpecID(),currentItem.id,value) end)
    row:SetParentInitializer(nil,function()
      local spec=flask:GetEditingSpecID()
      return flask.enabled and (spec==0 or flask:UsesCustomPriorities(spec))
    end)
    itemRows[item.id]=row
    local data=row:GetData()
    data.itemID=item.id; data.flaskItem=true
    data.getLabel=function() return ItemLabel(currentItem,flask:GetItemPriority(flask:GetEditingSpecID(),currentItem.id),true) end
    data.canMoveOrder=function(direction)
      local priority,count=flask:GetItemPriority(flask:GetEditingSpecID(),currentItem.id)
      return priority and priority+direction>=1 and priority+direction<=count
    end
    data.moveOrder=function(direction) flask:MoveItem(flask:GetEditingSpecID(),currentItem.id,direction) end
  end
  Settings.RegisterAddOnCategory(category)
  navigationDirty=true
  self:RefreshSettings()
  return true
end

local function ScheduleInventoryUpdate()
  if core:IsInventoryBatchActive() then inventoryPending=true; return end
  if flask:HaveCatalogCountsChanged() or blockedOn then flask:ScheduleMacroUpdate() end
end

local function HandleInventoryBatch(active)
  if not active and inventoryPending then
    inventoryPending=false
    if flask.enabled then ScheduleInventoryUpdate() end
  end
end

local function OnEvent(_,event,unit)
  core:RunProtected(OWNER..".event", "Auto Flask Event",function()
    if event=="PLAYER_SPECIALIZATION_CHANGED" and unit~="player" then return end
    if event=="BAG_UPDATE_DELAYED" then ScheduleInventoryUpdate()
    elseif event=="PLAYER_REGEN_ENABLED" or event=="CURSOR_CHANGED" then
      if blockedOn then flask:ScheduleMacroUpdate() end
    else
      flask:ScheduleMacroUpdate(event=="PLAYER_SPECIALIZATION_CHANGED" and 0.1 or 0)
    end
  end)
end

local module={id="autoflask",name="Auto Flask",description="Maintains a flask macro with default and per-spec priorities.",defaultEnabled=false}
function module:OnEnable()
  generation=generation+1
  flask.enabled=true
  flask:InitializeStore()
  core:TryOptionalRegistration(OWNER..".settings",function() return not flask.enabled or flask:RegisterSettings() end,20)
  if not eventFrame then eventFrame=CreateFrame("Frame") end
  for _,event in ipairs({"PLAYER_LOGIN","PLAYER_ENTERING_WORLD","PLAYER_SPECIALIZATION_CHANGED","PLAYER_REGEN_ENABLED",
    "CURSOR_CHANGED","UPDATE_MACROS","BAG_UPDATE_DELAYED","SPELLS_CHANGED"}) do eventFrame:RegisterEvent(event) end
  eventFrame:SetScript("OnEvent",OnEvent)
  if not listening then listening=core:RegisterInventoryBatchListener(OWNER,HandleInventoryBatch)==true end
  if Read(IsLoggedIn)==true then flask:ScheduleMacroUpdate() end
  flask:RefreshSettings()
end
function module:OnDisable()
  generation=generation+1
  flask.enabled=false; blockedOn=nil; inventoryPending=false; retries=0; lastCounts=nil
  core:CancelDeferredOwner(OWNER)
  if eventFrame then eventFrame:UnregisterAllEvents(); eventFrame:SetScript("OnEvent",nil) end
  if listening then core:UnregisterInventoryBatchListener(OWNER,HandleInventoryBatch); listening=false end
  flask:RefreshSettings()
end
core:RegisterModule(module.id,module)
