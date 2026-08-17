local ADDON_NAME, core = ...

local DELETE_PROMPT = "Are you sure that you want to delete this contact?"
local CONTACT_NAME_LABEL = "Contact Name:"
local CONTACT_NOTE_LABEL = "Contact Note:"
local CREATE_LABEL = CREATE or "Create"
local CREATE_CONTACT_TITLE = "Create Contact"
local EDIT_CONTACT_TITLE = "Edit Contact"

local ICON_FILES = {
    "INV_Misc_GroupLooking",
    "ACHIEVEMENT_GUILDPERK_MOBILEBANKING",
    "Garrison_Building_TradingPost",

    -- Classes
    "ClassIcon_DeathKnight", "ClassIcon_DemonHunter", "ClassIcon_Druid", "classicon_evoker", "ClassIcon_Hunter",
    "ClassIcon_Mage", "ClassIcon_Monk", "ClassIcon_Paladin", "ClassIcon_Priest", "ClassIcon_Rogue", "ClassIcon_Shaman",
    "ClassIcon_Warlock", "ClassIcon_Warrior",

    -- Specializations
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

    -- Races
    "raceicon128-human-female", "raceicon128-human-male",
    "raceicon128-gnome-female", "raceicon128-gnome-male",
    "raceicon128-dwarf-female", "raceicon128-dwarf-male",
    "raceicon128-nightelf-female", "raceicon128-nightelf-male",
    "raceicon128-draenei-female", "raceicon128-draenei-male",
    "raceicon128-worgen-female", "raceicon128-worgen-male",
    "raceicon128-voidelf-female", "raceicon128-voidelf-male",
    "raceicon128-lightforged-female", "raceicon128-lightforged-male",
    "raceicon128-darkirondwarf-female", "raceicon128-darkirondwarf-male",
    "raceicon128-kultiran-female", "raceicon128-kultiran-male",
    "raceicon128-mechagnome-female", "raceicon128-mechagnome-male",
    "raceicon128-pandaren-female", "raceicon128-pandaren-male",
    "raceicon128-dracthyr-female", "raceicon128-dracthyr-male",
    "raceicon128-dracthyrvisage-female", "raceicon128-dracthyrvisage-male",
    "raceicon128-earthen-female", "raceicon128-earthen-male",
    "raceicon128-haranir-female", "raceicon128-haranir-male",
    "raceicon128-orc-female", "raceicon128-orc-male",
    "raceicon128-tauren-female", "raceicon128-tauren-male",
    "raceicon128-troll-female", "raceicon128-troll-male",
    "raceicon128-undead-female", "raceicon128-undead-male",
    "raceicon128-bloodelf-female", "raceicon128-bloodelf-male",
    "raceicon128-goblin-female", "raceicon128-goblin-male",
    "raceicon128-highmountain-female", "raceicon128-highmountain-male",
    "raceicon128-nightborne-female", "raceicon128-nightborne-male",
    "raceicon128-magharorc-female", "raceicon128-magharorc-male",
    "raceicon128-zandalari-female", "raceicon128-zandalari-male",
    "raceicon128-vulpera-female", "raceicon128-vulpera-male",

    -- Factions
    "INV_BannerPVP_01", "INV_BannerPVP_02",

    -- Professions
    "ui_profession_alchemy", "ui_profession_blacksmithing", "ui_profession_cooking",
    "ui_profession_enchanting", "ui_profession_engineering", "ui_profession_fishing",
    "ui_profession_herbalism", "ui_profession_inscription", "ui_profession_jewelcrafting",
    "ui_profession_leatherworking", "ui_profession_mining", "ui_profession_skinning",
    "ui_profession_tailoring", "trade_archaeology",
}

local CONFIRM_DELETE_CONTACT = ADDON_NAME .. "_FAVORITE_CONTACTS_CONFIRM_DELETE"
local FIXED_LAYOUTS = {
    mail = { columnCount = 2, rowCount = 11 },
    craftOrder = { columnCount = 1, rowCount = 11 },
}

local CONTACT_BUTTON_SIZE = 36
local CONTACT_BUTTON_MARGIN = 3
local contactsByModule = {}
local containers = {}
local masque, masqueGroups = nil, {}
local UpdateContactButton, UpdateContactButtons

