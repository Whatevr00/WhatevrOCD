local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local core={}
assert(loadfile("WhatevrAutoPotion_data.lua"))("WhatevrOCD",core)
local potion=core.AutoPotion
assert(potion:ValidateCatalog())
assert(not potion.CatalogItemIDs[224464] and potion.CatalogItemIDs[5512],
  "Demonic Healthstone must be removed while regular Healthstone remains")
local expected={
  {245902,"Fleeting Potion of Recklessness (Rank 2)"},
  {245903,"Fleeting Potion of Recklessness (Rank 1)"},
  {241288,"Potion of Recklessness (Rank 2)"},
  {241289,"Potion of Recklessness (Rank 1)"},
}
local battle=potion.Catalog[2]
assert(#battle.items==8,"battle list must contain both ranks of both regular and fleeting potion families")
for index,entry in ipairs(expected) do
  local item=battle.items[index+4]
  assert(item.id==entry[1] and item.name==entry[2],"Recklessness IDs, ranks and order must match verified item data")
  assert(potion.CatalogItemIDs[item.id],"new potion must participate in inventory tracking")
end
local owned,disabled,bodies={},{},{}
wipe=function(value) for key in pairs(value) do value[key]=nil end end
InCombatLockdown=function() return false end
GetMacroIndexByName=function() return 0 end
GetNumMacros=function() return 0 end
GetMacroInfo=function() return nil end
CreateMacro=function(name,_,body) bodies[name]=body;return 1 end
C_Item={GetItemCount=function(id) return owned[id] or 0 end}
potion.enabled=true
function potion:IsItemEnabled(id) return not disabled[id] end
function potion:SetOwnedMacroBody() end
function core:RunProtected(_,_,callback) return pcall(callback) end
function core:Print(message) error(message) end
assert(loadfile("WhatevrAutoPotion_macros.lua"))("WhatevrOCD",core)
local function CheckSelection(id)
  potion:InvalidateMacroIndexes();potion:ReconcileMacros()
  assert(bodies.AutoBpot==("#showtooltip item:%d\n/use item:%d"):format(id,id),"macro must use the enabled owned potion")
  assert(potion:GetMacroStatuses().AutoBpot.state=="ready","new potion macro must reconcile successfully")
end
for _,entry in ipairs(expected) do owned={[entry[1]]=1};CheckSelection(entry[1]) end
owned={[245902]=1,[245903]=1,[241288]=1,[241289]=1}
CheckSelection(245902)
disabled[245902]=true;CheckSelection(245903)
disabled[245903]=true;CheckSelection(241288)
disabled[241288]=true;CheckSelection(241289)
owned[241308]=1;CheckSelection(241308)
print("Auto Potion Recklessness catalog and macro tests passed")
