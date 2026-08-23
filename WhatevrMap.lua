local _, core = ...
local domains = assert(core.FeatureDomains, "WhatevrFeatureDomains.lua must load first")

local DEFAULTS = {
  waypointCommands = false,
  worldQuestRewardIcons = false,
  enhancedBattlefieldMap = false,
  battlefieldMapScale = 1.5,
}

domains:RegisterDomain("map", "mapTools", DEFAULTS, {
  waypointCommands = "waypointCommands",
  worldQuestRewardIcons = "worldQuestRewardIcons",
  enhancedBattlefieldMap = "enhancedBattlefieldMap",
  battlefieldMapScale = "battlefieldMapScale",
})

local eventFrame = CreateFrame("Frame")
local worldQuestHooked = false
local battlefieldEnhanced = false
local battlefieldState
local pendingApply = false
local slashRegistered = false
local coreCommandsRegistered = false
local mapNameCache

local function Enabled(key)
  return domains:IsEnabled("map", key)
end

local function BuildMapNameCache()
  if mapNameCache then return mapNameCache end
  mapNameCache = {}
  for mapID = 1, 3000 do
    local info = C_Map.GetMapInfo(mapID)
    if info and type(info.name) == "string" then
      local name = info.name:lower()
      if not mapNameCache[name] then mapNameCache[name] = mapID end
    end
  end
  return mapNameCache
end

local function CurrentMapID()
  return C_Map.GetBestMapForUnit("player") or (_G.WorldMapFrame and WorldMapFrame.GetMapID and WorldMapFrame:GetMapID())
end

local function ResolveMapID(zone)
  if not zone or zone == "" then return CurrentMapID() end
  zone = zone:gsub("^#", "")
  local numeric = tonumber(zone)
  if numeric and C_Map.GetMapInfo(numeric) then return numeric end
  local _, subzone = strsplit(":", zone)
  local query = strtrim(subzone or zone):lower()
  return BuildMapNameCache()[query]
end

local function ParseWaypoint(message)
  message = strtrim((message or ""):gsub(",", " "))
  local zone, x, y, title = message:match("^(.-)%s+(%d+%.?%d*)%s+(%d+%.?%d*)%s*(.*)$")
  if not x then
    x, y, title = message:match("^(%d+%.?%d*)%s+(%d+%.?%d*)%s*(.*)$")
    zone = nil
  end
  if not x or not y then return end
  local mapID = ResolveMapID(zone)
  return mapID, tonumber(x), tonumber(y), title, zone
end

local function UseZygor()
  return domains:IsEnabled("integrations", "preferZygorWaypoints") and _G.ZGV and ZGV.Pointer
end

local function SetWaypoint(message)
  if not Enabled("waypointCommands") and not UseZygor() then return end
  local mapID, x, y, title, zone = ParseWaypoint(message)
  if not mapID or not x or not y then
    if zone then print(("|cff80c0ffWhatevrOCD|r: Unknown map '%s'."):format(zone))
    else print("|cff80c0ffWhatevrOCD|r: /way [zone or mapID] x y [title]") end
    return
  end
  x, y = math.max(0, math.min(100, x)), math.max(0, math.min(100, y))
  if UseZygor() and ZGV.Pointer.SetWaypoint then
    ZGV.Pointer:SetWaypoint(mapID, x/100, y/100, { title=title })
    return
  end
  if not Enabled("waypointCommands") then return end
  if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(mapID) then print("|cff80c0ffWhatevrOCD|r: Blizzard cannot place a waypoint on that map."); return end
  C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x/100, y/100))
  C_SuperTrack.SetSuperTrackedUserWaypoint(true)
end

local function ClearWaypoint()
  if UseZygor() and ZGV.Pointer.ClearWaypoints then ZGV.Pointer:ClearWaypoints(); return end
  if C_Map.ClearUserWaypoint then C_Map.ClearUserWaypoint() end
  if C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(false) end
end

local function SlashOwner(command)
  command = command:lower()
  for key in pairs(SlashCmdList) do
    if key ~= "WHATEVROCDWAY" and key ~= "WHATEVROCDCLEARWAY" then
      local index = 1
      while _G["SLASH_"..key..index] do
        if tostring(_G["SLASH_"..key..index]):lower() == command then return key end
        index = index + 1
      end
    end
  end
end

