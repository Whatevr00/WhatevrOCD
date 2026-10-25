local ADDON_NAME, core = ...

local FavoriteContacts = core.FavoriteContacts
local Store, Icons = FavoriteContacts.Store, FavoriteContacts.Icons

local UI = {}
FavoriteContacts.UI = UI

local DEFAULT_ICON = "INV_Misc_GroupLooking"
local EMPTY_ICON = 4701874
local BUTTON_SIZE, BUTTON_SPACING = 36, 3
local ICON_BUTTON_SIZE, ICON_GRID_STEP, ICON_COLUMNS = 42, 45, 8
local DELETE_DIALOG = ADDON_NAME .. "_FAVORITE_CONTACTS_DELETE"
local LAYOUTS = {
  mail = { columns = 2, rows = 11, label = "Mail" },
  craftOrder = { columns = 1, rows = 11, label = "Crafting Order" },
}

local containers = {}
local masque, masqueGroups = nil, {}
local manager, editor
local dragState, dragIcon
local failedWindows = {}
local SafeMethod = assert(core.SafeMethod, "WhatevrOCD safe method helper must load first")

local function ConstructWindow(id, constructor)
  if failedWindows[id] then return nil end
  local result
  local succeeded = core:RunProtected("favoriteContacts.window." .. id,
    "Favorite Contacts " .. id .. " window construction", function()
      result = constructor()
    end)
  if succeeded and result then return result end
  failedWindows[id] = true
  local partial = _G[id]
  if partial and type(partial.Hide) == "function" then pcall(partial.Hide, partial) end
  return nil
end

local function HideButtonFramePortrait(frame)
  if frame.PortraitContainer then frame.PortraitContainer:Hide() end
  if frame.portrait then frame.portrait:Hide() end
end

local function GetMasqueGroup(key, label)
  if not masque then return nil end
  if not masqueGroups[key] then
    local succeeded, group = SafeMethod(masque, "Group", ADDON_NAME, "Favorite Contacts", label)
    if succeeded then masqueGroups[key] = group end
  end
  return masqueGroups[key]
end

local function InitializeVisualButton(button, size)
  button:SetSize(size, size)
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", 3, -3)
  icon:SetPoint("BOTTOMRIGHT", -3, 3)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  button:SetNormalAtlas("UI-HUD-ActionBar-IconFrame")
  local normal = button:GetNormalTexture()
  normal:ClearAllPoints()
  normal:SetAllPoints()
  button:SetPushedAtlas("UI-HUD-ActionBar-IconFrame-Down")
  local pushed = button:GetPushedTexture()
  pushed:ClearAllPoints()
  pushed:SetAllPoints()
  button:SetHighlightAtlas("UI-HUD-ActionBar-IconFrame-Mouseover", "ADD")
  local highlight = button:GetHighlightTexture()
  highlight:ClearAllPoints()
  highlight:SetAllPoints()
  local checked
  if type(button.SetCheckedTexture) == "function" then
    button:SetCheckedAtlas("UI-HUD-ActionBar-IconFrame-Mouseover", "ADD")
    checked = button:GetCheckedTexture()
    checked:ClearAllPoints()
    checked:SetAllPoints()
  end
  button.Icon, button.Normal, button.Pushed, button.Highlight, button.Checked = icon, normal, pushed, highlight, checked
  return button
end

local function CreateVisualButton(parent, size)
  return InitializeVisualButton(CreateFrame("Button", nil, parent), size)
end

local function AddButtonToMasque(button, group)
  if not group then return end
  SafeMethod(group, "AddButton", button, {
    Icon = button.Icon, Normal = button.Normal, Pushed = button.Pushed,
    Highlight = button.Highlight, Checked = button.Checked,
  }, "Action")
end

local function RefreshContainer(container)
  for slot, button in ipairs(container.buttons) do
    local contact = Store:GetContact(container.context, slot)
    if contact then
      Icons:Apply(button.Icon, contact.icon)
    else
      button.Icon:SetTexture(EMPTY_ICON)
      button.Icon:SetTexCoord(0, 1, 0, 1)
    end
    button.Icon:SetVertexColor(1, 1, 1, button.disabled and 0.5 or 1)
  end
  if container.masqueGroup then SafeMethod(container.masqueGroup, "ReSkin", true) end
end

function UI:RefreshAll()
  for _, container in pairs(containers) do RefreshContainer(container) end
  if manager and manager:IsShown() then self:RefreshManager() end
end

