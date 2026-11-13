-- Main-to-alt action contents and bindings. Presentation remains feature-owned.
local _, core = ...
local Profiles = { issues = {}, generation = 0 }
core.ActionBarProfiles = Profiles
core:RegisterDatabaseRootKey("account", "actionBarProfiles")
core:RegisterDatabaseRootKey("character", "actionBarProfiles")

local OWNER, VERSION, SLOT_COUNT = "actionBarProfiles", 1, 180
local constants = Constants and Constants.MacroConsts or {}
local ACCOUNT_MACROS = MAX_ACCOUNT_MACROS or constants.MAX_ACCOUNT_MACROS or 120
local CHARACTER_MACROS = MAX_CHARACTER_MACROS or constants.MAX_CHARACTER_MACROS or 30
local db, character, frame, runtime, applying, ready, pending
local settled, initialized, settingsRegistered
local mainBindingsContext
local controllerSpecs
local POPUP, LEGACY_POPUP = "WHATEVROCD_APPLY_MACROS", "WHATEVROCD_APPLY_MACROS_LEGACY"
local CLEAR_POPUP = "WHATEVROCD_CLEAR_ACTION_SETUP"
local confirmation
local talentImport, StopTalentImport
local TALENT_OWNER = OWNER .. ".talents"
local StartEvents
local macroActions, resolvingMacro = {}, false

local function Integer(value, maximum)
  return type(value) == "number" and value == math.floor(value) and value > 0 and value <= maximum
end

-- Preserve all binding keys and reject secret return values before inspecting them.
local function Pack(...) return { n = select("#", ...), ... } end
local function Call(callback, ...)
  if type(callback) ~= "function" then return false end
  local result = Pack(pcall(callback, ...))
  if not result[1] then return false end
  for index = 2, result.n do
    if issecretvalue and issecretvalue(result[index]) then return false end
  end
  return true, unpack(result, 2, result.n)
end
local function Read(callback, ...)
  local ok, a, b, c, d = Call(callback, ...)
  if ok then return a, b, c, d end
end
local function Copy(value)
  if type(value) ~= "table" then return value end
  local result = {}
  for key, child in pairs(value) do result[key] = Copy(child) end
  return result
