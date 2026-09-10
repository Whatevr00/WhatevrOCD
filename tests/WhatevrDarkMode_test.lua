local function Check(condition, message)
  if not condition then error(message, 2) end
end

unpack = unpack or table.unpack
wipe = function(value) for key in pairs(value) do value[key] = nil end end
local errors, timers, deferred = {}, {}, {}
geterrorhandler = function() return function(message) errors[#errors + 1] = message end end
issecretvalue = function(value) return type(value) == "table" and value.secret == true end
hooksecurefunc = function() end
C_AddOns = { IsAddOnLoaded=function() return false end }

local eventFrame = { events={} }
function eventFrame:RegisterEvent(event) self.events[event] = true end
function eventFrame:RegisterUnitEvent(event) self.events[event] = true end
function eventFrame:UnregisterAllEvents() wipe(self.events) end
function eventFrame:SetScript(_, callback) self.callback = callback end
CreateFrame = function() return eventFrame end

local core = {
  RegisterDatabaseRootKey=function() end,
  PruneDatabaseTable=function(_, database, allowed)
    for key in pairs(database) do if not allowed[key] then database[key] = nil end end
  end,
  TryOptionalRegistration=function(_, _, callback) return callback() end,
}
function core.IsUsableObject(object)
  if not object or issecretvalue(object) then return false end
  local succeeded, forbidden = pcall(function()
    return type(object.IsForbidden) == "function" and object:IsForbidden() or false
  end)
  return succeeded and forbidden ~= true
end
function core.SafeMethod(object, methodName, ...)
  if not core.IsUsableObject(object) then return false end
  local method = object[methodName]
  if type(method) ~= "function" then return false end
  return pcall(method, object, ...)
end
function core:RegisterModule(_, module) self.module = module end
function core:Defer(key, _, callback, owner)
  local current = deferred[key]
  if current then current.callback, current.owner = callback, owner; return true end
  current = { callback=callback, owner=owner }
  deferred[key] = current
  timers[#timers + 1] = function()
    if deferred[key] ~= current then return end
    deferred[key] = nil
    current.callback()
  end
  return true
end
function core:CancelDeferredOwner(owner)
  local count = 0
  for key, value in pairs(deferred) do
    if value.owner == owner then deferred[key] = nil; count = count + 1 end
  end
  return count
end

local function Texture(red, green, blue, alpha)
  local texture = { red=red, green=green, blue=blue, alpha=alpha, desaturated=false }
  function texture:IsForbidden() return false end
  function texture:GetVertexColor() return self.red, self.green, self.blue, self.alpha end
  function texture:IsDesaturated() return self.desaturated end
  function texture:SetDesaturated(value) self.desaturated = value end
  function texture:SetVertexColor(r, g, b, a)
    if self.throwOnSet then error("simulated protected texture") end
    self.red, self.green, self.blue, self.alpha = r, g, b, a
  end
  function texture:IsObjectType(kind) return kind == "Texture" end
  function texture:SetTexCoord(...) self.coords = { ... } end
  function texture:GetTexCoord() return unpack(self.coords or { 0, 1, 0, 1 }) end
  function texture:SetAtlas() end
  function texture:SetPoint() end
  function texture:Show() self.shown = true end
  function texture:Hide() self.shown = false end
  return texture
end

local healthy = Texture(0.8, 0.7, 0.6, 0.5)
local broken = Texture(1, 1, 1, 1)
broken.throwOnSet = true
PlayerFrame = { PlayerFrameContainer={ FrameTexture=broken } }
MinimapCompassTexture = healthy
CompactRaidGroup1BorderFrame = { GetRegions=function() error("simulated incomplete raid frame") end }
Minimap = { GetChildren=function() return { secret=true } end }
PersonalResourceDisplayFrame = { classFrame={} }
UnitClassBase = function() error("simulated class-resource failure") end

local auraIcon = Texture(1, 1, 1, 1)
local auraBorder
local auraFrame = { Icon=auraIcon }
function auraFrame:CreateTexture()
  auraBorder = Texture(1, 1, 1, 1)
  return auraBorder
end
BuffFrame = { AuraContainer={ GetChildren=function() return auraFrame end } }

WhatevrOCDDB = {}
assert(loadfile("WhatevrDarkMode.lua"))("WhatevrOCD", core)
core.module:OnEnable()
Check(#timers == 1, "enabling Dark Mode must coalesce its initial refresh")
table.remove(timers, 1)()

Check(healthy.red == 0.18 and healthy.green == 0.18 and healthy.desaturated,
  "a failing group or texture must not prevent healthy Dark Mode rules")
Check(broken.throwOnSet and #errors >= 3, "unsafe frame and texture failures must be contained and reported")
Check(auraIcon.coords[1] == 0.08 and auraBorder and auraBorder.shown,
  "aura styling must still apply through guarded access")

core.DarkMode.Controller:RequestApply("minimap")
Check(#timers == 1, "a refresh request must use the shared scheduler")
core.module:OnDisable()
table.remove(timers, 1)()
Check(healthy.red == 0.8 and healthy.green == 0.7 and healthy.blue == 0.6 and healthy.alpha == 0.5 and not healthy.desaturated,
  "disabling Dark Mode must restore the original texture state")
Check(auraIcon.coords[1] == 0 and auraIcon.coords[2] == 1 and auraBorder.shown == false,
  "disabling Dark Mode must restore aura coordinates and hide its border")

local errorsBeforeReenable = #errors
core.module:OnEnable()
table.remove(timers, 1)()
Check(#errors > errorsBeforeReenable, "a fresh Dark Mode enable must reset its suppressed-error registry")

print("WhatevrDarkMode tests passed")
