-- Feature bundle. Sections keep independent local scopes and original load order.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrCharSheet_model.lua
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
-- END FEATURE: WhatevrCharSheet_model.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrCharSheet_ui.lua
local _, core = ...

local CharacterSheet = core.CharacterSheet
local UI = {}
CharacterSheet.UI = UI

local SLOT_NAMES = {
    "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "WristSlot",
    "HandsSlot", "WaistSlot", "LegsSlot", "FeetSlot", "Finger0Slot", "Finger1Slot",
    "Trinket0Slot", "Trinket1Slot", "MainHandSlot", "SecondaryHandSlot",
}

local RIGHT_SIDE = {
    HeadSlot = true,
    NeckSlot = true,
    ShoulderSlot = true,
    BackSlot = true,
    ChestSlot = true,
    WristSlot = true,
}

local ILVL_COLOR = { 1, 1, 1, 1 }
local TRACK_ORANGE = { 1, 0.55, 0, 1 }
local TRACK_PINK = { 1, 0.41, 0.71, 1 }
local TRACK_PURPLE = { 0.64, 0.21, 0.93, 1 }
local ICON_SIZE = 18
local BAG_ICON_SIZE = 12

local EQUIPMENT_FLYOUT_SLOTS = {
    "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "WristSlot",
    "HandsSlot", "WaistSlot", "LegsSlot", "FeetSlot", "Finger0Slot", "Finger1Slot",
    "Trinket0Slot", "Trinket1Slot", "ShirtSlot", "TabardSlot",
}

local slotViews = {}
local backgroundState = {}
local flyoutButtonStates = setmetatable({}, { __mode = "k" })
local IsUsableObject = assert(core.IsUsableObject, "WhatevrOCD safe object helpers must load first")
local SafeMethod = assert(core.SafeMethod, "WhatevrOCD safe object helpers must load first")
local backgroundNames = {
    "CharacterModelFrameBackgroundOverlay",
    "CharacterModelFrameBackgroundTopLeft",
    "CharacterModelFrameBackgroundTopRight",
    "CharacterModelFrameBackgroundBotLeft",
    "CharacterModelFrameBackgroundBotRight",
    "CharacterModelFrameBackgroundBottomLeft",
    "CharacterModelFrameBackgroundBottomRight",
}

local function CaptureFlyoutButton(button)
    local gotWidth, width = SafeMethod(button, "GetWidth")
    local gotHeight, height = SafeMethod(button, "GetHeight")
    local gotCount, count = SafeMethod(button, "GetNumPoints")
    if not gotWidth or not gotHeight or not gotCount or type(count) ~= "number" then return nil end
    local points = {}
    for index = 1, count do
        local values = { SafeMethod(button, "GetPoint", index) }
        if not table.remove(values, 1) then return nil end
        points[index] = values
    end
    return { width=width, height=height, points=points }
end

local function SetFont(fontString, size)
    local font = fontString:GetFont()
    if font then
        fontString:SetFont(font, size, "OUTLINE")
    end
end

local function CreateSlotView(slotName, button)
    local itemLevel = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    itemLevel:SetShadowOffset(1, -1)
    itemLevel:SetShadowColor(0, 0, 0, 1)
    itemLevel:SetTextColor(unpack(ILVL_COLOR))
    SetFont(itemLevel, 12)

    local rank = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    rank:SetShadowOffset(1, -1)
    rank:SetShadowColor(0, 0, 0, 1)
    SetFont(rank, 10)

    local view = {
        button = button,
        itemLevel = itemLevel,
        rank = rank,
        warningBeforeRank = slotName == "MainHandSlot"
            or (slotName ~= "SecondaryHandSlot" and not RIGHT_SIDE[slotName]),
        lastSignature = nil,
        lastColor = nil,
    }
    slotViews[slotName] = view
    return view
end

local function AnchorSlotView(slotName, view)
    local button = view.button
    local itemLevel = view.itemLevel
    local rank = view.rank
    itemLevel:ClearAllPoints()
    rank:ClearAllPoints()

    if slotName == "MainHandSlot" then
        itemLevel:SetPoint("BOTTOMRIGHT", button, "BOTTOMLEFT", -6, -3)
        itemLevel:SetJustifyH("RIGHT")
        rank:SetPoint("BOTTOMRIGHT", itemLevel, "BOTTOMLEFT", -2, 0)
        rank:SetJustifyH("RIGHT")
    elseif slotName == "SecondaryHandSlot" then
        itemLevel:SetPoint("BOTTOMLEFT", button, "BOTTOMRIGHT", 4, -3)
        itemLevel:SetJustifyH("LEFT")
        rank:SetPoint("BOTTOMLEFT", itemLevel, "BOTTOMRIGHT", 2, 0)
        rank:SetJustifyH("LEFT")
    elseif RIGHT_SIDE[slotName] then
        itemLevel:SetPoint("LEFT", button, "RIGHT", 10, 0)
        itemLevel:SetJustifyH("LEFT")
        rank:SetPoint("LEFT", itemLevel, "RIGHT", 2, 0)
        rank:SetJustifyH("LEFT")
    else
        itemLevel:SetPoint("RIGHT", button, "LEFT", -10, 0)
        itemLevel:SetJustifyH("RIGHT")
        rank:SetPoint("RIGHT", itemLevel, "LEFT", -2, 0)
        rank:SetJustifyH("RIGHT")
    end
