local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value,message) if not value then error(message,2) end end
local H=assert(loadfile("tests/helpers/InventoryHarness.lua"))()
local core=H.core
Check(#core.FeatureOverlaps:GetRows()==0,"missing addons must be harmless")
for _,frame in ipairs(H.frames) do
  if frame.events.PLAYER_LOGIN then frame:Fire("OnEvent","PLAYER_LOGIN") end
end
H:Flush(H.now+2.1)
Check(not WhatevrOCD_FeatureOverlaps,"login without enabled conflicts must not create a popup")
H.addons.Leatrix_Plus=true; H.addons.EnhanceQoL=true; H.addons.Plumber=false
LeaPlusDB={KeepAudioSynced="On",ShowReadyTimer="Off"}
EnhanceQoLDB={profiles={current={keepAudioSynced=true,autoRepair=true},other={keepAudioSynced=false}},profileKeys={["test-player"]="current"}}
PlumberDB={InstanceDifficulty=true}
H.domains.audio={syncOutput=true}
local function Find(addon,key)
  for _,row in ipairs(core.FeatureOverlaps:GetRows()) do if row.addon==addon and row.key==key then return row end end
  return nil
end
Check(Find("Leatrix_Plus","KeepAudioSynced").conflict,"loaded audio owners must be identified")
Check(Find("EnhanceQoL","keepAudioSynced").source==true,"active character profile must take precedence")
Check(not Find("Leatrix_Plus","ShowReadyTimer"),"disabled features must be hidden")
Check(not Find("Leatrix_Plus","EnhanceDressup"),"unknown settings must be hidden")
Check(not Find("Plumber","InstanceDifficulty"),"installed but unloaded sources must be hidden")
H.addons.EnhanceQoL=false; H.domains.audio.syncOutput=false
Check(not Find("Leatrix_Plus","KeepAudioSynced"),"one active owner must be hidden")
H.addons.EnhanceQoL=true
EnhanceQoLDB.profileKeys=nil; EnhanceQoLDB.profileGlobal="other"
Check(not Find("EnhanceQoL","keepAudioSynced"),"disabled features in the active global profile must be hidden")
EnhanceQoLDB.profileGlobal=nil
Check(not Find("EnhanceQoL","keepAudioSynced"),"ambiguous profiles must be hidden")
EnhanceQoLDB.profileGlobal="current"
Check(Find("Leatrix_Plus","KeepAudioSynced") and Find("EnhanceQoL","keepAudioSynced"),"two enabled external owners must conflict even when WhatevrOCD is off")
H.addons.Plumber=true
EnhanceQoLDB.profiles.current.showInstanceDifficulty=true
Check(Find("EnhanceQoL","showInstanceDifficulty") and Find("Plumber","InstanceDifficulty"),"enabled source-only conflicts must be visible")
for _,row in ipairs(core.FeatureOverlaps:GetRows()) do
  Check(row.conflict and row.loaded and row.source==true,"every returned entry must be an enabled conflict")
end
local profile=EnhanceQoLDB.profiles.current
core.CharacterSheet={Controller={active=true},db={equipmentWarnings=true}}
profile.showMissingEnchantOverlayOnCharframe=true
profile.charDisplayOptions={enchants=false}
profile.inspectDisplayOptions={enchants=true}
Check(not Find("EnhanceQoL","showMissingEnchantOverlayOnCharframe"),"overlay style and inspect-only enchants must not report a character-panel conflict")
profile.showEnchantOnCharframe=true
Check(not Find("EnhanceQoL","showMissingEnchantOverlayOnCharframe"),"modern disabled parent must override stale legacy enablement")
profile.charDisplayOptions.enchants=true
Check(Find("EnhanceQoL","showMissingEnchantOverlayOnCharframe"),"enabled character enchants and overlay must report a conflict")
profile.showMissingEnchantOverlayOnCharframe=false
profile.charEnchantDisplayMode="FULL"
Check(not Find("EnhanceQoL","showMissingEnchantOverlayOnCharframe"),"disabled missing overlay must not report a conflict")
profile.charEnchantDisplayMode="WARNING_ICON"
Check(Find("EnhanceQoL","showMissingEnchantOverlayOnCharframe"),"icon display mode must take precedence over the legacy style flag")
profile.charDisplayOptions=nil
Check(Find("EnhanceQoL","showMissingEnchantOverlayOnCharframe"),"enabled legacy character enchant display must remain supported")
profile.showEnchantOnCharframe=false
Check(not Find("EnhanceQoL","showMissingEnchantOverlayOnCharframe"),"legacy disabled parent must suppress the overlay")
Check(LeaPlusDB.KeepAudioSynced=="On" and EnhanceQoLDB.profiles.current.autoRepair==true and PlumberDB.InstanceDifficulty==true and H.mutations==0,"detection must never change external settings")
print("Whatevr feature overlap tests passed")
