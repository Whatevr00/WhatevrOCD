local _, core = ...
local potion = core.AutoPotion
if not potion then return end

local eventFrame = CreateFrame("Frame")
local runtimeEnabled = false
local inventoryUpdatePending = false
local inventoryListenerRegistered = false

local function scheduleInventoryUpdate()
  if core.IsInventoryBatchActive and core:IsInventoryBatchActive() then
    inventoryUpdatePending = true
    return
  end
  if potion:HaveCatalogCountsChanged() then potion:ScheduleMacroUpdate() end
end

local function HandleInventoryBatch(active)
  if not active and inventoryUpdatePending then
    inventoryUpdatePending = false
    if runtimeEnabled then scheduleInventoryUpdate() end
  end
end

local function onEventUnsafe(_, event)
  if event == "PLAYER_LOGIN" then
    potion:HaveCatalogCountsChanged()
    potion:ScheduleMacroUpdate()
  elseif event == "BAG_UPDATE_DELAYED" then
    scheduleInventoryUpdate()
  elseif event == "PLAYER_REGEN_ENABLED" then
    if potion:HasPendingMacroUpdate() then potion:ScheduleMacroUpdate() end
  elseif event == "UPDATE_MACROS" then
    potion:InvalidateMacroIndexes()
    potion:ScheduleMacroUpdate()
  end
end

local function onEvent(frame, event)
  core:RunProtected("autoPotion.event." .. tostring(event), "Auto Potion event '" .. tostring(event) .. "'", function()
    onEventUnsafe(frame, event)
  end)
end

local function enableRuntime()
  if runtimeEnabled then return end
  runtimeEnabled = true
  potion.enabled = true
  eventFrame:RegisterEvent("PLAYER_LOGIN")
  eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
  eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  eventFrame:RegisterEvent("UPDATE_MACROS")
  eventFrame:SetScript("OnEvent", onEvent)
end

local function disableRuntime()
  if not runtimeEnabled then return end
  runtimeEnabled = false
  inventoryUpdatePending = false
  potion.enabled = false
  potion:StopMacroUpdates()
  eventFrame:UnregisterAllEvents()
  eventFrame:SetScript("OnEvent", nil)
end

local module = {
  id = "autopotion",
  name = "Auto Potion",
  description = "Creates and maintains priority-based potion macros.",
  defaultEnabled = true,
}

function module:OnEnable()
  potion:InitializeStore()
  core:TryOptionalRegistration("settings.autoPotion", function() return potion:RegisterSettings() end, 20)
  if not inventoryListenerRegistered then
    inventoryListenerRegistered = core:RegisterInventoryBatchListener("autoPotion", HandleInventoryBatch) == true
  end
  enableRuntime()
  if IsLoggedIn and IsLoggedIn() then
    potion:HaveCatalogCountsChanged()
    potion:ScheduleMacroUpdate()
  end
end

function module:OnDisable()
  disableRuntime()
  if inventoryListenerRegistered then
    inventoryListenerRegistered = not core:UnregisterInventoryBatchListener("autoPotion", HandleInventoryBatch)
  end
end

core:RegisterModule(module.id, module)