end

local function GetSlotView(slotName)
    local button = _G["Character" .. slotName]
    if not button then
        return nil
    end
    local view = slotViews[slotName]
    if not view then
        view = CreateSlotView(slotName, button)
        AnchorSlotView(slotName, view)
    end
    return view
end

local function SetTrackColor(view, snapshot)
    local colorKey
    local color
    if snapshot.isMaxUpgrade and snapshot.trackKey == "myth" then
        colorKey, color = "max_myth", TRACK_PINK
    elseif snapshot.isMaxUpgrade then
        colorKey, color = "max", TRACK_PURPLE
    else
        colorKey, color = "normal", TRACK_ORANGE
    end
    if view.lastColor ~= colorKey then
        view.lastColor = colorKey
        view.rank:SetTextColor(unpack(color))
    end
end

function UI:RefreshCharacterSlot(slotName)
    local view = GetSlotView(slotName)
    if not view then
        return
    end

    local slotID = GetInventorySlotInfo(slotName)
    local location = CharacterSheet.Model:CreateEquipmentLocation(slotID)
    local snapshot = CharacterSheet.Model:GetSnapshotForSource(location)
    self:ApplyCharacterUpgradeIcon(view.button, location)
    if self.ApplyEquipmentWarnings then self:ApplyEquipmentWarnings(view,snapshot,slotID) end
    local signature = snapshot and snapshot.signature or "empty"
    if view.lastSignature == signature then
        return
    end
    view.lastSignature = signature

    if not snapshot or not snapshot.itemLevel then
        view.itemLevel:Hide()
        view.rank:Hide()
        view.lastColor = nil
        return
    end

    view.itemLevel:SetText(snapshot.itemLevel)
    view.itemLevel:Show()
    if snapshot.rankText then
        view.rank:SetText(snapshot.rankText)
        SetTrackColor(view, snapshot)
        view.rank:Show()
    else
        view.rank:Hide()
        view.lastColor = nil
    end
end

function UI:RefreshCharacterSlots(dirtySlots)
    if not CharacterFrame or not CharacterFrame:IsShown() then
        return
    end
    for _, slotName in ipairs(SLOT_NAMES) do
        local slotID = GetInventorySlotInfo(slotName)
        if not dirtySlots or dirtySlots[slotID] then
            self:RefreshCharacterSlot(slotName)
        end
    end
end

local function ResetTexture(texture)
    texture:SetTexture(nil)
    texture:SetTexCoord(0, 1, 0, 1)
    texture:Hide()
end

function UI:ApplyUpgradeIcon(button, source, size)
    if not button then
        return
    end

    local snapshot = CharacterSheet.Model:GetSnapshotForSource(source)
    local asset = CharacterSheet:GetThemeAsset(snapshot)
    local assetKey = asset and (asset.atlas or asset.texture) or ""
    local signature = snapshot and (snapshot.signature .. ":" .. assetKey) or "empty"
    if button.WhatevrUpgradeIconSignature == signature then
        return
    end
    button.WhatevrUpgradeIconSignature = signature

    local texture = button.WhatevrUpgradeIcon
    if not texture then
        texture = button:CreateTexture(nil, "OVERLAY", nil, 7)
        texture:SetPoint("TOPLEFT", button, "TOPLEFT", -3, 2)
        button.WhatevrUpgradeIcon = texture
    end
    texture:SetSize(size or BAG_ICON_SIZE, size or BAG_ICON_SIZE)

    if not asset then
        ResetTexture(texture)
        return
    end

    texture:SetTexCoord(0, 1, 0, 1)
    if asset.atlas then
        texture:SetAtlas(asset.atlas, false)
    else
        texture:SetTexture(asset.texture)
        texture:SetTexCoord(unpack(asset.texCoords))
    end
    texture:Show()
end

function UI:ApplyCharacterUpgradeIcon(button, source)
    self:ApplyUpgradeIcon(button, source, ICON_SIZE)
end

local function ConfigureEquipmentFlyoutButtons()
    for _, slotName in ipairs(EQUIPMENT_FLYOUT_SLOTS) do
        local button = _G["Character" .. slotName .. "PopoutButton"]
        if IsUsableObject(button) then
            if not flyoutButtonStates[button] then
                flyoutButtonStates[button] = CaptureFlyoutButton(button)
            end
            if flyoutButtonStates[button] then
                SafeMethod(button, "SetWidth", 13)
                SafeMethod(button, "ClearAllPoints")
                SafeMethod(button, "SetPoint", "RIGHT", 11, 0)
            end
        end
    end

    for _, slotName in ipairs({ "MainHandSlot", "SecondaryHandSlot" }) do
        local button = _G["Character" .. slotName .. "PopoutButton"]
        if button and flyoutButtonStates[button] then
            SafeMethod(button, "SetHeight", 13)
        end
    end
end