local function ShowContactTooltip(button)
  local contact = Store:GetContact(button.container.context, button.slot)
  GameTooltip:SetOwner(button, "ANCHOR_NONE")
  GameTooltip:SetPoint("TOPLEFT", button, "TOPRIGHT", 6, 2)
  if contact then
    GameTooltip:SetText(contact.recipient)
    if contact.note and contact.note ~= "" then
      GameTooltip:AddLine(contact.note, GRAY_FONT_COLOR.r, GRAY_FONT_COLOR.g, GRAY_FONT_COLOR.b, true)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Drag to reorder", 0.6, 0.8, 1)
  else
    GameTooltip:SetText("Empty contact slot")
  end
  GameTooltip:AddLine("Manage contacts in WhatevrOCD settings", 0.6, 0.8, 1)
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
    local scale, x, y = UIParent:GetEffectiveScale(), GetCursorPosition()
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
      for _, button in ipairs(container.buttons) do if button:IsMouseOver() then return button end end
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
  local source, target = dragState, FindDropTarget()
  CancelDrag()
  if not target or target.disabled then return end
  local targetContact = Store:GetContact(target.container.context, target.slot)
  local copy = IsShiftKeyDown() and targetContact == nil
  if Store:MovePlacement(source.context, source.slot, target.container.context, target.slot, copy) then UI:RefreshAll() end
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

local function RefreshIconButtons(picker)
  local filtered = Icons:Filter(picker.IconSearch:GetText())
  local selectedValue = tostring(picker.owner.selectedIcon or ""):lower()
  for _, button in ipairs(picker.IconButtons) do button:Hide() end
  for index, entry in ipairs(filtered) do
    local button = picker.ButtonByEntry[entry]
    local zeroIndex = index - 1
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", (zeroIndex % ICON_COLUMNS) * ICON_GRID_STEP, -math.floor(zeroIndex / ICON_COLUMNS) * ICON_GRID_STEP)
    button:SetChecked(tostring(entry.value):lower() == selectedValue)
    button:Show()
  end
end

