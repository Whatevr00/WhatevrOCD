-- Feature bundle. Sections keep independent local scopes and original load order.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrFeatureDomains_options.lua
local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local domains = assert(core.FeatureDomains, "WhatevrFeatureDomains.lua must load first")
local SettingsHelpers = core.SettingsHelpers
local registeredCategories = {}
local domainControls={}
local function Remember(domain,key,row)
  domainControls[domain]=domainControls[domain] or {}
  domainControls[domain][key]=row
  return row
end

local function Header(category,text)
  return SettingsHelpers:AddHeader(category,text)
end

local function SettingID(domain,key)
  return ("WHATEVROCD_%s_%s"):format(domain,key):upper()
end

local function SetAndApply(domain, key, value)
  local previous = domains:Get(domain, key)
  domains:Set(domain, key, value)
  if domains:Apply(domain) ~= false then return end
  domains:Set(domain, key, previous)
  domains:Apply(domain)
end

local function Checkbox(category,domain,key,label,tooltip)
  local default=domains.definitions[domain].defaults[key]
  local row=SettingsHelpers:AddCheckbox(category,SettingID(domain,key),label,default,
    function() return domains:Get(domain,key)==true end,
    function(value) SetAndApply(domain, key, value == true) end,
    tooltip)
  if row and key=="enabled" then row.sectionMaster=true end
  return Remember(domain,key,row)
end