local function UnregisterSlashCommands()
  if not slashRegistered then return end
  if SlashCmdList.WHATEVROCDWAY == SetWaypoint then SlashCmdList.WHATEVROCDWAY = nil end
  if SlashCmdList.WHATEVROCDCLEARWAY == ClearWaypoint then SlashCmdList.WHATEVROCDCLEARWAY = nil end
  SLASH_WHATEVROCDWAY1, SLASH_WHATEVROCDWAY2 = nil, nil
  SLASH_WHATEVROCDCLEARWAY1, SLASH_WHATEVROCDCLEARWAY2 = nil, nil
  slashRegistered = false
end

local function RefreshSlashCommands()
  if not Enabled("waypointCommands") and not UseZygor() then UnregisterSlashCommands(); return end
  if slashRegistered then
    SLASH_WHATEVROCDWAY2 = SlashOwner("/way") and nil or "/way"
    SLASH_WHATEVROCDCLEARWAY2 = SlashOwner("/clearway") and nil or "/clearway"
    return
  end
  slashRegistered = true
  SLASH_WHATEVROCDWAY1 = "/zway"
  if not SlashOwner("/way") then SLASH_WHATEVROCDWAY2 = "/way" end
  SlashCmdList.WHATEVROCDWAY = SetWaypoint
  SLASH_WHATEVROCDCLEARWAY1 = "/cway"
  if not SlashOwner("/clearway") then SLASH_WHATEVROCDCLEARWAY2 = "/clearway" end
  SlashCmdList.WHATEVROCDCLEARWAY = ClearWaypoint
end

local function RegisterCoreCommands()
  if coreCommandsRegistered or not core.RegisterSlashSubcommand then return end
  coreCommandsRegistered = true
  core:RegisterSlashSubcommand("way", function(message) SetWaypoint((message or ""):match("^%s*%S+%s*(.-)%s*$") or "") end)
  core:RegisterSlashSubcommand("clearway", ClearWaypoint)
end

local function SetRewardMask(pin, enabled)
  if not pin or not pin.Display or not pin.Display.Icon then return end
  if enabled and not pin.whatevrRewardMask then
    local mask = pin.Display:CreateMaskTexture(nil, "ARTWORK")
    mask:SetAtlas("CircleMask"); mask:SetAllPoints(pin.Display.Icon); pin.whatevrRewardMask = mask
  end
  if enabled and not pin.whatevrRewardMasked then pin.Display.Icon:AddMaskTexture(pin.whatevrRewardMask); pin.whatevrRewardMasked = true
  elseif not enabled and pin.whatevrRewardMasked then pin.Display.Icon:RemoveMaskTexture(pin.whatevrRewardMask); pin.whatevrRewardMasked = false end
end

local function RestoreWorldQuestReward(pin, clearState)
  if not pin or not pin.Display or not pin.Display.Icon then return end
  SetRewardMask(pin, false)
  if pin.whatevrRewardOriginalTexture ~= nil then
    pin.Display.Icon:SetTexture(pin.whatevrRewardOriginalTexture)
    if pin.whatevrRewardOriginalTexCoord then pin.Display.Icon:SetTexCoord(unpack(pin.whatevrRewardOriginalTexCoord)) end
  end
  if clearState then
    pin.whatevrRewardOriginalTexture = nil
    pin.whatevrRewardOriginalTexCoord = nil
  end
end

local function ApplyWorldQuestReward(pin)
  if not pin or not pin.Display or not pin.Display.Icon then return end
  if not Enabled("worldQuestRewardIcons") or not pin.questID or not pin.GetMap or pin:GetMap() ~= _G.WorldMapFrame then RestoreWorldQuestReward(pin); return end
  pin.whatevrRewardOriginalTexture = pin.Display.Icon:GetTexture()
  pin.whatevrRewardOriginalTexCoord = { pin.Display.Icon:GetTexCoord() }
  if HaveQuestRewardData and not HaveQuestRewardData(pin.questID) then RestoreWorldQuestReward(pin); return end
  local _, texture = GetQuestLogRewardInfo(1,pin.questID)
  if not texture and GetQuestLogRewardMoney(pin.questID)>0 then texture="Interface\\Icons\\INV_Misc_Coin_02" end
  if not texture and C_QuestLog.GetQuestRewardCurrencies then local currencies=C_QuestLog.GetQuestRewardCurrencies(pin.questID) or {}; texture=currencies[1] and currencies[1].texture end
  if not texture then RestoreWorldQuestReward(pin); return end
  pin.Display.Icon:SetTexture(texture); pin.Display.Icon:SetTexCoord(0,1,0,1); SetRewardMask(pin,true)
end

