-- Feature bundle. Sections keep independent local scopes and original load order.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrFavoriteContacts_store.lua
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
    kind = contactKind, customIcon = contact.customIcon == true,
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
  local _, _, classID = UnitClass("player")
  local classIcon = FavoriteContacts.Icons and type(FavoriteContacts.Icons.GetClassIcon) == "function"
    and FavoriteContacts.Icons:GetClassIcon(classID) or nil
  local customIcon = existing ~= nil and existing.customIcon == true
  local icon = customIcon and existing.icon or classIcon
  accountStore.contacts[id] = {
    recipient = recipient, icon = icon or "INV_Misc_GroupLooking", note = existing and Trim(existing.note) or "",
    kind = "character", customIcon = customIcon,
  }
  local manualID = FindContactIDByRecipient(recipient, "manual")
  if not manualID then manualID = FindContactIDByRecipient(recipient:match("^([^-]+)") or recipient, "manual") end
  if manualID and manualID ~= id then
    local manual = accountStore.contacts[manualID]
    accountStore.contacts[id].icon = manual.icon
    accountStore.contacts[id].customIcon = true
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

function Store:SaveContact(id, recipient, icon, note)
  if not accountStore then return nil end
  recipient, note = Trim(recipient), Trim(note)
  if recipient == "" or (type(icon) ~= "string" and type(icon) ~= "number") then return nil end
  local existing = id and accountStore.contacts[id] or nil
  if id and not existing then return nil end
  if existing and existing.kind == "character" then
    existing.icon = icon
    existing.note = note
    existing.customIcon = true
    return id
  end
  id = id or NewManualID(accountStore)
  accountStore.contacts[id] = { recipient = recipient, icon = icon, note = note, kind = "manual" }
  return id
end

function Store:SaveManual(id, recipient, icon, note)
  return self:SaveContact(id, recipient, icon, note)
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
-- END FEATURE: WhatevrFavoriteContacts_store.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrFavoriteContacts_icons.lua
local _, core = ...

local FavoriteContacts = core.FavoriteContacts or {}
core.FavoriteContacts = FavoriteContacts

local Icons = {}
FavoriteContacts.Icons = Icons

local SafeCall = assert(core.SafeCallValues, "WhatevrOCD safe value helpers must load first")

local SafeField = assert(core.SafeFieldValue, "WhatevrOCD safe value helpers must load first")

local CLASS_ICONS = {
  { 1, "ClassIcon_Warrior", "Warrior" },
  { 2, "ClassIcon_Paladin", "Paladin" },
  { 3, "ClassIcon_Hunter", "Hunter" },
  { 4, "ClassIcon_Rogue", "Rogue" },
  { 5, "ClassIcon_Priest", "Priest" },
  { 6, "ClassIcon_DeathKnight", "Death Knight" },
  { 7, "ClassIcon_Shaman", "Shaman" },
  { 8, "ClassIcon_Mage", "Mage" },
  { 9, "ClassIcon_Warlock", "Warlock" },
  { 10, "ClassIcon_Monk", "Monk" },
  { 11, "ClassIcon_Druid", "Druid" },
  { 12, "ClassIcon_DemonHunter", "Demon Hunter" },
  { 13, "classicon_evoker", "Evoker" },
}

local classIconsByID = {}
for _, class in ipairs(CLASS_ICONS) do classIconsByID[class[1]] = class[2] end

local entries, resolveCache

local function Trim(value)
  return type(value) == "string" and value:match("^%s*(.-)%s*$") or ""
end

local function CacheKey(value)
  return type(value) .. ":" .. (type(value) == "string" and value:lower() or tostring(value))
end

local function QueryAtlasInfo(value)
  if C_Texture and type(C_Texture.GetAtlasInfo) == "function" then
    local ok, info = pcall(C_Texture.GetAtlasInfo, value)
    if ok then return info end
  end
  if type(_G.GetAtlasInfo) == "function" then
    local ok, info = pcall(_G.GetAtlasInfo, value)
    if ok then return info end
  end
end

local function GetTextureFileID(value)
  local numeric = tonumber(value)
  if numeric and numeric > 0 then return numeric end
  local path = "Interface\\Icons\\" .. value
  if C_Texture and type(C_Texture.GetFileIDFromPath) == "function" then
    local ok, fileID = pcall(C_Texture.GetFileIDFromPath, path)
    if ok and fileID and fileID > 0 then return fileID end
  end
  if type(_G.GetFileIDFromPath) == "function" then
    local ok, fileID = pcall(_G.GetFileIDFromPath, path)
    if ok and fileID and fileID > 0 then return fileID end
  end
end

function Icons:Resolve(value)
  if type(value) == "number" then
    return value > 0 and "texture" or nil, value, value > 0
  end
  value = Trim(value)
  if value == "" then return nil, nil, false end

  resolveCache = resolveCache or {}
  local key = CacheKey(value)
  local cached = resolveCache[key]
  if cached then return cached.kind, cached.value, cached.valid end

  local kind, resolved
  if QueryAtlasInfo(value) then
    kind, resolved = "atlas", value
  else
    resolved = GetTextureFileID(value)
    if resolved then kind = "texture" end
  end
  cached = { kind = kind, value = resolved or value, valid = kind ~= nil }
  resolveCache[key] = cached
  return cached.kind, cached.value, cached.valid
end

