local _, core = ...

local CharacterSheet = core.CharacterSheet or {}
core.CharacterSheet = CharacterSheet

local Model = {}
CharacterSheet.Model = Model

local CACHE_LIMIT = 4096
local EVICTION_BATCH = 256

local cache = {}
local cacheByItemID = {}
local cacheCount = 0
local accessSerial = 0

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
    if type(trackString) ~= "string" then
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
    if type(value) ~= "string" or value == "" then
        return ""
    end
    if string.utf8sub then
        return string.utf8sub(value, 1, 1)
    end
    return value:sub(1, 1)
end

local function HasUpgradeTooltipLine(itemLink)
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then
        return nil
    end

    local tooltipData = C_TooltipInfo.GetHyperlink(itemLink)
    if not tooltipData or not tooltipData.lines then
        return nil
    end

    local upgradeLineType = Enum
        and Enum.TooltipDataLineType
        and Enum.TooltipDataLineType.ItemUpgradeLevel
    if not upgradeLineType then
        return false
    end

    for _, line in ipairs(tooltipData.lines) do
        if line.type == upgradeLineType then
            return true
        end
    end
    return false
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
        entries[#entries + 1] = { itemLink = itemLink, lastAccess = entry.lastAccess }
    end
    table.sort(entries, function(left, right)
        return left.lastAccess < right.lastAccess
    end)

    local removeCount = math.min(EVICTION_BATCH, #entries)
    for index = 1, removeCount do
        RemoveCacheEntry(entries[index].itemLink)
    end
end

local function GetDetailedItemLevel(itemLink)
    if C_Item and C_Item.GetDetailedItemLevelInfo then
        return C_Item.GetDetailedItemLevelInfo(itemLink)
    end
    if GetDetailedItemLevelInfo then
        return GetDetailedItemLevelInfo(itemLink)
    end
    return nil
end

local function BuildSnapshot(itemLink)
    local itemID = C_Item and C_Item.GetItemIDForItemInfo and C_Item.GetItemIDForItemInfo(itemLink)
    local itemLevel = GetDetailedItemLevel(itemLink)
    local upgradeInfo = C_Item and C_Item.GetItemUpgradeInfo and C_Item.GetItemUpgradeInfo(itemLink)
    local hasUpgradeLine = upgradeInfo and HasUpgradeTooltipLine(itemLink) or false

    if itemLevel == nil and upgradeInfo == nil then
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
        pending = upgradeInfo ~= nil and hasUpgradeLine == nil,
        hasVisibleUpgrade = upgradeInfo ~= nil and hasUpgradeLine == true,
    }

    if snapshot.hasVisibleUpgrade then
        snapshot.currentLevel = upgradeInfo.currentLevel
        snapshot.maxLevel = upgradeInfo.maxLevel
        snapshot.maxItemLevel = upgradeInfo.maxItemLevel
        snapshot.trackString = upgradeInfo.trackString
        snapshot.trackStringID = upgradeInfo.trackStringID
        snapshot.trackKey = NormalizeTrackName(upgradeInfo.trackString)
        snapshot.isMaxUpgrade = upgradeInfo.currentLevel == upgradeInfo.maxLevel

        local initial = FirstCharacter(upgradeInfo.trackString)
        if initial ~= "" and upgradeInfo.currentLevel and upgradeInfo.maxLevel then
            snapshot.rankText = ("%s%d/%d"):format(initial, upgradeInfo.currentLevel, upgradeInfo.maxLevel)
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
    if type(WhatevrOCDDB.characterSheet) ~= "table"
        or WhatevrOCDDB.characterSheet.schemaVersion ~= 1 then
        WhatevrOCDDB.characterSheet = {
            schemaVersion = 1,
            themes = {},
        }
    end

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
    core:PruneDatabaseTable(db, { schemaVersion=true, themes=true })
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
        entry.lastAccess = accessSerial
        return entry.snapshot
    end

    if cacheCount >= CACHE_LIMIT then
        EvictOldEntries()
    end

    local snapshot = BuildSnapshot(itemLink)
    cache[itemLink] = { snapshot = snapshot, lastAccess = accessSerial }
    cacheCount = cacheCount + 1
    if snapshot.itemID then
        cacheByItemID[snapshot.itemID] = cacheByItemID[snapshot.itemID] or {}
        cacheByItemID[snapshot.itemID][itemLink] = true
    end
    return snapshot
end

function Model:InvalidateAll()
    wipe(cache)
    wipe(cacheByItemID)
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

function Model:GetItemLink(source)
    if type(source) == "string" then
        return source
    end
    if type(source) ~= "table" or not C_Item or not C_Item.GetItemLink then
        return nil
    end

    if type(source.HasAnyLocation) ~= "function" or not source:HasAnyLocation() then
        return nil
    end
    if C_Item.DoesItemExist and not C_Item.DoesItemExist(source) then
        return nil
    end
    return C_Item.GetItemLink(source)
end

function Model:GetSnapshotForSource(source)
    return self:GetSnapshot(self:GetItemLink(source))
end

function Model:CreateEquipmentLocation(slotID)
    return ItemLocation and ItemLocation.CreateFromEquipmentSlot
        and ItemLocation:CreateFromEquipmentSlot(slotID)
        or nil
end

function Model:CreateBagLocation(bagID, slotID)
    return ItemLocation and ItemLocation.CreateFromBagAndSlot
        and ItemLocation:CreateFromBagAndSlot(bagID, slotID)
        or nil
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
