local function Check(condition, message)
  if not condition then error(message, 2) end
end

issecretvalue = function(value) return type(value) == "table" and value.secret == true end
WhatevrOCDDB = {}
C_CVar = { GetCVar=function() return "0" end, SetCVar=function() end }
local eventFrame = { events={} }
function eventFrame:RegisterEvent(event) self.events[event] = true end
function eventFrame:UnregisterEvent(event) self.events[event] = nil end
function eventFrame:SetScript(_, callback) self.callback = callback end
CreateFrame = function() return eventFrame end

Enum = { TooltipDataType={ Item=1, Currency=2, Spell=3, UnitAura=4, Achievement=5, Quest=6, Unit=7 } }
local callbacks = {}
TooltipDataProcessor = {
  AddTooltipPostCall=function(tooltipType, callback) callbacks[tooltipType] = callback end,
}

local module
local core = {
  RegisterDatabaseRootKey=function() end,
  PruneDatabaseTable=function(_, database, allowed) for key in pairs(database) do if not allowed[key] then database[key] = nil end end end,
  RegisterGeneralSetting=function() end,
  IsModuleEnabled=function() return true end,
  SetModuleEnabled=function() end,
  RegisterModule=function(_, _, value) module = value end,
}
function core.IsUsableObject(object)
  if not object or issecretvalue(object) then return false end
  local succeeded, method = pcall(function() return object.IsForbidden end)
  if not succeeded then return false end
  if type(method) == "function" then
    local checked, forbidden = pcall(method, object)
    if not checked or issecretvalue(forbidden) or forbidden == true then return false end
  end
  return true
end
function core.SafeMethod(object, methodName, ...)
  if not core.IsUsableObject(object) then return false end
  local succeeded, method = pcall(function() return object[methodName] end)
  if not succeeded or type(method) ~= "function" then return false end
  return pcall(method, object, ...)
end
function core.SafeField(object,field) if not core.IsUsableObject(object) then return false end return pcall(function() return object[field] end) end
assert(loadfile("WhatevrTooltipID.lua"))("WhatevrOCD", core)
module:OnEnable()

local function Tooltip()
  local tooltip = { lines=0, shown=false }
  function tooltip:IsForbidden() return false end
  function tooltip:HasScript() return true end
  function tooltip:HookScript() end
  function tooltip:AddDoubleLine() self.lines = self.lines + 1 end
  function tooltip:Show() self.shown = true end
  return tooltip
end

local normal = Tooltip()
callbacks[Enum.TooltipDataType.Item](normal, { id=123, dataInstanceID=1 })
Check(normal.lines == 1 and not normal.shown, "Tooltip ID must add an item ID without recursively showing the tooltip")
callbacks[Enum.TooltipDataType.Item](normal, { id=123, dataInstanceID=1 })
Check(normal.lines == 1, "Tooltip ID must not duplicate an already processed ID")

local forbidden = Tooltip()
function forbidden:IsForbidden() error("protected object") end
Check(pcall(callbacks[Enum.TooltipDataType.Item], forbidden, { id=123 }), "a protected tooltip check must not escape as an error")
Check(forbidden.lines == 0, "an unreadable tooltip must be skipped")

local broken = Tooltip()
function broken:AddDoubleLine() error("changed tooltip implementation") end
Check(pcall(callbacks[Enum.TooltipDataType.Item], broken, { id=456 }), "a tooltip mutation failure must be contained")
Check(broken.__WhatevrTooltipIDState.id == nil, "a failed tooltip mutation must remain retryable")

local secretData = { secret=true }
Check(pcall(callbacks[Enum.TooltipDataType.Item], Tooltip(), secretData), "secret tooltip data must be skipped safely")

print("WhatevrTooltipID tests passed")