local function AddEntry(value, label)
  local _, _, valid = Icons:Resolve(value)
  if valid then entries[#entries + 1] = { value = value, label = label or tostring(value) } end
end

local function GetClassName(classID, fallback)
  if type(GetClassInfo) == "function" then
    local name = SafeCall(GetClassInfo, classID)
    if name and name ~= "" then return name end
  end
  if C_CreatureInfo and type(C_CreatureInfo.GetClassInfo) == "function" then
    local info = SafeCall(C_CreatureInfo.GetClassInfo, classID)
    local name = SafeField(info, "className")
    if name and name ~= "" then return name end
  end
  return fallback
end

local function BuildEntries()
  entries, resolveCache = {}, {}
  for _, class in ipairs(CLASS_ICONS) do AddEntry(class[2], GetClassName(class[1], class[3])) end

  local getSpecCount = C_SpecializationInfo and C_SpecializationInfo.GetNumSpecializationsForClassID
  if type(getSpecCount) ~= "function" or type(GetSpecializationInfoForClassID) ~= "function" then return end
  local sex = SafeCall(UnitSex, "player")
  for _, class in ipairs(CLASS_ICONS) do
    local count = SafeCall(getSpecCount, class[1]) or 0
    for specIndex = 1, count do
      local _, name, _, icon = SafeCall(GetSpecializationInfoForClassID, class[1], specIndex, sex)
      if icon and name then AddEntry(icon, name) end
    end
  end
end

local function EnsureEntries()
  if not entries then BuildEntries() end
end

function Icons:Apply(texture, value)
  if not texture then return false end
  local kind, resolved, valid = self:Resolve(value)
  if valid and kind == "atlas" then
    texture:SetTexture(nil)
    texture:SetAtlas(resolved)
    texture:SetTexCoord(0, 1, 0, 1)
  else
    texture:SetTexture(valid and resolved or 134400)
    texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  end
  return valid
end

function Icons:Filter(query)
  EnsureEntries()
  query = Trim(query):lower()
  local filtered = {}
  for _, entry in ipairs(entries) do
    if query == "" or entry.label:lower():find(query, 1, true) or tostring(entry.value):lower():find(query, 1, true) then
      filtered[#filtered + 1] = entry
    end
  end
  return filtered
end

function Icons:GetClassIcon(classID)
  return classIconsByID[tonumber(classID)]
end
-- END FEATURE: WhatevrFavoriteContacts_icons.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrFavoriteContacts_ui.lua
local ADDON_NAME, core = ...

local FavoriteContacts = core.FavoriteContacts
local Store, Icons = FavoriteContacts.Store, FavoriteContacts.Icons

local UI = {}
FavoriteContacts.UI = UI

local DEFAULT_ICON = "INV_Misc_GroupLooking"
local EMPTY_ICON = 4701874
local BUTTON_SIZE, BUTTON_SPACING = 36, 3
local ICON_BUTTON_SIZE, ICON_GRID_STEP, ICON_COLUMNS = 42, 45, 8
local DELETE_DIALOG = ADDON_NAME .. "_FAVORITE_CONTACTS_DELETE"
local LAYOUTS = {
  mail = { columns = 2, rows = 11, label = "Mail" },
  craftOrder = { columns = 1, rows = 11, label = "Crafting Order" },
}

local containers = {}
local masque, masqueGroups = nil, {}
local manager, editor
local dragState, dragIcon
local failedWindows = {}
local SafeMethod = assert(core.SafeMethod, "WhatevrOCD safe method helper must load first")

local function ConstructWindow(id, constructor)
  if failedWindows[id] then return nil end
  local result
  local succeeded = core:RunProtected("favoriteContacts.window." .. id,
    "Favorite Contacts " .. id .. " window construction", function()
      result = constructor()
    end)
  if succeeded and result then return result end
  failedWindows[id] = true
  local partial = _G[id]
  if partial and type(partial.Hide) == "function" then pcall(partial.Hide, partial) end
  return nil
end

local function HideButtonFramePortrait(frame)
  if frame.PortraitContainer then frame.PortraitContainer:Hide() end
  if frame.portrait then frame.portrait:Hide() end
end

local function GetMasqueGroup(key, label)
  if not masque then return nil end
  if not masqueGroups[key] then
    local succeeded, group = SafeMethod(masque, "Group", ADDON_NAME, "Favorite Contacts", label)
    if succeeded then masqueGroups[key] = group end
  end
  return masqueGroups[key]
end

local function InitializeVisualButton(button, size)
  button:SetSize(size, size)
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", 3, -3)
  icon:SetPoint("BOTTOMRIGHT", -3, 3)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  button:SetNormalAtlas("UI-HUD-ActionBar-IconFrame")
  local normal = button:GetNormalTexture()
  normal:ClearAllPoints()
  normal:SetAllPoints()
  button:SetPushedAtlas("UI-HUD-ActionBar-IconFrame-Down")
  local pushed = button:GetPushedTexture()
  pushed:ClearAllPoints()
  pushed:SetAllPoints()
  button:SetHighlightAtlas("UI-HUD-ActionBar-IconFrame-Mouseover", "ADD")
  local highlight = button:GetHighlightTexture()
  highlight:ClearAllPoints()
  highlight:SetAllPoints()
  local checked
  if type(button.SetCheckedTexture) == "function" then
    button:SetCheckedAtlas("UI-HUD-ActionBar-IconFrame-Mouseover", "ADD")
    checked = button:GetCheckedTexture()
    checked:ClearAllPoints()
    checked:SetAllPoints()
  end
  button.Icon, button.Normal, button.Pushed, button.Highlight, button.Checked = icon, normal, pushed, highlight, checked
  return button
end

local function CreateVisualButton(parent, size)
  return InitializeVisualButton(CreateFrame("Button", nil, parent), size)
end

local function AddButtonToMasque(button, group)
  if not group then return end
  SafeMethod(group, "AddButton", button, {
    Icon = button.Icon, Normal = button.Normal, Pushed = button.Pushed,
    Highlight = button.Highlight, Checked = button.Checked,
  }, "Action")
end

local function RefreshContainer(container)
  for slot, button in ipairs(container.buttons) do
    local contact = Store:GetContact(container.context, slot)
    if contact then
      Icons:Apply(button.Icon, contact.icon)
    else
      button.Icon:SetTexture(EMPTY_ICON)
      button.Icon:SetTexCoord(0, 1, 0, 1)
    end
    button.Icon:SetVertexColor(1, 1, 1, button.disabled and 0.5 or 1)
  end
  if container.masqueGroup then SafeMethod(container.masqueGroup, "ReSkin", true) end
end

function UI:RefreshAll()
  for _, container in pairs(containers) do RefreshContainer(container) end
  if manager and manager:IsShown() then self:RefreshManager() end
end

local function ShowContactTooltip(button)
  local contact = Store:GetContact(button.container.context, button.slot)
  GameTooltip:SetOwner(button, "ANCHOR_NONE")
  GameTooltip:SetPoint("TOPLEFT", button, "TOPRIGHT", 6, 2)
  if contact then
    GameTooltip:SetText(contact.recipient)
    if contact.note and contact.note ~= "" then
      GameTooltip:AddLine(contact.note, GRAY_FONT_COLOR.r, GRAY_FONT_COLOR.g, GRAY_FONT_COLOR.b, true)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Drag to reorder", 0.6, 0.8, 1)
  else
    GameTooltip:SetText("Empty contact slot")
  end
  GameTooltip:AddLine("Manage contacts in WhatevrOCD settings", 0.6, 0.8, 1)
  GameTooltip:Show()
end

local function HideContactTooltip(button)
  if GameTooltip:GetOwner() == button then GameTooltip:Hide() end
end

local function CreateDragIcon()
  if dragIcon then return end
  dragIcon = CreateFrame("Frame", nil, UIParent)
  dragIcon:SetSize(BUTTON_SIZE, BUTTON_SIZE)
  dragIcon:SetFrameStrata("TOOLTIP")
  dragIcon:EnableMouse(false)
  dragIcon.Icon = dragIcon:CreateTexture(nil, "ARTWORK")
  dragIcon.Icon:SetAllPoints()
  dragIcon:SetScript("OnUpdate", function(self)
    local scale, x, y = UIParent:GetEffectiveScale(), GetCursorPosition()
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
  end)
  dragIcon:Hide()
end

local function CancelDrag()
  dragState = nil
  if dragIcon then dragIcon:Hide() end
end

local function FindDropTarget()
  for _, container in pairs(containers) do
    if container:IsShown() then
      for _, button in ipairs(container.buttons) do if button:IsMouseOver() then return button end end
    end
  end
end

local function BeginDrag(button)
  if button.disabled then return end
  local contact = Store:GetContact(button.container.context, button.slot)
  if not contact then return end
  CreateDragIcon()
  dragState = { context = button.container.context, slot = button.slot }
  Icons:Apply(dragIcon.Icon, contact.icon)
  dragIcon:Show()
end

local function FinishDrag()
  if not dragState then return end
  local source, target = dragState, FindDropTarget()
  CancelDrag()
  if not target or target.disabled then return end
  local targetContact = Store:GetContact(target.container.context, target.slot)
  local copy = IsShiftKeyDown() and targetContact == nil
  if Store:MovePlacement(source.context, source.slot, target.container.context, target.slot, copy) then UI:RefreshAll() end
end

local function CreateLabeledEditBox(parent, label, width, maxLetters)
  local editBox = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  editBox:SetSize(width, 22)
  editBox:SetAutoFocus(false)
  editBox:SetFontObject(ChatFontNormal)
  editBox:SetMaxLetters(maxLetters)
  editBox.Label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  editBox.Label:SetText(label)
  editBox.Label:SetWidth(90)
  editBox.Label:SetJustifyH("RIGHT")
  editBox.Label:SetPoint("RIGHT", editBox, "LEFT", -10, 0)
  return editBox
end

local function RefreshIconButtons(picker)
  local filtered = Icons:Filter(picker.IconSearch:GetText())
  local selectedValue = tostring(picker.owner.selectedIcon or ""):lower()
  for _, button in ipairs(picker.IconButtons) do button:Hide() end
  for index, entry in ipairs(filtered) do
    local button = picker.ButtonByEntry[entry]
    local zeroIndex = index - 1
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", (zeroIndex % ICON_COLUMNS) * ICON_GRID_STEP, -math.floor(zeroIndex / ICON_COLUMNS) * ICON_GRID_STEP)
    button:SetChecked(tostring(entry.value):lower() == selectedValue)
    button:Show()
  end
end

local function CreateIconPicker(owner)
  local picker = CreateFrame("Frame", "WhatevrOCDFavoriteContactsIconPicker", UIParent, "ButtonFrameTemplate")
  picker:SetSize(430, 510)
  picker:SetFrameStrata("FULLSCREEN_DIALOG")
  picker:SetFrameLevel(owner:GetFrameLevel() + 20)
  picker:SetClampedToScreen(true)
  picker:SetTitle("Choose Class or Specialization Icon")
  picker.owner = owner
  HideButtonFramePortrait(picker)
  picker.IconSearch = CreateLabeledEditBox(picker, "Find icon:", 250, 64)
  picker.IconSearch:SetPoint("TOPLEFT", 135, -64)
  picker.IconGrid = CreateFrame("Frame", nil, picker)
  picker.IconGrid:SetPoint("TOPLEFT", 31, -100)
  picker.IconGrid:SetSize(ICON_COLUMNS * ICON_GRID_STEP, 8 * ICON_GRID_STEP)
  picker.IconButtons, picker.ButtonByEntry = {}, {}
  local masqueGroup = GetMasqueGroup("picker", "Contact Icon Picker")
  for _, entry in ipairs(Icons:Filter("")) do
    local button = InitializeVisualButton(CreateFrame("CheckButton", nil, picker.IconGrid), ICON_BUTTON_SIZE)
    button.entry = entry
    button:SetScript("OnClick", function(self)
      owner.selectedIcon = self.entry.value
      Icons:Apply(owner.IconButton.Icon, self.entry.value)
      picker:Hide()
    end)
    button:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(self.entry.label)
      GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    AddButtonToMasque(button, masqueGroup)
    Icons:Apply(button.Icon, entry.value)
    picker.IconButtons[#picker.IconButtons + 1], picker.ButtonByEntry[entry] = button, button
  end
  if masqueGroup then SafeMethod(masqueGroup, "ReSkin", true) end
  picker.CloseButton = CreateFrame("Button", nil, picker, "SharedButtonTemplate")
  picker.CloseButton:SetSize(90, 22)
  picker.CloseButton:SetPoint("BOTTOMRIGHT", -8, 8)
  picker.CloseButton:SetText(CLOSE)
  picker.CloseButton:SetScript("OnClick", function() picker:Hide() end)
  picker.IconSearch:SetScript("OnTextChanged", function() RefreshIconButtons(picker) end)
  picker.IconSearch:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
  picker:SetScript("OnHide", function()
    GameTooltip:Hide()
    if owner.pickerOpen then owner.pickerOpen = nil; owner:Show() end
  end)
  picker:Hide()
  tinsert(UISpecialFrames, picker:GetName())
  RefreshIconButtons(picker)
  return picker
end

local function CreateIconPreview(parent, size)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(size, size)
  button.Icon = button:CreateTexture(nil, "ARTWORK")
  button.Icon:SetPoint("TOPLEFT", 3, -3)
  button.Icon:SetPoint("BOTTOMRIGHT", -3, 3)
  button:SetNormalAtlas("UI-HUD-ActionBar-IconFrame")
  local normal = button:GetNormalTexture()
  normal:ClearAllPoints()
  normal:SetAllPoints()
  button:SetHighlightAtlas("UI-HUD-ActionBar-IconFrame-Mouseover", "ADD")
  return button
end

local function CreateEditor()
  local window = CreateFrame("Frame", "WhatevrOCDFavoriteContactsEditor", UIParent, "ButtonFrameTemplate")
  window:SetSize(430, 250)
  window:SetFrameStrata("FULLSCREEN_DIALOG")
  window:SetClampedToScreen(true)
  HideButtonFramePortrait(window)
  window:Hide()
  tinsert(UISpecialFrames, window:GetName())
  window.Recipient = CreateLabeledEditBox(window, "Contact name:", 250, 128)
  window.Recipient:SetPoint("TOPLEFT", 135, -64)
  window.Note = CreateLabeledEditBox(window, "Contact note:", 250, 255)
  window.Note:SetPoint("TOP", window.Recipient, "BOTTOM", 0, -28)
  window.Hint = window:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  window.Hint:SetPoint("TOPLEFT", window.Recipient, "BOTTOMLEFT", 0, -3)
  window.Hint:SetText("Include -Realm for characters on another realm.")
  window.IconButton = CreateIconPreview(window, 44)
  window.IconButton:SetPoint("TOPLEFT", 135, -153)
  window.IconLabel = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  window.IconLabel:SetText("Icon:")
  window.IconLabel:SetWidth(90)
  window.IconLabel:SetJustifyH("RIGHT")
  window.IconLabel:SetPoint("RIGHT", window.IconButton, "LEFT", -10, 0)
  window.IconHint = window:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  window.IconHint:SetPoint("LEFT", window.IconButton, "RIGHT", 8, 0)
  window.IconHint:SetText("Choose a class or specialization icon")
  window.CancelButton = CreateFrame("Button", nil, window, "SharedButtonTemplate")
  window.CancelButton:SetSize(90, 22)
  window.CancelButton:SetPoint("BOTTOMRIGHT", -8, 8)
  window.CancelButton:SetText(CANCEL)
  window.CancelButton:SetScript("OnClick", function() window:Hide() end)
  window.SaveButton = CreateFrame("Button", nil, window, "SharedButtonTemplate")
  window.SaveButton:SetSize(90, 22)
  window.SaveButton:SetPoint("RIGHT", window.CancelButton, "LEFT", -4, 0)
  window.SaveButton:SetText(SAVE)
  window.IconPicker = CreateIconPicker(window)
  window.IconButton:SetScript("OnClick", function()
    local picker = window.IconPicker
    if picker.IconSearch:GetText() ~= "" then picker.IconSearch:SetText("") else RefreshIconButtons(picker) end
    picker:ClearAllPoints()
    picker:SetPoint("CENTER", UIParent, "CENTER")
    window.pickerOpen = true
    window:Hide()
    picker:Show()
    picker.IconSearch:SetFocus()
  end)
  window.SaveButton:SetScript("OnClick", function()
    local id = Store:SaveContact(window.contactID, window.Recipient:GetText(), window.selectedIcon, window.Note:GetText())
    if not id then
      window.Hint:SetText("Enter a contact name before saving.")
      window.Hint:SetTextColor(1, 0.2, 0.2)
      return
    end
    window:Hide()
    UI:RefreshAll()
  end)
  window:SetScript("OnHide", function()
    if window.pickerOpen then return end
    window.IconPicker:Hide()
    if window.returnToManager and manager then
      window.returnToManager = nil
      manager:Show()
    end
  end)
  return window
end

function UI:ShowContactEditor(id)
  editor = editor or ConstructWindow("WhatevrOCDFavoriteContactsEditor", CreateEditor)
  if not editor then return false end
  local contact = id and Store:GetContactByID(id) or nil
  editor.contactID = id
  editor.returnToManager = manager and manager:IsShown()
  if editor.returnToManager then manager:Hide() end
  local isCharacter = contact and contact.kind == "character"
  editor:SetTitle(isCharacter and "Edit Account Character" or (contact and "Edit Manual Contact" or "Add Manual Contact"))
  editor.Recipient:SetText(contact and contact.recipient or "")
  editor.Recipient:SetEnabled(not isCharacter)
  editor.Note:SetText(contact and contact.note or "")
  editor.selectedIcon = contact and contact.icon or DEFAULT_ICON
  editor.Hint:SetText(isCharacter
    and "Name-Realm is recorded automatically. Your icon choice will be preserved."
    or "Include -Realm for characters on another realm.")
  editor.Hint:SetTextColor(0.5, 0.5, 0.5)
  Icons:Apply(editor.IconButton.Icon, editor.selectedIcon)
  editor:ClearAllPoints()
  editor:SetPoint("CENTER", UIParent, "CENTER")
  editor:Show()
  if isCharacter then editor.Note:SetFocus()
  else editor.Recipient:SetFocus(); editor.Recipient:HighlightText() end
  return true
end

local function ShowCapacityError(context)
  local label = LAYOUTS[context] and LAYOUTS[context].label or "Contact"
  if UIErrorsFrame then UIErrorsFrame:AddMessage(label .. " contact slots are full.", 1, 0.2, 0.2) end
end

local function SetAssignment(id, context, assigned)
  local ok, reason = Store:SetAssigned(context, id, assigned)
  if not ok and reason == "full" then ShowCapacityError(context) end
  UI:RefreshAll()
end

local function CreateManagerRow(parent)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(40)
  row.Icon = row:CreateTexture(nil, "ARTWORK")
  row.Icon:SetSize(32, 32)
  row.Icon:SetPoint("LEFT", 4, 0)
  row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  row.Name:SetPoint("LEFT", row.Icon, "RIGHT", 8, 7)
  row.Name:SetWidth(225)
  row.Name:SetJustifyH("LEFT")
  row.Type = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  row.Type:SetPoint("TOPLEFT", row.Name, "BOTTOMLEFT", 0, -2)
  row.Type:SetWidth(225)
  row.Type:SetJustifyH("LEFT")
  row.Mail = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
  row.Mail:SetSize(24, 24)
  row.Mail:SetPoint("LEFT", 280, 0)
  row.MailUp = CreateFrame("Button", nil, row, "SharedButtonTemplate")
  row.MailUp:SetSize(22, 22)
  row.MailUp:SetPoint("LEFT", row.Mail, "RIGHT", 1, 0)
  row.MailUp:SetText("^")
  row.MailDown = CreateFrame("Button", nil, row, "SharedButtonTemplate")
  row.MailDown:SetSize(22, 22)
  row.MailDown:SetPoint("LEFT", row.MailUp, "RIGHT", 1, 0)
  row.MailDown:SetText("v")
  row.MailOrder = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  row.MailOrder:SetPoint("LEFT", row.MailDown, "RIGHT", 4, 0)
  row.MailOrder:SetWidth(34)
  row.MailOrder:SetJustifyH("LEFT")
  row.Craft = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
  row.Craft:SetSize(24, 24)
  row.Craft:SetPoint("LEFT", 395, 0)
  row.CraftUp = CreateFrame("Button", nil, row, "SharedButtonTemplate")
  row.CraftUp:SetSize(22, 22)
  row.CraftUp:SetPoint("LEFT", row.Craft, "RIGHT", 1, 0)
  row.CraftUp:SetText("^")
  row.CraftDown = CreateFrame("Button", nil, row, "SharedButtonTemplate")
  row.CraftDown:SetSize(22, 22)
  row.CraftDown:SetPoint("LEFT", row.CraftUp, "RIGHT", 1, 0)
  row.CraftDown:SetText("v")
  row.CraftOrder = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  row.CraftOrder:SetPoint("LEFT", row.CraftDown, "RIGHT", 4, 0)
  row.CraftOrder:SetWidth(34)
  row.CraftOrder:SetJustifyH("LEFT")
  row.Edit = CreateFrame("Button", nil, row, "SharedButtonTemplate")
  row.Edit:SetSize(48, 22)
  row.Edit:SetPoint("LEFT", 505, 0)
  row.Edit:SetText("Edit")
  row.Delete = CreateFrame("Button", nil, row, "SharedButtonTemplate")
  row.Delete:SetSize(58, 22)
  row.Delete:SetPoint("LEFT", row.Edit, "RIGHT", 4, 0)
  return row
end

local function RefreshManagerRow(row, entry)
  local id, contact = entry.id, entry.contact
  Icons:Apply(row.Icon, contact.icon)
  row.Name:SetText(contact.recipient)
  row.Type:SetText(contact.kind == "character" and "Account character" or (contact.note ~= "" and contact.note or "Manual contact"))
  local mailAssigned, craftAssigned = Store:IsAssigned("mail", id), Store:IsAssigned("craftOrder", id)
  row.Mail:SetChecked(mailAssigned)
  row.Craft:SetChecked(craftAssigned)
  row.MailOrder:SetText(mailAssigned and ("#" .. tostring(Store:GetOrder("mail", id))) or "")
  row.CraftOrder:SetText(craftAssigned and ("#" .. tostring(Store:GetOrder("craftOrder", id))) or "")
  row.Mail:SetScript("OnClick", function(self) SetAssignment(id, "mail", self:GetChecked()) end)
  row.Craft:SetScript("OnClick", function(self) SetAssignment(id, "craftOrder", self:GetChecked()) end)
  row.MailUp:SetEnabled(mailAssigned)
  row.MailDown:SetEnabled(mailAssigned)
  row.CraftUp:SetEnabled(craftAssigned)
  row.CraftDown:SetEnabled(craftAssigned)
  row.MailUp:SetScript("OnClick", function() Store:MoveContact("mail", id, -1); UI:RefreshAll() end)
  row.MailDown:SetScript("OnClick", function() Store:MoveContact("mail", id, 1); UI:RefreshAll() end)
  row.CraftUp:SetScript("OnClick", function() Store:MoveContact("craftOrder", id, -1); UI:RefreshAll() end)
  row.CraftDown:SetScript("OnClick", function() Store:MoveContact("craftOrder", id, 1); UI:RefreshAll() end)
  row.Edit:Show()
  row.Edit:SetScript("OnClick", function() UI:ShowContactEditor(id) end)
  row.Delete:SetText(contact.kind == "character" and "Forget" or "Delete")
  row.Delete:SetScript("OnClick", function()
    local popup = StaticPopup_Show(DELETE_DIALOG, contact.recipient, nil, id)
    if popup then
      popup:SetFrameStrata("FULLSCREEN_DIALOG")
      popup:SetFrameLevel((manager and manager:GetFrameLevel() or 0) + 20)
    end
  end)
  row:Show()
end

local function CreateManager()
  local window = CreateFrame("Frame", "WhatevrOCDFavoriteContactsManager", UIParent, "ButtonFrameTemplate")
  window:SetSize(680, 520)
  window:SetFrameStrata("FULLSCREEN_DIALOG")
  window:SetFrameLevel(100)
  window:SetClampedToScreen(true)
  window:SetTitle("Favorite Contacts")
  HideButtonFramePortrait(window)
  window:Hide()
  tinsert(UISpecialFrames, window:GetName())
  window.Info = window:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  window.Info:SetPoint("TOPLEFT", 28, -58)
  window.Info:SetPoint("RIGHT", -28, 0)
  window.Info:SetJustifyH("LEFT")
  window.Info:SetText("Characters are learned automatically when you log into them. Choose where each contact appears and use the arrows to set its order.")
  local headers = {
    { "Contact", 32 }, { "Mail", 302 }, { "Crafting", 405 }, { "Manage", 525 },
  }
  for _, header in ipairs(headers) do
    local text = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    text:SetPoint("TOPLEFT", header[2], -93)
    text:SetText(header[1])
  end
  window.Scroll = CreateFrame("ScrollFrame", nil, window)
  window.Scroll:SetPoint("TOPLEFT", 24, -112)
  window.Scroll:SetPoint("BOTTOMRIGHT", -48, 52)
  window.Content = CreateFrame("Frame", nil, window.Scroll)
  window.Content:SetWidth(610)
  window.Content:SetHeight(1)
  window.Scroll:SetScrollChild(window.Content)
  window.ScrollBar = CreateFrame("EventFrame", nil, window.Scroll, "MinimalScrollBar")
  window.ScrollBar:SetPoint("TOPLEFT", window.Scroll, "TOPRIGHT", 5, 0)
  window.ScrollBar:SetPoint("BOTTOMLEFT", window.Scroll, "BOTTOMRIGHT", 5, 0)
  ScrollUtil.InitScrollFrameWithScrollBar(window.Scroll, window.ScrollBar)
  window.Rows = {}
  window.Add = CreateFrame("Button", nil, window, "SharedButtonTemplate")
  window.Add:SetSize(150, 24)
  window.Add:SetPoint("BOTTOMLEFT", 24, 15)
  window.Add:SetText("Add Manual Contact")
  window.Add:SetScript("OnClick", function() UI:ShowContactEditor() end)
  window.Close = CreateFrame("Button", nil, window, "SharedButtonTemplate")
  window.Close:SetSize(90, 24)
  window.Close:SetPoint("BOTTOMRIGHT", -24, 15)
  window.Close:SetText(CLOSE)
  window.Close:SetScript("OnClick", function() window:Hide() end)
  window:SetScript("OnShow", function() UI:RefreshManager() end)
  return window
end

function UI:RefreshManager()
  if not manager then return end
  local contacts = Store:GetContacts()
  for index, entry in ipairs(contacts) do
    local row = manager.Rows[index]
    if not row then
      row = CreateManagerRow(manager.Content)
      manager.Rows[index] = row
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -((index - 1) * 40))
    row:SetPoint("RIGHT", manager.Content, "RIGHT", 0, 0)
    RefreshManagerRow(row, entry)
  end
  for index = #contacts + 1, #manager.Rows do manager.Rows[index]:Hide() end
  manager.Content:SetHeight(math.max(1, #contacts * 40))
  manager.Empty:SetShown(#contacts == 0)
end

function UI:OpenManager()
  manager = manager or ConstructWindow("WhatevrOCDFavoriteContactsManager", CreateManager)
  if not manager then return false end
  if not manager.Empty then
    manager.Empty = manager.Content:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    manager.Empty:SetPoint("TOPLEFT", 8, -12)
    manager.Empty:SetText("No contacts recorded yet. Log into an alt or add a manual contact.")
  end
  manager:ClearAllPoints()
  manager:SetPoint("CENTER", UIParent, "CENTER")
  manager:Show()
  manager:Raise()
  self:RefreshManager()
  return true
end

local function CreateContactButton(container, slot)
  local button = CreateVisualButton(container, BUTTON_SIZE)
  local layout = LAYOUTS[container.context]
  local column, row = (slot - 1) % layout.columns, math.floor((slot - 1) / layout.columns)
  button:SetPoint("TOPLEFT", column * (BUTTON_SIZE + BUTTON_SPACING), -row * (BUTTON_SIZE + BUTTON_SPACING))
  button:RegisterForClicks("AnyUp")
  button:RegisterForDrag("LeftButton")
  button.container, button.slot = container, slot
  button.SetDisabled = function(self, disabled)
    self.disabled = disabled == true
    self:SetEnabled(not self.disabled)
    self:SetButtonState("NORMAL", false)
    self:UnlockHighlight()
    self.Pushed:Hide()
    self.Highlight:Hide()
    self.Icon:SetVertexColor(1, 1, 1, self.disabled and 0.5 or 1)
  end
  button:SetScript("OnClick", function(_, mouseButton)
    local contact = Store:GetContact(container.context, slot)
    if mouseButton == "LeftButton" and contact and container.onSelect then container.onSelect(contact) end
  end)
  button:SetScript("OnEnter", ShowContactTooltip)
  button:SetScript("OnLeave", HideContactTooltip)
  button:SetScript("OnDragStart", BeginDrag)
  button:SetScript("OnDragStop", FinishDrag)
  button:SetScript("OnReceiveDrag", function()
    if dragState then return end
    local contact = Store:GetContact(container.context, slot)
    if contact and container.onDropItem and CursorHasItem() then container.onSelect(contact); container.onDropItem() end
  end)
  AddButtonToMasque(button, container.masqueGroup)
  return button
end

function UI:CreateContainer(context, parent, frameLevel, onSelect, onDropItem)
  if containers[context] then return containers[context] end
  local layout = LAYOUTS[context]
  if not layout or not parent then return nil end
  local container = CreateFrame("Frame", nil, parent)
  container:SetFrameStrata(parent:GetFrameStrata())
  container:SetFrameLevel(math.max(frameLevel or 0, parent:GetFrameLevel()) + 10)
  container:SetSize(layout.columns * (BUTTON_SIZE + BUTTON_SPACING), layout.rows * (BUTTON_SIZE + BUTTON_SPACING))
  container.context, container.onSelect, container.onDropItem = context, onSelect, onDropItem
  container.buttons, container.masqueGroup = {}, GetMasqueGroup(context, layout.label)
  for slot = 1, Store:GetSlotLimit(context) do container.buttons[slot] = CreateContactButton(container, slot) end
  containers[context] = container
  RefreshContainer(container)
  if container.masqueGroup then SafeMethod(container.masqueGroup, "ReSkin", true) end
  return container
end

function UI:HideEditor(context)
  if context then return end
  if editor then editor.pickerOpen = nil; editor:Hide(); editor.IconPicker:Hide() end
end

function UI:Initialize()
  local succeeded, library = pcall(function() return _G.LibStub and _G.LibStub("Masque", true) or nil end)
  masque = succeeded and library or nil
  StaticPopupDialogs[DELETE_DIALOG] = {
    text = "Remove %s from Favorite Contacts?",
    button1 = YES, button2 = NO,
    OnAccept = function(_, id) Store:DeleteContact(id); UI:RefreshAll() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  }
end

function UI:Shutdown()
  CancelDrag()
  if type(StaticPopup_Hide) == "function" then StaticPopup_Hide(DELETE_DIALOG) end
  GameTooltip:Hide()
  self:HideEditor()
  if manager then manager:Hide() end
  for _, container in pairs(containers) do container:Hide() end
end
-- END FEATURE: WhatevrFavoriteContacts_ui.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrFavoriteContacts_integrations.lua
local _, core = ...

local FavoriteContacts = core.FavoriteContacts
local UI = FavoriteContacts.UI

local Integrations = {}
FavoriteContacts.Integrations = Integrations

local PANEL_SPACING = 3
local IsUsableObject = assert(core.IsUsableObject, "WhatevrOCD safe object helpers must load first")
local SafeMethod = assert(core.SafeMethod, "WhatevrOCD safe object helpers must load first")

local function RunIntegration(id, callback)
  return core:RunProtected("favoriteContacts.integration." .. id, "Favorite Contacts integration '" .. id .. "'", callback)
end

local function InstallScriptHook(flags, id, target, event, callback)
  if flags[id] then return true end
  local succeeded = SafeMethod(target, "HookScript", event, callback)
  if succeeded then flags[id] = true end
  return succeeded
end

local function IsAddOnLoaded(name)
  if not C_AddOns or type(C_AddOns.IsAddOnLoaded)~="function" then return false end
  local succeeded,loaded=pcall(C_AddOns.IsAddOnLoaded,name)
  return succeeded and loaded==true
end

local function CapturePoints(frame)
  if not IsUsableObject(frame) then return nil end
  local succeeded, count = SafeMethod(frame, "GetNumPoints")
  if not succeeded or type(count) ~= "number" then return nil end
  local points = {}
  for index = 1, count do
    local values = { SafeMethod(frame, "GetPoint", index) }
    if not table.remove(values, 1) then return nil end
    points[index] = values
  end
  return points
end

local function RestorePoints(frame, points)
  if not frame or not points then return end
  if not SafeMethod(frame, "ClearAllPoints") then return false end
  for _, point in ipairs(points) do
    if not SafeMethod(frame, "SetPoint", unpack(point)) then return false end
  end
  return true
end

local function ApplyPanelLayout(adapter)
  if adapter.layoutApplied then return true end
  if not adapter.host or not adapter.container then return false end
  if InCombatLockdown and InCombatLockdown() then return false end
  local host = adapter.host
  local gotAttribute, originalExtraWidth = SafeMethod(host, "GetAttribute", "UIPanelLayout-extraWidth")
  local gotWidth, containerWidth = SafeMethod(adapter.container, "GetWidth")
  if not gotAttribute or not gotWidth or type(containerWidth) ~= "number" then return false end
  local originalWidth = tonumber(originalExtraWidth) or 0
  local applied = SafeMethod(host, "SetAttribute", "UIPanelLayout-extraWidth", originalWidth + containerWidth + PANEL_SPACING)
    and SafeMethod(adapter.container, "ClearAllPoints")
    and SafeMethod(adapter.container, "SetPoint", "TOPLEFT", host, "TOPRIGHT", PANEL_SPACING, 0)
    and SafeMethod(adapter.container, "Show")
  if applied and type(UpdateUIPanelPositions) == "function" then applied = pcall(UpdateUIPanelPositions, host) end
  if not applied then
    SafeMethod(host, "SetAttribute", "UIPanelLayout-extraWidth", originalExtraWidth)
    SafeMethod(adapter.container, "Hide")
    return false
  end
  adapter.originalExtraWidth = originalExtraWidth
  adapter.layoutApplied = true
  return true
end

local function RestorePanelLayout(adapter)
  if not adapter.layoutApplied or not adapter.host then return end
  local restored = SafeMethod(adapter.host, "SetAttribute", "UIPanelLayout-extraWidth", adapter.originalExtraWidth)
  if not restored then return false end
  adapter.originalExtraWidth = nil
  adapter.layoutApplied = false
  if adapter.container then SafeMethod(adapter.container, "Hide") end
  if type(UpdateUIPanelPositions) == "function" then pcall(UpdateUIPanelPositions, adapter.host) end
  return true
end

local mail = { enabled = false, attached = false, hooks = {} }
local SafeShowMail, SafeHideMail

local function CreateMailManageButton()
  if mail.manageButton then return true end
  if not IsUsableObject(InboxFrame) then return false end
  local succeeded, button = pcall(CreateFrame, "Button", nil, InboxFrame, "SharedButtonTemplate")
  if not succeeded or not IsUsableObject(button) then return false end
  local gotLevel, level = SafeMethod(InboxFrame, "GetFrameLevel")
  local configured = SafeMethod(button, "SetSize", 180, 24)
    and SafeMethod(button, "SetPoint", "TOP", InboxFrame, "TOP", 0, -28)
    and SafeMethod(button, "SetText", "Manage Contacts")
    and SafeMethod(button, "SetScript", "OnClick", function()
      RunIntegration("mailManageContacts", function() UI:OpenManager() end)
    end)
  if gotLevel and type(level) == "number" then SafeMethod(button, "SetFrameLevel", level + 10) end
  if not configured then SafeMethod(button, "Hide"); return false end
  mail.manageButton = button
  return true
end

local function SelectMailRecipient(contact)
  if type(MailFrameTab_OnClick) == "function" then MailFrameTab_OnClick(nil, 2) end
  if SendMailNameEditBox then SendMailNameEditBox:SetText(contact.recipient) end
  if SendMailSubjectEditBox then SendMailSubjectEditBox:SetFocus() end
end

local function DropMailItem()
  if CursorHasItem() and type(SendMailAttachmentButton_OnDropAny) == "function" then
    SendMailAttachmentButton_OnDropAny()
  end
end

local function ShowMail()
  if not mail.enabled or not mail.attached then return end
  if not ApplyPanelLayout(mail) then return end
  if mail.manageButton then SafeMethod(mail.manageButton, "Show") end
  if OpenMailFrame and InboxFrame then
    if not mail.openMailPoints then mail.openMailPoints = CapturePoints(OpenMailFrame) end
    local gotWidth, width = SafeMethod(mail.container, "GetWidth")
    if mail.openMailPoints and gotWidth and type(width) == "number" and SafeMethod(OpenMailFrame, "ClearAllPoints") then
      SafeMethod(OpenMailFrame, "SetPoint", "TOPLEFT", InboxFrame, "TOPRIGHT", width + PANEL_SPACING, 0)
    end
  end
end

local function HideMail()
  UI:HideEditor("mail")
  if OpenMailFrame and mail.openMailPoints and RestorePoints(OpenMailFrame, mail.openMailPoints) then mail.openMailPoints = nil end
  RestorePanelLayout(mail)
end

SafeShowMail = function() RunIntegration("mailShow", ShowMail) end
SafeHideMail = function() RunIntegration("mailHide", HideMail) end

local function SafeSelectMailRecipient(contact)
  RunIntegration("mailRecipient", function() SelectMailRecipient(contact) end)
end

local function SafeDropMailItem()
  RunIntegration("mailDrop", DropMailItem)
end

local function AttachMail()
  if mail.attached or not mail.enabled or not MailFrame or not InboxFrame or not SendMailFrame then return false end
  mail.host = MailFrame
  if not mail.container then
    local gotInboxLevel, inboxLevel = SafeMethod(InboxFrame, "GetFrameLevel")
    local gotSendLevel, sendLevel = SafeMethod(SendMailFrame, "GetFrameLevel")
    if not gotInboxLevel or not gotSendLevel then return false end
    local succeeded, container = pcall(UI.CreateContainer, UI,
      "mail", MailFrame, math.max(inboxLevel, sendLevel), SafeSelectMailRecipient, SafeDropMailItem)
    if not succeeded then return false end
    mail.container = container
  end
  if not mail.container then return false end
  if not CreateMailManageButton() then return false end
  SafeMethod(mail.container, "Hide")
  InstallScriptHook(mail.hooks, "show", MailFrame, "OnShow", SafeShowMail)
  InstallScriptHook(mail.hooks, "hide", MailFrame, "OnHide", SafeHideMail)
  mail.attached = mail.hooks.show and mail.hooks.hide
  local gotShown, shown = SafeMethod(MailFrame, "IsShown")
  if mail.attached and gotShown and shown then SafeShowMail() end
  return mail.attached
end

local craft = {
  enabled = false,
  attached = false,
  hooks = {},
  callbackFlags = {},
  callbackEvents = {
    "ProfessionsCustomerOrders.RecipeSelected",
    "ProfessionsCustomerOrders.RecraftCategorySelected",
  },
}
local SafeShowCraft, SafeHideCraft

local function GetCraftForm()
  return ProfessionsCustomerOrdersFrame and ProfessionsCustomerOrdersFrame.Form
end

local function SelectCraftRecipient(contact)
  local form = GetCraftForm()
  if not form or not form.order or type(form.SetOrderRecipient) ~= "function" then return end
  form:SetOrderRecipient(Enum.CraftingOrderType.Personal)
  if form.OrderRecipientDropdown and type(form.OrderRecipientDropdown.Update) == "function" then
    form.OrderRecipientDropdown:Update()
  end
  if form.OrderRecipientTarget then
    form.OrderRecipientTarget:SetText(contact.recipient)
    form.OrderRecipientTarget:SetFocus()
    form.OrderRecipientTarget:SetCursorPosition(form.OrderRecipientTarget:GetNumLetters())
  end
end

local function ShowCraft()
  if not craft.enabled or not craft.attached then return end
  local form = GetCraftForm()
  if not form or not form:IsShown() or not form.order then return end
  ApplyPanelLayout(craft)
end

local function HideCraft()
  UI:HideEditor("craftOrder")
  RestorePanelLayout(craft)
end

SafeShowCraft = function() RunIntegration("craftShow", ShowCraft) end
SafeHideCraft = function() RunIntegration("craftHide", HideCraft) end

local function SafeSelectCraftRecipient(contact)
  RunIntegration("craftRecipient", function() SelectCraftRecipient(contact) end)
end

local function RegisterCraftCallbacks()
  if craft.callbacksRegistered or not EventRegistry then return end
  for _, event in ipairs(craft.callbackEvents) do
    if not craft.callbackFlags[event] then
      local succeeded = pcall(EventRegistry.RegisterCallback, EventRegistry, event, SafeShowCraft, craft)
      if succeeded then craft.callbackFlags[event] = true end
    end
  end
  craft.callbacksRegistered = true
  for _, event in ipairs(craft.callbackEvents) do
    if not craft.callbackFlags[event] then craft.callbacksRegistered = false; break end
  end
  return craft.callbacksRegistered
end

local function UnregisterCraftCallbacks()
  if not EventRegistry then return end
  for _, event in ipairs(craft.callbackEvents) do
    if craft.callbackFlags[event] then
      local succeeded = pcall(EventRegistry.UnregisterCallback, EventRegistry, event, craft)
      if succeeded then craft.callbackFlags[event] = nil end
    end
  end
  craft.callbacksRegistered = false
end

local function AttachCraft()
  local form = GetCraftForm()
  if craft.attached or not craft.enabled or not ProfessionsCustomerOrdersFrame or not form then return false end
  craft.host = ProfessionsCustomerOrdersFrame
  if not craft.container then
    local gotLevel, level = SafeMethod(craft.host, "GetFrameLevel")
    if not gotLevel then return false end
    local succeeded, container = pcall(UI.CreateContainer, UI, "craftOrder", craft.host, level, SafeSelectCraftRecipient)
    if not succeeded then return false end
    craft.container = container
  end
  if not craft.container then return false end
  SafeMethod(craft.container, "Hide")
  InstallScriptHook(craft.hooks, "hostHide", craft.host, "OnHide", SafeHideCraft)
  InstallScriptHook(craft.hooks, "formShow", form, "OnShow", SafeShowCraft)
  InstallScriptHook(craft.hooks, "formHide", form, "OnHide", SafeHideCraft)
  craft.attached = craft.hooks.hostHide and craft.hooks.formShow and craft.hooks.formHide
  if not craft.attached then return false end
  RegisterCraftCallbacks()
  local gotHostShown, hostShown = SafeMethod(craft.host, "IsShown")
  local gotFormShown, formShown = SafeMethod(form, "IsShown")
  if gotHostShown and hostShown and gotFormShown and formShown then SafeShowCraft() end
  return true
end

local loader

local function TryAttachLoadedInterfaces()
  if mail.attached then
    local gotShown, shown = SafeMethod(mail.host, "IsShown")
    if gotShown and shown then SafeShowMail() end
  elseif IsAddOnLoaded("Blizzard_MailUI") then
    AttachMail()
  end

  if craft.attached then
    RegisterCraftCallbacks()
    local gotShown, shown = SafeMethod(craft.host, "IsShown")
    if gotShown and shown then SafeShowCraft() end
  elseif IsAddOnLoaded("Blizzard_ProfessionsCustomerOrders") then
    AttachCraft()
  end
end

local function CreateLoader()
  if loader then return end
  loader = CreateFrame("Frame")
  loader:SetScript("OnEvent", function(_, event, addon)
    RunIntegration("loader." .. tostring(event),function()
      if event == "MAIL_SHOW" or addon == "Blizzard_MailUI" then AttachMail() end
      if addon == "Blizzard_ProfessionsCustomerOrders" then AttachCraft() end
      loader:UnregisterAllEvents()
      if mail.enabled and not mail.attached then loader:RegisterEvent("MAIL_SHOW") end
      if (mail.enabled and not mail.attached) or (craft.enabled and not craft.attached) then loader:RegisterEvent("ADDON_LOADED") end
    end)
  end)
end

local function RefreshLoaderEvents()
  if not loader then return end
  loader:UnregisterAllEvents()
  if mail.enabled and not mail.attached then loader:RegisterEvent("MAIL_SHOW") end
  if (mail.enabled and not mail.attached) or (craft.enabled and not craft.attached) then
    loader:RegisterEvent("ADDON_LOADED")
  end
end

function Integrations:Initialize()
  mail.enabled, craft.enabled = true, true
  CreateLoader()
  TryAttachLoadedInterfaces()
  RefreshLoaderEvents()
end

function Integrations:Shutdown()
  mail.enabled, craft.enabled = false, false
  SafeHideMail()
  SafeHideCraft()
  if mail.manageButton then SafeMethod(mail.manageButton, "Hide") end
  UnregisterCraftCallbacks()
  if loader then loader:UnregisterAllEvents() end
end
-- END FEATURE: WhatevrFavoriteContacts_integrations.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrFavoriteContacts.lua
local _, core = ...

local FavoriteContacts = core.FavoriteContacts
local stages = { store=false, ui=false, integrations=false }
local enabled = false
local loginFrame
local rosterFrame
local slashRegistered = false

local function Initialize()
  if not stages.store then
    if not core:RunProtected("favoriteContacts.initialize.store", "Favorite Contacts store initialization", function()
      FavoriteContacts.Store:Initialize()
      stages.store = true
    end) then return false end
  end
  core:RunProtected("favoriteContacts.recordPlayer", "Favorite Contacts player recording", function()
    FavoriteContacts.Store:RecordPlayer()
  end)
  if not stages.ui then
    if not core:RunProtected("favoriteContacts.initialize.ui", "Favorite Contacts UI initialization", function()
      FavoriteContacts.UI:Initialize()
      stages.ui = true
    end) then return false end
  end
  if not stages.integrations then
    if not core:RunProtected("favoriteContacts.initialize.integrations", "Favorite Contacts integration initialization", function()
      FavoriteContacts.Integrations:Initialize()
      stages.integrations = true
    end) then return false end
  end
  return true
end

local function OpenContacts()
  if not enabled then return end
  if not Initialize() then return end
  FavoriteContacts.UI:OpenManager()
end

local function CreateRosterListener()
  if rosterFrame then return end
  rosterFrame = CreateFrame("Frame")
  rosterFrame:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_SPECIALIZATION_CHANGED" and unit ~= "player" then return end
    core:RunProtected("favoriteContacts.roster." .. tostring(event), "Favorite Contacts roster refresh", function()
      if not stages.store then return end
      FavoriteContacts.Store:RecordPlayer()
      if stages.ui then FavoriteContacts.UI:RefreshAll() end
    end)
  end)
end

local module = {
  id = "favoritecontacts",
  name = "Favorite Contacts",
  description = "Adds account-wide favorite recipient buttons to Mail and Crafting Orders.",
  defaultEnabled = true,
}

function module:OnEnable()
  if enabled then return end
  enabled = true
  if not slashRegistered and core.RegisterSlashSubcommand then
    slashRegistered = core:RegisterSlashSubcommand("contacts", OpenContacts) == true
  end
  CreateRosterListener()
  rosterFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
  rosterFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
  if IsLoggedIn() then
    Initialize()
    return
  end
  loginFrame = loginFrame or CreateFrame("Frame")
  loginFrame:RegisterEvent("PLAYER_LOGIN")
  loginFrame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    core:RunProtected("favoriteContacts.login", "Favorite Contacts login initialization", function()
      if enabled then Initialize() end
    end)
  end)
end

function module:OnDisable()
  if not enabled then return end
  enabled = false
  if rosterFrame then rosterFrame:UnregisterAllEvents() end
  if loginFrame then loginFrame:UnregisterEvent("PLAYER_LOGIN") end
  if slashRegistered and core.UnregisterSlashSubcommand then
    slashRegistered = not core:UnregisterSlashSubcommand("contacts", OpenContacts)
  end
  FavoriteContacts.Integrations:Shutdown()
  stages.integrations = false
  if stages.ui then FavoriteContacts.UI:Shutdown() end
end

core:RegisterModule(module.id, module)
-- END FEATURE: WhatevrFavoriteContacts.lua
  end
  InitializeFeature(...)
end
