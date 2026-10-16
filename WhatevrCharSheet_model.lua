local _, core = ...
core:RegisterDatabaseRootKey("account", "characterSheet")

local CharacterSheet = core.CharacterSheet or {}
core.CharacterSheet = CharacterSheet

local Model = {}
CharacterSheet.Model = Model

local CACHE_LIMIT = 4096
local EVICTION_BATCH = 256

local cache = {}
local cacheByItemID = {}
local buildingSnapshots = {}
local cacheCount = 0
local accessSerial = 0
local hits,misses,peak,evictions=0,0,0,0
local IsSecretValue = issecretvalue or function() return false end
local TryCall = assert(core.SafeCall, "WhatevrOCD safe call helper must load first")

local function SafeValueCall(func, ...)
    local succeeded, value = TryCall(func, ...)
    if not succeeded then return false end
    return true, value
end

local SafeField = assert(core.SafeFieldValue, "WhatevrOCD safe value helpers must load first")

local function SafeObjectMethod(object, methodName, ...)
    local method = SafeField(object, methodName)
    return SafeValueCall(method, object, ...)
end

CharacterSheet.TRACKS = {
    { key = "explorer", name = "Explorer" },
    { key = "adventurer", name = "Adventurer" },
    { key = "veteran", name = "Veteran" },
    { key = "champion", name = "Champion" },
    { key = "hero", name = "Hero" },
    { key = "myth", name = "Myth" },
}

CharacterSheet.ICON_ASSETS = {
    explorer = {
        name = "Explorer",
        atlas = "Professions-ChatIcon-Quality-Tier1",
        inline = "|A:Professions-ChatIcon-Quality-Tier1:%d:%d|a",
    },
    adventurer = {
        name = "Adventurer",
        atlas = "Professions-ChatIcon-Quality-Tier2",
        inline = "|A:Professions-ChatIcon-Quality-Tier2:%d:%d|a",
    },
    veteran = {
        name = "Veteran",
        atlas = "Professions-ChatIcon-Quality-Tier3",
        inline = "|A:Professions-ChatIcon-Quality-Tier3:%d:%d|a",
    },
    champion = {
        name = "Champion",
        atlas = "Professions-ChatIcon-Quality-Tier4",
        inline = "|A:Professions-ChatIcon-Quality-Tier4:%d:%d|a",
    },
    hero = {
        name = "Hero",
        atlas = "Professions-ChatIcon-Quality-Tier5",
        inline = "|A:Professions-ChatIcon-Quality-Tier5:%d:%d|a",
    },
    myth = {
        name = "Myth",
        texture = "Interface\\AddOns\\WhatevrOCD\\Textures\\qualityicons.blp",
        texCoords = { 86 / 128, 122 / 128, 42 / 128, 78 / 128 },
        inline = "|TInterface\\AddOns\\WhatevrOCD\\Textures\\qualityicons.blp:%d:%d:0:0:128:128:86:122:42:78|t",
    },
}

local function NormalizeTrackName(trackString)
    if IsSecretValue(trackString) or type(trackString) ~= "string" then
        return nil
    end

    local normalized = trackString:lower():match("^%s*([%a]+)")
    if not normalized then
        return nil
    end

    for _, track in ipairs(CharacterSheet.TRACKS) do
        if normalized == track.key then
            return track.key
        end
    end
    return nil
end

local function FirstCharacter(value)
    if IsSecretValue(value) or type(value) ~= "string" or value == "" then
        return ""
    end
    if string.utf8sub then
        return string.utf8sub(value, 1, 1)
    end
    return value:sub(1, 1)
end

local function RemoveCacheEntry(itemLink)
    local entry = cache[itemLink]
    if not entry then return false end
    cache[itemLink] = nil
    cacheCount = cacheCount - 1
    local itemID = entry.snapshot and entry.snapshot.itemID
    local itemLinks = itemID and cacheByItemID[itemID]
    if itemLinks then
        itemLinks[itemLink] = nil
        if not next(itemLinks) then cacheByItemID[itemID] = nil end
    end
    return true
end