local function RegisteredSettings(category, categoryID, section)
  local definitions = {}
  for _, definition in pairs(core.generalSettings or {}) do
    if definition.settingsCategory == categoryID and definition.settingsSection == section then
      definitions[#definitions + 1] = definition
    end
  end
  table.sort(definitions, function(left, right)
    local leftOrder, rightOrder = tonumber(left.order) or 100, tonumber(right.order) or 100
    if leftOrder ~= rightOrder then return leftOrder < rightOrder end
    return (left.label or left.id) < (right.label or right.id)
  end)
  local initializers = {}
  for _, definition in ipairs(definitions) do
    initializers[#initializers + 1] = SettingsHelpers:AddCheckbox(
      category, definition.id, definition.label, definition.default,
      definition.get, definition.set, definition.tooltip
    )
  end
  return initializers
end

local function Slider(category,domain,key,label,min,max,step,tooltip)
  local row=SettingsHelpers:AddSlider(category,SettingID(domain,key),label,domains.definitions[domain].defaults[key],
    function() return domains:Get(domain,key) end,
    function(value) SetAndApply(domain, key, value) end,
    min,max,step,tooltip)
  return Remember(domain,key,row)
end

local function Dropdown(category,domain,key,label,values,tooltip)
  local container=Settings.CreateControlTextContainer()
  for _,entry in ipairs(values) do container:Add(entry.value,entry.label) end
  local setting=SettingsHelpers:RegisterProxy(category,SettingID(domain,key),Settings.VarType.String,label,domains.definitions[domain].defaults[key],
    function() return domains:Get(domain,key) end,
    function(value) SetAndApply(domain, key, value) end)
  return Remember(domain,key,Settings.CreateDropdown(category,setting,function() return container:GetData() end,tooltip)),setting
end

local function Link(child,parent,predicate)
  if child and parent and type(child.SetParentInitializer)=="function" then child:SetParentInitializer(parent,predicate) end
end

local function LinkDomain(domain)
  local controls=domainControls[domain] or {}
  local master=controls.enabled
  if not master then return end
  for key,row in pairs(controls) do
    if key~="enabled" and not row.parent then Link(row,master,function() return domains:Get(domain,"enabled")==true end) end
  end
end

local function LinkKeys(domain,parent,keys,extra)
  local controls=domainControls[domain] or {}
  for _,key in ipairs(keys) do
    Link(controls[key],controls[parent],function()
      return domains:Get(domain,parent)==true and (not extra or extra())
    end)
  end
end

local function NewCategory(root,name)
  return Settings.RegisterVerticalLayoutSubcategory(root,name)
end

local function RegisterAutomation(root)
  if registeredCategories.automation then return true end
  local category=NewCategory(root,"Automation")
  Header(category,"Groups")
  Checkbox(category,"automation","autoAcceptInvites","Auto-Accept Group Invites","Accepts incoming group invites automatically.")
  Checkbox(category,"automation","autoConfirmRoles","Auto-Confirm Role Checks","Confirms the currently selected role when a role check appears.")
  Header(category,"Quests and NPC Interaction")
  RegisteredSettings(category,"automation","Quests and NPC Interaction")
  Checkbox(category,"automation","autoGossip","Automatic Gossip Selection","Selects safe single or curated gossip choices. Hold a modifier key to bypass.")
  Header(category,"Automations")
  Checkbox(category,"automation","autoConfirmDecorPurchases","Auto-Confirm Decor Purchases","Confirms supported purchase dialogs only after verifying the item is decor.")
  Checkbox(category,"automation","autoConfirmHighCostPurchases","Auto-Confirm Expensive Vendor Purchases","Automatically accepts the confirmation after you choose an expensive item from a vendor.")
  Checkbox(category,"automation","autoConfirmTradeTimerRemoval","Auto-Confirm Loot Trade-Timer Removal","Automatically accepts the confirmation when you choose to sell an item with a remaining loot-trading timer.")
  Checkbox(category,"automation","fillDeleteConfirmation","Easy Item Destroy","Hides the DELETE field and shows item links in destruction dialogs. You still click to confirm deletion.")
  Checkbox(category,"automation","autoNeedCollectibles","Auto-Need Collectibles","Rolls Need when available on Housing and supported Miscellaneous collectibles.")
  Checkbox(category,"automation","autoConfirmBindLoot","Auto-Confirm Bind on Roll and Loot","Confirms bind-on-pickup roll and loot dialogs.")
  Header(category,"Instances")
  RegisteredSettings(category,"automation","Instances")
  local keystone=Checkbox(category,"automation","autoInsertKeystone","Automatically Insert Keystone","Inserts your carried keystone when opening the receptacle in its matching dungeon. Use the keystone window or a pull countdown to start the run.")
  local closeBags=Checkbox(category,"automation","closeBagsOnKeystone","Close Bags After Keystone Insertion","Closes your bags after keystone insertion is confirmed.")
  Link(closeBags,keystone,function() return domains:Get("automation","autoInsertKeystone") end)
  Checkbox(category,"automation","autoCombatLog","Auto-Start Combat Log in Instances","Starts logging in grouped PvE/PvP instances and stops 30 seconds after leaving.")
  Settings.RegisterAddOnCategory(category)
  registeredCategories.automation = true
  return true
end

local function RegisterBlizzardUI(root)
  if registeredCategories.blizzardUI then return true end
  local category=NewCategory(root,"Blizzard UI")
  if domains.definitions.journalLootSpecs then
    Header(category,"Dungeon Journal")
    Checkbox(category,"journalLootSpecs","enabled","Show Loot-Spec Icons","Shows specialization and class icons on Dungeon Journal loot for your class.")
  end
  if domains.definitions.shortcuts then
    Header(category,"Settings Shortcuts")
    Checkbox(category,"shortcuts","editMode","Edit Mode Commands","Adds /em, /edit and /editmode when available. Also provides /what editmode.")
    Checkbox(category,"shortcuts","quickKeybind","Quick Keybind Command","Adds /kb when available and /what keybind.")
    Checkbox(category,"shortcuts","cooldownManager","Cooldown Manager Commands","Adds /cdm and, while WeakAuras is not loaded, /wa when available. Also provides /what cdm.")
    Checkbox(category,"shortcuts","reloadUI","Reload UI Command","Adds /rl when available and /what reload. Existing command owners are preserved.")
    local pull=Checkbox(category,"shortcuts","pullTimer","Pull Countdown Command","Adds /pull when available and /what pull. Uses Blizzard's group countdown. /pull 5 starts five seconds; /pull 0 cancels.")
    local seconds=Slider(category,"shortcuts","pullSeconds","Default Pull Countdown",0,60,1,"Countdown length used when the command has no duration argument.")
    Link(seconds,pull,function() return domains:Get("shortcuts","pullTimer") end)
  end
  Header(category,"Tooltips and Messages")
  Checkbox(category,"blizzardUI","enhanceErrorText","Enhanced Objective and Error Text","Enlarges and outlines objective-completion and UI error messages.")
  Checkbox(category,"blizzardUI","hideBossBanner","Hide Boss Victory/Loot Banner","Hides Blizzard's banner after a boss kill. Loot windows and items received are unaffected. Disable EnhanceQoL's equivalent option to let WhatevrOCD control this setting.")
  Checkbox(category,"blizzardUI","hideEventToasts","Hide Event Toasts","Hides Blizzard's scenario and activity notification banners. Disable EnhanceQoL's equivalent option to let WhatevrOCD control this setting.")
  Header(category,"Quest Log")
  RegisteredSettings(category,"blizzardUI","Quest Log")
  Header(category,"Objective Tracker")
  Checkbox(category,"blizzardUI","cleanObjectiveTracker","Clean Objective Tracker Header","Hides the All Objectives title and its background, matching WilduTools' cleanup behavior.")
  Header(category,"Social")
  RegisteredSettings(category,"blizzardUI","Social")
  Header(category,"Mouse and Camera")
  RegisteredSettings(category,"blizzardUI","Mouse and Camera")
  if domains.definitions.qualityOfLife then
    Checkbox(category,"qualityOfLife","combatSelfHighlight","Combat Self-Highlight","Shows a circle and outline around your character during combat and turns them off afterward.")
    Checkbox(category,"qualityOfLife","maxCameraZoom","Maximum Camera Zoom","Allows the camera to zoom out to a distance factor of 2.6.")
    Header(category,"Weather Density")
    local weather=Checkbox(category,"qualityOfLife","weather","Weather Density")
    local density=Slider(category,"qualityOfLife","weatherDensity","Weather Density",0,3,1,"0: Off; 1: Low; 2: Medium; 3: High.")
    Link(density,weather,function() return domains:Get("qualityOfLife","weather") end)
    Header(category,"Trading Post")
    Checkbox(category,"qualityOfLife","tradingPost","Disable Preview Combat Animation","Keeps the Trading Post combat-animation checkbox unchecked by default.")
  end
  Header(category,"Auction House")
  Checkbox(category,"blizzardUI","currentExpansionAuctionHouse","Current Expansion Only: Auction House","Checks the current-expansion filter when opening the Auction House. You can change it during the visit.")
  RegisteredSettings(category,"blizzardUI","Auction House")
  Checkbox(category,"blizzardUI","currentExpansionCraftingOrders","Current Expansion Only: Crafting Orders","Checks the current-expansion filter when opening customer Crafting Orders. You can change it during the visit.")
  Header(category,"Unit Frames")
  Checkbox(category,"blizzardUI","alwaysShowAltPowerText","Always Show Alternate Power Text","Keeps encounter power text readable on player, target, focus, and boss frames.")
  Header(category,"Vendors")
  RegisteredSettings(category,"blizzardUI","Vendors")
  if domains.definitions.vendorMarkers then
    Checkbox(category,"vendorMarkers","knownCollectibles","Mark Known Vendor Collectibles","Adds a green check and dims already-learned vendor collectibles and owned decor.")
    Checkbox(category,"vendorMarkers","collectedPets","Mark Collected Vendor Pets","Adds a green check and dims vendor pets when you already own at least one.")
  end
  Header(category,"Bags and Micro Menu")
  Checkbox(category,"blizzardUI","hideBagBar","Hide Default Bag Buttons","Hides Blizzard's bag and reagent-bag buttons.")
  Header(category,"XP and Reputation")
  RegisteredSettings(category,"blizzardUI","XP and Reputation")
  local parent=Checkbox(category,"blizzardUI","customizeXPBar","Customize XP/Reputation Bar","Enables the size and scale controls below.")
  local width=Slider(category,"blizzardUI","xpBarWidth","Bar Width",300,600,1,"Width of Blizzard's status tracking bars.")
  local height=Slider(category,"blizzardUI","xpBarHeight","Bar Height",17,50,1,"Height of Blizzard's status tracking bars.")
  local scale=Slider(category,"blizzardUI","xpBarScale","Bar Scale",0.5,3,0.01,"Overall scale of Blizzard's status tracking bars.")
  Link(width,parent,function() return domains:Get("blizzardUI","customizeXPBar") end)
  Link(height,parent,function() return domains:Get("blizzardUI","customizeXPBar") end)
  Link(scale,parent,function() return domains:Get("blizzardUI","customizeXPBar") end)
  Settings.RegisterAddOnCategory(category)
  registeredCategories.blizzardUI = true
  return true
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
  if registeredCategories.combatIndicators then return true end
  local category=NewCategory(root,"HUD Indicators")
  if domains.definitions.durabilityWarning then
    Header(category,"Durability Warning")
    Checkbox(category,"durabilityWarning","enabled","Low-Durability Warning","Warns at the configured overall equipped durability percentage. Drag the preview in Blizzard Edit Mode.")
    Slider(category,"durabilityWarning","threshold","Durability Threshold",0,100,1,"Warns when overall equipped durability is at or below this percentage.")
    Checkbox(category,"durabilityWarning","blink","Blink Warning","Blinks the warning while it is visible.")
    Slider(category,"durabilityWarning","blinkRate","Blink Cycle (Seconds)",0.1,5,0.1,"Duration of one complete blink cycle in seconds.")
    Dropdown(category,"durabilityWarning","font","Durability Font",FontValues(),"Font used for the display text.")
    Slider(category,"durabilityWarning","fontSize","Durability Font Size",8,96,1,"Size of the warning text.")
    Dropdown(category,"durabilityWarning","fontFlags","Durability Font Outline",{{value="",label="None"},{value="OUTLINE",label="Outline"},{value="THICKOUTLINE",label="Thick outline"}},"Outline applied to the warning text.")
    for _,entry in ipairs({{"red","Red"},{"green","Green"},{"blue","Blue"},{"alpha","Opacity"}}) do
      Slider(category,"durabilityWarning",entry[1],"Warning Color: "..entry[2],0,1,0.01,"Adjusts this component of the warning text color.")
    end
    local anchors={}
    for _,point in ipairs({"TOPLEFT","TOP","TOPRIGHT","LEFT","CENTER","RIGHT","BOTTOMLEFT","BOTTOM","BOTTOMRIGHT"}) do anchors[#anchors+1]={value=point,label=point} end
    Dropdown(category,"durabilityWarning","point","Warning Anchor",anchors,"Anchor on the warning frame.")
    Dropdown(category,"durabilityWarning","relativePoint","Screen Anchor",anchors,"Anchor on the screen.")
    Slider(category,"durabilityWarning","x","Warning Horizontal Offset",-2000,2000,1,"Horizontal distance from the selected screen anchor.")
    Slider(category,"durabilityWarning","y","Warning Vertical Offset",-2000,2000,1,"Vertical distance from the selected screen anchor.")
    local ready=Checkbox(category,"durabilityWarning","readyCheck","Warn During Ready Checks","Shows a durability warning when a ready check starts.")
    local threshold=Slider(category,"durabilityWarning","readyThreshold","Ready-Check Durability Threshold",0,100,1,"Durability percentage that triggers a ready-check warning.")
    local duration=Slider(category,"durabilityWarning","readyDuration","Ready-Check Warning Duration",1,60,1,"How long the ready-check warning remains visible.")
    for _,child in ipairs({threshold,duration}) do Link(child,ready,function() return domains:Get("durabilityWarning","readyCheck") end) end
  end
  if domains.definitions.healerMana then
    Header(category,"Healer Mana")
    Checkbox(category,"healerMana","enabled","Show Healer Mana","Shows group healers' mana percentages. Preview and drag the display in Blizzard Edit Mode.")
    Checkbox(category,"healerMana","dungeons","Healer Mana in Dungeons","Shows healer mana while inside a dungeon.")
    Checkbox(category,"healerMana","raids","Healer Mana in Raids","Shows healer mana while inside a raid.")
    Checkbox(category,"healerMana","showName","Show Healer Names","Shows class-colored names beside mana percentages.")
    Checkbox(category,"healerMana","growUp","Grow Healer List Upward","Adds healer rows above the first row.")
    Dropdown(category,"healerMana","alignment","Healer Text Alignment",{{value="LEFT",label="Left"},{value="CENTER",label="Center"},{value="RIGHT",label="Right"}},"Horizontal alignment of the healer names and mana percentages.")
    Slider(category,"healerMana","width","Healer Row Width",54,600,1,"Width of each row when healer names are shown.")
    Dropdown(category,"healerMana","font","Healer Mana Font",FontValues(),"Font used for the display text.")
    Slider(category,"healerMana","fontSize","Healer Mana Font Size",8,64,1,"Size of the healer mana text.")
    Dropdown(category,"healerMana","fontFlags","Healer Mana Font Outline",{{value="",label="None"},{value="OUTLINE",label="Outline"},{value="THICKOUTLINE",label="Thick outline"}},"Outline applied to the healer mana text.")
    Dropdown(category,"healerMana","strata","Healer Mana Layer",{{value="LOW",label="Low"},{value="MEDIUM",label="Medium"},{value="HIGH",label="High"},{value="DIALOG",label="Dialog"}},"Drawing layer of the healer mana display.")
    for _,entry in ipairs({{"red","Red"},{"green","Green"},{"blue","Blue"},{"alpha","Opacity"}}) do Slider(category,"healerMana",entry[1],"Healer Text Color: "..entry[2],0,1,0.01,"Adjusts the mana text color; healer names retain class colors.") end
    local anchors={}
    for _,point in ipairs({"TOPLEFT","TOP","TOPRIGHT","LEFT","CENTER","RIGHT","BOTTOMLEFT","BOTTOM","BOTTOMRIGHT"}) do anchors[#anchors+1]={value=point,label=point} end
    Dropdown(category,"healerMana","point","Healer Display Anchor",anchors,"Anchor on the healer-mana display.")
    Dropdown(category,"healerMana","relativePoint","Healer Screen Anchor",anchors,"Screen point used to position the healer mana display.")
    Slider(category,"healerMana","x","Healer Horizontal Offset",-2000,2000,1,"Horizontal distance from the selected screen anchor.")
    Slider(category,"healerMana","y","Healer Vertical Offset",-2000,2000,1,"Vertical distance from the selected screen anchor.")
  end
  Header(category,"Failed Dispel Alerts")
  local alerts=Checkbox(category,"combatIndicators","failedActionAlerts","Failed Dispel Alerts","Warns when a friendly dispel does not succeed.")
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
  for _,child in ipairs({dispels,dispelSound,font,fontSize,fontFlags}) do Link(child,alerts,function() return domains:Get("combatIndicators","failedActionAlerts") end) end
  Header(category,"Spell on Cooldown")
  local cooldown=Checkbox(category,"combatIndicators","spellCooldownIndicator","Spell on Cooldown","Pulses the failed spell and its active non-GCD cooldown.")
  local zoom=Slider(category,"combatIndicators","spellCooldownZoom","Icon Zoom",0,0.5,0.01,"Crops up to 50% of the icon edges.")
  local square=Checkbox(category,"combatIndicators","spellCooldownSquare","Square Bordered Icon","Uses a square icon with a configurable black border.")
  local border=Slider(category,"combatIndicators","spellCooldownBorder","Border Size",1,6,1,"Square icon border thickness.")
  for _,child in ipairs({zoom,square,border}) do Link(child,cooldown,function() return domains:Get("combatIndicators","spellCooldownIndicator") end) end
  Header(category,"Mountable Area Indicator")
  local mount=Checkbox(category,"combatIndicators","mountableIndicator","Mountable Area Indicator","Shows an icon when the general mount ability is usable.")
  local hideMounted=Checkbox(category,"combatIndicators","mountHideWhenMounted","Hide When Mounted","Hides the indicator while mounted or in a travel form.")
  local hideCombat=Checkbox(category,"combatIndicators","mountHideInCombat","Hide in Combat","Hides the indicator while in combat.")
  Link(hideMounted,mount,function() return domains:Get("combatIndicators","mountableIndicator") end)
  Link(hideCombat,mount,function() return domains:Get("combatIndicators","mountableIndicator") end)
  Settings.RegisterAddOnCategory(category)
  registeredCategories.combatIndicators = true
  return true
end

local function RegisterMap(root)
  if registeredCategories.map then return true end
  local category=NewCategory(root,"Map")
  if domains.definitions.minimap then
    Header(category,"Minimap")
    local enabled=Checkbox(category,"minimap","enabled","Minimap")
    local children={
      Checkbox(category,"minimap","square","Square Minimap","Uses a square map and black border."),
      Checkbox(category,"minimap","mouseoverButtons","Addon Buttons on Mouseover","Shows addon buttons while the pointer is over the map or its buttons. Keeps each addon's hidden-button setting."),
      Checkbox(category,"minimap","unclamp","Allow Minimap at Screen Edges","Allows Edit Mode to position the minimap cluster at the edge of the screen."),
      Checkbox(category,"blizzardUI","hideMinimapCoordinates","Hide Minimap Coordinates","Hides Blizzard's player coordinates below the minimap."),
    }
    for _,child in ipairs(children) do Link(child,enabled,function() return domains:Get("minimap","enabled") end) end
  end
  Header(category,"Waypoints")
  local commands=Checkbox(category,"map","waypointCommands","Waypoint Commands","Adds /way, /zway, /clearway, and /cway without overwriting another addon's commands.")
  if commands then commands.keepSectionHeader=true end
  local zygor=Checkbox(category,"integrations","preferZygorWaypoints","Prefer Zygor Waypoints","Routes WhatevrOCD waypoint commands through Zygor when available.")
  Link(zygor,commands,function() return domains:Get("map","waypointCommands")==true end)
  Settings.RegisterAddOnCategory(category)
  registeredCategories.map = true
  return true
end

local function RegisterIntegrations(root)
  if registeredCategories.integrations then return true end
  local category=NewCategory(root,"Integrations")
  Header(category,"BigWigs")
  Checkbox(category,"integrations","bigWigsAbilityNameColors","Ability Name Colors","Colors BigWigs ability labels with their resolved bar colors.")
  Checkbox(category,"integrations","bigWigsEnhancedBarColors","Enhanced Default Bar Colors","Uses the first message color when an ability has no custom bar color.")
  Settings.RegisterAddOnCategory(category)
  registeredCategories.integrations = true
  return true
end

local function RegisterAudio(root)
  if registeredCategories.audio or not domains.definitions.audio then return true end
  local category=NewCategory(root,"Audio")
  local general=Header(category,"General")
  if general then general.layoutFullWidth=true end
  Checkbox(category,"audio","syncOutput","Follow System Audio Output","Follows changes to your system's default output device. Sound restarts are deferred during movies and cinematics.")
  Checkbox(category,"audio","restedEmotes","Silence Rested Emotes","Silences emotes while resting, in pet battles, and in selected social areas.")
  for _,section in ipairs({
    {"gameSounds","Game Sounds"},{"mountSounds","Mount Sounds"},
    {"dungeonSounds","Dungeon Dialogue"},{"professionSounds","Profession Sounds"},
    {"classSounds","Warlock Sounds"},{"miscSounds","Other Sounds"},
  }) do
    local key,label=unpack(section)
    if domains.definitions.audio.defaults[key]~=nil then
      Header(category,label)
      local parent=Checkbox(category,"audio",key,"Mute "..label,"Mutes the selected sound categories below.")
      for _,group in ipairs(core.LeatrixPreset.sounds) do
        local master=group.master or (group.kind=="game" and "gameSounds" or "mountSounds")
        if master==key then
          local child=Checkbox(category,"audio",group.key,group.label,"Mutes this category's sound files.")
          Link(child,parent,function() return domains:Get("audio",key) end)
        end
      end
    end
  end
  Settings.RegisterAddOnCategory(category)
  registeredCategories.audio=true
  return true
end

local function RegisterAppearance(root)
  if registeredCategories.appearance or not domains.definitions.appearance then return true end
  local category=NewCategory(root,"Appearance")
  category.layout="optionsInset"
  local parent=Checkbox(category,"appearance","removeTransforms","Remove Selected Transformations","Removes selected profession appearances and toy/holiday transformations outside combat. Fishing equipment remains visible while fishing.")
  local professions={TransAlchemy=true,TransBlacksmithing=true,TransCooking=true,TransEnchanting=true,
    TransEngineering=true,TransFishing=true,TransHerbalism=true,TransInscription=true,
    TransJewelcrafting=true,TransLeatherworking=true,TransMining=true,TransSkinning=true,TransTailoring=true}
  for _, group in ipairs(core.LeatrixPreset.transforms) do
    if not professions[group.key] then
      local child=Checkbox(category,"appearance",group.key,group.label,"Removes this transformation when it is applied.")
      Link(child,parent,function() return domains:Get("appearance","removeTransforms") end)
    end
  end
  local profession=SettingsHelpers:AddCheckbox(category,SettingID("appearance","professionEquipment"),"Profession Equipment",true,
    function()
      for key in pairs(professions) do if domains:Get("appearance",key)~=true then return false end end
      return true
    end,
    function(value)
      local previous={}
      for key in pairs(professions) do previous[key]=domains:Get("appearance",key);domains:Set("appearance",key,value==true) end
      if domains:Apply("appearance")==false then
        for key,old in pairs(previous) do domains:Set("appearance",key,old) end
        domains:Apply("appearance")
      end
    end,
    "Removes equipment appearances for all professions. Fishing equipment remains visible while fishing.")
  Link(profession,parent,function() return domains:Get("appearance","removeTransforms") end)
  Settings.RegisterAddOnCategory(category)
  registeredCategories.appearance=true
  return true
end

local function RegisterDressingRoom(root)
  if registeredCategories.dressingRoom or not domains.definitions.dressingRoom then return true end
  local category=NewCategory(root,"Dressing Room")
  local parent=Checkbox(category,"dressingRoom","enabled","Dressing Room")
  local buttons=Checkbox(category,"dressingRoom","itemButtons","Individual Item Buttons","Click a slot to remove that item from the dressing-room preview.")
  local zoom=Slider(category,"dressingRoom","zoomSpeed","Model Zoom Speed",1,10,1,"Controls how quickly the dressing-room model zooms.")
  Link(buttons,parent,function() return domains:Get("dressingRoom","enabled") end)
  Link(zoom,parent,function() return domains:Get("dressingRoom","enabled") end)
  if zoom then zoom.alignWith=buttons end
  Settings.RegisterAddOnCategory(category)
  registeredCategories.dressingRoom=true
  return true
end

local function RegisterTooltips(root)
  if registeredCategories.tooltipDetails or not domains.definitions.tooltipDetails then return true end
  local category=NewCategory(root,"Tooltips")
  local header=Header(category,"Enhance Tooltip Details")
  if header then header.layoutFullWidth=true;header.layoutColumnFlow=true;header.layoutBalancedColumns=true end
  Checkbox(category,"tooltipDetails","enabled","Enhance Tooltip Details","Enables tooltip positioning, guild styling, player details, and realm information.")
  if domains.definitions.unitTooltips then
    Checkbox(category,"unitTooltips","hidePVP","Hide PvP Text","Hides the PvP line in player tooltips.")
  end
  local colouredNames=SettingsHelpers:AddCheckbox(category,SettingID("tooltipDetails","colouredNames"),"Use Coloured Names",true,
    function()
      return domains:Get("tooltipDetails","guildColor")==true and
        (not domains.definitions.unitTooltips or domains:Get("unitTooltips","classColors")==true)
    end,
    function(value)
      local guild=domains:Get("tooltipDetails","guildColor")
      local classes=domains.definitions.unitTooltips and domains:Get("unitTooltips","classColors")
      domains:Set("tooltipDetails","guildColor",value==true)
      if domains.definitions.unitTooltips then domains:Set("unitTooltips","classColors",value==true) end
      local guildApplied=domains:Apply("tooltipDetails")
      local classesApplied=not domains.definitions.unitTooltips or domains:Apply("unitTooltips")
      if guildApplied==false or classesApplied==false then
        domains:Set("tooltipDetails","guildColor",guild)
        if domains.definitions.unitTooltips then domains:Set("unitTooltips","classColors",classes) end
        domains:Apply("tooltipDetails")
        if domains.definitions.unitTooltips then domains:Apply("unitTooltips") end
      end
    end,
    "Uses class colors for player names and class text, and the existing guild-name color for guild names.")
  Remember("tooltipDetails","colouredNames",colouredNames)
  Checkbox(category,"blizzardUI","chatLinkTooltips","Chat Link Hover Tooltips","Shows supported tooltips while hovering links in chat.")
  RegisteredSettings(category,"blizzardUI","Tooltips and Messages")
  Checkbox(category,"tooltipDetails","itemLevel","Show Player Item Level","Shows equipped average item level. Inspects nearby players outside combat, with a bounded cache and request cooldown.")
  Checkbox(category,"tooltipDetails","mythic","Show Mythic+ Information","Shows the friendly max-level player's overall Mythic+ rating. Hold Shift to show season dungeon runs.")
  Checkbox(category,"tooltipDetails","realm","Show Realm Information","Shows realm details from the bundled realm information snapshot.")
  Checkbox(category,"tooltipDetails","realmConnected","Connected Realms","Lists realms connected to the hovered realm.")
  if domains.definitions.collectionStatus then
    Header(category,"Collection Status")
    Checkbox(category,"collectionStatus","enabled","Collection Status Tooltips","Shows concise learned status for equipment appearances. Can I Mog It? supplies these tooltips while it is loaded.")
    Checkbox(category,"collectionStatus","decor","Decor Ownership","Also shows whether decor is owned, including pieces placed in a house.")
    LinkDomain("collectionStatus")
  end
  Header(category,"Group Finder")
  RegisteredSettings(category,"general","Group Finder")
  Checkbox(category,"tooltipDetails","lfgTooltip","Group Finder Realm Tooltips","Adds the selected realm details to group search tooltips.")
  Checkbox(category,"tooltipDetails","lfgFlags","Group Finder Realm Flags","Shows language and region flags on Group Finder results and applicants.")
  Settings.RegisterAddOnCategory(category)
  registeredCategories.tooltipDetails=true
  return true
end

function domains:RegisterSettings()
  if self.settingsRegistered then return true end
  if not SettingsHelpers:CanRegister(
    "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox", "RegisterAddOnCategory"
  ) then return false end
  local root=core.GetRootCategory and core:GetRootCategory()
  if not root then return false end
  RegisterAutomation(root); RegisterBlizzardUI(root); RegisterCombatIndicators(root); RegisterMap(root); RegisterIntegrations(root)
  RegisterAudio(root); RegisterAppearance(root); RegisterDressingRoom(root)
  RegisterTooltips(root)
  LinkDomain("durabilityWarning");LinkDomain("healerMana");LinkDomain("tooltipDetails")
  local tooltipControls=domainControls.tooltipDetails
  if tooltipControls then
    for _,row in pairs(tooltipControls) do
      if row.parent==tooltipControls.enabled then row.alignWith=tooltipControls.enabled end
    end
  end
  LinkKeys("durabilityWarning","blink",{"blinkRate"})
  LinkKeys("healerMana","showName",{"width"})
  LinkKeys("tooltipDetails","realm",{"realmConnected","lfgTooltip","lfgFlags"})
  self.settingsRegistered=registeredCategories.automation and registeredCategories.blizzardUI
    and registeredCategories.combatIndicators and registeredCategories.map and registeredCategories.integrations
  return self.settingsRegistered == true
end
-- END FEATURE: WhatevrFeatureDomains_options.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrGeneral.lua
-- WhatevrGeneral.lua
-- Composes the unified General Settings page from feature-owned definitions.

local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel

local SECTION_ORDER = {
  Features = 1,
  ["Auction House"] = 2,
  ["Additional Settings"] = 3,
}
local settingsRegistered = false

local function CreateBooleanSetting(category, definition)
  core.SettingsHelpers:AddCheckbox(
    category,definition.id,definition.label,definition.default,definition.get,definition.set,definition.tooltip
  )
end

local function SortedDefinitions()
  local definitions = {}
  for _, definition in pairs(core.generalSettings) do
    definitions[#definitions + 1] = definition
  end
  table.sort(definitions, function(left, right)
    local leftSection = SECTION_ORDER[left.section or "Features"] or 99
    local rightSection = SECTION_ORDER[right.section or "Features"] or 99
    if leftSection ~= rightSection then return leftSection < rightSection end
    local leftOrder, rightOrder = left.order or 100, right.order or 100
    if leftOrder ~= rightOrder then return leftOrder < rightOrder end
    return (left.label or left.id):lower() < (right.label or right.id):lower()
  end)
  return definitions
end

local function CreateSettingsPanel()
  if settingsRegistered then return true end
  if not core.SettingsHelpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox", "RegisterAddOnCategory"
    )
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return false
  end

  local rootCategory = core.GetRootCategory and core:GetRootCategory()
  if not rootCategory then return false end

  local definitions = {}
  for _, definition in ipairs(SortedDefinitions()) do
    if not definition.settingsCategory and (type(definition.visible) ~= "function" or definition.visible()) then
      definitions[#definitions + 1] = definition
    end
  end
  if #definitions == 0 then return false end

  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "General")
  local currentSection
  for _, definition in ipairs(definitions) do
    local section = definition.section or "Features"
    if section ~= currentSection then
      currentSection = section
      core.SettingsHelpers:AddHeader(category, section)
    end
    if type(definition.create) == "function" then
      definition.create(category)
    else
      CreateBooleanSetting(category, definition)
    end
  end
  Settings.RegisterAddOnCategory(category)
  settingsRegistered = true
  return true
end

local module = {
  id = "general",
  name = "General",
  defaultEnabled = true,
  showInModules = false,
  lifecyclePriority = 0,
}

function module:OnEnable()
  core:TryOptionalRegistration("settings.general", CreateSettingsPanel, 10)
end

core:RegisterModule(module.id, module)
-- END FEATURE: WhatevrGeneral.lua
  end
  InitializeFeature(...)
end
