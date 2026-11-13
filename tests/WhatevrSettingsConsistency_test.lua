local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
dofile("tests/helpers/InventoryHarness.lua")
local core={}
assert(loadfile("WhatevrSettings.lua"))("WhatevrOCD",core)
assert(loadfile("WhatevrOCD.lua"))("WhatevrOCD",core)
local api,panel=core.SettingsAPI,core.SettingsPanel
core.rootCategory=api.RegisterVerticalLayoutCategory("WhatevrOCD")
local domains={definitions={},values={}}
for _,name in ipairs({"automation","blizzardUI","combatIndicators","map","integrations"}) do
  domains.definitions[name]={defaults=setmetatable({},{__index=function() return false end})}
end
function domains:RegisterDomain(name,_,defaults) self.definitions[name]={defaults=defaults} end
function domains:RegisterController() end
function domains:Get(name,key)
  local value=self.values[name] and self.values[name][key]
  if value==nil then return self.definitions[name].defaults[key] end
  return value
end
function domains:Set(name,key,value) self.values[name]=self.values[name] or {};self.values[name][key]=value end
function domains:Apply() return true end
core.FeatureDomains=domains
for _,file in ipairs({"WhatevrCache.lua","WhatevrDurabilityWarning.lua","WhatevrHealerMana.lua","WhatevrTooltipDetails.lua","WhatevrUnitTooltips.lua","WhatevrCollectionStatus.lua"}) do
  assert(loadfile(file))("WhatevrOCD",core)
end
assert(loadfile("WhatevrFeatureDomains_options.lua"))("WhatevrOCD",core)
assert(domains:RegisterSettings())
local controls={}
local tooltipPage
local tooltipSections={}
local combatSections={}
local purchaseSection={}
for _,page in ipairs(panel.categories) do
  if page.name=="Tooltips" then tooltipPage=page end
  local section
  for _,row in ipairs(page.rows) do
    if row.kind=="header" then section=row.data.text end
    if row.data.setting then
      controls[row.data.setting.id]=row
      if page.name=="HUD Indicators" then combatSections[row.data.setting.id]=section end
      if page.name=="Tooltips" then tooltipSections[row.data.setting.id]=section end
    end
    if row.data.setting and page.name=="Automation" then purchaseSection[row.data.setting.id]=section end
    assert(not row.data.tooltip or not row.data.tooltip:lower():find("migrat"),"help text must describe behavior rather than migration history")
  end
end
local tooltipHeaders=0
for _,row in ipairs(tooltipPage.rows) do if row.kind=="header" then tooltipHeaders=tooltipHeaders+1 end end
assert(tooltipHeaders==3 and tooltipPage.rows[1].layoutFullWidth and tooltipPage.rows[1].layoutColumnFlow,
  "Tooltips must retain their column flow and add a separate collection-status section")
local function Row(domain,key) return assert(controls[("WHATEVROCD_%s_%s"):format(domain,key):upper()]) end
assert(tooltipSections.WHATEVROCD_BLIZZARDUI_CHATLINKTOOLTIPS=="Enhance Tooltip Details","chat link tooltips must live in Unit Tooltips")
assert(tooltipSections.WHATEVROCD_TOOLTIPDETAILS_COLOUREDNAMES=="Enhance Tooltip Details","guild coloring must live in the Unit Tooltips inset")
assert(tooltipSections.WHATEVROCD_TOOLTIPDETAILS_LFGTOOLTIP=="Group Finder" and tooltipSections.WHATEVROCD_TOOLTIPDETAILS_LFGFLAGS=="Group Finder",
  "Group Finder controls must share their own section")
assert(tooltipSections.WHATEVROCD_COLLECTIONSTATUS_ENABLED=="Collection Status" and tooltipSections.WHATEVROCD_COLLECTIONSTATUS_DECOR=="Collection Status",
  "collection tooltips need their own section independent of unit tooltip enhancements")
assert(Row("tooltipDetails","colouredNames").alignWith==Row("tooltipDetails","enabled"),"guild coloring must align with other top-level checkboxes")
for _,key in ipairs({"mountableIndicator","mountHideWhenMounted","mountHideInCombat"}) do
  assert(combatSections[("WHATEVROCD_COMBATINDICATORS_%s"):format(key):upper()]=="Mountable Area Indicator",
    "mount indicator and both sub-options must share their own inset")
end
local function Set(domain,key,value) Row(domain,key).data.setting:SetValue(value) end
local function Enabled(domain,key) return Row(domain,key):IsEnabled() end
Set("collectionStatus","enabled",false)
assert(not Enabled("collectionStatus","decor"),"decor ownership must follow collection tooltips")
Set("collectionStatus","enabled",true)
assert(Enabled("collectionStatus","decor"),"collection tooltip re-enablement must restore the decor control")
for _,key in ipairs({"autoConfirmDecorPurchases","autoConfirmHighCostPurchases","autoConfirmTradeTimerRemoval","fillDeleteConfirmation"}) do
  assert(purchaseSection[("WHATEVROCD_AUTOMATION_%s"):format(key):upper()]=="Automations",
    "purchase confirmations and item automation must share the Automations inset")
