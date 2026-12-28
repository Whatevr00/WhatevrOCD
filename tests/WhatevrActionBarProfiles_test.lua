local function Check(value, message) assert(value, message) end
local function Copy(value)
  if type(value) ~= "table" then return value end
  local result = {}; for key, child in pairs(value) do result[key] = Copy(child) end; return result
end
local function Count(value) local n = 0; for _ in pairs(value) do n = n + 1 end; return n end
local player, specID, combat, cursor = "main", 250, false, nil
local slots, timers, frames, settings, summaries = {}, {}, {}, {}, {}
local buttons = {}
local buttonEnabled = {}
local shownPopup
StaticPopupDialogs = {}
StaticPopup_Show = function(which, message, _, data)
  shownPopup = { which = which, data = data, message = message }
  return shownPopup
end
StaticPopup_Hide = function(which)
  if shownPopup and shownPopup.which == which then
    local popup = shownPopup; shownPopup = nil
    local callback = StaticPopupDialogs[which].OnHide
    if callback then callback(popup, popup.data) end
  end
end
local function ChoosePopup(choice)
  Check(shownPopup, "a confirmation dialog must be open")
  local popup = shownPopup; shownPopup = nil
  local info = StaticPopupDialogs[popup.which]
  local callback = choice == "replace" and info.OnAlt or (choice == "keep" or choice == "clear") and info.OnAccept or info.OnCancel
  Check(type(callback) == "function", "the requested popup choice must be available")
  callback(popup, popup.data)
end
local accountMacros = { [1] = { name = "Interrupt", body = "/cast Mind Freeze", icon = 1 },
  [2] = { name = "Shared", body = "/say shared", icon = 2 } }
local characters = {
  main = { macros = { [121] = { name = "ZZMain", body = "/say personal", icon = 3 } }, selected = 1,
    bindings = { ["0:F"] = "OLDALT", ["1:R"] = "HOUSING" }, db = {} },
  alt = { macros = {}, selected = 1, bindings = { ["0:G"] = "OLDALT" }, db = {} },
  other = { macros = {}, selected = 2, bindings = {}, db = {} },
}
local accountBindings = { ["0:1"] = "ACTIONBUTTON1", ["0:SHIFT-1"] = "ACTIONBUTTON1",
  ["0:PAD1"] = "ACTIONBUTTON1", ["0:F"] = "MACRO 1", ["1:R"] = "HOUSING" }
local activeBindings = accountBindings
local creationCount, mutations, bindingWrites, clock, macroCopies = 0, 0, 0, 100, 0
local failRead, failPlace, failBinding, failSave, failCreate, failDelete, vehicle, secretRead
local macroDeletions = 0
local addons = {}
local known = { [100] = true, [101] = true, [102] = true, [103] = true }
local petAvailable, petBook, petBookPickups, lastPetBookIndex, petBarMutations = false, {}, 0, nil, 0
local errors = {}
WhatevrOCDDB, WhatevrOCDCharDB = {}, characters.main.db
issecretvalue = function(value) return type(value) == "table" and value.secret == true end
UnitGUID = function() return "Player-" .. player end
UnitClass = function() return "Death Knight", "DEATHKNIGHT", 6 end
UnitFullName = function() return player, "Realm" end
GetRealmName = function() return "Realm" end
GetSpecialization = function() return specID == 250 and 1 or specID == 251 and 2 or 3 end
GetSpecializationInfo = function(index) return 249 + index, ({ "Blood", "Frost", "Unholy" })[index], "", 135769 + index end
C_SpecializationInfo = { GetNumSpecializationsForClassID = function() return 3 end }
GetSpecializationInfoForClassID = function(_, index) return GetSpecializationInfo(index) end
date = function(format, stamp)
  Check(format == "%b %d %H:%M" and type(stamp) == "number", "status must format the backup timestamp as month, day, hour and minute")
  return "Nov 07 14:" .. string.format("%02d", stamp % 60)
end
GetBuildInfo = function() return "12.1.5", "12345" end
IsLoggedIn = function() return true end
InCombatLockdown = function() return combat end
HasVehicleActionBar = function() return vehicle end
time = function() clock = clock + 1; return clock end
GetCurrentBindingSet = function() return characters[player].selected end
C_AddOns = { IsAddOnLoaded = function(name) return addons[name] == true end }
C_ActionBar = { GetOverrideBarIndex = function() return 11 end,
  GetVehicleBarIndex = function() return 12 end, GetTempShapeshiftBarIndex = function() return 20 end }
C_ActionBar.HasAction = function(slot) return slots[slot] ~= nil and slots[slot].hasAction ~= false end
C_KeyBindings = { GetBindingContextForAction = function(command) return command == "HOUSING" and 1 or 0 end }
local function Emit(event, ...)
  for _, frame in ipairs(frames) do if frame.events[event] then frame.callback(frame, event, ...) end end