local function GetTotalButtonCount(module)
    local layout = FIXED_LAYOUTS[module]
    return layout.columnCount * layout.rowCount
end

local function GetContact(module, index)
    return contactsByModule[module][index]
end

local function SetContactsEnabled(enabled)
    for _, container in pairs(containers) do
        for _, button in pairs(container.contactButtons) do
            button:SetDisabled(not enabled)
        end
    end
end

local function SetContact(module, index, recipient, icon, note)
    contactsByModule[module][index] = contactsByModule[module][index] or {}
    local contact = contactsByModule[module][index]
    contact.recipient = recipient
    contact.icon = icon
    contact.note = note
    if containers[module] then
        UpdateContactButton(index, containers[module])
    end
end

StaticPopupDialogs[CONFIRM_DELETE_CONTACT] = {
    text = DELETE_PROMPT,
    button1 = YES,
    button2 = NO,
    OnAccept = function() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

local function DeleteContact(module, index, confirmed)
    if not confirmed then
        SetContactsEnabled(false)

        StaticPopupDialogs[CONFIRM_DELETE_CONTACT].OnAccept = function()
            DeleteContact(module, index, true)
            SetContactsEnabled(true)
        end
        StaticPopupDialogs[CONFIRM_DELETE_CONTACT].OnCancel = function()
            SetContactsEnabled(true)
        end
        StaticPopup_Show(CONFIRM_DELETE_CONTACT)
        return
    end

    contactsByModule[module][index] = nil
    if containers[module] then
        UpdateContactButton(index, containers[module])
    end
end

local function SwapContacts(sourceModule, sourceIndex, targetModule, targetIndex)
    if sourceIndex < 1 or sourceIndex > GetTotalButtonCount(sourceModule) then
        return
    end
    if targetIndex < 1 or targetIndex > GetTotalButtonCount(targetModule) then
        return
    end

    local sourceContact = contactsByModule[sourceModule][sourceIndex]
    local targetContact = contactsByModule[targetModule][targetIndex]
    contactsByModule[sourceModule][sourceIndex] = targetContact
    contactsByModule[targetModule][targetIndex] = sourceContact

    if containers[sourceModule] then
        UpdateContactButton(sourceIndex, containers[sourceModule])
    end
    if containers[targetModule] then
        UpdateContactButton(targetIndex, containers[targetModule])
    end
end

local function LoadContacts()
    WhatevrOCDDB.favoriteContacts = type(WhatevrOCDDB.favoriteContacts) == "table" and WhatevrOCDDB.favoriteContacts or {}
    local realmKey = "realm_" .. GetRealmName()
    local realmContacts = type(WhatevrOCDDB.favoriteContacts[realmKey]) == "table"
        and WhatevrOCDDB.favoriteContacts[realmKey]
        or {}

    realmContacts.mail = type(realmContacts.mail) == "table" and realmContacts.mail or {}
    realmContacts.craftOrder = type(realmContacts.craftOrder) == "table" and realmContacts.craftOrder or {}
    WhatevrOCDDB.favoriteContacts[realmKey] = realmContacts
    contactsByModule.mail = realmContacts.mail
    contactsByModule.craftOrder = realmContacts.craftOrder
end

local function SetTexture(texture, iconName)
    if iconName:sub(1, 8) == "raceicon" then
        texture:SetTexture("INTERFACE\\ICONS\\INV_Misc_GroupLooking")
        texture:SetTexCoord(0, 1, 0, 1)
        texture:SetAtlas(iconName)
    else
        texture:SetTexture("INTERFACE\\ICONS\\" .. iconName)
        texture:SetTexCoord(0, 1, 0, 1)
    end
end

local function CreateContactContainer(frameLevel, moduleName, attachFrame, contactHandler)
    local container = CreateFrame("Frame", nil, attachFrame)
    container:SetFrameStrata(attachFrame:GetFrameStrata())
    -- Keep the buttons above mouse-enabled children of their owning window.
    -- Parenting also makes their visibility and stacking follow that window.
    container:SetFrameLevel(max(frameLevel, attachFrame:GetFrameLevel()) + 10)
    container.contactButtons = {}
    container.Module = moduleName
    container.AttachFrame = attachFrame
    container.ContactHandler = contactHandler
    containers[moduleName] = container
    return container
end

local function BuildContactContainer(container)
    local layout = FIXED_LAYOUTS[container.Module]
    local width = (CONTACT_BUTTON_SIZE + CONTACT_BUTTON_MARGIN) * layout.columnCount
    local height = (CONTACT_BUTTON_SIZE + CONTACT_BUTTON_MARGIN) * layout.rowCount
    container:SetSize(width, height)
    container:SetScale(1)
    container:ClearAllPoints()
    container:SetPoint("TOPLEFT", container.AttachFrame, "TOPRIGHT", CONTACT_BUTTON_MARGIN, 0)

    local extraWidth = width + CONTACT_BUTTON_MARGIN
    container.AttachFrame:SetAttribute("UIPanelLayout-xoffset", 0)
    container.AttachFrame:SetAttribute("UIPanelLayout-yoffset", 0)
    container.AttachFrame:SetAttribute("UIPanelLayout-extraWidth", extraWidth)
    container.AttachFrame:SetAttribute("UIPanelLayout-extraHeight", 0)
    UpdateUIPanelPositions(container.AttachFrame)
end

local dragIcon, dragSourceModule, dragSourceIndex

local function UpdateDragIconPosition()
    local scale = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    dragIcon:ClearAllPoints()
    dragIcon:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
end

local function CreateDragIcon()
    dragIcon = CreateFrame("Frame", nil, UIParent)
    dragIcon:SetSize(CONTACT_BUTTON_SIZE, CONTACT_BUTTON_SIZE)
    dragIcon:EnableMouse(false)
    dragIcon:SetFrameStrata("TOOLTIP")
    dragIcon.background = dragIcon:CreateTexture(nil, "BACKGROUND")
    dragIcon.background:SetAllPoints()
    dragIcon:SetScript("OnUpdate", UpdateDragIconPosition)
    dragIcon:Hide()
end

local function StartDrag(module, index)
    local contact = GetContact(module, index)
    if not contact then
        return
    end
    if not dragIcon then
        CreateDragIcon()
    end

    dragSourceModule = module
    dragSourceIndex = index
    dragIcon.background:SetAtlas("")
    dragIcon.background:SetTexture("")
    SetTexture(dragIcon.background, contact.icon)
    UpdateDragIconPosition()
    dragIcon:Show()
end

local function StopDrag(clearSource)
    if dragIcon then
        dragIcon:Hide()
    end
    if clearSource then
        dragSourceModule = nil
        dragSourceIndex = nil
    end
end

local SetupMail, SetupCraftOrders

do
    local moduleName = "mail"
    local container

    local function SelectMailRecipient(_, contact)
        MailFrameTab_OnClick(nil, 2)
        SendMailNameEditBox:SetText(contact.recipient)
        local handler = SendMailNameEditBox:GetScript("OnTextChanged")
        if handler then
            handler(SendMailNameEditBox, contact.recipient)
        end
        SendMailSubjectEditBox:SetFocus()
        if CursorHasItem() then
            SendMailAttachmentButton_OnDropAny()
        end
    end

    local function CreateMailContainer()
        container = CreateContactContainer(
            max(InboxFrame:GetFrameLevel(), SendMailFrame:GetFrameLevel()),
            moduleName,
            MailFrame,
            SelectMailRecipient
        )
        BuildContactContainer(container)
        UpdateContactButtons(container)

        local width = container:GetWidth()
        OpenMailFrame:ClearAllPoints()
        OpenMailFrame:SetPoint("TOPLEFT", InboxFrame, "TOPRIGHT", width + CONTACT_BUTTON_MARGIN, 0)
        UpdateUIPanelPositions(OpenMailFrame)

        MailFrame:HookScript("OnHide", function()
            container:Hide()
        end)
    end

    SetupMail = function()
        MailFrame:HookScript("OnShow", function()
            if not container then
                CreateMailContainer()
            end
            container:Show()
        end)
    end
end

do
    local moduleName = "craftOrder"
    local container

    local function SelectCraftOrderRecipient(_, contact)
        local form = ProfessionsCustomerOrdersFrame.Form
        form:SetOrderRecipient(Enum.CraftingOrderType.Personal)
        form.OrderRecipientDropdown:Update()
        form.OrderRecipientTarget:SetText(contact.recipient)
    end

    local function ShowCraftOrderContainer()
        if not container then
            container = CreateContactContainer(
                ProfessionsCustomerOrdersFrame:GetFrameLevel(),
                moduleName,
                ProfessionsCustomerOrdersFrame,
                SelectCraftOrderRecipient
            )
            BuildContactContainer(container)
            UpdateContactButtons(container)

            ProfessionsCustomerOrdersFrame:HookScript("OnHide", function()
                container:Hide()
            end)
            ProfessionsCustomerOrdersFrame.Form:HookScript("OnHide", function()
                container:Hide()
            end)
        end
        container:Show()
    end

    SetupCraftOrders = function()
        EventRegistry:RegisterCallback("ProfessionsCustomerOrders.RecipeSelected", ShowCraftOrderContainer, ADDON_NAME)
        EventRegistry:RegisterCallback("ProfessionsCustomerOrders.RecraftCategorySelected", ShowCraftOrderContainer, ADDON_NAME)
    end
end

local function GetMasqueGroup(key, label)
    if not masque then
        return
    end
    if not masqueGroups[key] then
        masqueGroups[key] = masque:Group(ADDON_NAME, "Favorite Contacts", label)
    end
    return masqueGroups[key]
end

local ShowEditContactPopup

do
    local defaultIcon = "INV_Misc_GroupLooking"

    local popup, buttonContainer, iconButtonPool, activeContactIndex, activeContactModule
    local selectedIconName, selectedIconButton, displayedFirstRow

    local function CreateWindow()
        -- Retail's ButtonFrameTemplate supplies the NineSlice border, title bar, portrait, and close button.
        local window = CreateFrame("Frame", "WhatevrOCDFavoriteContactsEditFrame", UIParent, "ButtonFrameTemplate")
        tinsert(UISpecialFrames, window:GetName())
        window:SetSize(419, (min(ceil(#ICON_FILES / 8), 8) * 45) + 191)
        window:SetFrameStrata("DIALOG")

        window.ScrollFrame = CreateFrame("ScrollFrame", nil, window, "ScrollFrameTemplate")
        window.ScrollFrame.ScrollBar:ClearAllPoints()
        window.ScrollFrame.ScrollBar:SetPoint("TOPLEFT", window.ScrollFrame, "TOPRIGHT", SCROLL_FRAME_SCROLL_BAR_OFFSET_LEFT, 0)
        window.ScrollFrame.ScrollBar:SetPoint("BOTTOMLEFT", window.ScrollFrame, "BOTTOMRIGHT", SCROLL_FRAME_SCROLL_BAR_OFFSET_LEFT, 0)

        window.CancelButton = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
        window.CancelButton:SetSize(80, 22)
        window.CancelButton:SetText(CANCEL)
        window.CancelButton:SetPoint("BOTTOMRIGHT", -6, 4)
        window.CancelButton:SetScript("OnClick", function()
            window:Hide()
        end)

        window.SaveButton = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
        window.SaveButton:SetSize(80, 22)
        window.SaveButton:SetText(SAVE)
        window.SaveButton:SetPoint("RIGHT", window.CancelButton, "LEFT", -2, 0)

        return window
    end

    local function UpdatePortrait(iconName)
        local portrait = popup.portrait or popup:GetPortrait()
        portrait:SetMask("")
        SetTexture(portrait, iconName)
        portrait:SetMask("Interface/CHARACTERFRAME/TempPortraitAlphaMask")
    end

    local function SelectIcon(iconName, button)
        if selectedIconButton and selectedIconButton ~= button then
            selectedIconButton:SetChecked(false)
        end
        selectedIconName = iconName
        selectedIconButton = button
        if button then
            button:SetChecked(true)
        end
        popup.IconName:SetText(iconName)
        UpdatePortrait(iconName)
    end

    local function RefreshIconButtons(scrollOffset, force)
        local firstRow = floor((scrollOffset or 0) / 45)
        if not force and firstRow == displayedFirstRow then
            return
        end
        displayedFirstRow = firstRow
        iconButtonPool:ReleaseAll()
        selectedIconButton = nil

        local firstIndex = firstRow * 8 + 1
        local lastIndex = min(firstIndex + 71, #ICON_FILES)
        local masqueGroup = GetMasqueGroup("edit", "Edit Window")

        for index = firstIndex, lastIndex do
            local button, isNew = iconButtonPool:Acquire()
            if isNew then
                button:SetSize(42, 42)
                button:SetScript("OnClick", function(self)
                    SelectIcon(self.iconName, self)
                end)
                if masqueGroup then
                    masqueGroup:AddButton(button)
                end
            end
            button.iconName = ICON_FILES[index]
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", ((index - 1) % 8) * 45, -floor((index - 1) / 8) * 45)
            button:SetChecked(button.iconName == selectedIconName)
            if button:GetChecked() then
                selectedIconButton = button
            end
            SetTexture(button.icon, button.iconName)
            button:Show()
        end
    end

    local function CreateEditBox(label, parent)
        local editBox = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
        editBox:SetSize(245, 22)
        editBox:SetAutoFocus(false)
        editBox:SetFontObject(ChatFontNormal)
        editBox.Label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        editBox.Label:SetText(label)
        editBox.Label:SetWidth(110)
        editBox.Label:SetJustifyH("RIGHT")
        editBox.Label:SetPoint("RIGHT", editBox, "LEFT", -10, 0)
        return editBox
    end

    local function CreateContactForm()
        local window = CreateWindow()

        window.ContactNameEditBox = CreateEditBox(CONTACT_NAME_LABEL, window)
        window.ContactNameEditBox:SetPoint("TOPRIGHT", -24, -70)
        window.NoteEditBox = CreateEditBox(CONTACT_NOTE_LABEL, window)
        window.NoteEditBox:SetPoint("TOP", window.ContactNameEditBox, "BOTTOM", 0, -2)

        local divider = window:CreateTexture(nil, "ARTWORK")
        divider:SetAtlas("Options_HorizontalDivider", true)
        divider:SetPoint("CENTER", window.NoteEditBox, "BOTTOM", 0, -7)
        divider:SetWidth(400)

        window.IconName = CreateEditBox(MACRO_POPUP_CHOOSE_ICON, window)
        window.IconName:SetPoint("TOP", window.NoteEditBox, "BOTTOM", 0, -14)
        window.ScrollFrame:SetPoint("TOPLEFT", window.IconName, "BOTTOMLEFT", -110, -3)
        window.ScrollFrame:SetPoint("BOTTOMRIGHT", -44, 35)

        buttonContainer = CreateFrame("Frame", nil, window.ScrollFrame)
        buttonContainer:SetPoint("TOPLEFT")
        buttonContainer:SetSize(360, ceil(#ICON_FILES / 8) * 45)
        window.ScrollFrame:SetScrollChild(buttonContainer)
        iconButtonPool = CreateFramePool("CheckButton", buttonContainer, "ActionButtonTemplate", function(_, button)
            button:Hide()
            button:ClearAllPoints()
            button:SetChecked(false)
        end)
        window.ScrollFrame:HookScript("OnVerticalScroll", function(_, offset)
            RefreshIconButtons(offset)
        end)
        RefreshIconButtons(0, true)

        window:HookScript("OnHide", function()
            SetContactsEnabled(true)
        end)
        window.SaveButton:SetScript("OnClick", function()
            window:Hide()
            local recipient = window.ContactNameEditBox:GetText()
            if recipient ~= "" then
                local icon = window.IconName:GetText()
                if not icon or icon == "" then
                    icon = defaultIcon
                end
                SetContact(activeContactModule, activeContactIndex, recipient, icon, window.NoteEditBox:GetText())
            end
        end)

        return window
    end

    ShowEditContactPopup = function(index, container)
        popup = popup or CreateContactForm()
        activeContactIndex = index
        activeContactModule = container.Module

        if not container.EditPopupHooked then
            container:HookScript("OnHide", function()
                popup:Hide()
            end)
            container.EditPopupHooked = true
        end

        local contact = GetContact(activeContactModule, index) or {}
        popup:SetTitle(contact.recipient and EDIT_CONTACT_TITLE or CREATE_CONTACT_TITLE)
        popup.ContactNameEditBox:SetText(contact.recipient or "")
        popup.NoteEditBox:SetText(contact.note or "")

        local icon = contact.icon or defaultIcon
        selectedIconName = icon
        RefreshIconButtons(popup.ScrollFrame:GetVerticalScroll(), true)
        UpdatePortrait(icon)
        popup.IconName:SetText(icon)
        popup:ClearAllPoints()
        popup:SetPoint("TOPLEFT", container.AttachFrame, "TOPRIGHT", container.AttachFrame:GetAttribute("UIPanelLayout-extraWidth"), 0)
        popup:Show()
        popup.ContactNameEditBox:SetFocus()
        SetContactsEnabled(false)
    end
end

do
    local defaultIcon = "INV_Misc_GroupLooking"
    local lastEmptyClick = 0

    local function PopulateContextMenu(_, rootDescription, index, container)
        if GetContact(container.Module, index) then
            rootDescription:CreateButton(EDIT, function()
                ShowEditContactPopup(index, container)
            end)
            rootDescription:CreateButton(DELETE, function()
                DeleteContact(container.Module, index)
            end)
        else
            rootDescription:CreateButton(CREATE_LABEL, function()
                ShowEditContactPopup(index, container)
            end)
        end
        rootDescription:CreateButton(CANCEL, function() end)
    end

    local function ShowContextMenu(button, container)
        local description = MenuUtil.CreateRootMenuDescription(MenuVariants.GetDefaultContextMenuMixin())
        Menu.PopulateDescription(PopulateContextMenu, button, description, button.index, container)
        local anchor = CreateAnchor("TOPLEFT", button, "BOTTOMLEFT", 0, 0)
        Menu.GetManager():OpenMenu(button, description, anchor)
    end

    local function OnContactButtonClicked(button, mouseButton)
        if dragSourceModule then
            StopDrag(true)
            return
        end

        local container = button:GetParent()
        if mouseButton == "LeftButton" then
            local contact = button.index and GetContact(container.Module, button.index)
            if contact then
                container:ContactHandler(contact)
            elseif button.index then
                if GetTime() - lastEmptyClick < 0.5 then
                    ShowEditContactPopup(button.index, container)
                end
                lastEmptyClick = GetTime()
            end
        elseif mouseButton == "RightButton" then
            ShowContextMenu(button, container)
        end
    end

    local function OnContactButtonEnter(button)
        local container = button:GetParent()
        local contact = GetContact(container.Module, button.index)
        if not contact then
            return
        end
        GameTooltip:SetOwner(button, "ANCHOR_NONE")
        GameTooltip:SetPoint("TOPLEFT", button, "TOPRIGHT", 6, 2)
        GameTooltip:SetText(contact.recipient)
        if contact.note then
            GameTooltip:AddLine(contact.note, GRAY_FONT_COLOR.r, GRAY_FONT_COLOR.g, GRAY_FONT_COLOR.b, 1)
        end
        GameTooltip:Show()
    end

    local function OnContactButtonLeave()
        GameTooltip:Hide()
    end

    local function OnContactButtonDragStart(button)
        local container = button:GetParent()
        if not button.disabled and GetContact(container.Module, button.index) then
            StartDrag(container.Module, button.index)
        end
    end

    local function IsMouseOverContactContainer()
        for _, container in pairs(containers) do
            if container:IsMouseOver() then
                return true
            end
        end
        return false
    end

    local function OnContactButtonDragStop(button)
        if button.disabled then
            return
        end
        StopDrag(false)
        if dragSourceModule and not IsMouseOverContactContainer() then
            local sourceModule, sourceIndex = dragSourceModule, dragSourceIndex
            StopDrag(true)
            DeleteContact(sourceModule, sourceIndex)
        elseif dragSourceModule then
            local sourceModule, sourceIndex = dragSourceModule, dragSourceIndex
            C_Timer.After(0, function()
                if dragSourceModule == sourceModule and dragSourceIndex == sourceIndex then
                    StopDrag(true)
                end
            end)
        end
    end

    local function OnContactButtonReceiveDrag(button)
        if button.disabled then
            return
        end
        local container = button:GetParent()
        if dragSourceModule then
            SwapContacts(dragSourceModule, dragSourceIndex, container.Module, button.index)
            StopDrag(true)
        elseif CursorHasItem() then
            OnContactButtonClicked(button, "LeftButton")
        end
    end

    local function SetContactButtonDisabled(button, disabled)
        button.disabled = disabled
        button:SetEnabled(not disabled)
        local color = disabled and 0.5 or 1
        button.icon:SetVertexColor(color, color, color, color)
    end

    local function CreateContactButton(index, container)
        local button = container.contactButtons[index]
        if button then
            return button
        end

        button = CreateFrame("Button", nil, container, "ActionButtonTemplate")
        button:SetSize(CONTACT_BUTTON_SIZE, CONTACT_BUTTON_SIZE)
        button:RegisterForClicks("AnyUp")
        button:RegisterForDrag("LeftButton", "RightButton")
        local layout = FIXED_LAYOUTS[container.Module]
        local column = (index - 1) % layout.columnCount
        local row = floor((index - 1) / layout.columnCount)
        button:SetPoint("TOPLEFT", column * (CONTACT_BUTTON_SIZE + CONTACT_BUTTON_MARGIN), -row * (CONTACT_BUTTON_SIZE + CONTACT_BUTTON_MARGIN))
        button:SetScript("OnClick", OnContactButtonClicked)
        button:SetScript("OnEnter", OnContactButtonEnter)
        button:SetScript("OnLeave", OnContactButtonLeave)
        button:SetScript("OnDragStart", OnContactButtonDragStart)
        button:SetScript("OnDragStop", OnContactButtonDragStop)
        button:SetScript("OnReceiveDrag", OnContactButtonReceiveDrag)
        button.index = index
        button.SetDisabled = SetContactButtonDisabled

        if not container.masqueInitialized then
            container.masqueInitialized = true
            container.masqueGroup = GetMasqueGroup(container.Module, container.Module == "mail" and "Mail" or "Crafting Order")
        end
        if container.masqueGroup then
            container.masqueGroup:AddButton(button)
        end

        container.contactButtons[index] = button
        return button
    end

    UpdateContactButton = function(index, container)
        if index < 1 or index > GetTotalButtonCount(container.Module) then
            return
        end

        local button = CreateContactButton(index, container)
        local contact = GetContact(container.Module, index)
        if contact then
            if not contact.icon or contact.icon == "" then
                contact.icon = defaultIcon
            end
            SetTexture(button.icon, contact.icon)
        else
            button.icon:SetAtlas("")
            button.icon:SetTexture(4701874)
            button.icon:SetTexCoord(0, 1, 0, 1)
        end
    end

    UpdateContactButtons = function(container)
        for index = 1, GetTotalButtonCount(container.Module) do
            UpdateContactButton(index, container)
        end
    end
end

local initialized = false

local function Initialize()
    if initialized then
        return
    end
    initialized = true
    LoadContacts()
    masque = _G.LibStub and _G.LibStub("Masque", true) or nil
    SetupMail()
    SetupCraftOrders()
end

local module = {
    id = "favoritecontacts",
    name = "Favorite Contacts",
    description = "Adds favorite recipient buttons to Mail and Crafting Orders.",
    defaultEnabled = true,
}

function module:OnEnable()
    if IsLoggedIn() then
        Initialize()
        return
    end

    local loginFrame = CreateFrame("Frame")
    loginFrame:RegisterEvent("PLAYER_LOGIN")
    loginFrame:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_LOGIN")
        Initialize()
    end)
end

if core and type(core.RegisterModule) == "function" then
    core:RegisterModule(module.id, module)
else
    local startup = CreateFrame("Frame")
    startup:RegisterEvent("ADDON_LOADED")
    startup:SetScript("OnEvent", function(_, _, loadedAddon)
        if loadedAddon == ADDON_NAME then
            module:OnEnable()
        end
    end)
end
