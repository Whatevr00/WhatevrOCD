local _, core = ...

local FavoriteContacts = core.FavoriteContacts or {}
core.FavoriteContacts = FavoriteContacts

local Icons = {}
FavoriteContacts.Icons = Icons

local entries, entriesByValue, categories = {}, {}, {}
local categorySeen = {}

local function FriendlyLabel(value)
  local label = tostring(value)
  label = label:gsub("^raceicon128%-", "")
  label = label:gsub("^ui_profession_", "")
  label = label:gsub("^Class[Ii]con_?", "")
  label = label:gsub("^INV_", "")
  label = label:gsub("^Ability_", "")
  label = label:gsub("^Spell_", "")
  label = label:gsub("[_%-]+", " ")
  label = label:gsub("(%l)(%u)", "%1 %2")
  return label:gsub("(%a)([%w']*)", function(first, rest) return first:upper() .. rest:lower() end)
end

local function Add(category, value, kind, label)
  local entry = {
    category = category,
    value = value,
    kind = kind or "texture",
    label = label or FriendlyLabel(value),
  }
  entries[#entries + 1] = entry
  entriesByValue[value:lower()] = entry
  if not categorySeen[category] then
    categorySeen[category] = true
    categories[#categories + 1] = category
  end
end

local function AddMany(category, values, kind)
  for _, value in ipairs(values) do Add(category, value, kind) end
end

AddMany("General", {
  "INV_Misc_GroupLooking", "ACHIEVEMENT_GUILDPERK_MOBILEBANKING", "Garrison_Building_TradingPost",
})

AddMany("Class", {
  "ClassIcon_DeathKnight", "ClassIcon_DemonHunter", "ClassIcon_Druid", "classicon_evoker", "ClassIcon_Hunter",
  "ClassIcon_Mage", "ClassIcon_Monk", "ClassIcon_Paladin", "ClassIcon_Priest", "ClassIcon_Rogue", "ClassIcon_Shaman",
  "ClassIcon_Warlock", "ClassIcon_Warrior",
})

AddMany("Specialization", {
  "Spell_Deathknight_BloodPresence", "Spell_Deathknight_FrostPresence", "Spell_Deathknight_UnholyPresence",
  "Ability_DemonHunter_SpecDPS", "Ability_DemonHunter_SpecTank", "Classicon_demonhunter_void",
  "Spell_Nature_StarFall", "Ability_druid_catform", "Ability_racial_bearform", "Spell_nature_healingtouch",
  "Classicon_evoker_devastation", "Classicon_evoker_preservation", "Classicon_evoker_augmentation",
  "Ability_hunter_bestialdiscipline", "Ability_hunter_focusedaim", "Ability_hunter_camouflage",
  "Spell_holy_magicalsentry", "Spell_fire_firebolt02", "Spell_frost_frostbolt02",
  "Spell_monk_brewmaster_spec", "Spell_monk_mistweaver_spec", "Spell_monk_windwalker_spec",
  "Spell_holy_holybolt", "Ability_paladin_shieldofthetemplar", "Spell_holy_auraoflight",
  "Spell_holy_powerwordshield", "Spell_holy_guardianspirit", "Spell_shadow_shadowwordpain",
  "Ability_rogue_deadlybrew", "Inv_sword_30", "Ability_stealth",
  "Spell_nature_lightning", "Spell_shaman_improvedstormstrike", "Spell_nature_magicimmunity",
  "Spell_shadow_deathcoil", "Spell_shadow_metamorphosis", "Spell_shadow_rainoffire",
  "Ability_warrior_savageblow", "Ability_warrior_innerrage", "Ability_warrior_defensivestance",
})

AddMany("Race", {
  "raceicon128-human-female", "raceicon128-human-male", "raceicon128-gnome-female", "raceicon128-gnome-male",
  "raceicon128-dwarf-female", "raceicon128-dwarf-male", "raceicon128-nightelf-female", "raceicon128-nightelf-male",
  "raceicon128-draenei-female", "raceicon128-draenei-male", "raceicon128-worgen-female", "raceicon128-worgen-male",
  "raceicon128-voidelf-female", "raceicon128-voidelf-male", "raceicon128-lightforged-female", "raceicon128-lightforged-male",
  "raceicon128-darkirondwarf-female", "raceicon128-darkirondwarf-male", "raceicon128-kultiran-female", "raceicon128-kultiran-male",
  "raceicon128-mechagnome-female", "raceicon128-mechagnome-male", "raceicon128-pandaren-female", "raceicon128-pandaren-male",
  "raceicon128-dracthyr-female", "raceicon128-dracthyr-male", "raceicon128-dracthyrvisage-female", "raceicon128-dracthyrvisage-male",
  "raceicon128-earthen-female", "raceicon128-earthen-male", "raceicon128-haranir-female", "raceicon128-haranir-male",
  "raceicon128-orc-female", "raceicon128-orc-male", "raceicon128-tauren-female", "raceicon128-tauren-male",
  "raceicon128-troll-female", "raceicon128-troll-male", "raceicon128-undead-female", "raceicon128-undead-male",
  "raceicon128-bloodelf-female", "raceicon128-bloodelf-male", "raceicon128-goblin-female", "raceicon128-goblin-male",
  "raceicon128-highmountain-female", "raceicon128-highmountain-male", "raceicon128-nightborne-female", "raceicon128-nightborne-male",
  "raceicon128-magharorc-female", "raceicon128-magharorc-male", "raceicon128-zandalari-female", "raceicon128-zandalari-male",
  "raceicon128-vulpera-female", "raceicon128-vulpera-male",
}, "atlas")

AddMany("Faction", { "INV_BannerPVP_01", "INV_BannerPVP_02" })

AddMany("Profession", {
  "ui_profession_alchemy", "ui_profession_blacksmithing", "ui_profession_cooking", "ui_profession_enchanting",
  "ui_profession_engineering", "ui_profession_fishing", "ui_profession_herbalism", "ui_profession_inscription",
  "ui_profession_jewelcrafting", "ui_profession_leatherworking", "ui_profession_mining", "ui_profession_skinning",
  "ui_profession_tailoring", "trade_archaeology",
})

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
  if C_Texture and type(C_Texture.GetFileIDFromPath) == "function" then
    local ok, fileID = pcall(C_Texture.GetFileIDFromPath, "Interface\\Icons\\" .. value)
    if ok and fileID and fileID > 0 then return fileID end
  end
  if type(_G.GetFileIDFromPath) == "function" then
    local ok, fileID = pcall(_G.GetFileIDFromPath, "Interface\\Icons\\" .. value)
    if ok and fileID and fileID > 0 then return fileID end
  end
end

function Icons:GetEntries()
  return entries
end

function Icons:GetCategories()
  return categories
end

function Icons:GetEntry(value)
  if type(value) ~= "string" then return nil end
  return entriesByValue[value:lower()]
end

function Icons:Resolve(value)
  if type(value) == "number" and value > 0 then return "texture", value, true end
  value = type(value) == "string" and value:match("^%s*(.-)%s*$") or ""
  if value == "" then return nil, nil, false end

  local known = self:GetEntry(value)
  if known then return known.kind, known.value, true end
  if QueryAtlasInfo(value) then return "atlas", value, true end
  local fileID = GetTextureFileID(value)
  if fileID then return "texture", fileID, true end
  return nil, value, false
end

function Icons:Apply(texture, value)
  if not texture then return false end
  local kind, resolved, valid = self:Resolve(value)
  texture:SetTexCoord(0, 1, 0, 1)
  if valid and kind == "atlas" then
    texture:SetTexture(nil)
    texture:SetAtlas(resolved)
  elseif valid then
    texture:SetTexture(resolved)
  else
    texture:SetTexture(134400)
  end
  return valid
end

function Icons:Filter(query, category)
  query = type(query) == "string" and query:lower():match("^%s*(.-)%s*$") or ""
  local filtered = {}
  for _, entry in ipairs(entries) do
    if (not category or entry.category == category)
      and (query == "" or entry.label:lower():find(query, 1, true) or entry.value:lower():find(query, 1, true)) then
      filtered[#filtered + 1] = entry
    end
  end
  return filtered
end
