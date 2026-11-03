local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local frames,callbacks=0,0
CreateFrame=function() frames=frames+1;error("TestFlight must not create the migrated reagent window") end
local addon={GUI={objectiveTrackerIntegrationEnabled=false},DB={Account={reagents=true},Char={}},RegisterCallback=function() callbacks=callbacks+1 end}
local warnings=0
function addon:Print(message) assert(message:find("Professions module",1,true));warnings=warnings+1 end
WhatevrProfsReagentTracker=nil
assert(loadfile("local-addons/TestFlight/src/gui/StandaloneTracker.lua"))("TestFlight",addon)
local bridge=addon.GUI.StandaloneTracker
assert(bridge and not bridge.frame and frames==0 and callbacks==0,"TestFlight must retain only a no-UI compatibility bridge")
bridge:Refresh();bridge:Toggle();assert(warnings==1,"missing WhatevrProfs must be handled without errors")
local refreshes,toggles=0,0
WhatevrProfsReagentTracker={QueueRefresh=function() refreshes=refreshes+1 end,Toggle=function() toggles=toggles+1 end}
bridge:Refresh();bridge:Toggle()
assert(refreshes==1 and toggles==1 and addon.DB.Account.reagents==true,"legacy calls must forward without retaining settings ownership")
local native={GUI={objectiveTrackerIntegrationEnabled=true}}
assert(loadfile("local-addons/TestFlight/src/gui/StandaloneTracker.lua"))("TestFlight",native)
assert(not native.GUI.StandaloneTracker,"native objective-tracker mode must remain untouched")
print("TestFlight reagent tracker compatibility bridge tests passed")
