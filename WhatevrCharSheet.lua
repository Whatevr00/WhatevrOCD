local addonName, core = ...

local module = {
    id = "characterSheet",
    name = "Character Sheet",
    defaultEnabled = true,
}

function module:OnEnable()
local ADDON_NAME = addonName
local IUQI_DB

local SLOT_NAMES = {
    "HeadSlot","NeckSlot","ShoulderSlot","BackSlot","ChestSlot",
    "WristSlot","HandsSlot","WaistSlot","LegsSlot","FeetSlot",
    "Finger0Slot","Finger1Slot","Trinket0Slot","Trinket1Slot",
    "MainHandSlot","SecondaryHandSlot",
}

local RIGHT_SIDE_OF_BUTTON = {
    HeadSlot = true,
    NeckSlot = true,
    ShoulderSlot = true,
    BackSlot = true,
    ChestSlot = true,
    WristSlot = true,
}

local ILVL_SIZE = 12
local TRACK_SIZE = 10

local ILVL_COLOR   = { 1, 1, 1, 1 }
local TRACK_ORANGE = { 1.0, 0.55, 0.0, 1 }
local TRACK_PINK   = { 1.0, 0.41, 0.71, 1 }
local TRACK_PURPLE = { 0.64, 0.21, 0.93, 1 }

local GAP = 2

local f = CreateFrame("Frame")

local frames = {}      -- frames[slotName] = { ilvl=FontString, track=FontString, lastTrackColorKey=string|nil }
local slotIds = {}     -- slotIds[slotName] = slotId
local pendingUpdate = false
local needsRefresh = false
local characterSheetInitialized = false
local RegisterBaganatorCornerWidget

-- Adjust the popout buttons for the gear flyout; some buttons may be nil until the UI loads.
local function SetGearSlot()
    local gearSlots = {
        [1] = CharacterHeadSlotPopoutButton,
        [2] = CharacterNeckSlotPopoutButton,
        [3] = CharacterShoulderSlotPopoutButton,
        [4] = CharacterBackSlotPopoutButton,
        [5] = CharacterChestSlotPopoutButton,
        [6] = CharacterWristSlotPopoutButton,
        [7] = CharacterHandsSlotPopoutButton,
        [8] = CharacterWaistSlotPopoutButton,
        [9] = CharacterLegsSlotPopoutButton,
        [10] = CharacterFeetSlotPopoutButton,
        [11] = CharacterFinger0SlotPopoutButton,
        [12] = CharacterFinger1SlotPopoutButton,
        [13] = CharacterTrinket0SlotPopoutButton,
        [14] = CharacterTrinket1SlotPopoutButton,
        [15] = CharacterShirtSlotPopoutButton,
        [16] = CharacterTabardSlotPopoutButton,
        [17] = CharacterMainHandSlotPopoutButton,
        [18] = CharacterSecondaryHandSlotPopoutButton,
    }

    local slots
    for i = 1, 18 do
        slots = gearSlots[i]
        if slots then
            if (i == 17) or (i == 18) then
                slots:SetHeight(13)
            else
                slots:SetWidth(13)
                slots:ClearAllPoints()
                slots:SetPoint("RIGHT", 11, 0)
            end
        end
    end
end

local function SetupGearFlyout()
    if EquipmentFlyoutPopoutButton_ShowAll then
        PaperDollFrame:HookScript("OnShow", function()
            EquipmentFlyoutPopoutButton_ShowAll()
        end)

        if PaperDollSidebarTab1 then
            PaperDollSidebarTab1:HookScript("OnClick", function()
                EquipmentFlyoutPopoutButton_ShowAll()
            end)
        end
    end
end

-- Remove background textures behind the character model.
local function ClearAndHideTexture(tex)
    if not tex then return end
    if tex.SetTexture then tex:SetTexture(nil) end
    if tex.SetAlpha then tex:SetAlpha(0) end
    tex:Hide()
end

local function ClearModelFrameBackgroundTextures()
    ClearAndHideTexture(_G.CharacterModelFrameBackgroundOverlay)
    ClearAndHideTexture(_G.CharacterModelFrameBackgroundTopLeft)
    ClearAndHideTexture(_G.CharacterModelFrameBackgroundTopRight)
    ClearAndHideTexture(_G.CharacterModelFrameBackgroundBotLeft)
    ClearAndHideTexture(_G.CharacterModelFrameBackgroundBotRight)
    ClearAndHideTexture(_G.CharacterModelFrameBackgroundBottomLeft)
    ClearAndHideTexture(_G.CharacterModelFrameBackgroundBottomRight)
end

-- Create and position item level and upgrade text for each slot button.
local function CreateSlotText(slotButton)
    local ilvl = slotButton:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ilvl:SetShadowOffset(1, -1)
    ilvl:SetShadowColor(0, 0, 0, 1)
    ilvl:SetTextColor(unpack(ILVL_COLOR))
    ilvl:SetFont(ilvl:GetFont(), ILVL_SIZE, "OUTLINE")

    local track = slotButton:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    track:SetShadowOffset(1, -1)
    track:SetShadowColor(0, 0, 0, 1)
    track:SetTextColor(unpack(TRACK_ORANGE))
    track:SetFont(track:GetFont(), TRACK_SIZE, "OUTLINE")

    ilvl:Hide()
    track:Hide()

    return { ilvl = ilvl, track = track, lastTrackColorKey = nil }
end

