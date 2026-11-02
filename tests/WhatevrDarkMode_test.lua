local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

unpack = unpack or table.unpack
wipe = function(value) for key in pairs(value) do value[key] = nil end end
local errors, timers, deferred = {}, {}, {}
local textureHooks = setmetatable({}, { __mode="k" })
geterrorhandler = function() return function(message) errors[#errors + 1] = message end end
issecretvalue = function(value) return type(value) == "table" and value.secret == true end
Enum = {SecretAspect={TexCoords=1}}
hooksecurefunc = function(target, method)
  if type(target) == "table" and method == "SetVertexColor" then textureHooks[target] = true end
end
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
function core:Defer(key, delay, callback, owner)
  local current = deferred[key]
  if current then current.callback, current.owner = callback, owner; return true end
  current = { callback=callback, owner=owner, delay=delay }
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
local scenarioObjective = Texture(0.9, 0.8, 0.7, 1)
local tooltipBackdrop = Texture(0.6, 0.5, 0.4, 1)
local tooltipBorder = Texture(0.7, 0.6, 0.5, 1)
broken.throwOnSet = true
PlayerFrame = { PlayerFrameContainer={ FrameTexture=broken } }
MinimapCompassTexture = healthy
ScenarioObjectiveTracker = { Header={ Background=scenarioObjective } }
local tooltipNineSlice = { Center=tooltipBackdrop, TopEdge=tooltipBorder }
function tooltipNineSlice:IsForbidden() return false end
function tooltipNineSlice:SetCenterColor(r, g, b, a)
  self.centerColor={r,g,b,a}
  self.Center:SetVertexColor(r,g,b,a)
end
GameTooltip = { NineSlice=tooltipNineSlice }
function GameTooltip:IsForbidden() return false end
CompactRaidGroup1BorderFrame = { GetRegions=function() error("simulated incomplete raid frame") end }
Minimap = { GetChildren=function() return { secret=true } end }
PersonalResourceDisplayFrame = { classFrame={} }
UnitClassBase = function() error("simulated class-resource failure") end

local auraIcon = Texture(1, 1, 1, 1)
function auraIcon:HasSecretAspect(aspect)
  Check(aspect == Enum.SecretAspect.TexCoords, "aura styling must query the coordinate aspect")
  return self.restrictedCoords or false
end
local auraBorder
local auraFrame = { Icon=auraIcon }
function auraFrame:CreateTexture()
  auraBorder = Texture(1, 1, 1, 1)
  return auraBorder
end
BuffFrame = { AuraContainer={ GetChildren=function() return auraFrame end } }

WhatevrOCDDB = { darkMode={
  objectiveTracker=true, tooltips=true,
  eliteFrames=true, actionBars=true, castBars=true, vigor=true,
} }
assert(loadfile("WhatevrDarkMode.lua"))("WhatevrOCD", core)
core.module:OnEnable()
Check(WhatevrOCDDB.darkMode.eliteFrames == nil and WhatevrOCDDB.darkMode.actionBars == nil
    and WhatevrOCDDB.darkMode.castBars == nil and WhatevrOCDDB.darkMode.vigor == nil,
  "retired Dark Mode groups must be pruned from saved variables")
Check(#timers == 1, "enabling Dark Mode must coalesce its initial refresh")
table.remove(timers, 1)()

Check(healthy.red == 0.18 and healthy.green == 0.18 and healthy.desaturated,
  "a failing group or texture must not prevent healthy Dark Mode rules")
Check(broken.throwOnSet and #errors >= 3, "unsafe frame and texture failures must be contained and reported")
Check(auraIcon.coords[1] == 0.08 and auraBorder and auraBorder.shown,
  "aura styling must still apply through guarded access")
Check(scenarioObjective.red == 0.18 and scenarioObjective.desaturated,
  "scenario objective headers must retain their Dark Mode treatment")
Check(not textureHooks[scenarioObjective],
  "objective textures must not receive reactive hooks")
Check(tooltipBackdrop.red == 0 and tooltipBackdrop.green == 0 and tooltipBackdrop.blue == 0,
  "tooltip centers must use the static NineSlice color treatment")
Check(tooltipBorder.red == 0.18 and tooltipBorder.desaturated and not textureHooks[tooltipBorder],
  "tooltip borders must darken without reactive texture hooks")
Check(not textureHooks[tooltipBackdrop] and tooltipNineSlice.centerColor[1] == 0,
  "tooltip centers must not receive reactive hooks")

auraIcon.restrictedCoords = true
local setAuraCoords = auraIcon.SetTexCoord
auraIcon.SetTexCoord = function() error("animated aura coordinates must not be modified") end
core.DarkMode.Controller:RequestApply("auras")
local restrictedErrors = #errors
table.remove(timers, 1)()
Check(#errors == restrictedErrors, "animation-owned coordinates must be skipped before a blocked setter")
auraIcon.SetTexCoord = setAuraCoords
auraIcon.restrictedCoords = false

core.DarkMode.Controller:RequestApply("minimap")
Check(#timers == 1, "a refresh request must use the shared scheduler")
core.module:OnDisable()
table.remove(timers, 1)()
Check(healthy.red == 0.8 and healthy.green == 0.7 and healthy.blue == 0.6 and healthy.alpha == 0.5 and not healthy.desaturated,
  "disabling Dark Mode must restore the original texture state")
Check(auraIcon.coords[1] == 0 and auraIcon.coords[2] == 1 and auraBorder.shown == false,
  "disabling Dark Mode must restore aura coordinates and hide its border")
Check(scenarioObjective.red == 0.9 and not scenarioObjective.desaturated,
  "disabling Dark Mode must restore objective header textures")
Check(tooltipBackdrop.red == 0.6 and tooltipBorder.red == 0.7
    and not tooltipBackdrop.desaturated and not tooltipBorder.desaturated,
  "disabling Dark Mode must restore tooltip center and border textures")

local errorsBeforeReenable = #errors
core.module:OnEnable()
table.remove(timers, 1)()
Check(#errors > errorsBeforeReenable, "a fresh Dark Mode enable must reset its suppressed-error registry")

for index = 1, 20 do core.DarkMode.Controller:RequestApply("auras") end
Check(#timers == 1 and deferred["darkMode.apply"].delay == 0.1,
  "combat aura bursts must share one delayed cosmetic scan")
table.remove(timers, 1)()
core.module:OnDisable()
Check(not next(deferred), "disable must cancel any pending aura batch")
-- Unreadable original colors and desaturation must not be replaced by defaults.
local readColor, readDesaturation = healthy.GetVertexColor, healthy.IsDesaturated
local readCenter = tooltipBackdrop.GetVertexColor
healthy.GetVertexColor = function() return {secret=true}, 0.7, 0.6, 0.5 end
tooltipBackdrop.GetVertexColor = function() error("unreadable tooltip center") end
core.module:OnEnable()
table.remove(timers, 1)()
Check(healthy.red == 0.8 and not healthy.desaturated and tooltipBackdrop.red == 0.6,
  "Dark Mode must leave textures unchanged until their original state is readable")
healthy.GetVertexColor = readColor
healthy.IsDesaturated = function() error("unreadable desaturation") end
core.DarkMode.Controller:RequestApply("minimap")
table.remove(timers, 1)()
Check(healthy.red == 0.8 and not healthy.desaturated,
  "unreadable desaturation must also defer texture styling")
healthy.IsDesaturated = readDesaturation
tooltipBackdrop.GetVertexColor = readCenter
core.DarkMode.Controller:RequestApply()
table.remove(timers, 1)()
Check(healthy.red == 0.18 and tooltipBackdrop.red == 0,
  "Dark Mode must recover when texture snapshots become readable")
core.module:OnDisable()
Check(healthy.red == 0.8 and tooltipBackdrop.red == 0.6,
  "recovered texture snapshots must restore the actual original colors")
healthy:SetVertexColor(0.2, 0.4, 0.6, 0.8)
core.module:OnEnable()
table.remove(timers, 1)()
core.module:OnDisable()
Check(healthy.red == 0.2 and healthy.green == 0.4 and healthy.blue == 0.6 and healthy.alpha == 0.8,
  "a new enable must capture current texture colors instead of reusing an old snapshot")

print("WhatevrDarkMode tests passed")
