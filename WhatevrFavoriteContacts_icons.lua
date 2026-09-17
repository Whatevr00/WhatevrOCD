local _, core = ...

local FavoriteContacts = core.FavoriteContacts or {}
core.FavoriteContacts = FavoriteContacts

local Icons = {}
FavoriteContacts.Icons = Icons
local TryCall = assert(core.SafeCall, "WhatevrOCD safe call helper must load first")
local TryField = assert(core.SafeField, "WhatevrOCD safe field helper must load first")

local function SafeCall(callback, ...)
  local succeeded, first, second, third, fourth = TryCall(callback, ...)
  if not succeeded then return nil end
  return first, second, third, fourth
end

local function SafeField(value, key)
  local succeeded, field = TryField(value, key)
  return succeeded and field or nil
end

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
