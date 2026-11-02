local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value,message) if not value then error(message,2) end end
local H=assert(loadfile("tests/helpers/InventoryHarness.lua"))()
local core=H.core
core.CharacterSheet={Model={},UI={},db={equipmentWarnings=true}}
H:Load("WhatevrEquipmentWarnings.lua")
local model=core.CharacterSheet.Model
local reads,requests=0,0
local quality,equip,expansion,loaded=3,"INVTYPE_CHEST",11,true
C_Item.GetItemInfo=function()
  reads=reads+1
  if not loaded then return nil end
  return "Armor",nil,quality,nil,nil,nil,nil,nil,equip,nil,nil,nil,nil,nil,expansion
end
C_Item.RequestLoadItemDataByID=function() requests=requests+1 end
C_Item.GetItemStats=function() return {EMPTY_SOCKET_PRISMATIC=2} end
C_Item.GetItemGemID=function(_,index) return index==1 and 123 or nil end
local snapshot={itemLink="item:100:0:123:0:0:0",itemID=100}
local warnings=model:GetEquipmentWarnings(snapshot,5)
Check(#warnings==2 and warnings[1]=="Missing permanent enchant" and warnings[2]=="1 empty socket","eligible equipment must show both missing improvements")
Check(model:GetEquipmentWarnings(snapshot,5)==warnings and reads==1,"repeated slot refreshes must reuse cached checks")
local function Fresh(link) return {itemLink=link or "item:100:0:0:0:0:0",itemID=100} end
equip="INVTYPE_SHIELD"
warnings=model:GetEquipmentWarnings(Fresh(),17)
Check(#warnings==1 and warnings[1]=="1 empty socket","shields must not be marked as missing a weapon enchant")
equip="INVTYPE_WEAPONOFFHAND"
Check(#model:GetEquipmentWarnings(Fresh(),17)==2,"offhand weapons must retain enchant checks")
Check(#model:GetEquipmentWarnings(Fresh("item:100:123:0:0:0:0"),16)==1,"existing permanent enchants must be recognized")
quality=1
Check(#model:GetEquipmentWarnings(Fresh(),5)==0,"low quality equipment must be ignored")
quality=3; expansion=10
Check(#model:GetEquipmentWarnings(Fresh(),5)==0,"old expansion equipment must be ignored")
expansion=11
UnitLevel=function() return 89 end
Check(model:GetEquipmentWarnings(Fresh(),5)==nil,"leveling equipment must not receive max-level warnings")
UnitLevel=function() return 90 end
loaded=false; snapshot=Fresh()
Check(model:GetEquipmentWarnings(snapshot,5)==nil and snapshot.equipmentPending and requests==1,"pending item data must request a later refresh")
model:GetEquipmentWarnings(snapshot,5)
Check(requests==1,"pending metadata must not repeatedly request the same item")
loaded=true
Check(#model:GetEquipmentWarnings(snapshot,5)==2,"pending equipment data must be retryable")
C_Item.GetItemStats=function() return nil end
snapshot=Fresh(); Check(model:GetEquipmentWarnings(snapshot,5)==nil and snapshot.equipmentPending,"unready socket data must not cache an incomplete result")
core.CharacterSheet.db.equipmentWarnings=false
Check(model:GetEquipmentWarnings(Fresh(),5)==nil,"disabled warnings must perform no checks")
Check(H.mutations==0,"equipment inspection must be read-only")
print("Whatevr equipment warning tests passed")