end
assert(Row("map","waypointCommands").keepSectionHeader,"Waypoints must retain its own inset header")
assert(Row("integrations","preferZygorWaypoints").parent==Row("map","waypointCommands"),"Zygor preference must be a child of Waypoint Commands")
Set("integrations","preferZygorWaypoints",true)
Set("map","waypointCommands",false)
assert(not Enabled("integrations","preferZygorWaypoints"),"Zygor preference must disable with waypoint commands")
assert(domains:Get("integrations","preferZygorWaypoints"),"disabling commands must preserve Zygor preference")
Set("map","waypointCommands",true)
assert(Enabled("integrations","preferZygorWaypoints"),"Zygor preference must re-enable with waypoint commands")
Set("durabilityWarning","enabled",false)
assert(not Enabled("durabilityWarning","threshold") and not Enabled("durabilityWarning","readyThreshold"),"durability children must follow the master")
Set("durabilityWarning","enabled",true);Set("durabilityWarning","readyCheck",true)
assert(Enabled("durabilityWarning","readyThreshold"),"nested ready-check controls must re-enable")
Set("durabilityWarning","blink",false)
assert(not Enabled("durabilityWarning","blinkRate"),"blink timing must follow blink toggle")
Set("healerMana","enabled",false)
assert(not Enabled("healerMana","font") and not Enabled("healerMana","raids"),"healer controls must follow their master")
Set("healerMana","enabled",true);Set("healerMana","showName",false)
assert(not Enabled("healerMana","width") and Enabled("healerMana","font"),"name-only settings must follow Show Healer Names")
assert(tooltipPage.rows[1].data.text=="Enhance Tooltip Details" and tooltipPage.rows[2]==Row("tooltipDetails","enabled"),"tooltip master must be the first option in its header group")
Set("tooltipDetails","enabled",false)
assert(not Enabled("tooltipDetails","colouredNames") and not Enabled("tooltipDetails","lfgFlags"),"tooltip master must disable all dependent sections")
assert(not controls.WHATEVROCD_UNITTOOLTIPS_HIDEFACTION and not controls.WHATEVROCD_UNITTOOLTIPS_HIDEHEALTHBAR and not controls.WHATEVROCD_TOOLTIPDETAILS_TARGET,
  "fixed faction, health bar, and target behavior must not be customizable")
Set("tooltipDetails","enabled",true);Set("tooltipDetails","colouredNames",false)
assert(not controls.WHATEVROCD_TOOLTIPDETAILS_GUILDRANK,"guild rank must not be configurable")
assert(not domains:Get("tooltipDetails","guildColor") and not domains:Get("unitTooltips","classColors"),"combined names option must disable both colors")
Set("tooltipDetails","colouredNames",true)
assert(domains:Get("tooltipDetails","guildColor") and domains:Get("unitTooltips","classColors"),"combined names option must enable both colors")
assert(not controls.WHATEVROCD_TOOLTIPDETAILS_GUILDCOLOR and not controls.WHATEVROCD_UNITTOOLTIPS_CLASSCOLORS,"separate name-color options must be removed")
for _,key in ipairs({"guildRed","guildGreen","guildBlue"}) do
  assert(not controls[("WHATEVROCD_TOOLTIPDETAILS_%s"):format(key):upper()],"guild color components must not be customizable")
end
for _,key in ipairs({"anchor","offsetX","offsetY","scale","targetColor","targetRealm"}) do
  assert(not controls[("WHATEVROCD_TOOLTIPDETAILS_%s"):format(key):upper()],"fixed tooltip offsets and scale must not be customizable")
end
for _,key in ipairs({"specialization","inspectModifier","inspectModifierKey"}) do
  assert(not controls[("WHATEVROCD_TOOLTIPDETAILS_%s"):format(key):upper()],"specialization and inspect modifier controls must be removed")
end
assert(not controls.WHATEVROCD_TOOLTIPDETAILS_MYTHICMODIFIERKEY,"Mythic modifier key must not be configurable")
assert(not controls.WHATEVROCD_TOOLTIPDETAILS_MYTHICBEST,"Show Best Run must be removed")
for _,key in ipairs({"mythicScore","mythicDungeons","mythicModifier"}) do
  assert(not controls[("WHATEVROCD_TOOLTIPDETAILS_%s"):format(key):upper()],"Mythic+ must have one settings toggle")
end
for _,key in ipairs({"realmLanguage","realmType","realmTimezone"}) do
  assert(not controls[("WHATEVROCD_TOOLTIPDETAILS_%s"):format(key):upper()],"removed realm fields must not be configurable")
end
Set("tooltipDetails","realm",false)
assert(not Enabled("tooltipDetails","lfgFlags") and not Enabled("tooltipDetails","realmConnected"),"realm child controls must follow realm display")
assert(api.TitleCaseLabel("Hide Reminder when resting")=="Hide Reminder When Resting")
assert(api.TitleCaseLabel("Top up from the bank when below target")=="Top Up From The Bank When Below Target")
local link="|cff00ff00|Hitem:5512|h[Healthstone]|h|r"
assert(api.TitleCaseLabel(link)==link and api.TitleCaseLabel("Use /pull")=="Use /pull","capitalization must preserve markup and command syntax")
assert(Row("automation","autoConfirmTradeTimerRemoval").data.setting.label=="Auto-Confirm Loot Trade-Timer Removal","confirmation labels must describe automatic acceptance")
print("Settings consistency and dependency tests passed")
