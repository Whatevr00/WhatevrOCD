local ADDON_NAME, core = ...

local FavoriteContacts = core.FavoriteContacts
local Store, Icons = FavoriteContacts.Store, FavoriteContacts.Icons

local UI = {}
FavoriteContacts.UI = UI

local DEFAULT_ICON = "INV_Misc_GroupLooking"
local EMPTY_ICON = 4701874
local BUTTON_SIZE, BUTTON_SPACING = 36, 3
local ICON_BUTTON_SIZE, ICON_GRID_STEP, ICON_COLUMNS, ICON_VISIBLE_ROWS = 42, 45, 8, 8
local DELETE_DIALOG = ADDON_NAME .. "_FAVORITE_CONTACTS_REMOVE"
local LAYOUTS = {
  mail = { columns = 2, rows = 11, label = "Mail" },
  craftOrder = { columns = 1, rows = 11, label = "Crafting Order" },
}

local containers = {}
local masque, masqueGroups = nil, {}
local editor
local dragState, dragIcon

local function GetMasqueGroup(key, label)
  if not masque then return nil end
  if not masqueGroups[key] then masqueGroups[key] = masque:Group(ADDON_NAME, "Favorite Contacts", label) end
  return masqueGroups[key]
end

local function SetPanelsEnabled(enabled)
  for _, container in pairs(containers) do
    for _, button in ipairs(container.buttons) do button:SetDisabled(not enabled) end
  end
end

local function InitializeVisualButton(button, size)
  button:SetSize(size, size)

  local background = button:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetColorTexture(0, 0, 0, 0.82)

  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", 3, -3)
  icon:SetPoint("BOTTOMRIGHT", -3, 3)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

  button:SetNormalTexture("Interface\\Buttons\\UI-Quickslot2")
  local normal = button:GetNormalTexture()
  normal:ClearAllPoints()
  normal:SetAllPoints()

  button:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
  local pushed = button:GetPushedTexture()
  pushed:ClearAllPoints()
  pushed:SetAllPoints()

  button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  local highlight = button:GetHighlightTexture()
  highlight:ClearAllPoints()
  highlight:SetAllPoints()

  local checked
  if type(button.SetCheckedTexture) == "function" then
    button:SetCheckedTexture("Interface\\Buttons\\CheckButtonHilight", "ADD")
    checked = button:GetCheckedTexture()
    checked:ClearAllPoints()
    checked:SetAllPoints()
  end

  button.Icon = icon
  button.Background = background
  button.Normal = normal
  button.Pushed = pushed
  button.Highlight = highlight
  button.Checked = checked
  return button
end

local function CreateVisualButton(parent, size)
  return InitializeVisualButton(CreateFrame("Button", nil, parent), size)
end

local function AddButtonToMasque(button, group)
  if not group then return end
  group:AddButton(button, {
    Icon = button.Icon,
    Normal = button.Normal,
    Pushed = button.Pushed,
    Highlight = button.Highlight,
    Checked = button.Checked,
  }, "Action")
end

local function RefreshContainer(container)
  for slot, button in ipairs(container.buttons) do
    local contact, contactID = Store:GetContact(container.context, slot)
    button.contactID = contactID
    if contact then
      Icons:Apply(button.Icon, contact.icon)
      button.Icon:SetVertexColor(1, 1, 1, button.disabled and 0.5 or 1)
    else
      button.Icon:SetTexture(EMPTY_ICON)
      button.Icon:SetTexCoord(0, 1, 0, 1)
      button.Icon:SetVertexColor(1, 1, 1, button.disabled and 0.5 or 1)
    end
  end
  if container.masqueGroup then container.masqueGroup:ReSkin(true) end
end

function UI:RefreshAll()
  for _, container in pairs(containers) do RefreshContainer(container) end
end