local function CreateIconPicker(owner)
  local picker = CreateFrame("Frame", "WhatevrOCDFavoriteContactsIconPicker", UIParent, "ButtonFrameTemplate")
  picker:SetSize(430, 510)
  picker:SetFrameStrata("FULLSCREEN_DIALOG")
  picker:SetFrameLevel(owner:GetFrameLevel() + 20)
  picker:SetClampedToScreen(true)
  picker:SetTitle("Choose Class or Specialization Icon")
  picker.owner = owner
  HideButtonFramePortrait(picker)
  picker.IconSearch = CreateLabeledEditBox(picker, "Find icon:", 250, 64)
  picker.IconSearch:SetPoint("TOPLEFT", 135, -64)
  picker.IconGrid = CreateFrame("Frame", nil, picker)
  picker.IconGrid:SetPoint("TOPLEFT", 31, -100)
  picker.IconGrid:SetSize(ICON_COLUMNS * ICON_GRID_STEP, 8 * ICON_GRID_STEP)
  picker.IconButtons, picker.ButtonByEntry = {}, {}
  local masqueGroup = GetMasqueGroup("picker", "Contact Icon Picker")
  for _, entry in ipairs(Icons:Filter("")) do
    local button = InitializeVisualButton(CreateFrame("CheckButton", nil, picker.IconGrid), ICON_BUTTON_SIZE)
    button.entry = entry
    button:SetScript("OnClick", function(self)
      owner.selectedIcon = self.entry.value
      Icons:Apply(owner.IconButton.Icon, self.entry.value)
      picker:Hide()
    end)
    button:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(self.entry.label)
      GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    AddButtonToMasque(button, masqueGroup)
    Icons:Apply(button.Icon, entry.value)
    picker.IconButtons[#picker.IconButtons + 1], picker.ButtonByEntry[entry] = button, button
  end
  if masqueGroup then SafeMethod(masqueGroup, "ReSkin", true) end
  picker.CloseButton = CreateFrame("Button", nil, picker, "SharedButtonTemplate")
  picker.CloseButton:SetSize(90, 22)
  picker.CloseButton:SetPoint("BOTTOMRIGHT", -8, 8)
  picker.CloseButton:SetText(CLOSE)
  picker.CloseButton:SetScript("OnClick", function() picker:Hide() end)
  picker.IconSearch:SetScript("OnTextChanged", function() RefreshIconButtons(picker) end)
  picker.IconSearch:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
  picker:SetScript("OnHide", function()
    GameTooltip:Hide()
    if owner.pickerOpen then owner.pickerOpen = nil; owner:Show() end
  end)
  picker:Hide()
  tinsert(UISpecialFrames, picker:GetName())
  RefreshIconButtons(picker)
  return picker
end

local function CreateIconPreview(parent, size)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(size, size)
  button.Icon = button:CreateTexture(nil, "ARTWORK")
  button.Icon:SetPoint("TOPLEFT", 3, -3)
  button.Icon:SetPoint("BOTTOMRIGHT", -3, 3)
  button:SetNormalAtlas("UI-HUD-ActionBar-IconFrame")
  local normal = button:GetNormalTexture()
  normal:ClearAllPoints()
  normal:SetAllPoints()
  button:SetHighlightAtlas("UI-HUD-ActionBar-IconFrame-Mouseover", "ADD")
  return button
end

local function CreateEditor()
  local window = CreateFrame("Frame", "WhatevrOCDFavoriteContactsEditor", UIParent, "ButtonFrameTemplate")
  window:SetSize(430, 250)
  window:SetFrameStrata("FULLSCREEN_DIALOG")
  window:SetClampedToScreen(true)
  HideButtonFramePortrait(window)
  window:Hide()
  tinsert(UISpecialFrames, window:GetName())
  window.Recipient = CreateLabeledEditBox(window, "Contact name:", 250, 128)
  window.Recipient:SetPoint("TOPLEFT", 135, -64)
  window.Note = CreateLabeledEditBox(window, "Contact note:", 250, 255)
  window.Note:SetPoint("TOP", window.Recipient, "BOTTOM", 0, -28)
  window.Hint = window:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  window.Hint:SetPoint("TOPLEFT", window.Recipient, "BOTTOMLEFT", 0, -3)
  window.Hint:SetText("Include -Realm for characters on another realm.")
  window.IconButton = CreateIconPreview(window, 44)
  window.IconButton:SetPoint("TOPLEFT", 135, -153)
  window.IconLabel = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  window.IconLabel:SetText("Icon:")
  window.IconLabel:SetWidth(90)
  window.IconLabel:SetJustifyH("RIGHT")
  window.IconLabel:SetPoint("RIGHT", window.IconButton, "LEFT", -10, 0)
  window.IconHint = window:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  window.IconHint:SetPoint("LEFT", window.IconButton, "RIGHT", 8, 0)
  window.IconHint:SetText("Choose a class or specialization icon")
  window.CancelButton = CreateFrame("Button", nil, window, "SharedButtonTemplate")
  window.CancelButton:SetSize(90, 22)
  window.CancelButton:SetPoint("BOTTOMRIGHT", -8, 8)
  window.CancelButton:SetText(CANCEL)
  window.CancelButton:SetScript("OnClick", function() window:Hide() end)
  window.SaveButton = CreateFrame("Button", nil, window, "SharedButtonTemplate")
  window.SaveButton:SetSize(90, 22)
  window.SaveButton:SetPoint("RIGHT", window.CancelButton, "LEFT", -4, 0)
  window.SaveButton:SetText(SAVE)
  window.IconPicker = CreateIconPicker(window)
  window.IconButton:SetScript("OnClick", function()
    local picker = window.IconPicker
    if picker.IconSearch:GetText() ~= "" then picker.IconSearch:SetText("") else RefreshIconButtons(picker) end
    picker:ClearAllPoints()
    picker:SetPoint("CENTER", UIParent, "CENTER")
    window.pickerOpen = true
    window:Hide()
    picker:Show()
    picker.IconSearch:SetFocus()
  end)
  window.SaveButton:SetScript("OnClick", function()
    local id = Store:SaveContact(window.contactID, window.Recipient:GetText(), window.selectedIcon, window.Note:GetText())
    if not id then
      window.Hint:SetText("Enter a contact name before saving.")
      window.Hint:SetTextColor(1, 0.2, 0.2)
      return
    end
    window:Hide()
    UI:RefreshAll()
  end)
  window:SetScript("OnHide", function()
    if window.pickerOpen then return end
    window.IconPicker:Hide()
    if window.returnToManager and manager then
      window.returnToManager = nil
      manager:Show()
    end
  end)
  return window
end

function UI:ShowContactEditor(id)
  editor = editor or ConstructWindow("WhatevrOCDFavoriteContactsEditor", CreateEditor)
  if not editor then return false end
  local contact = id and Store:GetContactByID(id) or nil
  editor.contactID = id
  editor.returnToManager = manager and manager:IsShown()
  if editor.returnToManager then manager:Hide() end
  local isCharacter = contact and contact.kind == "character"
  editor:SetTitle(isCharacter and "Edit Account Character" or (contact and "Edit Manual Contact" or "Add Manual Contact"))
  editor.Recipient:SetText(contact and contact.recipient or "")
  editor.Recipient:SetEnabled(not isCharacter)
  editor.Note:SetText(contact and contact.note or "")
  editor.selectedIcon = contact and contact.icon or DEFAULT_ICON
  editor.Hint:SetText(isCharacter
    and "Name-Realm is recorded automatically. Your icon choice will be preserved."
    or "Include -Realm for characters on another realm.")
  editor.Hint:SetTextColor(0.5, 0.5, 0.5)
  Icons:Apply(editor.IconButton.Icon, editor.selectedIcon)
  editor:ClearAllPoints()
  editor:SetPoint("CENTER", UIParent, "CENTER")
  editor:Show()
  if isCharacter then editor.Note:SetFocus()
  else editor.Recipient:SetFocus(); editor.Recipient:HighlightText() end
  return true
end

local function ShowCapacityError(context)
  local label = LAYOUTS[context] and LAYOUTS[context].label or "Contact"
  if UIErrorsFrame then UIErrorsFrame:AddMessage(label .. " contact slots are full.", 1, 0.2, 0.2) end
end

local function SetAssignment(id, context, assigned)
  local ok, reason = Store:SetAssigned(context, id, assigned)
  if not ok and reason == "full" then ShowCapacityError(context) end
  UI:RefreshAll()
end

local function CreateManagerRow(parent)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(40)
  row.Icon = row:CreateTexture(nil, "ARTWORK")
  row.Icon:SetSize(32, 32)
  row.Icon:SetPoint("LEFT", 4, 0)
  row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  row.Name:SetPoint("LEFT", row.Icon, "RIGHT", 8, 7)
  row.Name:SetWidth(225)
  row.Name:SetJustifyH("LEFT")
  row.Type = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  row.Type:SetPoint("TOPLEFT", row.Name, "BOTTOMLEFT", 0, -2)
  row.Type:SetWidth(225)
  row.Type:SetJustifyH("LEFT")
  row.Mail = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
  row.Mail:SetSize(24, 24)
  row.Mail:SetPoint("LEFT", 280, 0)
  row.MailUp = CreateFrame("Button", nil, row, "SharedButtonTemplate")
  row.MailUp:SetSize(22, 22)
  row.MailUp:SetPoint("LEFT", row.Mail, "RIGHT", 1, 0)
  row.MailUp:SetText("^")
  row.MailDown = CreateFrame("Button", nil, row, "SharedButtonTemplate")
  row.MailDown:SetSize(22, 22)
  row.MailDown:SetPoint("LEFT", row.MailUp, "RIGHT", 1, 0)
  row.MailDown:SetText("v")
  row.MailOrder = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  row.MailOrder:SetPoint("LEFT", row.MailDown, "RIGHT", 4, 0)
  row.MailOrder:SetWidth(34)
  row.MailOrder:SetJustifyH("LEFT")
  row.Craft = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
  row.Craft:SetSize(24, 24)
  row.Craft:SetPoint("LEFT", 395, 0)
  row.CraftUp = CreateFrame("Button", nil, row, "SharedButtonTemplate")
  row.CraftUp:SetSize(22, 22)
  row.CraftUp:SetPoint("LEFT", row.Craft, "RIGHT", 1, 0)
  row.CraftUp:SetText("^")
  row.CraftDown = CreateFrame("Button", nil, row, "SharedButtonTemplate")
  row.CraftDown:SetSize(22, 22)
  row.CraftDown:SetPoint("LEFT", row.CraftUp, "RIGHT", 1, 0)
  row.CraftDown:SetText("v")
  row.CraftOrder = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  row.CraftOrder:SetPoint("LEFT", row.CraftDown, "RIGHT", 4, 0)
  row.CraftOrder:SetWidth(34)
  row.CraftOrder:SetJustifyH("LEFT")
  row.Edit = CreateFrame("Button", nil, row, "SharedButtonTemplate")
  row.Edit:SetSize(48, 22)
  row.Edit:SetPoint("LEFT", 505, 0)
  row.Edit:SetText("Edit")
  row.Delete = CreateFrame("Button", nil, row, "SharedButtonTemplate")
  row.Delete:SetSize(58, 22)
  row.Delete:SetPoint("LEFT", row.Edit, "RIGHT", 4, 0)
  return row
end

local function RefreshManagerRow(row, entry)
  local id, contact = entry.id, entry.contact
  Icons:Apply(row.Icon, contact.icon)
  row.Name:SetText(contact.recipient)
  row.Type:SetText(contact.kind == "character" and "Account character" or (contact.note ~= "" and contact.note or "Manual contact"))
  local mailAssigned, craftAssigned = Store:IsAssigned("mail", id), Store:IsAssigned("craftOrder", id)
  row.Mail:SetChecked(mailAssigned)
  row.Craft:SetChecked(craftAssigned)
  row.MailOrder:SetText(mailAssigned and ("#" .. tostring(Store:GetOrder("mail", id))) or "")
  row.CraftOrder:SetText(craftAssigned and ("#" .. tostring(Store:GetOrder("craftOrder", id))) or "")
  row.Mail:SetScript("OnClick", function(self) SetAssignment(id, "mail", self:GetChecked()) end)
  row.Craft:SetScript("OnClick", function(self) SetAssignment(id, "craftOrder", self:GetChecked()) end)
  row.MailUp:SetEnabled(mailAssigned)
  row.MailDown:SetEnabled(mailAssigned)
  row.CraftUp:SetEnabled(craftAssigned)
  row.CraftDown:SetEnabled(craftAssigned)
  row.MailUp:SetScript("OnClick", function() Store:MoveContact("mail", id, -1); UI:RefreshAll() end)
  row.MailDown:SetScript("OnClick", function() Store:MoveContact("mail", id, 1); UI:RefreshAll() end)
  row.CraftUp:SetScript("OnClick", function() Store:MoveContact("craftOrder", id, -1); UI:RefreshAll() end)
  row.CraftDown:SetScript("OnClick", function() Store:MoveContact("craftOrder", id, 1); UI:RefreshAll() end)
  row.Edit:Show()
  row.Edit:SetScript("OnClick", function() UI:ShowContactEditor(id) end)
  row.Delete:SetText(contact.kind == "character" and "Forget" or "Delete")
  row.Delete:SetScript("OnClick", function()
    local popup = StaticPopup_Show(DELETE_DIALOG, contact.recipient, nil, id)
    if popup then
      popup:SetFrameStrata("FULLSCREEN_DIALOG")
      popup:SetFrameLevel((manager and manager:GetFrameLevel() or 0) + 20)
    end
  end)
  row:Show()
end

local function CreateManager()
  local window = CreateFrame("Frame", "WhatevrOCDFavoriteContactsManager", UIParent, "ButtonFrameTemplate")
  window:SetSize(680, 520)
  window:SetFrameStrata("FULLSCREEN_DIALOG")
  window:SetFrameLevel(100)
  window:SetClampedToScreen(true)
  window:SetTitle("Favorite Contacts")
  HideButtonFramePortrait(window)
  window:Hide()
  tinsert(UISpecialFrames, window:GetName())
  window.Info = window:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  window.Info:SetPoint("TOPLEFT", 28, -58)
  window.Info:SetPoint("RIGHT", -28, 0)
  window.Info:SetJustifyH("LEFT")
  window.Info:SetText("Characters are learned automatically when you log into them. Choose where each contact appears and use the arrows to set its order.")
  local headers = {
    { "Contact", 32 }, { "Mail", 302 }, { "Crafting", 405 }, { "Manage", 525 },
  }
  for _, header in ipairs(headers) do
    local text = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    text:SetPoint("TOPLEFT", header[2], -93)
    text:SetText(header[1])
  end
  window.Scroll = CreateFrame("ScrollFrame", nil, window)
  window.Scroll:SetPoint("TOPLEFT", 24, -112)
  window.Scroll:SetPoint("BOTTOMRIGHT", -48, 52)
  window.Content = CreateFrame("Frame", nil, window.Scroll)
  window.Content:SetWidth(610)
  window.Content:SetHeight(1)
  window.Scroll:SetScrollChild(window.Content)
  window.ScrollBar = CreateFrame("EventFrame", nil, window.Scroll, "MinimalScrollBar")
  window.ScrollBar:SetPoint("TOPLEFT", window.Scroll, "TOPRIGHT", 5, 0)
  window.ScrollBar:SetPoint("BOTTOMLEFT", window.Scroll, "BOTTOMRIGHT", 5, 0)
  ScrollUtil.InitScrollFrameWithScrollBar(window.Scroll, window.ScrollBar)
  window.Rows = {}
  window.Add = CreateFrame("Button", nil, window, "SharedButtonTemplate")
  window.Add:SetSize(150, 24)
  window.Add:SetPoint("BOTTOMLEFT", 24, 15)
  window.Add:SetText("Add Manual Contact")
  window.Add:SetScript("OnClick", function() UI:ShowContactEditor() end)
  window.Close = CreateFrame("Button", nil, window, "SharedButtonTemplate")
  window.Close:SetSize(90, 24)
  window.Close:SetPoint("BOTTOMRIGHT", -24, 15)
  window.Close:SetText(CLOSE)
  window.Close:SetScript("OnClick", function() window:Hide() end)
  window:SetScript("OnShow", function() UI:RefreshManager() end)
  return window
end

function UI:RefreshManager()
  if not manager then return end
  local contacts = Store:GetContacts()
  for index, entry in ipairs(contacts) do
    local row = manager.Rows[index]
    if not row then
      row = CreateManagerRow(manager.Content)
      manager.Rows[index] = row
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -((index - 1) * 40))
    row:SetPoint("RIGHT", manager.Content, "RIGHT", 0, 0)
    RefreshManagerRow(row, entry)
  end
  for index = #contacts + 1, #manager.Rows do manager.Rows[index]:Hide() end
  manager.Content:SetHeight(math.max(1, #contacts * 40))
  manager.Empty:SetShown(#contacts == 0)
end

function UI:OpenManager()
  manager = manager or ConstructWindow("WhatevrOCDFavoriteContactsManager", CreateManager)
  if not manager then return false end
  if not manager.Empty then
    manager.Empty = manager.Content:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    manager.Empty:SetPoint("TOPLEFT", 8, -12)
    manager.Empty:SetText("No contacts recorded yet. Log into an alt or add a manual contact.")
  end
  manager:ClearAllPoints()
  manager:SetPoint("CENTER", UIParent, "CENTER")
  manager:Show()
  manager:Raise()
  self:RefreshManager()
  return true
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
    self:SetButtonState("NORMAL", false)
    self:UnlockHighlight()
    self.Pushed:Hide()
    self.Highlight:Hide()
    self.Icon:SetVertexColor(1, 1, 1, self.disabled and 0.5 or 1)
  end
  button:SetScript("OnClick", function(_, mouseButton)
    local contact = Store:GetContact(container.context, slot)
    if mouseButton == "LeftButton" and contact and container.onSelect then container.onSelect(contact) end
  end)
  button:SetScript("OnEnter", ShowContactTooltip)
  button:SetScript("OnLeave", HideContactTooltip)
  button:SetScript("OnDragStart", BeginDrag)
  button:SetScript("OnDragStop", FinishDrag)
  button:SetScript("OnReceiveDrag", function()
    if dragState then return end
    local contact = Store:GetContact(container.context, slot)
    if contact and container.onDropItem and CursorHasItem() then container.onSelect(contact); container.onDropItem() end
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
  container:SetSize(layout.columns * (BUTTON_SIZE + BUTTON_SPACING), layout.rows * (BUTTON_SIZE + BUTTON_SPACING))
  container.context, container.onSelect, container.onDropItem = context, onSelect, onDropItem
  container.buttons, container.masqueGroup = {}, GetMasqueGroup(context, layout.label)
  for slot = 1, Store:GetSlotLimit(context) do container.buttons[slot] = CreateContactButton(container, slot) end
  containers[context] = container
  RefreshContainer(container)
  if container.masqueGroup then SafeMethod(container.masqueGroup, "ReSkin", true) end
  return container
end

function UI:HideEditor(context)
  if context then return end
  if editor then editor.pickerOpen = nil; editor:Hide(); editor.IconPicker:Hide() end
end

function UI:Initialize()
  local succeeded, library = pcall(function() return _G.LibStub and _G.LibStub("Masque", true) or nil end)
  masque = succeeded and library or nil
  StaticPopupDialogs[DELETE_DIALOG] = {
    text = "Remove %s from Favorite Contacts?",
    button1 = YES, button2 = NO,
    OnAccept = function(_, id) Store:DeleteContact(id); UI:RefreshAll() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  }
end

function UI:Shutdown()
  CancelDrag()
  if type(StaticPopup_Hide) == "function" then StaticPopup_Hide(DELETE_DIALOG) end
  GameTooltip:Hide()
  self:HideEditor()
  if manager then manager:Hide() end
  for _, container in pairs(containers) do container:Hide() end
end
