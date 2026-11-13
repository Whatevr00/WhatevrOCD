local New=dofile("tests/helpers/AutoFlaskHarness.lua")
local function Check(value,message) assert(value,message) end
local function Body(id) return ("#showtooltip item:%d\n/use item:%d"):format(id,id) end
local A,B,C=241324,241322,241326
local H=New()
local flask=H.flask
Check(H.core.databaseRootKeys.account.flaskMacros and not H.core:IsModuleEnabled("autoflask"),"the disabled module must claim its account database root before pruning")
Check(#flask.Catalog[1].items==16,"both ranks of regular and Fleeting Midnight flasks must be available")
local expected={[245931]=2,[245930]=1,[245933]=2,[245932]=1,[245929]=2,[245928]=1,[245926]=2,[245927]=1,
  [241324]=2,[241325]=1,[241322]=2,[241323]=1,[241326]=2,[241327]=1,[241320]=2,[241321]=1}
for _,item in ipairs(flask.Catalog[1].items) do
  Check(item.name:find("Rank "..expected[item.id],1,true),"catalog ranks must match live item data")
  Check(not flask:IsItemEnabled(0,item.id),"initial setup must explicitly choose allowed flasks")
end
Check(flask:GetEditingSpecID()==250 and #flask:GetSpecOptions()==4,"the editor must start at the active spec and offer Default plus this class's specs")
Check(not flask:SetItemEnabled(250,A,true),"an inherited spec list must be read-only")
flask:SetItemEnabled(0,A,true); flask:SetItemEnabled(0,B,true)
H.counts[A]=8; H.counts[B]=3; H:Enable()
Check(H:Body()==Body(A) and H.creates==1,"Default must choose the first allowed carried flask and create one account macro")
flask:SetUseCustom(250,true); flask:SetItemEnabled(250,A,false); H:Flush()
Check(H:Body()==Body(B) and flask:IsItemEnabled(0,A),"custom enabled items must be independent from Default")
local original=flask.Catalog[1].items[1].id
flask:SetUseCustom(251,true)
while flask:GetItemPriority(251,B)>1 do Check(flask:MoveItem(251,B,-1)) end
flask:SetItemEnabled(251,A,false); flask:SetItemEnabled(251,C,true)
Check(flask.Catalog[1].items[1].id==original and flask:GetItemPriority(0,B)>1,"ordering one spec must not mutate the catalog or Default")
flask:SetEditingSpecID(251); H:Flush()
Check(H:Body()==Body(B) and H.creates==1,"editing an inactive spec must not change the active macro or create another one")
H.counts[B]=0; H.counts[A]=20; H:Emit("BAG_UPDATE_DELAYED"); H:Flush()
Check(H:Body()==Body(B) and flask:GetMacroStatus().state=="missing","a custom list with no stock must retain its own fallback instead of using Default")
H.counts[B]=3
flask:SetUseCustom(250,false); H:Flush()
Check(H:Body()==Body(A),"disabling custom priorities must resume live Default inheritance")
flask:SetUseCustom(250,true); H:Flush()
Check(H:Body()==Body(B),"reenabling a custom list must restore its saved choices")
flask:CopyDefault(250); H:Flush()
Check(H:Body()==Body(A) and flask:IsItemEnabled(250,A),"Copy Default must explicitly replace only the chosen spec's list")
flask:SetItemEnabled(0,A,false); H:Flush()
Check(H:Body()==Body(A),"subsequent Default edits must not alter an independent custom copy")
H.combat=true; H.specID=251; H.counts[C]=4
flask:SetItemEnabled(251,B,false); H:Emit("PLAYER_SPECIALIZATION_CHANGED","player"); H:Flush()
Check(H:Body()==Body(A) and flask:HasPendingMacroUpdate(),"combat must preserve the macro and defer changes")
H.specID=252; H:Emit("PLAYER_SPECIALIZATION_CHANGED","player"); H.combat=false; H:Emit("PLAYER_REGEN_ENABLED"); H:Flush()
Check(H:Body()==Body(B),"deferred work must resolve the newest active spec rather than a captured earlier spec")
local edits=H.edits
H:Emit("PLAYER_SPECIALIZATION_CHANGED","party1"); H:Flush()
Check(H.edits==edits,"other units' specialization changes must be ignored")
H.initialized=false; H.counts[B]=0; H:Emit("BAG_UPDATE_DELAYED"); H:Flush()
Check(H:Body()==Body(B) and flask:GetMacroStatus().state=="waiting" and #H.timers==0,"unready specialization data must preserve the macro and use bounded retries")
H.initialized=true; H.specID=nil; H:Emit("SPELLS_CHANGED"); H:Flush()
Check(H:Body()==Body(B) and flask:GetMacroStatus().state=="waiting","a transient missing spec after a known spec must not select Default")
H.specID=250; H.unreadable=A; H:Emit("PLAYER_SPECIALIZATION_CHANGED","player"); H:Flush()
Check(H:Body()==Body(B) and flask:GetMacroStatus().state=="waiting","an unreadable high-priority count must preserve the macro rather than guessing a fallback")
H.unreadable=nil; H:Emit("BAG_UPDATE_DELAYED"); H:Flush()
Check(H:Body()==Body(A),"a later readable bag event must recover the correct selection")
local previous=H:Body()
H.core:BeginInventoryBatch("test"); H.counts[A]=0; H.counts[B]=2; H:Emit("BAG_UPDATE_DELAYED"); H:Flush()
Check(H:Body()==previous,"inventory batches must defer flask decisions")
H.core:EndInventoryBatch("test"); H:Flush()
Check(H:Body()==Body(B),"ending an inventory batch must reconcile its final bag state")
for _,item in ipairs(flask.Catalog[1].items) do flask:SetItemEnabled(250,item.id,false) end
H:Flush(); Check(H:Body()=="#showtooltip" and flask:GetMacroStatus().state=="empty","all-disabled custom lists must generate an inert macro")
flask:SetItemEnabled(250,A,true)
local creates,edits=H.creates,H.edits
H.core:SetModuleEnabled("autoflask",false); H:Flush()
Check(H.creates==creates and H.edits==edits and not flask:HasPendingMacroUpdate(),"disabling must cancel queued updates")
Check(not H.core.inventoryBatchListeners.autoFlask,"disabling must unregister the inventory listener")
H:Emit("BAG_UPDATE_DELAYED"); H:Flush()
Check(H.edits==edits and flask:GetMacroStatus().state=="disabled","disabled modules must remain idle")
H:Enable(); Check(H:Body()==Body(A) and H.creates==1,"reenabling must retain settings and reuse the macro")
Check(not flask:MoveItem(250,A,2) and not flask:SetUseCustom(0,true) and not flask:SetEditingSpecID(9999),"invalid moves and unknown editor specs must be rejected")

-- Schema normalization, dynamic keys, future additions, and same-spec alts.
local saved={flaskMacros={defaultProfile={itemOrder={B,B,999,A},disabledItems={[A]=true,[B]=false,[999]=true},obsolete=true},
  specProfiles={[250]={useCustom=true,itemOrder={A,B},disabledItems={[B]=true},obsolete=true},bad={},[251]=false},
  ownedMacros={Unknown={body="/say old"},AutoFlask={body=Body(A),obsolete=true}},obsolete=true}}
H=New(saved); flask=H.flask
Check(flask:InitializeStore())
local store=WhatevrOCDDB.flaskMacros
Check(store.version==1 and store.defaultProfile.itemOrder[1]==B and #store.defaultProfile.itemOrder==16,"saved ordering must be deduplicated and expanded with current catalog IDs")
Check(not store.obsolete and not store.defaultProfile.obsolete and not store.specProfiles.bad and not store.specProfiles[251],"malformed and obsolete fields must be removed without pruning numeric spec keys")
Check(flask:IsItemEnabled(0,B) and not flask:IsItemEnabled(0,A) and not flask:IsItemEnabled(0,C),"existing enable flags must survive while newly appended items start disabled")
Check(store.specProfiles[250].useCustom and not store.specProfiles[250].obsolete and not store.ownedMacros.Unknown and not store.ownedMacros.AutoFlask.obsolete,"nested preferences and ownership records must be normalized")
H=New(saved); flask=H.flask; H.counts[A]=2; H:Enable()
Check(H:Body()==Body(A),"another character of the same spec must reuse the shared spec list")
local unsupported={version=99,specProfiles={future="keep"},extra="preserve"}
WhatevrOCDDB.flaskMacros=unsupported; H:Emit("UPDATE_MACROS"); H:Flush()
Check(flask:GetMacroStatus().state=="error" and WhatevrOCDDB.flaskMacros.extra=="preserve","unsupported future storage must remain untouched and stop macro writes")

-- Account ownership, conflicts, duplicate references, API failures, and cursor safety.
local function Ready()
  local h=New(); h.flask:SetItemEnabled(0,A,true); h.counts[A]=3; return h
end
H=Ready(); H.account={{name="AutoFlask",body="/say My Personal Macro"}}; H:Enable()
Check(H.account[1].body=="/say My Personal Macro" and H.creates==0 and H.edits==0 and H.flask:GetMacroStatus().state=="conflict","unrelated same-name macros must remain untouched")
H=Ready(); H.account={{name="AutoFlask",body="#showtooltip"}}; H:Enable()
Check(H.flask:GetMacroStatus().state=="conflict","an unowned blank macro must not be silently adopted")
H=Ready(); for index=1,120 do H.account[index]={name="Custom"..index,body="/say Keep"} end; H:Enable()
Check(H.creates==0 and H.flask:GetMacroStatus().state=="error","a full account macro list must produce an explicit error")
H=Ready(); H.account={{name="AutoFlask",body=Body(B)},{name="AutoFlask",body=Body(C)}}
H.character={{name="AutoFlask",body=Body(B)}}
local retained=H.account[1]
H.actions[12]={kind="macro",macro=H.account[2]}; H.actions[180]={kind="macro",macro=H.character[1]}
H.cursor={kind="item",id=987}; H:Enable()
Check(H.cursor.id==987 and H.deletes==0 and H.flask:HasPendingMacroUpdate(),"occupied cursors must postpone duplicate cleanup without being cleared")
H.cursor=nil; H:Emit("CURSOR_CHANGED"); H:Flush()
Check(#H.account==1 and #H.character==0 and H.actions[12].macro==retained and H.actions[180].macro==retained and H.deletes==2,"duplicate cleanup must preserve all normal and hidden action-bar references")
H:Emit("UPDATE_MACROS"); H:Flush()
Check(H.creates==0 and H.deletes==2,"repeated reconciliation must leave a single existing macro")
H=Ready(); H.character={{name="AutoFlask",body=Body(B)}}; H.actions[1]={kind="macro",macro=H.character[1]}; H:Enable()
Check(H.creates==1 and #H.character==0 and H.actions[1].macro==H.account[1],"a recognized character-only copy must migrate to one account macro without losing its slot")
for _,failure in ipairs({"failPickup","failPlace","failDelete"}) do
  H=Ready(); H.account={{name="AutoFlask",body=Body(B)},{name="AutoFlask",body=Body(C)}}
  H.actions[180]={kind="macro",macro=H.account[2]}; H[failure]=true; H:Enable()
  Check(#H.account==2 and H.actions[180] and not H.cursor and H.flask:GetMacroStatus().state=="error","failed duplicate operations must preserve macros and occupied action slots")
  H[failure]=false; H.flask:ForceMacroRebuild(); H:Flush()
  Check(#H.account==1 and H.actions[180].macro==H.account[1],"duplicate cleanup must recover after an API failure")
end
for _,failure in ipairs({"failEdit","silentEdit","badMetadata","badMacroCounts"}) do
  H=Ready(); H.account={{name="AutoFlask",body=Body(B)}}
  H[failure]=failure=="badMetadata" and 1 or true; H:Enable()
  Check(H:Body()==Body(B) and H.flask:GetMacroStatus().state=="error","unavailable or failed macro writes must never report success")
end
H=New(); H.specID=nil; H.flask:SetItemEnabled(0,A,true); H.counts[A]=1; H:Enable()
Check(H:Body()==Body(A),"confirmed unspecced characters must be able to use Default")
print("Auto Flask profiles, selection, storage, lifecycle, and macro ownership tests passed")