local function ShowContactTooltip(button)
  local contact = Store:GetContact(button.container.context, button.slot)
  if not contact then return end
  GameTooltip:SetOwner(button, "ANCHOR_NONE")
  GameTooltip:SetPoint("TOPLEFT", button, "TOPRIGHT", 6, 2)
  GameTooltip:SetText(contact.recipient)
  if contact.note and contact.note ~= "" then
    GameTooltip:AddLine(contact.note, GRAY_FONT_COLOR.r, GRAY_FONT_COLOR.g, GRAY_FONT_COLOR.b, true)
  end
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
    local scale = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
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
      for _, button in ipairs(container.buttons) do
        if button:IsMouseOver() then return button end
      end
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
  local source = dragState
  local target = FindDropTarget()
  CancelDrag()
  if not target or target.disabled then return end

  local targetID = Store:GetContactID(target.container.context, target.slot)
  local copy = IsShiftKeyDown() and targetID == nil
  if Store:MovePlacement(source.context, source.slot, target.container.context, target.slot, copy) then
    UI:RefreshAll()
  end
end

local function BuildAutocompleteFlags()
  local flags = Enum and Enum.AutoCompleteEntryFlag
  if not flags then return 407 end
  return (flags.InGroup or 1)
    + (flags.InGuild or 2)
    + (flags.Friend or 4)
    + (flags.InteractedWith or 16)
    + (flags.AccountCharacter or 128)
    + (flags.RecentPlayer or 256)
end

local AUTOCOMPLETE_FLAGS = BuildAutocompleteFlags()

local function IsRecognizedRecipient(recipient)
  if not C_AutoComplete or type(C_AutoComplete.IsRecognizedName) ~= "function" or recipient == "" then return nil end
  local ok, recognized = pcall(C_AutoComplete.IsRecognizedName, recipient, AUTOCOMPLETE_FLAGS, 0)
  return ok and recognized or false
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

local function CreateAutocompletePopup(window)
  local popup = CreateFrame("Frame", nil, window, "BackdropTemplate")
  popup:SetSize(270, 8 * 20 + 8)
  popup:SetPoint("TOPLEFT", window.Recipient, "BOTTOMLEFT", 0, -2)
  popup:SetFrameLevel(window:GetFrameLevel() + 20)
  popup:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  popup.buttons = {}
  popup.results = {}
  popup.selectedIndex = nil

  for index = 1, 8 do
    local button = CreateFrame("Button", nil, popup)
    button:SetHeight(20)
    button:SetPoint("TOPLEFT", 4, -4 - ((index - 1) * 20))
    button:SetPoint("TOPRIGHT", -4, -4 - ((index - 1) * 20))
    button.Text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.Text:SetPoint("LEFT", 5, 0)
    button.Text:SetPoint("RIGHT", -5, 0)
    button.Text:SetJustifyH("LEFT")
    button.Highlight = button:CreateTexture(nil, "HIGHLIGHT")
    button.Highlight:SetAllPoints()
    button.Highlight:SetColorTexture(1, 1, 1, 0.12)
    button:SetScript("OnClick", function()
      local result = popup.results[index]
      if result then
        window.suppressAutocomplete = true
        window.Recipient:SetText(result.name)
        window.Recipient:SetCursorPosition(window.Recipient:GetNumLetters())
        window.suppressAutocomplete = nil
        popup:Hide()
        window.Note:SetFocus()
      end
    end)
    popup.buttons[index] = button
  end
  popup:Hide()
  return popup
end

local function SetSuggestionSelection(window, index)
  local popup = window.Autocomplete
  local count = #popup.results
  if count == 0 then return end
  popup.selectedIndex = ((index - 1) % count) + 1
  for buttonIndex, button in ipairs(popup.buttons) do
    if buttonIndex == popup.selectedIndex then button:LockHighlight() else button:UnlockHighlight() end
  end
end