local function AnchorSlotText(slotName, slotButton, obj)
    local ilvl, track = obj.ilvl, obj.track
    ilvl:ClearAllPoints()
    track:ClearAllPoints()

    -- Main-hand: outside left, bottom aligned
    if slotName == "MainHandSlot" then
        ilvl:SetPoint("BOTTOMRIGHT", slotButton, "BOTTOMLEFT", -6, -3)
        ilvl:SetJustifyH("RIGHT")

        track:SetPoint("BOTTOMRIGHT", ilvl, "BOTTOMLEFT", -GAP, 0)
        track:SetJustifyH("RIGHT")
        return
    end

    -- Off-hand: outside right, bottom aligned
    if slotName == "SecondaryHandSlot" then
        ilvl:SetPoint("BOTTOMLEFT", slotButton, "BOTTOMRIGHT", 4, -3)
        ilvl:SetJustifyH("LEFT")

        track:SetPoint("BOTTOMLEFT", ilvl, "BOTTOMRIGHT", GAP, 0)
        track:SetJustifyH("LEFT")
        return
    end

    -- Right-side slots: ilvl then track
    if RIGHT_SIDE_OF_BUTTON[slotName] then
        ilvl:SetPoint("LEFT", slotButton, "RIGHT", 10, 0)
        ilvl:SetJustifyH("LEFT")

        track:SetPoint("LEFT", ilvl, "RIGHT", GAP, 0)
        track:SetJustifyH("LEFT")
        return
    end

    -- Left-side slots: track then ilvl
    ilvl:SetPoint("RIGHT", slotButton, "LEFT", -10, 0)
    ilvl:SetJustifyH("RIGHT")

    track:SetPoint("RIGHT", ilvl, "LEFT", -GAP, 0)
    track:SetJustifyH("RIGHT")
end

local function EnsureSlotFrame(slotName)
    local btn = _G["Character" .. slotName]
    if not btn then return nil end

    local obj = frames[slotName]
    if not obj then
        obj = CreateSlotText(btn)
        frames[slotName] = obj
        AnchorSlotText(slotName, btn, obj)
    end

    return obj, btn
end

local function ReAnchorAll()
    for _, slotName in ipairs(SLOT_NAMES) do
        local obj, btn = EnsureSlotFrame(slotName)
        if obj and btn then
            AnchorSlotText(slotName, btn, obj)
        end
    end
end

local function IsCharacterFrameVisible()
    return CharacterFrame and CharacterFrame.IsShown and CharacterFrame:IsShown()
end

-- Parse upgrade track text from tooltips (format-dependent).
local UPGRADE_TRACKS = {
    ["Explorer"]   = "E",
    ["Adventurer"] = "A",
    ["Veteran"]    = "V",
    ["Champion"]   = "C",
    ["Hero"]       = "H",
    ["Myth"]       = "M",
    ["Mythic"]     = "M",
}

local ITEM_LEVEL_PATTERN = (ITEM_LEVEL or "Item Level %d"):gsub("%%d", "(%%d+)")

local function StripColorCodes(s)
    if not s then return nil end
    s = s:gsub("|c%x%x%x%x%x%x%x%x", "")
    s = s:gsub("|r", "")
    return s
end

local function ParseItemLevelFromText(text)
    text = StripColorCodes(text)
    if not text or text == "" then return nil end
    local value = text:match(ITEM_LEVEL_PATTERN)
    return value and tonumber(value) or nil
end

local function ParseUpgradeFromText(text)
    text = StripColorCodes(text)
    if not text or text == "" then return nil end
    if (DURABILITY and text:find(DURABILITY)) or text:find("Durability") then return nil end

    for track, short in pairs(UPGRADE_TRACKS) do
        local cur, maxv = text:match(track .. "%D*(%d+)%s*/%s*(%d+)")
        if cur and maxv then
            cur, maxv = tonumber(cur), tonumber(maxv)
            return short .. cur .. "/" .. maxv, (cur and maxv and cur == maxv) or false
        end
    end

    return nil
end

-- Prefer modern tooltip API when available; fall back to GameTooltip.
local function GetUpgrade(slotId)
    if C_TooltipInfo and C_TooltipInfo.GetInventoryItem then
        local tip = C_TooltipInfo.GetInventoryItem("player", slotId)
        if tip and tip.lines then
            for _, line in ipairs(tip.lines) do
                local upg, isMax = ParseUpgradeFromText(line.leftText)
                if not upg then upg, isMax = ParseUpgradeFromText(line.rightText) end
                if upg then return upg, isMax end
            end
        end
        return nil, false
    end

    if not GameTooltip then return nil, false end
    GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
    GameTooltip:SetInventoryItem("player", slotId)

    local numLines = GameTooltip:NumLines() or 0
    for i = 1, numLines do
        local left = _G["GameTooltipTextLeft" .. i]
        local right = _G["GameTooltipTextRight" .. i]

        local upg, isMax = ParseUpgradeFromText(left and left:GetText())
        if not upg then upg, isMax = ParseUpgradeFromText(right and right:GetText()) end

        if upg then
            GameTooltip:Hide()
            return upg, isMax
        end
    end

    GameTooltip:Hide()
    return nil, false
end

local function GetTooltipItemLevel(slotId)
    if C_TooltipInfo and C_TooltipInfo.GetInventoryItem then
        local tip = C_TooltipInfo.GetInventoryItem("player", slotId)
        if tip and tip.lines then
            for _, line in ipairs(tip.lines) do
                local ilvl = ParseItemLevelFromText(line.leftText)
                if not ilvl then ilvl = ParseItemLevelFromText(line.rightText) end
                if ilvl then return ilvl end
            end
        end
        return nil
    end

    if not GameTooltip then return nil end
    GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
    GameTooltip:SetInventoryItem("player", slotId)

    local numLines = GameTooltip:NumLines() or 0
    for i = 1, numLines do
        local left = _G["GameTooltipTextLeft" .. i]
        local right = _G["GameTooltipTextRight" .. i]

        local ilvl = ParseItemLevelFromText(left and left:GetText())
        if not ilvl then ilvl = ParseItemLevelFromText(right and right:GetText()) end

        if ilvl then
            GameTooltip:Hide()
            return ilvl
        end
    end

    GameTooltip:Hide()
    return nil
end

-- Update displayed values and defer if combat restrictions block changes.
local function ApplyTrackColorIfChanged(obj, upg, isMax)
    local colorKey
    local color

    if isMax and upg and upg:match("^M") then
        colorKey = "max_myth"
        color = TRACK_PINK
    elseif isMax then
        colorKey = "max"
        color = TRACK_PURPLE
    else
        colorKey = "default"
        color = TRACK_ORANGE
    end

    if obj.lastTrackColorKey == colorKey then return end
    obj.lastTrackColorKey = colorKey
    obj.track:SetTextColor(unpack(color))
end

