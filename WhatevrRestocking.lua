local _, core = ...
local restocking = core.Restocking
if not restocking then return end

local slashRegistered = false
local integrationEnabled = false
local slashHandler = function()
  local bankDeposit = core.AutoBankDeposit
  if bankDeposit and bankDeposit.ShowManager then bankDeposit:ShowManager("restocking") end
end

function restocking:EnableIntegration()
  integrationEnabled = true
  restocking:InitializeStore()
  restocking:SetRuntimeEnabled(true)
  if restocking.SetUIEnabled then restocking:SetUIEnabled(true) end
  if not slashRegistered and type(core.RegisterSlashSubcommand) == "function" then
    core:RegisterSlashSubcommand("restock", slashHandler)
    slashRegistered = true
  end
end

function restocking:DisableIntegration()
  integrationEnabled = false
  restocking:SetRuntimeEnabled(false)
  if restocking.SetUIEnabled then restocking:SetUIEnabled(false) end
  if slashRegistered and core.slashSubcommands and core.slashSubcommands.restock == slashHandler then
    core.slashSubcommands.restock = nil slashRegistered = false
  end
end

function restocking:IsIntegrationEnabled()
  return integrationEnabled
end

local module = {
  id = "restocking",
  name = "Restocking",
  description = "Maintains character-specific carried-item targets using personal or Warband storage.",
  defaultEnabled = true,
}

function module:OnEnable()
  restocking:EnableIntegration()
end

function module:OnDisable()
  restocking:DisableIntegration()
end

core:RegisterModule(module.id, module)