local function RefreshWorldQuestPins()
  if not _G.WorldMapFrame or not WorldMapFrame.EnumeratePinsByTemplate then return end
  if not worldQuestHooked and _G.WorldMap_WorldQuestPinMixin and WorldMap_WorldQuestPinMixin.RefreshVisuals then
    worldQuestHooked=true; hooksecurefunc(WorldMap_WorldQuestPinMixin,"RefreshVisuals",ApplyWorldQuestReward)
    if WorldMap_WorldQuestPinMixin.OnReleased then
      hooksecurefunc(WorldMap_WorldQuestPinMixin,"OnReleased",function(pin) RestoreWorldQuestReward(pin,true) end)
    end
  end
  for pin in WorldMapFrame:EnumeratePinsByTemplate("WorldMap_WorldQuestPinTemplate") do if pin.RefreshVisuals then pin:RefreshVisuals() else ApplyWorldQuestReward(pin) end end
end

local function SameProvider(left,right)
  if not left or not right or not _G.MapCanvasDataProviderMixin then return false end
  for name,value in pairs(MapCanvasDataProviderMixin) do if type(value)=="function" and left[name]~=right[name] then return false end end
  return true
end

local function AddBattlefieldProviders(frame)
  if battlefieldEnhanced then return end
  battlefieldEnhanced=true
  if _G.MapCanvasPinFrameLevelsManagerMixin and not frame.pinFrameLevelsManager then
    frame.pinFrameLevelsManager=CreateFromMixins(MapCanvasPinFrameLevelsManagerMixin); frame.pinFrameLevelsManager:Initialize()
  end
  local original=frame.AddDataProvider
  frame.AddDataProvider=function(map,provider)
    for existing in pairs(map.dataProviders or {}) do if SameProvider(existing,provider) then return end end
    return original(map,provider)
  end
  if _G.WorldMapMixin and WorldMapMixin.AddStandardDataProviders then WorldMapMixin.AddStandardDataProviders(frame) end
  frame.AddDataProvider=original
  if _G.HandyNotes and HandyNotes.WorldMapDataProvider then frame:AddDataProvider(CreateFromMixins({},HandyNotes.WorldMapDataProvider)) end
  for provider in pairs(frame.dataProviders or {}) do
    if _G.WorldQuestDataProviderMixin and provider.OnShow==WorldQuestDataProviderMixin.OnShow and frame:IsShown() and not provider.ticker then
      provider.ticker=C_Timer.NewTicker(0.5,function() provider:RefreshAllData() end)
    end
    if provider.Label and _G.AreaLabelDataProviderMixin and provider.OnSetAreaLabel==AreaLabelDataProviderMixin.OnSetAreaLabel then provider.Label:SetScale(provider.Label:GetScale()*0.6) end
  end
  if frame:IsShown() then frame:Hide(); C_Timer.After(0,function() if domains.active and Enabled("enhancedBattlefieldMap") then frame:Show() end end) end
end

local function ApplyBattlefieldMap()
  local frame=_G.BattlefieldMapFrame
  if not frame then return end
  if not battlefieldState then battlefieldState={scale=frame:GetScale(),navigate=frame.GetShouldNavigateOnClick and frame:GetShouldNavigateOnClick()} end
  if Enabled("enhancedBattlefieldMap") then
    AddBattlefieldProviders(frame)
    frame:SetScale(math.max(1,math.min(2.5,domains:Get("map","battlefieldMapScale"))))
    if frame.SetShouldNavigateOnClick then frame:SetShouldNavigateOnClick(true) end
  else
    frame:SetScale(battlefieldState.scale)
    if frame.SetShouldNavigateOnClick and battlefieldState.navigate~=nil then frame:SetShouldNavigateOnClick(battlefieldState.navigate) end
  end
end

local function ApplyAll()
  RefreshSlashCommands()
  if InCombatLockdown() then pendingApply=true; return end
  pendingApply=false
  RefreshWorldQuestPins(); ApplyBattlefieldMap()
end

eventFrame:SetScript("OnEvent",function(_,event,addonName)
  if not domains.active then return end
  if event=="PLAYER_REGEN_ENABLED" then if pendingApply then ApplyAll() end; return end
  if event=="ADDON_LOADED" and addonName~="Blizzard_WorldMap" and addonName~="Blizzard_BattlefieldMap" and addonName~="ZygorGuidesViewer" and addonName~="HandyNotes" then return end
  C_Timer.After(0,function() if domains.active then ApplyAll() end end)
end)
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED"}) do eventFrame:RegisterEvent(event) end

domains:RegisterController("map",{
  Initialize=function() RegisterCoreCommands(); ApplyAll() end,
  Apply=ApplyAll,
  Disable=function() pendingApply=false; UnregisterSlashCommands(); RefreshWorldQuestPins(); ApplyBattlefieldMap() end,
})