local function UpdateSlot(slotName)
    local obj = EnsureSlotFrame(slotName)
    if not obj then return end

    local slotId = slotIds[slotName]
    if not slotId then return end

    local link = GetInventoryItemLink("player", slotId)
    if not link then
        obj.ilvl:Hide()
        obj.track:Hide()
        obj.lastTrackColorKey = nil
        return
    end

    if InCombatLockdown and InCombatLockdown() then
        needsRefresh = true
        return
    end

    local ilvl = GetDetailedItemLevelInfo(link)
    if not ilvl then
        obj.ilvl:Hide()
        obj.track:Hide()
        obj.lastTrackColorKey = nil
        return
    end

    obj.ilvl:SetTextColor(unpack(ILVL_COLOR))
    obj.ilvl:SetText(tostring(ilvl))
    obj.ilvl:Show()

    -- Only scan tooltip for upgrade track when the character frame is visible.
    local doTrackScan = IsCharacterFrameVisible()
    if not doTrackScan then
        obj.track:Hide()
        obj.lastTrackColorKey = nil
        return
    end

    local upg, isMax = GetUpgrade(slotId)
    if upg then
        obj.track:SetText(upg)
        ApplyTrackColorIfChanged(obj, upg, isMax)
        obj.track:Show()
    else
        obj.track:Hide()
        obj.lastTrackColorKey = nil
        local tooltipIlvl = GetTooltipItemLevel(slotId)
        if tooltipIlvl then
            obj.ilvl:SetText(tostring(tooltipIlvl))
        end
    end
end

local function UpdateAll()
    for _, s in ipairs(SLOT_NAMES) do
        UpdateSlot(s)
    end
end

local function RequestUpdate()
    if pendingUpdate then return end
    pendingUpdate = true
    C_Timer.After(0, function()
        pendingUpdate = false
        if InCombatLockdown and InCombatLockdown() then
            needsRefresh = true
            return
        end
        if not IsCharacterFrameVisible() then
            needsRefresh = true
            return
        end
        UpdateAll()
    end)
end

-- Frame show handler keeps anchors stable and refreshes text.
local function OnShow()
    ReAnchorAll()
    RequestUpdate()
    C_Timer.After(0, ClearModelFrameBackgroundTextures)
    C_Timer.After(0.05, ClearModelFrameBackgroundTextures)
end

f:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" and ... == ADDON_NAME then
        if characterSheetInitialized then
            return
        end
        characterSheetInitialized = true

        for _, slotName in ipairs(SLOT_NAMES) do
            slotIds[slotName] = GetInventorySlotInfo(slotName)
        end

        if CharacterFrame then
            CharacterFrame:HookScript("OnShow", OnShow)
        end

        C_Timer.After(0, ClearModelFrameBackgroundTextures)
        C_Timer.After(0.05, ClearModelFrameBackgroundTextures)

	        SetupGearFlyout()
	        RequestUpdate()

	    elseif event == "ADDON_LOADED" and ... == "Baganator" then
	        RegisterBaganatorCornerWidget()

	    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
	        if InCombatLockdown and InCombatLockdown() then
	            needsRefresh = true
        elseif IsCharacterFrameVisible() then
            RequestUpdate()
        else
            needsRefresh = true
        end

    elseif event == "PLAYER_REGEN_ENABLED" then
        if needsRefresh then
            needsRefresh = false
            RequestUpdate()
        end
    elseif event == "PLAYER_LOGIN" then
        SetGearSlot()
    end
end)

f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("PLAYER_LOGIN")

-- The module is enabled while WhatevrOCD's ADDON_LOADED event is already being
-- dispatched, so initialize the character-sheet portion explicitly.
f:GetScript("OnEvent")(f, "ADDON_LOADED", ADDON_NAME)

-- Turning global string into pattern to match
local patternUpgradeLevel = ITEM_UPGRADE_TOOLTIP_FORMAT_STRING -- ITEM_UPGRADE_FRAME_CURRENT_UPGRADE_FORMAT_STRING also works
patternUpgradeLevel = patternUpgradeLevel:gsub("%%s", ")(.*)(")
patternUpgradeLevel = patternUpgradeLevel:gsub("%%d", "[0-9]+")
patternUpgradeLevel = "(" .. patternUpgradeLevel .. ")"

local SQUISH_CURVE_ID = 92181;

local function GetPostSquishItemLevel(preSquishItemLevel)
	return C_CurveUtil.EvaluateGameCurve(SQUISH_CURVE_ID, preSquishItemLevel);
end

local patternIlvl = ITEM_LEVEL

-- Apostr-off (because the french are weird)
patternIlvl = patternIlvl:gsub("'", ".");
patternIlvl = patternIlvl:gsub("’", ".");

patternIlvl = "^" .. patternIlvl:gsub("%%d", "([0-9]+)") .. "$" -- Our actual proper pattern matching.
--patternIlvl = "^" .. patternIlvl:gsub("%%1%$d", "([0-9]+)") .. "$" -- This was the old code for Russian

local categoryEnum = {
	Explorer = 970,
	Adventurer = 971,
	Veteran = 972,
	Champion = 973,
	Hero = 974,
	Myth = 978, -- 10.1.5
	Awakened = 998,
};

-- C_SeasonInfo.GetCurrentDisplaySeasonID()
local SeasonData = {
	--[30] = { -- TWW s3 (pre-prepatch)
	--	[categoryEnum.Explorer] = 642,
	--	[categoryEnum.Adventurer] = 655,
	--	[categoryEnum.Veteran] = 668,
	--	[categoryEnum.Champion] = 681,
	--	[categoryEnum.Hero] = 694,
	--	[categoryEnum.Myth] = 707,
	--},
	[30] = { -- TWW s3 prepatch 98, 102, 108, 121, 134, 147
		[categoryEnum.Explorer] = 98,
		[categoryEnum.Adventurer] = 102,
		[categoryEnum.Veteran] = 108,
		[categoryEnum.Champion] = 121,
		[categoryEnum.Hero] = 134,
		[categoryEnum.Myth] = 147,
	},
	[34] = { -- Midnight s1
		[categoryEnum.Explorer] = 207, -- no longer used?
		[categoryEnum.Adventurer] = 220,
		[categoryEnum.Veteran] = 233,
		[categoryEnum.Champion] = 246,
		[categoryEnum.Hero] = 259,
		[categoryEnum.Myth] = 272,
	},
};

