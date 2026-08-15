local addonName, core = ...

-- Pet Reminder is adapted from Class Pet Watcher 3.1 by Ckraigfriend.
local petReminderDB
local icon
local text
local UpdatePetStatus
local SetStaticText

local SHOW_ICON = true
local CLICKABLE_ICON = false
local PASSIVE_ALERT = true
local HIDE_IN_NEIGHBORHOOD = true
local ICON_SIZE = 54
local TEXT_SIZE = 32
local TEXT_FONT = "Fonts\\FRIZQT__.TTF"
local TEXT_FONT_FLAGS = "OUTLINE"
local DEFAULT_ONLY_IN_INSTANCES = false
local DEFAULT_HIDE_WHEN_RESTED = false

local function ensureDB()
    WhatevrOCDDB = WhatevrOCDDB or {}
    WhatevrOCDDB.petReminder = WhatevrOCDDB.petReminder or {}
    petReminderDB = WhatevrOCDDB.petReminder
    if type(petReminderDB.onlyInInstance) ~= "boolean" then
        petReminderDB.onlyInInstance = DEFAULT_ONLY_IN_INSTANCES
    end
    if type(petReminderDB.hideWhenRested) ~= "boolean" then
        petReminderDB.hideWhenRested = DEFAULT_HIDE_WHEN_RESTED
    end
    return petReminderDB
end

local function GetSelectedFont()
    return TEXT_FONT
end

local function GetSelectedFontFlags()
    return TEXT_FONT_FLAGS
end

local grimoireText

local function IsSpellKnownSafe(spellID)
    if not spellID then return false end
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        return C_SpellBook.IsSpellKnown(spellID) and true or false
    end
    return false
end

-- Spell name lookup (works on both old and modern WoW API)
local function SafeGetSpellName(spellID)
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellName then
        return C_Spell.GetSpellName(spellID)
    end
    if GetSpellInfo then
        return GetSpellInfo(spellID)
    end
    return nil
end

-- Felguard-specific spell IDs (global scope for reuse)
local FELGUARD_ABILITY_IDS = {
    [89751] = true,  -- Felstorm (EN/Global)
    [30213] = true,  -- Legion Strike (EN/Global)
    [89766] = true,  -- Axe Toss (EN/Global)
    [30146] = true,  -- Felguard ability (Korean client)
    [30151] = true,  -- Felguard ability (Korean client, found in error log)
}

