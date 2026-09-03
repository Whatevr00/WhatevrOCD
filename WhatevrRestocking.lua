local _, core = ...
local restocking = core.Restocking
if not restocking then return end

function restocking:EnableIntegration()
  restocking:InitializeStore()
  restocking:SetRuntimeEnabled(true)
  if restocking.SetManagerEventsEnabled then restocking:SetManagerEventsEnabled(true) end
end

function restocking:DisableIntegration()
  restocking:SetRuntimeEnabled(false)
  if restocking.SetManagerEventsEnabled then restocking:SetManagerEventsEnabled(false) end
end