-- Item category data
local categoryDataTab = {
	[categoryEnum.Explorer] = {englishName = "Explorer", minLevel = 207},
	[categoryEnum.Adventurer] = {englishName = "Adventurer", minLevel = 220},
	[categoryEnum.Veteran] = {englishName = "Veteran", minLevel = 233},
	[categoryEnum.Champion] = {englishName = "Champion", minLevel = 246},
	[categoryEnum.Hero] = {englishName = "Hero", minLevel = 259},
	[categoryEnum.Myth] = {englishName = "Myth", minLevel = 272},
	[categoryEnum.Awakened] = {englishName = "Awakened", minLevel = 493}, -- update later maybe, for now this is OLD
};

local function UpdateSeasonData()
	local currentSeasonID = C_SeasonInfo.GetCurrentDisplaySeasonID()

	if currentSeasonID and SeasonData[currentSeasonID] then
		local currentSeasonData = SeasonData[currentSeasonID]

		for trackID, minLevel in pairs(currentSeasonData) do
			if categoryDataTab[trackID] then
				categoryDataTab[trackID].minLevel = minLevel
			end
		end
	end
end

local categoryThemesCount = {
	[categoryEnum.Explorer] = 1,
	[categoryEnum.Adventurer] = 1,
	[categoryEnum.Veteran] = 1,
	[categoryEnum.Champion] = 1,
	[categoryEnum.Hero] = 1,
	[categoryEnum.Myth] = 1,
	[categoryEnum.Awakened] = 1,
};

local categoryIconThemes = {
	[categoryEnum.Explorer] = {
		["Default"] = {index = 1, name = "Default", icon = "|A:Professions-ChatIcon-Quality-Tier1:%d:%d|a"},
	},
	[categoryEnum.Adventurer] = {
		["Default"] = {index = 1, name = "Default", icon = "|A:Professions-ChatIcon-Quality-Tier2:%d:%d|a"},
	},
	[categoryEnum.Veteran] = {
		["Default"] = {index = 1, name = "Default", icon = "|A:Professions-ChatIcon-Quality-Tier3:%d:%d|a"},
	},
	[categoryEnum.Champion] = {
		["Default"] = {index = 1, name = "Default", icon = "|A:Professions-ChatIcon-Quality-Tier4:%d:%d|a"},
	},
	[categoryEnum.Hero] = {
		["Default"] = {index = 1, name = "Default", icon = "|A:Professions-ChatIcon-Quality-Tier5:%d:%d|a"},
	},
	[categoryEnum.Myth] = {
		["Default"] = {index = 1, name = "Default", icon = "|TInterface\\AddOns\\WhatevrOCD\\Textures\\qualityicons.blp:%d:%d:0:0:128:128:86:122:42:78|t"}, -- Thanks to Peterodox for supplying this new texture!
	},
	[categoryEnum.Awakened] = {
		["Default"] = {index = 1, name = "Default", icon = "|A:ui-ej-icon-empoweredraid-large:%d:%d|a"}
	},
};

local function GetIconForTrack(trackID, size)
	local categoryData = categoryDataTab[trackID]
	if not categoryData then
		return ""
	end

	local iconThemes = categoryIconThemes[trackID]
	if not iconThemes then
		return ""
	end

	local iconTheme = IUQI_DB and IUQI_DB[categoryData.englishName .. "Theme"] or nil;
	local themeData = (iconTheme and iconThemes[iconTheme]) or iconThemes["Default"]
	if not themeData or not themeData.icon then
		return ""
	end

	local iconString = themeData.icon

	return iconString:format(size, size)
end

local function GetIconForLink(itemLink, iconSize)
	if not itemLink then return end

	local itemUpgradeData = C_Item.GetItemUpgradeInfo(itemLink)
	if not itemUpgradeData or not itemUpgradeData.trackStringID then return end

	return GetIconForTrack(itemUpgradeData.trackStringID, iconSize);
end

-- TOOLTIP ICON

local function SearchAndReplaceTooltipLine(tooltip)
	local _, itemLink = TooltipUtil.GetDisplayedItem(tooltip)
	if not itemLink then return end

	local itemUpgradeData = C_Item.GetItemUpgradeInfo(itemLink)
	if not itemUpgradeData then return end

	local categoryData = categoryDataTab[itemUpgradeData.trackStringID]
	if not categoryData then return end -- Invalid/non-existent category

	-- Editing the ilvl line
	for i = 1, tooltip:NumLines() do
		local line = _G[tooltip:GetName().."TextLeft"..i]
		local text
		if line then
			text = line:GetText()
		end

		if text then
			-- Checking if ilvl line and retrieving the ilvl value
			local ilvl = tonumber(text:match(patternIlvl));
			if ilvl then
				-- Checking if the ilvl is in the right range (otherwise it's a previous season item)
				local itemMinLevel = categoryData.minLevel
				if ilvl >= itemMinLevel then
					-- Not showing ilvl range on a max upgraded item
					local itemMaxLevel = GetPostSquishItemLevel(itemUpgradeData.maxItemLevel)

					if ilvl < itemMaxLevel and itemMaxLevel > itemMinLevel then -- sometimes itemMaxLevel is 0 (??????????)
						text = text .. "/" .. itemMaxLevel

						line:SetText(text)
						line:Show()
					end
				end
			elseif text:match(patternUpgradeLevel) then
				-- Ilvl line is always above the upgrade line, so this order works
				text = text:gsub(patternUpgradeLevel, "%1" .. GetIconForTrack(itemUpgradeData.trackStringID, 20) .. " %2%3")

				line:SetText(text)
				line:Show()

				-- We can break, no more relevant lines
				break
			end
		end
	end
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip)
	-- Searching the line
	SearchAndReplaceTooltipLine(tooltip)
end);

-- CHARACTER FRAME ICON