end
local function Equal(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for key, value in pairs(a) do if not Equal(value, b[key]) then return false end end
  for key in pairs(b) do if a[key] == nil then return false end end
  return true
end
local function Body(value) return type(value) == "string" and value:gsub("\r\n", "\n"):gsub("\r", "\n") or nil end
local function Text(value, length) return type(value) == "string" and #value <= length end
local function Context()
  local guid = Read(UnitGUID, "player")
  local _, _, classID = Read(UnitClass, "player")
  local specIndex = Read(GetSpecialization)
  local specID, specName = Read(GetSpecializationInfo, specIndex)
  local name, realm = Read(UnitFullName, "player")
  if not Text(guid, 100) or not Integer(classID, 100) or not Integer(specID, 10000) then return nil end
  return { guid = guid, classID = classID, specID = specID,
    name = (name or "Player") .. "-" .. (realm or Read(GetRealmName) or ""), specName = specName or tostring(specID) }
end
local function SameContext(a, b)
  return a and b and a.guid == b.guid and a.classID == b.classID and a.specID == b.specID
end
local function Loaded(name) return Read(C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded, name) == true end
local function BindingOwner() return Loaded("KeyBindProfiles") or Loaded("KeybindProfiles") end

local actionKinds = { empty = true, ignored = true, spell = true, item = true, macro = true, flyout = true,
  summonpet = true, summonmount = true, equipmentset = true, outfit = true, petaction = true }
local function ActionIdentity(kind, id)
  -- Pet command IDs are scoped by the pet spellbook and legitimately start
  -- at zero. They are not player spell IDs or empty-slot placeholders.
  if kind == "petaction" then return id == 0 or Integer(id, 2147483647) end
  return Integer(id, 2147483647) or Text(id, 256)
end
local function ValidMacro(m)
  return type(m) == "table" and (m.scope == "account" or m.scope == "character")
    and Text(m.name, 256) and Text(m.body, 32768) and (type(m.icon) == "number" or Text(m.icon, 512))
end
local function ValidBindingData(bindings, macros)
  if type(bindings) ~= "table" or type(macros) ~= "table" then return false end
  local count = 0
  for id, macro in pairs(macros) do
    count = count + 1
    if count > ACCOUNT_MACROS + CHARACTER_MACROS or not Integer(id, ACCOUNT_MACROS + CHARACTER_MACROS) or not ValidMacro(macro) then return false end
  end
  count = 0
  for token, binding in pairs(bindings) do
    count = count + 1
    if count > 5000 or not Text(token, 512) or type(binding) ~= "table" or not Text(binding.key, 128)
      or not Text(binding.command, 256) or type(binding.context) ~= "number" or binding.context < 0
      or binding.context > 100 or binding.context ~= math.floor(binding.context)
      or token ~= binding.context .. ":" .. binding.key
      or (binding.macro ~= nil and not macros[binding.macro]) then return false end
  end
  return true
end
local function ValidSnapshot(snapshot, classID, specID)
  if type(snapshot) ~= "table" or snapshot.version ~= VERSION or snapshot.classID ~= classID
    or snapshot.specID ~= specID or not Text(snapshot.guid, 100) or not Integer(snapshot.revision, 2147483647)
    or type(snapshot.slots) ~= "table" or type(snapshot.macros) ~= "table" or type(snapshot.bindings) ~= "table"
    or snapshot.complete ~= true
    or (snapshot.bindingSet ~= 1 and snapshot.bindingSet ~= 2) then return false end
  if not ValidBindingData(snapshot.bindings, snapshot.macros) then return false end
  if snapshot.characterMacrosComplete ~= nil and snapshot.characterMacrosComplete ~= true then return false end
  local count = 0
  for slot, action in pairs(snapshot.slots) do
    count = count + 1
    if not Integer(slot, SLOT_COUNT) or type(action) ~= "table" or not actionKinds[action.kind] then return false end
    if action.kind == "macro" then
      if not snapshot.macros[action.id] then return false end
    elseif action.kind ~= "empty" and action.kind ~= "ignored" and not ActionIdentity(action.kind, action.id) then return false end
    if action.name ~= nil and not Text(action.name, 256) then return false end
  end
  if count < 12 or snapshot.coveredSlots ~= count then return false end
  return true
end
local function Database()
  if initialized and db == WhatevrOCDDB.actionBarProfiles and character == WhatevrOCDCharDB.actionBarProfiles then return not Profiles.incompatible end
  WhatevrOCDDB = WhatevrOCDDB or {}; WhatevrOCDCharDB = WhatevrOCDCharDB or {}
  db = type(WhatevrOCDDB.actionBarProfiles) == "table" and WhatevrOCDDB.actionBarProfiles or {}
  character = type(WhatevrOCDCharDB.actionBarProfiles) == "table" and WhatevrOCDCharDB.actionBarProfiles or {}
  WhatevrOCDDB.actionBarProfiles, WhatevrOCDCharDB.actionBarProfiles = db, character
  initialized = true
  Profiles.incompatible = db.version ~= nil and db.version ~= VERSION
  if Profiles.incompatible then Profiles.issues.database = "Saved profiles use an unsupported version."; return false end
  Profiles.issues.database = nil
  db.version = VERSION
  db.classes = type(db.classes) == "table" and db.classes or {}
  -- Only designated mains retain setups. Remove the old alt restore state.
  character.backups, character.lastApplied, character.replacementPending, character.lastOperation = nil, nil, nil, nil
  character.restoreCharacterMacros = nil -- The manual apply prompt now owns this choice.
  for classID, specs in pairs(db.classes) do
    if not Integer(classID, 100) or type(specs) ~= "table" then db.classes[classID] = nil
    else
      for specID, record in pairs(specs) do
        if not Integer(specID, 10000) or type(record) ~= "table" or type(record.source) ~= "table"
          or not Text(record.source.guid, 100) or not Text(record.source.name, 256) then specs[specID] = nil
        else
          if not ValidSnapshot(record.current, classID, specID) then record.current = nil end
          local history = {}
          for index = 1, 5 do
            local old = type(record.history) == "table" and record.history[index]
            if ValidSnapshot(old, classID, specID) then history[#history + 1] = old end
          end
          record.history = history
        end
      end
    end
  end
  return true
end
local function Record(context)
  return context and db.classes[context.classID] and db.classes[context.classID][context.specID]
end
local function Active() return runtime and Database() and db.enabled == true end
local function Main(context)
  local record = Record(context)
  return record and record.source.guid == context.guid and record.source.selected ~= false
    and record.source.enabled ~= false and character.mainForSpecs ~= false
end
local function SpecOptions(context)
  local options = {}
  if not context then return options end
  local count = Read(C_SpecializationInfo and C_SpecializationInfo.GetNumSpecializationsForClassID or GetNumSpecializationsForClassID, context.classID)
    or Read(GetNumSpecializations)
  if not Integer(count, 8) then return options end
  for index = 1, count do
    local id, name, _, icon = Read(GetSpecializationInfoForClassID, context.classID, index)
    if not id then
      local _, _, currentClass = Read(UnitClass, "player")
      if context.classID == currentClass then id, name, _, icon = Read(GetSpecializationInfo, index) end
    end
    if Integer(id, 10000) and Text(name, 100) then options[#options + 1] = { id = id, name = name, icon = icon } end
  end
  return options
end
local function MainChoicesEnabled(context)
  if not context then return false end
  if character.mainForSpecs ~= nil then return character.mainForSpecs == true end
  for _, record in pairs(db.classes[context.classID] or {}) do
    if record.source.guid == context.guid and record.source.selected ~= false and record.source.enabled ~= false then return true end
  end
  return false
end
local function ControllerOptions()
  if controllerSpecs then return controllerSpecs end
  local options, complete = {}, true
  local count = Read(GetNumClasses)
  if Integer(count, 100) and C_CreatureInfo and type(C_CreatureInfo.GetClassInfo) == "function" and type(GetSpecializationInfoForClassID) == "function" then
    for classID = 1, count do
      local info = Read(C_CreatureInfo.GetClassInfo, classID)
      local id = type(info) == "table" and Read(function() return info.classID end)
      local name = type(info) == "table" and Read(function() return info.className end)
      local classFile = type(info) == "table" and Read(function() return info.classFile end)
      if Integer(id, 100) and Text(name, 100) then
        local specs = SpecOptions({ classID = id })
        if #specs == 0 then complete = false end
        for index, spec in ipairs(specs) do options[#options + 1] = { classID = id, classFile = classFile, specID = spec.id, label = spec.name .. " " .. name, className = name, index = index } end
      else complete = false end
    end
  else complete = false end
  if #options == 0 then
    local context = Context()
    local name, classFile = Read(UnitClass, "player")
    for index, spec in ipairs(SpecOptions(context)) do
      options[#options + 1] = { classID = context.classID, classFile = classFile, specID = spec.id, label = spec.name .. " " .. (name or ""), className = name or "", index = index }
    end
  end
  table.sort(options, function(a, b) if a.className == b.className then return a.index < b.index end; return a.className < b.className end)
  if complete and #options > 0 then controllerSpecs = options end
  return options
end
local function SafeState()
  if Read(InCombatLockdown) then return false, "Waiting for combat to end." end
  for _, name in ipairs({ "HasVehicleActionBar", "HasOverrideActionBar", "HasTempShapeshiftActionBar" }) do
    if Read(_G[name]) then return false, "Waiting for normal player action bars." end
  end
  if Read(UnitInVehicle, "player") or Read(UnitOnTaxi, "player") or Read(C_PetBattles and C_PetBattles.IsInBattle) then return false, "Waiting for normal player action bars." end
  if Read(GetCursorInfo) then return false, "Waiting for the cursor to be empty." end
  -- The importer UI is local in MySlot; do not guess its private progress state.
  return true
end
local function MacroIndex()
  local result = {}
  if type(GetMacroInfo) ~= "function" then return nil, "Macro data is unavailable." end
  for index = 1, ACCOUNT_MACROS + CHARACTER_MACROS do
    local ok, name, icon, body = Call(GetMacroInfo, index)
    if not ok then return nil, "Macro data is not readable." end
    if name then
      if not Text(name, 256) or not Text(body, 32768) then return nil, "Macro data is incomplete." end
      result[index] = { scope = index <= ACCOUNT_MACROS and "account" or "character", name = name,
        icon = icon or "INV_MISC_QUESTIONMARK", body = Body(body) }
    end
  end
  return result
end
local function Generated(macro)
  if macro.scope ~= "account" then return false end
  for _, key in ipairs({ "AutoPotion", "AutoFlask" }) do
    local owner = core[key]
    if owner then
      for _, definition in ipairs(owner.Catalog or {}) do
        if definition.name == macro.name and Read(owner.GetMacroOwnership, owner, macro.name) then return true end
      end
    end
  end
  return false
end
local function ResolveMacro(macro, index)
  local exact, identical, named = {}, {}, {}
  for id, candidate in pairs(index) do
    if candidate.scope == macro.scope then
      if candidate.name == macro.name then
        named[#named + 1] = id
        if candidate.body == Body(macro.body) then exact[#exact + 1] = id end
      end
      if candidate.body == Body(macro.body) then identical[#identical + 1] = id end
    end
  end
  table.sort(exact); table.sort(identical)
  if Generated(macro) then
    if #named == 1 then return named[1] end
    return nil, "Generated macro needs its owner: " .. macro.name
  end
  if #exact > 0 then return exact[1] end
  -- Character macro names are not unique (for example several "Mouse"
  -- macros with different spell bodies). Preserve those existing entries
  -- and restore each genuinely missing body as a separate character macro.
  if #named > 0 and macro.scope == "account" then return nil, "Macro name conflict: " .. macro.name end
  if #identical > 0 then return identical[1] end
  return nil, "Missing macro: " .. macro.name, true
end
local function FindMacroName(reference, index)
  if type(reference) ~= "string" then return nil end
  local found
  for id, macro in pairs(index) do
    if macro.name == reference then if found then return nil end; found = id end
  end
  return found
end
local function FindMacroReference(reference, index)
  local numeric = tonumber(reference)
  if numeric and index[numeric] then return numeric end
  return FindMacroName(reference, index)
end
local function ZeroMacro(id, subtype)
  return id == 0 and (subtype == nil or subtype == "")
end
local function ActionDescription(kind, id, subtype)
  local function Describe(value)
    if type(value) == "string" then return string.format("%q", value:sub(1, 80)):gsub("|", "||") end
    if value == nil or type(value) == "number" or type(value) == "boolean" then return tostring(value) end
    return "<" .. type(value) .. ">"
  end
  return "type=" .. Describe(kind) .. ", id=" .. Describe(id) .. ", subtype=" .. Describe(subtype)
end
local function ProbeActionMacro(slot, macros, emptyCandidate)
  -- Retail can report a macro's current spell/item ID instead of its index.
  -- Blizzard's icon selector uses ignoreActionRemoval=true to COPY a button
  -- to the cursor. Inspect that copy, then discard only the known macro copy;
  -- capture must never remove or replace the original action-bar button.
  if type(PickupAction) ~= "function" or type(ClearCursor) ~= "function" then return nil end
  local cursorOK, cursorType = Call(GetCursorInfo)
  if not cursorOK or cursorType or Read(InCombatLockdown) then return nil end
  resolvingMacro = true
  local picked = Call(PickupAction, slot, true)
  local readable, kind, id = Call(GetCursorInfo)
  local slotOK, slotKind, slotID, slotSubtype = Call(GetActionInfo, slot)
  -- Stale empty entries can be reported as {"macro", 0, ""}. Only
  -- accept that sentinel when a successful copy also confirms no object;
  -- an unavailable spell on a real macro still produces its macro copy.
  if emptyCandidate and picked and readable and kind == nil and slotOK and slotKind == "macro" and ZeroMacro(slotID, slotSubtype) then
    resolvingMacro = false
    return nil, nil, slotID, slotSubtype, true
  end
  local ownCopy = picked and readable and kind == "macro" and Integer(id, ACCOUNT_MACROS + CHARACTER_MACROS) and macros[id]
  if ownCopy and slotOK and slotKind == "macro" then
    local stillOK, stillKind, stillID = Call(GetCursorInfo)
    if stillOK and stillKind == "macro" and stillID == id then
      Call(ClearCursor)
      local afterOK, afterKind = Call(GetCursorInfo)
      local finalOK, finalKind, finalID, finalSubtype = Call(GetActionInfo, slot)
      resolvingMacro = false
      -- A #showtooltip macro may change its displayed spell/item metadata
      -- during inspection. Its copied macro ID is the stable identity.
      if afterOK and not afterKind and finalOK and finalKind == "macro" then return id, nil, finalID, finalSubtype end
      return nil, "Could not finish inspecting the macro in action slot " .. slot .. ". Cancel the cursor and retry."
    end
  end
  -- Defensive recovery for a client/hook that ignored copy-only mode. Never
  -- discard the only remaining original or overwrite an occupied slot.
  if ownCopy and slotOK and not slotKind then Call(PlaceAction, slot) end
  resolvingMacro = false
  local cursorDescription = not readable and "unreadable" or kind == nil and "empty" or (type(kind) == "string" and kind or "unexpected")
  return nil, "Could not read a macro copy from action slot " .. slot .. " (cursor: " .. cursorDescription .. "). Check the cursor before retrying."
end
local function ActionMacro(slot, reportedID, subtype, macros, allowProbe)
  if not subtype and macros[reportedID] then return reportedID end
  local name = Read(C_ActionBar and C_ActionBar.GetActionText, slot)
  if name == nil then name = Read(GetActionText, slot) end
  local found = FindMacroName(name, macros)
  if found then return found end
  local cached = macroActions[slot]
  local context = Context()
  if cached and cached.reportedID == reportedID and cached.subtype == subtype and SameContext(cached.context, context) then
    if cached.empty then return nil, nil, true end
    if Equal(cached.macro, macros[cached.id]) then return cached.id end
  end
  -- Logout must remain read-only. An invalidated mapping retains the last
  -- complete snapshot until the next normal out-of-combat capture.
  if allowProbe == false then return nil end
  local emptyCandidate = ZeroMacro(reportedID, subtype) and (name == nil or name == "")
  local id, reason, finalID, finalSubtype, empty = ProbeActionMacro(slot, macros, emptyCandidate)
  if id or empty then
    macroActions[slot] = { id = id, empty = empty, reportedID = finalID, subtype = finalSubtype, context = context, macro = id and Copy(macros[id]) }
  end
  return id, reason, empty
end
local function Bindings(macros, allowMissingMacros)
  local count = Read(GetNumBindings)
  if not Integer(count, 10000) then return nil, "Keybind data is unavailable." end
  local result = {}
  for index = 1, count do
    local values = Pack(Call(GetBinding, index, true))
    if not values[1] or not Text(values[2], 256) then return nil, "Keybind data is not readable." end
    local command = values[2]
    local context = 0
    if C_KeyBindings and C_KeyBindings.GetBindingContextForAction then
      local ok, value = Call(C_KeyBindings.GetBindingContextForAction, command)
      if not ok then return nil, "Binding context is not readable." end
      context = value or 0
    end
    local macro, reference = nil, command:match("^MACRO (.+)$")
    if reference then macro = FindMacroReference(reference, macros) end
    for keyIndex = 4, values.n do
      local key = values[keyIndex]
      if key then
        if not Text(key, 128) or (reference and not macro and not allowMissingMacros) then return nil, "A macro keybind cannot be resolved: " .. command end
        result[context .. ":" .. key] = { key = key, command = command, context = context, macro = macro }
      end
    end
  end
  return result
end
-- Use the same profession book ranges as Blizzard's ProfessionsBook. These
-- include secondary professions and utility abilities such as Disenchant.
local function ProfessionActions()
  local actions = { spell = {}, flyout = {} }
  local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
  local types = Enum and Enum.SpellBookItemType
  local professions = Pack(Call(GetProfessions))
  if bank == nil or not types then return actions end
  local function Spell(id) if Integer(id, 2147483647) then actions.spell[id] = true end end
  for position = 2, professions.n do
    local profession = professions[position]
    if Integer(profession, 10000) then
      local ok, _, _, _, _, count, offset = Call(GetProfessionInfo, profession)
      if ok and Integer(count, 1024) and type(offset) == "number" and offset >= 0
        and offset == math.floor(offset) and offset + count <= 1024 then
        for slot = offset + 1, offset + count do
          local kind, actionID, spellID = Read(C_SpellBook and C_SpellBook.GetSpellBookItemType, slot, bank)
          if kind == types.Flyout and Integer(actionID, 2147483647) then
            actions.flyout[actionID] = true
            local _, _, size = Read(GetFlyoutInfo, actionID)
            if Integer(size, 1000) then
              for index = 1, size do
                local base, override = Read(GetFlyoutSlotInfo, actionID, index)
                Spell(base); Spell(override)
              end
            end
          elseif kind == types.Spell or kind == types.FutureSpell then
            Spell(actionID); Spell(spellID)
          end
        end
      end
    end
  end
  return actions
end
local function IgnoredAction(kind, id, professions)
  if kind == "ignored" or kind == "outfit" then return true end
  if kind == "item" then
    local itemID = type(id) == "number" and id
      or (type(id) == "string" and tonumber(id:match("^item:(%d+)") or id))
    return Integer(itemID, 2147483647)
      and (Read(C_ToyBox and C_ToyBox.GetToyInfo, itemID) == itemID or Read(PlayerHasToy, itemID) == true)
  end
  if kind == "spell" or kind == "flyout" then
    if professions[kind][id] then return true end
    if kind == "spell" and Integer(id, 2147483647) then
      -- Recipes dragged directly to a bar may not be in the profession book.
      local info = Read(C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoByRecipeID, id)
      local professionID = type(info) == "table" and Read(function() return info.professionID end)
      return Integer(professionID, 2147483647)
    end
  end
  return false
end
local function ExcludedActionSlots()
  local excluded = {}
  for _, name in ipairs({ "GetVehicleBarIndex", "GetOverrideBarIndex", "GetTempShapeshiftBarIndex", "GetExtraBarIndex" }) do
    local page = Read(C_ActionBar and C_ActionBar[name] or _G[name])
    if Integer(page, 50) then for slot = (page - 1) * 12 + 1, page * 12 do excluded[slot] = true end end
  end
  return excluded
end
local function Slots(macros, allowProbe)
  local professions = ProfessionActions()
  local excluded, result = ExcludedActionSlots(), {}
  for slot = 1, SLOT_COUNT do
    if not excluded[slot] then
      local hasAction = C_ActionBar and C_ActionBar.HasAction or HasAction
      local occupied
      if type(hasAction) == "function" then
        local readable; readable, occupied = Call(hasAction, slot)
        if not readable then return nil, "Action-slot occupancy is not readable: " .. slot end
      end
      if occupied == false then result[slot] = { kind = "empty" }
      else
        local ok, kind, id, subtype = Call(GetActionInfo, slot)
        if not ok then return nil, "An action slot is not readable: " .. slot end
        local reportedKind = kind
        if not kind then
          if occupied == true then return nil, "An occupied action slot has no readable type: " .. slot end
          result[slot] = { kind = "empty" }
        else
          if kind == "futurespell" or kind == "companion" then kind = "spell" end
          if kind == "spell" and subtype == "pet" then kind = "petaction" end
          if not actionKinds[kind] then return nil, "Unsupported action type: " .. tostring(kind) end
          if IgnoredAction(kind, id, professions) then kind, id = "ignored", nil
          elseif kind == "macro" then
            local reason, empty
            id, reason, empty = ActionMacro(slot, id, subtype, macros, allowProbe)
            if empty then kind = "empty"
            elseif not id then return nil, reason or ("A macro action cannot be resolved: " .. slot) end
          elseif kind == "spell" and subtype == "assistedcombat" then
            id = Read(C_AssistedCombat and C_AssistedCombat.GetActionSpell)
          end
          if kind ~= "empty" and kind ~= "ignored" and not ActionIdentity(kind, id) then
            return nil, "An action has no stable identity: " .. slot .. " (" .. ActionDescription(reportedKind, id, subtype) .. ")"
          end
          result[slot] = { kind = kind, id = id }
        end
      end
    end
  end
  return result
end
local function ValidTalentString(value)
  return Text(value, 16384) and #value > 0 and value:match("^[%w+/=]+$") ~= nil
end
local function CurrentTalents()
  if not C_ClassTalents or not C_Traits then return nil end
  local configID = Read(C_ClassTalents.GetActiveConfigID)
  if not Integer(configID, 2147483647) then return nil, "Talents are not loaded; the previous talent backup was kept." end
  local ok, staged = Call(C_Traits.ConfigHasStagedChanges, configID)
  if not ok or type(staged) ~= "boolean" then return nil, "Unable to check for unapplied talent changes; the previous talent backup was kept." end
  if staged then return nil, "Unapplied talent changes were not backed up. Apply or undo them in the Talents window, then back up again." end
  local talents = Read(C_Traits.GenerateImportString, configID)
  if not ValidTalentString(talents) then return nil, "Unable to export applied talents; the previous talent backup was kept." end
  if Read(C_ClassTalents.GetActiveConfigID) ~= configID or Read(C_Traits.ConfigHasStagedChanges, configID) ~= false then
    return nil, "Talents changed during export; the previous talent backup was kept."
  end
  return talents
end
local function Snapshot(context, ignoreOwner, noProbe)
  if BindingOwner() and not ignoreOwner then return nil, "Key Bind Profiles is loaded. Backup This Spec can copy its current setup; disable it and reload before applying bindings." end
  local safe, reason = SafeState()
  if not safe then return nil, reason end
  local macros, errorMessage = MacroIndex()
  if not macros then return nil, errorMessage end
  local slots; slots, errorMessage = Slots(macros, not noProbe)
  if not slots then return nil, errorMessage end
  local bindings; bindings, errorMessage = Bindings(macros)
  if not bindings then return nil, errorMessage end
  local used = {}
  for id, macro in pairs(macros) do if macro.scope == "character" then used[id] = macro end end
  for _, action in pairs(slots) do if action.kind == "macro" then used[action.id] = macros[action.id] end end
  for _, binding in pairs(bindings) do if binding.macro then used[binding.macro] = macros[binding.macro] end end
  local snapshot = { version = VERSION, revision = 1, guid = context.guid, name = context.name,
    classID = context.classID, specID = context.specID, capturedAt = Read(time) or 0,
    build = select(2, Read(GetBuildInfo)), slots = slots, macros = used, bindings = bindings,
    bindingSet = Read(GetCurrentBindingSet), complete = true, coveredSlots = 0, characterMacrosComplete = true }
  local talents, talentReason = CurrentTalents()
  local previous = Record(context)
  previous = previous and previous.current
  snapshot.talents = talents or (previous and previous.guid == context.guid and ValidTalentString(previous.talents) and previous.talents) or nil
  Profiles.issues.talentsBackup = talentReason
  if not SameContext(context, Context()) then return nil, "The character or spec changed during backup. Try again when loading finishes." end
  for _ in pairs(slots) do snapshot.coveredSlots = snapshot.coveredSlots + 1 end
  if not ValidSnapshot(snapshot, context.classID, context.specID) then return nil, "Captured setup is incomplete." end
  return snapshot
end
local function ContentsEqual(a, b)
  return a and b and Equal(a.slots, b.slots) and Equal(a.macros, b.macros) and Equal(a.bindings, b.bindings)
    and a.characterMacrosComplete == b.characterMacrosComplete and a.talents == b.talents
end
local function Publish(record, candidate)
  if record.current and ContentsEqual(record.current, candidate) and record.current.guid == candidate.guid then
    record.current.capturedAt = candidate.capturedAt
    return false
  end
  candidate.revision = record.current and record.current.revision + 1 or 1
  record.history = record.history or {}
  if record.current then table.insert(record.history, 1, record.current) end
  while #record.history > 5 do table.remove(record.history) end
  record.current = candidate
  return true
end

function Profiles:Capture(manual, noProbe)
  if not Active() or applying or resolvingMacro or not ready then return false end
  if BindingOwner() and manual ~= true then return false end
  local context = Context()
  if not SameContext(context, settled) or not Main(context) then return false end
  local candidate, reason = Snapshot(context, manual == true, noProbe)
  if not candidate then self.issues.capture = reason; return false end
  local record = Record(context)
  if not manual and record.current then
    local oldCount, newCount = 0, 0
    for _, action in pairs(record.current.slots) do if action.kind ~= "empty" then oldCount = oldCount + 1 end end
    for _, action in pairs(candidate.slots) do if action.kind ~= "empty" then newCount = newCount + 1 end end
    if oldCount > 0 and newCount == 0 then self.issues.capture = "Empty bars were not saved automatically. Use Save Now if intentional."; return false end
  end
  Publish(record, candidate)
  self.issues.capture, self.issues.apply, self.issues.waiting = nil, nil, nil
  return true
end
function Profiles:AssignMain()
  if not Active() or not ready or applying or resolvingMacro then self.issues.capture = "Enable Action Bar Profiles and wait for loading to finish."; return false end
  local context = Context()
  if not SameContext(context, settled) then return false end
  local candidate, reason = Snapshot(context, true)
  if not candidate then self.issues.capture = reason; return false end
  db.classes[context.classID] = db.classes[context.classID] or {}
  local record = Record(context) or { history = {} }
  db.classes[context.classID][context.specID] = record
  record.source = { guid = context.guid, name = context.name }
  character.mainForSpecs = true
  for _, sourceRecord in pairs(db.classes[context.classID]) do
    if sourceRecord.source and sourceRecord.source.guid == context.guid and sourceRecord.source.selected ~= false then sourceRecord.source.enabled = true end
  end
  Publish(record, candidate)
  mainBindingsContext = not BindingOwner() and context or nil
  self.issues = {}
  return true
end

local function Flyouts()
  local result = {}
  if not C_SpellBook then return result end
  local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
  local count = Read(C_SpellBook.GetNumSpellBookSkillLines) or 0
  for line = 1, count do
    local info = Read(C_SpellBook.GetSpellBookSkillLineInfo, line)
    if type(info) == "table" and type(info.itemIndexOffset) == "number" and type(info.numSpellBookItems) == "number" then
      for index = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
        local item = Read(C_SpellBook.GetSpellBookItemInfo, index, bank)
        if type(item) == "table" and Enum and Enum.SpellBookItemType and item.itemType == Enum.SpellBookItemType.Flyout then
          result[item.actionID] = { index = index, bank = bank }
        end
      end
    end
  end
  return result
end
local function PickupPetCommand(actionID)
  local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet
  if bank == nil or not C_SpellBook then return false end
  local count = Read(C_SpellBook.HasPetSpells or HasPetSpells)
  if not Integer(count, 1000) then return false end
  -- SpellBookItemInfo.actionID is the native petActionID for pet entries.
  -- Resolve its current position: pets and spellbook ordering can differ.
  for index = 1, count do
    local info = Read(C_SpellBook.GetSpellBookItemInfo, index, bank)
    if type(info) == "table" then
      local id, spellID = info.actionID, info.spellID
      if not (issecretvalue and (issecretvalue(id) or issecretvalue(spellID)))
        and (id == actionID or (actionID ~= 0 and spellID == actionID)) then
        -- Picking from the spellbook leaves the pet's own bar untouched.
        return Call(C_SpellBook.PickupSpellBookItem, index, bank)
      end
    end
  end
  return false
end
local function Pickup(action, macroID, flyouts)
  if action.kind == "macro" then return Call(PickupMacro, macroID)
  elseif action.kind == "petaction" then return PickupPetCommand(action.id)
  elseif action.kind == "spell" then return Call(C_Spell and C_Spell.PickupSpell or PickupSpell, action.id)
  elseif action.kind == "item" then return Call(C_Item and C_Item.PickupItem or PickupItem, action.id)
  elseif action.kind == "summonpet" then return Call(C_PetJournal and C_PetJournal.PickupPet, action.id, false)
  elseif action.kind == "summonmount" then
    if action.id == 268435455 then return Call(C_MountJournal and C_MountJournal.Pickup, 0) end
    local _, spellID = Read(C_MountJournal and C_MountJournal.GetMountInfoByID, action.id)
    return Call(C_Spell and C_Spell.PickupSpell or PickupSpell, spellID)
  elseif action.kind == "flyout" then
    local item = flyouts[action.id]
    if item then return Call(C_SpellBook and C_SpellBook.PickupSpellBookItem, item.index, item.bank) end
  elseif action.kind == "equipmentset" then
    local ids = Read(C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs) or {}
    for _, id in ipairs(ids) do
      if Read(C_EquipmentSet.GetEquipmentSetInfo, id) == action.id then return Call(C_EquipmentSet.PickupEquipmentSet, id) end
    end
  elseif action.kind == "outfit" then return Call(C_TransmogOutfitInfo and C_TransmogOutfitInfo.PickupOutfit, action.id) end
  return false
end
local function Equivalent(action, desired, macroID)
  if not action then return false end
  if desired.kind == "macro" then return action.kind == "macro" and action.id == macroID end
  if desired.kind == "summonmount" and action.kind == "spell" then
    local _, spellID = Read(C_MountJournal and C_MountJournal.GetMountInfoByID, desired.id)
    if spellID and action.id == spellID then return true end
  end
  return action.kind == desired.kind and action.id == desired.id
end
local function MainBarSlot(slot) return slot >= 1 and slot <= 12 or slot >= 49 and slot <= 72 or slot >= 145 and slot <= 156 end
local function BuildPlan(snapshot, index, issues, recover, destination, mode)
  mode = mode or "all"
  local plan = { macros = {}, slots = {}, bindings = {}, keepBindings = {}, missing = {}, flyouts = Flyouts() }
  local professions, used = ProfessionActions(), {}
  for slot, action in pairs(snapshot.slots) do
    local current = destination and destination[slot]
    if mode ~= "macros" and (mode ~= "bars" or MainBarSlot(slot)) and not IgnoredAction(action.kind, action.id, professions)
      and not (current and IgnoredAction(current.kind, current.id, professions)) then
      plan.slots[slot] = action
      if action.kind == "macro" then used[action.id] = true end
    end
  end
  if mode == "all" then for _, binding in pairs(snapshot.bindings) do if binding.macro then used[binding.macro] = true end end end
  for id, macro in pairs(snapshot.macros) do
    if recover or used[id] or (mode == "macros" and macro.scope == "character") then
      local found, reason, missing = ResolveMacro(macro, index)
      plan.macros[id] = found
      if not found then
        issues["macro:" .. id] = reason
        if missing and not Generated(macro) and (recover or macro.scope == "character") then plan.missing[id] = macro end
      end
    end
  end
  for slot, action in pairs(plan.slots) do
    if action.kind == "macro" and not plan.macros[action.id] and not plan.missing[action.id] then plan.slots[slot] = nil end
  end
  for token, binding in pairs(mode == "all" and snapshot.bindings or {}) do
    if binding.macro then
      if plan.macros[binding.macro] or plan.missing[binding.macro] then plan.bindings[token] = Copy(binding)
      else plan.keepBindings[token] = true end
    else plan.bindings[token] = Copy(binding) end
  end
  return plan
end
local function CreateMissing(plan, index, issues, accountOnly)
  for id, macro in pairs(plan.missing) do
    if not accountOnly or macro.scope == "account" then
      local found, reason, missing = ResolveMacro(macro, index)
      if not found and missing then
        local count, limit = 0, macro.scope == "character" and CHARACTER_MACROS or ACCOUNT_MACROS
        for _, candidate in pairs(index) do if candidate.scope == macro.scope then count = count + 1 end end
        if count >= limit then
          reason = ("No free %s macro slots (%d/%d): %s. Remove an unused %s macro, then try again."):format(
            macro.scope, count, limit, macro.name, macro.scope)
        else
          local ok, created = Call(CreateMacro, macro.name, macro.icon, macro.body, macro.scope == "character")
          reason = "Could not create " .. macro.scope .. " macro: " .. macro.name
          if ok and Integer(created, ACCOUNT_MACROS + CHARACTER_MACROS) then
            local refreshed, readReason = MacroIndex()
            if not refreshed then
              issues["macro:" .. id] = "Could not verify created " .. macro.scope .. " macro: " .. macro.name .. ". " .. (readReason or "")
              return
            end
            index = refreshed
            found = ResolveMacro(macro, index)
            if not found then reason = "Created " .. macro.scope .. " macro could not be matched: " .. macro.name end
          end
        end
      end
      if found then plan.macros[id] = found; issues["macro:" .. id] = nil
      else issues["macro:" .. id] = reason or ("Unable to restore macro: " .. macro.name) end
    end
  end
end
local function CharacterMacros(index)
  local macros, count = {}, 0
  for id, macro in pairs(index) do
    if macro.scope == "character" then macros[id] = Copy(macro); count = count + 1 end
  end
  return macros, count
end
local function ReplaceCharacterMacros(snapshot, context)
  assert(snapshot.characterMacrosComplete, "Backup This Spec on the main before replacing character macros.")
  assert(type(DeleteMacro) == "function" and type(CreateMacro) == "function", "Character macro APIs are unavailable.")
  local incoming, count = CharacterMacros(snapshot.macros)
  assert(count <= CHARACTER_MACROS, "The saved character macro collection exceeds the character limit.")
  macroActions = {}
  local function CheckContext()
    local safe, reason = SafeState()
    assert(safe and SameContext(context, Context()), reason or "The character or spec changed.")
  end
  local index = assert(MacroIndex(), "Macro data is unavailable.")
  for id = ACCOUNT_MACROS + CHARACTER_MACROS, ACCOUNT_MACROS + 1, -1 do
    if index[id] then
      CheckContext()
      local _, before = CharacterMacros(index)
      assert(Call(DeleteMacro, id), "Unable to clear a character macro. Apply the main's backup again to retry.")
      index = assert(MacroIndex(), "Unable to verify character macro deletion.")
      local _, after = CharacterMacros(index)
      assert(after == before - 1, "Character macro deletion failed. Apply the main's backup again to retry.")
    end
  end
  local ids = {}; for id in pairs(incoming) do ids[#ids + 1] = id end; table.sort(ids)
  for _, id in ipairs(ids) do
    CheckContext()
    local macro = incoming[id]
    local _, before = CharacterMacros(index)
    local ok, created = Call(CreateMacro, macro.name, macro.icon, macro.body, true)
    assert(ok and Integer(created, ACCOUNT_MACROS + CHARACTER_MACROS) and created > ACCOUNT_MACROS,
      "Unable to copy character macro: " .. macro.name .. ". Apply the main's backup again to retry.")
    index = assert(MacroIndex(), "Unable to verify the copied character macros.")
    local _, after = CharacterMacros(index)
    assert(after == before + 1, "A character macro was not copied. Apply the main's backup again to retry.")
  end
  -- Allocate one current index per saved entry, including identical duplicates.
  local mapping, used = {}, {}
  for _, id in ipairs(ids) do
    local macro = incoming[id]
    for target = ACCOUNT_MACROS + 1, ACCOUNT_MACROS + CHARACTER_MACROS do
      local candidate = index[target]
      if not used[target] and candidate and candidate.name == macro.name and candidate.body == Body(macro.body) then
        mapping[id], used[target] = target, true; break
      end
    end
    assert(mapping[id], "Unable to match copied character macro: " .. macro.name)
  end
  return mapping
end
local function BindingWrite(callback, ...)
  local ok, result = Call(callback, ...)
  return ok and result ~= false
end
local function WriteBindings(wanted, macros, keep, allowMissingMacros)
  local current, reason = Bindings(macros, true)
  if not current then return false, reason end
  for token, binding in pairs(current) do
    if not keep[token] and (not wanted[token] or wanted[token].command ~= binding.command) then
      local ok, changed = Call(SetBinding, binding.key, nil, binding.context)
      if not ok or not changed then return false, "Unable to clear binding: " .. binding.key end
    end
  end
  for token, binding in pairs(wanted) do
    if not current[token] or current[token].command ~= binding.command then
      local ok, changed = Call(SetBinding, binding.key, binding.command, binding.context)
      if not ok or not changed then return false, "Unable to set binding: " .. binding.key end
    end
  end
  if not BindingWrite(SaveBindings, 2) then return false, "Unable to save character keybinds." end
  local actual = Bindings(macros, allowMissingMacros)
  if not actual then return false, "Unable to verify character keybinds." end
  for token, binding in pairs(wanted) do if not actual[token] or actual[token].command ~= binding.command then return false, "Keybind verification failed: " .. binding.key end end
  for token in pairs(actual) do if not wanted[token] and not keep[token] then return false, "An old keybind could not be cleared." end end
  if Read(GetCurrentBindingSet) ~= 2 then return false, "Character keybind set was not selected." end
  return true
end

local function RestoreMainBindings(context)
  local snapshot = Record(context).current
  if not snapshot then Profiles.issues.mainBindings = nil; return true end
  if BindingOwner() then
    Profiles.issues.mainBindings = "Key Bind Profiles is loaded. Backup This Spec can copy its current setup; disable it and reload before loading bindings."
    return false
  end
  if snapshot.guid ~= context.guid or not ValidSnapshot(snapshot, context.classID, context.specID) then
    Profiles.issues.mainBindings = "The saved main keybind profile is incomplete."
    return false
  end
  local index, reason = MacroIndex()
  if not index then Profiles.issues.mainBindings = reason; return false end
  applying = true
  local ok, failure = pcall(function()
    -- Only restore bindings on the main. Its native spec bars remain the
    -- live source, and unrelated bar macros must not block the keybind load.
    local issues = {}
    local plan = BuildPlan({ slots = {}, bindings = snapshot.bindings, macros = snapshot.macros }, index, issues, false)
    CreateMissing(plan, index, issues, false)
    index = assert(MacroIndex(), "Macro data became unreadable.")
    for _, binding in pairs(plan.bindings) do
      if binding.macro then
        local resolved, errorMessage = ResolveMacro(snapshot.macros[binding.macro], index)
        assert(resolved, errorMessage)
        binding.command, binding.macro = "MACRO " .. resolved, resolved
      end
    end
    for _, errorMessage in pairs(issues) do error(errorMessage, 0) end
    if not SameContext(context, Context()) or Read(InCombatLockdown) then error("Setup changed or combat began while loading main keybinds.", 0) end
    if Read(GetCurrentBindingSet) ~= 2 then
      assert(BindingWrite(LoadBindings, 2), "Unable to select character keybinds.")
    end
    local restored, restoreReason = WriteBindings(plan.bindings, index, {})
    assert(restored, restoreReason)
  end)
  applying = false
  Profiles.issues.mainBindings = not ok and ("Main keybind profile was not loaded; automatic saving is paused. " .. tostring(failure)) or nil
  return ok
end

function Profiles:Apply(snapshot, replaceCharacters, mode)
  mode = mode or "all"
  if mode ~= "all" and mode ~= "macros" and mode ~= "bars" then return false end
  if not Active() then self.issues.apply = "Enable Action Bar Profiles before applying a setup."; return false end
  if applying or resolvingMacro then return false end
  local context = Context()
  if not ready or not SameContext(context, settled) then
    self.issues.apply = "Wait for loading to finish, then apply the setup again."
    return false
  end
  local record = Record(context)
  if not snapshot then
    if Main(context) then self.issues.apply = "This character is the main for this spec."; return false end
    snapshot = record and record.current
    if not snapshot or snapshot.guid ~= record.source.guid then self.issues.apply = "No saved main setup for this spec."; return false end
  end
  if not ValidSnapshot(snapshot, context.classID, context.specID) then self.issues.apply = "The saved setup is incomplete."; return false end
  if mode == "bars" and replaceCharacters then self.issues.apply = "Applying main action bars does not replace the macro collection."; return false end
  if replaceCharacters and (not snapshot.characterMacrosComplete or type(DeleteMacro) ~= "function" or type(CreateMacro) ~= "function") then
    self.issues.apply = "Backup This Spec on the main again before replacing character macros; a complete collection and macro APIs are required."
    return false
  end
  if mode == "all" and (type(LoadBindings) ~= "function" or type(SetBinding) ~= "function" or type(SaveBindings) ~= "function") then
    self.issues.apply = "The client binding APIs are unavailable."; return false
  end
  local safe, reason = SafeState()
  if not safe then self.issues.apply = reason; return false end
  if BindingOwner() then self.issues.apply = "Disable Key Bind Profiles and reload before applying."; return false end
  self.issues.apply = nil
  local index; index, reason = MacroIndex()
  if not index then self.issues.apply = reason; return false end
  -- Read only what is needed for comparison; never capture an alt snapshot.
  local currentSlots, currentBindings = {}, {}
  if mode ~= "macros" then
    currentSlots, reason = Slots(index, true)
    if not currentSlots then self.issues.apply = reason; return false end
  end
  if mode == "all" then
    currentBindings, reason = Bindings(index, true)
    if not currentBindings then self.issues.apply = reason; return false end
  end
  local issues = {}
  local plan = BuildPlan(snapshot, index, issues, false, currentSlots, mode)
  local changed = replaceCharacters or (mode == "all" and (not Equal(currentBindings, snapshot.bindings) or Read(GetCurrentBindingSet) ~= 2))
  for slot, action in pairs(plan.slots) do if not Equivalent(currentSlots[slot], action, plan.macros[action.id]) then changed = true end end
  for _ in pairs(plan.missing) do changed = true end
  if not changed then
    self.issues = issues; pending = false
    return not next(issues)
  end
  applying = true
  local ok, failure = pcall(function()
    local replaced, comparisonSlots
    if replaceCharacters then
      replaced = ReplaceCharacterMacros(snapshot, context)
      index = assert(MacroIndex(), "Macro data became unreadable.")
      issues = {}
      plan = BuildPlan(snapshot, index, issues, false, currentSlots, mode)
      comparisonSlots = mode == "macros" and currentSlots or assert(Slots(index, true), "Unable to read bars after replacing character macros.")
    else comparisonSlots = currentSlots end
    CreateMissing(plan, index, issues, false)
    index = assert(MacroIndex(), "Macro data became unreadable.")
    -- Creating a character macro can reorder every index in that scope.
    for id, macro in pairs(snapshot.macros) do
      plan.macros[id] = replaced and replaced[id] or ResolveMacro(macro, index)
    end
    local slotsInOrder = {}; for slot in pairs(plan.slots) do slotsInOrder[#slotsInOrder + 1] = slot end; table.sort(slotsInOrder)
    for _, slot in ipairs(slotsInOrder) do
      local action = plan.slots[slot]
      if not SameContext(context, Context()) or Read(InCombatLockdown) then error("Setup changed or combat began during restoration.") end
      local macroID = action.kind == "macro" and plan.macros[action.id]
      if action.kind ~= "macro" or macroID then
        if not Equivalent(comparisonSlots[slot], action, macroID) then
          if action.kind == "empty" then
            assert(Call(PickupAction, slot), "Unable to clear an action slot.")
          else
            local picked = Pickup(action, macroID, plan.flyouts)
            if picked and Read(GetCursorInfo) then
              assert(Call(PlaceAction, slot), "Unable to place an action.")
            elseif action.kind == "petaction" then
              issues["slot:" .. slot] = "Pet action unavailable in slot " .. slot .. "; summon the matching pet and apply the setup again."
            else issues["slot:" .. slot] = "Action unavailable in slot " .. slot end
          end
          Call(ClearCursor)
        end
      else issues["slot:" .. slot] = "Macro unavailable in slot " .. slot end
    end
    if mode == "all" then
      for token, binding in pairs(plan.bindings) do
        if binding.macro then
          local resolved = plan.macros[binding.macro]
          if resolved then binding.command = "MACRO " .. resolved
          else plan.bindings[token] = nil; plan.keepBindings[token] = true end
        end
      end
      local beforeSet = Read(GetCurrentBindingSet)
      if beforeSet ~= 2 then
        assert(BindingWrite(LoadBindings, 2), "Unable to select character keybinds.")
      end
      local bindingOK, bindingReason = WriteBindings(plan.bindings, index, plan.keepBindings)
      assert(bindingOK, bindingReason)
    end
    if next(plan.slots) then
      local actual, verifyReason = Slots(index)
      assert(actual, verifyReason)
      for slot, action in pairs(plan.slots) do
        if not issues["slot:" .. slot] and not Equivalent(actual[slot], action, plan.macros[action.id]) then
          issues["slot:" .. slot] = "Action verification failed in slot " .. slot
        end
      end
    end
  end)
  applying = false
  if not ok then Call(ClearCursor); issues.apply = tostring(failure) end
  self.issues, pending = issues, false
  return not next(issues)
end
function Profiles:RecoverMacros(previous)
  if not Active() or applying or resolvingMacro or not SafeState() then return false end
  local context = Context()
  local refreshMain = Main(context) and not SameContext(context, mainBindingsContext)
  if not ready and not (refreshMain and self.issues.mainBindings) then return false end
  local record = Record(context)
  local snapshot = record and (previous and record.history[1] or record.current)
  if not snapshot or not ValidSnapshot(snapshot, context.classID, context.specID) then
    self.issues.apply = "No saved macro backup for this version/spec."; return false
  end
  local index = MacroIndex()
  if not index then return false end
  local issues = {}
  local plan = BuildPlan(snapshot, index, issues, true)
  applying = true
  CreateMissing(plan, index, issues, true)
  applying = false
  self.issues = issues
  if refreshMain then self:Request(true) end
  return not next(issues)
end
function Profiles:PreviousMain()
  if not Active() or not ready then return false end
  local context = Context()
  local record = Record(context)
  if not Main(context) or not record.history[1] then self.issues.apply = "No previous main version for the current source/spec."; return false end
  if not self:Apply(record.history[1]) then return false end
  return self:Capture(true)
end

local function RefreshSettings()
  local panel = core.SettingsPanel
  if panel and type(panel.RefreshValues) == "function" then panel:RefreshValues() end
end
local function Cancel()
  Profiles.generation = Profiles.generation + 1
  core:CancelDeferredOwner(OWNER)
  pending = false
  confirmation = nil
  Call(StaticPopup_Hide, POPUP); Call(StaticPopup_Hide, LEGACY_POPUP)
  Call(StaticPopup_Hide, CLEAR_POPUP)
end
function Profiles:Request(settle, attempt)
  if not Active() or applying or resolvingMacro then return end
  local context = Context()
  if not context then return end
  if not SameContext(context, settled) then settle = true; self.issues = {} end
  if settle then Cancel(); ready = false end
  pending = true
  local generation = self.generation
  core:Defer(OWNER .. ".work", settle and 1 or 0.35, function()
    if generation ~= self.generation or not Active() or not SameContext(context, Context()) then return end
    local safe, reason = SafeState()
    if not safe then
      self.issues.waiting = reason
      if not Read(InCombatLockdown) and (attempt or 0) < 4 then self:Request(false, (attempt or 0) + 1)
      else RefreshSettings() end
      return
    end
    if BindingOwner() then
      -- The old addon owns live bindings during migration. Allow explicit
      -- capture after settling, without loading or automatically saving them.
      settled, ready, mainBindingsContext, pending = context, true, nil, false
      self.issues.waiting, self.issues.mainBindings = nil, nil
      RefreshSettings()
      return
    end
    if Main(context) and not SameContext(context, mainBindingsContext) then
      if not RestoreMainBindings(context) then
        ready = false
        if (attempt or 0) < 4 then self:Request(false, (attempt or 0) + 1)
        else RefreshSettings() end
        return
      end
      mainBindingsContext = context
    elseif not Main(context) then
      mainBindingsContext = nil
      self.issues.mainBindings = nil
    end
    settled, ready = context, true
    self.issues.waiting = nil
    -- Events only establish readiness on alts. Restoring their bars and
    -- bindings always requires an explicit apply action.
    if Main(context) then self:Capture() end
    pending = false
    RefreshSettings()
  end, OWNER)
  RefreshSettings()
end
local function SetEnabled(value)
  if not Database() then return end
  db.enabled = value == true
  if not db.enabled and StopTalentImport then StopTalentImport() end
  Cancel(); ready = false; mainBindingsContext = nil
  if frame then frame:UnregisterAllEvents() end
  if db.enabled and runtime then StartEvents(); Profiles:Request(true) end
end
local function SpecStatus(context)
  local record = Record(context)
  local role = Main(context) and "main" or "manual apply"
  local timestamp = record and record.current and (Read(date, "%b %d %H:%M", record.current.capturedAt) or "time unavailable")
  return ("%s: %s; source: %s; last backup: %s."):format(context.specName, role,
    record and record.source.name or "not assigned", timestamp or "not saved")
end
local function RuntimeStatus(status)
  if not db.enabled then status = "Disabled. " .. status end
  if BindingOwner() then status = status .. " Key Bind Profiles: manual backups only. Disable it and reload after copying." end
  if pending then status = status .. " Loading bars." end
  if talentImport then status = status .. " Importing talents." end
  return status
end
function Profiles:GetStatus()
  if not Database() then return "Action Bar Profiles: unsupported saved-data version." end
  local context = Context()
  if not context then return "Action Bar Profiles: waiting for a specialization." end
  return RuntimeStatus(SpecStatus(context))
end
function Profiles:GetPaneStatus()
  local lines, keys = {}, {}
  local context = Database() and Context()
  if context then
    for _, spec in ipairs(SpecOptions(context)) do
      local record = db.classes[context.classID] and db.classes[context.classID][spec.id]
      if record and record.source.guid == context.guid and record.source.selected ~= false then
        local selected = Copy(context)
        selected.specID, selected.specName = spec.id, spec.name
        lines[#lines + 1] = SpecStatus(selected)
      end
    end
  end
  lines = { #lines > 0 and RuntimeStatus(table.concat(lines, "\n")) or self:GetStatus() }
  for key in pairs(self.issues) do keys[#keys + 1] = key end
  table.sort(keys)
  for _, key in ipairs(keys) do lines[#lines + 1] = self.issues[key] end
  return table.concat(lines, "\n")
end
function Profiles:GetControllerList(columns)
  if not Database() then return "", "" end
  local groups, guid = {}, Read(UnitGUID, "player")
  for _, spec in ipairs(ControllerOptions()) do
    local group = groups[#groups]
    if not group or group.classID ~= spec.classID then
      group = { classID = spec.classID, lines = {} }; groups[#groups + 1] = group
    end
    local record = db.classes[spec.classID] and db.classes[spec.classID][spec.specID]
    local source = record and record.source
    local active = source and source.selected ~= false and source.enabled ~= false
      and (source.guid ~= guid or character.mainForSpecs ~= false)
    local name = active and (source.name:match("^[^-]+") or source.name) or "Not assigned"
    local backup = record and record.current
    local timestamp = backup and backup.guid == source.guid and (Read(date, "%b %d %H:%M", backup.capturedAt) or "Time unavailable") or "Never"
    local line = spec.label .. " - " .. name
    if not active then
      line = "|cffff4040" .. line .. "|r"
    elseif type(spec.classFile) == "string" then
      local color = Read(C_ClassColor and C_ClassColor.GetClassColor, spec.classFile)
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[spec.classFile])
      if color then line = Read(color.WrapTextInColorCode, color, line) or line end
    end
    group.lines[#group.lines + 1] = line .. "    |cffb0b0b0Last backed up: " .. timestamp .. "|r"
  end
  local function Join(first, last)
    local lines = {}
    for index = first, last do lines[#lines + 1] = table.concat(groups[index].lines, "\n") end
    return table.concat(lines, "\n\n")
  end
  if columns ~= 2 or #groups < 2 then return Join(1, #groups), "" end
  local total, left, split, closest = 0, 0, 1, math.huge
  for _, group in ipairs(groups) do total = total + #group.lines + 1 end
  for index = 1, #groups - 1 do
    left = left + #groups[index].lines + 1
    local difference = math.abs(total - 2 * left)
    if difference < closest then split, closest = index, difference end
  end
  return Join(1, split), Join(split + 1, #groups)
end
function Profiles:GetSpecOptions() return SpecOptions(Context()) end
function Profiles:IsMainForSpecs() return Database() and MainChoicesEnabled(Context()) end
function Profiles:IsMainSpecSelected(specID)
  if not Database() then return false end
  local context = Context()
  local record = context and db.classes[context.classID] and db.classes[context.classID][specID]
  return record ~= nil and record.source.guid == context.guid and record.source.selected ~= false
end
function Profiles:SetMainForSpecs(value)
  if not Database() or applying or resolvingMacro then return false end
  local context = Context()
  if not context then return false end
  character.mainForSpecs = value == true
  for _, record in pairs(db.classes[context.classID] or {}) do
    if record.source.guid == context.guid then record.source.enabled = value == true and record.source.selected ~= false end
  end
  Cancel(); mainBindingsContext = nil; self.issues = {}
  if Active() then self:Request(true) else ready = false end
  return true
end
function Profiles:SetMainSpec(specID, value)
  if not Database() or applying or resolvingMacro then return false end
  local context, valid = Context(), false
  if not MainChoicesEnabled(context) then return false end
  for _, spec in ipairs(SpecOptions(context)) do if spec.id == specID then valid = true end end
  if not valid then self.issues.assignment = "That spec does not belong to this character's class."; return false end
  local records = db.classes[context.classID] or {}
  local record = records[specID]
  local own = record and record.source.guid == context.guid
  if value == true then
    if own and record.source.selected ~= false and record.source.enabled ~= false then return true end
    record = record or { history = {} }
    if not own and record.current then
      table.insert(record.history, 1, record.current)
      while #record.history > 5 do table.remove(record.history) end
      record.current = nil
    end
    record.source = { guid = context.guid, name = context.name, selected = true, enabled = true }
    records[specID], db.classes[context.classID] = record, records
  elseif own then record.source.selected, record.source.enabled = false, false
  else return true end
  Cancel(); self.issues = {}
  if specID == context.specID then mainBindingsContext = nil end
  if Active() then self:Request(true) else ready = false end
  return true
end
function Profiles:CanBackup()
  local context = Context()
  return Active() and ready == true and SameContext(context, settled) == true and Main(context) == true
end
function Profiles:CanApply()
  local context = Context()
  if not Active() or not ready or not SameContext(context, settled) or Main(context) or BindingOwner() then return false end
  local record = Record(context)
  return record ~= nil and record.current ~= nil and record.current.guid == record.source.guid
end
local function Report()
  core:Print(Profiles:GetStatus())
  local keys = {}; for key in pairs(Profiles.issues) do keys[#keys + 1] = key end; table.sort(keys)
  for _, key in ipairs(keys) do core:PrintWarning(Profiles.issues[key], "Action Bar Profiles") end
  RefreshSettings()
end
local function Do(callback) callback(); Report() end
local function TalentSource(context)
  local record = Record(context)
  local snapshot = record and record.current
  if snapshot and snapshot.guid == record.source.guid and snapshot.classID == context.classID
    and snapshot.specID == context.specID and ValidTalentString(snapshot.talents) then return snapshot end
end
StopTalentImport = function(message)
  core:CancelDeferredOwner(TALENT_OWNER)
  talentImport = nil
  Profiles.issues.talentsApply = message
  RefreshSettings()
end
local function CheckTalentImport(operation, attempt)
  if talentImport ~= operation then return end
  if not Active() or not SameContext(operation.context, Context()) then
    StopTalentImport("Talent import tracking stopped because the character or spec changed. Review the Talents window."); return
  end
  if CurrentTalents() == operation.talents then StopTalentImport(); return end
  if attempt >= 20 then
    StopTalentImport("Talent import has not finished. Review or apply the loadout in the Talents window, then try again."); return
  end
  -- Verification only: a timer must never start a talent import or commit.
  core:Defer(TALENT_OWNER .. ".verify", 0.5, function() CheckTalentImport(operation, attempt + 1) end, TALENT_OWNER)
end
function Profiles:CanApplyTalents()
  local context = Context()
  return Active() and not applying and not resolvingMacro and not talentImport and ready == true
    and SameContext(context, settled) == true and TalentSource(context) ~= nil
end
function Profiles:ApplyTalentsLoadout()
  local function Fail(message) self.issues.talentsApply = message; return false end
  if talentImport then return Fail("A talent import is already in progress.") end
  if not Active() or applying or resolvingMacro or not ready then return Fail("Enable Action Bar Profiles and wait for loading to finish.") end
  local context = Context()
  if not SameContext(context, settled) then return Fail("Wait for loading to finish, then apply talents again.") end
  local snapshot = TalentSource(context)
  if not snapshot then return Fail("Backup This Spec on the main again to include its applied talents.") end
  local safe, reason = SafeState()
  if not safe then return Fail(reason) end
  local current, talentReason = CurrentTalents()
  if not current then return Fail(talentReason or "The client talent APIs are unavailable.") end
  if current == snapshot.talents then self.issues.talentsApply = nil; return true end
  local editable, canEdit, editReason = Call(C_ClassTalents.CanEditTalents)
  if not editable or not canEdit then return Fail(editReason and editReason ~= "" and editReason or "Talents cannot be changed right now.") end
  local open = PlayerSpellsUtil and PlayerSpellsUtil.OpenToClassTalentsTab
  if not Call(open) then return Fail("Unable to open the Talents window.") end
  local talentsFrame = PlayerSpellsFrame and PlayerSpellsFrame.TalentsFrame
  if not talentsFrame or Read(talentsFrame.GetConfigID, talentsFrame) ~= Read(C_ClassTalents.GetActiveConfigID)
    or Read(talentsFrame.GetSpecID, talentsFrame) ~= context.specID then return Fail("The Talents window is still loading. Try again when it is ready.") end
  if Read(talentsFrame.IsInspecting, talentsFrame) or Read(talentsFrame.IsCommitInProgress, talentsFrame) then return Fail("Finish the current operation in the Talents window, then try again.") end
  if not SameContext(context, Context()) or CurrentTalents() ~= current then return Fail("The character, spec or talents changed. Apply talents again to review.") end
  safe, reason = SafeState()
  if not safe then return Fail(reason) end
  -- Reuse matching shared-bar loadouts. Never activate a user's separate
  -- native action-bar layout through this talents-only button.
  local matching
  local configs = Read(C_ClassTalents.GetConfigIDsBySpecID, context.specID)
  if type(configs) == "table" then
    for _, configID in ipairs(configs) do
      local info = Read(C_Traits.GetConfigInfo, configID)
      local shared = type(info) == "table" and Read(function() return info.usesSharedActionBars end)
      if shared == true and Read(C_Traits.GenerateImportString, configID) == snapshot.talents then matching = configID; break end
    end
  end
  if not matching and Read(C_ClassTalents.CanCreateNewConfig) ~= true then return Fail("Talent loadouts are full or unavailable. Free a loadout slot, then try again.") end
  local operation = { context = context, talents = snapshot.talents }
  talentImport = operation; self.issues.talentsApply = nil
  local accepted, loaded, loadReason
  if matching then
    accepted = Call(talentsFrame.SetSelectedSavedConfigID, talentsFrame, matching, true, true)
    if accepted then accepted, loaded, loadReason = Call(talentsFrame.LoadConfigInternal, talentsFrame, matching, true) end
  else
    accepted, loaded = Call(talentsFrame.ImportLoadout, talentsFrame, snapshot.talents, "WhatevrOCD " .. context.specName)
  end
  if not accepted or not loaded then
    StopTalentImport(loadReason or "Unable to import the talent loadout. Check the Talents window for the reason."); return false
  end
  CheckTalentImport(operation, 0)
  return true
end
local function ClearContext(kind)
  if kind ~= "bars" and kind ~= "bindings" then return nil, "Unknown clear action." end
  if not Active() then return nil, "Enable Action Bar Profiles before clearing a setup." end
  local context = Context()
  if applying or resolvingMacro or not ready or not SameContext(context, settled) then return nil, "Wait for loading to finish, then try again." end
  local safe, reason = SafeState()
  if not safe then return nil, reason end
  if kind == "bindings" then
    if BindingOwner() then return nil, "Disable Key Bind Profiles and reload before clearing keybinds." end
    if type(LoadBindings) ~= "function" or type(SetBinding) ~= "function" or type(SaveBindings) ~= "function" then return nil, "The client binding APIs are unavailable." end
  elseif type(PickupAction) ~= "function" or type(ClearCursor) ~= "function" then return nil, "The client action-bar APIs are unavailable." end
  return context
end
local function IsActionBarBinding(command)
  local button = tonumber(command:match("^ACTIONBUTTON(%d+)$"))
  if Integer(button, 12) then return true end
  local bar, id = command:match("^MULTIACTIONBAR([1-7])BUTTON(%d+)$")
  if bar and Integer(tonumber(id), 12) then return true end
  local prefix, index = command:match("^CLICK ([%w_]-)(%d+):[%w]+$")
  if not Integer(tonumber(index), 12) then return false end
  return prefix == "ActionButton" or prefix == "MultiBarBottomLeftButton" or prefix == "MultiBarBottomRightButton"
    or prefix == "MultiBarLeftButton" or prefix == "MultiBarRightButton" or prefix == "MultiBar5Button"
    or prefix == "MultiBar6Button" or prefix == "MultiBar7Button"
end
local function SlotOccupied(slot)
  local hasAction = C_ActionBar and C_ActionBar.HasAction or HasAction
  if type(hasAction) == "function" then
    local ok, occupied = Call(hasAction, slot)
    assert(ok and type(occupied) == "boolean", "Action-slot occupancy is unreadable: " .. slot)
    return occupied
  end
  local ok, kind = Call(GetActionInfo, slot)
  assert(ok, "Action-slot data is unreadable: " .. slot)
  return kind ~= nil
end
function Profiles:CanClear(kind) return ClearContext(kind) ~= nil end
function Profiles:Clear(kind)
  local context, reason = ClearContext(kind)
  if not context then self.issues.clear = reason; return false end
  Cancel(); self.issues.clear = nil
  applying = true
  local ok, failure = pcall(function()
    local function CheckContext()
      local safe, message = SafeState()
      assert(safe and SameContext(context, Context()), message or "The character or spec changed.")
    end
    if kind == "bars" then
      local occupied, excluded = {}, ExcludedActionSlots()
      -- Read all normal pages before the first mutation; ignore transfer filters.
      for slot = 1, SLOT_COUNT do if not excluded[slot] and SlotOccupied(slot) then occupied[#occupied + 1] = slot end end
      for _, slot in ipairs(occupied) do
        CheckContext()
        assert(Call(PickupAction, slot), "Unable to clear action slot " .. slot)
        assert(Call(ClearCursor) and not Read(GetCursorInfo), "Unable to clear the cursor. Cancel it before retrying.")
        assert(not SlotOccupied(slot), "Action slot could not be cleared: " .. slot)
      end
      for slot = 1, SLOT_COUNT do if not excluded[slot] then assert(not SlotOccupied(slot), "Action slot is still occupied: " .. slot) end end
      macroActions = {}
    else
      local bindings, message = Bindings({}, true)
      assert(bindings, message)
      local wanted = {}
      for token, binding in pairs(bindings) do if not IsActionBarBinding(binding.command) then wanted[token] = binding end end
      CheckContext()
      -- Copy active controls into character scope so clearing never edits
      -- account-wide bindings or inherits unrelated dormant character controls.
      if Read(GetCurrentBindingSet) ~= 2 then assert(BindingWrite(LoadBindings, 2), "Unable to select character keybinds.") end
      local saved, saveReason = WriteBindings(wanted, {}, {}, true)
      assert(saved, saveReason)
    end
  end)
  applying = false
  if not ok then self.issues.clear = tostring(failure); return false end
  if kind == "bindings" and Main(context) then self:Capture() end
  return true
end
function Profiles:PromptClear(kind)
  local context, reason = ClearContext(kind)
  if not context then self.issues.clear = reason; return false end
  if type(StaticPopupDialogs) ~= "table" or type(StaticPopup_Show) ~= "function" then self.issues.clear = "The confirmation dialog is unavailable."; return false end
  Cancel()
  local data = { context = context, generation = self.generation, kind = kind }
  confirmation = data
  StaticPopupDialogs[CLEAR_POPUP] = {
    text = "%s", button1 = "Clear", button2 = CANCEL or "Cancel",
    OnAccept = function(_, accepted)
      if confirmation ~= accepted then return end
      confirmation = nil
      if accepted.generation ~= Profiles.generation or not SameContext(accepted.context, Context()) then
        Profiles.issues.clear = "The character or spec changed. Click Clear again to review."
      else Profiles:Clear(accepted.kind) end
      Report()
    end,
    OnCancel = function(_, canceled) if confirmation == canceled then confirmation = nil end end,
    OnHide = function(_, hidden) if confirmation == hidden then confirmation = nil end end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  }
  local message = kind == "bars" and ("Clear all action bars on %s?\n\nRemoves all actions from normal player bars, including hidden pages, outfits, toys and professions. Macros and keybinds are kept. No restore backup is created."):format(context.name)
    or ("Clear all action-bar keybinds on %s?\n\nRemoves bindings for bars 1-8 on this character. Movement, chat and other controls are kept. Shared account bindings are unchanged."):format(context.name)
  local shown, popup = Call(StaticPopup_Show, CLEAR_POPUP, message, nil, data)
  if not shown or not popup then confirmation = nil; self.issues.clear = "The confirmation dialog could not be opened."; return false end
  self.issues.clear = nil
  return true
end
local function FinishConfirmation(data, replaceCharacters)
  if confirmation ~= data then return end
  confirmation = nil
  local active = Active()
  local context = Context()
  local record = context and Record(context)
  local current = record and record.current
  local index = MacroIndex()
  local macros = index and CharacterMacros(index)
  if not active or data.generation ~= Profiles.generation or not SameContext(context, data.context)
    or not Equal(current, data.snapshot) or not macros or not Equal(macros, data.macros) then
    Profiles.issues.apply = "The character, spec, saved setup or macros changed. Apply again to review the current setup."
    Report(); return
  end
  Profiles:Apply(data.snapshot, replaceCharacters, data.mode)
  Report()
end
function Profiles:PromptApply(snapshot, mode)
  mode = mode or "all"
  if not Active() or not ready or applying or resolvingMacro or not SameContext(Context(), settled) or BindingOwner() then
    return self:Apply(snapshot, false, mode)
  end
  if mode == "bars" then return self:Apply(snapshot, false, mode) end
  local context = Context()
  local record = Record(context)
  if not snapshot then
    if Main(context) or not record or not record.current or record.current.guid ~= record.source.guid then return self:Apply(nil, false, mode) end
    snapshot = record.current
  end
  if not ValidSnapshot(snapshot, context.classID, context.specID) then return self:Apply(snapshot, false, mode) end
  local safe, reason = SafeState()
  if not safe then self.issues.apply = reason; return false end
  local index; index, reason = MacroIndex()
  if not index then self.issues.apply = reason; return false end
  local macros, count = CharacterMacros(index)
  local _, incoming = CharacterMacros(snapshot.macros)
  if count == 0 and incoming == 0 then return self:Apply(snapshot, false, mode) end
  if type(StaticPopupDialogs) ~= "table" or type(StaticPopup_Show) ~= "function" then
    self.issues.apply = "The macro choice dialog is unavailable. No setup was changed."
    return false
  end
  for _, which in ipairs({ POPUP, LEGACY_POPUP }) do
    StaticPopupDialogs[which] = {
      text = "%s", button1 = "Add Missing", button2 = CANCEL or "Cancel",
      button3 = which == POPUP and "Replace All" or nil,
      OnAccept = function(_, data) FinishConfirmation(data, false) end,
      OnAlt = function(_, data) FinishConfirmation(data, true) end,
      OnCancel = function(_, data) if confirmation == data then confirmation = nil end end,
      OnHide = function(_, data) if confirmation == data then confirmation = nil end end,
      timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
  end
  local data = { context = context, generation = self.generation, snapshot = Copy(snapshot), macros = macros, mode = mode }
  confirmation = data
  local message = ("Apply %s's %s %s?"):format(record.source.name, context.specName, mode == "macros" and "macros" or "backup")
  message = message .. (mode == "macros" and "\n\nAdd Missing: add missing saved character macros."
    or "\n\nAdd Missing: add missing required macros.")
  if snapshot.characterMacrosComplete then
    message = message .. ("\n\nReplace All: clear your %d character macros and copy all %d saved macros.\nExisting character macros are not backed up. Account macros are kept."):format(count, incoming)
  else
    message = message .. "\n\nOlder backup. Use Backup This Spec on the main to enable replacement."
  end
  if mode == "macros" then message = message .. "\n\nReplacing macros clears their old buttons. Use the full backup for bars and keybinds." end
  local shown, popup = Call(StaticPopup_Show, snapshot.characterMacrosComplete and POPUP or LEGACY_POPUP, message, nil, data)
  if not shown or not popup then confirmation = nil; self.issues.apply = "The macro choice dialog could not be opened."; return false end
  self.issues.apply = nil
  return true
end
local function ControllerSettings(category)
  local settings, panel = core.SettingsAPI, core.SettingsPanel
  if not settings or not settings.CreateElementInitializer or not panel or not panel.GetLayout then
    return core:AddSettingsSummary(category, function() return Profiles:GetControllerList() end)
  end
  local initializer = settings.CreateElementInitializer("WhatevrOCD_ActionProfileControllersTemplate", { dynamicHeight = true })
  function initializer:GetExtent() return self.extent or 90 end
  function initializer:InitFrame(frame)
    if frame.Title then frame.Title:Hide() end
    frame.whatevrControllerColumns = frame.whatevrControllerColumns or {}
    local width, gap = math.max(40, frame:GetWidth() - 55), 28
    local columns = width >= 740 and 2 or 1
    local left, right = Profiles:GetControllerList(columns)
    if right == "" then columns = 1 end
    local text, height = { left, right }, 0
    local cellWidth = (width - (columns - 1) * gap) / columns
    for index = 1, 2 do
      local label = frame.whatevrControllerColumns[index]
      if not label then
        label = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        label:SetJustifyH("LEFT"); label:SetJustifyV("TOP"); label:SetWordWrap(true)
        label:SetTextColor(1, 0.82, 0)
        frame.whatevrControllerColumns[index] = label
      end
      label:ClearAllPoints(); label:SetPoint("TOPLEFT", frame, "TOPLEFT", 35 + (index - 1) * (cellWidth + gap), 0)
      label:SetWidth(cellWidth); label:SetText(text[index])
      label:SetShown(index <= columns)
      if index <= columns then height = math.max(height, label:GetStringHeight()) end
    end
    self.extent = math.max(36, height + 12)
    frame:SetHeight(self.extent)
  end
  panel:GetLayout(category):AddInitializer(initializer)
  return initializer
end
local function SettingsPage()
  if settingsRegistered then return true end
  local settings = core.SettingsAPI
  local root = core:GetRootCategory()
  if not settings or not root or not Database() then return false end
  local category = settings.RegisterVerticalLayoutSubcategory(root, "Action Bars")
  local helpers = core.SettingsHelpers
  local specs = Profiles:GetSpecOptions()
  if #specs == 0 then return false end
  helpers:AddHeader(category, "Action Bar Profiles")
  helpers:AddCheckbox(category, "WHATEVROCD_ACTION_PROFILES", "Enable Action Bar Profiles", false,
    function() Database(); return db.enabled == true end, SetEnabled,
    "Automatically backs up mains and switches their spec keybinds. Alts apply manually.")
  local main = helpers:AddCheckbox(category, "WHATEVROCD_ACTION_PROFILES_MAIN", "Use This Character as Main for Specs", false,
    function() return Profiles:IsMainForSpecs() end, function(value) Profiles:SetMainForSpecs(value) end,
    "Select the specs this character backs up. Activate each once.")
  local entries = {}
  for _, spec in ipairs(specs) do
    local specID = spec.id
    local label = spec.name
    if type(spec.icon) == "number" or type(spec.icon) == "string" then label = ("|T%s:18:18:0:0|t %s"):format(spec.icon, label) end
    entries[#entries + 1] = { id = "WHATEVROCD_ACTION_PROFILES_SPEC_" .. specID, label = label,
      get = function() return Profiles:IsMainSpecSelected(specID) end,
      set = function(value) Profiles:SetMainSpec(specID, value) end }
  end
  local choices = helpers:AddCheckboxRow(category, entries)
  if choices and main then choices:SetParentInitializer(main, function() return Profiles:IsMainForSpecs() end) end
  core:AddSettingsSummary(category, function() return Profiles:GetPaneStatus() end)
  helpers:AddButtonRow(category, { leftText = "Backup This Spec", leftEnabled = function() return Profiles:CanBackup() end,
    leftCallback = function() Do(function() Profiles:Capture(true) end) end,
    rightText = "Apply This Spec's Backup", rightEnabled = function() return Profiles:CanApply() end,
    rightCallback = function() Do(function() Profiles:PromptApply() end) end })
  helpers:AddButtonRow(category, { leftText = "Apply This Spec's Macros", leftEnabled = function() return Profiles:CanApply() end,
    leftCallback = function() Do(function() Profiles:PromptApply(nil, "macros") end) end,
    rightText = "Apply This Spec's Main Action Bars", rightEnabled = function() return Profiles:CanApply() end,
    rightCallback = function() Do(function() Profiles:PromptApply(nil, "bars") end) end })
  helpers:AddButtonRow(category, { leftText = "Apply Talents Loadout", leftEnabled = function() return Profiles:CanApplyTalents() end,
    leftCallback = function() Do(function() Profiles:ApplyTalentsLoadout() end) end })
  helpers:AddButtonRow(category, { leftText = "Clear All Action Bars", leftEnabled = function() return Profiles:CanClear("bars") end,
    leftCallback = function() Do(function() Profiles:PromptClear("bars") end) end,
    rightText = "Clear All Keybinds", rightEnabled = function() return Profiles:CanClear("bindings") end,
    rightCallback = function() Do(function() Profiles:PromptClear("bindings") end) end })
  helpers:AddHeader(category, "Spec Controllers")
  ControllerSettings(category)
  settings.RegisterAddOnCategory(category)
  settingsRegistered = true
  return true
end
local module = { name = "Action Bar Profiles", defaultEnabled = true, showInModules = false, lifecyclePriority = 30 }
StartEvents = function()
  frame = frame or CreateFrame("Frame")
  frame:SetScript("OnEvent", function(_, event, unit)
    if resolvingMacro then return end
    if event == "ACTIONBAR_SLOT_CHANGED" then
      if Integer(unit, SLOT_COUNT) then macroActions[unit] = nil else macroActions = {} end
    elseif event == "UPDATE_MACROS" or event == "PLAYER_SPECIALIZATION_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
      macroActions = {}
    end
    if not Active() then return end
    if event == "CONFIG_COMMIT_FAILED" and talentImport then StopTalentImport("Talent import failed. Review the Talents window, then try again."); return end
    if event == "PLAYER_LOGOUT" then if ready then Profiles:Capture(false, true) end; return end
    if applying then return end
    if event == "PLAYER_SPECIALIZATION_CHANGED" and unit ~= "player" then return end
    if event == "UNIT_PET" and unit ~= "player" then return end
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_SPECIALIZATION_CHANGED"
      or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "TRAIT_CONFIG_UPDATED" or event == "PLAYER_TALENT_UPDATE" then
      Profiles:Request(true)
    elseif event == "ACTIONBAR_SLOT_CHANGED" then
      if not ready then Profiles:Request(true) elseif Main(Context()) then Profiles:Request() end
    elseif event == "UPDATE_BINDINGS" then
      -- Save edits before a subsequent spec change can replace live bindings.
      -- Never capture an incoming spec until its own bindings have loaded.
      if ready and SameContext(Context(), mainBindingsContext) then Profiles:Capture() end
      Profiles:Request(not ready)
    elseif event == "UPDATE_MACROS" or event == "SPELLS_CHANGED" or event == "ADDON_LOADED"
      or event == "UNIT_PET" or event == "PET_BAR_UPDATE" or event == "PET_UI_UPDATE" then
      Profiles:Request(not ready)
    elseif pending then Profiles:Request(not ready)
    else RefreshSettings() end
  end)
  for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
    "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "PLAYER_LOGOUT", "ACTIONBAR_SLOT_CHANGED", "UPDATE_MACROS", "UPDATE_BINDINGS",
    "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "UPDATE_VEHICLE_ACTIONBAR", "UPDATE_OVERRIDE_ACTIONBAR", "CURSOR_CHANGED", "ADDON_LOADED",
    "UNIT_PET", "PET_BAR_UPDATE", "PET_UI_UPDATE", "CONFIG_COMMIT_FAILED" }) do Call(frame.RegisterEvent, frame, event) end
end
function module:OnEnable()
  Database(); runtime = true; ready = false
  if db.enabled then StartEvents() end
  core:TryOptionalRegistration("settings.actionBarProfiles", SettingsPage, 30)
  if Read(IsLoggedIn) then Profiles:Request(true) end
end
function module:OnDisable()
  runtime, ready, settled = false, false, nil
  mainBindingsContext = nil
  macroActions = {}
  StopTalentImport()
  Cancel()
  if frame then frame:UnregisterAllEvents() end
end
core:RegisterModule(OWNER, module)
core:RegisterSlashSubcommand("barprofiles", function(message)
  local action = type(message) == "string" and message:match("^%S+%s+(%S+)")
  if action == "enable" then SetEnabled(true)
  elseif action == "disable" then SetEnabled(false)
  elseif action == "main" then Profiles:AssignMain()
  elseif action == "save" then Profiles:Capture(true)
  elseif action == "apply" then Profiles:PromptApply()
  elseif action == "macros" then Profiles:PromptApply(nil, "macros")
  elseif action == "bars" then Profiles:PromptApply(nil, "bars")
  elseif action == "recover" then Profiles:RecoverMacros()
  elseif action == "recoverprevious" then Profiles:RecoverMacros(true)
  elseif action == "previous" then Profiles:PreviousMain() end
  Report()
end)