end
CreateFrame = function()
  local frame = { events = {} }
  function frame:RegisterEvent(event) self.events[event] = true end
  function frame:UnregisterAllEvents() self.events = {} end
  function frame:SetScript(_, callback) self.callback = callback end
  frames[#frames + 1] = frame
  return frame
end
GetMacroInfo = function(index)
  local macro = index <= 120 and accountMacros[index] or characters[player].macros[index]
  if macro then return macro.name, macro.icon, macro.body end
end
GetActionInfo = function(slot)
  if failRead == slot then error("unreadable action") end
  if secretRead == slot then return { secret = true } end
  local action = slots[slot]
  if action then return action.kind, action.reportedID or action.id, action.subtype end
end
GetActionText = function(slot)
  local action = slots[slot]
  return action and GetMacroInfo(action.id)
end
GetCursorInfo = function() if cursor then return cursor.kind, cursor.id end end
ClearCursor = function() cursor = nil; Emit("CURSOR_CHANGED") end
PickupAction = function(slot, ignoreActionRemoval)
  if ignoreActionRemoval then
    macroCopies = macroCopies + 1
    cursor = slots[slot] and not slots[slot].emptyMacro and Copy(slots[slot]) or nil
    -- Reading a dynamic macro can normalize its displayed spell/item info
    -- without changing the macro bound to the slot.
    if slots[slot] and slots[slot].normalize then
      slots[slot].reportedID, slots[slot].subtype = nil, nil
      slots[slot].normalize = nil
    end
    Emit("CURSOR_CHANGED")
    return
  end
  cursor = slots[slot]; slots[slot] = nil; mutations = mutations + 1
  Emit("ACTIONBAR_SLOT_CHANGED", slot)
end
PlaceAction = function(slot)
  if failPlace then failPlace = false; error("injected placement failure") end
  slots[slot], cursor = cursor, slots[slot]; mutations = mutations + 1
  Emit("ACTIONBAR_SLOT_CHANGED", slot)
end
PickupMacro = function(index)
  if GetMacroInfo(index) then cursor = { kind = "macro", id = index } end
end
C_Spell = { PickupSpell = function(id) if known[id] then cursor = { kind = "spell", id = id } end end }
C_Item = { PickupItem = function(id) if id == 500 or id == 600 then cursor = { kind = "item", id = id } end end }
Enum = { SpellBookSpellBank = { Player = 0, Pet = 1 } }
C_SpellBook = {
  HasPetSpells = function() if petAvailable then return #petBook end end,
  GetSpellBookItemInfo = function(index, bank)
    Check(bank == Enum.SpellBookSpellBank.Pet, "pet lookup must use the pet spellbook")
    if petAvailable then return petBook[index] end
  end,
  PickupSpellBookItem = function(index, bank)
    Check(bank == Enum.SpellBookSpellBank.Pet, "pet pickup must use the pet spellbook")
    if petAvailable and petBook[index] then
      petBookPickups, lastPetBookIndex = petBookPickups + 1, index
      cursor = { kind = "spell", id = petBook[index].actionID, subtype = "pet" }
    end
  end,
}
PickupPetAction = function() petBarMutations = petBarMutations + 1; error("player-bar restoration must not move pet-bar buttons") end
CreateMacro = function(name, icon, body, perCharacter)
  creationCount = creationCount + 1
  if failCreate then error("injected macro creation failure") end
  local store, first, limit = accountMacros, 1, 120
  if perCharacter then store, first, limit = characters[player].macros, 121, 30 end
  if Count(store) >= limit then return nil end
  -- Real macro indices can move when the macro collection changes.
  local macros = {}; for _, macro in pairs(store) do macros[#macros + 1] = macro end
  macros[#macros + 1] = { name = name, icon = icon, body = body }
  table.sort(macros, function(a, b) return a.name < b.name end)
  for id in pairs(store) do store[id] = nil end
  local result
  for index, macro in ipairs(macros) do store[first + index - 1] = macro; if macro.name == name then result = first + index - 1 end end
  Emit("UPDATE_MACROS")
  return result
end
DeleteMacro = function(id)
  Check(id > 120 and id <= 150, "replacement must never delete an account macro")
  if failDelete then error("injected macro deletion failure") end
  if not characters[player].macros[id] then return end
  macroDeletions = macroDeletions + 1
  characters[player].macros[id] = nil
  for index = id + 1, 150 do characters[player].macros[index - 1], characters[player].macros[index] = characters[player].macros[index], nil end
  for slot, action in pairs(slots) do
    if action.kind == "macro" and action.id == id then slots[slot] = nil
    elseif action.kind == "macro" and action.id > id then action.id = action.id - 1 end
  end
  Emit("UPDATE_MACROS")
end
local function Commands()
  local commands = { ACTIONBUTTON1 = true, HOUSING = true, OLDALT = true }
  for _, command in pairs(activeBindings) do commands[command] = true end
  local ordered = {}; for command in pairs(commands) do ordered[#ordered + 1] = command end; table.sort(ordered)
  return ordered
end
GetNumBindings = function() return #Commands() end
GetBinding = function(index, includeGamepad)
  Check(includeGamepad == true, "capture must include gamepad bindings")
  local command = Commands()[index]
  local keys = {}
  for token, candidate in pairs(activeBindings) do
    if candidate == command then keys[#keys + 1] = token:match("^%d+:(.+)$") end
  end
  table.sort(keys)
  return command, "Category", unpack(keys)
end
LoadBindings = function(which)
  characters[player].selected = which
  activeBindings = which == 1 and accountBindings or characters[player].bindings
  Emit("UPDATE_BINDINGS")
end
SetBinding = function(key, command, context)
  Check(GetCurrentBindingSet() == 2, "the module must never write account-wide keybinds")
  bindingWrites = bindingWrites + 1
  if failBinding then return nil end
  activeBindings[(context or 0) .. ":" .. key] = command
  Emit("UPDATE_BINDINGS")
  return true
end
SaveBindings = function(which)
  Check(which == 2, "only character bindings may be saved")
  if failSave then return false end
  characters[player].selected = which
  Emit("UPDATE_BINDINGS")
end
local core = { modules = {}, slash = {}, AutoPotion = nil,
  SettingsAPI = { RegisterVerticalLayoutSubcategory = function(_, name) return { name = name } end, RegisterAddOnCategory = function() end } }
function core:RegisterDatabaseRootKey(scope, key) Check(key == "actionBarProfiles", "storage root must be registered") end
function core:RegisterModule(id, module) self.modules[id] = module end
function core:RegisterSlashSubcommand(command, callback) self.slash[command] = callback end
function core:Defer(key, delay, callback, owner) timers[key] = { callback = callback, owner = owner } end
function core:CancelDeferredOwner(owner) for key, timer in pairs(timers) do if timer.owner == owner then timers[key] = nil end end end
function core:TryOptionalRegistration(_, callback) callback() end
function core:GetRootCategory() return {} end
function core:AddSettingsSummary(_, text) summaries[#summaries + 1] = text end
function core:Print() end
function core:PrintWarning(message) errors[#errors + 1] = message end
core.SettingsHelpers = {}
function core.SettingsHelpers:AddHeader(category, label) Check(category.name == "Action Bars", "settings must use the existing Action Bars page") end
function core.SettingsHelpers:AddCheckbox(_, id, label, _, get, set)
  local row = { get = get, set = set, label = label }
  settings[id] = row
  return row
end
function core.SettingsHelpers:AddCheckboxRow(_, entries)
  local row = { entries = entries }
  function row:SetParentInitializer(parent, predicate) self.parent, self.predicate = parent, predicate end
  function row:IsEnabled() return not self.predicate or self.predicate() == true end
  for _, entry in ipairs(entries) do settings[entry.id] = { get = entry.get, set = entry.set, label = entry.label, group = row } end
  return row
end
function core.SettingsHelpers:AddButtonRow(_, data)
  Check(type(data.leftCallback) == "function", "buttons must have callbacks")
  buttons[data.leftText], buttonEnabled[data.leftText] = data.leftCallback, data.leftEnabled
  if data.rightText then buttons[data.rightText], buttonEnabled[data.rightText] = data.rightCallback, data.rightEnabled end
end
local function Flush()
  for iteration = 1, 20 do
    local pending = timers; timers = {}
    if not next(pending) then return end
    for _, timer in pairs(pending) do timer.callback() end
  end
  error("unexpected polling loop")
end
assert(loadfile("WhatevrActionBarProfiles.lua"))("WhatevrOCD", core)
local profiles, module = core.ActionBarProfiles, core.modules.actionBarProfiles
module:OnEnable(); Flush()
Check(not WhatevrOCDDB.actionBarProfiles.enabled and mutations == 0, "new installations must remain inactive")
Check(not settings.WHATEVROCD_ACTION_PROFILES_FOLLOW, "manual application must not expose an automatic-follow checkbox")
Check(not settings.WHATEVROCD_ACTION_PROFILES_CHARACTER_MACROS, "the macro choice dialog must replace the missing-character-macro checkbox")
settings.WHATEVROCD_ACTION_PROFILES.set(true); Flush()
Check(not profiles:Capture(true), "an unassigned character must not publish a template")
slots = { [1] = { kind = "spell", id = 100 }, [2] = { kind = "macro", id = 1 },
  [3] = { kind = "macro", id = 121 }, [4] = { kind = "item", id = 500 }, [121] = { kind = "spell", id = 999 } }
-- Retail can expose an item's ID instead of a macro index and only provide
-- action text through its namespaced API. This used to block main assignment.
local legacyActionText = GetActionText
C_ActionBar.GetActionText = legacyActionText
GetActionText = nil
slots[6] = { kind = "macro", id = 2, reportedID = 500, subtype = "item" }
Check(profiles:AssignMain(), "the current character must be assignable as main")
Check(not next(profiles.issues), "assigning a main must clear the initial missing-source status")
local record = WhatevrOCDDB.actionBarProfiles.classes[6][250]
Check(record.current.slots[6].id == 2 and creationCount == 0 and mutations == 0,
  "Retail macro text must resolve slot 6 to its existing account macro without creating or moving anything")
GetActionText = legacyActionText
accountMacros[2].name = "121"
Check(profiles:Capture(true) and record.current.slots[6].id == 2,
  "a numeric macro name must not be mistaken for an unrelated macro index")
-- Neither a repeated blank name nor an apparently valid but unrelated reported
-- index identifies which scope's macro is actually on this button.
accountMacros[2].name, characters.main.macros[121].name = "", ""
slots[6].reportedID = 121
Check(profiles:Capture(true), "blank/duplicate macro names must not prevent saving a main")
Check(record.current.slots[6].id == 2 and record.current.macros[2].scope == "account"
  and slots[6].id == 2 and cursor == nil and creationCount == 0 and mutations == 0 and macroCopies > 0,
  "exact macro capture must copy for inspection without removing or replacing a source button")
local probeMutations = mutations
Emit("PLAYER_LOGOUT")
Check(mutations == probeMutations, "logout must use the cached macro identity without moving buttons")
local beforeInvalidatedLogout = record.current
Emit("UPDATE_MACROS"); Emit("PLAYER_LOGOUT")
Check(record.current == beforeInvalidatedLogout and mutations == probeMutations,
  "logout with an invalidated identity must retain the last complete snapshot without probing")
Flush()
Check(not next(timers), "probing a macro must not recursively queue another capture")
slots[6].id = 121
Emit("ACTIONBAR_SLOT_CHANGED", 6)
Check(profiles:Capture(true) and record.current.slots[6].id == 121,
  "replacing a button with an otherwise identical-looking macro must invalidate its cached identity")
Check(record.current.macros[121].scope == "character" and cursor == nil,
  "duplicate names across account and character scopes must preserve the actual button's scope")
Flush()
local savedPlace = PlaceAction
Emit("UPDATE_MACROS")
PlaceAction = function() error("persistent probe restoration failure") end
local beforeCopyCapture = mutations
slots[157] = { kind = "macro", id = 2, reportedID = 500, subtype = "item", normalize = true }
Check(profiles:AssignMain() and cursor == nil and slots[6].id == 121 and slots[157].id == 2,
  "main assignment must handle slot 157's changing display metadata without placing actions")
Check(record.current.slots[157].id == 2 and record.current.macros[2].scope == "account" and mutations == beforeCopyCapture,
  "the existing account macro in normal bar 7 must be captured without changing any source action slots")
PlaceAction = savedPlace
slots[157] = nil; Emit("ACTIONBAR_SLOT_CHANGED", 157)
Flush()
-- Actual client report for an empty/stale slot: {"macro", 0, ""}, no
-- action text, and no object is picked up. This must not block main setup.
slots[158] = { kind = "macro", id = 0, subtype = "", emptyMacro = true, hasAction = false }
local copiesBeforePlaceholder, mutationsBeforePlaceholder = macroCopies, mutations
Check(profiles:AssignMain() and record.current.slots[158].kind == "empty" and cursor == nil,
  "the live slot-158 zero-ID placeholder must be captured as an empty slot")
Check(macroCopies == copiesBeforePlaceholder and mutations == mutationsBeforePlaceholder,
  "native empty-slot detection must not touch the cursor or move buttons")
-- A stale entry can still be marked occupied by the native API. Confirm its
-- zero ID and empty copy before treating it as empty; never swallow API errors.
slots[158].hasAction = true; Emit("ACTIONBAR_SLOT_CHANGED", 158)
Check(profiles:Capture(true) and record.current.slots[158].kind == "empty" and cursor == nil,
  "an occupied stale macro-zero entry with an empty cursor copy must not block capture")
local copiesBeforePlaceholderLogout = macroCopies
Emit("PLAYER_LOGOUT")
Check(macroCopies == copiesBeforePlaceholderLogout and record.current.slots[158].kind == "empty",
  "a verified stale placeholder must remain read-only during logout capture")
local nativeHasAction = C_ActionBar.HasAction
C_ActionBar.HasAction = nil; Emit("ACTIONBAR_SLOT_CHANGED", 158)
Check(profiles:Capture(true) and record.current.slots[158].kind == "empty",
  "a stale zero-ID entry must also be handled when the native occupancy API is unavailable")
C_ActionBar.HasAction = function(slot)
  if slot == 158 then error("occupancy read rejected") end
  return nativeHasAction(slot)
end
local beforeOccupancyError = record.current
Check(not profiles:Capture(true) and record.current == beforeOccupancyError,
  "an occupancy API failure must retain the previous complete template")
C_ActionBar.HasAction = nativeHasAction
local pickupBeforePlaceholder = PickupAction
Emit("ACTIONBAR_SLOT_CHANGED", 158)
local beforePlaceholderError = record.current
PickupAction = function() error("native macro pickup failed") end
Check(not profiles:Capture(true) and record.current == beforePlaceholderError,
  "a pickup error must not be interpreted as proof that an occupied entry is empty")
PickupAction = pickupBeforePlaceholder
-- An actual blank-name macro can have no current spell/item ID. Its valid
-- copied macro index must win over the displayed zero ID.
slots[158] = { kind = "macro", id = 2, reportedID = 0, subtype = "" }
Emit("ACTIONBAR_SLOT_CHANGED", 158)
Check(profiles:Capture(true) and record.current.slots[158].kind == "macro" and record.current.slots[158].id == 2,
  "a real macro with a zero displayed spell ID must be preserved rather than treated as empty")
slots[158] = nil; Emit("ACTIONBAR_SLOT_CHANGED", 158); Flush()
local savedClear = ClearCursor
Emit("UPDATE_MACROS")
local beforeFailedCleanup, beforeCleanupMutations = record.current, mutations
ClearCursor = function() error("copy cursor cleanup rejected") end
Check(not profiles:Capture(true) and record.current == beforeFailedCleanup and slots[6].id == 121
  and cursor and cursor.id == 121 and mutations == beforeCleanupMutations,
  "a rejected cursor cleanup must leave the original button intact and retain the last complete snapshot")
ClearCursor = savedClear; ClearCursor(); Flush()
local savedPickup = PickupAction
PickupAction = nil; Emit("UPDATE_MACROS")
local lastComplete = record.current
Check(not profiles:Capture(true) and record.current == lastComplete and slots[6].id == 121 and cursor == nil,
  "unavailable probing APIs must retain the last complete template and leave the action untouched")
PickupAction = savedPickup
Emit("UPDATE_MACROS")
local beforeUnexpectedCursor = record.current
PickupAction = function() cursor = { kind = "item", id = 987 } end
Check(not profiles:Capture(true) and cursor and cursor.id == 987 and record.current == beforeUnexpectedCursor and slots[6].id == 121,
  "an unexpected cursor object must be preserved and must not replace the source macro")
PickupAction = savedPickup; ClearCursor()
accountMacros[2].name, characters.main.macros[121].name = "Shared", "ZZMain"
slots[6] = nil; C_ActionBar.GetActionText = nil
Flush(); Check(profiles:Capture(true), "legacy action APIs must continue to work after modern macro capture")
Check(record.current and record.current.slots[121] == nil, "transient override pages must not enter templates")
Check(Count(record.current.bindings) == 5, "both keys, a third gamepad key and contextual keys must be saved")
local revision = record.current.revision
profiles:Capture(true)
Check(record.current.revision == revision, "unchanged content must not create new versions")
failRead = 4
Check(not profiles:Capture(true) and record.current.revision == revision, "unreadable data must retain the last complete snapshot")
failRead, secretRead = nil, 4
Check(not profiles:Capture(true), "secret action values must not be inspected or published")
secretRead = nil
slots[9] = { kind = "unsupported", id = 99 }
Check(not profiles:Capture(true), "unknown action kinds must not be treated as empty slots")
slots[9] = nil
local beforeUnidentifiedAction = record.current
slots[17] = { kind = "spell", id = 0, subtype = "unresolved" }
Check(not profiles:Capture(true) and record.current == beforeUnidentifiedAction,
  "an unidentified occupied action must retain the last complete setup")
Check(profiles.issues.capture:find("17", 1, true) and profiles.issues.capture:find("id=0", 1, true)
  and profiles.issues.capture:find("unresolved", 1, true),
  "unidentified action diagnostics must include the actual slot, ID and subtype")
slots[17].kind = "futurespell"
Check(not profiles:Capture(true) and record.current == beforeUnidentifiedAction
  and profiles.issues.capture:find("futurespell", 1, true),
  "diagnostics must preserve the original action type before canonicalization")
slots[17] = nil
for index = 1, 7 do slots[1].id = index % 2 == 0 and 100 or 101; profiles:Capture(true) end
Check(#record.history == 5, "source history must be bounded")
slots[1].id = 102; Emit("PLAYER_LOGOUT")
Check(record.current.slots[1].id == 102, "logout must synchronously capture a pending main edit")
local bloodVersion = record.current.revision
specID = 251; slots[1].id = 103; Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Emit("PLAYER_LOGOUT")
Check(record.current.revision == bloodVersion, "logout during a spec transition must not overwrite the departing spec")
Flush(); Check(profiles:AssignMain(), "each spec must have an explicit source capture")
local frost = WhatevrOCDDB.actionBarProfiles.classes[6][251]
Check(frost.current.slots[1].id == 103 and record.current.slots[1].id == 102, "spec snapshots must stay separate")
specID = 250; Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); module:OnDisable(); Flush()
Check(record.current.revision == bloodVersion, "disabled generations must not execute queued work")

local originalAccount = Copy(accountBindings)
local function Switch(who, newSlots)
  module:OnDisable(); player = who; slots = newSlots or {}; WhatevrOCDCharDB = characters[who].db
  activeBindings = characters[who].selected == 1 and accountBindings or characters[who].bindings
  module:OnEnable(); Flush()
end
local function NoAltRestoreState()
  local state = characters[player].db.actionBarProfiles
  return state.backups == nil and state.lastApplied == nil and state.lastOperation == nil and state.replacementPending == nil
end
-- Existing account macros and macro keybinds must point at the same shared entries.
local loginMutations, loginBindings, loginCreations = mutations, bindingWrites, creationCount
characters.alt.db.actionBarProfiles = { following = true }
Switch("alt", { [1] = { kind = "spell", id = 100 }, [7] = { kind = "item", id = 600 } })
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ACTIVE_TALENT_GROUP_CHANGED", "TRAIT_CONFIG_UPDATED",
  "PLAYER_TALENT_UPDATE", "UPDATE_MACROS", "UPDATE_BINDINGS", "SPELLS_CHANGED", "ADDON_LOADED", "UNIT_PET",
  "PET_BAR_UPDATE", "PET_UI_UPDATE", "ACTIONBAR_SLOT_CHANGED", "PLAYER_REGEN_ENABLED" }) do
  Emit(event, event == "ACTIONBAR_SLOT_CHANGED" and 1 or "player"); Flush()
end
core.slash.barprofiles("barprofiles follow"); Flush()
Check(mutations == loginMutations and bindingWrites > loginBindings and creationCount == loginCreations
  and slots[1].id == 100 and slots[7].id == 600 and GetCurrentBindingSet() == 2
  and activeBindings["0:PAD1"] == "ACTIONBUTTON1" and activeBindings["0:F"] == "MACRO 1",
  "login must load the main's spec bindings on an alt without copying its bars or macros")
Check(NoAltRestoreState() and profiles:GetStatus():find("alt", 1, true),
  "alts must report their role without creating an automatic restore backup")
buttons["Apply This Spec's Backup"]()
ChoosePopup("keep")
Check(slots[1].id == 102 and slots[2].kind == "macro" and slots[2].id == 1, "a matching alt must receive the main's bars and shared macro reference")
Check(slots[7] == nil, "explicit empty source slots must clear destination slots")
Check(Count(accountMacros) == 2 and creationCount == 1, "ordinary restoration must create only a missing character macro")
Check(slots[3].id == 121 and GetMacroInfo(slots[3].id) == "ZZMain", "a missing character macro must be recreated in character scope")
Check(GetCurrentBindingSet() == 2 and accountBindings["0:F"] == originalAccount["0:F"], "follower bindings must use character scope")
Check(characters.alt.bindings["0:F"] == "MACRO 1" and characters.alt.bindings["0:PAD1"] == "ACTIONBUTTON1"
  and characters.alt.bindings["1:R"] == "HOUSING", "macro, gamepad and contextual bindings must survive restoration")
Check(characters.alt.bindings["0:G"] == nil, "stale destination bindings must be cleared")
local sourceRevision = record.current.revision
local priorCreations, priorMutations, priorBindingWrites = creationCount, mutations, bindingWrites
profiles:Apply(); profiles:Apply()
Check(creationCount == priorCreations and mutations == priorMutations and bindingWrites == priorBindingWrites,
  "repeated restores must not duplicate macros or write unchanged bars/bindings")
slots[1].id = 100
characters.alt.bindings["0:LOCAL"] = "LOCAL_EDIT"
Emit("UPDATE_BINDINGS"); Emit("UPDATE_MACROS"); Emit("SPELLS_CHANGED"); Flush()
Check(slots[1].id == 100 and characters.alt.bindings["0:LOCAL"] == "LOCAL_EDIT"
  and mutations == priorMutations and bindingWrites == priorBindingWrites,
  "automatic updates after a successful application must preserve the alt's local bars and keybind edits")
Emit("PLAYER_LOGOUT")
Check(record.current.revision == sourceRevision, "followers must never overwrite the main template")
Check(NoAltRestoreState() and profiles.Undo == nil, "full application must not retain an alt setup or offer undo")
Emit("PLAYER_ENTERING_WORLD"); Emit("UPDATE_BINDINGS"); Flush()
Check(slots[1].id == 100 and slots[7] == nil and GetCurrentBindingSet() == 2,
  "automatic events must preserve manual edits after overwriting an alt")
characters.alt.db.actionBarProfiles.following = false
core.slash.barprofiles("barprofiles apply")
ChoosePopup("keep")
Check(slots[1].id == 102 and GetCurrentBindingSet() == 2, "the apply command must work regardless of a legacy following opt-out")

-- Conflicting shared macros are preserved, and missing ones require explicit recovery.
accountMacros[1].body = "/say edited"
slots[2] = { kind = "spell", id = 100 }
profiles:Apply()
Check(slots[2].kind == "spell" and accountMacros[1].body == "/say edited" and creationCount == priorCreations,
  "same-name conflicts must preserve both the existing macro and destination slot")
accountMacros[1] = nil
profiles:Apply()
Check(Count(accountMacros) == 1 and creationCount == priorCreations, "ordinary restoration must not recreate a missing account macro")
profiles:RecoverMacros(); profiles:RecoverMacros()
Check(Count(accountMacros) == 2 and creationCount == priorCreations + 1, "explicit account recovery must create exactly one reusable copy")
profiles:Apply()
local sharedID
for id, macro in pairs(accountMacros) do if macro.name == "Interrupt" then sharedID = id end end
Check(slots[2].id == sharedID and characters.alt.bindings["0:F"] == "MACRO " .. sharedID,
  "bar and keybind macro indices must be resolved on the destination after recovery")

-- A queued operation must re-check readiness and owner conflicts.
local before = mutations
slots[1].id = 100
combat = true; Emit("PLAYER_ENTERING_WORLD"); Flush()
buttons["Apply This Spec's Backup"]()
Check(mutations == before, "combat must defer protected bar and binding operations")
combat = false; Emit("PLAYER_REGEN_ENABLED"); Flush()
Check(mutations == before and slots[1].id == 100, "a manual apply blocked by combat must not run later without another click")
cursor = { kind = "item", id = 987 }
buttons["Apply This Spec's Backup"]()
Check(cursor.id == 987 and profiles.issues.apply:find("cursor", 1, true),
  "a ready manual application must reject an occupied cursor without clearing it")
cursor = nil; Emit("CURSOR_CHANGED"); Flush()
Check(mutations == before and slots[1].id == 100, "clearing the cursor must not resume a blocked manual application")
addons.KeyBindProfiles = true
slots[1].id = 100; before = mutations; profiles:Apply()
Check(mutations == before, "the original keybind writer must block overlapping application")
addons.KeyBindProfiles = false; profiles:Apply()
Check(slots[1].id == 102, "manual reapplication must recover after source-addon handover")

-- Failed applications report errors and retry from the main without saving the alt.
slots[1].id = 100; failPlace = true
Check(not profiles:Apply(), "placement failures must be reported")
Check(NoAltRestoreState() and profiles.issues.apply,
  "partial application must report failure without retaining an alt backup")
profiles:Apply(); Check(slots[1].id == 102, "a later explicit retry must recover from a transient placement failure")
failSave = true
characters.alt.bindings["0:PAD1"] = nil
Check(not profiles:Apply() and profiles.issues.apply, "save failures must never be reported as successful writes")
failSave = false
profiles:Apply()
characters.alt.bindings["0:PAD1"] = nil; failBinding = true
Check(not profiles:Apply() and profiles.issues.apply and NoAltRestoreState(), "a rejected keybind write must report failure without saving the alt")
failBinding = false; profiles:Apply()

-- The owner of generated macros may update contents independently of old snapshots.
core.AutoPotion = { Catalog = { { name = "Interrupt" } }, GetMacroOwnership = function() return { body = "owned" } end }
accountMacros[sharedID].body = "/say generated update"
profiles:Apply()
Check(slots[2].id == sharedID and accountMacros[sharedID].body == "/say generated update",
  "generated macros must reuse the owner's current entry without restoring stale bodies")
core.AutoPotion = nil
core.AutoFlask = { Catalog = { { name = "Interrupt" } }, GetMacroOwnership = function() return { body = "owned flask" } end }
profiles:Apply()
Check(slots[2].id == sharedID and accountMacros[sharedID].body == "/say generated update",
  "Auto Flask must retain ownership of generated contents when an older action-bar snapshot is restored")
core.AutoFlask = nil
accountMacros[sharedID].body = "/cast Mind Freeze"

-- Missing spells preserve destination actions and are not recorded as fully applied.
known[102] = nil; slots[1].id = 100
Check(not profiles:Apply() and slots[1].id == 100, "an unavailable action must not erase the alt's existing slot")
known[102] = true; profiles:Apply()
Check(slots[1].id == 102, "a later learned spell must be restorable")

-- Late callbacks from an old class/spec must not publish or restore the new context.
before = mutations
profiles:Request(true); specID = 251; Flush()
Check(mutations == before, "a stale queued callback must not apply a different spec's template")
Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Flush()
Check(mutations == before and slots[1].id == 102, "a spec change must not automatically replace an alt's bars")
core.slash.barprofiles("barprofiles apply")
ChoosePopup("keep")
Check(slots[1].id == 103, "manual application must use the newly active spec's own template")
settings.WHATEVROCD_ACTION_PROFILES.set(false)
before = mutations; Emit("PLAYER_LOGOUT"); Emit("PLAYER_ENTERING_WORLD"); Flush()
Check(mutations == before, "disabling must cancel automatic capture/application without clearing saved data")
Check(record.current and frost.current, "disabling must retain source templates")
for _, frame in ipairs(frames) do Check(not next(frame.events), "disabling the feature must unregister its runtime events") end

-- Existing equivalent account macros with another name are reusable.
specID = 250
settings.WHATEVROCD_ACTION_PROFILES.set(true); Flush()
accountMacros[sharedID].name = "Renamed Interrupt"
local countBefore = creationCount
profiles:Apply()
Check(slots[2].id == sharedID and creationCount == countBefore, "identical account macro bodies must be reused after a rename")

-- Creating a character macro can move a previously resolved macro's index.
Switch("main", { [1] = { kind = "spell", id = 100 }, [2] = { kind = "macro", id = 121 } })
characters.main.macros[122] = { name = "AAFirst", body = "/say first", icon = 4 }
slots[3] = { kind = "macro", id = 122 }
Check(profiles:Capture(true), "the main must save the additional character macro")
characters.other.macros[121] = Copy(characters.main.macros[121])
Switch("other", {})
profiles:Apply()
Check(GetMacroInfo(slots[2].id) == "ZZMain" and GetMacroInfo(slots[3].id) == "AAFirst",
  "all macro references must be re-resolved after a new macro reorders existing indices")

-- Previous main versions must also retain a path to recovering deleted account macros.
Switch("main", { [1] = { kind = "spell", id = 100 }, [2] = { kind = "macro", id = 121 }, [3] = { kind = "macro", id = 122 } })
accountMacros[99] = { name = "Archive", body = "/say archived", icon = 7 }
slots[8] = { kind = "macro", id = 99 }; Check(profiles:Capture(true), "a source must capture an additional shared macro")
accountMacros[99] = nil; slots[8] = nil; Check(profiles:Capture(true), "an intentional main edit must retain the prior snapshot")
local recoveryCount = creationCount
profiles:RecoverMacros()
Check(creationCount == recoveryCount, "ordinary current-template recovery must not resurrect unrelated historical macros")
profiles:RecoverMacros(true)
Check(creationCount == recoveryCount + 1, "explicit previous-version recovery must recover its missing account macro")
Check(profiles:PreviousMain() and GetMacroInfo(slots[8].id) == "Archive", "a previous main version must be restorable after recovering its macro")

-- Actual Hunter report: GetActionInfo(17) -> "spell", 0, "pet" and
-- HasAction(17) -> true. Zero is a valid pet-command ID, not an empty slot.
petAvailable = false
Switch("main", { [1] = { kind = "spell", id = 100 }, [17] = { kind = "spell", id = 0, subtype = "pet" } })
Check(profiles:Capture(true), "an occupied zero-ID pet command must not block saving a main")
local petRecord = WhatevrOCDDB.actionBarProfiles.classes[6][250]
Check(petRecord.current.slots[17].kind == "petaction" and petRecord.current.slots[17].id == 0,
  "pet commands must retain their scoped native ID even while the main's pet is dismissed")
Switch("other", { [1] = { kind = "spell", id = 100 }, [17] = { kind = "spell", id = 101 } })
Check(not profiles:Apply(), "a manual apply must report an unavailable pet command")
Check(slots[17].id == 101 and profiles.issues["slot:17"], "an unavailable pet command must preserve the alt's current button")
petBook = { { actionID = 1 }, { actionID = 245, spellID = 245 }, { actionID = 0 } }
petAvailable = true
Emit("UNIT_PET", "party1"); Flush()
Check(slots[17].id == 101, "other units' pets must not trigger player bar restoration")
Emit("UNIT_PET", "player"); Flush()
Check(slots[17].id == 101, "summoning a pet must not automatically apply an alt's saved pet command")
profiles:Apply()
Check(slots[17].kind == "spell" and slots[17].id == 0 and slots[17].subtype == "pet" and lastPetBookIndex == 3,
  "manual application after summoning a pet must use its actual pet-spellbook position")
Check(petBarMutations == 0 and cursor == nil, "restoring player-bar pet commands must leave the native pet bar and cursor intact")
local beforePetRepeat = petBookPickups
profiles:Apply(); profiles:Apply()
Check(petBookPickups == beforePetRepeat, "unchanged pet commands must not be picked up again")
Check(NoAltRestoreState(), "pet-command application must not retain the alt's prior player button")
profiles:Apply()
petBook = { { actionID = 0 }, { actionID = 1 }, { actionID = 245, spellID = 245 } }
slots[17] = { kind = "spell", id = 100 }
Emit("PET_BAR_UPDATE"); Flush()
Check(slots[17].id == 100, "pet bar updates must preserve local alt edits until another manual application")
profiles:Apply()
Check(slots[17].id == 0 and slots[17].subtype == "pet" and lastPetBookIndex == 1,
  "pet spellbook reordering must be resolved by action ID, not a saved index")
Switch("main", { [1] = { kind = "spell", id = 100 }, [17] = { kind = "spell", id = 245, subtype = "pet" } })
Check(profiles:Capture(true), "ordinary pet abilities must retain their own pet scope too")
Switch("other", { [1] = { kind = "spell", id = 100 }, [17] = { kind = "spell", id = 0, subtype = "pet" } })
profiles:Apply()
Check(slots[17].id == 245 and slots[17].subtype == "pet" and lastPetBookIndex == 3,
  "pet abilities must be picked from the pet spellbook instead of the player's spells")
Check(NoAltRestoreState() and petBarMutations == 0,
  "pet abilities must overwrite player-bar buttons without saving an alt setup or modifying the pet bar")

-- Outfits, toys and professions belong to each character, including ignored
-- destinations under otherwise actionable or explicitly empty source slots.
do
  Enum.SpellBookItemType = { Spell = 1, FutureSpell = 2, Flyout = 4 }
  GetProfessions = function() return 1, nil, 3, 4, 5 end
  GetProfessionInfo = function(index)
    return "Profession", 1, 1, 100, index == 1 and 2 or 1, index * 10
  end
  C_SpellBook.GetSpellBookItemType = function(index, bank)
    Check(bank == Enum.SpellBookSpellBank.Player, "profession lookup must use the player spellbook")
    local base = player == "main" and 2000 or 3000
    if index == 11 then return Enum.SpellBookItemType.Spell, base end
    if index == 12 then return Enum.SpellBookItemType.Flyout, 70 end
    if index == 31 then return Enum.SpellBookItemType.Spell, base + 1 end
    if index == 41 then return Enum.SpellBookItemType.Spell, base + 3 end
    if index == 51 then return Enum.SpellBookItemType.Spell, base + 4 end
  end
  GetFlyoutInfo = function(id) if id == 70 then return "Profession flyout", "", 1, true end end
  GetFlyoutSlotInfo = function(id) if id == 70 then return 2002, 2005, true end end
  C_ToyBox = { GetToyInfo = function(id) if id == 700 or id == 701 then return id, "Toy", 1 end end }
  PlayerHasToy = function() return false end -- Uncollected toys still count as toys.
  C_TradeSkillUI = { GetProfessionInfoByRecipeID = function(id)
    if id == 2100 then return { professionID = 164 } end
  end }
  Switch("main", {
    [1] = { kind = "spell", id = 102 }, [2] = { kind = "outfit", id = 0 },
    [3] = { kind = "item", id = 700 }, [4] = { kind = "spell", id = 2000 },
    [5] = { kind = "flyout", id = 70 }, [6] = { kind = "spell", id = 2002 },
    [7] = { kind = "spell", id = 2003 }, [8] = { kind = "spell", id = 2004 },
    [9] = { kind = "spell", id = 2100 }, [10] = { kind = "spell", id = 2005 },
    [11] = { kind = "spell", id = 100 }, [13] = { kind = "macro", id = 121 },
    [14] = { kind = "item", id = 500 }, [15] = { kind = "spell", id = 100 },
    [16] = { kind = "macro", id = sharedID, reportedID = 700, subtype = "item" },
    [17] = { kind = "spell", id = 100 }, [19] = { kind = "spell", id = 2001 },
  })
  Check(profiles:Capture(true), "ignored actions must not prevent a complete main capture, even without a stable outfit ID")
  local template = WhatevrOCDDB.actionBarProfiles.classes[6][250].current
  for _, slot in ipairs({ 2, 3, 4, 5, 6, 7, 8, 9, 10, 19 }) do
    Check(template.slots[slot].kind == "ignored" and template.slots[slot].id == nil,
      "ignored main actions must be recorded as local slots, not empty or restorable buttons: " .. slot)
  end
  Check(template.slots[16].kind == "macro", "a real macro showing a toy must retain its macro identity")
  local localSlots = {}
  for _, slot in ipairs({ 2, 3, 4, 5, 6, 7, 8, 9, 10, 19 }) do localSlots[slot] = { kind = "spell", id = 101 } end
  localSlots[1] = { kind = "spell", id = 100 }
  localSlots[11] = { kind = "item", id = 701 }
  localSlots[12] = { kind = "spell", id = 3000 }
  localSlots[13] = { kind = "outfit", id = 33 }
  localSlots[14] = { kind = "item", id = 600 }
  localSlots[15] = { kind = "outfit", id = 0 }
  localSlots[18] = { kind = "spell", id = 101 }
  characters.other.macros = {}
  characters.other.db.actionBarProfiles.following = true
  local creationsBefore = creationCount
  Switch("other", localSlots)
  Check(profiles:Apply(), "ignored actions must remain compatible with manual application")
  Check(not next(profiles.issues), "excluded buttons must not report missing-action or macro errors")
  for _, slot in ipairs({ 2, 3, 4, 5, 6, 7, 8, 9, 10, 19 }) do
    Check(slots[slot].id == 101, "main exclusions must leave the destination slot untouched: " .. slot)
  end
  Check(slots[11].id == 701 and slots[12].id == 3000 and slots[13].id == 33 and slots[15].id == 0,
    "local toys, professions and outfits must survive both source spells and source empty slots")
  Check(creationCount == creationsBefore, "a macro blocked by a local ignored button must not be created")
  Check(slots[1].id == 102 and slots[14].id == 500 and slots[16].kind == "macro"
    and slots[17].id == 100 and slots[18] == nil, "normal spells, items, macros and empty slots must still synchronize")
  local beforeRepeat = mutations
  Check(profiles:Apply() and mutations == beforeRepeat, "ignored slots must not cause repeated action-bar writes")
  Check(NoAltRestoreState() and slots[1].id == 102 and slots[11].id == 701 and slots[12].id == 3000
    and slots[13].id == 33, "application must overwrite ordinary buttons and protect exclusions without saving an alt setup")

  -- Apply the same exclusions when loading templates saved before this change.
  local legacy = Copy(template)
  legacy.slots[2] = { kind = "outfit", id = 55 }
  legacy.slots[3] = { kind = "item", id = 700 }
  legacy.slots[4] = { kind = "spell", id = 3000 }
  legacy.slots[5] = { kind = "flyout", id = 70 }
  legacy.slots[9] = { kind = "spell", id = 2100 }
  Check(profiles:Apply(legacy) and slots[2].id == 101 and slots[3].id == 101
    and slots[4].id == 101 and slots[5].id == 101 and slots[9].id == 101,
    "older templates must also skip recognizable outfits, toys, professions and recipes")
end

-- Main keybinds are independent per spec and load before automatic capture.
-- Bars/macros remain manual even for a character that is a main elsewhere.
do
  specID = 250
  Switch("main", { [1] = { kind = "spell", id = 100 } })
  local mainBlood = WhatevrOCDDB.actionBarProfiles.classes[6][250]
  local mainFrost = WhatevrOCDDB.actionBarProfiles.classes[6][251]
  Check(GetCurrentBindingSet() == 2, "main spec profiles must use character bindings without rewriting account bindings")
  local sharedBefore = Copy(accountBindings)
  SetBinding("K", "BLOOD_KEY", 0)
  Check(mainBlood.current.bindings["0:K"].command == "BLOOD_KEY",
    "main keybind edits must save immediately so a rapid spec change cannot lose them")
  local bloodRevision, beforeMainBars = mainBlood.current.revision, mutations
  specID = 251; slots[1] = { kind = "spell", id = 103 }
  Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Flush()
  Check(activeBindings["0:K"] == nil and mainBlood.current.revision == bloodRevision,
    "entering another main spec must load its own saved keys before capturing the incoming profile")
  Check(slots[1].id == 103 and mutations == beforeMainBars,
    "main spec restoration must leave native action bars untouched")
  SetBinding("K", "FROST_KEY", 0)
  SetBinding("SHIFT-K", "FROST_SECONDARY", 0)
  SetBinding("K", "FROST_EDIT_BEFORE_SWITCH", 0)
  specID = 250; slots[1] = { kind = "spell", id = 100 }
  Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Flush()
  Check(activeBindings["0:K"] == "BLOOD_KEY" and activeBindings["0:SHIFT-K"] == nil
    and mainFrost.current.bindings["0:K"].command == "FROST_EDIT_BEFORE_SWITCH",
    "a fast switch must retain the outgoing spec's latest edits and restore the incoming spec's independent keys")
  SetBinding("K", "BLOOD_EDIT", 0)
  Emit("PLAYER_TALENT_UPDATE"); Emit("TRAIT_CONFIG_UPDATED"); Emit("PLAYER_ENTERING_WORLD"); Flush()
  Check(activeBindings["0:K"] == "BLOOD_EDIT" and mainBlood.current.bindings["0:K"].command == "BLOOD_EDIT",
    "same-spec talent or loading events must not revert a main's current keybind edits")
  module:OnDisable()
  characters.main.selected, activeBindings = 1, accountBindings
  slots[1] = { kind = "spell", id = 101 }
  module:OnEnable(); Flush()
  Check(activeBindings["0:K"] == "BLOOD_EDIT" and GetCurrentBindingSet() == 2 and slots[1].id == 101,
    "login or reload on a main must restore its active spec's keys while retaining its live bars")

  local incoming = mainFrost.current
  failSave = true
  specID = 251; slots[1] = { kind = "spell", id = 103 }
  Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Flush()
  Check(profiles.issues.mainBindings and mainFrost.current == incoming and not profiles:Capture(true),
    "a failed main binding load must retain the incoming snapshot and pause capture instead of publishing partial bindings")
  failSave = false; Emit("PLAYER_REGEN_ENABLED"); Flush()
  Check(not profiles.issues.mainBindings and activeBindings["0:K"] == "FROST_EDIT_BEFORE_SWITCH"
    and activeBindings["0:SHIFT-K"] == "FROST_SECONDARY",
    "a later successful retry must finish saving the correct spec bindings before capture resumes")

  -- Macro keybinds use fresh indices and unresolved macros cannot erase saved keys.
  accountMacros[98] = { name = "Spec Key", body = "/say spec key", icon = 8 }
  SetBinding("K", "MACRO 98", 0)
  specID = 250; Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Flush()
  accountMacros[97], accountMacros[98] = accountMacros[98], nil
  specID = 251; Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Flush()
  Check(activeBindings["0:K"] == "MACRO 97", "main spec keybinds must re-resolve macros after their indices change")
  specID = 250; Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Flush()
  accountMacros[97] = nil
  incoming = mainFrost.current
  specID = 251; Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Flush()
  Check(profiles.issues.mainBindings and mainFrost.current == incoming and activeBindings["0:K"] == "BLOOD_EDIT",
    "an unavailable macro in the incoming main spec must block loading and preserve its saved keybinds")
  local recoveryCreations = creationCount
  Check(profiles:RecoverMacros(), "explicit macro recovery must remain available while a main binding load is paused")
  Flush()
  Check(not profiles.issues.mainBindings and creationCount == recoveryCreations + 1
    and GetMacroInfo(tonumber(activeBindings["0:K"]:match("^MACRO (%d+)$"))) == "Spec Key",
    "recovering a missing bound macro must allow the main's saved bindings to load before capture resumes")

  -- A character can be the source for one spec and an alt for another.
  local bloodSource, bloodSnapshot = Copy(mainBlood.source), mainBlood.current
  mainBlood.source = { guid = "Player-other", name = "Other-Realm" }
  mainBlood.current = Copy(bloodSnapshot); mainBlood.current.guid = "Player-other"
  specID = 250; Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Flush()
  local beforeAltEdits = mutations
  SetBinding("K", "LOCAL_ALT_SPEC", 0); Flush()
  Check(activeBindings["0:K"] == "LOCAL_ALT_SPEC" and mutations == beforeAltEdits,
    "local edits in a main character's alt spec must stay local without restoring bars")
  specID = 251; Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Flush()
  Check(activeBindings["0:K"] ~= "LOCAL_ALT_SPEC", "returning from an alt spec must reload the character's main-spec bindings")
  mainBlood.source, mainBlood.current = bloodSource, bloodSnapshot
  Check(Count(accountBindings) == Count(sharedBefore), "main spec switching must retain shared account keybinds")
  for key, command in pairs(sharedBefore) do Check(accountBindings[key] == command, "main spec switching must never edit shared account bindings") end
  specID = 250; Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Flush()
end

-- Alts consume per-spec main keybinds one way, independently of manual bars.
do
  local records=WhatevrOCDDB.actionBarProfiles.classes[6]
  local blood,frost=records[250],records[251]
  local oldBlood,oldFrost,oldBloodHistory=blood.current,frost.current,Copy(blood.history)
  local oldOtherMacros,oldAccount=Copy(characters.other.macros),Copy(accountMacros)
  local oldSources={blood=Copy(blood.source),frost=Copy(frost.source)}
  blood.source.enabled,blood.source.selected=true,true
  frost.source.enabled,frost.source.selected=true,true
  blood.current,frost.current=Copy(oldBlood),Copy(oldFrost)
  blood.current.bindings={
    ["0:K"]={key="K",context=0,command="BLOOD_ALT_KEY"},
    ["0:SHIFT-K"]={key="SHIFT-K",context=0,command="BLOOD_ALT_KEY"},
    ["0:PAD1"]={key="PAD1",context=0,command="ACTIONBUTTON1"},
    ["1:R"]={key="R",context=1,command="HOUSING"},
  }
  frost.current.bindings={["0:K"]={key="K",context=0,command="FROST_ALT_KEY"}}
  local sourceBlood,sourceFrost=blood.current,frost.current
  specID=250;characters.other.selected=1
  local beforeBars,beforeMacros=mutations,creationCount
  Switch("other",{[1]={kind="spell",id=101}})
  Check(GetCurrentBindingSet()==2 and activeBindings["0:K"]=="BLOOD_ALT_KEY" and activeBindings["0:SHIFT-K"]=="BLOOD_ALT_KEY"
    and activeBindings["0:PAD1"]=="ACTIONBUTTON1" and activeBindings["1:R"]=="HOUSING",
    "alt login must consume the matching main's complete spec bindings, including secondary, gamepad and contextual keys")
  Check(slots[1].id==101 and mutations==beforeBars and creationCount==beforeMacros and NoAltRestoreState(),
    "automatic alt keybind loading must not apply bars, copy macros or save an alt backup")
  SetBinding("K","LOCAL_ALT_EDIT",0)
  for _,event in ipairs({"UPDATE_BINDINGS","UPDATE_MACROS","SPELLS_CHANGED","PLAYER_TALENT_UPDATE","PLAYER_ENTERING_WORLD"}) do Emit(event);Flush() end
  Check(activeBindings["0:K"]=="LOCAL_ALT_EDIT" and not profiles:Capture() and not profiles:Capture(true),
    "same-spec alt edits must remain local and may never be captured into the source")
  Emit("PLAYER_LOGOUT")
  Check(blood.current==sourceBlood and frost.current==sourceFrost,"alt edits and logout must never replace either main snapshot")
  specID=251;Emit("PLAYER_SPECIALIZATION_CHANGED","player");Flush()
  Check(activeBindings["0:K"]=="FROST_ALT_KEY" and activeBindings["0:SHIFT-K"]==nil and slots[1].id==101,
    "alt spec changes must load the incoming main's bindings and clear stale outgoing keys without restoring bars")
  SetBinding("K","LOCAL_FROST_EDIT",0)
  specID=250;Emit("PLAYER_SPECIALIZATION_CHANGED","player");Flush()
  Check(activeBindings["0:K"]=="BLOOD_ALT_KEY" and frost.current==sourceFrost,"returning to an alt spec must reload its main's keys without two-way syncing edits")
  SetBinding("K","LOCAL_RELOAD_EDIT",0);Switch("other",{[1]={kind="spell",id=101}})
  Check(activeBindings["0:K"]=="BLOOD_ALT_KEY" and blood.current==sourceBlood,"an alt reload must take the main's keys again instead of publishing the alt's edits")

  -- A real source edit is published, then consumed on the alt's next login.
  Switch("main",{[1]={kind="spell",id=100}})
  SetBinding("K","PUBLISHED_BY_MAIN",0)
  local published=blood.current
  Check(published.bindings["0:K"].command=="PUBLISHED_BY_MAIN","the designated main must continue publishing its own keybind edits")
  Switch("other",{[1]={kind="spell",id=101}})
  Check(activeBindings["0:K"]=="PUBLISHED_BY_MAIN" and blood.current==published,"an alt must consume the latest published main keybinds")

  -- Missing directly-bound macros do not trigger automatic macro copying or
  -- prevent ordinary keys from loading. Preserve the visible key, not a
  -- dormant character binding, when switching away from account bindings.
  published.macros[120]={scope="account",name="Deferred Alt Macro",body="/say deferred alt binding",icon=19}
  published.bindings["0:M"]={key="M",context=0,command="MACRO 120",macro=120}
  published.bindings["0:N"]={key="N",context=0,command="MACRO 120",macro=120}
  characters.other.selected=1;characters.other.bindings["0:M"]="DORMANT_M"
  characters.other.bindings["0:N"]="DORMANT_N"
  accountBindings["0:M"]="LOCAL_M"
  beforeMacros=creationCount;Switch("other",{[1]={kind="spell",id=101}})
  Check(activeBindings["0:K"]=="PUBLISHED_BY_MAIN" and activeBindings["0:M"]=="LOCAL_M" and activeBindings["0:N"]==nil and profiles.issues.altBindings
    and profiles:CanApply() and creationCount==beforeMacros and blood.current==published,
    "missing macro keys must preserve their active local binding while other spec keys load and manual apply stays available")
  accountMacros[96]={name="Deferred Alt Macro",body="/say deferred alt binding",icon=19}
  Switch("other",{[1]={kind="spell",id=101}})
  Check(activeBindings["0:M"]=="MACRO 96" and not profiles.issues.altBindings and creationCount==beforeMacros,
    "automatic alt keybind loading must reuse a matching account macro at its current index")

  failSave=true;Switch("other",{[1]={kind="spell",id=101}})
  Check(profiles.issues.altBindings and profiles:CanApply() and blood.current==published,"a failed alt keybind save must report the failure without blocking manual setup or changing the main")
  failSave=false;Emit("PLAYER_REGEN_ENABLED");Flush()
  Check(not profiles.issues.altBindings and activeBindings["0:K"]=="PUBLISHED_BY_MAIN","a safe-state retry must finish a failed alt keybind load")
  local beforeWrites=bindingWrites
  combat=true;Switch("other",{[1]={kind="spell",id=101}})
  Check(bindingWrites==beforeWrites,"automatic alt keybind loading must wait for combat to end")
  combat=false;Emit("PLAYER_REGEN_ENABLED");Flush()
  Check(activeBindings["0:K"]=="PUBLISHED_BY_MAIN" and blood.current==published,"leaving combat may load the main's bindings without publishing destination state")
  beforeWrites=bindingWrites;cursor={kind="item",id=987};Switch("other",{[1]={kind="spell",id=101}})
  Check(bindingWrites==beforeWrites and cursor.id==987,"automatic alt loading must preserve a busy cursor")
  cursor=nil;Emit("CURSOR_CHANGED");Flush()
  Check(activeBindings["0:K"]=="PUBLISHED_BY_MAIN" and NoAltRestoreState(),"an empty cursor must allow the deferred one-way keybind load")
  accountBindings["0:M"]=nil
  for key,command in pairs(originalAccount) do Check(accountBindings[key]==command,"automatic alt loads must never rewrite shared account bindings") end

  beforeWrites=bindingWrites;blood.current=nil
  Switch("other",{[1]={kind="spell",id=101}})
  Check(bindingWrites==beforeWrites,"an alt with no main backup must retain its local bindings")
  blood.current=published;blood.source.enabled=false
  Switch("other",{[1]={kind="spell",id=101}})
  Check(bindingWrites==beforeWrites,"a paused source assignment must not trigger automatic keybind writes")
  blood.current,frost.current,blood.history=oldBlood,oldFrost,oldBloodHistory
  blood.source,frost.source=oldSources.blood,oldSources.frost
  characters.other.macros,accountMacros=oldOtherMacros,oldAccount
  specID=250;Switch("main",{[1]={kind="spell",id=100}})
end

-- Migration captures the old addon's live setup explicitly, without competing
-- writers or an automatic capture overwriting another spec's copied bindings.
do
  addons.KeyBindProfiles = true
  specID = 250
  local beforeMigrationWrites, beforeMigrationBars, beforeMigrationMacros = bindingWrites, mutations, creationCount
  Switch("main", { [1] = { kind = "spell", id = 101 } })
  local bloodMain = WhatevrOCDDB.actionBarProfiles.classes[6][250]
  local frostMain = WhatevrOCDDB.actionBarProfiles.classes[6][251]
  local originalBlood, originalFrost = bloodMain.current, frostMain.current
  activeBindings["0:K"] = "LEGACY_BLOOD"
  Emit("UPDATE_BINDINGS"); Emit("PLAYER_ENTERING_WORLD"); Flush()
  Check(bloodMain.current == originalBlood and bindingWrites == beforeMigrationWrites and not profiles.issues.mainBindings,
    "loading a main with the old addon enabled must allow manual capture without loading or automatically saving bindings")
  buttons["Backup This Spec"]()
  Check(bloodMain.current.bindings["0:K"].command == "LEGACY_BLOOD" and bloodMain.current.slots[1].id == 101
    and bloodMain.current ~= originalBlood and not next(profiles.issues),
    "Save Main Setup Now must copy the live old-addon bindings and bars into the designated main spec")
  local copiedBlood = bloodMain.current
  specID = 251; slots[1] = { kind = "spell", id = 103 }
  activeBindings["0:K"] = "LEGACY_FROST"
  Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Emit("UPDATE_BINDINGS"); Flush()
  Check(frostMain.current == originalFrost and bloodMain.current == copiedBlood and activeBindings["0:K"] == "LEGACY_FROST",
    "spec changes must leave both the old addon's live bindings and copied snapshots untouched until explicitly saved")
  core.slash.barprofiles("barprofiles save")
  Check(frostMain.current.bindings["0:K"].command == "LEGACY_FROST"
    and bloodMain.current.bindings["0:K"].command == "LEGACY_BLOOD",
    "the save command must independently migrate each spec while the old addon remains enabled")
  local copiedFrost = frostMain.current
  activeBindings["0:K"] = "UNSAVED_LEGACY_EDIT"
  Emit("UPDATE_BINDINGS"); Flush(); Emit("PLAYER_LOGOUT")
  Check(frostMain.current == copiedFrost, "automatic events and logout must not overwrite manually migrated snapshots")
  failRead = 1
  Check(not profiles:Capture(true) and frostMain.current == copiedFrost,
    "manual migration must still reject an unreadable snapshot without replacing its last complete version")
  failRead = nil

  specID = 252; Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Flush()
  activeBindings["0:K"] = "LEGACY_UNHOLY"
  Check(profiles:AssignMain(), "Use This Character as Main must also support seeding a spec while the old addon is enabled")
  Check(WhatevrOCDDB.actionBarProfiles.classes[6][252].current.bindings["0:K"].command == "LEGACY_UNHOLY",
    "assigning a main must capture the old addon's current bindings")
  Check(bindingWrites == beforeMigrationWrites and mutations == beforeMigrationBars and creationCount == beforeMigrationMacros,
    "migration must not write keybinds, replace action buttons or create macros")

  specID = 250
  Switch("other", { [1] = { kind = "spell", id = 100 } })
  Check(not profiles:Apply() and profiles.issues.apply:find("Key Bind Profiles", 1, true)
    and bindingWrites == beforeMigrationWrites and mutations == beforeMigrationBars,
    "manual capture must not enable competing binding application on an alt")
  Check(not profiles:Capture(true) and bloodMain.current == copiedBlood,
    "migration permission must not allow alts to publish a main's profile")

  Switch("main", { [1] = { kind = "spell", id = 101 } })
  addons.KeyBindProfiles = nil
  Emit("ADDON_LOADED"); Flush()
  Check(activeBindings["0:K"] == "LEGACY_BLOOD" and not profiles.issues.mainBindings,
    "after the old addon is disabled, the main must load the setup copied from its active spec")
  specID = 251; Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Flush()
  Check(activeBindings["0:K"] == "LEGACY_FROST", "the migrated second spec must load its own saved bindings after handover")

  -- Recognize both supported addon-name spellings for the same handover path.
  addons.KeybindProfiles = true
  Emit("PLAYER_ENTERING_WORLD"); Flush()
  beforeMigrationWrites = bindingWrites
  activeBindings["0:K"] = "LEGACY_ALIAS"
  Emit("UPDATE_BINDINGS"); Flush()
  Check(profiles:Capture(true) and frostMain.current.bindings["0:K"].command == "LEGACY_ALIAS"
    and bindingWrites == beforeMigrationWrites and profiles:GetStatus():find("manual backups only", 1, true),
    "the alternate legacy addon name must allow manual migration and report its available save action")
  addons.KeybindProfiles = nil
  Emit("ADDON_LOADED"); Flush()
  specID = 250; Emit("PLAYER_SPECIALIZATION_CHANGED", "player"); Flush()
end

-- Actual missing-character-macro report: a full alt macro list, four distinct
-- "Mouse" bodies, BGhoul, and a Mount name already used for another body.
do
  characters.main.macros = {
    [121] = { name = "BGhoul", icon = 1, body = "/say ghoul" },
    [122] = { name = "Mouse", icon = 2, body = "/say mouse one" },
    [123] = { name = "Mouse", icon = 3, body = "/say mouse two" },
    [124] = { name = "Mouse", icon = 4, body = "/say mouse three" },
    [125] = { name = "Mouse", icon = 5, body = "/say mouse four" },
    [126] = { name = "Mount", icon = 6, body = "/say source mount" },
  }
  local sourceSlots = { [1] = { kind = "spell", id = 100 } }
  for index = 121, 126 do sourceSlots[index - 119] = { kind = "macro", id = index } end
  Switch("main", sourceSlots)
  SetBinding("ALT-M", "MACRO 124", 0)
  Check(profiles:Capture(true), "a main must capture different character macros sharing the same name")
  local source = WhatevrOCDDB.actionBarProfiles.classes[6][250].current
  characters.other.macros = {
    [121] = { name = "Mount", icon = 10, body = "/say local mount" },
    [122] = { name = "Mouse", icon = 11, body = "/say local mouse" },
  }
  for index = 123, 150 do characters.other.macros[index] = { name = "Old" .. index, icon = index, body = "/say local " .. index } end
  characters.other.db.actionBarProfiles.restoreCharacterMacros = true
  characters.other.bindings["0:ALT-M"] = nil
  local targetSlots = { [1] = { kind = "spell", id = 100 } }
  for slot = 2, 7 do targetSlots[slot] = { kind = "spell", id = 101 } end
  local existingMacros, accountCount = Copy(characters.other.macros), Count(accountMacros)
  Switch("other", targetSlots)
  local createsBefore = creationCount
  Check(not profiles:Apply(), "a full character macro list must be reported as an incomplete application")
  for index = 121, 126 do
    Check(profiles.issues["macro:" .. index]:find("No free character macro slots (30/30)", 1, true)
      and slots[index - 119].kind == "spell", "full-capacity diagnostics must explain each missing character macro and preserve its slot")
  end
  Check(creationCount == createsBefore and Count(accountMacros) == accountCount,
    "a full character list must not attempt creation or fall back to account macro copies")
  for index, macro in pairs(existingMacros) do
    Check(characters.other.macros[index].body == macro.body, "restoration must never overwrite or delete existing character macros")
  end

  -- Simulate the user freeing six obsolete slots; do not remove the existing
  -- Mount/Mouse entries whose names also occur in the incoming setup.
  for index = 145, 150 do characters.other.macros[index] = nil end
  Check(profiles:Apply() and creationCount == createsBefore + 6 and Count(characters.other.macros) == 30,
    "freeing slots must allow all six genuinely missing character macro bodies to be created once")
  for slot = 2, 7 do
    local expected = source.macros[source.slots[slot].id]
    local name, _, body = GetMacroInfo(slots[slot].id)
    Check(name == expected.name and body == expected.body and slots[slot].id > 120,
      "each duplicate-name macro must be placed by its exact character-scoped body after reindexing")
  end
  local boundMacro = tonumber(activeBindings["0:ALT-M"]:match("^MACRO (%d+)$"))
  local _, _, boundBody = GetMacroInfo(boundMacro)
  Check(boundBody == "/say mouse three", "direct keybinds must use the correctly resolved duplicate-name character macro")
  local keptLocal = {}
  for _, macro in pairs(characters.other.macros) do keptLocal[macro.body] = true end
  Check(keptLocal["/say local mount"] and keptLocal["/say local mouse"], "same-name local macros must retain their original contents")
  createsBefore = creationCount
  Check(profiles:Apply() and profiles:Apply() and creationCount == createsBefore,
    "repeated restores at full capacity must reuse matching macros instead of duplicating them")

  characters.other.macros = {}
  characters.other.bindings["0:ALT-M"] = nil
  characters.other.db.actionBarProfiles.restoreCharacterMacros = false
  characters.other.db.actionBarProfiles = Copy(characters.other.db.actionBarProfiles) -- Simulate loading an older saved character record.
  targetSlots = { [1] = { kind = "spell", id = 100 } }
  for slot = 2, 7 do targetSlots[slot] = { kind = "spell", id = 101 } end
  Switch("other", targetSlots)
  Check(characters.other.db.actionBarProfiles.restoreCharacterMacros == nil,
    "the obsolete restore setting must be removed so legacy opt-outs cannot block the manual apply choice")
  failCreate = true
  Check(not profiles:Apply() and profiles.issues["macro:121"]:find("Could not create character macro", 1, true),
    "creation failures must report the failed creation rather than repeating a generic missing-macro message")
  failCreate = nil
  Check(profiles:Apply() and Count(characters.other.macros) == 6 and Count(accountMacros) == accountCount,
    "a later explicit retry must restore missing character macros despite a legacy opt-out, without creating account copies")
end

-- Clearing character macros requires a reviewed choice, a complete source
-- collection and a complete recoverable backup, including unused macros.
do
  Switch("main", { [1] = { kind = "spell", id = 100 } })
  SetBinding("ALT-M", nil, 0)
  characters.main.macros = {
    [121] = { name = "Mouse", icon = 1, body = "/say source one" },
    [122] = { name = "Mouse", icon = 2, body = "/say source two" },
    [123] = { name = "Standalone", icon = 3, body = "/say not on a bar" },
    [124] = { name = "Same", icon = 4, body = "/say duplicate" },
    [125] = { name = "Same", icon = 5, body = "/say duplicate" },
  }
  slots[2], slots[3] = { kind = "macro", id = 121 }, { kind = "macro", id = 122 }
  Emit("UPDATE_MACROS"); Flush()
  SetBinding("ALT-M", "MACRO 122", 0)
  Check(profiles:Capture(true), "the main must save its full character macro collection")
  local mainRecord = WhatevrOCDDB.actionBarProfiles.classes[6][250]
  local template = mainRecord.current
  Check(template.characterMacrosComplete and template.macros[123].name == "Standalone"
    and template.macros[124] and template.macros[125], "complete captures must include unused and duplicate character macro entries")
  local function Collection(macros)
    local result = {}
    for _, macro in pairs(macros) do
      if macro.scope == nil or macro.scope == "character" then
        local key = macro.name .. "\0" .. macro.body .. "\0" .. tostring(macro.icon)
        result[key] = (result[key] or 0) + 1
      end
    end
    return result
  end
  local function SameCollection(a, b)
    local left, right = Collection(a), Collection(b)
    if Count(left) ~= Count(right) then return false end
    for key, count in pairs(left) do if right[key] ~= count then return false end end
    return true
  end
  characters.other.macros = {
    [121] = { name = "Local", icon = 10, body = "/say local" },
    [122] = { name = "Local", icon = 11, body = "/say local" },
  }
  for id = 123, 150 do characters.other.macros[id] = { name = "Old" .. id, icon = id, body = "/say old " .. id } end
  local originalMacros, originalAccount = Copy(characters.other.macros), Copy(accountMacros)
  characters.other.selected = 1
  characters.other.bindings = { ["0:Q"] = "MACRO 121", ["0:LOCAL"] = "LOCAL_BINDING" }
  -- Loading removes old alt setups while only the new binding loader may apply.
  characters.other.db.actionBarProfiles.backups = { [250] = { macros = Copy(originalMacros), bindings = Copy(characters.other.bindings) } }
  characters.other.db.actionBarProfiles.lastApplied = { [250] = 99 }
  characters.other.db.actionBarProfiles.lastOperation = { [250] = "all" }
  characters.other.db.actionBarProfiles.replacementPending = { [250] = true }
  characters.other.db.actionBarProfiles.restoreCharacterMacros = false
  Switch("other", { [1] = { kind = "spell", id = 100 }, [2] = { kind = "macro", id = 121 },
    [3] = { kind = "spell", id = 101 }, [4] = { kind = "macro", id = 122 }, [6] = { kind = "macro", id = 150 } })
  Check(NoAltRestoreState() and SameCollection(characters.other.macros, originalMacros)
    and slots[2].id == 121 and GetCurrentBindingSet() == 2,
    "old alt restore data must be removed on load without changing macros or bars; spec bindings use character scope")
  local beforeDeletes, beforeCreates, beforeBars, beforeBindings = macroDeletions, creationCount, mutations, bindingWrites
  buttons["Apply This Spec's Backup"]()
  Check(shownPopup and shownPopup.message:find("30", 1, true) and shownPopup.message:find("all 5", 1, true)
    and shownPopup.message:find("not backed up", 1, true) and not shownPopup.message:find("undo", 1, true)
    and macroDeletions == beforeDeletes and mutations == beforeBars and bindingWrites == beforeBindings,
    "opening the choice must show the collection counts without changing macros, bars or bindings")
  ChoosePopup("cancel")
  Check(SameCollection(characters.other.macros, originalMacros) and creationCount == beforeCreates,
    "cancel must leave all current macros intact")

  buttons["Apply This Spec's Backup"]()
  local stale = shownPopup
  Emit("PLAYER_TALENT_UPDATE"); Flush()
  StaticPopupDialogs[stale.which].OnAlt(stale, stale.data)
  Check(not shownPopup and macroDeletions == beforeDeletes, "a canceled generation must invalidate old replacement callbacks")
  buttons["Apply This Spec's Backup"]()
  mainRecord.current.revision = mainRecord.current.revision + 1
  ChoosePopup("replace")
  Check(macroDeletions == beforeDeletes and profiles.issues.apply:find("changed", 1, true),
    "a changed source snapshot must be reviewed again before deleting macros")
  buttons["Apply This Spec's Backup"]()
  characters.other.macros[150].body = "/say changed during prompt"
  ChoosePopup("replace")
  Check(macroDeletions == beforeDeletes, "macros edited after the prompt opens must invalidate its deletion consent")
  characters.other.macros[150].body = originalMacros[150].body
  buttons["Apply This Spec's Backup"]()
  combat = true; ChoosePopup("replace"); combat = false
  Check(macroDeletions == beforeDeletes, "combat beginning during the prompt must prevent macro replacement")
  buttons["Apply This Spec's Backup"]()
  addons.KeyBindProfiles = true; ChoosePopup("replace"); addons.KeyBindProfiles = nil
  Check(macroDeletions == beforeDeletes, "the old binding addon becoming active must prevent replacement")

  local fullTemplate = mainRecord.current
  mainRecord.current = Copy(fullTemplate); mainRecord.current.characterMacrosComplete = nil
  buttons["Apply This Spec's Backup"]()
  Check(not StaticPopupDialogs[shownPopup.which].button3 and shownPopup.message:find("Backup This Spec", 1, true),
    "legacy referenced-only snapshots must offer keeping macros and explain how to obtain a complete replacement source")
  ChoosePopup("cancel"); mainRecord.current = fullTemplate

  buttons["Apply This Spec's Backup"]()
  failDelete = true; ChoosePopup("replace"); failDelete = nil
  Check(NoAltRestoreState() and SameCollection(characters.other.macros, originalMacros)
    and macroDeletions == beforeDeletes and profiles.issues.apply,
    "failed deletion must report failure without saving the alt's macros or keybinds")
  buttons["Apply This Spec's Backup"]()
  failCreate = true; ChoosePopup("replace"); failCreate = nil
  Check(Count(characters.other.macros) == 0 and NoAltRestoreState() and profiles.issues.apply
    and mainRecord.current == fullTemplate and SameCollection(mainRecord.current.macros, template.macros),
    "a failed copy must leave no alt backup and retain the main's complete template for retry")

  core.slash.barprofiles("barprofiles apply")
  ChoosePopup("replace")
  Check(Count(characters.other.macros) == 5 and SameCollection(characters.other.macros, template.macros)
    and not next(profiles.issues), "confirmed replacement must copy every main character macro, including unused and identical duplicate entries")
  local name2, _, body2 = GetMacroInfo(slots[2].id)
  local name3, _, body3 = GetMacroInfo(slots[3].id)
  Check(name2 == "Mouse" and body2 == "/say source one" and name3 == "Mouse" and body3 == "/say source two",
    "replacement must restore cleared macro action buttons using their newly allocated indices")
  Check(SameCollection(originalAccount, accountMacros) and Count(originalAccount) == Count(accountMacros),
    "character replacement must preserve the full account macro collection")
  for id, macro in pairs(originalAccount) do Check(accountMacros[id].name == macro.name and accountMacros[id].body == macro.body, "account macros must not be edited") end
  Check(NoAltRestoreState() and GetCurrentBindingSet() == 2 and not characters.other.bindings["0:LOCAL"],
    "successful replacement must overwrite the dormant character keybinds without retaining the previous setup")
  local successfulCreates = creationCount
  Check(profiles:PromptApply(), "the main's backup must remain available for another manual application")
  ChoosePopup("keep")
  Check(Count(characters.other.macros) == 5 and creationCount == successfulCreates and NoAltRestoreState(),
    "repeated application must reuse the main's macros without retaining an alt restore point")
end

-- Partial apply actions keep the macro collection, action slots and keybinds
-- separate; the main-bars action covers Blizzard bars 1, 2, 3 and 6 only.
do
  specID=250
  Switch("main",{[1]={kind="spell",id=100}})
  SetBinding("ALT-M",nil,0)
  characters.main.macros={
    [121]={name="Bar Macro",icon=1,body="/say bar dependency"},
    [122]={name="Spare Macro",icon=2,body="/say unused source macro"},
  }
  accountMacros[99]={name="Outside bars",icon=3,body="/say unrelated account macro"}
  slots={ [1]={kind="spell",id=102},[6]={kind="macro",id=121},[12]={kind="spell",id=103},
    [13]={kind="spell",id=102},[25]={kind="macro",id=99},[49]={kind="spell",id=103},[60]={kind="spell",id=101},
    [61]={kind="spell",id=102},[72]={kind="spell",id=103},[144]={kind="spell",id=103},
    [145]={kind="spell",id=101},[156]={kind="spell",id=102},[157]={kind="spell",id=103} }
  SetBinding("K","SOURCE_ONLY",0)
  Check(profiles:Capture(true),"the main must save the complete source for partial application")
  accountMacros[99]=nil -- This unused account macro must not block partial actions.
  characters.other.macros={}
  characters.other.selected=1
  characters.other.bindings={["0:Q"]="LOCAL_ALT_BINDING"}
  Switch("other",{[1]={kind="spell",id=100},[6]={kind="spell",id=101},[12]={kind="spell",id=100},
    [13]={kind="spell",id=100},[25]={kind="spell",id=100},[48]={kind="spell",id=100},
    [49]={kind="spell",id=100},[50]={kind="spell",id=100},[60]={kind="spell",id=100},
    [61]={kind="spell",id=100},[62]={kind="spell",id=100},[72]={kind="spell",id=100},[73]={kind="spell",id=100},[144]={kind="spell",id=100},
    [145]={kind="spell",id=100},[146]={kind="item",id=600},[156]={kind="spell",id=100},[157]={kind="spell",id=100},[180]={kind="spell",id=100}})
  -- Make a local edit after the automatic login load to isolate button scope.
  characters.other.bindings={["0:Q"]="LOCAL_ALT_BINDING"};LoadBindings(1);Flush()
  local writes,deletions,accountCount=bindingWrites,macroDeletions,Count(accountMacros)
  buttons["Apply Spec's Main Bars"]()
  Check(not shownPopup and not next(profiles.issues) and slots[1].id==102 and slots[12].id==103
    and slots[49].id==103 and slots[60].id==101 and slots[61].id==102 and slots[72].id==103
    and slots[50]==nil and slots[62]==nil and slots[145].id==101 and slots[156].id==102 and slots[146]==nil,
    "the main-bars action must update bars 1, 2, 3 and 6, including their empty slots")
  for _,slot in ipairs({13,25,48,73,144,157,180}) do Check(slots[slot].id==100,"a main-bars action must preserve out-of-range slots: "..slot) end
  Check(slots[6].kind=="macro" and Count(characters.other.macros)==1 and macroDeletions==deletions,
    "main bars must reuse or add only their required macros without copying the entire collection")
  Check(bindingWrites==writes and GetCurrentBindingSet()==1 and characters.other.bindings["0:Q"]=="LOCAL_ALT_BINDING"
    and NoAltRestoreState(),"partial bar application must not apply keybinds or save the alt's setup")

  local currentBars,beforeBars=Copy(slots),mutations
  buttons["Apply Class Macros"]();ChoosePopup("keep")
  Check(not next(profiles.issues) and Count(characters.other.macros)==2 and mutations==beforeBars
    and bindingWrites==writes and GetCurrentBindingSet()==1 and Count(accountMacros)==accountCount and NoAltRestoreState(),
    "macros-only Keep Existing must add unused saved character macros without applying bars, bindings or account macros")
  Check(Count(slots)==Count(currentBars),"macros-only Keep Existing must preserve the action-slot layout")
  for slot,action in pairs(currentBars) do Check(slots[slot].kind==action.kind and slots[slot].id==action.id,"macros-only must preserve each existing action") end
  characters.other.macros[123]={name="Local Extra",icon=9,body="/say old local"}
  local beforeReplacement=mutations
  buttons["Apply Class Macros"]()
  Check(shownPopup.message:find("clears their old buttons",1,true),"the macro-only replacement prompt must explain native macro-button removal")
  ChoosePopup("replace")
  Check(Count(characters.other.macros)==2 and slots[6]==nil and slots[1].id==102 and slots[145].id==101
    and mutations==beforeReplacement and bindingWrites==writes and GetCurrentBindingSet()==1
    and characters.other.bindings["0:Q"]=="LOCAL_ALT_BINDING",
    "macros-only replacement must clear the old collection while avoiding saved action placement and keybind writes")
  Check(NoAltRestoreState(), "macros-only replacement must not save the old character macro collection or bar layout")
end

-- The main checkbox gates class-specific selections and active-spec backup.
-- Other characters taking a spec over must be reflected by the old main UI.
do
  specID=250
  Switch("main",{[1]={kind="spell",id=100}})
  local records=WhatevrOCDDB.actionBarProfiles.classes[6]
  local mainSetting=settings.WHATEVROCD_ACTION_PROFILES_MAIN
  local bloodSetting=settings.WHATEVROCD_ACTION_PROFILES_SPEC_250
  local unholySetting=settings.WHATEVROCD_ACTION_PROFILES_SPEC_252
  Check(mainSetting.get() and bloodSetting.get() and bloodSetting.group:IsEnabled()
    and buttonEnabled["Backup This Spec"](),"existing main assignments must migrate to checked class-spec choices and an enabled backup button")
  local saved=records[250].current
  mainSetting.set(false);Flush()
  Check(not mainSetting.get() and bloodSetting.get() and not bloodSetting.group:IsEnabled()
    and not buttonEnabled["Backup This Spec"](),"the parent checkbox must grey out spec choices while retaining checked selections and saved data")
  local stamp=saved.capturedAt
  slots[1].id=101;Emit("ACTIONBAR_SLOT_CHANGED",1);Emit("UPDATE_BINDINGS");Flush()
  Check(records[250].current==saved and saved.capturedAt==stamp and saved.slots[1].id==100,
    "turning main mode off must stop automatic publication without deleting the backup")
  Check(not profiles:SetMainSpec(251,true),"disabled spec checkboxes must also reject changes at the controller level")
  mainSetting.set(true);Flush()
  Check(bloodSetting.group:IsEnabled() and buttonEnabled["Backup This Spec"](),"enabling the parent must reactivate retained main specs")

  do
    local previousPanel,displayedBackupEnabled=core.SettingsPanel
    core.SettingsPanel={RefreshValues=function() displayedBackupEnabled=buttonEnabled["Backup This Spec"]() end}
    local function SelectBlood(value)
      bloodSetting.set(value)
      core.SettingsPanel:RefreshValues() -- The proxy refreshes once immediately after a click.
    end
    SelectBlood(false);Flush()
    Check(not displayedBackupEnabled,"unchecking the active main spec must disable its visible backup button")
    SelectBlood(true)
    Check(not displayedBackupEnabled,"the button must remain disabled while the newly checked spec is settling")
    Flush()
    Check(displayedBackupEnabled,"finishing spec selection must enable the visible backup button without another click or reload")
    addons.KeyBindProfiles=true
    SelectBlood(false);Flush();SelectBlood(true);Flush()
    Check(displayedBackupEnabled,"settling with Key Bind Profiles loaded must enable the visible manual-backup button too")
    addons.KeyBindProfiles=nil
    SelectBlood(false);Flush()
    combat=true;SelectBlood(true);Flush()
    Check(not displayedBackupEnabled,"a main assignment blocked by combat must keep the visible backup button disabled")
    combat=false;Emit("PLAYER_REGEN_ENABLED");Flush()
    Check(displayedBackupEnabled,"leaving combat must refresh the backup button after the selected spec becomes ready")
    core.SettingsPanel=previousPanel
  end

  local foreign=records[252].current
  records[252].source={guid="Player-other",name="Other-Realm"}
  records[252].current=Copy(foreign);records[252].current.guid="Player-other"
  Check(not unholySetting.get(),"the checkbox must show the actual source character rather than a stale per-character preference")
  unholySetting.set(true);Flush()
  Check(unholySetting.get() and records[252].source.guid=="Player-main" and records[252].current==nil
    and records[252].history[1].guid=="Player-other", "selecting an inactive spec must assign its source and retain the prior source in history without copying active-spec bars")
  Check(profiles:GetPaneStatus():find("Unholy: main; source: main-Realm; last backup: not saved.",1,true),
    "a checked inactive spec without its own capture must report not saved instead of borrowing the active spec's timestamp")
  specID=252;slots[1]={kind="spell",id=103};Emit("PLAYER_SPECIALIZATION_CHANGED","player");Flush()
  Check(records[252].current and records[252].current.specID==252 and records[252].current.slots[1].id==103
    and buttonEnabled["Backup This Spec"](),"the inactive choice must capture only after its own spec becomes active")
  unholySetting.set(false);Flush()
  Check(mainSetting.get() and not unholySetting.get() and not buttonEnabled["Backup This Spec"]()
    and records[252].current,"the backup button must be disabled when the parent is checked but the active spec is not selected")
  specID=250;slots[1]={kind="spell",id=100};Emit("PLAYER_SPECIALIZATION_CHANGED","player");Flush()
  local revision,beforeStamp=records[250].current.revision,records[250].current.capturedAt
  local oldPanel,displayedStatus,displayedControllers=core.SettingsPanel
  core.SettingsPanel={RefreshValues=function()
    displayedStatus,displayedControllers=profiles:GetPaneStatus(),profiles:GetControllerList()
  end}
  buttons["Backup This Spec"]()
  core.SettingsPanel=oldPanel
  Check(records[250].current.capturedAt>beforeStamp and records[250].current.revision==revision,
    "an explicit unchanged backup must refresh its timestamp without creating a duplicate history version")
  local latest=date("%b %d %H:%M",records[250].current.capturedAt)
  Check(displayedStatus and displayedStatus:find("Blood: main; source: main-Realm; last backup: "..latest,1,true)
    and displayedControllers:find("Last backed up: "..latest,1,true),
    "clicking Backup This Spec must refresh both visible timestamps before the callback returns")
  local pane=profiles:GetPaneStatus()
  Check(pane:find("Nov 07 14:",1,true) and not pane:lower():find("version",1,true),
    "status must show month/day/hour/minute instead of revision or version counts")
  Check(pane:find("Blood: main;",1,true) and pane:find("Frost: main;",1,true) and not pane:find("Unholy:",1,true),
    "the pane must report both checked specs and omit an unchecked spec even when it has an old backup")
  unholySetting.set(true);Flush()
  pane=profiles:GetPaneStatus()
  for index,name in ipairs({"Blood","Frost","Unholy"}) do
    local stamp=date("%b %d %H:%M",records[249+index].current.capturedAt)
    Check(pane:find(name..": main; source: main-Realm; last backup: "..stamp..".",1,true),
      "each checked spec must display its own saved backup timestamp: "..name)
  end
  unholySetting.set(false);Flush()
  profiles.issues.inline="Inline diagnostic"
  local live
  for _,summary in ipairs(summaries) do if type(summary)=="function" and summary():find("Inline diagnostic",1,true) then live=summary end end
  Check(live and live():find("Inline diagnostic",1,true),"the settings pane must read live profile status and diagnostics")
  profiles.issues.inline=nil

  Switch("other",{[1]={kind="spell",id=101}})
  mainSetting.set(false);Flush()
  Check(not profiles:SetMainSpec(250,true),"a fresh alt cannot claim specs until its main parent is enabled")
  mainSetting.set(true);bloodSetting.set(true);Flush()
  Check(records[250].source.guid=="Player-other" and records[250].current.guid=="Player-other"
    and buttonEnabled["Backup This Spec"](),"a second character can explicitly take over one selected main spec")
  Switch("main",{[1]={kind="spell",id=100}})
  Check(not bloodSetting.get() and not buttonEnabled["Backup This Spec"](),"the old main's checkbox and backup button must reflect that spec's new source")
  bloodSetting.set(true);Flush()
  Check(records[250].source.guid=="Player-main" and buttonEnabled["Backup This Spec"](),"checking the spec again must explicitly reassign its main source")
  Check(not profiles:SetMainSpec(999,true) and records[999]==nil,"spec assignments must be limited to the current class's real specs")
  profiles.issues.assignment=nil
  local oldClass,oldCount,oldInfo=UnitClass,C_SpecializationInfo.GetNumSpecializationsForClassID,GetSpecializationInfoForClassID
  UnitClass=function() return "Druid","DRUID",11 end
  C_SpecializationInfo.GetNumSpecializationsForClassID=function() return 4 end
  GetSpecializationInfoForClassID=function(_,index) return ({102,103,104,105})[index],({"Balance","Feral","Guardian","Restoration"})[index] end
  local druid=profiles:GetSpecOptions()
  Check(#druid==4 and druid[4].id==105 and druid[4].name=="Restoration","spec choices must support four-spec classes without hardcoded spec counts")
  UnitClass,C_SpecializationInfo.GetNumSpecializationsForClassID,GetSpecializationInfoForClassID=oldClass,oldCount,oldInfo
end

-- The controller list covers every available class/spec and reads assignments
-- live, without showing realm suffixes or treating paused sources as active.
do
  local oldCount,oldClasses,oldInfo,oldSpecs=GetNumClasses,C_CreatureInfo,GetSpecializationInfoForClassID,C_SpecializationInfo.GetNumSpecializationsForClassID
  GetNumClasses=function() return 6 end
  C_CreatureInfo={GetClassInfo=function(id)
    return {classID=id,className=id==6 and "Death Knight" or id==3 and "Hunter" or "Class "..id}
  end}
  C_SpecializationInfo.GetNumSpecializationsForClassID=function(id) return (id==3 or id==6) and 3 or 0 end
  GetSpecializationInfoForClassID=function(id,index)
    if id==6 then return 249+index,({"Blood","Frost","Unholy"})[index] end
    if id==3 then return 252+index,({"Beast Mastery","Marksmanship","Survival"})[index] end
  end
  local existing=WhatevrOCDDB.actionBarProfiles.classes[3]
  WhatevrOCDDB.actionBarProfiles.classes[3]={
    [253]={source={guid="Player-hunter",name="Huntmain-Tichondrius",enabled=true,selected=true},history={}},
    [254]={source={guid="Player-hunter",name="Huntmain-Tichondrius",enabled=false,selected=true},history={}},
  }
  local hunterBackup=Copy(WhatevrOCDDB.actionBarProfiles.classes[6][250].current)
  hunterBackup.classID,hunterBackup.specID,hunterBackup.guid,hunterBackup.capturedAt=3,253,"Player-hunter",905
  WhatevrOCDDB.actionBarProfiles.classes[3][253].current=hunterBackup
  local function ControllerText() return (profiles:GetControllerList():gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")) end
  local list=ControllerText()
  Check(list:find("Blood Death Knight - main",1,true) and list:find("Frost Death Knight - main",1,true)
    and list:find("Unholy Death Knight - Not assigned",1,true),"the list must show active controllers and unassigned current-class specs")
  Check(list:find("Beast Mastery Hunter - Huntmain",1,true) and list:find("Marksmanship Hunter - Not assigned",1,true)
    and list:find("Survival Hunter - Not assigned",1,true) and not list:find("Tichondrius",1,true),
    "the list must include other classes, omit realms and distinguish paused or unconfigured specs")
  local lines=0;for _ in list:gmatch("[^\n]+") do lines=lines+1 end
  Check(lines==6,"each available spec must have a controller entry with its backup timestamp on the same line")
  Check(list:find("Beast Mastery Hunter - Huntmain    Last backed up: Nov 07 14:05",1,true)
    and list:find("Survival Hunter - Not assigned    Last backed up: Never",1,true),
    "the list must use each controller's own saved timestamp and show Never when a spec has no backup")
  WhatevrOCDDB.actionBarProfiles.classes[3][253].source.name="Newhunter-Proudmoore"
  hunterBackup.capturedAt=906
  Check(ControllerText():find("Beast Mastery Hunter - Newhunter    Last backed up: Nov 07 14:06",1,true),
    "controller names and backup timestamps must update without reopening the pane")
  profiles:SetMainForSpecs(false);Flush()
  list=ControllerText()
  Check(list:find("Blood Death Knight - Not assigned",1,true) and list:find("Beast Mastery Hunter - Newhunter",1,true),
    "pausing this character must update only its own controller entries")
  profiles:SetMainForSpecs(true);Flush()
  WhatevrOCDDB.actionBarProfiles.classes[3]=existing
  GetNumClasses,C_CreatureInfo,GetSpecializationInfoForClassID,C_SpecializationInfo.GetNumSpecializationsForClassID=oldCount,oldClasses,oldInfo,oldSpecs
end

-- Clearing is explicit, covers normal hidden pages, and never deletes macros
-- or changes the source while cleaning an alt.
do
  specID=250
  local allSlots={}
  for slot=1,180 do allSlots[slot]={kind="spell",id=100} end
  allSlots[1]={kind="macro",id=999,reportedID=0,subtype=""}
  allSlots[25]={kind="outfit",id=55}
  allSlots[49]={kind="item",id=700}
  allSlots[61]={kind="spell",id=3000}
  allSlots[73]={kind="spell",id=0,subtype="pet"}
  Switch("other",allSlots)
  local mainBackup=WhatevrOCDDB.actionBarProfiles.classes[6][250].current
  local accountCount,characterCount=Count(accountMacros),Count(characters.other.macros)
  local writes,before=bindingWrites,mutations
  Check(buttonEnabled["Clear All Action Bars"]() and buttonEnabled["Clear All Keybinds"](),
    "both clearing controls must be available on a ready alt without assigning it as main")
  buttons["Clear All Action Bars"]()
  Check(shownPopup and mutations==before,"opening Clear All Action Bars must request confirmation without changing slots")
  ChoosePopup("cancel")
  Check(Count(slots)==180 and mutations==before,"canceling a clear must leave every action in place")
  local previousPanel,displayedClearEnabled=core.SettingsPanel
  core.SettingsPanel={RefreshValues=function() displayedClearEnabled=buttonEnabled["Clear All Action Bars"]() end}
  cursor={kind="item",id=987};Emit("CURSOR_CHANGED");buttons["Clear All Action Bars"]()
  Check(not shownPopup and cursor.id==987 and mutations==before,"clearing must reject an occupied cursor without discarding it")
  Check(not displayedClearEnabled,"an occupied cursor must disable the visible clear control")
  cursor=nil;Emit("CURSOR_CHANGED")
  Check(displayedClearEnabled,"emptying the cursor must re-enable clear controls without another click or reload")
  core.SettingsPanel=previousPanel
  buttons["Clear All Action Bars"]();combat=true;ChoosePopup("clear");combat=false
  Check(mutations==before and profiles.issues.clear,"combat starting after confirmation opens must prevent clearing")
  buttons["Clear All Action Bars"]()
  local stale=shownPopup
  specID=251;Emit("PLAYER_SPECIALIZATION_CHANGED","player");Flush()
  StaticPopupDialogs[stale.which].OnAccept(stale,stale.data)
  Check(mutations==before,"a stale confirmation must not clear a different spec")
  specID=250;Emit("PLAYER_SPECIALIZATION_CHANGED","player");Flush()
  writes=bindingWrites -- Spec transitions load keybinds independently of Clear.
  local hasAction=C_ActionBar.HasAction
  C_ActionBar.HasAction=function(slot) if slot==180 then error("unreadable occupancy") end;return hasAction(slot) end
  Check(not profiles:Clear("bars") and mutations==before,"unreadable slot occupancy must reject clearing before its first mutation")
  C_ActionBar.HasAction=hasAction
  local pickup=PickupAction;PickupAction=function() end
  Check(not profiles:Clear("bars") and Count(slots)==180 and profiles.issues.clear,
    "a rejected native action pickup must be reported rather than claiming the bars were cleared")
  PickupAction=pickup
  buttons["Clear All Action Bars"]();ChoosePopup("clear")
  for slot=1,180 do
    Check((slots[slot]~=nil)==(slot>=121 and slot<=144),"all normal pages must empty while temporary override/vehicle slots stay intact: "..slot)
  end
  Check(cursor==nil and petBarMutations==0 and bindingWrites==writes and Count(accountMacros)==accountCount
    and Count(characters.other.macros)==characterCount and NoAltRestoreState() and not profiles.issues.clear
    and WhatevrOCDDB.actionBarProfiles.classes[6][250].current==mainBackup,
    "clearing an alt's bars must preserve native pet bars, macros, keybinds and the main backup without retaining an alt setup")
  before=mutations
  Check(profiles:Clear("bars") and mutations==before,"clearing already empty normal pages must not pick up temporary actions")
end

-- Clear action-bar keybinds in character scope, preserving the active controls
-- even when the account set was selected and dormant character controls differ.
do
  local previousAccount=Copy(accountBindings)
  accountBindings={
    ["0:W"]="MOVEFORWARD",["0:ENTER"]="OPENCHAT",["1:R"]="HOUSING",
    ["0:1"]="ACTIONBUTTON1",["0:SHIFT-1"]="ACTIONBUTTON1",["0:PAD1"]="ACTIONBUTTON1",
    ["0:F"]="MULTIACTIONBAR1BUTTON12",["0:G"]="MULTIACTIONBAR2BUTTON1",["0:H"]="MULTIACTIONBAR7BUTTON12",
    ["0:C"]="CLICK MultiBar5Button2:LeftButton",["0:M"]="MACRO 999",
    ["0:ADDON"]="CLICK CustomPanelButton1:LeftButton",["0:P"]="BONUSACTIONBUTTON1",["0:X"]="EXTRAACTIONBUTTON1",
  }
  local shared=Copy(accountBindings)
  characters.other.selected=1;characters.other.bindings={["0:Q"]="DORMANT_CHARACTER_CONTROL"}
  Switch("other",{[1]={kind="spell",id=100}})
  characters.other.bindings={["0:Q"]="DORMANT_CHARACTER_CONTROL"};LoadBindings(1);Flush()
  local before=bindingWrites
  buttons["Clear All Keybinds"]();ChoosePopup("cancel")
  Check(bindingWrites==before and GetCurrentBindingSet()==1,"canceling keybind clearing must preserve bindings and the selected set")
  addons.KeyBindProfiles=true;buttons["Clear All Keybinds"]()
  Check(not shownPopup and bindingWrites==before and not buttonEnabled["Clear All Keybinds"](),
    "the old binding writer must block clearing keybinds")
  addons.KeyBindProfiles=nil
  buttons["Clear All Keybinds"]();ChoosePopup("clear")
  for _,key in ipairs({"1","SHIFT-1","PAD1","F","G","H","C"}) do
    Check(characters.other.bindings["0:"..key]==nil,"all primary, secondary, gamepad and normal native-button click bindings must clear: "..key)
  end
  for _,key in ipairs({"0:W","0:ENTER","1:R","0:M","0:ADDON","0:P","0:X"}) do
    Check(characters.other.bindings[key]==shared[key],"non-action-bar controls must keep their original active commands: "..key)
  end
  for key,command in pairs(shared) do Check(accountBindings[key]==command,"clearing must never edit account bindings: "..key) end
  Check(GetCurrentBindingSet()==2 and not characters.other.bindings["0:Q"] and slots[1].id==100
    and not profiles.issues.clear and NoAltRestoreState(),"clearing must save character scope without changing actions or retaining dormant alt controls")
  characters.other.bindings["0:1"]="ACTIONBUTTON1";failBinding=true
  Check(not profiles:Clear("bindings") and profiles.issues.clear,"a rejected binding change must be reported")
  failBinding=false;failSave=true
  Check(not profiles:Clear("bindings") and profiles.issues.clear,"a failed keybind save must be reported")
  failSave=false
  local save,saves=SaveBindings,0
  SaveBindings=function(which) saves=saves+1;return save(which) end
  Check(profiles:Clear("bindings") and saves==1,"retrying after a failed save must persist even when the live action-bar bindings are already empty")
  SaveBindings=save;accountBindings=previousAccount
  Switch("main",{[1]={kind="spell",id=100}})
  SetBinding("1","ACTIONBUTTON1",0);SetBinding("W","MOVEFORWARD",0)
  Check(profiles:Capture(true) and profiles:Clear("bindings"),"a designated main must support explicit clearing too")
  local main=WhatevrOCDDB.actionBarProfiles.classes[6][250].current
  Check(not main.bindings["0:1"] and main.bindings["0:W"].command=="MOVEFORWARD",
    "a main's cleared action-bar bindings must be recorded in its own per-spec backup")
  Check(profiles:Clear("bars") and slots[1]==nil and WhatevrOCDDB.actionBarProfiles.classes[6][250].current==main,
    "clearing a main's bars must not automatically publish an empty replacement backup")
end

-- Talents are optional backup data and are imported only by their own button.
-- The simulated native UI completes imports separately from the button click.
do
  local oldClassTalents,oldTraits,oldUtil,oldFrame=C_ClassTalents,C_Traits,PlayerSpellsUtil,PlayerSpellsFrame
  local exports={[101]="BLOOD1",[102]="ALT1",[201]="FROST1",[202]="ALTFROST1"}
  local staged,failExport,editable,capacity=false,false,true,true
  local imports,loads,opens,requested,selected=0,0,0,nil,nil
  local rejectImport,frameReady,commitBusy=false,true,false
  local configs,info={},{}
  local function ActiveConfig() return (specID==250 and 100 or 200)+(player=="main" and 1 or 2) end
  C_ClassTalents={
    GetActiveConfigID=ActiveConfig,
    CanEditTalents=function() return editable,"Talents locked by the game" end,
    CanCreateNewConfig=function() return capacity end,
    GetConfigIDsBySpecID=function(id) Check(id==specID,"loadout lookup must use the current spec");return configs end,
  }
  C_Traits={
    ConfigHasStagedChanges=function() return staged end,
    GenerateImportString=function(id) if failExport then error("export unavailable") end;return exports[id] end,
    GetConfigInfo=function(id) return info[id] end,
  }
  local native={
    GetConfigID=function() return frameReady and ActiveConfig() or nil end,
    GetSpecID=function() return specID end,
    IsInspecting=function() return false end,
    IsCommitInProgress=function() return commitBusy end,
    ImportLoadout=function(_,text,name)
      imports=imports+1
      Check(name:find("WhatevrOCD",1,true),"imported loadouts must have an identifiable name")
      if rejectImport then return false end
      requested=text;return true
    end,
    SetSelectedSavedConfigID=function(_,id,auto,skip) Check(auto and skip,"reuse must separate native selection from loading");selected=id end,
    LoadConfigInternal=function(_,id,auto) Check(auto,"native talent loading must request application");loads=loads+1;requested=exports[id];return true end,
  }
  PlayerSpellsUtil={OpenToClassTalentsTab=function() opens=opens+1;PlayerSpellsFrame={TalentsFrame=native} end}
  specID=250;Switch("main",{[1]={kind="spell",id=100}})
  local record=WhatevrOCDDB.actionBarProfiles.classes[6][250]
  Check(record.current.talents=="BLOOD1","a main backup must include the active applied talent export")
  local revision=record.current.revision
  Check(profiles:Capture(true) and record.current.revision==revision,"unchanged talents must not create duplicate backup versions")
  exports[101]="BLOOD2"
  Check(profiles:Capture(true) and record.current.revision==revision+1 and record.current.talents=="BLOOD2",
    "changing only the applied talents must create a new backup version")
  staged=true;exports[101]="UNAPPLIED"
  slots[1]={kind="spell",id=101}
  Check(profiles:Capture(true) and record.current.talents=="BLOOD2" and record.current.slots[1].id==101
    and profiles.issues.talentsBackup:find("Unapplied",1,true),
    "pending talent edits must retain the last applied build while allowing bars and keybinds to back up")
  staged=false;exports[101]="BLOOD2";failExport=true
  Check(profiles:Capture(true) and record.current.talents=="BLOOD2" and profiles.issues.talentsBackup,
    "an export failure must preserve the prior talent build without losing the rest of the backup")
  failExport=false;Check(profiles:Capture(true) and not profiles.issues.talentsBackup,"a later complete export must clear the diagnostic")
  local template=record.current
  characters.other.macros=Copy(characters.main.macros)
  Switch("other",{[1]={kind="spell",id=100}})
  local savedTalents=template.talents
  template.talents=nil
  Check(not buttonEnabled["Apply Talents"]() and not profiles:ApplyTalentsLoadout(),
    "old backups must request a fresh main capture before enabling talent import")
  Check(profiles:Apply() and imports==0 and loads==0,"full restore must keep working with an older backup without talents")
  template.talents=savedTalents
  Check(profiles:Apply() and profiles:Apply(nil,false,"bars") and profiles:Apply(nil,false,"macros")
    and imports==0 and loads==0,"full, main-bars and macros-only restore must never import the saved talents")
  template.talents={invalid=true}
  Check(not profiles:CanApplyTalents() and profiles:Apply() and imports==0,
    "malformed optional talent data must disable talent import without blocking the normal full restore")
  template.talents=savedTalents
  Check(buttonEnabled["Apply Talents"](),"a matching alt with a talent backup must have an enabled standalone button")
  local beforeBars,beforeBindings,beforeCreates=mutations,bindingWrites,creationCount
  combat=true;Check(not profiles:ApplyTalentsLoadout() and imports==0,"combat must block talent imports");combat=false
  cursor={kind="item",id=987}
  Check(not profiles:ApplyTalentsLoadout() and cursor.id==987 and imports==0,"a busy cursor must be preserved when rejecting an import");cursor=nil
  staged=true
  Check(not profiles:ApplyTalentsLoadout() and imports==0,"importing must never discard the alt's unapplied talent edits");staged=false
  editable=false
  Check(not profiles:ApplyTalentsLoadout() and profiles.issues.talentsApply=="Talents locked by the game" and imports==0,
    "native talent restrictions must be reported before starting an import");editable=true
  frameReady=false
  Check(not profiles:ApplyTalentsLoadout() and imports==0,"a loading talent frame must not receive an import");frameReady=true
  commitBusy=true
  Check(not profiles:ApplyTalentsLoadout() and imports==0,"a native commit in progress must prevent another import");commitBusy=false
  capacity=false
  Check(not profiles:ApplyTalentsLoadout() and imports==0 and profiles.issues.talentsApply:find("Free a loadout slot",1,true),
    "a full loadout list must produce a diagnostic without deleting or overwriting a loadout");capacity=true
  rejectImport=true
  Check(not profiles:ApplyTalentsLoadout() and imports==1 and profiles.issues.talentsApply,"a rejected native import must be reported");rejectImport=false
  buttons["Apply Talents"]()
  Check(imports==2 and requested=="BLOOD2" and not buttonEnabled["Apply Talents"](),
    "the standalone button must import the backed-up build and disable itself during native application")
  Check(not profiles:ApplyTalentsLoadout() and imports==2,"repeated clicks during import must not create duplicate loadouts")
  exports[102]=requested;Emit("TRAIT_CONFIG_UPDATED",102);Flush()
  Check(buttonEnabled["Apply Talents"]() and not profiles.issues.talentsApply and record.current==template
    and NoAltRestoreState() and mutations==beforeBars and bindingWrites==beforeBindings and creationCount==beforeCreates,
    "completing a talent import must leave addon bars, macros, keybinds and source ownership alone without backing up the alt")
  Check(profiles:ApplyTalentsLoadout() and imports==2 and loads==0,"an already matching active build must not be imported again")

  exports[102]="OTHERBUILD";configs={301};exports[301]="BLOOD2";info[301]={usesSharedActionBars=true}
  capacity=false
  Check(profiles:ApplyTalentsLoadout() and selected==301 and loads==1 and imports==2,
    "a matching existing shared-bar loadout must be reused even if the loadout list is full")
  exports[102]=requested;Flush()
  exports[102]="OTHERBUILD";info[301].usesSharedActionBars=false
  Check(not profiles:ApplyTalentsLoadout() and loads==1 and imports==2,
    "talents-only import must not activate an existing loadout's separate native bar layout")
  configs={};capacity=true
  Check(profiles:ApplyTalentsLoadout(),"an explicit import must be available after freeing capacity")
  Emit("CONFIG_COMMIT_FAILED",102)
  Check(profiles.issues.talentsApply:find("failed",1,true) and buttonEnabled["Apply Talents"](),
    "a failed native commit must end the operation and re-enable explicit retry")
  local calls=imports
  Check(profiles:ApplyTalentsLoadout(),"an accepted import must be verified until completion or timeout")
  for _=1,25 do
    local queued=timers;timers={}
    if not next(queued) then break end
    for _,timer in pairs(queued) do timer.callback() end
  end
  Check(imports==calls+1 and profiles.issues.talentsApply:find("not finished",1,true) and not next(timers),
    "an incomplete native import must time out without retrying protected writes or polling indefinitely")
  Check(profiles:ApplyTalentsLoadout(),"another explicit click may retry a timed-out import")
  specID=251;Emit("PLAYER_SPECIALIZATION_CHANGED","player");Flush()
  Check(profiles.issues.talentsApply and not buttonEnabled["Apply Talents"](),
    "switching specs must stop monitoring the old import and use only the new spec's backup")
  specID=250;Emit("PLAYER_SPECIALIZATION_CHANGED","player");Flush()
  Check(profiles:ApplyTalentsLoadout(),"returning to the original spec must allow a fresh explicit import")
  calls=imports
  module:OnDisable();Flush()
  Check(imports==calls and not next(timers),"disabling the module must cancel talent verification callbacks")
  module:OnEnable();Flush()
  Check(imports==calls,"reenabling must not automatically apply an alt's talents")

  -- Reassigning a source while it has pending edits must not inherit the old
  -- main's talent string as if it were the new main's applied build.
  specID=251;Switch("other",{[1]={kind="spell",id=100}})
  local frost=WhatevrOCDDB.actionBarProfiles.classes[6][251]
  frost.current.talents="FOREIGNBUILD";staged=true
  Check(profiles:AssignMain() and frost.current.guid=="Player-other" and frost.current.talents==nil,
    "a newly assigned main with unapplied edits must not copy talent data from the previous source")
  staged=false;specID=250
  C_ClassTalents,C_Traits,PlayerSpellsUtil,PlayerSpellsFrame=oldClassTalents,oldTraits,oldUtil,oldFrame
  Switch("main",{[1]={kind="spell",id=100}})
end

-- Login/reload talent notices are max-level, read-only and once per session.
do
  local oldClass,oldTraits,oldLevel,oldMaximum=C_ClassTalents,C_Traits,UnitLevel,GetMaxLevelForLatestExpansion
  local oldUtil,oldLoader=PlayerSpellsUtil,C_AddOns.LoadAddOn
  local record=WhatevrOCDDB.actionBarProfiles.classes[6][250]
  local savedTalents,savedGUID=record.current.talents,record.current.guid
  record.current.talents="BACKUPBUILD"
  local level,maximum,current=90,90,"DIFFERENTBUILD"
  local staged,failExport,delayed=false,false,0
  local exports,uiWrites=0,0
  UnitLevel=function(unit) Check(unit=="player","talent notices must check the player's real level");return level end
  GetMaxLevelForLatestExpansion=function() return maximum end
  C_ClassTalents={GetActiveConfigID=function() return 100+specID end}
  C_Traits={ConfigHasStagedChanges=function() return staged end,
    GenerateImportString=function()
      exports=exports+1
      if failExport then error("talents unavailable") end
      if delayed>0 then delayed=delayed-1;return nil end
      return current
    end}
  PlayerSpellsUtil={OpenToClassTalentsTab=function() uiWrites=uiWrites+1;error("a notice must not open talents") end}
  C_AddOns.LoadAddOn=function() uiWrites=uiWrites+1;error("a notice must not load native UI") end
  local function Login(initial,reloading)
    specID=250;Switch("alt",{[1]={kind="spell",id=101}})
    local count=#errors
    Emit("PLAYER_ENTERING_WORLD",initial,reloading);Flush()
    return count
  end
  specID=250;Switch("alt",{[1]={kind="spell",id=101}})
  local baseline=#errors
  local source=record.current
  local beforeBars,beforeBindings,beforeMacros=mutations,bindingWrites,creationCount
  Emit("PLAYER_LOGIN");Emit("PLAYER_ENTERING_WORLD",true,false);Flush()
  Check(#errors==baseline+1 and errors[#errors]=="Your talents do not match the spec backup.",
    "a max-level login must print the requested notice once for a different applied build")
  Check(record.current==source and source.talents=="BACKUPBUILD" and mutations==beforeBars and bindingWrites==beforeBindings
    and creationCount==beforeMacros and uiWrites==0,"talent comparison must not import, open UI, change bindings/bars/macros or update the source")
  Emit("PLAYER_ENTERING_WORLD",true,false);Emit("PLAYER_ENTERING_WORLD",false,false)
  Emit("TRAIT_CONFIG_UPDATED");Flush()
  specID=251;Emit("PLAYER_SPECIALIZATION_CHANGED","player");Flush()
  Check(#errors==baseline+1,"duplicate startup events, zoning, talent edits and spec changes must not repeat the login notice")

  baseline=Login(false,true)
  Check(#errors==baseline+1,"a UI reload must check talents even if PLAYER_LOGIN was already missed")
  current="BACKUPBUILD";baseline=Login(true,false)
  Check(#errors==baseline,"matching talent builds must remain silent")
  current="DIFFERENTBUILD";Emit("TRAIT_CONFIG_UPDATED");Flush()
  Check(#errors==baseline,"editing talents later in the session must not trigger a login warning")
  level=89;baseline=Login(true,false)
  Check(#errors==baseline,"characters below the level cap must not receive talent mismatch notices")
  level=90;Emit("PLAYER_LEVEL_UP",90);Flush()
  Check(#errors==baseline,"reaching max level later must not start a login check")
  level,maximum=100,100;baseline=Login(false,true)
  Check(#errors==baseline+1,"the level cap must come from the current expansion API rather than a hardcoded level")
  level,maximum=90,nil;baseline=Login(true,false)
  Check(#errors==baseline and not next(timers),"an unknown level cap must finish bounded retries silently")
  maximum=90;record.current.talents=nil;baseline=Login(true,false)
  Check(#errors==baseline,"a backup without talents must not produce a mismatch notice")
  record.current.talents="BACKUPBUILD";record.current.guid="Player-foreign";baseline=Login(true,false)
  Check(#errors==baseline,"a stale snapshot from another source must not be compared")
  record.current.guid=savedGUID
  delayed=2;baseline=Login(true,false)
  Check(#errors==baseline+1 and delayed==0,"login comparison must retry while the active talent export is loading")
  failExport=true;local beforeExports=exports;baseline=Login(true,false)
  Check(#errors==baseline and exports>beforeExports and exports-beforeExports<50 and not next(timers),
    "persistently unavailable talents must finish bounded retries without a false warning or idle polling")
  failExport=false;staged=true;baseline=Login(true,false)
  Check(#errors==baseline and not next(timers),"unapplied talent edits must not be compared as the active build")
  staged=false
  specID=250;Switch("alt",{[1]={kind="spell",id=101}});baseline=#errors
  Emit("PLAYER_LOGIN");specID=251;Emit("PLAYER_SPECIALIZATION_CHANGED","player");Flush()
  Check(#errors==baseline,"a queued login notice must not warn about a different spec after a transition")
  specID=250;Switch("alt",{[1]={kind="spell",id=101}});baseline=#errors
  Emit("PLAYER_LOGIN")
  local stale=timers["actionBarProfiles.talentNotice.check"]
  module:OnDisable();if stale then stale.callback() end;Flush()
  Check(#errors==baseline and not next(timers),"disabling must cancel pending and stale talent notice callbacks")
  module:OnEnable();Flush();Emit("PLAYER_ENTERING_WORLD",false,false);Flush()
  Check(#errors==baseline,"enabling during an existing session or zoning must not start a login notice")
  Emit("PLAYER_LOGIN");settings.WHATEVROCD_ACTION_PROFILES.set(false);Flush()
  Check(#errors==baseline and not next(timers),"disabling the settings checkbox must cancel queued notices too")
  settings.WHATEVROCD_ACTION_PROFILES.set(true);Flush()
  Check(uiWrites==0,"all talent-notice paths must remain read-only without loading talent UI")
  record.current.talents=savedTalents;record.current.guid=savedGUID
  C_ClassTalents,C_Traits,UnitLevel,GetMaxLevelForLatestExpansion=oldClass,oldTraits,oldLevel,oldMaximum
  PlayerSpellsUtil,C_AddOns.LoadAddOn=oldUtil,oldLoader
  specID=250;Switch("main",{[1]={kind="spell",id=100}})
end

-- CDM backup must not enter native Lua getters or refresh live viewers.
-- Apply writes an isolated native-format bank and waits for a manual reload.
do
  local oldSettings,oldAPI,oldEncoding,oldRegistry,oldReload=CooldownViewerSettings,C_CooldownViewer,C_EncodingUtil,EventRegistry,ReloadUI
  local oldLoader,oldCompression=C_AddOns.LoadAddOn,Enum.CompressionMethod
  local function Layout(id,tag,first)
    return {layoutID=id,layoutName="Personal "..id,classAndSpecTag=tag,
      orderedCooldownIDs={first,first+1},cooldownInfo={[first]={category=1,alerts={{event=1,soundID=42}}}},
      hiddenGroupBuffs={[42]=true},groupBuffVisualAlerts={[42]={{event=2,color={r=1,g=0,b=0}}}}}
  end
  -- Native save-format fixtures, including a different spec that must survive.
  local function Bank(first,second)
    return {[1]=5,[2]={[61]=10,[62]=20},[4]={[10]="Personal 10",[20]="Personal 20"},[3]={
      [61]={[10]={[1]={first,first+1},[2]={[1]={first}},[3]={[first]={{event=1,soundID=42}}},
        [4]={[42]=true},[5]={[42]={{event=2,color={r=1,g=0,b=0}}}}}},
      [62]={[20]={[1]={second,second+1},[2]={[1]={second}},[3]={[second]={{event=1,soundID=42}}}}}}}
  end
  local stores={main={layouts={[10]=Layout(10,61,101),[20]=Layout(20,62,201)},active={[61]=10,[62]=20}},
    other={layouts={[10]=Layout(10,61,301),[20]=Layout(20,62,401)},active={[61]=10,[62]=20}}}
  local function Store() return stores[player] end
  local function Tag() return 60+GetSpecialization() end
  local writes,reloads,nativeCalls,loads=0,0,0,0
  local failSet,badReadback,failEncode,shown=false,false,false,false
  local wire,sequence={},0
  local function Encode(bank)
    sequence=sequence+1;local token="bank"..sequence;wire[token]=Copy(bank);return "1|"..token
  end
  local function Decode(serialized) return Copy(wire[serialized:sub(3)]) end
  stores.main.saved=Encode(Bank(101,201));stores.other.saved=Encode(Bank(301,401))
  Enum.CompressionMethod={Deflate=1}
  C_EncodingUtil={
    DecodeBase64=function(token) Check(wire[token],"native bank must use encoding 1");return token end,
    DecompressString=function(token,method) Check(method==1,"native deflate decoding is required");return token end,
    DeserializeCBOR=function(token) return Copy(wire[token]) end,
    SerializeCBOR=function(bank) if failEncode then return nil end;return Encode(bank):sub(3) end,
    CompressString=function(token,method) Check(method==1,"native deflate encoding is required");return token end,
    EncodeBase64=function(token) return token end,
  }
  C_CooldownViewer={GetLayoutData=function() return Store().saved end,
    SetLayoutData=function(value)
      if failSet then error("native save rejected") end
      writes=writes+1;Store().saved=badReadback and "1|discarded" or value
    end}
  ReloadUI=function() reloads=reloads+1 end
  local function Poison(_,key)
    if type(key)=="string" and key:match("^[A-Z]") then
      return function() nativeCalls=nativeCalls+1;error("unsafe native CDM method: "..key) end
    end
  end
  local provider=setmetatable({}, {__index=Poison})
  local settingsUI=setmetatable({dataProvider=provider,IsShown=function() return shown end},{__index=Poison})
  for _,store in pairs(stores) do
    store.manager=setmetatable({layouts=store.layouts,lastActiveLayoutIDsPerSpec=store.active,hasPendingChanges=false}, {__index=Poison})
  end
  local function ReadyNative(who)
    local store=stores[who]
    store.manager.currentSpecTag=Tag();store.manager.activeLayoutID=store.active[Tag()]~=0 and store.active[Tag()] or nil
    settingsUI.layoutManager=store.manager
  end
  local function NativeSwitch(who)
    ReadyNative(who);Switch(who,{[1]={kind="spell",id=100}})
  end
  local function FinishReload()
    shownPopup=nil
    -- Only the native startup, simulated here, recreates the live graph.
    local store=Store();local bank=Decode(store.saved)
    store.layouts={};store.active=Copy(bank[2])
    for tag,layouts in pairs(bank[3] or {}) do for id,saved in pairs(layouts) do
      local layout={layoutID=id,layoutName=bank[4][id],classAndSpecTag=tag,orderedCooldownIDs=Copy(saved[1]),
        hiddenGroupBuffs=Copy(saved[4]),groupBuffVisualAlerts=Copy(saved[5])}
      for category,ids in pairs(saved[2] or {}) do for _,cooldownID in ipairs(ids) do
        layout.cooldownInfo=layout.cooldownInfo or {};layout.cooldownInfo[cooldownID]={category=category}
      end end
      for cooldownID,alerts in pairs(saved[3] or {}) do
        layout.cooldownInfo=layout.cooldownInfo or {};layout.cooldownInfo[cooldownID]=layout.cooldownInfo[cooldownID] or {}
        layout.cooldownInfo[cooldownID].alerts=Copy(alerts)
      end
      store.layouts[id]=layout
    end end
    store.manager.layouts=store.layouts;store.manager.lastActiveLayoutIDsPerSpec=store.active
    ReadyNative(player);Emit("PLAYER_ENTERING_WORLD",false,true);Flush()
  end
  local registry={callbacks={}}
  function registry:RegisterCallback(event,callback,owner) self.callbacks[event]=self.callbacks[event] or {};self.callbacks[event][owner]=callback end
  function registry:UnregisterCallback(event,owner) if self.callbacks[event] then self.callbacks[event][owner]=nil end end
  function registry:Fire() for owner,callback in pairs(self.callbacks["CooldownViewerSettings.OnDataChanged"] or {}) do callback(owner) end end
  EventRegistry,CooldownViewerSettings=registry,settingsUI
  C_AddOns.LoadAddOn=function() loads=loads+1;error("backup must never load Blizzard's CDM UI from addon execution") end
  specID=250;NativeSwitch("main")
  local record=WhatevrOCDDB.actionBarProfiles.classes[6][250]
  Check(record.current.cdm and record.current.cdm.layout.orderedCooldownIDs[1]==101 and nativeCalls==0,
    "automatic source backup must use settled raw fields without native getter/cache/refresh calls")
  local revision=record.current.revision
  Check(profiles:Capture(true) and record.current.revision==revision,"unchanged CDM must not duplicate main history")
  stores.main.layouts[10].cooldownInfo[101].alerts[1].soundID=99
  Check(record.current.cdm.layout.cooldownInfo[101].alerts[1].soundID==42,"backups must not alias native layout tables")
  registry:Fire();Flush()
  Check(record.current.revision==revision+1 and record.current.cdm.layout.cooldownInfo[101].alerts[1].soundID==99,
    "native source edits must publish automatically without invoking native refreshes")
  stores.main.layouts[10].orderedCooldownIDs={102,101}
  provider.layoutChangeUpdateQueued=true
  Check(profiles:Capture(true) and record.current.cdm.layout.orderedCooldownIDs[1]==101,"queued spec changes must retain the previous CDM backup")
  provider.layoutChangeUpdateQueued=nil;stores.main.manager.currentSpecTag=nil
  Check(profiles:Capture(true) and record.current.cdm.layout.orderedCooldownIDs[1]==101 and stores.main.manager.currentSpecTag==nil,
    "backup during spec changes must never populate Blizzard's lazy spec-tag cache")
  stores.main.manager.currentSpecTag=62
  Check(profiles:Capture(true) and record.current.cdm.specTag==61,"another spec's native state must never replace this spec's backup")
  ReadyNative("main");Check(profiles:Capture(true) and record.current.cdm.layout.orderedCooldownIDs[1]==102,"settled data must capture normally")
  CooldownViewerSettings=nil;Emit("PLAYER_LOGOUT");profiles:Capture(true)
  Check(record.current.cdm.layout.orderedCooldownIDs[1]==102 and loads==0,"logout and manual backup must retain prior CDM without loading native UI")
  CooldownViewerSettings=settingsUI
  stores.main.manager.activeLayoutID=nil;stores.main.active[61]=0
  Check(profiles:Capture(true) and record.current.cdm.isDefault,"native defaults must be backed up explicitly")
  local defaultBackup=Copy(record.current.cdm)
  stores.main.active[61]=10;ReadyNative("main");Check(profiles:Capture(true),"custom layouts must remain capturable after defaults")
  local template,saved=record.current,record.current.cdm
  characters.other.macros=Copy(characters.main.macros);NativeSwitch("other")
  template.cdm=nil
  Check(not buttonEnabled["Apply CDM"]() and not profiles:ApplyCDM() and profiles:Apply() and writes==0,"old snapshots must keep full restore available without CDM")
  template.cdm={version=99}
  Check(not profiles:CanApplyCDM() and profiles:Apply() and writes==0,"malformed optional CDM must not block full restore")
  template.cdm=saved
  Check(profiles:Apply() and profiles:Apply(nil,false,"bars") and profiles:Apply(nil,false,"macros") and writes==0,"only the standalone CDM action may write CDM")
  Check(buttonEnabled["Apply CDM"](),"a matching alt must have the standalone button enabled")
  combat=true;Check(not profiles:ApplyCDM() and writes==0,"combat must block CDM");combat=false
  cursor={kind="item",id=987};Check(not profiles:ApplyCDM() and cursor.id==987 and writes==0,"CDM must preserve an occupied cursor");cursor=nil
  provider.layoutChangeUpdateQueued=true;Check(not profiles:ApplyCDM() and writes==0,"queued native changes must block application");provider.layoutChangeUpdateQueued=nil
  shown=true;Check(not profiles:ApplyCDM() and writes==0,"Blizzard settings must be closed before saving and reloading");shown=false
  Store().manager.hasPendingChanges=true;Check(not profiles:ApplyCDM() and writes==0,"unsaved native edits must not be overwritten by a stale bank");Store().manager.hasPendingChanges=false
  local goodBank=Store().saved
  local future=Decode(goodBank);future[1]=99;Store().saved=Encode(future)
  Check(not profiles:ApplyCDM() and writes==0,"unknown native save versions must not be rewritten");Store().saved=goodBank
  Store().saved="broken"
  Check(not profiles:ApplyCDM() and writes==0,"invalid native storage must be rejected before writing");Store().saved=goodBank
  failEncode=true;Check(not profiles:ApplyCDM() and writes==0,"failed encoding must not change the native store");failEncode=false
  failSet=true;Check(not profiles:ApplyCDM() and reloads==0 and profiles.issues.cdmApply,"failed native persistence must not reload or report success");failSet=false
  buttons["Apply CDM"]()
  Check(shownPopup and shownPopup.message:find("reload",1,true) and writes==0,"the button must explain and confirm its reload before writing")
  ChoosePopup("cancel");Check(writes==0 and reloads==0,"Cancel must leave CDM unchanged")
  Check(profiles:PromptCDM(),"a CDM confirmation must be available")
  local stale=shownPopup;saved.layout.orderedCooldownIDs={101,102};ChoosePopup("keep")
  Check(writes==0 and profiles.issues.cdmApply,"a changed backup must invalidate its pending confirmation")
  saved.layout.orderedCooldownIDs={102,101}
  local beforeBars,beforeBindings,beforeMacros=mutations,bindingWrites,creationCount
  local live=Store().layouts[10];local liveOtherSpec=Store().layouts[20]
  local oldUI=C_UI
  C_UI={Reload=function() reloads=reloads+1 end}
  buttons["Apply CDM"]();ChoosePopup("keep")
  Check(shownPopup and StaticPopupDialogs[shownPopup.which].button1=="Reload UI"
    and StaticPopupDialogs[shownPopup.which].button2=="Later","a verified save must offer a separate reload click")
  local bank=Decode(Store().saved)
  Check(writes==1 and reloads==0 and not profiles.issues.cdmApply and bank[2][61]==10 and bank[4][10]=="Personal 10"
    and bank[3][61][10][1][1]==102 and bank[3][61][10][3][101][1].soundID==99,
    "Apply must save the current layout ID/name with the main's order, categories and alerts")
  Check(bank[3][61][10][4][42] and bank[3][61][10][5][42][1].event==2,"group-buff settings must survive native serialization")
  Check(Store().layouts[10]==live and live.orderedCooldownIDs[1]==301 and Store().layouts[20]==liveOtherSpec and nativeCalls==0,
    "application must not touch the live native layout graph or refresh protected viewers")
  Check(bank[3][62][20][1][1]==401 and bank[2][62]==20 and bank[4][20]=="Personal 20" and saved.layout.orderedCooldownIDs[1]==102
    and NoAltRestoreState() and mutations==beforeBars and bindingWrites==beforeBindings and creationCount==beforeMacros,
    "application must preserve other specs, source data and unrelated components without an alt backup")
  ChoosePopup("keep")
  Check(reloads==1,"only the second click should reload the UI")
  Emit("PLAYER_ENTERING_WORLD",false,false);Flush()
  Check(not profiles:CanApplyCDM() and not profiles:ApplyCDM() and writes==1,"a pending reload must prevent repeated writes")
  FinishReload()
  Check(profiles:ApplyCDM() and writes==1 and reloads==1 and not shownPopup,"an identical applied layout must not duplicate, rewrite or reload")
  local version4=Decode(Store().saved);version4[1]=4
  version4[3][61][10][4]=nil;version4[3][61][10][5]=nil;Store().saved=Encode(version4)
  Check(profiles:ApplyCDM() and writes==2 and Decode(Store().saved)[1]==5 and Decode(Store().saved)[3][61][10][4][42],
    "version 4 banks must upgrade safely and identical live state must not hide unsaved storage differences")
  ChoosePopup("cancel")
  Check(reloads==1 and not profiles:CanApplyCDM(),"Later must preserve the pending save without reloading")
  FinishReload()
  local stalePopupWrites=writes
  Check(profiles:PromptCDM(),"CDM confirmation must open before a spec change")
  local staleSpec=shownPopup
  specID=251;Emit("PLAYER_SPECIALIZATION_CHANGED","player")
  StaticPopupDialogs[staleSpec.which].OnAccept(staleSpec,staleSpec.data)
  Check(writes==stalePopupWrites,"a spec change must invalidate the old CDM confirmation")
  specID=250;ReadyNative(player);Emit("PLAYER_SPECIALIZATION_CHANGED","player");Flush()
  template.cdm=defaultBackup;Check(profiles:ApplyCDM() and Decode(Store().saved)[2][61]==0,"default backups must activate defaults without deleting any layout")
  FinishReload();template.cdm=saved
  local full=Decode(Store().saved)
  for id=21,23 do full[3][62][id]={[1]={401}};full[4][id]="Extra "..id end
  Store().saved=Encode(full)
  local beforeWrites=writes
  Check(not profiles:ApplyCDM() and writes==beforeWrites,"a full native layout bank must not sacrifice another spec")
  full[3][62][23]=nil;full[4][23]=nil;Store().saved=Encode(full)
  Check(profiles:ApplyCDM() and Decode(Store().saved)[2][61]==23,"defaults must receive one new character layout when there is room")
  FinishReload()
  Store().layouts[Store().manager.activeLayoutID].orderedCooldownIDs={301}
  badReadback=true;beforeWrites=writes;local beforeReloads=reloads
  Check(not profiles:ApplyCDM() and writes==beforeWrites+1 and reloads==beforeReloads and profiles.issues.cdmApply:find("did not retain",1,true),
    "failed native readback must not trigger reload or claim success")
  badReadback=false;Store().saved=Encode(full)
  Check(not shownPopup,"failed verification must not prompt for reload")
  C_UI=oldUI
  local sourceRevision=record.current.revision;registry:Fire();Flush()
  Check(record.current.revision==sourceRevision and Store().layouts[Store().manager.activeLayoutID].orderedCooldownIDs[1]==301,"alt CDM edits must never publish or automatically apply")
  specID=251;NativeSwitch("main")
  Check(profiles:AssignMain() and WhatevrOCDDB.actionBarProfiles.classes[6][251].current.cdm.specTag==62
    and WhatevrOCDDB.actionBarProfiles.classes[6][251].current.cdm.layout.orderedCooldownIDs[1]==201 and record.current.cdm==saved,
    "each designated main spec must retain its own CDM configuration")
  module:OnDisable()
  Check(not next(registry.callbacks["CooldownViewerSettings.OnDataChanged"]) and nativeCalls==0 and loads==0,"native UI methods and loading must stay unused for the entire lifecycle")
  CooldownViewerSettings,C_CooldownViewer,C_EncodingUtil,EventRegistry,ReloadUI=oldSettings,oldAPI,oldEncoding,oldRegistry,oldReload
  C_AddOns.LoadAddOn,Enum.CompressionMethod=oldLoader,oldCompression;specID=250
  Switch("main",{[1]={kind="spell",id=100}})
end

-- Corrupt and future schemas must never be applied as partially valid templates.
local savedDatabase = WhatevrOCDDB
module:OnDisable()
WhatevrOCDDB = { actionBarProfiles = { version = 999, enabled = true, untouched = "future" } }
module:OnEnable(); Flush()
Check(not profiles:AssignMain() and WhatevrOCDDB.actionBarProfiles.untouched == "future", "future schemas must remain intact and inactive")
module:OnDisable(); WhatevrOCDDB = savedDatabase
WhatevrOCDDB.actionBarProfiles.classes[6][250].current.coveredSlots = 1
module:OnEnable()
Check(not WhatevrOCDDB.actionBarProfiles.classes[6][250].current, "a truncated snapshot must not survive schema validation")
Flush()
print("WhatevrActionBarProfiles tests passed")
