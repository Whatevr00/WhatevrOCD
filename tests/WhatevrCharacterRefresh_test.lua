local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value, message) if not value then error(message, 2) end end
wipe = function(t) for key in pairs(t) do t[key] = nil end end
CreateFrame = function() return { SetScript=function() end } end
local queued, calls = {}, {}
local core = { CharacterSheet={ UI={}, Model={}, Integrations={} } }
function core:RegisterModule() end
function core:Defer(key, _, callback) queued[key] = callback end
local sheet = core.CharacterSheet
local function Record(name) calls[#calls + 1] = name end
sheet.UI.ClearAllSignatures = function() Record("clear") end
sheet.UI.RefreshCharacterSlots = function() Record("character") end
sheet.UI.HideBackground = function() Record("background") end
sheet.Integrations.RefreshAllVisible = function() Record("all") end
for _, name in ipairs({"Bags", "Loot", "Flyout", "Baganator"}) do
  local label = name
  sheet.Integrations["Refresh" .. (name == "Bags" and "VisibleBags" or name)] = function() Record(label) end
end
assert(loadfile("WhatevrCharSheet.lua"))("WhatevrOCD", core)
local controller = sheet.Controller
controller.active = true
local function Flush()
  local callback = queued["characterSheet.flush"]
  queued["characterSheet.flush"] = nil
  Check(callback, "expected a queued character refresh")
  callback()
end
controller:Request("settings")
controller:Request("bags")
Flush()
Check(table.concat(calls, ",") == "clear,all",
  "settings must clear signatures first and refresh each visible integration only once")

wipe(calls)
sheet.UI.RefreshCharacterSlots = function(_, slots)
  Check(slots and slots[3], "targeted equipment refresh must preserve the selected slots")
  Record("character")
  controller:Request("bags")
end
controller:Request("equipmentSlot", 3)
Flush()
Check(controller.dirty.bags and queued["characterSheet.flush"],
  "a request raised by a refresh hook must survive the current batch")
Flush()
Check(table.concat(calls, ",") == "character,Bags", "reentrant work must run in the next batch")

sheet.Integrations.RefreshAllVisible = function() controller:Request("background") end
controller:Request("all")
Flush()
Check(controller.dirty.background, "a full refresh must also preserve requests raised during rendering")
Flush()
Check(calls[#calls] == "background", "follow-up background work must be delivered")
print("WhatevrCharacterRefresh tests passed")