function UI:RestoreEquipmentFlyoutButtonStyle()
    for button, state in pairs(flyoutButtonStates) do
        SafeMethod(button, "SetSize", state.width, state.height)
        SafeMethod(button, "ClearAllPoints")
        for _, point in ipairs(state.points) do SafeMethod(button, "SetPoint", unpack(point)) end
    end
    wipe(flyoutButtonStates)
    self.pendingFlyoutButtons = false
    self.pendingFlyoutButtonStyle = false
end

function UI:HideBackground()
    for _, name in ipairs(backgroundNames) do
        local texture = _G[name]
        if texture then
            local state = backgroundState[texture]
            if not state then
                state = {
                    shown = texture:IsShown(),
                    alpha = texture:GetAlpha(),
                }
                backgroundState[texture] = state
            end
            if texture:IsShown() then
                texture:Hide()
            end
        end
    end
end

function UI:RestoreBackground()
    for texture, state in pairs(backgroundState) do
        texture:SetAlpha(state.alpha)
        texture:SetShown(state.shown)
    end
    wipe(backgroundState)
end

function UI:ShowEquipmentFlyoutButtons()
    if InCombatLockdown and InCombatLockdown() then
        self.pendingFlyoutButtons = true
        return
    end
    self.pendingFlyoutButtons = false
    if EquipmentFlyoutPopoutButton_ShowAll then
        EquipmentFlyoutPopoutButton_ShowAll()
    end
    self:RefreshEquipmentFlyoutButtonStyle()
end

function UI:RefreshEquipmentFlyoutButtonStyle()
    if InCombatLockdown and InCombatLockdown() then
        self.pendingFlyoutButtonStyle = true
        return
    end
    self.pendingFlyoutButtonStyle = false
    ConfigureEquipmentFlyoutButtons()
end

function UI:ClearAllSignatures()
    for _, view in pairs(slotViews) do
        view.lastSignature = nil
    end
end

function UI:ClearCharacterSlots()
    for _, view in pairs(slotViews) do
        view.lastSignature = nil
        view.lastColor = nil
        view.itemLevel:Hide()
        view.rank:Hide()
        if view.warningMarker then view.warningMarker:Hide() end
        self:ApplyUpgradeIcon(view.button, nil, ICON_SIZE)
    end
    self:RestoreEquipmentFlyoutButtonStyle()
end

-- Character Sheet settings live with their UI.
do
  local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })

  local Options = {}
  CharacterSheet.Options = Options
  local SettingsHelpers = core.SettingsHelpers

  function Options:Register()
      if self.registered then
          return true
      end
      local root = core:GetRootCategory()
      if not root or not SettingsHelpers:CanRegister(
          "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox", "RegisterAddOnCategory"
      ) then
          return false
      end

      local category = Settings.RegisterVerticalLayoutSubcategory(root, "Character Sheet")
      SettingsHelpers:AddCheckbox(category,"WHATEVROCD_EQUIPMENT_WARNINGS","Missing Enchant and Socket Warnings",true,
          function() return CharacterSheet.db.equipmentWarnings~=false end,
          function(value)
              CharacterSheet.db.equipmentWarnings=value==true
              if CharacterSheet.Controller then CharacterSheet.Controller:Request("settings") end
          end,"Marks current-expansion equipped items at maximum level. Hover the marker for details.")
      Settings.RegisterAddOnCategory(category)
      self.registered = true
      return true
  end
end
-- END FEATURE: WhatevrCharSheet_ui.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrEquipmentWarnings.lua
local _,core=...
local sheet=core.CharacterSheet
local Model=sheet.Model
local Read=core.SafeCallValues
-- Focused slot policy from the installed EnhanceQoL ItemEnchantData; no tooltip builder or enchant database is copied.
local currentSlots={[1]=true,[3]=true,[5]=true,[7]=true,[8]=true,[11]=true,[12]=true,[16]=true,[17]=true}
local legacySlots={[5]=true,[7]=true,[8]=true,[9]=true,[11]=true,[12]=true,[15]=true,[16]=true,[17]=true}
local function EquipmentInfo(link)
  local name,_,quality,_,_,_,_,_,equip,_,_,_,_,_,expansion=C_Item.GetItemInfo(link)
  return name,quality,equip,expansion
