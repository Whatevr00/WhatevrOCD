-- Legacy command bridge only. The reagent window and its preferences now live
-- in WhatevrProfs; TestFlight continues to provide tracked allocation data.
local _,Addon=...
local GUI=Addon.GUI
if GUI.objectiveTrackerIntegrationEnabled~=false then return end
local function Tracker() return _G.WhatevrProfsReagentTracker end
GUI.StandaloneTracker={
    Refresh=function()
        local tracker=Tracker()
        if tracker then tracker:QueueRefresh() end
    end,
    Toggle=function()
        local tracker=Tracker()
        if tracker then tracker:Toggle()
        elseif Addon.Print then Addon:Print("The reagent panel is now provided by WhatevrOCD. Enable its Professions module to use it.") end
    end,
}
