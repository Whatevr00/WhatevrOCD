local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
-- A crafting refresh must not enter the scenario tracker's restricted aura path.
local combat, affectingCombat, restricted = false, false, false
local frames, timers, callbacks = {}, {}, {}
local refreshes, recipeUpdates, reagentUpdates = 0, 0, 0
Mixin = function(target, mixin)
    for key, value in pairs(mixin) do target[key] = value end
    return target
end
CallbackRegistryMixin = {
    GenerateCallbackEvents = function(self) self.Event = { Refresh = "Refresh" } end,
    OnLoad = function() end,
    TriggerEvent = function() refreshes = refreshes + 1 end,
}
CreateFrame = function()
    local frame = { events = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:SetScript(_, callback) self.callback = callback end
    frames[#frames + 1] = frame
    return frame
end
InCombatLockdown = function() return combat end
UnitAffectingCombat = function() return affectingCombat end
C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
TooltipDataProcessor = { AddTooltipPostCall = function() end }
Enum = { TooltipDataType = { Item = 1 } }
ObjectiveTrackerFrame = { Update = function() error("Full tracker refresh reaches Maw aura reads") end }
local addon = {
    Constants = {}, Reagents = {},
    Util = {
        FnBind = function(_, fn, self) return function() return fn(self) end end,
        IsRestricted = function() return restricted end,
    },
    Event = { InstanceResumed = "InstanceResumed" },
    RegisterCallback = function(_, event, callback) if event then callbacks[event] = callback end end,
    GUI = {
        ObjectiveTracker = { RecipeTracker = {}, ReagentsTracker = {} },
        RecipeForm = { CraftingForm = {}, OrdersForm = {}, CustomerOrderForm = {} },
        RecipeFormContainer = { CraftingPage = {}, OrdersView = {} },
    },
}
assert(loadfile("local-addons/TestFlight/src/modules/GUI.lua"))("TestFlight", addon)
local gui = addon.GUI
-- Startup is safe before the objective tracker modules exist.
gui:Refresh()
assert(refreshes == 1)
gui.ObjectiveTracker.RecipeTracker.module = { MarkDirty = function() recipeUpdates = recipeUpdates + 1 end }
gui.ObjectiveTracker.ReagentsTracker.module = { MarkDirty = function() reagentUpdates = reagentUpdates + 1 end }
gui:Refresh()
assert(refreshes == 2 and recipeUpdates == 1 and reagentUpdates == 1)
for _, state in ipairs({ "lockdown", "combat", "restricted", "instance" }) do
    combat = state == "lockdown"
    affectingCombat = state == "combat"
    restricted = state == "restricted"
    addon.instanceSuspended = state == "instance"
    gui:Refresh()
    gui:Refresh()
    assert(gui.refreshPending and refreshes == 2 and recipeUpdates == 1)
end
combat, affectingCombat, restricted, addon.instanceSuspended = false, false, false, false
callbacks.InstanceResumed()
assert(#timers == 1)
-- Restrictions must be checked again when the delayed callback actually runs.
combat = true
table.remove(timers, 1)()
assert(gui.refreshPending and refreshes == 2)
combat = false
assert(frames[1].events.PLAYER_REGEN_ENABLED and frames[1].events.PLAYER_ENTERING_WORLD)
frames[1].callback()
table.remove(timers, 1)()
assert(not gui.refreshPending and refreshes == 3 and recipeUpdates == 2 and reagentUpdates == 2)
frames[1].callback()
assert(#timers == 0, "Recovery events must not refresh when nothing is pending")
gui.objectiveTrackerIntegrationEnabled = false
gui:Refresh()
assert(refreshes == 4 and recipeUpdates == 2 and reagentUpdates == 2,
    "Secret-aura clients must refresh crafting UI without queuing the shared tracker")
print("TestFlight tracker refresh tests passed")