end
function Model:GetEquipmentWarnings(snapshot,slotID)
  if not snapshot or snapshot.pending or not snapshot.itemLink or (sheet.db and sheet.db.equipmentWarnings==false) then return nil end
  local level,maxLevel=Read(UnitLevel,"player"),Read(GetMaxLevelForPlayerExpansion)
  if type(level)~="number" or type(maxLevel)~="number" or level<maxLevel then return nil end
  snapshot.equipmentChecks=snapshot.equipmentChecks or {}
  if snapshot.equipmentChecks[slotID] then return snapshot.equipmentChecks[slotID] end
  local warnings={}
  local function WaitForData()
    snapshot.equipmentPending=true
    if not snapshot.equipmentRequested and snapshot.itemID then
      snapshot.equipmentRequested=true; core.SafeCall(C_Item and C_Item.RequestLoadItemDataByID,snapshot.itemID)
    end
  end
  local loaded,quality,equip,expansion=Read(EquipmentInfo,snapshot.itemLink)
  local currentExpansion=Read(GetExpansionLevel)
  if not loaded then
    WaitForData()
    return nil
  end
  if type(quality)~="number" or quality<2 or (type(expansion)=="number" and type(currentExpansion)=="number" and expansion<currentExpansion) then
    snapshot.equipmentPending=nil; snapshot.equipmentRequested=nil
    snapshot.equipmentChecks[slotID]=warnings; return warnings
  end
  local slots=level>=81 and currentSlots or legacySlots
  local enchant=tonumber(snapshot.itemLink:match("item:%d+:(%d*)")) or 0
  local offhandWeapon=equip=="INVTYPE_WEAPON" or equip=="INVTYPE_WEAPONOFFHAND" or equip=="INVTYPE_2HWEAPON"
  if slots[slotID] and (slotID~=17 or offhandWeapon) and enchant==0 then warnings[#warnings+1]="Missing permanent enchant" end
  local stats=Read(C_Item and C_Item.GetItemStats,snapshot.itemLink)
  if C_Item and type(C_Item.GetItemStats)=="function" and stats==nil then WaitForData(); return nil end
  if type(stats)=="table" then
    local sockets=0
    for stat,count in pairs(stats) do
      if not (issecretvalue and (issecretvalue(stat) or issecretvalue(count))) and type(stat)=="string" and stat:match("^EMPTY_SOCKET_") and type(count)=="number" then sockets=sockets+count end
    end
    local empty=0
    for index=1,math.min(sockets,6) do
      if C_Item and type(C_Item.GetItemGemID)=="function" then
        local ok,gem=core.SafeCall(C_Item.GetItemGemID,snapshot.itemLink,index)
        if ok and (gem==nil or gem==0) then empty=empty+1 end
      elseif C_Item and type(C_Item.GetItemGem)=="function" then
        local ok,_,link=core.SafeCall(C_Item.GetItemGem,snapshot.itemLink,index)
        if ok and not link then empty=empty+1 end
      end
    end
    if empty>0 then warnings[#warnings+1]=empty..(empty==1 and " empty socket" or " empty sockets") end
  end
  snapshot.equipmentPending=nil; snapshot.equipmentRequested=nil
  snapshot.equipmentChecks[slotID]=warnings
  return warnings
end

function sheet.UI:ApplyEquipmentWarnings(view,snapshot,slotID)
  local warnings=Model:GetEquipmentWarnings(snapshot,slotID)
  local marker=view.warningMarker
  view.hasEquipmentWarning=warnings~=nil and #warnings>0
  if not view.hasEquipmentWarning then if marker then marker:Hide() end; return end
  if not marker then
    marker=CreateFrame("Frame",nil,view.button)
    marker:SetSize(10,14); marker:EnableMouse(true)
    local text=marker:CreateFontString(nil,"OVERLAY","GameFontNormal")
    text:SetPoint("CENTER"); text:SetText("!"); text:SetTextColor(1,0,0)
    local font=text:GetFont()
    if font then text:SetFont(font,12,"OUTLINE") end
    -- WoW has no bold font flag; thicken the red glyph with a matching shadow.
    text:SetShadowColor(1,0,0,1); text:SetShadowOffset(0.7,0)
    marker:SetScript("OnEnter",function(self)
      GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetText("Equipment needs attention",1,0.82,0)
      for _,warning in ipairs(self.warnings or {}) do GameTooltip:AddLine(warning,1,0.55,0,true) end
      GameTooltip:Show()
    end)
    marker:SetScript("OnLeave",function(self) if GameTooltip:GetOwner()==self then GameTooltip:Hide() end end)
    marker:SetScript("OnHide",function(self) if GameTooltip:GetOwner()==self then GameTooltip:Hide() end end)
    view.warningMarker=marker
  end
  local anchor=snapshot.rankText and view.rank or view.itemLevel
  if marker.anchorTarget~=anchor then
    marker:ClearAllPoints()
    if view.warningBeforeRank then marker:SetPoint("RIGHT",anchor,"LEFT",-2,0)
    else marker:SetPoint("LEFT",anchor,"RIGHT",2,0) end
    marker.anchorTarget=anchor
  end
  marker.warnings=warnings; marker:Show()
end
-- END FEATURE: WhatevrEquipmentWarnings.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrCharSheet_integrations.lua
local _, core = ...

local CharacterSheet = core.CharacterSheet
local Integrations = {}
CharacterSheet.Integrations = Integrations

local BAG_ICON_SIZE = 12
local BAGANATOR_WIDGET_ID = "whatevr_char_sheet_upgrade_icons"
local initialized = {}
local SafeCall = assert(core.SafeCall, "WhatevrOCD safe call helper must load first")
local function RunIntegration(id, callback)
    return core:RunProtected("characterSheet.integration." .. id, "Character Sheet integration '" .. id .. "'", callback)
end

local function InstallScriptHook(id, target, event, callback)
    if initialized[id] then return true end
    if not target or type(target.HookScript) ~= "function" then return false end
    local succeeded = pcall(target.HookScript, target, event, callback)
    if succeeded then initialized[id] = true end
    return succeeded
end

local function InstallSecureHook(id, target, method, callback)
    if initialized[id] then return true end
    local succeeded
    if method then succeeded = pcall(hooksecurefunc, target, method, callback)
    else succeeded = pcall(hooksecurefunc, target, callback) end
    if succeeded then initialized[id] = true end
    return succeeded
end

local function IsActive()
    return CharacterSheet.Controller and CharacterSheet.Controller.active == true
end

local function GetButtonLocation(button)
    if not button then
        return nil
    end
    if button.GetItemLocation then
        local location = button:GetItemLocation()
        if location then
            return location
        end
    end
    if button.GetBagID and button.GetID then
        local bagID, slotID = button:GetBagID(), button:GetID()
        if bagID ~= nil and slotID ~= nil then
            return CharacterSheet.Model:CreateBagLocation(bagID, slotID)
        end
    end
    return nil
end

local function RefreshContainerFrame(frame)
    if not frame or not frame.EnumerateValidItems then
        return
    end
    for _, button in frame:EnumerateValidItems() do
        CharacterSheet.UI:ApplyUpgradeIcon(button, IsActive() and GetButtonLocation(button) or nil, BAG_ICON_SIZE)
    end
end

function Integrations:RefreshVisibleBags()
    local visited = {}
    local combined = _G.ContainerFrameCombinedBags
    if combined and combined:IsShown() then
        visited[combined] = true
        RefreshContainerFrame(combined)
    end
    local container = _G.ContainerFrameContainer or UIParent
    if container and type(container.ContainerFrames) == "table" then
        for _, frame in ipairs(container.ContainerFrames) do
            if frame:IsShown() and not visited[frame] then
                visited[frame] = true
                RefreshContainerFrame(frame)
            end
        end
    end
    if type(ContainerFrameUtil_EnumerateContainerFrames) == "function" then
        for _, frame in ContainerFrameUtil_EnumerateContainerFrames() do
            if frame:IsShown() and not visited[frame] then
                visited[frame] = true
                RefreshContainerFrame(frame)
            end
        end
    end
end

local function RefreshBankButton(button)
    if not IsActive() then
        CharacterSheet.UI:ApplyUpgradeIcon(button, nil, BAG_ICON_SIZE)
        return
    end
    local source = GetButtonLocation(button)
    if not source and button.GetBankTabID and button.GetContainerSlotID then
        source = CharacterSheet.Model:CreateBagLocation(button:GetBankTabID(), button:GetContainerSlotID())
    end
    CharacterSheet.UI:ApplyUpgradeIcon(button, source, BAG_ICON_SIZE)
end

local function SafeRefreshBankButton(button)
    RunIntegration("bank", function() RefreshBankButton(button) end)
end

function Integrations:RefreshLoot()
    if not (LootFrame and LootFrame:IsShown() and LootFrame.ScrollBox) then
        return
    end
    for slotID = 1, GetNumLootItems() do
        local element = LootFrame.ScrollBox:FindFrameByPredicate(function(frame)
            return frame.GetSlotIndex and frame:GetSlotIndex() == slotID
        end)
        if element and element.Item then
            CharacterSheet.UI:ApplyUpgradeIcon(element.Item, IsActive() and GetLootSlotLink(slotID) or nil, BAG_ICON_SIZE)
        end
    end
end

local function ResolveFlyoutLocation(encodedLocation)
    if type(encodedLocation) == "table" then
        return encodedLocation
    end
    if type(encodedLocation) ~= "number" or not EquipmentManager_GetLocationData then
        return nil
    end

    local data = EquipmentManager_GetLocationData(encodedLocation)
    if not data then
        return nil
    end
    if data.isBags and data.bag ~= nil and data.slot ~= nil then
        return CharacterSheet.Model:CreateBagLocation(data.bag, data.slot)
    end
    if data.isPlayer and data.slot then
        return CharacterSheet.Model:CreateEquipmentLocation(data.slot)
    end
    if data.isBank and data.bag ~= nil and data.slot ~= nil then
        return CharacterSheet.Model:CreateBagLocation(data.bag, data.slot)
    end

    -- Guarded compatibility path for Blizzard's encoded direct-bank slots.
    if data.isBank and data.slot and Enum and Enum.BagIndex and Enum.BagIndex.Bank then
        local bankSlot = data.slot > 63 and data.slot - 63 or data.slot
        return CharacterSheet.Model:CreateBagLocation(Enum.BagIndex.Bank, bankSlot)
    end
    return nil
end

function Integrations:RefreshFlyout()
    local frame = EquipmentFlyoutFrame
    if not (frame and frame:IsShown() and type(frame.buttons) == "table") then
        return
    end
    for _, button in ipairs(frame.buttons) do
        if button then
            CharacterSheet.UI:ApplyUpgradeIcon(button, IsActive() and ResolveFlyoutLocation(button.location) or nil, BAG_ICON_SIZE)
        end
    end
end

local function IsBaganatorLoaded()
    local succeeded, loaded = SafeCall(C_AddOns and C_AddOns.IsAddOnLoaded, "Baganator")
    return succeeded and loaded == true
end

function Integrations:RefreshBaganator()
    if not initialized.baganator then
        return
    end
    if Baganator.API.IsCornerWidgetActive then
        local succeeded, active = SafeCall(Baganator.API.IsCornerWidgetActive, BAGANATOR_WIDGET_ID)
        if not succeeded or not active then return end
    end
    local reason = Baganator.Constants
        and Baganator.Constants.RefreshReason
        and Baganator.Constants.RefreshReason.ItemWidgets
    if core.RequestBaganatorRefresh then core:RequestBaganatorRefresh(reason) end
end

function Integrations:InitializeBaganator()
    if initialized.baganator or not IsBaganatorLoaded() then
        return
    end
    if not (Baganator and Baganator.API and Baganator.API.RegisterCornerWidget) then
        return
    end

    local succeeded = pcall(Baganator.API.RegisterCornerWidget, "Whatevr Upgrade Icons", BAGANATOR_WIDGET_ID, function(text, details)
        local ran, visible = pcall(function()
            text:SetText("")
            if not IsActive() then return false end
            local snapshot = details and details.itemLink
                and CharacterSheet.Model:GetSnapshot(details.itemLink)
                or nil
            if snapshot and snapshot.pending then return nil end
            local icon = CharacterSheet:GetInlineIcon(snapshot, BAG_ICON_SIZE)
            if icon then text:SetText(icon); return true end
            return false
        end)
        return ran and visible or false
    end, function(button)
        local ran, text = pcall(function()
            local value = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
            value:SetTextScale(1.35)
            value.padding = -2
            return value
        end)
        return ran and text or nil
    end, { corner = "top_left", priority = 1 })

    if succeeded then
        initialized.baganator = true
        self:RefreshBaganator()
    end
end

local processedItemLevelLines = setmetatable({}, { __mode = "k" })
local processedUpgradeLines = setmetatable({}, { __mode = "k" })

local function GetDisplayedSnapshot(tooltip)
    if not (TooltipUtil and TooltipUtil.GetDisplayedItem) then
        return nil
    end
    local _, itemLink = TooltipUtil.GetDisplayedItem(tooltip)
    return CharacterSheet.Model:GetCachedSnapshot(itemLink)
end

function Integrations:InitializeTooltips()
    if initialized.tooltips
        or not TooltipDataProcessor
        or not Enum
        or not Enum.TooltipDataLineType
        or type(TooltipDataProcessor.AddLinePreCall) ~= "function" then
        return
    end

    local itemLevelType = Enum.TooltipDataLineType.ItemLevel
    local upgradeType = Enum.TooltipDataLineType.ItemUpgradeLevel
    if itemLevelType and not initialized.tooltipItemLevel then
        local succeeded = pcall(TooltipDataProcessor.AddLinePreCall, itemLevelType, function(tooltip, lineData)
            RunIntegration("tooltipItemLevel", function()
            if not IsActive() then return end
            if type(lineData) ~= "table" or (issecretvalue and issecretvalue(lineData)) then return end
            if processedItemLevelLines[lineData] then
                return
            end
            processedItemLevelLines[lineData] = true
            local snapshot = GetDisplayedSnapshot(tooltip)
            if not snapshot or not snapshot.hasVisibleUpgrade
                or not snapshot.itemLevel
                or not snapshot.maxItemLevel
                or snapshot.maxItemLevel <= snapshot.itemLevel then
                return
            end
            if type(lineData.leftText) == "string" then
                lineData.leftText = lineData.leftText .. "/" .. snapshot.maxItemLevel
            end
            end)
        end)
        if succeeded then initialized.tooltipItemLevel = true end
    end

    if upgradeType and not initialized.tooltipUpgrade then
        local succeeded = pcall(TooltipDataProcessor.AddLinePreCall, upgradeType, function(tooltip, lineData)
            RunIntegration("tooltipUpgrade", function()
            if not IsActive() then return end
            if type(lineData) ~= "table" or (issecretvalue and issecretvalue(lineData)) then return end
            if processedUpgradeLines[lineData] then
                return
            end
            processedUpgradeLines[lineData] = true
            local snapshot = GetDisplayedSnapshot(tooltip)
            local icon = CharacterSheet:GetInlineIcon(snapshot, 20)
            if not icon then
                return
            end
            if type(lineData.leftText) == "string" then
                lineData.leftText = icon .. " " .. lineData.leftText
            elseif type(lineData.rightText) == "string" then
                lineData.rightText = icon .. " " .. lineData.rightText
            end
            end)
        end)
        if succeeded then initialized.tooltipUpgrade = true end
    end
    initialized.tooltips = (not itemLevelType or initialized.tooltipItemLevel)
        and (not upgradeType or initialized.tooltipUpgrade)
end

function Integrations:InitializeBlizzardBags()
    if initialized.bags then
        return
    end
    if EventRegistry and EventRegistry.RegisterCallback then
        local succeeded = pcall(EventRegistry.RegisterCallback, EventRegistry, "ContainerFrame.OpenBag", function()
            RunIntegration("bags", function()
                if IsActive() then CharacterSheet.Controller:Request("bags") end
            end)
        end, self)
        if succeeded then initialized.bags = true end
    end
end

function Integrations:InitializeBank()
    if initialized.bank or not BankPanelItemButtonMixin then
        return
    end
    InstallSecureHook("bank", BankPanelItemButtonMixin, "Refresh", SafeRefreshBankButton)
end

function Integrations:InitializeFlyout()
    if not EquipmentFlyoutFrame then
        return
    end
    InstallScriptHook("flyoutShow", EquipmentFlyoutFrame, "OnShow", function()
        RunIntegration("flyoutShow", function()
            if IsActive() then CharacterSheet.Controller:Request("flyout") end
            core:Defer("characterSheet.flyoutStyle", 0, function()
                if IsActive() then CharacterSheet.UI:RefreshEquipmentFlyoutButtonStyle() end
            end, "characterSheet")
        end)
    end)
    InstallScriptHook("flyoutHide", EquipmentFlyoutFrame, "OnHide", function()
        RunIntegration("flyoutHide", function()
            core:Defer("characterSheet.flyoutStyle", 0, function()
                if IsActive() then CharacterSheet.UI:RefreshEquipmentFlyoutButtonStyle() end
            end, "characterSheet")
        end)
    end)
    if type(EquipmentFlyout_UpdateItems) == "function" and not initialized.flyoutUpdate then
        InstallSecureHook("flyoutUpdate", "EquipmentFlyout_UpdateItems", nil, function()
            RunIntegration("flyoutUpdate", function()
                if IsActive() then CharacterSheet.Controller:Request("flyout") end
            end)
        end)
    end
    initialized.flyout = initialized.flyoutShow and initialized.flyoutHide
        and (type(EquipmentFlyout_UpdateItems) ~= "function" or initialized.flyoutUpdate)
end

function Integrations:InitializeCharacterFrame()
    if not CharacterFrame then
        return
    end
    InstallScriptHook("characterShow", CharacterFrame, "OnShow", function()
        RunIntegration("characterShow", function()
            if not IsActive() then return end
            CharacterSheet.UI:HideBackground()
            CharacterSheet.UI:ShowEquipmentFlyoutButtons()
            if CharacterSheet.Controller then
                CharacterSheet.Controller:InvalidateDisplayCache()
                CharacterSheet.Controller:Request("character")
                CharacterSheet.Controller:Request("background")
            end
        end)
    end)
    if PaperDollSidebarTab1 and not initialized.paperDollClick then
        InstallScriptHook("paperDollClick", PaperDollSidebarTab1, "OnClick", function()
            RunIntegration("paperDollClick", function()
                if IsActive() then CharacterSheet.UI:ShowEquipmentFlyoutButtons() end
            end)
        end)
    end
    initialized.character = initialized.characterShow
        and (not PaperDollSidebarTab1 or initialized.paperDollClick)
end

function Integrations:InitializeAvailable(loadedAddon)
    self:InitializeTooltips()
    self:InitializeCharacterFrame()
    self:InitializeBlizzardBags()
    self:InitializeBank()
    self:InitializeFlyout()
    if loadedAddon == "Baganator" or IsBaganatorLoaded() then
        self:InitializeBaganator()
    end
end

function Integrations:RefreshAllVisible()
    CharacterSheet.UI:RefreshCharacterSlots()
    self:RefreshVisibleBags()
    self:RefreshLoot()
    self:RefreshFlyout()
    self:RefreshBaganator()
    CharacterSheet.UI:HideBackground()
end

function Integrations:Shutdown()
    if initialized.bags and EventRegistry and type(EventRegistry.UnregisterCallback) == "function" then
        EventRegistry:UnregisterCallback("ContainerFrame.OpenBag", self)
        initialized.bags = false
    end
    self:RefreshAllVisible()
    CharacterSheet.UI:RestoreEquipmentFlyoutButtonStyle()
end
-- END FEATURE: WhatevrCharSheet_integrations.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrCharSheet.lua
local _, core = ...
local Unpack = unpack or table.unpack

local CharacterSheet = core.CharacterSheet
local inventoryRefreshPending = false
local inventoryListenerRegistered = false
local Controller = {
    dirty = {},
    dirtyEquipmentSlots = {},
    active = false,
}
CharacterSheet.Controller = Controller

local function ResetDirtyState(controller)
    wipe(controller.dirty)
    wipe(controller.dirtyEquipmentSlots)
end

function Controller:InvalidateDisplayCache()
    CharacterSheet.Model:InvalidateAll()
    CharacterSheet.UI:ClearAllSignatures()
end

function Controller:Request(kind, value)
    if not self.active then
        return
    end

    if kind == "equipmentSlot" and value then
        self.dirty.character = true
        self.dirtyEquipmentSlots[value] = true
    elseif kind == "settings" then
        self.dirty.settings = true
        self.dirty.character = true
        self.dirty.bags = true
        self.dirty.loot = true
        self.dirty.flyout = true
        self.dirty.baganator = true
    else
        self.dirty[kind or "all"] = true
    end

    core:Defer("characterSheet.flush", 0, function()
        self:Flush()
    end, "characterSheet")
end

function Controller:Flush()
    if not self.active then
        ResetDirtyState(self)
        return
    end

    -- Detach this batch before refreshing: hooks can request another refresh.
    local dirty, equipmentSlots = self.dirty, self.dirtyEquipmentSlots
    self.dirty, self.dirtyEquipmentSlots = {}, {}
    if dirty.settings then CharacterSheet.UI:ClearAllSignatures() end
    if dirty.all or dirty.settings then
        CharacterSheet.Integrations:RefreshAllVisible()
        return
    end

    if dirty.character then
        local slots = next(equipmentSlots) and equipmentSlots or nil
        CharacterSheet.UI:RefreshCharacterSlots(slots)
    end
    if dirty.bags then
        CharacterSheet.Integrations:RefreshVisibleBags()
    end
    if dirty.loot then
        CharacterSheet.Integrations:RefreshLoot()
    end
    if dirty.flyout then
        CharacterSheet.Integrations:RefreshFlyout()
    end
    if dirty.baganator then
        CharacterSheet.Integrations:RefreshBaganator()
    end
    if dirty.background then
        CharacterSheet.UI:HideBackground()
    end

end

local eventFrame = CreateFrame("Frame")

local function RefreshAfterItemData(itemID, succeeded)
    if succeeded == false then return end
    if CharacterSheet.Model:InvalidatePendingItemID(itemID) then Controller:Request("all") end
end

local function RequestInventoryRefresh()
    if core.IsInventoryBatchActive and core:IsInventoryBatchActive() then
        inventoryRefreshPending = true
        return
    end
    Controller:Request("bags")
    Controller:Request("flyout")
end

local function HandleInventoryBatch(active)
    if not active and inventoryRefreshPending then
        inventoryRefreshPending = false
        RequestInventoryRefresh()
    end
end

local function DispatchEvent(_, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        Controller:InvalidateDisplayCache()
        CharacterSheet.Integrations:InitializeAvailable()
        Controller:Request("all")
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "SOCKET_INFO_UPDATE" or event == "PLAYER_LEVEL_UP"
        or (event == "UNIT_INVENTORY_CHANGED" and (...) == "player") then
        Controller:InvalidateDisplayCache()
        Controller:Request("character")
        Controller:Request("flyout")
    elseif event == "BAG_UPDATE_DELAYED" then
        RequestInventoryRefresh()
    elseif event == "LOOT_OPENED" or event == "LOOT_SLOT_CLEARED" then
        Controller:Request("loot")
    elseif event == "BANKFRAME_OPENED"
        or event == "PLAYERBANKSLOTS_CHANGED" then
        Controller:Request("flyout")
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        RefreshAfterItemData(...)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if CharacterSheet.UI.pendingFlyoutButtons then
            CharacterSheet.UI:ShowEquipmentFlyoutButtons()
        elseif CharacterSheet.UI.pendingFlyoutButtonStyle then
            CharacterSheet.UI:RefreshEquipmentFlyoutButtonStyle()
        end
    elseif event == "ADDON_LOADED" then
        local loadedAddon = ...
        CharacterSheet.Integrations:InitializeAvailable(loadedAddon)
        if loadedAddon == "Baganator" then
            Controller:Request("baganator")
        end
    end
end

eventFrame:SetScript("OnEvent",function(frame,event,...)
    local arguments={ n=select("#",...), ... }
    core:RunProtected("characterSheet.event." .. tostring(event),"Character Sheet event '" .. tostring(event) .. "'",function()
        DispatchEvent(frame,event,Unpack(arguments,1,arguments.n))
    end)
end)

local function RegisterEvents()
    if Controller.eventsRegistered then
        return
    end
    local events = {
        "PLAYER_ENTERING_WORLD",
        "PLAYER_EQUIPMENT_CHANGED",
        "SOCKET_INFO_UPDATE",
        "PLAYER_LEVEL_UP",
        "BAG_UPDATE_DELAYED",
        "LOOT_OPENED",
        "LOOT_SLOT_CLEARED",
        "BANKFRAME_OPENED",
        "PLAYERBANKSLOTS_CHANGED",
        "GET_ITEM_INFO_RECEIVED",
        "ITEM_DATA_LOAD_RESULT",
        "PLAYER_REGEN_ENABLED",
        "ADDON_LOADED",
    }
    for _, event in ipairs(events) do
        eventFrame:RegisterEvent(event)
    end
    eventFrame:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
    Controller.eventsRegistered = true
end

local module = {
    id = "characterSheet",
    name = "Character Sheet",
    defaultEnabled = true,
}

function module:OnEnable()
    if Controller.active then
        return
    end
    CharacterSheet.Model:InitializeDatabase()
    Controller.active = true
    if not inventoryListenerRegistered then
        inventoryListenerRegistered = core:RegisterInventoryBatchListener("characterSheet", HandleInventoryBatch) == true
    end
    RegisterEvents()
    CharacterSheet.Integrations:InitializeAvailable()
    core:TryOptionalRegistration("settings.characterSheet", function() return CharacterSheet.Options:Register() end, 20)
    CharacterSheet.UI:HideBackground()
    Controller:Request("all")
end

function module:OnDisable()
    core:CancelDeferredOwner("characterSheet")
    Controller.active = false
    inventoryRefreshPending = false
    if inventoryListenerRegistered then
        inventoryListenerRegistered = not core:UnregisterInventoryBatchListener("characterSheet", HandleInventoryBatch)
    end
    eventFrame:UnregisterAllEvents()
    Controller.eventsRegistered = false
    ResetDirtyState(Controller)
    CharacterSheet.Integrations:Shutdown()
    CharacterSheet.UI:ClearCharacterSlots()
    CharacterSheet.UI:RestoreBackground()
end

core:RegisterModule(module.id, module)
-- END FEATURE: WhatevrCharSheet.lua
  end
  InitializeFeature(...)
end
