local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value, message) assert(value, message) end
local hooks, deferred, modules, commands, labels = {}, {}, {}, {}, {}
local function Frame()
  local frame = { scripts={}, events={}, shown=true }
  function frame:RegisterEvent(event) self.events[event] = true end
  function frame:UnregisterAllEvents() self.events = {} end
  function frame:SetScript(event, callback) self.scripts[event] = callback end
  function frame:HookScript(event, callback) self.scripts[event] = callback end
  function frame:Show() self.shown = true end
  function frame:Hide() self.shown = false end
  function frame:IsShown() return self.shown end
  function frame:SetText(value) self.text = value end
  function frame:SetTextColor(...) self.color = { ... } end
  function frame:SetPoint(...) self.point = { ... } end
  function frame:ClearAllPoints() self.point = nil end
  function frame:GetCenter() return self.x, 0 end
  function frame:CreateFontString(_, layer, font)
    local label = Frame()
    label.layer, label.font = layer, font
    labels[self] = label
    return label
  end
  return frame
end
local events
CreateFrame = function(kind)
  Check(kind == "Frame" and not events, "Feature must not create buttons or a selector panel")
  events = Frame()
  return events
end
hooksecurefunc = function(_, method, callback) hooks[method] = callback end
local info = { questionText="|cff00ff00Corrosive Codex|r", choiceID=123 }
C_PlayerChoice = { GetCurrentPlayerChoiceInfo=function() return info end }
local core = {}
function core:RegisterModule(id, module) modules[id] = module end
function core:RegisterSlashSubcommand(command, callback) commands[command] = callback end
function core:UnregisterSlashSubcommand(command) commands[command] = nil end
function core:Defer(key, _, callback) deferred[key] = callback end
function core:CancelDeferredOwner() deferred = {} end
local function Flush()
  local queued = deferred; deferred = {}
  for _, callback in pairs(queued) do callback() end
end
assert(loadfile("WhatevrMidnight.lua"))("WhatevrOCD", core)
local module = modules.midnight
Check(module == core.Midnight and module.name == "Midnight", "Labels must belong to the Midnight module")
module:OnEnable()
Check(commands.codex and events.events.PLAYER_CHOICE_UPDATE, "Enable before Blizzard UI loads must work")
PlayerChoiceFrame = Frame()
local card, container = Frame(), Frame()
container.x = 500
local buttonInfos = {
  { id=101, text="|A:common-icon-checkmark:16:16|a |cffffff00Ula’tek’s Gift|r", selected=true },
  { id=102, text="Insidious Venom", disabled=true },
  { id=103, text="Ophidian Maw" },
  { id=104, text="Plague of Corrosion", confirmation="Unlock this power?" },
  { id=105, text="Viperine Grasp" },
}
local buttons, wrappers = {}, {}
for index, buttonInfo in ipairs(buttonInfos) do
  local button = Frame()
  button.buttonID, button.text = buttonInfo.id, buttonInfo.text
  button.x = index == 3 and 300 or 700
  buttons[index], wrappers[index] = button, { Button=button }
end
container.buttonFramePool = { EnumerateActive=function()
  local i = 0
  return function() i = i + 1; return wrappers[i] end
end }
card.optionInfo = { header="", buttons=buttonInfos }
card.OptionButtonsContainer = container
PlayerChoiceFrame.optionFrameTemplate = "test"
PlayerChoiceFrame.optionPools = { EnumerateActiveByTemplate=function()
  local i = 0
  return function() i = i + 1; if i == 1 then return card end end
end }
events.scripts.OnEvent(nil, "ADDON_LOADED")
Flush()
Check(labels[buttons[1]].text == "ST" and labels[buttons[2]].text == "ST", "Both single-target powers must always show ST")
Check(labels[buttons[3]].text == "AoE" and labels[buttons[4]].text == "AoE", "Both area powers must always show AoE")
Check(not labels[buttons[5]], "The other eight powers must not receive labels")
Check(labels[buttons[3]].point[1] == "RIGHT" and labels[buttons[3]].point[3] == "LEFT", "Left column label must sit outside its left edge")
Check(labels[buttons[4]].point[1] == "LEFT" and labels[buttons[4]].point[3] == "RIGHT", "Right column label must sit outside its right edge")
Check(labels[buttons[1]].font == "GameFontNormalSmall", "Labels must use small UI text")
Check(buttonInfos[1].selected and buttonInfos[2].disabled and buttonInfos[4].confirmation, "Labels must preserve native selection and purchase behavior")
-- Blizzard pools reuse buttons when the menu is rebuilt or paged.
buttonInfos[1].text = "Miasma Geyser"
buttons[4].x = 300
hooks.OnPageChanged(); Flush()
Check(not labels[buttons[1]].shown, "Reused button must lose its previous power label")
Check(labels[buttons[4]].point[1] == "RIGHT", "Labels must follow updated column positions")
info = { questionText="Choose a reward" }
hooks.SetupOptions(); Flush()
for _, label in pairs(labels) do Check(not label.shown, "Other choice menus must not inherit Codex labels") end
info = { questionText="Corrosive Codex" }
hooks.SetupOptions(); Flush()
Check(labels[buttons[2]].shown, "Reopening Codex must restore labels")
events.scripts.OnEvent(nil, "PLAYER_CHOICE_CLOSE")
Check(not labels[buttons[2]].shown and next(deferred) == nil, "Close must hide labels and cancel pending refreshes")
module:OnDisable()
hooks.SetupOptions(); Flush()
Check(not labels[buttons[2]].shown and next(events.events) == nil and commands.codex == nil, "Disabled feature must remain inactive")
module:OnEnable(); Flush()
Check(labels[buttons[2]].shown, "Re-enable with an open Codex must restore labels")
print("WhatevrMidnight tests passed")
