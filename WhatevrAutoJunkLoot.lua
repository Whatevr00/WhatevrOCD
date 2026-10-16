local _, core = ...
local junk = core.AutoJunkLoot
if not junk or not junk.Rules or not junk.Seller then return end

local eventFrame = CreateFrame("Frame")
local runtimeEnabled = false

local function onEventUnsafe(self, event, ...)
  if event == "ADDON_LOADED" then
    local loadedAddon = ...
    if loadedAddon == "Baganator" and junk:RegisterBaganatorPlugin() then
      self:UnregisterEvent("ADDON_LOADED")
      junk:RequestBaganatorRefresh()
    end
    return
  end

  if event == "MERCHANT_SHOW" then
    if core.MerchantRepair then core.MerchantRepair:StartVisit() end
    junk:UpdateMerchantButton()
    if not InCombatLockdown() then junk.Seller:ScheduleStart() end
  elseif event == "MERCHANT_CLOSED" or event == "PLAYER_REGEN_DISABLED" then
    if core.MerchantRepair then core.MerchantRepair:EndVisit() end
    junk.Seller:Cancel()
  elseif event == "BAG_UPDATE_DELAYED" or event == "ITEM_UNLOCKED" then
    junk.Seller:CheckPending()
    if event == "BAG_UPDATE_DELAYED" and not junk.Seller:IsActive() then
      junk.Rules:InvalidateEquipmentSets()
    end
  elseif event == "EQUIPMENT_SETS_CHANGED" then
    junk.Rules:InvalidateEquipmentSets()
    junk:RequestBaganatorRefresh()
  elseif event == "BAG_SLOT_FLAGS_UPDATED" then
    junk:RequestBaganatorRefresh()
  elseif event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
    local itemID, succeeded = ...
    if succeeded == false then return end
    local relevant = junk.Rules:InvalidatePendingItemData(itemID)
    relevant = junk.Seller:OnItemData(itemID) or relevant
    if relevant then junk:RequestBaganatorRefresh() end
  end
end

local function onEvent(frame,event,...)
  local arguments={ n=select("#",...), ... }
  core:RunProtected("autoJunk.event." .. tostring(event),"Auto Junk event '" .. tostring(event) .. "'",function()
    onEventUnsafe(frame,event,(unpack or table.unpack)(arguments,1,arguments.n))
  end)
end

local function enableRuntime()
  if runtimeEnabled then return end
  runtimeEnabled = true
  junk.enabled = true
  eventFrame:RegisterEvent("MERCHANT_SHOW")
  eventFrame:RegisterEvent("MERCHANT_CLOSED")
  eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
  eventFrame:RegisterEvent("ITEM_UNLOCKED")
  eventFrame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
  eventFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  eventFrame:RegisterEvent("EQUIPMENT_SETS_CHANGED")
  eventFrame:RegisterEvent("BAG_SLOT_FLAGS_UPDATED")
  eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
  if not junk:RegisterBaganatorPlugin() then eventFrame:RegisterEvent("ADDON_LOADED") end
  eventFrame:SetScript("OnEvent", onEvent)
end

local function disableRuntime()
  if not runtimeEnabled then return end
  runtimeEnabled = false
  junk.enabled = false
  if core.MerchantRepair then core.MerchantRepair:EndVisit() end
  junk.Seller:Cancel()
  eventFrame:UnregisterAllEvents()
  eventFrame:SetScript("OnEvent", nil)
  junk:RequestBaganatorRefresh()
end

function junk:EnableIntegration()
  junk:InitializeStore()
  enableRuntime()
end

function junk:DisableIntegration()
  disableRuntime()
  junk:UpdateMerchantButton()
end