-- Felguard NPC IDs (global scope for reuse)
local FELGUARD_NPC_IDS = {
    [17252] = true,
}
-- Localization helper
local function L(key)
    local locale = GetLocale and GetLocale() or "enUS"
    local t = {
        HUNTER_PET_MISSING = {
            deDE = "Jägerbegleiter fehlt!", koKR = "사냥꾼 소환수 없음!", ruRU = "Питомец охотника отсутствует!",
            esES = "¡Falta mascota de cazador!", esMX = "¡Falta mascota de cazador!", frFR = "Familier du chasseur manquant!",
            zhCN = "猎人宠物缺失!", zhTW = "獵人寵物缺失!", itIT = "Famiglio del cacciatore mancante!",
            ptBR = "Mascote do caçador ausente!", enUS = "Hunter Pet Missing!"
        },
        WARLOCK_PET_MISSING = {
            deDE = "Teufelswache fehlt!", koKR = "지옥수호병 없음!", ruRU = "Страж ужаса отсутствует!",
            esES = "¡Falta guardia vil!", esMX = "¡Falta guardia vil!", frFR = "Garde funeste manquant!",
            zhCN = "恶魔卫士缺失!", zhTW = "惡魔守衛缺失!", itIT = "Vilguardia mancante!",
            ptBR = "Guarda Vil ausente!", enUS = "Warlock Pet Missing!"
        },
        DK_PET_MISSING = {
            deDE = "Unheiliges Ghoul fehlt!", koKR = "부정한 구울 없음!", ruRU = "Нечестивый вурдалак отсутствует!",
            esES = "¡Falta necrófago profano!", esMX = "¡Falta necrófago profano!", frFR = "Goule impie manquante!",
            zhCN = "邪恶食尸鬼缺失!", zhTW = "邪惡食屍鬼缺失!", itIT = "Ghoul Empio mancante!",
            ptBR = "Carniçal profano ausente!", enUS = "Unholy Ghoul Missing!"
        },
        MAGE_PET_MISSING = {
            deDE = "Wasserelementar fehlt!", koKR = "물의 정령 없음!", ruRU = "Водный элементаль отсутствует!",
            esES = "¡Falta elemental de agua!", esMX = "¡Falta elemental de agua!", frFR = "Élémentaire d'eau manquant!",
            zhCN = "水元素缺失!", zhTW = "水元素缺失!", itIT = "Elementale d'acqua mancante!",
            ptBR = "Elemental da água ausente!", enUS = "Water Elemental Missing!"
        },
        PET_PASSIVE = {
            deDE = "Begleiter ist auf PASSIV!", koKR = "소환수가 수동 상태입니다!", ruRU = "Питомец в режиме ПАССИВ!",
            esES = "¡Mascota en PASIVO!", esMX = "¡Mascota en PASIVO!", frFR = "Familier en mode PASSIF!",
            zhCN = "宠物处于被动状态!", zhTW = "寵物處於被動狀態!", itIT = "Famiglio impostato su PASSIVO!",
            ptBR = "Mascote está em PASSIVO!", enUS = "Pet is set to PASSIVE!"
        },
        WRONG_PET_FELGUARD = {
            deDE = "FALCHES PET, TEUFELSWACHE BESCHWÖREN!", koKR = "잘못된 소환수, 지옥수호병 소환!",
            ruRU = "НЕВЕРНЫЙ ПИТОМЕЦ, ПРИЗОВИТЕ СТРАЖА УЖАСА!", esES = "MASCOTA INCORRECTA, ¡INVOCA GUARDIA VIL!",
            esMX = "MASCOTA INCORRECTA, ¡INVOCA GUARDIA VIL!", frFR = "MAUVAIS FAMILIER, INVOQUEZ GARDE FUNESTE!",
            zhCN = "错误的宠物，请召唤恶魔卫士!", zhTW = "錯誤的寵物，請召喚惡魔守衛!",
            itIT = "FAMIGLIO ERRATO, EVOCA VILGUARDIA!", ptBR = "MASCOTE ERRADO, EVOQUE O GUARDA VIL!",
            enUS = "WRONG PET SUMM FELGUARD"
        },
    }
    return t[key] and (t[key][locale] or t[key]["enUS"]) or key
end

local function GetNPCID(unit)
    if not issecure() then return nil end
    return UnitCreatureID(unit)
end

local function HasGrimoireOfSacrifice()
    if IsSpellKnownSafe(108503) then return true end
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetNodeIDs then
        local configID = C_ClassTalents.GetActiveConfigID()
        if configID then
            local nodes = C_Traits.GetNodeIDs(configID)
            if nodes then
                for _, nodeID in ipairs(nodes) do
                    local nodeInfo = C_Traits.GetNodeInfo(configID, nodeID)
                    if nodeInfo and nodeInfo.activeEntry and nodeInfo.activeEntry.entryID then
                        local entryInfo = C_Traits.GetEntryInfo(configID, nodeInfo.activeEntry.entryID)
                        if entryInfo and entryInfo.definitionID then
                            if entryInfo.definitionID == 231410 then return true end
                        end
                    end
                end
            end
        end
    end
    return false
end

local onlyInInstance
local hideWhenRested

------------------------------------------------------------
-- Frame (original — NO secure children, no taint)
------------------------------------------------------------
local frame = CreateFrame("Frame", "WhatevrOCDPetReminderFrame", UIParent)
frame:SetSize(45, 145)
frame:SetPoint("CENTER", UIParent, "CENTER", 0, 300)
frame:Hide()

------------------------------------------------------------
-- Clickable Summon Overlay (separate from frame — no taint)
-- Parented to UIParent so it never taints the warning frame.
------------------------------------------------------------
local summonBtn = CreateFrame("Button", "WhatevrOCDPetReminderSummonButton", UIParent, "SecureActionButtonTemplate")
summonBtn:SetSize(54, 54)
-- NO anchor to frame or icon — that would taint frame:Hide() in combat.
-- We position it using screen coords, synced out of combat.
summonBtn:SetPoint("CENTER", UIParent, "CENTER", 0, 320)
summonBtn:RegisterForClicks("AnyUp", "AnyDown")
summonBtn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
summonBtn:SetFrameStrata("HIGH")
summonBtn:Hide()

