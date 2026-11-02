local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
-- Load the real tracker files and dispatch addon-load events, failing on any
-- Blizzard tracker mutation, shared callback registration, or frame creation.
local function Run(interface)
    local addon = {}
    GetBuildInfo = function() return nil, nil, nil, interface end
    C_AddOns = { IsAddOnLoaded = function() return true end }
    assert(loadfile("local-addons/TestFlight/src/Init.lua"))("TestFlight", addon)
    assert(addon.GUI.objectiveTrackerIntegrationEnabled == (interface < 120000))
    if interface < 120000 then return end
    local callbacks = {}
    addon.Event = { AddonLoaded = "AddonLoaded" }
    function addon:RegisterCallback(event, callback, owner)
        assert(event == self.Event.AddonLoaded)
        callbacks[#callbacks + 1] = { callback, owner }
    end
    Mixin = function(target, ...)
        for i = 1, select("#", ...) do
            for key, value in pairs(select(i, ...)) do target[key] = value end
        end
        return target
    end
    function addon.Util:TblCombineMixins(...) return Mixin({}, ...) end
    function addon.Util:IsAddonLoadingOrLoaded() return true end
    local function Forbidden() error("TestFlight must leave the shared tracker untouched") end
    addon.Reagents.RegisterCallback = Forbidden
    ObjectiveTrackerModuleMixin = {}
    hooksecurefunc, CreateFrame = Forbidden, Forbidden
    ProfessionsRecipeTracker = setmetatable({}, { __index = Forbidden, __newindex = Forbidden })
    ObjectiveTrackerFrame = setmetatable({}, { __index = Forbidden, __newindex = Forbidden })
    for _, path in ipairs({
        "mixins/ProfessionsTrackerModule.lua", "RecipeTracker.lua", "ReagentsTracker.lua", "WorldQuestTracker.lua",
    }) do
        assert(loadfile("local-addons/TestFlight/src/gui/ObjectiveTracker/" .. path))("TestFlight", addon)
    end
    assert(#callbacks == 3)
    for _, entry in ipairs(callbacks) do
        for _, name in ipairs({ "TestFlight", "Blizzard_ObjectiveTracker", "WorldQuestTracker" }) do
            entry[1](entry[2], name)
        end
    end
    assert(not addon.GUI.ObjectiveTracker.RecipeTracker.module)
    assert(not addon.GUI.ObjectiveTracker.ReagentsTracker.module)
    addon.GUI.ObjectiveTracker.WorldQuestTracker:RefreshTrackerAnchor()
end
Run(110207)
Run(120000)
Run(120105)
print("TestFlight tracker isolation tests passed")
