local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Load(path, addon)
    return assert(loadfile("local-addons/" .. path))("TestAddon", addon)
end
local timers = {}
C_Timer = { NewTimer = function(_, callback)
    local timer = { callback = callback }
    function timer:Cancel() self.canceled = true end
    timers[#timers + 1] = timer
    return timer
end }
LibStub = function() return { RegisterPrint = function() end } end
Minimap = setmetatable({}, { __index = {} })
GetBuildInfo = function() return nil, nil, nil, 120105 end
local ns = { L = setmetatable({}, { __index = function(_, key) return key end }) }
Load("FarmHud/FarmHud.lua", ns)
local warning = { Text = { SetText = function() end }, Hide = function(self)
    self.hidden = true
    FarmHudWarningMixin.OnHide(self)
end }
FarmHudWarningMixin.OnShow(warning)
local first = timers[#timers]
FarmHudWarningMixin.OnHide(warning)
FarmHudWarningMixin.OnShow(warning)
assert(first.canceled and warning.hideTimer ~= first, "Old warning timer must be canceled")
timers[#timers].callback()
assert(warning.hidden and not warning.hideTimer)

-- Option changes must suppress TomTom only while the HUD is open.
ns.modules = {}
Load("FarmHud/modules/TomTom.lua", ns)
local shown, arrowHidden = false, false
FarmHud = { IsShown = function() return shown end }
FarmHudDB = { hideTomTomArrow = true }
TomTomCrazyArrow = { Hide = function() arrowHidden = true end }
TomTom = { ShowHideCrazyArrow = function() arrowHidden = false end }
hooksecurefunc = function() end
local tomtom = ns.modules.TomTomIntegration
tomtom.UpdateOptions("hideTomTomArrow")
assert(not arrowHidden)
shown = true
tomtom.OnShow()
assert(arrowHidden)
shown = false
tomtom.OnHide()
assert(not arrowHidden)

CopyTable = function(value)
    local copy = {}
    for key, entry in pairs(value) do copy[key] = type(entry)=="table" and CopyTable(entry) or entry end
    return copy
end
Load("FarmHud/modules/CardinalPoints.lua", ns)
ns.modules.CardinalPoints.events.PLAYER_LOGIN()
assert(FarmHudDB.cardinalpoints_radius == 0.47)
assert(FarmHudDB.cardinalpoints_color1[1] == 1)
assert(FarmHudDB.cardinalpoints_color1 ~= ns.modules.CardinalPoints.dbDefaults.cardinalpoints_color1)

-- A new installation initializes both circles and unchanged sizes avoid forced redraws.
floor = math.floor
wipe = function(value) for key in pairs(value) do value[key] = nil end return value end
Load("FarmHud/modules/RangeCircles.lua", ns)
FarmHud.SetScales = function() end
FarmHudRangeCircles = { Update = function() end }
ns.modules.RangeCircles.events.PLAYER_LOGIN()
assert(#FarmHudDB.defaultCircles == 2)
min = math.min
Minimap.GetSize = function() return 100, 100 end
ns.GetContinentID = function() return 0 end
local forces, scales = {}, {}
local function Circle()
    return { UpdateDraw = function(self, force)
        forces[#forces+1] = force == true
        scales[#scales+1] = self.info.lineScale
    end, SetShown = function() end }
end
local circles = {
    GetParent = function() return Minimap end,
    ClearAllPoints = function() end, SetPoint = function() end, SetSize = function() end,
    CirclesDefault = { Circle(), Circle() }, CirclesCustom = {}, CirclesCustomUnused = {},
}
FarmHudRangeCirclesMixin.Update(circles)
FarmHudRangeCirclesMixin.Update(circles)
FarmHudRangeCirclesMixin.Update(circles, true)
assert(forces[1] and not forces[3] and forces[5])
assert(scales[1] == 2, "Minimap circles need the minimap line scale")

-- Color changes must update green, blue, and alpha independently of forced redraws.
tinsert, tremove = table.insert, table.remove
FarmHudRangeCircles.GetHeight = function() return 100 end
local painted = 0
local circle = { info = { scale = 0.5, lineScale = 1, thickness = 2, color = {1, 0, 0, 1} } }
function circle:CreateLine()
    return { IsShown = function() return true end, Show = function() end,
        SetStartPoint = function() end, SetEndPoint = function() end, SetThickness = function() end,
        SetColorTexture = function() painted = painted + 1 end }
end
FarmHudCircleLineMixin.UpdateDraw(circle)
local firstPaint = painted
FarmHudCircleLineMixin.UpdateDraw(circle)
assert(painted == firstPaint)
circle.info.color[2] = 0.5
FarmHudCircleLineMixin.UpdateDraw(circle)
assert(painted == firstPaint * 2)
circle.info.color[4] = 0.3
FarmHudCircleLineMixin.UpdateDraw(circle)
assert(painted == firstPaint * 3)

-- Promise combinators handle empty/impossible counts without hanging or attaching callbacks.
debugprofilestop = function() return 0 end
CreateFrame = function() return { SetScript = function() end } end
local addon = { Util = {}, Promise = {} }
Load("TestFlight/src/mixins/Promise.lua", addon)
local promise = addon.Promise
function promise:Create(runner)
    local result = {}
    runner(function(value) result.done = value end, function(value) result.error = value end)
    return result
end
assert(type(promise:All({}).done) == "table")
assert(promise:Some({}, 1).error)
local pending = { __promise__ = true, IsFinalized = function() return false end,
    RegisterCallback = function() error("Zero requested results must not register callbacks") end }
assert(type(promise:Some({ pending }, 0).done) == "table")
assert(promise:Race({}).done == true)
print("Bundled addon regression tests passed")