local inventoryItemSlotsList = {
	[INVSLOT_HEAD] = { slotButton = CharacterHeadSlot },
	[INVSLOT_NECK] = { slotButton = CharacterNeckSlot },
	[INVSLOT_SHOULDER] = { slotButton = CharacterShoulderSlot },
	[INVSLOT_CHEST] = { slotButton = CharacterChestSlot },
	[INVSLOT_WRIST] = { slotButton = CharacterWristSlot },
	[INVSLOT_BACK] = { slotButton = CharacterBackSlot },

	[INVSLOT_WAIST] = { slotButton = CharacterWaistSlot },
	[INVSLOT_LEGS] = { slotButton = CharacterLegsSlot },
	[INVSLOT_FEET] = { slotButton = CharacterFeetSlot },
	[INVSLOT_HAND] = { slotButton = CharacterHandsSlot },
	[INVSLOT_FINGER1] = { slotButton = CharacterFinger0Slot },
	[INVSLOT_FINGER2] = { slotButton = CharacterFinger1Slot },
	[INVSLOT_TRINKET1] = { slotButton = CharacterTrinket0Slot },
	[INVSLOT_TRINKET2] = { slotButton = CharacterTrinket1Slot },

	[INVSLOT_MAINHAND] = { slotButton = CharacterMainHandSlot },
	[INVSLOT_OFFHAND] = { slotButton = CharacterSecondaryHandSlot },
};

local SETTINGS_PREFIX = "WCS_IUQI_"
local CHARACTER_ICON_SIZE = 18
local BAG_ICON_SIZE = 12

local ICON_LOCATION_POINTS = {
	[1] = {"TOPLEFT", "TOPLEFT", -3, 2},
	[2] = {"TOP", "TOP", 0, 2},
	[3] = {"TOPRIGHT", "TOPRIGHT", 3, 2},
	[4] = {"LEFT", "LEFT", -3, 0},
	[5] = {"CENTER", "CENTER", 0, 0},
	[6] = {"RIGHT", "RIGHT", 3, 0},
	[7] = {"BOTTOMLEFT", "BOTTOMLEFT", -3, -2},
	[8] = {"BOTTOM", "BOTTOM", 0, -2},
	[9] = {"BOTTOMRIGHT", "BOTTOMRIGHT", 3, -2},
}

local function IconLocation(frame,relativeTo)
	if not IUQI_DB then
		frame:SetPoint("TOPLEFT", relativeTo, "TOPLEFT", -3, 2)
		return
	end

	if IUQI_DB.iconLocation == 10 then
		frame:ClearAllPoints();
		return
	end

	local XVar = 1
	local YVar = 1

	if IUQI_DB.iconOffsetX then
		XVar = IUQI_DB.iconOffsetX
	end
	if IUQI_DB.iconOffsetY then
		YVar = IUQI_DB.iconOffsetY
	end

	local pointData = ICON_LOCATION_POINTS[IUQI_DB.iconLocation] or ICON_LOCATION_POINTS[1]

	frame:ClearAllPoints();
	frame:SetPoint(pointData[1], relativeTo, pointData[2], pointData[3] * XVar, pointData[4] * YVar);
end

local function UpdateIcon(iconButton, itemLink, iconSize)
	if not iconButton then return end

	if not iconButton.IUQI_iconFrame then
		iconButton.IUQI_iconFrame = iconButton:CreateFontString(nil, "OVERLAY", "GameTooltipText")
	end

	IconLocation(iconButton.IUQI_iconFrame,iconButton)

	local iconString = GetIconForLink(itemLink, iconSize or BAG_ICON_SIZE)

	if iconString then
		iconButton.IUQI_iconFrame:SetText(iconString)
	else
		iconButton.IUQI_iconFrame:SetText("")
	end
end

-- CONTAINERS

-- Updates a single slot's upgrade frame
local function UpdateInventory(slotIndex)
	local inventoryItemSlot = inventoryItemSlotsList[slotIndex]
	if not inventoryItemSlot then return end

	local itemLink = GetInventoryItemLink("player", slotIndex)
	UpdateIcon(inventoryItemSlot.slotButton, itemLink, CHARACTER_ICON_SIZE)
end

local function GetContainerButtonItemLink(itemButton)
	if not itemButton then return nil end

	if itemButton.GetBagID and itemButton.GetID then
		local bagID = itemButton:GetBagID()
		local slotIndex = itemButton:GetID()
		if bagID ~= nil and slotIndex ~= nil then
			return C_Container.GetContainerItemLink(bagID, slotIndex)
		end
	end

	if itemButton.GetItemLocation and C_Item and C_Item.GetItemLink then
		local itemLocation = itemButton:GetItemLocation()
		if itemLocation and C_Item.DoesItemExist and C_Item.DoesItemExist(itemLocation) then
			return C_Item.GetItemLink(itemLocation)
		end
	end

	return nil
end

-- Update a bag/bank frame
local function UpdateContainerFrame(containerFrame)
	if not containerFrame then return end

	for _, itemButton in containerFrame:EnumerateValidItems() do
		local itemLink = GetContainerButtonItemLink(itemButton)
		UpdateIcon(itemButton, itemLink)
	end
end

local function UpdateContainerSlot(containerFrame, slotIndex)
	if not containerFrame or not slotIndex then return end

	for _, itemButton in containerFrame:EnumerateValidItems() do
		if itemButton:GetID() == slotIndex then
			local itemLink = GetContainerButtonItemLink(itemButton)
			UpdateIcon(itemButton, itemLink)
			break
		end
	end
end

local function RefreshOpenContainerFrames()
	for bagID = 0, 12 do
		local containerFrame = ContainerFrameUtil_GetShownFrameForID(bagID)
		if containerFrame then
			UpdateContainerFrame(containerFrame)
		end
	end
end

local function IsBaganatorLoaded()
	return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Baganator")
end

local BAGANATOR_WIDGET_ID = "whatevr_char_sheet_upgrade_icons"
local baganatorWidgetRegistered = false

