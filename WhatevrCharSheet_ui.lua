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
