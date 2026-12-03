local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value, message) assert(value, message) end
local combat, scale, hooks, modules, commands, deferred = false, 0.8, {}, {}, {}, {}
local frames = {}
local function Frame()
  local frame = { scripts={}, events={} }
  function frame:RegisterEvent(event) self.events[event] = true end
  function frame:UnregisterAllEvents() self.events = {} end
  function frame:SetScript(event, callback) self.scripts[event] = callback end
  function frame:Show() self.shown = true end
  function frame:Hide() self.shown = false end
  function frame:SetText(text) self.text = text end
  function frame:SetDefaultText(text) self.label = text end
  function frame:SetupMenu(callback) self.menu = callback end
  function frame:CreateFontString() return Frame() end
  for _, method in ipairs({ "SetSize", "SetPoint", "SetClampedToScreen", "SetFrameStrata", "SetTitle",
    "SetWidth", "SetJustifyH", "SetSpacing" }) do frame[method] = function() end end
  return frame
end
UIParent = Frame()
function UIParent:GetScale() return scale end
local setCalls = 0
function UIParent:SetScale(value)
  Check(not combat, "UIParent scale must not change during combat")
  setCalls, scale = setCalls + 1, value
  for _, callback in ipairs(hooks) do callback(self, value) end
end
CreateFrame = function(_, name, _, template)
  local frame = Frame()
  frame.template = template
  frames[#frames + 1] = frame
  if name then _G[name] = frame end
  return frame
end
hooksecurefunc = function(_, method, callback)
  Check(method == "SetScale", "Only the UIParent scale needs enforcement")
  hooks[#hooks + 1] = callback
end
InCombatLockdown = function() return combat end
GetPhysicalScreenSize = function() return 3840, 2160 end
ButtonFrameTemplate_HidePortrait = function() end
ButtonFrameTemplate_HideButtonBar = function() end
UISpecialFrames = {}
WhatevrOCDDB = {}
local core = {}
function core:RegisterDatabaseRootKey(scope, key) Check(scope == "account" and key == "tempUIScale") end
function core:RegisterModule(id, module) modules[id] = module end
function core:RegisterSlashSubcommand(command, callback) commands[command] = callback end
function core:UnregisterSlashSubcommand(command) commands[command] = nil end
function core:PruneDatabaseTable(db, allowed)
  for key in pairs(db) do if not allowed[key] then db[key] = nil end end
end
function core:Defer(key, _, callback) deferred[key] = callback end
function core:CancelDeferredOwner() deferred = {} end
local function Flush()
  local queued = deferred; deferred = {}
  for _, callback in pairs(queued) do callback() end
  Check(next(deferred) == nil, "Enforcement must not queue itself in a loop")
end
local function Near(expected) Check(math.abs(scale - expected) < 0.000001, "Unexpected UI scale") end
assert(loadfile("WhatevrTempUIScale.lua"))("WhatevrOCD", core)
local module, controller, events = modules.tempUIScale, core.TempUIScale, frames[1]
module:OnEnable()
Near(0.8)
Check(setCalls == 0 and commands.scale, "Loading must register /what scale without changing scale")
commands.scale()
Check(WhatevrOCDTempUIScalePanel.shown, "Slash command must open the panel")
local dropdown = frames[3]
local choices = {}
dropdown.menu(dropdown, { CreateRadio=function(_, label, selected, callback)
  choices[#choices + 1] = { selected=selected, select=callback, label=label }
end })
Check(#choices == 4 and choices[1].selected(), "Dropdown must offer Off and three exact scale presets")
choices[4].select()
Near(768 / 2160)
Check(WhatevrOCDDB.tempUIScale.preset == "2160", "Preset must persist across reloads")
Check(not choices[1].selected() and choices[4].selected(), "Dropdown selection must follow saved state")
UIParent:SetScale(0.9)
Flush()
Near(768 / 2160)
controller:Select(nil)
Near(0.9)
UIParent:SetScale(0.7)
Check(next(deferred) == nil, "Off must stop overriding the game's scale")
controller:Select("1440"); Near(768 / 1440)
controller:Select("1080"); Near(768 / 1080)
Check(not controller:Select("invalid"), "Invalid preset must be rejected")
combat = true
controller:Select("2160")
Near(768 / 1080)
combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED"); Flush()
Near(768 / 2160)
combat = true
module:OnDisable()
Check(events.events.PLAYER_REGEN_ENABLED and not commands.scale,
  "Disable in combat must retain only the deferred restore event")
combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED"); Flush()
Near(0.7)
Check(next(events.events) == nil, "Disabled module must clean up restore events")
module:OnEnable()
Near(768 / 2160)
Check(#hooks == 1, "Re-enabling must reuse the post-hook")
controller:Select(nil); Near(0.7)
WhatevrOCDDB.tempUIScale.preset = "bad-saved-value"
module:OnDisable(); module:OnEnable()
Near(0.7)
Check(WhatevrOCDDB.tempUIScale.preset == nil, "Invalid saved selections must not enforce a scale")

controller:Select("1440")
combat = true
controller:Select(nil)
controller:Select("2160")
Near(768 / 1440)
combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED"); Flush()
Near(768 / 2160)
controller:Select(nil)
Near(0.7)
Check(not WhatevrOCDDB.tempUIScale.preset, "Off after a deferred preset switch must restore native scale")
print("Whatevr temporary UI scale tests passed")