local function RefreshBaganatorItemButtons()
	if not (IsBaganatorLoaded() and Baganator and Baganator.API and Baganator.API.RequestItemButtonsRefresh) then
		return
	end

	if Baganator.API.IsCornerWidgetActive and not Baganator.API.IsCornerWidgetActive(BAGANATOR_WIDGET_ID) then
		return
	end

	if Baganator.Constants and Baganator.Constants.RefreshReason and Baganator.Constants.RefreshReason.ItemWidgets then
		Baganator.API.RequestItemButtonsRefresh({Baganator.Constants.RefreshReason.ItemWidgets})
	else
		Baganator.API.RequestItemButtonsRefresh()
	end
end

RegisterBaganatorCornerWidget = function()
	if baganatorWidgetRegistered then
		return
	end

	if not (IsBaganatorLoaded() and Baganator and Baganator.API and Baganator.API.RegisterCornerWidget) then
		return
	end

	Baganator.API.RegisterCornerWidget("Whatevr Upgrade Icons", BAGANATOR_WIDGET_ID, function(iconText, details)
		if not details.itemLink then
			return false
		end

		if details.itemID and C_Item and C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(details.itemID) then
			return nil
		end

		local icon = GetIconForLink(details.itemLink, BAG_ICON_SIZE)
		if icon then
			iconText:SetText(icon)
			return true
		end

		iconText:SetText("")
		return false
	end, function(itemButton)
		local text = itemButton:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
		text:SetTextScale(1.35)
		text.padding = -2
		return text
	end, {corner = "top_left", priority = 1})

	baganatorWidgetRegistered = true
	RefreshBaganatorItemButtons()
end

local function UpdateBankSlot(itemButton)
	local itemLink = C_Container.GetContainerItemLink(itemButton:GetBankTabID(), itemButton:GetContainerSlotID())
	UpdateIcon(itemButton, itemLink)
end

-- Update equipment flyout frame (the buttons showing when Alt-hovering a gear slot)
local function UpdateEquipmentFlyoutFrames(self)
	for _, iconButton in ipairs(self.buttons) do
		if iconButton and iconButton.location then
			-- Retrieve the link from the bag slot or inventory slot (depending on item location)
			local itemLocation = iconButton.location
			if type(itemLocation) ~= "table" then
				local locationData = EquipmentManager_GetLocationData(itemLocation)
				if locationData then
					local player, bank, bags, slot, bag = locationData.isPlayer, locationData.isBank, locationData.isBags, locationData.slot, locationData.bag
					
					local itemLink;
					if bags then
						-- Item in player/bank bags (must be first as player or bank will also be true)
						itemLink = C_Container.GetContainerItemLink(bag, slot)
					elseif player then
						-- Item on player inventory
						itemLink = GetInventoryItemLink("player", slot)
					elseif bank then
						-- Item in bank
						local bankItemButton = _G["BankFrameItem" .. (slot - 63)]; -- idk why it's offset by 63 leave me alone
						if bankItemButton then
							itemLink = C_Container.GetContainerItemLink(bankItemButton:GetBagID(), bankItemButton:GetID())
						end
					end

					UpdateIcon(iconButton, itemLink)
				end
			end
		end
	end
end

-- EVENTS CALLBACKS

-- Updates all slots on login/reload
EventRegistry:RegisterFrameEventAndCallback("PLAYER_ENTERING_WORLD", function(_, slotIndex, isEmpty)
	UpdateSeasonData()

	for slotIndex = 1, 17 do
		UpdateInventory(slotIndex)
	end

	-- Update bag slots when something changes inside it (moving items around)
	-- NOTE: Registering it here rather than immediately, as it seems to taint half the UI if triggered too early...
	EventRegistry:RegisterFrameEventAndCallback("BAG_UPDATE", function(_, bagIndex, slotIndex)
		if bagIndex < 13 then
			local containerFrame = ContainerFrameUtil_GetShownFrameForID(bagIndex)
			if slotIndex then
				UpdateContainerSlot(containerFrame, slotIndex)
			else
				UpdateContainerFrame(containerFrame)
			end
		end
	end)

	EventRegistry:RegisterFrameEventAndCallback("BAG_UPDATE_DELAYED", function()
		RefreshOpenContainerFrames()
	end)
end)

-- Update slots when opening the frame
EventRegistry:RegisterCallback("CharacterFrame.Show", function(_, slotIndex, isEmpty)
	for slotIndex = 1, 17 do
		UpdateInventory(slotIndex)
	end	
end)

-- Update a slot when gear changes
EventRegistry:RegisterFrameEventAndCallback("PLAYER_EQUIPMENT_CHANGED", function(_, slotIndex, isEmpty)
	UpdateInventory(slotIndex)
end)

-- Update bag slots when opening the bag frame
EventRegistry:RegisterCallback("ContainerFrame.OpenBag", function()
	C_Timer.After(0, RefreshOpenContainerFrames)
end)

-- Update bank slot when it is refreshed
hooksecurefunc(BankPanelItemButtonMixin, "Refresh", function(self) UpdateBankSlot(self) end)

-- Update loot frame when opened
EventRegistry:RegisterFrameEventAndCallback("LOOT_OPENED", function()
	for slotIndex = 1, GetNumLootItems() do
		-- Find loot element in the scrollbox
		local lootElement = LootFrame.ScrollBox:FindFrameByPredicate(function(frame)
			return frame:GetSlotIndex() == slotIndex
		end)

		-- Update it
		if lootElement then
			local iconButton = lootElement.Item
			local itemLink = GetLootSlotLink(slotIndex)
			UpdateIcon(iconButton, itemLink)
		end
	end
end)

-- Update equipment flyout frame when displaying it
EquipmentFlyoutFrame:HookScript("OnShow", UpdateEquipmentFlyoutFrames)
-- Update equipment flyout frame when it gets updated (gear changed)
EquipmentFlyoutFrame:HookScript("OnEvent", UpdateEquipmentFlyoutFrames)


-- SavedVariables Defaults
local defaultsTable = {
	iconLocation = 1,
	iconOffsetX = 1,
	iconOffsetY = 1,
};

