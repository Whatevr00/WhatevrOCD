local Source=dofile("tests/helpers/AddonSource.lua")
local NativeLoadFile=loadfile
local expected={
  "WhatevrSettings.lua",
  "WhatevrSettings_pages.lua",
  "WhatevrOCD.lua",
  "WhatevrTempUIScale.lua",
  "WhatevrMidnight.lua",
  "WhatevrCache.lua",
  "WhatevrFeatureDomains.lua",
  "WhatevrInterfaceSync.lua",
  "WhatevrActionBarProfiles.lua",
  "WhatevrMacros.lua",
  "WhatevrAutomation.lua",
  "WhatevrEasyDestroy.lua",
  "WhatevrBlizzardUI.lua",
  "WhatevrUnitTooltips.lua",
  "WhatevrTooltipRealm_data.lua",
  "WhatevrTooltipRealms.lua",
  "WhatevrTooltipDetails.lua",
  "WhatevrCollectionStatus.lua",
  "WhatevrShortcuts.lua",
  "WhatevrVendorMarkers.lua",
  "WhatevrVendorBulkBuy.lua",
  "WhatevrJournalLootSpecs.lua",
  "WhatevrCombatIndicators.lua",
  "WhatevrDurabilityWarning.lua",
  "WhatevrHealerMana.lua",
  "WhatevrMap.lua",
  "WhatevrMinimap.lua",
  "WhatevrIntegrations.lua",
  "WhatevrPresets.lua",
  "WhatevrQualityOfLife.lua",
  "WhatevrAudio.lua",
  "WhatevrAppearance.lua",
  "WhatevrDressingRoom.lua",
  "WhatevrQueueTimers.lua",
  "WhatevrGroupDeathAlerts.lua",
  "WhatevrKeystone.lua",
  "WhatevrFeatureDomains_options.lua",
  "WhatevrGeneral.lua",
  "WhatevrDarkMode.lua",
  "WhatevrDarkMode_options.lua",
  "WhatevrRightClickModifier.lua",
  "WhatevrAuctionHouse.lua",
  "WhatevrAnniversaryQuiz.lua",
  "WhatevrAutoQuest.lua",
  "WhatevrFriendNotes.lua",
  "WhatevrMasqueSkins.lua",
  "WhatevrMasqueBlizzardBars.lua",
  "WhatevrStackTracker.lua",
  "WhatevrStackTracker_options.lua",
  "WhatevrParagonReputation.lua",
  "WhatevrFavoriteContacts_store.lua",
  "WhatevrFavoriteContacts_icons.lua",
  "WhatevrFavoriteContacts_ui.lua",
  "WhatevrFavoriteContacts_integrations.lua",
  "WhatevrFavoriteContacts.lua",
  "WhatevrWorldQuests_model.lua",
  "WhatevrWorldQuests_ui.lua",
  "WhatevrWorldQuests.lua",
  "WhatevrCharSheet_model.lua",
  "WhatevrCharSheet_ui.lua",
  "WhatevrEquipmentWarnings.lua",
  "WhatevrCharSheet_integrations.lua",
  "WhatevrCharSheet.lua",
  "WhatevrCurrency_data.lua",
  "WhatevrCurrency.lua",
  "WhatevrCurrency_options.lua",
  "WhatevrDamageMeter.lua",
  "WhatevrDamageMeter_options.lua",
  "WhatevrTooltipID.lua",
  "WhatevrBankCoordinator.lua",
  "WhatevrItemOwnership.lua",
  "WhatevrGold.lua",
  "WhatevrAuctionMail.lua",
  "WhatevrInventoryManager.lua",
  "WhatevrGold_ui.lua",
  "WhatevrAuctionMail_ui.lua",
  "WhatevrAutoBankDeposit_store.lua",
  "WhatevrAutoBankDeposit_ui.lua",
  "WhatevrAutoBankDeposit.lua",
  "WhatevrRestocking_store.lua",
  "WhatevrRestocking_model.lua",
  "WhatevrRestocking_engine.lua",
  "WhatevrRestocking_ui.lua",
  "WhatevrAutoJunkLoot_store.lua",
  "WhatevrAutoJunkLoot_rules.lua",
  "WhatevrMerchantRepair.lua",
  "WhatevrAutoJunkLoot_seller.lua",
  "WhatevrAutoJunkLoot_ui.lua",
  "WhatevrAutoJunkLoot_options.lua",
  "WhatevrAutoJunkLoot.lua",
  "WhatevrFeatureOverlaps.lua",
  "WhatevrAutoPotion_data.lua",
  "WhatevrAutoPotion_store.lua",
  "WhatevrAutoPotion_macros.lua",
  "WhatevrAutoPotion_options.lua",
  "WhatevrAutoPotion.lua",
  "WhatevrAutoFlask.lua",
  "WhatevrPetReminder_model.lua",
  "WhatevrPetReminder_ui.lua",
  "WhatevrPetReminder.lua",
  "WhatevrActionBarTweaks.lua",
  "WhatevrActionBarTweaks_options.lua",
  "WhatevrProfs.lua",
  "WhatevrProfs_ProfessionTracker.lua",
  "WhatevrProfs_MoxieVendor.lua",
  "WhatevrProfs_ReagentTracker.lua",
  "WhatevrProfs_Settings.lua",
}

