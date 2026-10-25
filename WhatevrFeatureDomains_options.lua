local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel
local domains = assert(core.FeatureDomains, "WhatevrFeatureDomains.lua must load first")
local SettingsHelpers = core.SettingsHelpers
local registeredCategories = {}

local function Header(category,text)
  SettingsHelpers:AddHeader(category,text)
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
  return SettingsHelpers:AddCheckbox(category,SettingID(domain,key),label,default,
    function() return domains:Get(domain,key)==true end,
    function(value) SetAndApply(domain, key, value == true) end,
    tooltip)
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
  return SettingsHelpers:AddSlider(category,SettingID(domain,key),label,domains.definitions[domain].defaults[key],
    function() return domains:Get(domain,key) end,
    function(value) SetAndApply(domain, key, value) end,
    min,max,step,tooltip)
end

local function Dropdown(category,domain,key,label,values,tooltip)
  local container=Settings.CreateControlTextContainer()
  for _,entry in ipairs(values) do container:Add(entry.value,entry.label) end
  local setting=SettingsHelpers:RegisterProxy(category,SettingID(domain,key),Settings.VarType.String,label,domains.definitions[domain].defaults[key],
    function() return domains:Get(domain,key) end,
    function(value) SetAndApply(domain, key, value) end)
  return Settings.CreateDropdown(category,setting,function() return container:GetData() end,tooltip),setting
end

local function Link(child,parent,predicate)
  if child and parent and type(child.SetParentInitializer)=="function" then child:SetParentInitializer(parent,predicate) end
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
  Checkbox(category,"automation","autoConfirmDecorPurchases","Auto-Confirm Decor Purchases","Confirms supported purchase dialogs only after verifying the item is decor.")
  Header(category,"Loot")
  Checkbox(category,"automation","autoNeedCollectibles","Auto-Need Collectibles","Rolls Need when available on Housing and supported Miscellaneous collectibles.")
  Checkbox(category,"automation","autoConfirmBindLoot","Auto-Confirm Bind on Roll and Loot","Confirms bind-on-pickup roll and loot dialogs.")
  Header(category,"Instances")
  Checkbox(category,"automation","autoCombatLog","Auto-Start Combat Log in Instances","Starts logging in grouped PvE/PvP instances and stops 30 seconds after leaving.")
  Settings.RegisterAddOnCategory(category)
  registeredCategories.automation = true
  return true
end

local function RegisterBlizzardUI(root)
  if registeredCategories.blizzardUI then return true end
  local category=NewCategory(root,"Blizzard UI")
  Header(category,"Tooltips and Messages")
  Checkbox(category,"blizzardUI","chatLinkTooltips","Chat Link Hover Tooltips","Shows supported tooltips while hovering links in chat.")
  RegisteredSettings(category,"blizzardUI","Tooltips and Messages")
  Checkbox(category,"blizzardUI","enhanceErrorText","Enhanced Objective and Error Text","Enlarges and outlines objective-completion and UI error messages.")
  Header(category,"Quest Log")
  RegisteredSettings(category,"blizzardUI","Quest Log")
  Header(category,"Objective Tracker")
  Checkbox(category,"blizzardUI","cleanObjectiveTracker","Clean Objective Tracker Header","Hides the All Objectives title and its background, matching WilduTools' cleanup behavior.")
  Header(category,"Social")
  RegisteredSettings(category,"blizzardUI","Social")
  Header(category,"Mouse and Camera")
  RegisteredSettings(category,"blizzardUI","Mouse and Camera")
  if domains.definitions.qualityOfLife then
    Checkbox(category,"qualityOfLife","maxCameraZoom","Maximum Camera Zoom","Allows the camera to zoom out to a distance factor of 2.6.")
    Header(category,"Environment")
    local weather=Checkbox(category,"qualityOfLife","weather","Set Weather Density","Controls weather density in the world and raids.")
    local density=Slider(category,"qualityOfLife","weatherDensity","Weather Density",0,3,1,"0: Off; 1: Low; 2: Medium; 3: High.")
    Link(density,weather,function() return domains:Get("qualityOfLife","weather") end)
    Header(category,"Trading Post")
    Checkbox(category,"qualityOfLife","tradingPost","Disable Preview Combat Animation","Keeps the Trading Post combat-animation checkbox unchecked by default.")
  end
  Header(category,"Auction House")
  RegisteredSettings(category,"blizzardUI","Auction House")
  Header(category,"Unit Frames")
  Checkbox(category,"blizzardUI","alwaysShowAltPowerText","Always Show Alternate Power Text","Keeps encounter power text readable on player, target, focus, and boss frames.")
  Header(category,"Bags and Micro Menu")
  Checkbox(category,"blizzardUI","hideBagBar","Hide Default Bag Buttons","Hides Blizzard's bag and reagent-bag buttons.")
  Header(category,"Minimap")
  Checkbox(category,"blizzardUI","hideMinimapCoordinates","Hide Minimap Coordinates","Hides Blizzard's player coordinates below the minimap.")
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
  Header(category,"Utility Indicators")
  RegisteredSettings(category,"combatIndicators","Utility Indicators")
  local mount=Checkbox(category,"combatIndicators","mountableIndicator","Mountable Area Indicator","Shows an icon when the general mount ability is usable.")
  local hideMounted=Checkbox(category,"combatIndicators","mountHideWhenMounted","Hide When Mounted","Hides the indicator while mounted or in a travel form.")
  local hideCombat=Checkbox(category,"combatIndicators","mountHideInCombat","Hide in Combat","Hides the indicator while in combat.")
  Link(hideMounted,mount,function() return domains:Get("combatIndicators","mountableIndicator") end)
  Link(hideCombat,mount,function() return domains:Get("combatIndicators","mountableIndicator") end)
  Checkbox(category,"combatIndicators","preyProgressBar","Prey Progress Bar","Shows the four-stage Prey Hunt bar beneath Blizzard's active power-bar widget.")
  if core.AddSettingsSummary then core:AddSettingsSummary(category,"Mountable, Spell on Cooldown, and Failed Dispel Alerts can be positioned and scaled while Blizzard Edit Mode is open.") end
  Settings.RegisterAddOnCategory(category)
  registeredCategories.combatIndicators = true
  return true