local function RegisterThemeIcon(trackID, themeKey, themeName, trackIcon)
	assert(themeKey ~= nil and strtrim(themeKey) ~= "", "Theme key can't be nil")
	assert(themeName ~= nil and strtrim(themeName) ~= "", "Theme name can't be nil")
	assert(categoryIconThemes[trackID][themeKey] == nil, "Theme key already exists for " .. categoryDataTab[trackID].englishName)
	categoryThemesCount[trackID] = categoryThemesCount[trackID] + 1;
	categoryIconThemes[trackID][themeKey] = {index = categoryThemesCount[trackID], name = themeName, icon = trackIcon}
end

local function RefreshAll()
	-- Refresh inventory
	for slotIndex = 1, 17 do
		UpdateInventory(slotIndex);
	end
	-- Refresh bags
	for bagID = 0, 12 do
		local containerFrame = ContainerFrameUtil_GetShownFrameForID(bagID);
		if containerFrame then
			UpdateContainerFrame(containerFrame);
		end
	end
	-- Refresh equipment flyout if shown
	if EquipmentFlyoutFrame:IsShown() then
		UpdateEquipmentFlyoutFrames(EquipmentFlyoutFrame);
	end
	RefreshBaganatorItemButtons()
end

local function OnAddonLoaded()
	RegisterBaganatorCornerWidget()

	do
		WhatevrOCDDB.characterSheet = type(WhatevrOCDDB.characterSheet) == "table" and WhatevrOCDDB.characterSheet or {}
		IUQI_DB = WhatevrOCDDB.characterSheet
		for key, value in pairs(defaultsTable) do
			if IUQI_DB[key] == nil then
				IUQI_DB[key] = value
			end
		end

		---------------------------------------------------------------------------------------------------------------------------------
		---------------------------------------------------------------------------------------------------------------------------------
		---------------------------------------------------------------------------------------------------------------------------------

			local rootCategory = core and core.GetRootCategory and core:GetRootCategory() or nil
			if not rootCategory or not Settings or not Settings.RegisterVerticalLayoutSubcategory then
				return
			end
			local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Character Sheet")
		--local subcategory, layout2 = Settings.RegisterVerticalLayoutSubcategory(category, "my very own subcategory")

		local function AddHeader(text)
			if SettingsPanel and SettingsPanel.GetLayout and type(CreateSettingsListSectionHeaderInitializer) == "function" then
				SettingsPanel:GetLayout(category):AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
			end
		end

			local CreateDropdown = Settings.CreateDropdown or Settings.CreateDropDown

			local function RegisterSetting(variableKey, defaultValue, name)
				local uniqueVariable = SETTINGS_PREFIX .. variableKey; -- settings IDs must be unique across addons

				local setting;
				setting = Settings.RegisterAddOnSetting(category, uniqueVariable, variableKey, IUQI_DB, type(defaultValue), name, defaultValue);

			setting:SetValue(IUQI_DB[variableKey]);

			return setting;
		end

		-- THEME SETTINGS

		local function CreateThemeSettingDropdown(trackID, trackName)
			local variable = trackName .. "Theme"
			local defaultValue = "Default"
			local name = string.format("%s Icon", trackName)
			local tooltip = string.format("Icon that appears on %s items and tooltips.", trackName)

			local function GetOptions()
				local container = Settings.CreateControlTextContainer()
				
				local themes = {}
				for key, theme in pairs(categoryIconThemes[trackID]) do
					table.insert(themes, {key = key, name = theme.name, index = theme.index, icon = theme.icon})
				end

				-- keep the Default option to the top
				table.sort(themes, function(a, b)
					return a.index < b.index
				end)

				for _, theme in ipairs(themes) do
					container:Add(theme.key, theme.icon:format(16, 16) .. " " .. theme.name)
				end

				return container:GetData()
				end

				local setting = RegisterSetting(variable, defaultValue, name);
				Settings.SetOnValueChangedCallback(SETTINGS_PREFIX .. variable, RefreshAll);
				CreateDropdown(category, setting, GetOptions, tooltip)
			end

		AddHeader("Rarity Icons")
		CreateThemeSettingDropdown(categoryEnum.Explorer, "Explorer")
		CreateThemeSettingDropdown(categoryEnum.Adventurer, "Adventurer")
		CreateThemeSettingDropdown(categoryEnum.Veteran, "Veteran")
		CreateThemeSettingDropdown(categoryEnum.Champion, "Champion")
		CreateThemeSettingDropdown(categoryEnum.Hero, "Hero")
		CreateThemeSettingDropdown(categoryEnum.Myth, "Myth")

		AddHeader("Permanent Changes")
		if core and type(core.AddSettingsSummary) == "function" then
			core:AddSettingsSummary(
				category,
				"- Displays item levels and abbreviated upgrade tracks beside equipped items.\n"
					.. "- Adds upgrade-track and maximum item-level details to item tooltips.\n"
					.. "- Keeps equipment flyout buttons visible and removes the character model background artwork."
			)
		end

		Settings.RegisterAddOnCategory(category)

		---------------------------------------------------------------------------------------------------------------------------------
		---------------------------------------------------------------------------------------------------------------------------------
	end
end

OnAddonLoaded()

RegisterThemeIcon(categoryEnum.Explorer, "Adventurer", "Adventurer", "|A:Professions-ChatIcon-Quality-Tier2:%d:%d|a");
RegisterThemeIcon(categoryEnum.Explorer, "Veteran", "Veteran", "|A:Professions-ChatIcon-Quality-Tier3:%d:%d|a");
RegisterThemeIcon(categoryEnum.Explorer, "Champion", "Champion", "|A:Professions-ChatIcon-Quality-Tier4:%d:%d|a");
RegisterThemeIcon(categoryEnum.Explorer, "Hero", "Hero", "|A:Professions-ChatIcon-Quality-Tier5:%d:%d|a");
RegisterThemeIcon(categoryEnum.Explorer, "Myth", "Myth", "|TInterface\\AddOns\\WhatevrOCD\\Textures\\qualityicons.blp:%d:%d:0:0:128:128:86:122:42:78|t");

