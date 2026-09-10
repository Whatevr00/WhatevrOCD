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

local function Enabled(key)
  return domains:IsEnabled("map", key)
end

function Resolver:BuildMapNameCache()
  if mapNameCache then return mapNameCache end
  mapNameCache = {}
  local candidates = C_Map.GetMapChildrenInfo and C_Map.GetMapChildrenInfo(946, nil, true) or {}
  candidates[#candidates + 1] = C_Map.GetMapInfo(946)
  for _, info in ipairs(candidates) do
    if info and type(info.name) == "string" and type(info.mapID) == "number" then
      local name = info.name:lower()
      local matches = mapNameCache[name]
      if not matches then matches = {}; mapNameCache[name] = matches end
      local duplicate = false
      for _, mapID in ipairs(matches) do if mapID == info.mapID then duplicate = true; break end end
      if not duplicate then
        matches[#matches + 1] = info.mapID
        table.sort(matches)
      end
    end
  end
  return mapNameCache
end

local function CurrentMapID()
  return C_Map.GetBestMapForUnit("player") or (_G.WorldMapFrame and WorldMapFrame.GetMapID and WorldMapFrame:GetMapID())
end

function Resolver:ResolveMapID(zone)
  if not zone or zone == "" then return CurrentMapID() end
  zone = zone:gsub("^#", "")
  local numeric = tonumber(zone)
  if numeric and C_Map.GetMapInfo(numeric) then return numeric end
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
    ZGV.Pointer:SetWaypoint(mapID, x/100, y/100, { title=title })
    return
  end
  if not Enabled("waypointCommands") then return end
  if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(mapID) then core:PrintWarning("Blizzard cannot place a waypoint on that map."); return end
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
  if not domains.active then return end
  if event=="ADDON_LOADED" and addonName~="ZygorGuidesViewer" then return end
  core:Defer("map.apply", 0, function() if domains.active then ApplyAll() end end, "map")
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
