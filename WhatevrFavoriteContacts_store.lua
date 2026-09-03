local _, core = ...
core:RegisterDatabaseRootKey("account", "favoriteContacts")

local FavoriteContacts = core.FavoriteContacts or {}
core.FavoriteContacts = FavoriteContacts

local Store = {}
FavoriteContacts.Store = Store

local SCHEMA_VERSION = 3
local SLOT_LIMITS = { mail = 22, craftOrder = 11 }
local SLOT_KEYS = { mail = "mailSlots", craftOrder = "craftingOrderSlots" }
local accountStore

local function Trim(value)
  if type(value) == "number" then value = tostring(value) end
  if type(value) ~= "string" then return "" end
  return value:match("^%s*(.-)%s*$") or ""
end

local function IsValidSlot(context, slot)
  return type(slot) == "number" and slot >= 1 and slot <= (SLOT_LIMITS[context] or 0) and slot == math.floor(slot)
end

local function NewAccountStore()
  return { contacts = {}, mailSlots = {}, craftingOrderSlots = {}, nextManualID = 1 }
end

local function GetSlots(context)
  local key = SLOT_KEYS[context]
  return accountStore and key and accountStore[key] or nil
end

local function IsValidContact(contact)
  return type(contact) == "table" and Trim(contact.recipient) ~= ""
    and (type(contact.icon) == "string" or type(contact.icon) == "number")
end

local function CopyContact(contact, kind)
  local contactKind = (kind or contact.kind) == "character" and "character" or "manual"
  return {
    recipient = Trim(contact.recipient), icon = contact.icon, note = Trim(contact.note),
    kind = contactKind, classID = tonumber(contact.classID),
    classFile = type(contact.classFile) == "string" and contact.classFile or nil,
    specID = tonumber(contact.specID), lastSeen = tonumber(contact.lastSeen),
  }
end

local function NewManualID(store)
  local id
  repeat
    id = "manual:" .. tostring(store.nextManualID)
    store.nextManualID = store.nextManualID + 1
  until not store.contacts[id]
  return id
end

local function NormalizeAccountStore(candidate)
  candidate = type(candidate) == "table" and candidate or {}
  local normalized = NewAccountStore()
  normalized.nextManualID = math.max(1, math.floor(tonumber(candidate.nextManualID) or 1))
  if type(candidate.contacts) == "table" then
    for id, contact in pairs(candidate.contacts) do
      if type(id) == "string" and IsValidContact(contact) then
        normalized.contacts[id] = CopyContact(contact)
        local manualNumber = tonumber(id:match("^manual:(%d+)$"))
        if manualNumber and manualNumber >= normalized.nextManualID then normalized.nextManualID = manualNumber + 1 end
      end
    end
  end
  for context, key in pairs(SLOT_KEYS) do
    local source = type(candidate[key]) == "table" and candidate[key] or {}
    for slot, id in pairs(source) do
      local numericSlot = tonumber(slot)
      if IsValidSlot(context, numericSlot) and type(id) == "string" and normalized.contacts[id] then
        normalized[key][numericSlot] = id
      end
    end
  end
  return normalized
end

local function MigrateDirectContactStore(candidate)
  local migrated, idsByRecipient = NewAccountStore(), {}
  candidate = type(candidate) == "table" and candidate or {}
  for context, key in pairs(SLOT_KEYS) do
    local source = type(candidate[key]) == "table" and candidate[key] or {}
    for slot = 1, SLOT_LIMITS[context] do
      local contact = source[slot] or source[tostring(slot)]
      if IsValidContact(contact) then
        local recipientKey = Trim(contact.recipient):lower()
        local id = idsByRecipient[recipientKey]
        if not id then
          id = NewManualID(migrated)
          migrated.contacts[id] = CopyContact(contact, "manual")
          idsByRecipient[recipientKey] = id
        end
        migrated[key][slot] = id
      end
    end
  end
  return migrated
end

