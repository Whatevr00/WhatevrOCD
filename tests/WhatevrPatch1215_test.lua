local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value, message)
  if not value then error(message, 2) end
end
local function Upvalue(callback, wanted, replacement)
  for index = 1, 60 do
    local name, value = debug.getupvalue(callback, index)
    if not name then break end
    if name == wanted then
      if replacement ~= nil then debug.setupvalue(callback, index, replacement) end
      return value
    end
  end
  error("Missing upvalue: " .. wanted)
end

unpack = unpack or table.unpack
wipe = function(value) for key in pairs(value) do value[key] = nil end end
issecretvalue = function() return false end
local combat, frames, deferred = false, {}, {}
InCombatLockdown = function() return combat end
UIParent = {}
CreateFrame = function()
  local frame = {events={}}
  function frame:RegisterEvent(event) self.events[event] = true end
  function frame:RegisterUnitEvent(event) self.events[event] = true end
  function frame:UnregisterEvent(event) self.events[event] = nil end
  function frame:UnregisterAllEvents() wipe(self.events) end
  function frame:SetScript(event, callback) self[event] = callback end
  frames[#frames + 1] = frame
  return frame
end
local domains = {active=true, definitions={}, controllers={}, overrides={}}
function domains:RegisterDomain(id, _, defaults) self.definitions[id] = defaults end
function domains:RegisterController(id, controller) self.controllers[id] = controller end
function domains:Get(id, key)
  local values = self.overrides[id]
  if values and values[key] ~= nil then return values[key] end
  return self.definitions[id][key]
end
function domains:IsEnabled(id, key) return self.active and self:Get(id, key) == true end
local core = {FeatureDomains=domains}
core.IsUsableObject = function(object) return object ~= nil end
core.SafeMethod = function(object, method, ...)
  if not object or type(object[method]) ~= "function" then return false end
  return pcall(object[method], object, ...)
end
function core:RunProtected(_, _, callback) return callback() end
function core:Defer(key, _, callback) deferred[key] = callback end
function core:CancelDeferredOwner() wipe(deferred) end

-- Use the native CVar; do not hook the minimap's protected update path.
local coords, cvarWrites = "1", 0
C_CVar = {
  GetCVar=function(name) Check(name == "minimapShowPlayerCoords", "wrong coordinate CVar"); return coords end,
  SetCVar=function(name, value)
    Check(name == "minimapShowPlayerCoords", "wrong coordinate CVar")
    coords, cvarWrites = value, cvarWrites + 1
  end,
}
assert(loadfile("WhatevrBlizzardUI.lua"))("WhatevrOCD", core)
local blizzardUI = domains.controllers.blizzardUI
blizzardUI.Initialize()
Check(coords == "0", "minimap coordinates must be hidden by default")
blizzardUI.Apply()
Check(cvarWrites == 1, "unchanged coordinate preferences must not be rewritten")
domains.overrides.blizzardUI = {hideMinimapCoordinates=false}
blizzardUI.Apply()
Check(coords == "1", "turning off the hide option must restore the previous preference")
domains.overrides.blizzardUI.hideMinimapCoordinates = true
blizzardUI.Apply()
blizzardUI.Disable()
Check(coords == "1", "disabling the controller must restore native minimap coordinates")
coords = "0" -- The native CVar persists across reloads independently of the addon.
blizzardUI.Initialize()
domains.overrides.blizzardUI.hideMinimapCoordinates = false
blizzardUI.Apply()
Check(coords == "1", "the hide checkbox must be reversible after logging in with coordinates already hidden")
blizzardUI.Disable()
coords = nil
blizzardUI.Initialize()
Check(coords == nil, "older clients without the coordinate CVar must be left alone")

local blizzardFrame = frames[1]
domains.overrides.blizzardUI = {
  cleanObjectiveTracker=false, hideBossBanner=false, hideEventToasts=false, hideMinimapCoordinates=true,
}
coords = "1"
blizzardUI.Apply()
Check(coords == "0", "the sole appearance option must still be applied immediately outside combat")
combat = true
domains.overrides.blizzardUI.hideMinimapCoordinates = false
blizzardUI.Apply()
Check(coords == "0" and blizzardFrame.events.PLAYER_REGEN_ENABLED,
  "turning off the last appearance option during combat must retain its restore event")
Check(not blizzardFrame.events.ADDON_LOADED and blizzardFrame.events.AUCTION_HOUSE_SHOW,
  "pending restoration should keep the combat listener and leave unrelated events alone")
combat = false
blizzardFrame.OnEvent(blizzardFrame, "PLAYER_REGEN_ENABLED")
Check(coords == "1" and not blizzardFrame.events.PLAYER_REGEN_ENABLED,
  "combat end must restore the last appearance option and release the temporary listener")

-- Blizzard can resize the inner bars independently during a layout update.
do
  local function Region(w,h)
    return {
      w=w,h=h,scale=1,anchor="BOTTOMLEFT",
      GetWidth=function(self) return self.w end, GetHeight=function(self) return self.h end,
      GetScale=function(self) return self.scale end, SetScale=function(self,v) self.scale=v end,
      SetSize=function(self,x,y) self.w,self.h=x,y end, SetHeight=function(self,y) self.h=y end,
      GetNumPoints=function() return 1 end,
      GetPoint=function(self) return self.anchor,self.relative,self.point,self.x,self.y end,
      ClearAllPoints=function(self) self.anchor=nil end,
      SetPoint=function(self,a,r,p,x,y) self.anchor,self.relative,self.point,self.x,self.y=a,r,p,x,y end,
    }
  end
  local container,bar,fill=Region(571,17),Region(565,11),Region(0,11)
  bar:SetPoint("BOTTOMLEFT",container,"BOTTOMLEFT",1,5)
  bar.StatusBar,bar.ExhaustionLevelFillBar=Region(565,11),fill
  bar.ExhaustionTick={UpdateTickPosition=function() fill.w=bar.w*0.4 end}
  function container:GetChildren() return bar end
  function container:ResizeContainerBars() bar:SetSize(394,28); bar.StatusBar:SetSize(394,28) end
  local previousHook, hooks=hooksecurefunc,0
  hooksecurefunc=function(frame,key,callback)
    hooks=hooks+1
    local original=frame[key]
    frame[key]=function(self) original(self); callback(self) end
  end
  MainStatusTrackingBarContainer=container
  local options=domains.overrides.blizzardUI
  options.customizeXPBar,options.xpBarWidth,options.xpBarHeight=true,400,34
  blizzardUI.Apply()
  blizzardUI.Apply()
  Check(hooks==1 and bar.w==bar.StatusBar.w and bar.w<400,"XP layers must share the inner width")
  Check(bar.anchor=="BOTTOMLEFT" and bar.relative==container and bar.point=="BOTTOMLEFT"
    and bar.x==400/571 and bar.y==10,"the scaled XP bar must preserve the border's asymmetric insets")
  Check(fill.h==22 and fill.w==bar.w*0.4 and fill.anchor=="BOTTOMLEFT","rested XP must retain its native width calculation")
  container:ResizeContainerBars()
  combat=true
  deferred["blizzardUI.xpBars"]()
  deferred["blizzardUI.xpBars"]=nil
  Check(bar.h==28,"XP adjustments must wait for combat to end")
  combat=false
  blizzardFrame.OnEvent(blizzardFrame,"PLAYER_REGEN_ENABLED")
  Check(bar.h==22 and bar.StatusBar.h==22 and fill.w==bar.w*0.4 and bar.y==10 and bar.x==400/571,
    "native resize must recover custom dimensions and offsets")
  container:ResizeContainerBars()
  options.customizeXPBar=false
  blizzardUI.Apply()
  deferred["blizzardUI.xpBars"]()
  deferred["blizzardUI.xpBars"]=nil
  Check(container.w==571 and bar.anchor=="BOTTOMLEFT" and bar.x==1 and bar.y==5 and fill.h==11 and fill.w==565*0.4,
    "disable must restore native dimensions and offsets")
  MainStatusTrackingBarContainer,hooksecurefunc=nil,previousHook
end

-- Old interrupt settings cannot create an interrupt warning or subscribe to
-- opponent cast events. The remaining friendly-dispel path is still usable.
assert(loadfile("WhatevrCombatIndicators.lua"))("WhatevrOCD", core)
Check(domains.definitions.combatIndicators.failedInterruptEnabled == nil
  and domains.definitions.combatIndicators.failedInterruptSound == nil,
  "failed-interrupt settings must be retired")
domains.overrides.combatIndicators = {failedActionAlerts=true, failedInterruptEnabled=true}
local controller = domains.controllers.combatIndicators
local refreshEvents = Upvalue(controller.Initialize, "RefreshEvents")
refreshEvents()
local combatFrame = frames[#frames]
Check(not combatFrame.events.UNIT_SPELLCAST_INTERRUPTED and not combatFrame.events.UNIT_SPELLCAST_CHANNEL_STOP,
  "interrupt confirmation events must no longer be registered")
C_Spell = {GetBaseSpell=function(id) return id end}
combatFrame.OnEvent(combatFrame, "UNIT_SPELLCAST_SUCCEEDED", "player", nil, 1766)
Check(not next(deferred), "casting an interrupt must not schedule a failure alert")
combatFrame.OnEvent(combatFrame, "UNIT_SPELLCAST_SUCCEEDED", "player", nil, 527)
Check(deferred["combatIndicators.dispel.527"], "friendly dispel warnings must remain available")
wipe(deferred)

-- The standalone tracker must work with only namespaced item APIs present.
local stackSource = io.open("../WhatevrStackTracker/WhatevrStackTracker.lua", "r")
if stackSource then
stackSource:close()
SlashCmdList = {}
GetItemInfo, GetItemCount, GetItemCooldown = nil, nil, nil
local quantity = 7
C_Item = {
  GetItemInfo=function() return "Tracked item", nil, 1, nil, nil, nil, nil, nil, nil, 123 end,
  GetItemCount=function(_, includeBank) Check(includeBank, "standalone tracker must include bank counts"); return quantity end,
  GetItemCooldown=function() return 10, 30, 1 end,
}
CooldownFrame_Set = function(frame, start, duration)
  Check(not combat, "protected cooldown setter reached during combat")
  frame.start, frame.duration = start, duration
end
assert(loadfile("../WhatevrStackTracker/WhatevrStackTracker.lua"))("WhatevrStackTracker")
local updateCount = Upvalue(frames[#frames].OnEvent, "UpdateTrackedCount")
local updateVisual = Upvalue(updateCount, "UpdateButtonVisual")
local button = {
  icon={SetTexture=function(self, value) self.texture=value end},
  count={SetText=function(self, value) self.text=value end}, cooldown={},
  Show=function() end, Hide=function() end,
}
Upvalue(updateCount, "trackedItemID", 123)
Upvalue(updateVisual, "button", button)
updateCount(false)
Check(button.count.text == 7 and button.icon.texture == 123 and button.cooldown.duration == 30,
  "standalone item count, metadata, and cooldown must use modern APIs")
quantity = 9
updateCount(false)
Check(button.count.text == 9, "standalone item counts must continue updating")

-- Secure profession buttons defer cooldown writes until lockdown ends.
local addon = {}
assert(loadfile("../WhatevrItemTracker/WhatevrProfs.lua"))("WhatevrProfs", addon)
local updateItems = Upvalue(frames[#frames].OnEvent, "UpdateItemButtonVisual")
local updateItemVisual = Upvalue(updateItems, "UpdateButtonItemVisual")
local cooldown = {}
button.cooldown, button.isSecureItemButton = cooldown, true
combat = true
updateItemVisual(button, 123, 7, false)
Check(cooldown.duration == nil, "secure cooldowns must not be changed during lockdown")
combat = false
updateItemVisual(button, 123, 7, false)
Check(cooldown.duration == 30 and frames[#frames].events.PLAYER_REGEN_ENABLED,
  "cooldowns must update after combat and subscribe to the recovery event")
else
  print("Sibling addon checks skipped: standalone working copies are not present")
end

-- Test the TSM integration function with the removed global absent.
local source = assert(io.open("local-addons/TestFlight/src/modules/GUI.lua", "r")):read("*a")
local onAddonLoaded = assert(source:match("(function Self:OnAddonLoaded.-)\nAddon:RegisterCallback"))
local tabs, callbacks, positions = {}, {}, 0
local self = {}
UIParent_OnEvent = nil
ProfessionsFrame = {IsVisible=function() return true end}
UpdateUIPanelPositions = function() positions = positions + 1 end
local environment = {
  Self=self, Util={IsAddonLoadingOrLoaded=function() return true end},
  LibStub=function() return tabs end,
  hooksecurefunc=function(object, method, callback) Check(object == tabs and method == "SetSelected", "legacy UIParent hook must not be used"); tabs.callback=callback end,
  EventRegistry={RegisterFrameEventAndCallback=function(_, event, callback) callbacks[event]=callback end},
}
setmetatable(environment, {__index=_G})
setfenv(assert(loadstring(onAddonLoaded)), environment)()
self:OnAddonLoaded("TradeSkillMaster")
tabs.callback(tabs, "TSM_AH_TAB")
callbacks.AUCTION_HOUSE_SHOW()
tabs.callback(tabs, "TSM_AH_TAB")
callbacks.AUCTION_HOUSE_CLOSED()
Check(positions == 4, "TSM tab, auction open, and close callbacks must still reposition professions")
print("12.1.5 compatibility tests passed")
