local _, core = ...
local domains = assert(core.FeatureDomains, "WhatevrFeatureDomains.lua must load first")

local DEFAULTS = {
  waypointCommands = false,
}

domains:RegisterDomain("map", "mapTools", DEFAULTS)

local eventFrame = CreateFrame("Frame")
local slashRegistered = false
local coreCommandsRegistered = false
local mapNameCache
local Resolver = {}
core.MapResolver = Resolver
local SafeCall=assert(core.SafeCall,"WhatevrOCD safe call helper must load first")
local SafeField=assert(core.SafeField,"WhatevrOCD safe field helper must load first")

local function Enabled(key)
  return domains:IsEnabled("map", key)
end

function Resolver:BuildMapNameCache()
  if mapNameCache then return mapNameCache end
  local gotChildren,candidates=SafeCall(C_Map and C_Map.GetMapChildrenInfo,946,nil,true)
  if not gotChildren or type(candidates) ~= "table" or #candidates == 0 then return {} end
  mapNameCache = {}
  local gotRoot,root=SafeCall(C_Map and C_Map.GetMapInfo,946)
  if gotRoot and root then candidates[#candidates + 1]=root end
  for _, info in ipairs(candidates) do
    local gotName,name=SafeField(info,"name")
    local gotMapID,mapID=SafeField(info,"mapID")
    if gotName and gotMapID and type(name) == "string" and type(mapID) == "number" then
      name = name:lower()
      local matches = mapNameCache[name]
      if not matches then matches = {}; mapNameCache[name] = matches end
      local duplicate = false
      for _, existingMapID in ipairs(matches) do if existingMapID == mapID then duplicate = true; break end end
      if not duplicate then
        matches[#matches + 1] = mapID
        table.sort(matches)
      end
    end
  end
  return mapNameCache
end

local function CurrentMapID()
  local _,mapID=SafeCall(C_Map and C_Map.GetBestMapForUnit,"player")
  if mapID then return mapID end
  local gotFrameMap,frameMap=core.SafeMethod(_G.WorldMapFrame,"GetMapID")
  return gotFrameMap and frameMap or nil
end

function Resolver:ResolveMapID(zone)
  if not zone or zone == "" then return CurrentMapID() end
  zone = zone:gsub("^#", "")
  local numeric = tonumber(zone)
  local gotInfo,info=false,nil
  if numeric then gotInfo,info=SafeCall(C_Map and C_Map.GetMapInfo,numeric) end
  if numeric and gotInfo and info then return numeric end
  local _, subzone = strsplit(":", zone)
  local query = strtrim(subzone or zone):lower()
  local matches = self:BuildMapNameCache()[query]
  if not matches then return nil end
  if #matches == 1 then return matches[1] end
  return nil, matches
end

local function ParseWaypoint(message)
  message = strtrim((message or ""):gsub(",", " "))
  local zone, x, y, title = message:match("^(.-)%s+(%d+%.?%d*)%s+(%d+%.?%d*)%s*(.*)$")
  if not x then
    x, y, title = message:match("^(%d+%.?%d*)%s+(%d+%.?%d*)%s*(.*)$")
    zone = nil
  end
  if not x or not y then return end
  local mapID, ambiguousMapIDs = Resolver:ResolveMapID(zone)
  return mapID, tonumber(x), tonumber(y), title, zone, ambiguousMapIDs
end

local function UseZygor()
  return domains:IsEnabled("integrations", "preferZygorWaypoints") and _G.ZGV and ZGV.Pointer
end

local function SetWaypoint(message)
  if not Enabled("waypointCommands") and not UseZygor() then return end
  local mapID, x, y, title, zone, ambiguousMapIDs = ParseWaypoint(message)
  if not mapID or not x or not y then
    if ambiguousMapIDs then
      core:PrintWarning(("Map '%s' is ambiguous. Use a numeric map ID: %s."):format(zone, table.concat(ambiguousMapIDs, ", ")))
    elseif zone then core:PrintWarning(("Unknown map '%s'."):format(zone))
    else core:Print("/way [zone or mapID] x y [title]") end
    return
  end
  x, y = math.max(0, math.min(100, x)), math.max(0, math.min(100, y))
  if UseZygor() and ZGV.Pointer.SetWaypoint then
    pcall(ZGV.Pointer.SetWaypoint,ZGV.Pointer,mapID,x/100,y/100,{ title=title })
    return
  end
  if not Enabled("waypointCommands") then return end
  local checked,allowed=SafeCall(C_Map and C_Map.CanSetUserWaypointOnMap,mapID)
  if checked and allowed==false then core:PrintWarning("Blizzard cannot place a waypoint on that map."); return end
  local created,point=SafeCall(UiMapPoint and UiMapPoint.CreateFromCoordinates,mapID,x/100,y/100)
  if not created or not point then return end
  SafeCall(C_Map and C_Map.SetUserWaypoint,point)
  SafeCall(C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint,true)
end

local function ClearWaypoint()
  if UseZygor() and ZGV.Pointer.ClearWaypoints then pcall(ZGV.Pointer.ClearWaypoints,ZGV.Pointer); return end
  SafeCall(C_Map and C_Map.ClearUserWaypoint)
  SafeCall(C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint,false)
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
    SLASH_WHATEVROCDWAY2 = not SlashOwner("/way") and "/way" or nil
    SLASH_WHATEVROCDCLEARWAY2 = not SlashOwner("/clearway") and "/clearway" or nil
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

local function CoreSetWaypoint(message)
  SetWaypoint((message or ""):match("^%s*%S+%s*(.-)%s*$") or "")
end

local function RegisterCoreCommands()
  if coreCommandsRegistered or not core.RegisterSlashSubcommand then return coreCommandsRegistered end
  if core:RegisterSlashSubcommand("way", CoreSetWaypoint) ~= true then return false end
  if core:RegisterSlashSubcommand("clearway", ClearWaypoint) ~= true then
    if core.UnregisterSlashSubcommand then core:UnregisterSlashSubcommand("way", CoreSetWaypoint) end
    return false
  end
  coreCommandsRegistered = true
  return true
end

local function UnregisterCoreCommands()
  if not coreCommandsRegistered then return end
  if not core.UnregisterSlashSubcommand then return end
  core:UnregisterSlashSubcommand("way", CoreSetWaypoint)
  core:UnregisterSlashSubcommand("clearway", ClearWaypoint)
  coreCommandsRegistered = false
end

local function ApplyAll()
  RefreshSlashCommands()
end

eventFrame:SetScript("OnEvent",function(_,event,addonName)
  core:RunProtected("map.event." .. tostring(event),"Map event '" .. tostring(event) .. "'",function()
    if not domains.active then return end
    if event=="ADDON_LOADED" and addonName~="ZygorGuidesViewer" then return end
    core:Defer("map.apply", 0, function() if domains.active then ApplyAll() end end, "map")
  end)
end)

local function RefreshEvents()
  eventFrame:UnregisterAllEvents()
  if not domains.active then return end
  if Enabled("waypointCommands") or UseZygor() then
    eventFrame:RegisterEvent("ADDON_LOADED")
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
  end
end

domains:RegisterController("map",{
  Initialize=function() RegisterCoreCommands(); ApplyAll(); RefreshEvents() end,
  Apply=function() ApplyAll(); RefreshEvents() end,
  Disable=function() core:CancelDeferredOwner("map"); eventFrame:UnregisterAllEvents(); UnregisterSlashCommands(); UnregisterCoreCommands() end,
})
