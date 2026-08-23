local _, core = ...

local FavoriteContacts = core.FavoriteContacts or {}
core.FavoriteContacts = FavoriteContacts

local Store = {}
FavoriteContacts.Store = Store

local SCHEMA_VERSION = 1
local SLOT_LIMITS = {
  mail = 22,
  craftOrder = 11,
}

local realmStore

local function Trim(value)
  if type(value) == "number" then value = tostring(value) end
  if type(value) ~= "string" then return "" end
  return value:match("^%s*(.-)%s*$") or ""
end

local function GetRealmKey()
  local realmID = type(GetRealmID) == "function" and GetRealmID() or nil
  if type(realmID) == "number" and realmID > 0 then return realmID end
  local normalizedName = type(GetNormalizedRealmName) == "function" and GetNormalizedRealmName() or GetRealmName()
  return "name:" .. tostring(normalizedName or "unknown")
end

local function IsValidContact(contact)
  return type(contact) == "table"
    and type(contact.recipient) == "string"
    and Trim(contact.recipient) ~= ""
    and (type(contact.icon) == "string" or type(contact.icon) == "number")
end

local function NormalizeRealmStore(candidate)
  local store = type(candidate) == "table" and candidate or {}
  store.nextContactID = math.max(1, math.floor(tonumber(store.nextContactID) or 1))
  store.contacts = type(store.contacts) == "table" and store.contacts or {}
  store.mailSlots = type(store.mailSlots) == "table" and store.mailSlots or {}
  store.craftingOrderSlots = type(store.craftingOrderSlots) == "table" and store.craftingOrderSlots or {}

  local highestID = 0
  for contactID, contact in pairs(store.contacts) do
    local numericID = tonumber(contactID)
    if not numericID or numericID < 1 or numericID ~= math.floor(numericID) or not IsValidContact(contact) then
      store.contacts[contactID] = nil
    else
      if numericID ~= contactID then
        store.contacts[numericID] = contact
        store.contacts[contactID] = nil
      end
      contact.recipient = Trim(contact.recipient)
      contact.note = Trim(contact.note)
      core:PruneDatabaseTable(contact, { recipient=true, icon=true, note=true })
      highestID = math.max(highestID, numericID)
    end
  end
  store.nextContactID = math.max(store.nextContactID, highestID + 1)

  local function ValidateSlots(slots, limit)
    for slot, contactID in pairs(slots) do
      local numericSlot, numericID = tonumber(slot), tonumber(contactID)
      if not numericSlot or numericSlot < 1 or numericSlot > limit or numericSlot ~= math.floor(numericSlot)
        or not numericID or not store.contacts[numericID] then
        slots[slot] = nil
      else
        if numericSlot ~= slot then slots[numericSlot], slots[slot] = numericID, nil end
      end
    end
  end

  ValidateSlots(store.mailSlots, SLOT_LIMITS.mail)
  ValidateSlots(store.craftingOrderSlots, SLOT_LIMITS.craftOrder)
  core:PruneDatabaseTable(store, {
    nextContactID=true,
    contacts=true,
    mailSlots=true,
    craftingOrderSlots=true,
  })
  return store
end

local function GetSlots(context)
  if not realmStore then return nil end
  if context == "mail" then return realmStore.mailSlots end
  if context == "craftOrder" then return realmStore.craftingOrderSlots end
end

local function ContactIsPlaced(contactID)
  for _, context in ipairs({ "mail", "craftOrder" }) do
    for _, placedID in pairs(GetSlots(context)) do
      if placedID == contactID then return true end
    end
  end
  return false
end

local function RemoveUnplacedContact(contactID)
  if contactID and realmStore.contacts[contactID] and not ContactIsPlaced(contactID) then
    realmStore.contacts[contactID] = nil
  end
end

function Store:Initialize()
  WhatevrOCDDB = WhatevrOCDDB or {}
  local root = WhatevrOCDDB.favoriteContacts
  if type(root) ~= "table" or root.version ~= SCHEMA_VERSION or type(root.realms) ~= "table" then
    root = { version = SCHEMA_VERSION, realms = {} }
    WhatevrOCDDB.favoriteContacts = root
  end
  core:PruneDatabaseTable(root, { version=true, realms=true })

  local realmKey = GetRealmKey()
  realmStore = NormalizeRealmStore(root.realms[realmKey])
  root.realms[realmKey] = realmStore
end

function Store:GetSlotLimit(context)
  return SLOT_LIMITS[context] or 0
end

function Store:GetContactID(context, slot)
  local slots = GetSlots(context)
  return slots and slots[slot] or nil
end

function Store:GetContact(context, slot)
  local contactID = self:GetContactID(context, slot)
  return contactID and realmStore.contacts[contactID] or nil, contactID
end

function Store:FindContactID(recipient, ignoredContactID)
  local key = Trim(recipient):lower()
  if key == "" then return nil end
  for contactID, contact in pairs(realmStore.contacts) do
    if contactID ~= ignoredContactID and contact.recipient:lower() == key then return contactID end
  end
end

function Store:SaveContact(context, slot, existingContactID, recipient, icon, note)
  local slots = GetSlots(context)
  if not slots or slot < 1 or slot > self:GetSlotLimit(context) then return nil end

  recipient, note = Trim(recipient), Trim(note)
  if recipient == "" then return nil end

  local duplicateID = self:FindContactID(recipient, existingContactID)
  local contactID = duplicateID or existingContactID
  if not contactID or not realmStore.contacts[contactID] then
    contactID = realmStore.nextContactID
    realmStore.nextContactID = contactID + 1
    realmStore.contacts[contactID] = {}
  end

  local previousID = slots[slot]
  local contact = realmStore.contacts[contactID]
  contact.recipient = recipient
  contact.icon = icon
  contact.note = note
  slots[slot] = contactID

  if duplicateID and existingContactID and existingContactID ~= duplicateID then
    for _, otherContext in ipairs({ "mail", "craftOrder" }) do
      local otherSlots = GetSlots(otherContext)
      for otherSlot, placedID in pairs(otherSlots) do
        if placedID == existingContactID then otherSlots[otherSlot] = duplicateID end
      end
    end
    realmStore.contacts[existingContactID] = nil
  end

  if previousID ~= contactID then RemoveUnplacedContact(previousID) end
  return contactID
end

function Store:RemovePlacement(context, slot)
  local slots = GetSlots(context)
  if not slots then return end
  local contactID = slots[slot]
  slots[slot] = nil
  RemoveUnplacedContact(contactID)
end

function Store:MovePlacement(sourceContext, sourceSlot, targetContext, targetSlot, copy)
  local sourceSlots, targetSlots = GetSlots(sourceContext), GetSlots(targetContext)
  if not sourceSlots or not targetSlots then return false end
  if sourceSlot < 1 or sourceSlot > self:GetSlotLimit(sourceContext)
    or targetSlot < 1 or targetSlot > self:GetSlotLimit(targetContext) then return false end

  local sourceID, targetID = sourceSlots[sourceSlot], targetSlots[targetSlot]
  if not sourceID then return false end
  if sourceContext == targetContext and sourceSlot == targetSlot then return true end

  if copy and not targetID then
    targetSlots[targetSlot] = sourceID
  else
    sourceSlots[sourceSlot], targetSlots[targetSlot] = targetID, sourceID
  end
  return true
end

function Store:GetContactByID(contactID)
  return contactID and realmStore.contacts[contactID] or nil
end

function Store:Trim(value)
  return Trim(value)
end
