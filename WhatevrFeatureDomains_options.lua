local _, core = ...
local domains = assert(core.FeatureDomains, "WhatevrFeatureDomains.lua must load first")

local function Header(category,text)
  if not SettingsPanel or not SettingsPanel.GetLayout then return end
  local layout=SettingsPanel:GetLayout(category)
  local factory=CreateSettingsListSectionHeaderInitializer or CreateSettingsListHeaderInitializer
  if factory then layout:AddInitializer(factory(text)) end
end

local function SettingID(domain,key)
  return ("WHATEVROCD_%s_%s"):format(domain,key):upper()
end

local function Apply(domain)
  domains:Apply(domain)
end

local function Checkbox(category,domain,key,label,tooltip,onChanged)
  local default=domains.definitions[domain].defaults[key]
  local setting=Settings.RegisterProxySetting(category,SettingID(domain,key),Settings.VarType.Boolean,label,default and Settings.Default.True or Settings.Default.False,
    function() return domains:Get(domain,key)==true end,
    function(value) domains:Set(domain,key,value==true); if onChanged then onChanged(value==true) else Apply(domain) end end)
  local initializer=Settings.CreateCheckbox(category,setting,tooltip)
  return initializer,setting
end

local function RegisteredSetting(category,id)
  local definition=core.generalSettings and core.generalSettings[id]
  if not definition then return end
  local setting=Settings.RegisterProxySetting(category,definition.id,Settings.VarType.Boolean,definition.label,
    definition.default and Settings.Default.True or Settings.Default.False,definition.get,definition.set)
  return Settings.CreateCheckbox(category,setting,definition.tooltip),setting
end

local function Slider(category,domain,key,label,min,max,step,tooltip,onChanged)
  local setting=Settings.RegisterProxySetting(category,SettingID(domain,key),Settings.VarType.Number,label,domains.definitions[domain].defaults[key],
    function() return domains:Get(domain,key) end,
    function(value) domains:Set(domain,key,value); if onChanged then onChanged(value) else Apply(domain) end end)
  local initializer=Settings.CreateSlider(category,setting,Settings.CreateSliderOptions(min,max,step),tooltip)
  return initializer,setting
end

local function Dropdown(category,domain,key,label,values,tooltip,onChanged)
  local container=Settings.CreateControlTextContainer()
  for _,entry in ipairs(values) do container:Add(entry.value,entry.label) end
  local setting=Settings.RegisterProxySetting(category,SettingID(domain,key),Settings.VarType.String,label,domains.definitions[domain].defaults[key],
    function() return domains:Get(domain,key) end,
    function(value) domains:Set(domain,key,value); if onChanged then onChanged(value) else Apply(domain) end end)
  return Settings.CreateDropdown(category,setting,function() return container:GetData() end,tooltip),setting
end

local function Link(child,parent,predicate)
  if child and parent and type(child.SetParentInitializer)=="function" then child:SetParentInitializer(parent,predicate) end
end

local function NewCategory(root,name)
  return Settings.RegisterVerticalLayoutSubcategory(root,name)
end

local function RegisterAutomation(root)
  local category=NewCategory(root,"Automation")
  Header(category,"Groups")
  Checkbox(category,"automation","autoAcceptInvites","Auto-Accept Group Invites","Accepts incoming group invites automatically.")
  Checkbox(category,"automation","autoConfirmRoles","Auto-Confirm Role Checks","Confirms the currently selected role when a role check appears.")
  Header(category,"Quests and NPC Interaction")
  RegisteredSetting(category,"WHATEVROCD_AUTO_QUEST")
  Checkbox(category,"automation","autoGossip","Automatic Gossip Selection","Selects safe single or curated gossip choices. Hold a modifier key to bypass.")
  Checkbox(category,"automation","autoConfirmDecorPurchases","Auto-Confirm Decor Purchases","Confirms supported purchase dialogs only after verifying the item is decor.")
  Header(category,"Loot")
  Checkbox(category,"automation","autoNeedCollectibles","Auto-Need Collectibles","Rolls Need when available on Housing and supported Miscellaneous collectibles.")
  Checkbox(category,"automation","autoConfirmBindLoot","Auto-Confirm Bind on Roll and Loot","Confirms bind-on-pickup roll and loot dialogs.")
  Header(category,"Instances")
  Checkbox(category,"automation","autoCombatLog","Auto-Start Combat Log in Instances","Starts logging in grouped PvE/PvP instances and stops 30 seconds after leaving.")
  Settings.RegisterAddOnCategory(category)
end

