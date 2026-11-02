-- Load the inventory fixture through real bundles, once per addon namespace.
local Source=dofile("tests/helpers/AddonSource.lua")
local NativeLoadFile=loadfile
local LoadSection=Source.LoadFile
local loaded=setmetatable({}, {__mode="k"})
Source.LoadFile=function(path)
  local feature=Source.Features[path]
  if not feature then return LoadSection(path) end
  return function(name,core)
    loaded[core]=loaded[core] or {}
    if loaded[core][feature.bundle] then return end
    loaded[core][feature.bundle]=true
    return assert(NativeLoadFile(feature.bundle))(name,core)
  end
end
local H=dofile("tests/helpers/InventoryHarness.lua")
local core=H.core
assert(core.AutoBankDeposit and core.Restocking and core.AutoJunkLoot and core.MerchantRepair)
assert(core.Gold and core.AuctionMail and core.InventoryManager and core.ItemOwnership and core.BankCoordinator)
assert(type(core.AutoJunkLoot.RegisterSettings)=="function" and type(core.AutoBankDeposit.RegisterSettings)=="function",
  "bundled settings must register before their feature is enabled")
assert(type(core.Restocking.EnableIntegration)=="function" and type(core.AutoJunkLoot.RegisterBaganatorPlugin)=="function")
assert(loaded[core]["WhatevrBank.lua"] and loaded[core]["WhatevrInventory.lua"]
  and loaded[core]["WhatevrAutoBankDeposit.lua"] and loaded[core]["WhatevrRestocking.lua"]
  and loaded[core]["WhatevrAutoJunkLoot.lua"],"inventory dependencies must initialize from actual shipped bundles")
H:OpenBank(true);H:OpenBank(false)
assert(H.mutations==0,"bundled idle startup and bank visibility must not mutate inventory")
core.modules.inventoryAutomation:OnDisable()
assert(not core.InventoryManager:IsEnabled(),"bundled inventory lifecycle must disable cleanly")
print("Full inventory feature-bundle startup tests passed")
