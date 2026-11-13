local loadfile = dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end
wipe = function(value) for key in pairs(value) do value[key] = nil end end
-- Retail now exposes this limit through Constants rather than a global.
Constants = { MacroConsts={ MAX_ACCOUNT_MACROS=120 } }
MAX_ACCOUNT_MACROS = nil
local offset = Constants.MacroConsts.MAX_ACCOUNT_MACROS
local account, character, actions, cursor, combat, owned
local created, edits, deleted, placements, messages
local failPickup, failPlacement, failDeletion
local function Macro(name, itemID)
  return { name=name, body=("#showtooltip item:%d\n/use item:%d"):format(itemID, itemID) }
end
local function Locate(macro)
  for index, entry in ipairs(account) do if entry == macro then return index end end
  for index, entry in ipairs(character) do if entry == macro then return offset + index end end
end
local function At(index)
  return index > offset and character[index-offset] or account[index]
end
InCombatLockdown = function() return combat end
C_Item = { GetItemCount=function() return 1 end }
GetNumMacros = function() return #account, #character end
GetMacroInfo = function(index)
  local entry = At(index)
  if entry then return entry.name, 1, entry.body end
end
-- Name lookup is ambiguous when both lists contain copies. Return the last
-- match to ensure reconciliation still keeps the first account macro.
GetMacroIndexByName = function(name)
  for index = #character, 1, -1 do if character[index].name == name then return offset+index end end
  for index = #account, 1, -1 do if account[index].name == name then return index end end
  return 0