local function RegisterBlizzardUI(root)
  local category=NewCategory(root,"Blizzard UI")
  Header(category,"Tooltips and Messages")
  Checkbox(category,"blizzardUI","chatLinkTooltips","Chat Link Hover Tooltips","Shows supported tooltips while hovering links in chat.")
  RegisteredSetting(category,"WHATEVROCD_MODULE_TOOLTIPID")
  Checkbox(category,"blizzardUI","enhanceErrorText","Enhanced Objective and Error Text","Enlarges and outlines objective-completion and UI error messages.")
  Header(category,"Quest Log")
  RegisteredSetting(category,"WHATEVROCD_FEATURE_WORLDQUESTSINQUESTLOG")
  Header(category,"Objective Tracker")
  Checkbox(category,"blizzardUI","cleanObjectiveTracker","Clean Objective Tracker Header","Hides the default title and background while preserving their original state.")
  Header(category,"Social")
  RegisteredSetting(category,"WHATEVROCD_FEATURE_USEFRIENDNOTESASNAMES")
  Header(category,"Mouse and Camera")
  RegisteredSetting(category,"WHATEVROCD_FEATURE_RIGHTCLICKMODIFIER")
  Header(category,"Auction House")
  RegisteredSetting(category,"WHATEVROCD_AUCTION_SHOW_OWNED_TOTALS")
  Header(category,"Unit Frames")
  Checkbox(category,"blizzardUI","alwaysShowAltPowerText","Always Show Alternate Power Text","Keeps encounter power text readable on player, target, focus, and boss frames.")
  Header(category,"Bags and Micro Menu")
  Checkbox(category,"blizzardUI","hideBagBar","Hide Default Bag Buttons","Hides Blizzard's bag and reagent-bag buttons.")
  Header(category,"XP and Reputation")
  RegisteredSetting(category,"WHATEVROCD_FEATURE_PARAGONREPUTATION")
  local parent=Checkbox(category,"blizzardUI","customizeXPBar","Customize XP/Reputation Bar","Enables the size and scale controls below.")
  local width=Slider(category,"blizzardUI","xpBarWidth","Bar Width",300,600,1,"Width of Blizzard's status tracking bars.")
  local height=Slider(category,"blizzardUI","xpBarHeight","Bar Height",17,50,1,"Height of Blizzard's status tracking bars.")
  local scale=Slider(category,"blizzardUI","xpBarScale","Bar Scale",0.5,3,0.01,"Overall scale of Blizzard's status tracking bars.")
  Link(width,parent,function() return domains:Get("blizzardUI","customizeXPBar") end)
  Link(height,parent,function() return domains:Get("blizzardUI","customizeXPBar") end)
  Link(scale,parent,function() return domains:Get("blizzardUI","customizeXPBar") end)
  Settings.RegisterAddOnCategory(category)
end