-- Tooltip
summonBtn:SetScript("OnEnter", function(self)
    if self.tooltipSpell then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tooltipSpell, 1, 1, 1)
        GameTooltip:AddLine("Left-click to cast", 0.5, 0.5, 0.5)
        local _, class = UnitClass("player")
        if class == "WARLOCK" then
            GameTooltip:AddLine("Right-click to choose demon", 0.8, 0.6, 1)
        elseif class == "HUNTER" then
            GameTooltip:AddLine("Right-click to choose pet slot", 0.8, 0.6, 1)
        end
        GameTooltip:Show()
    end
end)
summonBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

------------------------------------------------------------
-- Warlock Demon Flyout
------------------------------------------------------------
local WARLOCK_DEMONS = {
    { spellID = 688,   name = "Summon Imp",         iconID = 136218 },
    { spellID = 697,   name = "Summon Voidwalker",  iconID = 136221 },
    { spellID = 712,   name = "Summon Succubus",    iconID = 136220 },
    { spellID = 713,   name = "Summon Incubus",     iconID = 4352494 },
    { spellID = 691,   name = "Summon Felhunter",   iconID = 136217 },
    { spellID = 30146, name = "Summon Felguard",    iconID = 136216 },
}

local HUNTER_CALL_PETS = {
    { spellID = 883,   name = "Call Pet 1", iconID = 132161 },
    { spellID = 83242, name = "Call Pet 2", iconID = 132161 },
    { spellID = 83243, name = "Call Pet 3", iconID = 132161 },
    { spellID = 83244, name = "Call Pet 4", iconID = 132161 },
    { spellID = 83245, name = "Call Pet 5", iconID = 132161 },
}

local function GetSpellTextureSafe(spellID)
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellTexture then
        return C_Spell.GetSpellTexture(spellID)
    end
    if GetSpellTexture then
        return GetSpellTexture(spellID)
    end
    return nil
end

local function GetHunterSlotFromSpellID(spellID)
    for slot, pet in ipairs(HUNTER_CALL_PETS) do
        if pet.spellID == spellID then
            return slot
        end
    end
    return nil
end

local function GetStablePetInfoSafe(slotIndex)
    if not slotIndex then return nil end
    if not C_StableInfo or not C_StableInfo.GetStablePetInfo then return nil end
    if not issecure() then return nil end
    return C_StableInfo.GetStablePetInfo(slotIndex)
end

local function GetHunterSlotVisualData(spellID)
    local slotIndex = GetHunterSlotFromSpellID(spellID)
    local petInfo = GetStablePetInfoSafe(slotIndex)
    local iconID = (petInfo and petInfo.icon) or GetSpellTextureSafe(spellID) or 132161
    local petName = petInfo and petInfo.name or nil
    return iconID, petName
end