end
CreateMacro = function(name, _, body, perCharacter)
  created = created + 1
  Check(not perCharacter and #account < offset, "new macros must use available account slots")
  account[#account+1] = { name=name, body=body }
  return #account
end
EditMacro = function(index, _, _, body)
  edits = edits + 1
  At(index).body = body
  return index
end
DeleteMacro = function(index)
  if failDeletion then return end
  local entry = At(index)
  Check(entry ~= nil, "deletions must use current macro indices")
  deleted[#deleted+1] = entry
  if index > offset then table.remove(character, index-offset) else table.remove(account, index) end
  for slot, action in pairs(actions) do
    if action.type == "macro" and action.macro == entry then actions[slot] = nil end
  end
end
GetActionInfo = function(slot)
  local action = actions[slot]
  if action then return action.type, action.type == "macro" and Locate(action.macro) or action.id end
end
GetCursorInfo = function()
  if cursor then return cursor.type, cursor.macro and Locate(cursor.macro) or cursor.id end
end
PickupMacro = function(index)
  if not failPickup then cursor = { type="macro", macro=At(index) } end
end
PlaceAction = function(slot)
  if failPlacement then return end
  placements = placements + 1
  actions[slot], cursor = cursor, actions[slot]
end
ClearCursor = function() cursor = nil end

local function NewPotion(accountMacros, characterMacros, ownership)
  account, character, actions, cursor, combat, owned = accountMacros or {}, characterMacros or {}, {}, nil, false, ownership or {}
  created, edits, deleted, placements, messages = 0, 0, {}, 0, {}
  failPickup, failPlacement, failDeletion = false, false, false
  local core = {}
  function core:Print(message) messages[#messages+1] = message end
  function core:RunProtected(_, _, callback) return pcall(callback) end
  assert(loadfile("WhatevrAutoPotion_data.lua"))("WhatevrOCD", core)
  local potion = core.AutoPotion
  potion.enabled = true
  function potion:IsItemEnabled() return true end
  function potion:GetMacroOwnership(name) return owned[name] end
  function potion:SetOwnedMacroBody(name, body) owned[name] = { body=body } end
  assert(loadfile("WhatevrAutoPotion_macros.lua"))("WhatevrOCD", core)
  return potion, core
end
local function Count(name)
  local count = 0
  for _, entries in ipairs({account, character}) do
    for _, entry in ipairs(entries) do if entry.name == name then count = count + 1 end end
  end
  return count
end

local health, battle = Macro("AutoHpot", 5512), Macro("AutoBpot", 245898)
local healthCopy = { name="AutoHpot", body="#showtooltip\n/castsequence reset=combat item:271884, item:5512" }
local battleCopy = Macro("AutoBpot", 241288)
local characterHealth = { name="AutoHpot", body="#showtooltip" }
local characterBattle = Macro("AutoBpot", 241309)
local unrelated = { name="Custom", body="/say keep me" }
local potion = NewPotion({health, healthCopy, battle, battleCopy, unrelated}, {characterHealth, characterBattle}, {
  AutoHpot={body="#showtooltip"}, AutoBpot={body=battleCopy.body},
})
actions[1], actions[12] = {type="macro",macro=health}, {type="macro",macro=healthCopy}
actions[72], actions[169] = {type="macro",macro=characterHealth}, {type="macro",macro=characterBattle}
actions[180], actions[50] = {type="macro",macro=battleCopy}, {type="macro",macro=unrelated}
actions[51] = {type="spell",id=2}
potion:ReconcileMacros()
Check(Count("AutoHpot") == 1 and Count("AutoBpot") == 1 and #deleted == 4 and created == 0,
  "account and character duplicates must collapse to one macro per name")
Check(account[1] == health and account[2] == battle and account[3] == unrelated,
  "cleanup must retain the first account copies and tolerate index shifts between potion types")
Check(actions[12].macro == health and actions[72].macro == health and actions[169].macro == battle and actions[180].macro == battle,
  "visible and hidden action slots must be rebound before deleting their macros")
Check(actions[50].macro == unrelated and actions[51].type == "spell" and actions[51].id == 2,
  "unrelated macros and spells must survive cleanup")
Check(potion:GetMacroStatuses().AutoHpot.state == "ready" and potion:GetMacroStatuses().AutoBpot.state == "ready",
  "both macros must finish ready")
local previousEdits = edits
potion:ReconcileMacros()
Check(#deleted == 4 and created == 0 and placements == 4 and edits == previousEdits,
  "repeated reconciliation must not recreate, rebind, edit, or delete macros again")

health, battle = Macro("AutoHpot", 5512), Macro("AutoBpot", 245898)
healthCopy = Macro("AutoHpot", 271883)
potion = NewPotion({}, {health, healthCopy, battle})
actions[180] = {type="macro",macro=healthCopy}
potion:ReconcileMacros()
Check(#account == 0 and #character == 2 and character[1] == health and character[2] == battle and created == 0,
  "existing character-only macros must be reused rather than duplicated in the account list")
Check(actions[180].macro == health and potion:GetMacroStatuses().AutoBpot.state == "ready",
  "character-list index shifts must preserve other potion macros")

health, healthCopy, battle = Macro("AutoHpot", 5512), Macro("AutoHpot", 271883), Macro("AutoBpot", 245898)
potion = NewPotion({health, healthCopy, battle})
combat = true
potion:ReconcileMacros()
Check(#deleted == 0 and edits == 0 and placements == 0 and potion:HasPendingMacroUpdate(),
  "combat must defer all duplicate cleanup and edits")
combat = false
potion:ReconcileMacros()
Check(Count("AutoHpot") == 1 and not potion:HasPendingMacroUpdate(), "cleanup must resume after combat")

health, healthCopy, battle = Macro("AutoHpot", 5512), Macro("AutoHpot", 271883), Macro("AutoBpot", 245898)
potion = NewPotion({health, healthCopy, battle})
actions[1] = {type="macro",macro=healthCopy}
cursor = {type="item",id=123}
potion:ReconcileMacros()
Check(#deleted == 0 and placements == 0 and cursor.id == 123 and potion:HasPendingMacroUpdate(),
  "cleanup must preserve an occupied cursor and defer rebinding")
cursor = nil
potion:ReconcileMacros()
Check(Count("AutoHpot") == 1 and actions[1].macro == health and not potion:HasPendingMacroUpdate(),
  "cleanup must resume when the cursor becomes empty")

for _, customBody in ipairs({"#showtooltip item:5512\n/use item:5512\n/say custom", "#showtooltip item:999\n/use item:999"}) do
  health, healthCopy, battle = Macro("AutoHpot", 5512), {name="AutoHpot",body=customBody}, Macro("AutoBpot", 245898)
  potion = NewPotion({health, battle}, {healthCopy})
  potion:ReconcileMacros()
  Check(Count("AutoHpot") == 2 and #deleted == 0 and healthCopy.body == customBody
    and potion:GetMacroStatuses().AutoHpot.state == "conflict",
    "same-name custom macros must be preserved with a visible conflict")
  Check(potion:GetMacroStatuses().AutoBpot.state == "ready", "a conflict must not block the other potion macro")
end

for _, failure in ipairs({"pickup", "placement", "deletion"}) do
  health, healthCopy, battle = Macro("AutoHpot", 5512), Macro("AutoHpot", 271883), Macro("AutoBpot", 245898)
  potion = NewPotion({health, healthCopy, battle})
  actions[180] = {type="macro",macro=healthCopy}
  failPickup, failPlacement, failDeletion = failure == "pickup", failure == "placement", failure == "deletion"
  potion:ReconcileMacros()
  Check(Count("AutoHpot") == 2 and actions[180] and cursor == nil,
    "a failed " .. failure .. " must preserve macros and occupied action slots")
  Check(potion:GetMacroStatuses().AutoHpot.state == "error" and potion:GetMacroStatuses().AutoBpot.state == "ready",
    "failed cleanup must be reported without blocking other macros")
  failPickup, failPlacement, failDeletion = false, false, false
  potion:ReconcileMacros()
  Check(Count("AutoHpot") == 1 and actions[180].macro == health,
    "cleanup must recover after a temporary " .. failure .. " failure")
end

local full = {Macro("AutoHpot", 5512), Macro("AutoHpot", 271883), Macro("AutoBpot", 245898)}
for index = #full+1, offset do full[index] = {name="Custom"..index,body="/say keep"} end
potion = NewPotion(full)
potion:ReconcileMacros()
Check(Count("AutoHpot") == 1 and Count("AutoBpot") == 1 and created == 0 and #account == offset-1,
  "a full account macro list must still permit duplicate cleanup")

potion = NewPotion()
potion:ReconcileMacros()
Check(Count("AutoHpot") == 1 and Count("AutoBpot") == 1 and created == 2,
  "a fresh character must get exactly one new account macro for each potion type")
potion:ReconcileMacros()
Check(created == 2 and #deleted == 0, "normal reconciliations must not create additional copies")

-- Exercise the runtime event path used after a deferred cursor cleanup.
local core, frame
potion, core = NewPotion()
CreateFrame = function()
  frame = {events={}}
  function frame:RegisterEvent(event) self.events[event] = true end
  function frame:UnregisterAllEvents() wipe(self.events) end
  function frame:SetScript(event, callback) self[event] = callback end
  return frame
end
function core:RegisterModule(_, module) self.module = module end
function core:TryOptionalRegistration() end
function core:RegisterInventoryBatchListener() return true end
function potion:InitializeStore() end
local updates, pending = 0, true
function potion:ScheduleMacroUpdate() updates = updates+1 end
function potion:HasPendingMacroUpdate() return pending end
assert(loadfile("WhatevrAutoPotion.lua"))("WhatevrOCD", core)
core.module:OnEnable()
Check(frame.events.CURSOR_CHANGED, "runtime must listen for the cursor becoming available")
frame.OnEvent(frame, "CURSOR_CHANGED")
Check(updates == 1, "cursor changes must retry pending cleanup")
pending = false
frame.OnEvent(frame, "CURSOR_CHANGED")
Check(updates == 1, "ordinary cursor movement must not schedule macro scans")
print("WhatevrAutoPotion duplicate cleanup tests passed")