assert(#Source.Bundles<48,"runtime file count must be less than half of the prior 96 files")
assert(#Source.Order==#expected,"all original initialization sections must remain")
for index,name in ipairs(expected) do
  assert(Source.Order[index]==name,"initialization order changed at "..index..": "..name)
end
-- Execute the actual settings bundle, not isolated source sections.
local settingsCore={}
assert(NativeLoadFile("WhatevrSettings.lua"))("WhatevrOCD",settingsCore)
local api,panel=settingsCore.SettingsAPI,settingsCore.SettingsPanel
local root=api.RegisterVerticalLayoutCategory("WhatevrOCD")
local general=api.RegisterVerticalLayoutSubcategory(root,"General")
local setting=api.RegisterProxySetting(general,"BUNDLE_SMOKE","boolean","Example",true,function() return true end,function() end)
api.CreateCheckbox(general,setting,"Example")
assert(panel:GetDisplayPages()[1].name=="General","settings projection must initialize after its API in the same bundle")
-- An unsupported class must return only from its feature initializer.
UnitClass=function() return "Mage","MAGE" end
local claims={}
local petCore={RegisterDatabaseRootKey=function(_,scope,key) claims[key]=scope;return true end}
local petSource=Source.Read("WhatevrPetReminder.lua").."\nreturn 'bundle completed'"
assert(assert(loadstring(petSource,"@WhatevrPetReminder.lua"))("WhatevrOCD",petCore)=="bundle completed",
  "feature-level early returns must not exit the containing bundle")
assert(claims.petReminderState=="account" and not petCore.PetReminder)
-- Missing optional Masque skins must not skip the following Blizzard bridge.
LibStub=nil
local frame
CreateFrame=function()
  frame={events={}}
  function frame:RegisterEvent(event) self.events[event]=true end
  function frame:UnregisterAllEvents() self.events={} end
  function frame:SetScript(_,callback) self.callback=callback end
  return frame
end
C_AddOns={IsAddOnLoaded=function() return false end}
local masqueCore={}
assert(NativeLoadFile("WhatevrMasque.lua"))("WhatevrOCD",masqueCore)
assert(masqueCore.MasqueBlizzardBars and frame.events.PLAYER_LOGIN,
  "returning from optional skins must leave later bundled features available")
frame.callback(frame,"PLAYER_LOGIN")
assert(not next(frame.events),"the bridge must still shut down cleanly without Masque")
print("Feature bundle load-order, scope and native execution tests passed")