local demonFlyout = CreateFrame("Frame", "WhatevrOCDPetReminderSummonFlyout", UIParent, "BackdropTemplate")
demonFlyout:SetFrameStrata("DIALOG")
demonFlyout:SetBackdrop({
    bgFile   = "Interface/Tooltips/UI-Tooltip-Background",
    edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
demonFlyout:SetBackdropColor(0.1, 0.0, 0.15, 0.92)
demonFlyout:SetBackdropBorderColor(0.6, 0.2, 0.8, 1)
demonFlyout:EnableMouse(true)
demonFlyout:Hide()

local flyoutTitle = demonFlyout:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
flyoutTitle:SetPoint("TOP", demonFlyout, "TOP", 0, -6)
flyoutTitle:SetText("Choose Summon")
flyoutTitle:SetTextColor(0.8, 0.6, 1)

local demonButtons = {}
local function BuildSummonFlyoutButtons(class)
    local btnSize = 36
    local padding = 4
    local topOffset = -22
    local count = 0
    local summonList
    local selectedSpellID
    local selectedLabel

    if class == "WARLOCK" then
        summonList = WARLOCK_DEMONS
        selectedSpellID = petReminderDB and petReminderDB.warlockDemonSpellID
        selectedLabel = "Choose Demon"
    elseif class == "HUNTER" then
        summonList = HUNTER_CALL_PETS
        selectedSpellID = petReminderDB and petReminderDB.hunterCallPetSpellID
        selectedLabel = "Choose Pet Slot"
    else
        demonFlyout:Hide()
        return
    end

    flyoutTitle:SetText(selectedLabel)

    for _, btn in pairs(demonButtons) do
        btn:Hide()
    end

    for i, demon in ipairs(summonList) do
        if IsSpellKnownSafe(demon.spellID) then
            count = count + 1
            local btn = demonButtons[i]
            if not btn then
                btn = CreateFrame("Button", "WhatevrOCDPetReminderSummonChoice" .. i, demonFlyout)
                btn:SetSize(btnSize, btnSize)
                btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

                btn.tex = btn:CreateTexture(nil, "ARTWORK")
                btn.tex:SetAllPoints(btn)

                btn.border = btn:CreateTexture(nil, "OVERLAY")
                btn.border:SetAllPoints(btn)
                btn.border:SetColorTexture(0.6, 0.2, 0.8, 0.3)
                btn.border:Hide()

                btn:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    local sName = SafeGetSpellName(self.demonSpellID) or self.demonLabel
                    GameTooltip:SetText(sName, 1, 1, 1)
                    if class == "HUNTER" and self.hunterPetName and self.hunterPetName ~= "" then
                        GameTooltip:AddLine(self.hunterPetName, 0.8, 0.9, 1)
                    end
                    local isSelected = selectedSpellID == self.demonSpellID
                    if isSelected then
                        GameTooltip:AddLine("Currently selected", 0.5, 1, 0.5)
                    else
                        GameTooltip:AddLine("Click to select", 0.5, 0.5, 0.5)
                    end
                    GameTooltip:Show()
                end)
                btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

                demonButtons[i] = btn
            end

            local iconID = demon.iconID
            local hunterPetName
            if class == "HUNTER" then
                iconID, hunterPetName = GetHunterSlotVisualData(demon.spellID)
            end

            btn.demonSpellID = demon.spellID
            btn.demonLabel = demon.name
            btn.hunterPetName = hunterPetName
            btn.tex:SetTexture(iconID)
            btn:SetPoint("TOPLEFT", demonFlyout, "TOPLEFT", padding + (count - 1) * (btnSize + padding), topOffset)

            btn:SetScript("OnClick", function(self)
                if not petReminderDB then return end
                if class == "WARLOCK" then
                    petReminderDB.warlockDemonSpellID = self.demonSpellID
                elseif class == "HUNTER" then
                    petReminderDB.hunterCallPetSpellID = self.demonSpellID
                end
                local spellName = SafeGetSpellName(self.demonSpellID)
                print("Pet Reminder: Selected " .. (spellName or self.demonLabel) .. " as your summon.")
                demonFlyout:Hide()
                UpdatePetStatus()
            end)
            btn:Show()
        else
            if demonButtons[i] then demonButtons[i]:Hide() end
        end
    end

    local width = math.max(100, padding + count * (btnSize + padding))
    demonFlyout:SetSize(width, 64)
    demonFlyout:ClearAllPoints()
    demonFlyout:SetPoint("TOP", summonBtn, "BOTTOM", 0, -4)

    for _, btn in pairs(demonButtons) do
        if btn:IsShown() and btn.border then
            btn.border:SetShown(selectedSpellID == btn.demonSpellID)
        end
    end
end

-- Get the warlock's chosen demon spell
local function GetWarlockSelectedSpellID()
    if petReminderDB and petReminderDB.warlockDemonSpellID then
        if IsSpellKnownSafe(petReminderDB.warlockDemonSpellID) then
            return petReminderDB.warlockDemonSpellID
        end
    end
    local specIndex = GetSpecialization()
    local specID = specIndex and select(1, GetSpecializationInfo(specIndex))
    if specID == 266 and IsSpellKnownSafe(30146) then return 30146 end
    return 688
end

local function GetHunterSelectedSpellID()
    if petReminderDB and petReminderDB.hunterCallPetSpellID then
        if IsSpellKnownSafe(petReminderDB.hunterCallPetSpellID) then
            return petReminderDB.hunterCallPetSpellID
        end
    end
    for _, pet in ipairs(HUNTER_CALL_PETS) do
        if IsSpellKnownSafe(pet.spellID) then
            return pet.spellID
        end
    end
    return 883
end

-- Right-click toggles summon flyout (warlock/hunter)
summonBtn:HookScript("PostClick", function(self, button)
    if button == "RightButton" then
        local _, class = UnitClass("player")
        if (class == "WARLOCK" or class == "HUNTER") and not InCombatLockdown() then
            if demonFlyout:IsShown() then
                demonFlyout:Hide()
            else
                BuildSummonFlyoutButtons(class)
                demonFlyout:Show()
            end
        end
    else
        if demonFlyout:IsShown() then demonFlyout:Hide() end
    end
end)

-- Helper: configure the summon button spell (only outside combat)
local function SetSummonSpell()
    if CLICKABLE_ICON then return end
    if not InCombatLockdown() then
        summonBtn:SetAttribute("type1", nil)
        summonBtn:SetAttribute("spell", nil)
    end
    summonBtn.tooltipSpell = nil
    summonBtn:Hide()
    demonFlyout:Hide()
end

local function initializeSettings()
    local db = ensureDB()
    onlyInInstance = db.onlyInInstance
    hideWhenRested = db.hideWhenRested
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    text:SetFont(GetSelectedFont(), TEXT_SIZE, GetSelectedFontFlags())
    petReminderDB.showIcon = nil
    petReminderDB.clickableIcon = nil
    petReminderDB.motionText = nil
    petReminderDB.showPassiveAlert = nil
    petReminderDB.showPassiveAlertPvP = nil
    petReminderDB.hideInNeighborhood = nil
    petReminderDB.iconSize = nil
    petReminderDB.textSize = nil
    petReminderDB.fontName = nil
    petReminderDB.fontFlags = nil
end

local function createSettingsPanel()
    if not Settings
        or not Settings.RegisterVerticalLayoutSubcategory
        or not Settings.RegisterProxySetting
        or not Settings.CreateCheckbox
        or not Settings.RegisterAddOnCategory then
        return
    end

    local rootCategory = core and core.GetRootCategory and core:GetRootCategory() or nil
    if not rootCategory then
        return
    end

    local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Pet Reminder")

    local function addBooleanSetting(settingID, variable, label, defaultValue, tooltip)
        local setting = Settings.RegisterProxySetting(
            category,
            settingID,
            Settings.VarType.Boolean,
            label,
            defaultValue and Settings.Default.True or Settings.Default.False,
            function()
                return ensureDB()[variable] == true
            end,
            function(value)
                local enabled = value == true
                ensureDB()[variable] = enabled
                if variable == "onlyInInstance" then
                    onlyInInstance = enabled
                elseif variable == "hideWhenRested" then
                    hideWhenRested = enabled
                end
                UpdatePetStatus()
            end
        )
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    addBooleanSetting(
        "WHATEVROCD_PET_REMINDER_ONLY_IN_INSTANCES",
        "onlyInInstance",
        "Only Show Reminder In Instances",
        DEFAULT_ONLY_IN_INSTANCES,
        "Show pet reminders only while inside an instance."
    )
    addBooleanSetting(
        "WHATEVROCD_PET_REMINDER_HIDE_WHEN_RESTED",
        "hideWhenRested",
        "Hide Reminder when resting",
        DEFAULT_HIDE_WHEN_RESTED,
        "Hide pet reminders while your character is resting."
    )

    Settings.RegisterAddOnCategory(category)
end

------------------------------------------------------------
-- Icon + Text (original — plain texture, no secure frame)
------------------------------------------------------------
icon = frame:CreateTexture(nil, "OVERLAY")
icon:SetSize(ICON_SIZE, ICON_SIZE)
icon:SetPoint("CENTER", frame, "CENTER", 0, 20)

local blackSquare = frame:CreateTexture(nil, "BACKGROUND")
blackSquare:SetPoint("TOP", icon, "BOTTOM", 0, 35)
blackSquare:SetSize(40, 40)
blackSquare:SetColorTexture(0, 0, 0, 0)

grimoireText = frame:CreateFontString(nil, "OVERLAY")
grimoireText:SetPoint("TOP", icon, "BOTTOM", 0, -40)
grimoireText:SetFont(GetSelectedFont(), 28, GetSelectedFontFlags())
grimoireText:SetTextColor(0.8, 0.2, 1)
grimoireText:SetShadowOffset(1, -1)
grimoireText:SetShadowColor(0, 0, 0, 1)
grimoireText:Hide()

text = frame:CreateFontString(nil, "OVERLAY")
text:SetPoint("CENTER", frame, "CENTER", 0, -40)
local _, classFilename = UnitClass("player")
local classColor = C_ClassColor.GetClassColor(classFilename)
if classColor then text:SetTextColor(classColor.r, classColor.g, classColor.b)
else text:SetTextColor(1, 0, 0) end
text:SetFont(GetSelectedFont(), TEXT_SIZE, GetSelectedFontFlags())
text:SetShadowOffset(1, -1)
text:SetShadowColor(0, 0, 0, 1)

SetStaticText = function() text:SetAlpha(1) end

------------------------------------------------------------
-- Constants
------------------------------------------------------------
local PET_PASSIVE_ICON = 132276
local PET_PASSIVE_TEXT = L("PET_PASSIVE")

local PET_INFO = {
    HUNTER     = { [0] = { iconID = 136095,  text = L("HUNTER_PET_MISSING"), spellID = 883   } },
    WARLOCK    = { [0] = { iconID = 236292,  text = L("WARLOCK_PET_MISSING"), spellID = 688  } },
    DEATHKNIGHT= { [0] = { iconID = 1100170, text = L("DK_PET_MISSING"),    specID = 252, spellID = 46584 } },
    MAGE       = { [0] = { iconID = 135862,  text = L("MAGE_PET_MISSING"),  specID = 64,  spellID = 31687 } },
}

local HUNTER_NO_PET = { [466846] = true, [1232995] = true }
local MAGE_WATER_ELEMENTAL_SPELLID = 31687
local DEMONOLOGY_SPEC_ID = 266
local FELGUARD_SPELL_ID = 30146

------------------------------------------------------------
-- Utilities
------------------------------------------------------------
local function IsPetOnPassive()
    if not UnitExists("pet") or not PetHasActionBar() then return false end
    local SLOT_COUNT = NUM_PET_ACTION_SLOTS or 10
    for slot = 1, SLOT_COUNT do
        local name, _, isToken, isActive = GetPetActionInfo(slot)
        if isToken and name == "PET_MODE_PASSIVE" and isActive then return true end
    end
    return false
end

local function PetCheckAllowed(class)
    local zero = PET_INFO[class] and PET_INFO[class][0]
    if not zero then return false end
    if class == "HUNTER" then
        for spellID in pairs(HUNTER_NO_PET) do if IsSpellKnownSafe(spellID) then return false end end
        return true
    end
    if class == "MAGE" then
        local specIndex = GetSpecialization()
        local specID = specIndex and select(1, GetSpecializationInfo(specIndex))
        if specID ~= 64 then return false end
        if not IsSpellKnownSafe(MAGE_WATER_ELEMENTAL_SPELLID) then return false end
        return true
    end
    if zero.specID then
        local specIndex = GetSpecialization()
        local specID = specIndex and select(1, GetSpecializationInfo(specIndex))
        return specID == zero.specID
    end
    return true
end

local function IsPlayerMountedOrInVehicleOrTaxi()
    return IsMounted() or UnitOnTaxi("player") or UnitHasVehicleUI("player")
end

local function IsInNeighborhood()
    if not C_Housing then return false end
    local inHouse = C_Housing.IsInsideHouseOrPlot and C_Housing.IsInsideHouseOrPlot()
    local onMap   = C_Housing.IsOnNeighborhoodMap   and C_Housing.IsOnNeighborhoodMap()
    return inHouse or onMap
end

local function unitStringLower(s) if s then return string.lower(tostring(s)) else return "" end end
local function IsPetFelguard()
    if not UnitExists("pet") then return false end
    for i = 1, NUM_PET_ACTION_SLOTS do
        local _, _, _, _, _, _, spellID = GetPetActionInfo(i)
        if spellID and FELGUARD_ABILITY_IDS[spellID] then return true end
    end
    local npcID = GetNPCID("pet")
    if npcID and FELGUARD_NPC_IDS[npcID] then return true end
    if not issecure() then return false end
    local family = UnitCreatureFamily("pet") or ""
    local name   = UnitName("pet") or ""
    local lf = unitStringLower(family)
    local ln = unitStringLower(name)
    local felguardNames = {"felguard","teufelswache","zornw","지옥수호병","지옥수호병 소환","강력한 근접 전투형 투사인 지옥수호병","이직툰","izikthun","страж ужаса","guardia vil"}
    for _, fname in ipairs(felguardNames) do
        if lf:find(fname) or ln:find(fname) then return true end
    end
    return false
end

------------------------------------------------------------
-- Main Update (original logic — untouched frame behavior)
-- The only addition: SetSummonSpell() to show/hide the
-- overlay button for pet-missing & wrong-pet warnings.
------------------------------------------------------------
UpdatePetStatus = function()
    -- Grimoire of Sacrifice special case
    if HasGrimoireOfSacrifice() then
        if UnitExists("pet") then
            icon:SetTexture(236292)
            icon:SetShown(SHOW_ICON)
            grimoireText:SetText("Grimoire  Alive!")
            grimoireText:Show()
            text:Hide()
            SetSummonSpell(nil)
            frame:Show(); SetStaticText(); return
        else
            grimoireText:Hide()
            text:Hide()
            SetSummonSpell(nil)
            frame:Hide()
            SetStaticText()
            return
        end
    else
        grimoireText:Hide()
        text:Show()
    end

    -- hide if player is dead or ghost
    if UnitIsDeadOrGhost("player") then
        SetSummonSpell(nil); frame:Hide(); SetStaticText(); return
    end

    -- hide while mounted, on a flight path, or in a vehicle
    if IsPlayerMountedOrInVehicleOrTaxi() then
        SetSummonSpell(nil); frame:Hide(); SetStaticText(); return
    end

    -- Pet reminders are always hidden in housing neighborhoods.
    if HIDE_IN_NEIGHBORHOOD and IsInNeighborhood() then
        SetSummonSpell(nil); frame:Hide(); SetStaticText(); return
    end

    if hideWhenRested and IsResting() then
        SetSummonSpell(nil); frame:Hide(); SetStaticText(); return
    end

    -- hide if not in instance and onlyInInstance is enabled
    if onlyInInstance and not IsInInstance() then
        SetSummonSpell(nil); frame:Hide(); SetStaticText(); return
    end

    local _, class = UnitClass("player")
    local info = PET_INFO[class]
    if not info then SetSummonSpell(nil); frame:Hide(); SetStaticText(); return end

    -- Passive alert (original — display only, no click)
    if PASSIVE_ALERT and UnitExists("pet") and IsPetOnPassive() then
        icon:SetTexture(PET_PASSIVE_ICON)
        icon:SetShown(SHOW_ICON)
        SetSummonSpell(nil)
        local family = issecure() and UnitCreatureFamily("pet") or nil
        text:SetText((family and (family .. " " .. L("PET_PASSIVE"))) or PET_PASSIVE_TEXT)
        frame:Show(); SetStaticText(); return
    end

    -- Wrong pet (warlock Demo needs Felguard)
    if class == "WARLOCK" then
        local specIndex = GetSpecialization()
        local specID = specIndex and select(1, GetSpecializationInfo(specIndex))
        if specID == DEMONOLOGY_SPEC_ID and IsSpellKnownSafe(FELGUARD_SPELL_ID) then
            if UnitExists("pet") and not IsPetFelguard() then
                icon:SetTexture(info[0] and info[0].iconID or PET_PASSIVE_ICON)
                icon:SetShown(SHOW_ICON)
                text:SetText(L("WRONG_PET_FELGUARD"))
                -- Clickable: summon chosen demon
                local chosenID = GetWarlockSelectedSpellID()
                SetSummonSpell(SafeGetSpellName(chosenID))
                frame:Show(); SetStaticText(); return
            end
        end
    end

    -- Pet missing
    if info[0] and PetCheckAllowed(class) and not UnitExists("pet") then
        local warningIconID = info[0].iconID
        if class == "HUNTER" then
            local chosenID = GetHunterSelectedSpellID()
            warningIconID = select(1, GetHunterSlotVisualData(chosenID)) or warningIconID
        end
        icon:SetTexture(warningIconID)
        icon:SetShown(SHOW_ICON)
        text:SetText(info[0].text)
        -- Clickable: summon pet
        local summonSpellName
        if class == "WARLOCK" then
            local chosenID = GetWarlockSelectedSpellID()
            summonSpellName = SafeGetSpellName(chosenID)
        elseif class == "HUNTER" then
            local chosenID = GetHunterSelectedSpellID()
            summonSpellName = SafeGetSpellName(chosenID)
        else
            summonSpellName = SafeGetSpellName(info[0].spellID)
        end
        SetSummonSpell(summonSpellName)
        frame:Show(); SetStaticText(); return
    end

    SetSummonSpell(nil)
    frame:Hide()
    SetStaticText()
end

------------------------------------------------------------
-- Dismount delay handling
------------------------------------------------------------
local dismountTimer = nil
local DISMOUNT_DELAY = 5.0

local function SchedulePostDismountCheck()
    if dismountTimer and dismountTimer.Cancel then
        dismountTimer:Cancel(); dismountTimer = nil
    end
    dismountTimer = C_Timer.NewTimer(DISMOUNT_DELAY, function()
        dismountTimer = nil
        UpdatePetStatus()
    end)
end

local function handleEvent(self, event, arg1, ...)
    if event == "UNIT_PET" and arg1 ~= "player" then return end
    if event == "UNIT_ENTERED_VEHICLE" and arg1 ~= "player" then return end
    if event == "UNIT_EXITED_VEHICLE" and arg1 ~= "player" then return end
    if event == "PLAYER_FLAGS_CHANGED" and arg1 and arg1 ~= "player" then return end

    if event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
        if IsMounted() then
            if dismountTimer and dismountTimer.Cancel then dismountTimer:Cancel(); dismountTimer = nil end
            frame:Hide(); SetStaticText(); return
        else
            SchedulePostDismountCheck(); return
        end
    end

    if dismountTimer and event ~= "PLAYER_MOUNT_DISPLAY_CHANGED" then
        if dismountTimer and dismountTimer.Cancel then dismountTimer:Cancel(); dismountTimer = nil end
        UpdatePetStatus(); return
    end

    if UnitIsDeadOrGhost("player") then
        frame:Hide(); SetStaticText(); return
    end

    UpdatePetStatus()
end

local module = {
    id = "petReminder",
    name = "Pet Reminder",
    description = "Warns when your class pet is missing, passive, or incorrect for your specialization.",
    defaultEnabled = true,
}

function module:OnEnable()
    initializeSettings()
    createSettingsPanel()

    local events = {
        "PLAYER_ENTERING_WORLD",
        "UNIT_PET",
        "PLAYER_SPECIALIZATION_CHANGED",
        "SPELLS_CHANGED",
        "PET_BAR_UPDATE",
        "PET_BAR_UPDATE_COOLDOWN",
        "PET_INFO_UPDATE",
        "PET_STABLE_UPDATE",
        "PLAYER_MOUNT_DISPLAY_CHANGED",
        "UNIT_ENTERED_VEHICLE",
        "UNIT_EXITED_VEHICLE",
        "PLAYER_FLAGS_CHANGED",
        "PLAYER_UPDATE_RESTING",
        "PLAYER_ALIVE",
        "PLAYER_UNGHOST",
        "PLAYER_REGEN_ENABLED",
    }
    for _, event in ipairs(events) do
        frame:RegisterEvent(event)
    end
    frame:SetScript("OnEvent", handleEvent)
    UpdatePetStatus()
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