RegisterThemeIcon(categoryEnum.Adventurer, "Explorer", "Explorer", "|A:Professions-ChatIcon-Quality-Tier1:%d:%d|a");
RegisterThemeIcon(categoryEnum.Adventurer, "Veteran", "Veteran", "|A:Professions-ChatIcon-Quality-Tier3:%d:%d|a");
RegisterThemeIcon(categoryEnum.Adventurer, "Champion", "Champion", "|A:Professions-ChatIcon-Quality-Tier4:%d:%d|a");
RegisterThemeIcon(categoryEnum.Adventurer, "Hero", "Hero", "|A:Professions-ChatIcon-Quality-Tier5:%d:%d|a");
RegisterThemeIcon(categoryEnum.Adventurer, "Myth", "Myth", "|TInterface\\AddOns\\WhatevrOCD\\Textures\\qualityicons.blp:%d:%d:0:0:128:128:86:122:42:78|t");

RegisterThemeIcon(categoryEnum.Veteran, "Explorer", "Explorer", "|A:Professions-ChatIcon-Quality-Tier1:%d:%d|a");
RegisterThemeIcon(categoryEnum.Veteran, "Adventurer", "Adventurer", "|A:Professions-ChatIcon-Quality-Tier2:%d:%d|a");
RegisterThemeIcon(categoryEnum.Veteran, "Champion", "Champion", "|A:Professions-ChatIcon-Quality-Tier4:%d:%d|a");
RegisterThemeIcon(categoryEnum.Veteran, "Hero", "Hero", "|A:Professions-ChatIcon-Quality-Tier5:%d:%d|a");
RegisterThemeIcon(categoryEnum.Veteran, "Myth", "Myth", "|TInterface\\AddOns\\WhatevrOCD\\Textures\\qualityicons.blp:%d:%d:0:0:128:128:86:122:42:78|t");

RegisterThemeIcon(categoryEnum.Champion, "Explorer", "Explorer", "|A:Professions-ChatIcon-Quality-Tier1:%d:%d|a");
RegisterThemeIcon(categoryEnum.Champion, "Adventurer", "Adventurer", "|A:Professions-ChatIcon-Quality-Tier2:%d:%d|a");
RegisterThemeIcon(categoryEnum.Champion, "Veteran", "Veteran", "|A:Professions-ChatIcon-Quality-Tier3:%d:%d|a");
RegisterThemeIcon(categoryEnum.Champion, "Hero", "Hero", "|A:Professions-ChatIcon-Quality-Tier5:%d:%d|a");
RegisterThemeIcon(categoryEnum.Champion, "Myth", "Myth", "|TInterface\\AddOns\\WhatevrOCD\\Textures\\qualityicons.blp:%d:%d:0:0:128:128:86:122:42:78|t");

RegisterThemeIcon(categoryEnum.Hero, "Explorer", "Explorer", "|A:Professions-ChatIcon-Quality-Tier1:%d:%d|a");
RegisterThemeIcon(categoryEnum.Hero, "Adventurer", "Adventurer", "|A:Professions-ChatIcon-Quality-Tier2:%d:%d|a");
RegisterThemeIcon(categoryEnum.Hero, "Veteran", "Veteran", "|A:Professions-ChatIcon-Quality-Tier3:%d:%d|a");
RegisterThemeIcon(categoryEnum.Hero, "Champion", "Champion", "|A:Professions-ChatIcon-Quality-Tier4:%d:%d|a");
RegisterThemeIcon(categoryEnum.Hero, "Myth", "Myth", "|TInterface\\AddOns\\WhatevrOCD\\Textures\\qualityicons.blp:%d:%d:0:0:128:128:86:122:42:78|t");

RegisterThemeIcon(categoryEnum.Myth, "Explorer", "Explorer", "|A:Professions-ChatIcon-Quality-Tier1:%d:%d|a");
RegisterThemeIcon(categoryEnum.Myth, "Adventurer", "Adventurer", "|A:Professions-ChatIcon-Quality-Tier2:%d:%d|a");
RegisterThemeIcon(categoryEnum.Myth, "Veteran", "Veteran", "|A:Professions-ChatIcon-Quality-Tier3:%d:%d|a");
RegisterThemeIcon(categoryEnum.Myth, "Champion", "Champion", "|A:Professions-ChatIcon-Quality-Tier4:%d:%d|a");
RegisterThemeIcon(categoryEnum.Myth, "Hero", "Hero", "|A:Professions-ChatIcon-Quality-Tier5:%d:%d|a");

---------------------------------------------------------------------------------------------------------------------------------
---------------------------------------------------------------------------------------------------------------------------------

IUQI_API = {
	-- Enum for easy access to item track ID
	categoryEnum = CopyTable(categoryEnum),

	-- Function to attach the quality icon to a given button based on the item link content
	UpdateIcon = UpdateIcon,

	-- Individual functions to retrieve the quality icon text and apply icon location and scale to a frame if UpdateIcon doesn't suit the needs
	GetIconForLink = GetIconForLink,
	GetIconForTrack = GetIconForTrack,
	IconLocation = IconLocation,
	IconScale = IconScale,

	-- Refresh functions
	UpdateInventory = UpdateInventory,
	UpdateContainerFrame = UpdateContainerFrame,
	UpdateBankSlot = UpdateBankSlot,
	UpdateEquipmentFlyoutFrames = UpdateEquipmentFlyoutFrames,

	-- Function to add new icon options
	-- Example usage: IUQI_API.RegisterThemeIcon(IUQI_API.categoryEnum.Explorer, "MyThemeKey", "MyThemeName", "|A:Professions-ChatIcon-Quality-Tier1:%d:%d|a");
	-- Theme name can be localized (as it appears on the dropdown) but key is used for identifying current selected theme and SHOULD remain locale-agnostic
	-- Size MUST be %d in the texture/atlas string for formatting
	RegisterThemeIcon = RegisterThemeIcon,

	-- Utility for addons to refresh everything
	RefreshAll = RefreshAll,
};
end

if core and type(core.RegisterModule) == "function" then
    core:RegisterModule(module.id, module)
else
    local startup = CreateFrame("Frame")
    startup:RegisterEvent("ADDON_LOADED")
    startup:SetScript("OnEvent", function(_, _, loadedAddon)
        if loadedAddon == addonName then
            module:OnEnable()
        end
    end)
end