end

local function RegisterMap(root)
  if registeredCategories.map then return true end
  local category=NewCategory(root,"Map")
  Header(category,"Waypoints")
  Checkbox(category,"map","waypointCommands","Waypoint Commands","Adds /way, /zway, /clearway, and /cway without overwriting another addon's commands.")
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
  Header(category,"Zygor")
  Checkbox(category,"integrations","preferZygorWaypoints","Prefer Zygor Waypoints","Routes WhatevrOCD waypoint commands through Zygor when available.")
  Settings.RegisterAddOnCategory(category)
  registeredCategories.integrations = true
  return true
end

local function RegisterAudio(root)
  if registeredCategories.audio or not domains.definitions.audio then return true end
  local category=NewCategory(root,"Audio")
  Header(category,"Output and Emotes")
  Checkbox(category,"audio","syncOutput","Follow System Audio Output","Follows changes to your system's default output device. Sound restarts are deferred during movies and cinematics.")
  Checkbox(category,"audio","restedEmotes","Silence Rested Emotes","Silences emotes while resting, in pet battles, and in selected social areas.")
  for _, kind in ipairs({"game", "mount"}) do
    local key=kind=="game" and "gameSounds" or "mountSounds"
    local label=kind=="game" and "Game Sounds" or "Mount Sounds"
    Header(category,label)
    local parent=Checkbox(category,"audio",key,"Mute " .. label,"Mutes the selected sound categories below.")
    for _, group in ipairs(core.LeatrixPreset.sounds) do
      if group.kind==kind then
        local child=Checkbox(category,"audio",group.key,group.label,"Mutes this category's sound files.")
        Link(child,parent,function() return domains:Get("audio",key) end)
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
  local parent=Checkbox(category,"appearance","removeTransforms","Remove Selected Transformations","Removes selected profession appearances and toy/holiday transformations outside combat. Fishing equipment remains visible while fishing.")
  for _, group in ipairs(core.LeatrixPreset.transforms) do
    local child=Checkbox(category,"appearance",group.key,group.label,"Removes this transformation when it is applied.")
    Link(child,parent,function() return domains:Get("appearance","removeTransforms") end)
  end
  Settings.RegisterAddOnCategory(category)
  registeredCategories.appearance=true
  return true
end

local function RegisterDressingRoom(root)
  if registeredCategories.dressingRoom or not domains.definitions.dressingRoom then return true end
  local category=NewCategory(root,"Dressing Room")
  local parent=Checkbox(category,"dressingRoom","enabled","Enhance Dressing Room","Adds item controls and adjusts model zoom speed in supported previews.")
  local buttons=Checkbox(category,"dressingRoom","itemButtons","Individual Item Buttons","Click a slot to remove that item from the dressing-room preview.")
  local zoom=Slider(category,"dressingRoom","zoomSpeed","Model Zoom Speed",1,10,1,"Model zoom multiplier; 3 matches the migrated 300% setting.")
  Link(buttons,parent,function() return domains:Get("dressingRoom","enabled") end)
  Link(zoom,parent,function() return domains:Get("dressingRoom","enabled") end)
  Settings.RegisterAddOnCategory(category)
  registeredCategories.dressingRoom=true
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
  self.settingsRegistered=registeredCategories.automation and registeredCategories.blizzardUI
    and registeredCategories.combatIndicators and registeredCategories.map and registeredCategories.integrations
  return self.settingsRegistered == true
end
