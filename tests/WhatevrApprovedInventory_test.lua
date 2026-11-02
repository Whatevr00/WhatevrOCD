local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value,message) if not value then error(message,2) end end
local H=assert(loadfile("tests/helpers/InventoryHarness.lua"))()
local core=H.core
core.Restocking:AddRule(700,25,"warband")
core.AutoBankDeposit:AddItem(200,"personal")
local description=core.ItemOwnership:GetExplanation(700)
Check(description.tab=="restocking" and description.text:find("25",1,true),"ownership explanations must identify the winning rule and target")
core.InventoryManager:SetEnabled(false)
Check(core.ItemOwnership:GetExplanation(700).text:find("paused",1,true),"paused automation must retain and explain persisted ownership")
C_Container.GetContainerItemInfo=function() error("explanations must not scan bags") end
C_Container.GetContainerNumSlots=function() error("explanations must not scan bags") end
Check(core.ItemOwnership:GetExplanation(200).owner=="bank","ownership explanation must use saved lookups without inventory reads")
print("Whatevr approved inventory tests passed")