local function EvictOldEntries()
    local entries = {}
    for itemLink, entry in pairs(cache) do
        if not entry.snapshot.pending and not entry.snapshot.equipmentPending then entries[#entries + 1] = { itemLink = itemLink, lastAccess = entry.lastAccess } end
    end
    table.sort(entries, function(left, right)
        return left.lastAccess < right.lastAccess
    end)

    local removeCount = math.min(EVICTION_BATCH, #entries)
    for index = 1, removeCount do
        RemoveCacheEntry(entries[index].itemLink)
        evictions=evictions+1
    end
end

local function GetDetailedItemLevel(itemLink)
    if C_Item and C_Item.GetDetailedItemLevelInfo then
        local succeeded, value = SafeValueCall(C_Item.GetDetailedItemLevelInfo, itemLink)
        local readable = succeeded and (value == nil or type(value) == "number")
        return readable and value or nil, readable
    end
    if GetDetailedItemLevelInfo then
        local succeeded, value = SafeValueCall(GetDetailedItemLevelInfo, itemLink)
        local readable = succeeded and (value == nil or type(value) == "number")
        return readable and value or nil, readable
    end
    return nil, false
end

local function BuildSnapshot(itemLink)
    local itemIDSucceeded, itemID = SafeValueCall(C_Item and C_Item.GetItemIDForItemInfo, itemLink)
    if not itemIDSucceeded or type(itemID) ~= "number" then itemID = nil end
    local itemLevel, itemLevelSucceeded = GetDetailedItemLevel(itemLink)
    local upgradeSucceeded, upgradeInfo = SafeValueCall(C_Item and C_Item.GetItemUpgradeInfo, itemLink)
    if upgradeSucceeded and upgradeInfo ~= nil and type(upgradeInfo) ~= "table" then upgradeSucceeded = false end
    if not upgradeSucceeded or type(upgradeInfo) ~= "table" then upgradeInfo = nil end

    if not itemLevelSucceeded or not upgradeSucceeded or itemLevel == nil and upgradeInfo == nil then
        return {
            itemLink = itemLink,
            itemID = itemID,
            pending = true,
            signature = "pending",
        }
    end

    local snapshot = {
        itemLink = itemLink,
        itemID = itemID,
        itemLevel = itemLevel,
        pending = false,
        hasVisibleUpgrade = false,
    }

    local currentLevel, maxLevel, trackString, trackKey
    if upgradeInfo then
        currentLevel = SafeField(upgradeInfo, "currentLevel")
        maxLevel = SafeField(upgradeInfo, "maxLevel")
        trackString = SafeField(upgradeInfo, "trackString")
        trackKey = NormalizeTrackName(trackString)
        snapshot.hasVisibleUpgrade = type(currentLevel) == "number" and currentLevel > 0
            and type(maxLevel) == "number" and maxLevel > 0 and currentLevel <= maxLevel
            and trackKey ~= nil
    end

    if snapshot.hasVisibleUpgrade then
        snapshot.currentLevel = currentLevel
        snapshot.maxLevel = maxLevel
        snapshot.maxItemLevel = SafeField(upgradeInfo, "maxItemLevel")
        snapshot.trackString = trackString
        snapshot.trackStringID = SafeField(upgradeInfo, "trackStringID")
        snapshot.trackKey = trackKey
        snapshot.isMaxUpgrade = snapshot.currentLevel ~= nil and snapshot.currentLevel == snapshot.maxLevel

        local initial = FirstCharacter(snapshot.trackString)
        if initial ~= "" and type(snapshot.currentLevel) == "number" and type(snapshot.maxLevel) == "number" then
            snapshot.rankText = ("%s%d/%d"):format(initial, snapshot.currentLevel, snapshot.maxLevel)
        end
    end

    snapshot.signature = table.concat({
        tostring(snapshot.itemLevel or ""),
        tostring(snapshot.trackStringID or snapshot.trackString or ""),
        tostring(snapshot.currentLevel or ""),
        tostring(snapshot.maxLevel or ""),
        tostring(snapshot.maxItemLevel or ""),
        snapshot.hasVisibleUpgrade and "1" or "0",
        snapshot.pending and "1" or "0",
    }, ":")
    return snapshot
end

function Model:InitializeDatabase()
    if type(WhatevrOCDDB.characterSheet) ~= "table" then WhatevrOCDDB.characterSheet = {} end

    local db = WhatevrOCDDB.characterSheet
    db.themes = type(db.themes) == "table" and db.themes or {}
    local trackKeys = {}
    for _, track in ipairs(CharacterSheet.TRACKS) do
        trackKeys[track.key] = true
        local theme = db.themes[track.key]
        if theme ~= "default" and not CharacterSheet.ICON_ASSETS[theme] then
            db.themes[track.key] = "default"
        end
    end
    core:PruneDatabaseTable(db.themes, trackKeys)
    if type(db.equipmentWarnings)~="boolean" then db.equipmentWarnings=true end
    core:PruneDatabaseTable(db, { themes=true, equipmentWarnings=true })
    CharacterSheet.db = db
    return db
end

function Model:GetSnapshot(itemLink)
    if type(itemLink) ~= "string" or itemLink == "" then
        return nil
    end

    accessSerial = accessSerial + 1
    local entry = cache[itemLink]
    if entry then
        hits=hits+1
        entry.lastAccess = accessSerial
        return entry.snapshot
    end
    if buildingSnapshots[itemLink] then return nil end
    misses=misses+1

    if cacheCount >= CACHE_LIMIT then
        EvictOldEntries()
    end

    buildingSnapshots[itemLink] = true
    local succeeded, snapshot = pcall(BuildSnapshot, itemLink)
    buildingSnapshots[itemLink] = nil
    if not succeeded then error(snapshot, 0) end
    if cacheCount>=CACHE_LIMIT then return snapshot end -- All retained entries are pending.
    cache[itemLink] = { snapshot = snapshot, lastAccess = accessSerial }
    cacheCount = cacheCount + 1
    peak=math.max(peak,cacheCount)
    if snapshot.itemID then
        cacheByItemID[snapshot.itemID] = cacheByItemID[snapshot.itemID] or {}
        cacheByItemID[snapshot.itemID][itemLink] = true
    end
    return snapshot
end

function Model:GetCachedSnapshot(itemLink)
    if type(itemLink) ~= "string" or itemLink == "" then return nil end
    local entry = cache[itemLink]
    if entry then accessSerial=accessSerial+1; entry.lastAccess=accessSerial; hits=hits+1 end
    return entry and entry.snapshot or nil
end

if core.CachePolicies then
    core.CachePolicies.providers["character.itemLinks"]=function()
        local pending=0; for _,entry in pairs(cache) do if entry.snapshot.pending or entry.snapshot.equipmentPending then pending=pending+1 end end
        return {id="character.itemLinks",entries=cacheCount,limit=CACHE_LIMIT,peak=peak,pending=pending,hits=hits,misses=misses,evictions=evictions}
    end
end

function Model:InvalidateAll()
    wipe(cache)
    wipe(cacheByItemID)
    wipe(buildingSnapshots)
    cacheCount = 0
end

function Model:InvalidateItemID(itemID)
    if not itemID then
        return false
    end
    local itemLinks = cacheByItemID[itemID]
    if not itemLinks then return false end
    local links = {}
    for itemLink in pairs(itemLinks) do links[#links + 1] = itemLink end
    for _, itemLink in ipairs(links) do RemoveCacheEntry(itemLink) end
    return true
end

function Model:InvalidatePendingItemID(itemID)
    if not itemID then return false end
    local itemLinks = cacheByItemID[itemID]
    if not itemLinks then return false end

    local pendingLinks = {}
    for itemLink in pairs(itemLinks) do
        local entry = cache[itemLink]
        if entry and entry.snapshot and (entry.snapshot.pending or entry.snapshot.equipmentPending) then
            pendingLinks[#pendingLinks + 1] = itemLink
        end
    end
    for _, itemLink in ipairs(pendingLinks) do RemoveCacheEntry(itemLink) end
    return #pendingLinks > 0
end

function Model:GetItemLink(source)
    if type(source) == "string" then
        return source
    end
    if type(source) ~= "table" or IsSecretValue(source) or not C_Item or not C_Item.GetItemLink then
        return nil
    end

    local locationSucceeded, hasLocation = SafeObjectMethod(source, "HasAnyLocation")
    if not locationSucceeded or hasLocation ~= true then
        return nil
    end
    local existsSucceeded, exists = SafeValueCall(C_Item.DoesItemExist, source)
    if C_Item.DoesItemExist and (not existsSucceeded or exists ~= true) then
        return nil
    end
    local succeeded, itemLink = SafeValueCall(C_Item.GetItemLink, source)
    return succeeded and type(itemLink) == "string" and itemLink or nil
end

function Model:GetSnapshotForSource(source)
    return self:GetSnapshot(self:GetItemLink(source))
end

function Model:CreateEquipmentLocation(slotID)
    local succeeded, location = SafeValueCall(ItemLocation and ItemLocation.CreateFromEquipmentSlot, ItemLocation, slotID)
    return succeeded and location or nil
end

function Model:CreateBagLocation(bagID, slotID)
    local succeeded, location = SafeValueCall(ItemLocation and ItemLocation.CreateFromBagAndSlot, ItemLocation, bagID, slotID)
    return succeeded and location or nil
end

function CharacterSheet:GetThemeAsset(snapshot)
    if not snapshot or not snapshot.trackKey then
        return nil
    end
    local selected = self.db and self.db.themes and self.db.themes[snapshot.trackKey] or "default"
    local assetKey = selected == "default" and snapshot.trackKey or selected
    return self.ICON_ASSETS[assetKey]
end

function CharacterSheet:GetInlineIcon(snapshot, size)
    local asset = self:GetThemeAsset(snapshot)
    if not asset or not asset.inline then
        return nil
    end
    return asset.inline:format(size, size)
end
