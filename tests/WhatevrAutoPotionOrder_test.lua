local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function NewCore()
  local core={}
  function core:RegisterDatabaseRootKey() end
  function core:PruneDatabaseTable(value,allowed) for key in pairs(value) do if not allowed[key] then value[key]=nil end end end
  function core:Print(message) error(message) end
  function core:RunProtected(_,_,callback) return pcall(callback) end
  assert(loadfile("WhatevrAutoPotion_data.lua"))("WhatevrOCD",core)
  assert(loadfile("WhatevrAutoPotion_store.lua"))("WhatevrOCD",core)
  core.AutoPotion:InitializeStore()
  return core
end
WhatevrOCDDB={potionMacros={disabledItems={[245898]=true},itemOrder={
  AutoBpot={241289,241289,999999,5512,245903},Unknown={1},AutoHpot="invalid",
}}}
local core=NewCore()
local potion=core.AutoPotion
local store=WhatevrOCDDB.potionMacros
assert(potion.Catalog[2].items[1].id==241289 and potion.Catalog[2].items[2].id==245903,
  "saved priorities must be restored before missing catalog entries are appended")
assert(#store.itemOrder.AutoBpot==8 and not store.itemOrder.Unknown and not store.itemOrder.AutoHpot,
  "invalid IDs, duplicates, other macro items and malformed orders must be sanitized")
assert(not potion:IsItemEnabled(245898) and potion:IsItemEnabled(241289),"order migration must preserve item enable states")
assert(not potion:MoveItem("AutoBpot",241289,-1) and not potion:MoveItem("AutoBpot",5512,1),"boundary and cross-list moves must be rejected")
assert(not potion:MoveItem("AutoBpot",241289,2),"only adjacent moves must be accepted")
assert(potion:MoveItem("AutoBpot",245903,-1),"second item must move to first position")
assert(store.itemOrder.AutoBpot[1]==245903 and potion.Catalog[1].items[1].id==5512,
  "battle order must persist independently of health order")
core=NewCore();potion=core.AutoPotion
assert(potion.Catalog[2].items[1].id==245903 and not potion:IsItemEnabled(245898),"order and enable state must survive reload")
potion:SetItemEnabled(241289,false);assert(not potion:IsItemEnabled(241289))
potion:SetItemEnabled(241289,true);assert(potion:IsItemEnabled(241289),"reenabling must clear the saved disabled flag")

wipe=function(value) for key in pairs(value) do value[key]=nil end end
local combat=false
InCombatLockdown=function() return combat end
GetMacroIndexByName=function() return 0 end
GetMacroInfo=function() return nil end
GetNumMacros=function() return 0 end
local bodies,counts={},{}
CreateMacro=function(name,_,body) bodies[name]=body;return 1 end
C_Item={GetItemCount=function(id) return counts[id] or 0 end}
potion.enabled=true
assert(loadfile("WhatevrAutoPotion_macros.lua"))("WhatevrOCD",core)
counts={[245903]=1,[241289]=1}
potion:ReconcileMacros()
assert(bodies.AutoBpot=="#showtooltip item:245903\n/use item:245903","macro must follow saved battle priority")
potion:MoveItem("AutoBpot",241289,-1)
combat=true;potion:ReconcileMacros()
assert(bodies.AutoBpot:find("245903",1,true) and potion:HasPendingMacroUpdate(),"combat must defer macro edits")
combat=false;potion:ReconcileMacros()
assert(bodies.AutoBpot=="#showtooltip item:241289\n/use item:241289","macro must adopt reordered priority after combat")
counts={[5512]=1,[271884]=1}
potion:MoveItem("AutoHpot",271884,-1)
potion:ReconcileMacros()
assert(bodies.AutoHpot=="#showtooltip\n/castsequence reset=combat item:271884, item:5512",
  "health sequence groups must follow the user's list order while retaining one item per group")
potion:MoveItem("AutoHpot",5512,-1)
potion:SetItemEnabled(5512,false)
potion:ReconcileMacros()
assert(bodies.AutoHpot=="#showtooltip item:271884\n/use item:271884",
  "a disabled high-priority item must not determine the sequence group order")
print("Auto Potion order persistence and macro priority tests passed")