local function MigrateLegacyRealmStore(realms)
  if type(realms) ~= "table" then return NewAccountStore() end
  local direct = { mailSlots = {}, craftingOrderSlots = {} }
  local function RecipientExists(slots, recipient)
    local wanted = Trim(recipient):lower()
    for _, contact in pairs(slots) do if Trim(contact.recipient):lower() == wanted then return true end end
    return false
  end
  local function MergeRealm(legacy)
    if type(legacy) ~= "table" then return end
    local contacts = type(legacy.contacts) == "table" and legacy.contacts or {}
    for context, key in pairs(SLOT_KEYS) do
      local slots, target = type(legacy[key]) == "table" and legacy[key] or {}, direct[key]
      for preferredSlot = 1, SLOT_LIMITS[context] do
        local contactID = slots[preferredSlot] or slots[tostring(preferredSlot)]
        local contact = contactID and (contacts[contactID] or contacts[tostring(contactID)]) or nil
        if IsValidContact(contact) and not RecipientExists(target, contact.recipient) then
          local targetSlot = not target[preferredSlot] and preferredSlot or nil
          if not targetSlot then
            for slot = 1, SLOT_LIMITS[context] do if not target[slot] then targetSlot = slot; break end end
          end
          if targetSlot then target[targetSlot] = contact end
        end
      end
    end
  end
  local realmID = type(GetRealmID) == "function" and GetRealmID() or nil
  local activeKey = type(realmID) == "number" and realmID > 0 and tostring(realmID) or nil
  if activeKey then MergeRealm(realms[realmID] or realms[activeKey]) end
  local keys = {}
  for key in pairs(realms) do if tostring(key) ~= activeKey then keys[#keys + 1] = key end end
  table.sort(keys, function(left, right) return tostring(left) < tostring(right) end)
  for _, key in ipairs(keys) do MergeRealm(realms[key]) end
  return MigrateDirectContactStore(direct)
end

local function CharacterRecipient()
  local name, realm
  if type(UnitFullName) == "function" then name, realm = UnitFullName("player") end
  name = Trim(name ~= "" and name or (type(UnitName) == "function" and UnitName("player") or ""))
  realm = Trim(realm ~= "" and realm or (type(GetNormalizedRealmName) == "function" and GetNormalizedRealmName() or ""))
  if name == "" then return nil end
  return realm == "" and name or (name .. "-" .. realm:gsub("%s+", ""))
end

local function FindContactIDByRecipient(recipient, kind)
  local recipientKey = Trim(recipient):lower()
  for id, contact in pairs(accountStore.contacts) do
    if (not kind or contact.kind == kind) and contact.recipient:lower() == recipientKey then return id end
  end
end

local function ReplaceContactID(oldID, newID)
  for _, key in pairs(SLOT_KEYS) do
    for slot, id in pairs(accountStore[key]) do
      if id == oldID then accountStore[key][slot] = newID end
    end
  end
end

function Store:Initialize()
  WhatevrOCDDB = WhatevrOCDDB or {}
  local root = WhatevrOCDDB.favoriteContacts
  if type(root) ~= "table" then root = {}; WhatevrOCDDB.favoriteContacts = root end
  if tonumber(root.version) == SCHEMA_VERSION and type(root.store) == "table" then
    accountStore = NormalizeAccountStore(root.store)
  elseif type(root.store) == "table" then
    accountStore = MigrateDirectContactStore(root.store)
  else
    accountStore = MigrateLegacyRealmStore(root.realms)
  end
  root.version, root.store = SCHEMA_VERSION, accountStore
  core:PruneDatabaseTable(root, { version = true, store = true })
end

function Store:RecordPlayer()
  if not accountStore then return nil end
  local recipient = CharacterRecipient()
  if not recipient then return nil end
  local id, existing = "character:" .. recipient:lower()
  existing = accountStore.contacts[id]
  local _, classFile, classID = UnitClass("player")
  local specIndex = type(GetSpecialization) == "function" and GetSpecialization() or nil
  local specID, specIcon
  if specIndex and type(GetSpecializationInfo) == "function" then
    specID, _, _, specIcon = GetSpecializationInfo(specIndex)
  end
  local icon = specIcon
  if not icon and FavoriteContacts.Icons and type(FavoriteContacts.Icons.GetClassIcon) == "function" then
    icon = FavoriteContacts.Icons:GetClassIcon(classID)
  end
  accountStore.contacts[id] = {
    recipient = recipient, icon = icon or "INV_Misc_GroupLooking", note = existing and Trim(existing.note) or "",
    kind = "character", classID = classID, classFile = classFile, specID = specID,
    lastSeen = type(time) == "function" and time() or nil,
  }
  local manualID = FindContactIDByRecipient(recipient, "manual")
  if not manualID then manualID = FindContactIDByRecipient(recipient:match("^([^-]+)") or recipient, "manual") end
  if manualID and manualID ~= id then
    local manual = accountStore.contacts[manualID]
    if accountStore.contacts[id].note == "" then accountStore.contacts[id].note = Trim(manual.note) end
    ReplaceContactID(manualID, id)
    accountStore.contacts[manualID] = nil
  end
  return id
end

function Store:GetSlotLimit(context) return SLOT_LIMITS[context] or 0 end

function Store:GetContact(context, slot)
  local slots = GetSlots(context)
  local id = slots and slots[slot]
  return id and accountStore.contacts[id] or nil, id
end

function Store:GetContactByID(id) return accountStore and accountStore.contacts[id] or nil end

function Store:GetContacts()
  local result = {}
  if not accountStore then return result end
  for id, contact in pairs(accountStore.contacts) do result[#result + 1] = { id = id, contact = contact } end
  table.sort(result, function(left, right)
    if left.contact.kind ~= right.contact.kind then return left.contact.kind == "character" end
    return left.contact.recipient:lower() < right.contact.recipient:lower()
  end)
  return result
end

function Store:SaveManual(id, recipient, icon, note)
  if not accountStore then return nil end
  recipient, note = Trim(recipient), Trim(note)
  if recipient == "" or (type(icon) ~= "string" and type(icon) ~= "number") then return nil end
  if id and (not accountStore.contacts[id] or accountStore.contacts[id].kind ~= "manual") then return nil end
  id = id or NewManualID(accountStore)
  accountStore.contacts[id] = { recipient = recipient, icon = icon, note = note, kind = "manual" }
  return id
end

function Store:DeleteContact(id)
  if not accountStore or not accountStore.contacts[id] then return false end
  accountStore.contacts[id] = nil
  for _, key in pairs(SLOT_KEYS) do
    for slot, placedID in pairs(accountStore[key]) do if placedID == id then accountStore[key][slot] = nil end end
  end
  return true
end

function Store:IsAssigned(context, id)
  local slots = GetSlots(context)
  if not slots then return false end
  for _, placedID in pairs(slots) do if placedID == id then return true end end
  return false
end

function Store:GetOrder(context, id)
  local slots, order = GetSlots(context), 0
  if not slots then return nil end
  for slot = 1, SLOT_LIMITS[context] do
    if slots[slot] then
      order = order + 1
      if slots[slot] == id then return order end
    end
  end
end

function Store:SetAssigned(context, id, assigned)
  local slots = GetSlots(context)
  if not slots or not accountStore.contacts[id] then return false, "invalid" end
  if assigned then
    if self:IsAssigned(context, id) then return true end
    for slot = 1, SLOT_LIMITS[context] do if not slots[slot] then slots[slot] = id; return true end end
    return false, "full"
  end
  for slot, placedID in pairs(slots) do if placedID == id then slots[slot] = nil end end
  return true
end

function Store:MoveContact(context, id, direction)
  local slots = GetSlots(context)
  direction = direction and (direction < 0 and -1 or 1) or 0
  if not slots or direction == 0 then return false end
  local occupied, currentIndex = {}
  for slot = 1, SLOT_LIMITS[context] do
    if slots[slot] then
      occupied[#occupied + 1] = slot
      if slots[slot] == id and not currentIndex then currentIndex = #occupied end
    end
  end
  if not currentIndex then return false end
  local currentSlot, otherSlot = occupied[currentIndex], occupied[currentIndex + direction]
  if not otherSlot then return false end
  slots[currentSlot], slots[otherSlot] = slots[otherSlot], slots[currentSlot]
  return true
end

function Store:MovePlacement(sourceContext, sourceSlot, targetContext, targetSlot, copy)
  local sourceSlots, targetSlots = GetSlots(sourceContext), GetSlots(targetContext)
  if not sourceSlots or not targetSlots or not IsValidSlot(sourceContext, sourceSlot)
    or not IsValidSlot(targetContext, targetSlot) then return false end
  local sourceID, targetID = sourceSlots[sourceSlot], targetSlots[targetSlot]
  if not sourceID then return false end
  if sourceContext == targetContext and sourceSlot == targetSlot then return true end
  if copy and not targetID then targetSlots[targetSlot] = sourceID
  else sourceSlots[sourceSlot], targetSlots[targetSlot] = targetID, sourceID end
  return true
end