local function UpdateAutocomplete(window)
  local popup = window.Autocomplete
  popup:Hide()
  wipe(popup.results)
  popup.selectedIndex = nil
  if window.suppressAutocomplete or not window:IsShown() or not window.Recipient:HasFocus() then return end
  if not C_AutoComplete or type(C_AutoComplete.GetAutoCompleteResults) ~= "function" then return end

  local text = window.Recipient:GetText()
  if text == "" then return end
  local ok, results = pcall(
    C_AutoComplete.GetAutoCompleteResults,
    text,
    8,
    window.Recipient:GetCursorPosition(),
    false,
    AUTOCOMPLETE_FLAGS,
    0
  )
  if not ok or type(results) ~= "table" or #results == 0 then return end

  for index = 1, math.min(8, #results) do popup.results[index] = results[index] end
  for index, button in ipairs(popup.buttons) do
    local result = popup.results[index]
    button:SetShown(result ~= nil)
    button.Text:SetText(result and result.name or "")
  end
  popup:Show()
end

local function UpdateRecipientStatus(window)
  local recipient = Store:Trim(window.Recipient:GetText())
  local recognized = IsRecognizedRecipient(recipient)
  if recipient == "" then
    window.RecipientStatus:SetText("")
  elseif recognized == false then
    window.RecipientStatus:SetText("Name is not currently recognized; it can still be saved.")
    window.RecipientStatus:SetTextColor(1, 0.82, 0)
  else
    window.RecipientStatus:SetText(recognized and "Recognized character" or "")
    window.RecipientStatus:SetTextColor(0.35, 1, 0.35)
  end
end

local function SelectEditorIcon(window, entry, button)
  if window.SelectedIconButton and window.SelectedIconButton ~= button then window.SelectedIconButton:SetChecked(false) end
  window.SelectedIconButton = button
  if button then button:SetChecked(true) end
  window.suppressIconUpdate = true
  window.IconName:SetText(entry.value)
  window.suppressIconUpdate = nil
  Icons:Apply(window.Preview, entry.value)
  window.IconError:SetText("")
end

local function RefreshIconButtons(window, force)
  local scrollOffset = window.IconScroll:GetVerticalScroll() or 0
  local firstRow = math.floor(scrollOffset / ICON_GRID_STEP)
  if not force and firstRow == window.DisplayedFirstRow then return end
  window.DisplayedFirstRow = firstRow
  window.IconButtonPool:ReleaseAll()
  window.SelectedIconButton = nil

  local firstIndex = firstRow * ICON_COLUMNS + 1
  local lastIndex = math.min(firstIndex + (ICON_COLUMNS * (ICON_VISIBLE_ROWS + 1)) - 1, #window.FilteredIcons)
  local masqueGroup = GetMasqueGroup("editor", "Contact Editor")
  local selectedValue = window.IconName:GetText():lower()

  for index = firstIndex, lastIndex do
    local button, isNew = window.IconButtonPool:Acquire()
    if isNew then
      InitializeVisualButton(button, ICON_BUTTON_SIZE)
      button:SetScript("OnClick", function(self) SelectEditorIcon(window, self.entry, self) end)
      button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.entry.label)
        GameTooltip:AddLine(self.entry.value, 0.6, 0.6, 0.6)
        GameTooltip:Show()
      end)
      button:SetScript("OnLeave", function() GameTooltip:Hide() end)
      AddButtonToMasque(button, masqueGroup)
    end
    local entry = window.FilteredIcons[index]
    button.entry = entry
    local zeroIndex = index - 1
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", (zeroIndex % ICON_COLUMNS) * ICON_GRID_STEP, -math.floor(zeroIndex / ICON_COLUMNS) * ICON_GRID_STEP)
    Icons:Apply(button.Icon, entry.value)
    button:SetChecked(entry.value:lower() == selectedValue)
    if button:GetChecked() then window.SelectedIconButton = button end
    button:Show()
  end
  if masqueGroup then masqueGroup:ReSkin(true) end
end

