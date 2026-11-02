local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value,message) if not value then error(message,2) end end
local H=assert(loadfile("tests/helpers/InventoryHarness.lua"))()
local core=H.core
H.addons.Leatrix_Plus=true
LeaPlusDB={KeepAudioSynced="On"}
H.domains.audio={syncOutput=true}
local login
for _,frame in ipairs(H.frames) do if frame.events.PLAYER_LOGIN then login=frame end end
Check(login,"overlap detection must listen for login")
login:Fire("OnEvent","PLAYER_LOGIN")
Check(not login.events.PLAYER_LOGIN,"login detection must run once")
H:Flush(H.now+1.9)
Check(not WhatevrOCD_FeatureOverlaps,"login check must allow addon initialization to settle")
H:Flush(H.now+0.2)
local popup=WhatevrOCD_FeatureOverlaps
Check(popup and popup:IsShown(),"enabled login conflicts must open the overlap popup")
local function HasText(fragment)
  for _,widget in ipairs(H.frames) do if widget:GetText():find(fragment,1,true) then return true end end
end
Check(HasText("Audio output sync") and HasText("KeepAudioSynced"),"popup must list the actual feature and source setting")
H.domains.audio.syncOutput=false
popup.page:Fire("OnEvent","ADDON_LOADED")
Check(HasText("No enabled feature conflicts detected."),"popup refresh must remove resolved conflicts")
popup.CloseButton:Click(); H:Flush()
Check(not popup:IsShown(),"closing the login popup must not cause it to reopen")
local category={GetID=function() return 987 end}
local root={}; local initializer; local registered=0; local opened
core.GetRootCategory=function() return root end
core.SettingsAPI={
  RegisterVerticalLayoutSubcategory=function(parent,name)
    Check(parent==root and name=="Feature Overlaps","overlaps must have a dedicated settings category")
    registered=registered+1; return category
  end,
  CreateElementInitializer=function() initializer={}; return initializer end,
  RegisterAddOnCategory=function() end,
  OpenToCategory=function(id) opened=id end,
}
core.SettingsPanel={GetLayout=function(_,value)
  Check(value==category,"overlap content must register in the correct category")
  return {AddInitializer=function(_,value) Check(value==initializer,"settings must embed the overlap list") end}
end}
Check(core.FeatureOverlaps:RegisterSettings(),"overlap settings must register")
initializer:InitFrame(CreateFrame("Frame",nil,UIParent))
Check(HasText("No enabled feature conflicts detected."),"settings must render the overlap list")
core.FeatureOverlaps:OpenSettings()
Check(opened==987 and registered==1,"opening overlaps must reuse and show its settings category")
Check(H.mutations==0 and LeaPlusDB.KeepAudioSynced=="On","overlap checks must remain read-only")
print("Whatevr overlap login tests passed")