local function SoundValues()
  local values={{value="",label="None"},{value="Raid Warning",label="Raid Warning"},{value="Ready Check",label="Ready Check"}}
  local lsm=_G.LibStub and LibStub("LibSharedMedia-3.0",true)
  if lsm then for _,name in ipairs(lsm:List("sound") or {}) do values[#values+1]={value=name,label=name} end end
  return values
end

local function FontValues()
  local values={{value="Friz Quadrata TT",label="Friz Quadrata TT"}}
  local seen={ ["Friz Quadrata TT"]=true }
  local lsm=_G.LibStub and LibStub("LibSharedMedia-3.0",true)
  if lsm then for _,name in ipairs(lsm:List("font") or {}) do if not seen[name] then seen[name]=true; values[#values+1]={value=name,label=name} end end end
  return values
end

local function RegisterCombatIndicators(root)
  local category=NewCategory(root,"HUD Indicators")
  Header(category,"Failed Action Alerts")
  local alerts=Checkbox(category,"combatIndicators","failedActionAlerts","Failed Action Alerts","Warns when an interrupt or friendly dispel does not succeed.")
  local interrupts=Checkbox(category,"combatIndicators","failedInterruptEnabled","Failed Interrupt","Shows the failed-interrupt warning.")
  local interruptSound=Dropdown(category,"combatIndicators","failedInterruptSound","Interrupt Sound",SoundValues(),"Optional Master-channel warning sound.")
  local dispels=Checkbox(category,"combatIndicators","failedDispelEnabled","Failed Dispel","Shows the failed-dispel warning.")
  local dispelSound=Dropdown(category,"combatIndicators","failedDispelSound","Dispel Sound",SoundValues(),"Optional Master-channel warning sound.")
  local font=Dropdown(category,"combatIndicators","alertFontName","Alert Font",FontValues(),"Font used by failed action alerts.")
  local fontSize=Slider(category,"combatIndicators","alertFontSize","Alert Font Size",8,64,1,"Size of failed action alert text.")
  local fontFlags=Dropdown(category,"combatIndicators","alertFontFlags","Alert Font Outline",{
    {value="",label="None"},{value="MONOCHROME",label="Monochrome"},{value="OUTLINE",label="Outline"},
    {value="THICKOUTLINE",label="Thick Outline"},{value="SLUG",label="Slug"},
    {value="MONOCHROME,OUTLINE",label="Monochrome + Outline"},
    {value="MONOCHROME,THICKOUTLINE",label="Monochrome + Thick Outline"},
    {value="MONOCHROME,SLUG",label="Monochrome + Slug"},
  },"Outline style used by failed action alert text.")
  for _,child in ipairs({interrupts,interruptSound,dispels,dispelSound,font,fontSize,fontFlags}) do Link(child,alerts,function() return domains:Get("combatIndicators","failedActionAlerts") end) end
  Header(category,"Spell on Cooldown")
  local cooldown=Checkbox(category,"combatIndicators","spellCooldownIndicator","Spell on Cooldown","Pulses the failed spell and its active non-GCD cooldown.")
  local zoom=Slider(category,"combatIndicators","spellCooldownZoom","Icon Zoom",0,0.5,0.01,"Crops up to 50% of the icon edges.")
  local square=Checkbox(category,"combatIndicators","spellCooldownSquare","Square Bordered Icon","Uses a square icon with a configurable black border.")
  local border=Slider(category,"combatIndicators","spellCooldownBorder","Border Size",1,6,1,"Square icon border thickness.")
  for _,child in ipairs({zoom,square,border}) do Link(child,cooldown,function() return domains:Get("combatIndicators","spellCooldownIndicator") end) end
  Header(category,"Cast Bar")
  Checkbox(category,"blizzardUI","channelTicks","Show Channel Tick Markers","Shows talent-aware periodic effect boundaries for supported channeled spells.")
  Header(category,"Utility Indicators")
  local mount=Checkbox(category,"combatIndicators","mountableIndicator","Mountable Area Indicator","Shows an icon when the general mount ability is usable.")
  local hideMounted=Checkbox(category,"combatIndicators","mountHideWhenMounted","Hide When Mounted","Hides the indicator while mounted or in a travel form.")
  local hideCombat=Checkbox(category,"combatIndicators","mountHideInCombat","Hide in Combat","Hides the indicator while in combat.")
  Link(hideMounted,mount,function() return domains:Get("combatIndicators","mountableIndicator") end)
  Link(hideCombat,mount,function() return domains:Get("combatIndicators","mountableIndicator") end)
  Checkbox(category,"combatIndicators","preyProgressBar","Prey Progress Bar","Shows the four-stage Prey Hunt bar beneath Blizzard's active power-bar widget.")
  if core.AddSettingsSummary then core:AddSettingsSummary(category,"Mountable, Spell on Cooldown, and Failed Action Alerts can be positioned and scaled while Blizzard Edit Mode is open.") end
  Settings.RegisterAddOnCategory(category)
end

local function RegisterMap(root)
  local category=NewCategory(root,"Map")
  Header(category,"Waypoints")
  Checkbox(category,"map","waypointCommands","Waypoint Commands","Adds /way, /zway, /clearway, and /cway without overwriting another addon's commands.")
  Header(category,"World Map")
  Checkbox(category,"map","worldQuestRewardIcons","World Quest Reward Icons","Replaces supported World Quest pins with their primary reward texture.")
  Header(category,"Battlefield Map")
  local enhanced=Checkbox(category,"map","enhancedBattlefieldMap","Enhanced Battlefield Map","Adds standard World Map providers, quest pins, optional HandyNotes pins, click navigation, and scaling.",function(value)
    Apply("map"); if not value and StaticPopup_Show then StaticPopup_Show("CONFIG_RL") end
  end)
  local scale=Slider(category,"map","battlefieldMapScale","Battlefield Map Scale",1,2.5,0.1,"Scale applied to the Shift+M Battlefield Map.")
  Link(scale,enhanced,function() return domains:Get("map","enhancedBattlefieldMap") end)
  Settings.RegisterAddOnCategory(category)
end

local function RegisterIntegrations(root)
  local category=NewCategory(root,"Integrations")
  Header(category,"BigWigs")
  Checkbox(category,"integrations","bigWigsAbilityNameColors","Ability Name Colors","Colors BigWigs ability labels with their resolved bar colors.")
  Checkbox(category,"integrations","bigWigsEnhancedBarColors","Enhanced Default Bar Colors","Uses the first message color when an ability has no custom bar color.")
  Header(category,"Zygor")
  Checkbox(category,"integrations","preferZygorWaypoints","Prefer Zygor Waypoints","Routes WhatevrOCD waypoint commands through Zygor when available.")
  Settings.RegisterAddOnCategory(category)
end

function domains:RegisterSettings()
  if self.settingsRegistered or not Settings or not Settings.RegisterVerticalLayoutSubcategory or not Settings.RegisterProxySetting or not Settings.CreateCheckbox then return end
  local root=core.GetRootCategory and core:GetRootCategory()
  if not root then return end
  self.settingsRegistered=true
  RegisterAutomation(root); RegisterBlizzardUI(root); RegisterCombatIndicators(root); RegisterMap(root); RegisterIntegrations(root)
end