local function ApplyIconFilter(window)
  window.FilteredIcons = Icons:Filter(window.IconSearch:GetText(), window.IconCategory)
  local rows = math.max(1, math.ceil(#window.FilteredIcons / ICON_COLUMNS))
  window.IconCanvas:SetHeight(rows * ICON_GRID_STEP)
  window.IconScroll:SetVerticalScroll(0)
  window.DisplayedFirstRow = nil
  RefreshIconButtons(window, true)
end

local function ShowCategoryMenu(window)
  local description = MenuUtil.CreateRootMenuDescription(MenuVariants.GetDefaultContextMenuMixin())
  description:CreateRadio("All categories", function() return window.IconCategory == nil end, function()
    window.IconCategory = nil
    window.CategoryButton:SetText("Category: All")
    ApplyIconFilter(window)
  end)
  for _, category in ipairs(Icons:GetCategories()) do
    local option = category
    description:CreateRadio(option, function() return window.IconCategory == option end, function()
      window.IconCategory = option
      window.CategoryButton:SetText("Category: " .. option)
      ApplyIconFilter(window)
    end)
  end
  local anchor = CreateAnchor("TOPLEFT", window.CategoryButton, "BOTTOMLEFT", 0, 0)
  Menu.GetManager():OpenMenu(window.CategoryButton, description, anchor)
end

local function CreateEditor()
  local window = CreateFrame("Frame", "WhatevrOCDFavoriteContactsEditor", UIParent, "ButtonFrameTemplate")
  window:SetSize(480, 650)
  window:SetFrameStrata("DIALOG")
  window:SetClampedToScreen(true)
  window:Hide()
  tinsert(UISpecialFrames, window:GetName())

  window.Recipient = CreateLabeledEditBox(window, "Contact name:", 270, 128)
  window.Recipient:SetPoint("TOPLEFT", 135, -64)
  window.Note = CreateLabeledEditBox(window, "Contact note:", 270, 255)
  window.Note:SetPoint("TOP", window.Recipient, "BOTTOM", 0, -24)
  window.RecipientStatus = window:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  window.RecipientStatus:SetPoint("TOPLEFT", window.Recipient, "BOTTOMLEFT", 0, -2)
  window.RecipientStatus:SetPoint("RIGHT", window.Recipient)
  window.RecipientStatus:SetJustifyH("LEFT")

  window.Preview = window:CreateTexture(nil, "ARTWORK")
  window.Preview:SetSize(40, 40)
  window.Preview:SetPoint("TOPLEFT", 20, -52)

  window.IconName = CreateLabeledEditBox(window, "Custom icon:", 270, 160)
  window.IconName:SetPoint("TOP", window.Note, "BOTTOM", 0, -18)
  window.IconError = window:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  window.IconError:SetPoint("TOPLEFT", window.IconName, "BOTTOMLEFT", 0, -2)
  window.IconError:SetPoint("RIGHT", window.IconName)
  window.IconError:SetJustifyH("LEFT")
  window.IconError:SetTextColor(1, 0.2, 0.2)

  window.IconSearch = CreateLabeledEditBox(window, "Find icon:", 170, 64)
  window.IconSearch:SetPoint("TOPLEFT", window.IconName, "BOTTOMLEFT", 0, -27)
  window.CategoryButton = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
  window.CategoryButton:SetSize(140, 22)
  window.CategoryButton:SetPoint("LEFT", window.IconSearch, "RIGHT", 8, 0)
  window.CategoryButton:SetText("Category: All")
  window.CategoryButton:SetScript("OnClick", function() ShowCategoryMenu(window) end)

  window.IconScroll = CreateFrame("ScrollFrame", nil, window, "ScrollFrameTemplate")
  window.IconScroll:SetPoint("TOPLEFT", 55, -230)
  window.IconScroll:SetPoint("BOTTOMRIGHT", -48, 42)
  window.IconCanvas = CreateFrame("Frame", nil, window.IconScroll)
  window.IconCanvas:SetWidth(ICON_COLUMNS * ICON_GRID_STEP)
  window.IconCanvas:SetHeight(ICON_GRID_STEP)
  window.IconScroll:SetScrollChild(window.IconCanvas)
  window.IconButtonPool = CreateFramePool("CheckButton", window.IconCanvas, nil, function(_, button)
    button:Hide()
    button:ClearAllPoints()
    button:SetChecked(false)
    button.entry = nil
  end)
  window.FilteredIcons = {}

  window.CancelButton = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
  window.CancelButton:SetSize(90, 22)
  window.CancelButton:SetPoint("BOTTOMRIGHT", -8, 8)
  window.CancelButton:SetText(CANCEL)
  window.CancelButton:SetScript("OnClick", function() window:Hide() end)
  window.SaveButton = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
  window.SaveButton:SetSize(90, 22)
  window.SaveButton:SetPoint("RIGHT", window.CancelButton, "LEFT", -4, 0)
  window.SaveButton:SetText(SAVE)

  window.Autocomplete = CreateAutocompletePopup(window)
  window.Recipient:SetScript("OnTextChanged", function()
    UpdateRecipientStatus(window)
    UpdateAutocomplete(window)
  end)
  window.Recipient:SetScript("OnArrowPressed", function(_, key)
    if not window.Autocomplete:IsShown() then return end
    local index = window.Autocomplete.selectedIndex or (key == "UP" and 1 or 0)
    SetSuggestionSelection(window, index + (key == "UP" and -1 or 1))
  end)
  window.Recipient:SetScript("OnEnterPressed", function()
    local selected = window.Autocomplete.selectedIndex
    if selected and window.Autocomplete.results[selected] then
      window.Autocomplete.buttons[selected]:Click()
    else
      window.Note:SetFocus()
    end
  end)
  window.Recipient:SetScript("OnEscapePressed", function(self)
    window.Autocomplete:Hide()
    self:ClearFocus()
  end)
  window.Note:SetScript("OnEnterPressed", function() window.IconName:SetFocus() end)
  window.Note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  window.IconName:SetScript("OnTextChanged", function(self)
    if window.suppressIconUpdate then return end
    local valid = Icons:Apply(window.Preview, self:GetText())
    window.IconError:SetText(valid and "" or "Unknown icon or atlas")
  end)
  window.IconName:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  window.IconSearch:SetScript("OnTextChanged", function() ApplyIconFilter(window) end)
  window.IconSearch:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
  window.IconScroll:HookScript("OnVerticalScroll", function() RefreshIconButtons(window, false) end)

  window.SaveButton:SetScript("OnClick", function()
    local recipient = Store:Trim(window.Recipient:GetText())
    if recipient == "" then
      window.RecipientStatus:SetText("A contact name is required.")
      window.RecipientStatus:SetTextColor(1, 0.2, 0.2)
      window.Recipient:SetFocus()
      return
    end
    local icon = Store:Trim(window.IconName:GetText())
    local _, _, iconValid = Icons:Resolve(icon)
    if not iconValid then
      window.IconError:SetText("Choose a valid icon or atlas before saving.")
      window.IconName:SetFocus()
      return
    end
    Store:SaveContact(window.context, window.slot, window.contactID, recipient, icon, window.Note:GetText())
    window:Hide()
    UI:RefreshAll()
  end)

  window:SetScript("OnHide", function()
    window.Autocomplete:Hide()
    SetPanelsEnabled(true)
  end)
  ApplyIconFilter(window)
  return window
end

function UI:ShowEditor(context, slot)
  editor = editor or CreateEditor()
  local contact, contactID = Store:GetContact(context, slot)
  editor.context, editor.slot, editor.contactID = context, slot, contactID
  editor:SetTitle(contact and "Edit Contact" or "Create Contact")
  editor.suppressAutocomplete = true
  editor.Recipient:SetText(contact and contact.recipient or "")
  editor.suppressAutocomplete = nil
  editor.Note:SetText(contact and contact.note or "")
  editor.IconName:SetText(contact and contact.icon or DEFAULT_ICON)
  editor.IconSearch:SetText("")
  editor.IconCategory = nil
  editor.CategoryButton:SetText("Category: All")
  Icons:Apply(editor.Preview, editor.IconName:GetText())
  editor.IconError:SetText("")
  ApplyIconFilter(editor)
  editor:ClearAllPoints()
  editor:SetPoint("CENTER", UIParent, "CENTER")
  editor:Show()
  editor.Recipient:SetFocus()
  editor.Recipient:HighlightText()
  SetPanelsEnabled(false)
end

local function RequestRemove(context, slot)
  SetPanelsEnabled(false)
  local popup = StaticPopup_Show(DELETE_DIALOG, nil, nil, { context = context, slot = slot })
  if not popup then SetPanelsEnabled(true) end
end

local function ShowContextMenu(button)
  local context, slot = button.container.context, button.slot
  local contact = Store:GetContact(context, slot)
  local description = MenuUtil.CreateRootMenuDescription(MenuVariants.GetDefaultContextMenuMixin())
  if contact then
    description:CreateButton(EDIT, function() UI:ShowEditor(context, slot) end)
    description:CreateButton(REMOVE or DELETE, function() RequestRemove(context, slot) end)
  else
    description:CreateButton(CREATE, function() UI:ShowEditor(context, slot) end)
  end
  local anchor = CreateAnchor("TOPLEFT", button, "BOTTOMLEFT", 0, 0)
  Menu.GetManager():OpenMenu(button, description, anchor)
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
    self.Icon:SetVertexColor(1, 1, 1, self.disabled and 0.5 or 1)
  end
  button:SetScript("OnClick", function(self, mouseButton)
    if mouseButton == "RightButton" then ShowContextMenu(self); return end
    local contact = Store:GetContact(container.context, slot)
    if contact and container.onSelect then container.onSelect(contact) end
  end)
  button:SetScript("OnDoubleClick", function(self, mouseButton)
    if mouseButton == "LeftButton" and not Store:GetContact(container.context, slot) then UI:ShowEditor(container.context, slot) end
  end)
  button:SetScript("OnEnter", ShowContactTooltip)
  button:SetScript("OnLeave", HideContactTooltip)
  button:SetScript("OnDragStart", BeginDrag)
  button:SetScript("OnDragStop", FinishDrag)
  button:SetScript("OnReceiveDrag", function()
    if dragState then return end
    local contact = Store:GetContact(container.context, slot)
    if contact and container.onDropItem and CursorHasItem() then
      container.onSelect(contact)
      container.onDropItem()
    end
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
  container:SetSize(
    layout.columns * (BUTTON_SIZE + BUTTON_SPACING),
    layout.rows * (BUTTON_SIZE + BUTTON_SPACING)
  )
  container.context = context
  container.onSelect = onSelect
  container.onDropItem = onDropItem
  container.buttons = {}
  container.masqueGroup = GetMasqueGroup(context, layout.label)
  for slot = 1, Store:GetSlotLimit(context) do container.buttons[slot] = CreateContactButton(container, slot) end
  containers[context] = container
  RefreshContainer(container)
  if container.masqueGroup then container.masqueGroup:ReSkin(true) end
  return container
end

function UI:GetContainer(context)
  return containers[context]
end

function UI:HideEditor(context)
  if editor and editor:IsShown() and (not context or editor.context == context) then editor:Hide() end
end

function UI:Initialize()
  masque = _G.LibStub and _G.LibStub("Masque", true) or nil
  StaticPopupDialogs[DELETE_DIALOG] = {
    text = "Remove this contact from the current panel?",
    button1 = YES,
    button2 = NO,
    OnAccept = function(_, data)
      if data then Store:RemovePlacement(data.context, data.slot); UI:RefreshAll() end
    end,
    OnHide = function() SetPanelsEnabled(true) end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }
end

function UI:Shutdown()
  CancelDrag()
  self:HideEditor()
  for _, container in pairs(containers) do container:Hide() end
end
