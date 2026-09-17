local function Check(condition, message)
  if not condition then error(message, 2) end
end

wipe = function(value) for key in pairs(value) do value[key] = nil end end
unpack = unpack or table.unpack
issecretvalue = function(value) return type(value) == "table" and value.secret == true end
Enum = {
  WorldQuestQuality={ Common=1, Rare=2, Epic=3 },
  UIMapType={ Cosmic=0, World=1, Continent=2, Zone=3 },
  InventoryType={ IndexNonEquipType=0 }, ItemClass={ Gem=3 }, ItemGemSubclass={ Artifactrelic=11 },
}
QuestLogQuests_Update = function() end
local secureHooks = 0
local secureCallback
hooksecurefunc = function(_, callback)
  secureHooks = secureHooks + 1
  secureCallback = callback
end

local mapHooks = {}
local mapCallbacks = {}
local failHide = true
QuestMapFrame = {
  HookScript=function(_, event, callback)
    mapHooks[event] = (mapHooks[event] or 0) + 1
    if event == "OnHide" and failHide then error("simulated map hook failure") end
    mapCallbacks[event] = callback
  end,
}
local contentsHooks = 0
QuestScrollFrame = {
  Contents={ HookScript=function() contentsHooks = contentsHooks + 1 end },
}

local core = { worldQuests={} }
local errors = {}
geterrorhandler = function() return function(message) errors[#errors + 1] = message end end
local protectedErrors = {}
function core:RunProtected(key, label, callback)
  local succeeded, result = pcall(callback)
  if succeeded then protectedErrors[key] = nil; return true, result end
  if not protectedErrors[key] then
    protectedErrors[key] = true
    geterrorhandler()(("WhatevrOCD %s failed: %s"):format(label, tostring(result)))
  end
  return false, result
end
function core.SafeCall(callback, ...)
  if type(callback) ~= "function" then return false end
  local results = { pcall(callback, ...) }
  if not results[1] then return false, results[2] end
  for index = 2, #results do if issecretvalue(results[index]) then return false, "secret value" end end
  return unpack(results)
end
function core.SafeField(value, key)
  if type(value) ~= "table" or issecretvalue(value) then return false end
  local succeeded, field = pcall(function() return value[key] end)
  if not succeeded or issecretvalue(field) then return false end
  return true, field
end
assert(loadfile("WhatevrWorldQuests_ui.lua"))("WhatevrOCD", core)
local adapter = core.worldQuests.Adapter

local nativeTooltipRow
GameTooltip = {}
TaskPOI_OnEnter = function(row) nativeTooltipRow = row end
securecallfunction = function(callback, ...) return callback(...) end
local tooltipRow = { whatevrEntry={ questID=101, title="A Scorched Mirror" } }
adapter:ShowTooltip(tooltipRow)
Check(nativeTooltipRow == tooltipRow,
  "World Quest rows must use Blizzard's complete native world-quest tooltip builder")

Check(not adapter:Attach({}), "World Quest attachment must remain incomplete when one hook fails")
failHide = false
Check(adapter:Attach({}) == true, "World Quest attachment must retry its missing hook")
Check(secureHooks == 1 and mapHooks.OnShow == 1 and mapHooks.OnHide == 2 and contentsHooks == 1,
  "World Quest attachment must not duplicate hooks that already succeeded")

adapter:Attach({ onShow=function() error("simulated callback failure") end })
Check(pcall(mapCallbacks.OnShow), "World Quest hook callback failures must be contained")
Check(#errors == 1, "a World Quest hook callback failure must be reported")
Check(pcall(mapCallbacks.OnShow) and #errors == 1, "repeated World Quest callback failures must be suppressed")

C_Map = { GetMapInfo=function() return { mapType=Enum.UIMapType.Zone } end }
C_TaskQuest = { GetQuestsOnMap=function() return { secret=true } end }
assert(loadfile("WhatevrWorldQuests_model.lua"))("WhatevrOCD", core)
local entries = core.worldQuests.Model:Collect(1, "", adapter)
Check(type(entries) == "table" and #entries == 0, "secret World Quest query data must be skipped without aborting collection")

print("WhatevrWorldQuest hook tests passed")
