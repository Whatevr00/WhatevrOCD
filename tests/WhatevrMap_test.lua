local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

SlashCmdList = {}
strtrim = function(value) return value:match("^%s*(.-)%s*$") end
strsplit = function(separator, value)
  local start, finish = value:find(separator, 1, true)
  if not start then return value end
  return value:sub(1, start - 1), value:sub(finish + 1)
end
CreateFrame = function()
  return { SetScript=function() end, RegisterEvent=function() end, UnregisterAllEvents=function() end }
end
C_Timer = { After=function(_, callback) callback() end }
local hierarchyReads = 0
C_Map = {
  GetMapChildrenInfo=function()
    hierarchyReads = hierarchyReads + 1
    return {
      { mapID=627, name="Dalaran", mapType=3 },
      { mapID=125, name="Dalaran", mapType=3 },
      { mapID=84, name="Stormwind City", mapType=3 },
      { mapID=84, name="Stormwind City", mapType=3 },
    }
  end,
  GetMapInfo=function(mapID)
    if mapID == 946 then return { mapID=946, name="Cosmic", mapType=0 } end
    if mapID == 84 or mapID == 125 or mapID == 627 then return { mapID=mapID, name="Map " .. mapID } end
  end,
  GetBestMapForUnit=function() return 84 end,
}

local controller
local coreCommands = {}
local failClearway = true
local domains = {
  active=false,
  RegisterDomain=function() end,
  IsEnabled=function() return false end,
  RegisterController=function(_, _, value) controller = value end,
}
local core = {
  FeatureDomains=domains,
  RegisterSlashSubcommand=function(_, command, handler)
    if command == "clearway" and failClearway then return false end
    coreCommands[command] = handler
    return true
  end,
  UnregisterSlashSubcommand=function(_, command, handler)
    if coreCommands[command] == handler then coreCommands[command] = nil; return true end
    return false
  end,
  CancelDeferredOwner=function() end,
}
function core.SafeCall(callback, ...)
  if type(callback) ~= "function" then return false end
  return pcall(callback, ...)
end
function core.SafeMethod(object, method, ...)
  if type(object) ~= "table" or type(object[method]) ~= "function" then return false end
  return pcall(object[method], object, ...)
end
function core.SafeField(object, field)
  if type(object) ~= "table" then return false end
  return pcall(function() return object[field] end)
end

assert(loadfile("WhatevrMap.lua"))("WhatevrOCD", core)
Check(controller ~= nil, "map controller must register")
local resolver = core.MapResolver
local getChildren = C_Map.GetMapChildrenInfo
C_Map.GetMapChildrenInfo = function() return nil end
Check(resolver:ResolveMapID("Stormwind City") == nil, "an unavailable map hierarchy must not invent a match")
C_Map.GetMapChildrenInfo = getChildren
Check(resolver:ResolveMapID("Stormwind City") == 84, "a unique map name must resolve")
Check(resolver:ResolveMapID("Cosmic") == 946 and hierarchyReads == 1, "map names must reuse the hierarchy cache")
Check(resolver:ResolveMapID("#627") == 627, "a numeric map ID must resolve directly")
local mapID, matches = resolver:ResolveMapID("Dalaran")
Check(mapID == nil and table.concat(matches, ",") == "125,627", "ambiguous names must return every sorted map ID")
Check(resolver:ResolveMapID(nil) == 84, "an omitted map must use the current map")

controller.Initialize()
Check(not next(coreCommands), "a partial map command registration must roll back its first command")
failClearway = false
controller.Initialize()
Check(coreCommands.way and coreCommands.clearway, "map commands must retry as one complete registration")
controller.Disable()
Check(not next(coreCommands), "disabling Map must unregister both core commands")

domains.active = true
domains.IsEnabled = function(_, domain, key) return domain == "map" and key == "waypointCommands" end
controller.Initialize()
Check(SLASH_WHATEVROCDWAY2 == "/way" and SLASH_WHATEVROCDCLEARWAY2 == "/clearway",
  "unclaimed waypoint aliases must be available")
SlashCmdList.OTHERWAY = function() end
SLASH_OTHERWAY1, SLASH_OTHERWAY2 = "/way", "/clearway"
controller.Apply()
Check(SLASH_WHATEVROCDWAY2 == nil and SLASH_WHATEVROCDCLEARWAY2 == nil,
  "a refresh must release aliases claimed by another addon")
SlashCmdList.OTHERWAY = nil
SLASH_OTHERWAY1, SLASH_OTHERWAY2 = nil, nil
controller.Apply()
Check(SLASH_WHATEVROCDWAY2 == "/way" and SLASH_WHATEVROCDCLEARWAY2 == "/clearway",
  "released waypoint aliases must be recoverable")
controller.Disable()

print("WhatevrMap tests passed")
