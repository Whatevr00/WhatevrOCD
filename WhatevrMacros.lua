local _, core = ...
local OWNER, RECENT_LIMIT = "macros", 12
core:RegisterDatabaseRootKey("account", OWNER)
core:RegisterDatabaseRootKey("character", OWNER)

local Macros = {}
core.Macros = Macros
local enabled, installed, hooksInstalled = false, false, false
local account, character, snapshot, favoritesByID = nil, nil, {}, {}
local browser, recent, favoriteButton, eventFrame, editor
local Refresh, QueueRefresh, Install, DrawEditor
local observedLabelSources = setmetatable({}, { __mode = "k" })
local originalLayout, appliedWidth, appliedHeight = {}, nil, nil
local PANEL_WIDTH, PANEL_HEIGHT, EDITOR_HEIGHT = 480, 700, 284
local BACKGROUND_R, BACKGROUND_G, BACKGROUND_B = 34 / 255, 31 / 255, 27 / 255

local function Combat()
  return InCombatLockdown and InCombatLockdown()
end

local function AccountLimit()
  return Constants and Constants.MacroConsts and Constants.MacroConsts.MAX_ACCOUNT_MACROS or MAX_ACCOUNT_MACROS or 120
end

local function NormalizeIcon(icon)
  if type(icon) == "string" then
    if #icon == 0 or #icon > 260 then return nil end
    icon = tonumber(icon) or icon:lower():gsub("/", "\\")
    if type(icon) == "string" and icon:find("inv_misc_questionmark", 1, true) then return nil end
  end
  if type(icon) == "number" then
    if icon ~= icon or icon < 1 or icon == math.huge or icon % 1 ~= 0 or icon == 134400 then return nil end
  elseif type(icon) ~= "string" then
    return nil
  end
  return icon
end

local function NormalizeFavorites(source, scope)
  local favorites = {}
  if type(source) == "table" then
    for _, value in ipairs(source) do
      if type(value) == "table" and value.scope == scope
        and type(value.name) == "string" and #value.name <= 128
        and type(value.body) == "string" and #value.body <= 4096 then
        favorites[#favorites + 1] = {
          scope = scope, name = value.name, body = value.body, icon = NormalizeIcon(value.icon),
          lastID = type(value.lastID) == "number" and value.lastID > 0 and value.lastID <= 1000
            and value.lastID % 1 == 0 and value.lastID or nil,
        }
        if #favorites == 300 then break end
      end
    end
  end
  return favorites
end

local function Database()
  WhatevrOCDDB = type(WhatevrOCDDB) == "table" and WhatevrOCDDB or {}
  WhatevrOCDCharDB = type(WhatevrOCDCharDB) == "table" and WhatevrOCDCharDB or {}
  if account == WhatevrOCDDB[OWNER] and character == WhatevrOCDCharDB[OWNER] and account and character then return end
  account = type(WhatevrOCDDB[OWNER]) == "table" and WhatevrOCDDB[OWNER] or {}
  character = type(WhatevrOCDCharDB[OWNER]) == "table" and WhatevrOCDCharDB[OWNER] or {}
  local icons, seen = {}, {}
  if type(account.recentIcons) == "table" then
    for _, value in ipairs(account.recentIcons) do
      local icon = NormalizeIcon(value)
      if icon and not seen[icon] then
        icons[#icons + 1], seen[icon] = icon, true
        if #icons == RECENT_LIMIT then break end
      end
    end
  end
  -- An empty alt must not block migration of the main's existing favorites.
  -- Once seeded (or edited), even an empty shared list is authoritative so an
  -- older character's local choices cannot resurrect a shared unfavorite.
  local sharedFavorites = NormalizeFavorites(account.favorites, "account")
  local initialized = account.favoritesInitialized == true or #sharedFavorites > 0
    or (type(account.favorites) == "table" and account.favoritesInitialized ~= false)
  if not initialized then
    local legacy = NormalizeFavorites(character.favorites, "account")
    if #legacy > 0 then sharedFavorites, initialized = legacy, true end
  end
  account.recentIcons = icons
  account.favorites, account.favoritesInitialized = sharedFavorites, initialized
  character.favorites = NormalizeFavorites(character.favorites, "character")
  character.collapsed = type(character.collapsed) == "table" and character.collapsed or {}
  for key, value in pairs(character.collapsed) do
    if (key ~= "account" and key ~= "character") or value ~= true then character.collapsed[key] = nil end
  end
  core:PruneDatabaseTable(account, { recentIcons = true, favorites = true, favoritesInitialized = true })
  core:PruneDatabaseTable(character, { favorites = true, collapsed = true })
  WhatevrOCDDB[OWNER], WhatevrOCDCharDB[OWNER] = account, character
end

local function FavoriteList(scope)
  return scope == "account" and account.favorites or character.favorites
end

local function ReadMacros()
  local result = {}
  local numAccount, numCharacter = GetNumMacros()
  for _, scope in ipairs({ "account", "character" }) do
    local base, count = scope == "account" and 0 or AccountLimit(), scope == "account" and numAccount or numCharacter
    for index = 1, count do
      local id = base + index
      local name, icon, body = GetMacroInfo(id)
      if name then result[id] = { id = id, scope = scope, name = name, icon = icon, body = body or "" } end
    end
  end
  return result
end

local function UniqueMatch(record, candidates, claimed, exact, equivalentDuplicates)
  local found, count, preferred, sameIcon, iconCount, preferredIcon = nil, 0, nil, nil, 0, nil
  for id, macro in pairs(candidates) do
    if not claimed[id] and record.scope == macro.scope and record.name == macro.name
      and (not exact or record.body == macro.body) then
      count = count + 1
      if not found or id < found then found = id end
      if id == record.lastID then preferred = id end
      if NormalizeIcon(macro.icon) == NormalizeIcon(record.icon) then
        iconCount = iconCount + 1
        if not sameIcon or id < sameIcon then sameIcon = id end
        if id == record.lastID then preferredIcon = id end
      end
    end
  end
  if count == 1 then return found end
  if exact and equivalentDuplicates and count > 1 then
    -- Only equivalent name/body matches may use a slot hint. Prefer the saved icon
    -- when duplicate macro texts use different icons; identical copies behave alike.
    if iconCount > 0 then return preferredIcon or sameIcon end
    return preferred or found
  end
end

function Macros:Reconcile()
  Database()
  local nextSnapshot, claimed, matched = ReadMacros(), {}, {}
  local favorites = {}
  for _, list in ipairs({ account.favorites, character.favorites }) do
    for _, record in ipairs(list) do favorites[#favorites + 1] = record end
  end
  -- Match full identities before accepting body edits with an unchanged, unique name.
  -- Never use a bare slot number or just the body: deleting a macro can shift both.
  for _, exact in ipairs({ true, false }) do
    for _, record in ipairs(favorites) do
      if not matched[record] then
        local id = UniqueMatch(record, nextSnapshot, claimed, exact, true)
        if id then
          local macro = nextSnapshot[id]
          matched[record], claimed[id] = true, record
          record.name, record.body, record.icon = macro.name, macro.body, NormalizeIcon(macro.icon)
          record.lastID = id
        end
      end
    end
  end
  snapshot, favoritesByID = nextSnapshot, claimed
end

function Macros:GetGroups(scope)
  local favorites, others = {}, {}
  for _, macro in pairs(snapshot) do
    if macro.scope == scope then
      local target = favoritesByID[macro.id] and favorites or others
      target[#target + 1] = macro
    end
  end
  local function Sort(left, right)
    if left.name == right.name then return left.id < right.id end
    return left.name < right.name
  end
  table.sort(favorites, Sort); table.sort(others, Sort)
  return favorites, others
end

function Macros:ToggleFavorite(id)
  if not enabled or Combat() then return end
  self:Reconcile()
  local macro = snapshot[id]
  if not macro then return end
  local record = favoritesByID[id]
  local favorites = FavoriteList(macro.scope)
  if macro.scope == "account" then account.favoritesInitialized = true end
  if record then
    for index, candidate in ipairs(favorites) do
      if candidate == record then table.remove(favorites, index); break end
    end
  else
    favorites[#favorites + 1] = {
      scope = macro.scope, name = macro.name, body = macro.body, icon = NormalizeIcon(macro.icon), lastID = id,
    }
  end
  Refresh()
end

function Macros:GetRecentIcons()
  Database()
  local result = {}
  for index, icon in ipairs(account.recentIcons) do result[index] = icon end
  return result
end

function Macros:RememberIcon(value)
  if not enabled then return end
  local icon = NormalizeIcon(value)
  if not icon then return end
  Database()
  for index = #account.recentIcons, 1, -1 do
    if account.recentIcons[index] == icon then table.remove(account.recentIcons, index) end
  end
  table.insert(account.recentIcons, 1, icon)
  while #account.recentIcons > RECENT_LIMIT do table.remove(account.recentIcons) end
end

local function Scope()
  return MacroFrame.macroBase == 0 and "account" or "character"
end

local function SelectedID()
  local index = MacroFrame:GetSelectedIndex()
  return index and MacroFrame:GetMacroDataIndex(index)
end

local function PopupShown()
  return MacroPopupFrame and MacroPopupFrame:IsShown()
end

local function Tooltip(button, title, text)
  GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
  GameTooltip:SetText(title, 1, 0.82, 0)
  if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
  GameTooltip:Show()
end

local function HideTooltip() GameTooltip:Hide() end

local function IconButton(parent, size)
  local button = CreateFrame("CheckButton", nil, parent)
  button:SetSize(size, size)
  button.Icon = button:CreateTexture(nil, "ARTWORK")
  button.Icon:SetPoint("TOPLEFT", 3, -3)
  button.Icon:SetPoint("BOTTOMRIGHT", -3, 3)
  button.Icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  button:SetNormalAtlas("UI-HUD-ActionBar-IconFrame")
  button:GetNormalTexture():SetAllPoints()
  button:SetPushedAtlas("UI-HUD-ActionBar-IconFrame-Down")
  button:GetPushedTexture():SetAllPoints()
  button:SetHighlightAtlas("UI-HUD-ActionBar-IconFrame-Mouseover")
  button:GetHighlightTexture():SetAllPoints()
  button:GetHighlightTexture():SetBlendMode("ADD")
  button:SetCheckedTexture("Interface\\Buttons\\CheckButtonHilight")
  button:GetCheckedTexture():SetBlendMode("ADD")
  button:SetScript("OnLeave", HideTooltip)
  return button
end

local function StyleMacroLabel(button, text)
  local label = button.Name
  local sourceButton = ActionButton1 and ActionButton1.Name and ActionButton1 or nil
  local source = sourceButton and sourceButton.Name or GameFontNormalSmall
  -- All menu labels share one style. A bar's wider text box or per-macro fitting
  -- must not spill outside these smaller buttons or change individual font sizes.
  label:ClearAllPoints()
  label:SetPoint("BOTTOM", button, "BOTTOM", 0, 4)
  label:SetWidth(math.max(1, button:GetWidth() - 6))
  label:SetJustifyH("CENTER")
  label:SetJustifyV("MIDDLE")
  label:SetWordWrap(false)
  label:SetNonSpaceWrap(false)
  label:SetMaxLines(1)
  label:SetTextScale(1)
  label:SetText(text)
  if not source or type(source.GetFont) ~= "function" then return end
  if not observedLabelSources[source] then
    observedLabelSources[source] = true
    for _, method in ipairs({ "SetFont", "SetFontObject", "SetTextColor", "SetShadowColor", "SetShadowOffset" }) do
      if type(source[method]) == "function" then hooksecurefunc(source, method, QueueRefresh) end
    end
  end
  local referenceWidth = sourceButton and sourceButton:GetWidth() or 45
  local scale = button:GetWidth() / math.max(1, referenceWidth)
  local file, size, flags = source:GetFont()
  if file and size then
    label:SetFont(file, size * scale, flags)
    label:SetHeight(math.max(10, size * scale + 2))
  end
  label:SetShadowColor(source:GetShadowColor())
  local shadowX, shadowY = source:GetShadowOffset()
  label:SetShadowOffset(shadowX * scale, shadowY * scale)
  label:SetTextColor(source:GetTextColor())
end

local function ChooseMacro(button)
  if not enabled or Combat() or PopupShown() then return end
  local old = button.macro
  MacroFrame:SaveMacro()
  Macros:Reconcile()
  -- Saving the previous editor can move slots. Resolve the clicked identity again.
  local current = snapshot[old.id]
  local id = current and current.scope == old.scope and current.name == old.name and current.body == old.body and old.id
    or UniqueMatch(old, snapshot, {}, true)
  if not id and old.id == SelectedID() and current and current.name == old.name then id = old.id end
  if not id then return end
  MacroFrame:SelectMacro(id - MacroFrame.macroBase, true)
  if MacroFrameText then MacroFrameText:ClearFocus() end
  if InClickBindingMode and InClickBindingMode() and ClickBindingFrame and ClickBindingFrame:HasNewSlot() then
    ClickBindingFrame:AddNewAction(Enum.ClickBindingType.Macro, id)
  end
  Refresh()
end

local function Grow(object, extraWidth, extraHeight)
  if not object then return end
  local state = originalLayout[object] or {}
  originalLayout[object] = state
  if extraWidth then
    state.width = state.width or object:GetWidth()
    object:SetWidth(state.width + extraWidth)
  end
  if extraHeight then
    state.height = state.height or object:GetHeight()
    object:SetHeight(state.height + extraHeight)
  end
end

local function MoveDown(object, distance)
  if not object then return end
  local state = originalLayout[object] or {}
  originalLayout[object] = state
  if not state.points then
    state.points = {}
    for index = 1, object:GetNumPoints() do state.points[index] = { object:GetPoint(index) } end
  end
  object:ClearAllPoints()
  for _, point in ipairs(state.points) do object:SetPoint(point[1], point[2], point[3], point[4], point[5] - distance) end
end

local function UpdatePanelWidth()
  if MacroPopupFrame and type(MacroPopupFrame.UpdateMacroFramePanelWidth) == "function" then
    MacroPopupFrame:UpdateMacroFramePanelWidth(PopupShown())
  end
end

local function HideDividerRegion(region)
  local state = originalLayout[region] or {}
  originalLayout[region] = state
  if state.shown == nil then state.shown = region:IsShown() end
  region:Hide()
end

local function HideLegacyDivider()
  if not MacroHorizontalBarLeft then return end
  HideDividerRegion(MacroHorizontalBarLeft)
  -- Blizzard's right-hand divider texture is unnamed and anchored to the left
  -- piece. Hide both so the inset's bottom border is the only separator.
  for _, region in ipairs({ MacroFrame:GetRegions() }) do
    for index = 1, region:GetNumPoints() do
      local _, relativeTo = region:GetPoint(index)
      if relativeTo == MacroHorizontalBarLeft then HideDividerRegion(region); break end
    end
  end
end

local function PlaceEditorFrame(object, width, height, ...)
  local state = originalLayout[object] or {}
  originalLayout[object] = state
  if not state.parent then
    state.parent, state.level, state.strata = object:GetParent(), object:GetFrameLevel(), object:GetFrameStrata()
  end
  state.width, state.height = state.width or object:GetWidth(), state.height or object:GetHeight()
  if not state.points then
    state.points = {}
    for index = 1, object:GetNumPoints() do state.points[index] = { object:GetPoint(index) } end
  end
  object:SetParent(editor)
  object:SetFrameStrata("HIGH")
  object:SetFrameLevel(editor:GetFrameLevel() + 1)
  object:SetSize(width, height)
  object:ClearAllPoints()
  object:SetPoint(...)
end

local function ConcealEditorOriginal(object, disableMouse)
  if not object then return end
  local state = originalLayout[object] or {}
  originalLayout[object] = state
  if state.alpha == nil then state.alpha = object:GetAlpha() end
  object:SetAlpha(0)
  if disableMouse then
    if state.mouseEnabled == nil then state.mouseEnabled = object:IsMouseEnabled() end
    object:EnableMouse(false)
  end
end

local function CreateEditorButton(key, target, text, primary)
  local template = primary and "SharedGoldRedButtonTemplate" or "SharedButtonTemplate"
  local button = CreateFrame("Button", nil, editor, template)
  button.target = target
  button:SetText(text)
  button:SetNormalFontObject("GameFontNormalSmall")
  button:SetHighlightFontObject("GameFontHighlightSmall")
  button:SetDisabledFontObject("GameFontDisableSmall")
  button:SetScript("OnClick", function()
    if not enabled or Combat() or PopupShown() then return end
    -- Keep Blizzard's icon picker, save handler and delete confirmation.
    target:Click()
    if key == "cancel" then MacroFrame:SelectMacro(MacroFrame:GetSelectedIndex()) end
    QueueRefresh()
  end)
  editor.buttons[key] = button
  return button
end

local function CreateEditor()
  -- Share the browser's warm fill, slightly darker, without adding a border.
  editor = CreateFrame("Frame", nil, MacroFrame)
  editor:SetFrameStrata("HIGH")
  editor:SetFrameLevel(MacroFrame:GetFrameLevel())
  editor.fill = editor:CreateTexture(nil, "BACKGROUND", nil, -6)
  -- Continue beneath the list border instead of leaving the old background exposed.
  editor.fill:SetPoint("TOPLEFT", browser, "BOTTOMLEFT", 4, 4)
  editor.fill:SetPoint("BOTTOMRIGHT", MacroFrame.Inset or editor, "BOTTOMRIGHT", -4, 4)
  editor.fill:SetColorTexture(BACKGROUND_R * 0.85, BACKGROUND_G * 0.85, BACKGROUND_B * 0.85, 1)
  editor.buttons = {}
  editor.name = editor:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  editor.name:SetPoint("TOPLEFT", 58, -16)
  editor.name:SetJustifyH("LEFT")
  editor.name:SetWordWrap(false)
  editor.name:SetMaxLines(1)
  editor.scope = editor:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  editor.scope:SetPoint("TOPLEFT", 58, -36)
  editor.commands = editor:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  editor.commands:SetPoint("TOPLEFT", 14, -60)
  editor.commands:SetText("Macro commands")
  editor.count = editor:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  editor.count:SetPoint("TOPRIGHT", -14, -60)
  editor.status = editor:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  editor.status:SetPoint("BOTTOM", 7, 32)
  editor.status:SetWordWrap(false)
  editor.status:SetMaxLines(1)
  -- Reuse the actual stock command backdrop and scrolling edit box.
  editor.field = MacroFrameTextBackground
  CreateEditorButton("edit", MacroEditButton, "Edit name / icon")
  CreateEditorButton("new", MacroNewButton, "New macro")
  CreateEditorButton("delete", MacroDeleteButton, DELETE or "Delete")
  CreateEditorButton("cancel", MacroCancelButton, CANCEL or "Cancel")
  CreateEditorButton("save", MacroSaveButton, SAVE or "Save", true)
end

local function LayoutEditor(width, height)
  local editorHeight = math.min(EDITOR_HEIGHT, height - 190)
  editor:ClearAllPoints()
  editor:SetPoint("BOTTOMLEFT", MacroFrame, "BOTTOMLEFT", 4, 6)
  editor:SetSize(width - 10, editorHeight)
  editor.name:SetSize(math.max(1, width - 280), 18)
  editor.status:SetWidth(math.max(1, width - 334))
  PlaceEditorFrame(MacroFrame.SelectedMacroButton, 36, 36, "TOPLEFT", editor, "TOPLEFT", 12, -12)
  PlaceEditorFrame(favoriteButton, 78, 24, "TOPRIGHT", editor, "TOPRIGHT", -12, -20)
  local buttons = editor.buttons
  buttons.edit:ClearAllPoints()
  buttons.edit:SetSize(106, 24)
  buttons.edit:SetPoint("RIGHT", favoriteButton, "LEFT", -6, 0)
  buttons.new:ClearAllPoints()
  buttons.new:SetSize(80, 24)
  -- Keep the footer row above the stock inset's bottom border.
  buttons.new:SetPoint("BOTTOMLEFT", 12, 24)
  buttons.delete:ClearAllPoints()
  buttons.delete:SetSize(60, 24)
  buttons.delete:SetPoint("LEFT", buttons.new, "RIGHT", 6, 0)
  buttons.save:ClearAllPoints()
  buttons.save:SetSize(66, 24)
  buttons.save:SetPoint("BOTTOMRIGHT", -12, 24)
  buttons.cancel:ClearAllPoints()
  buttons.cancel:SetSize(66, 24)
  buttons.cancel:SetPoint("RIGHT", buttons.save, "LEFT", -6, 0)
  PlaceEditorFrame(editor.field, width - 34, editorHeight - 128, "TOPLEFT", editor, "TOPLEFT", 12, -76)
  editor.field:SetFrameLevel(editor:GetFrameLevel())
  PlaceEditorFrame(MacroFrameScrollFrame, width - 68, editorHeight - 144,
    "TOPLEFT", editor.field, "TOPLEFT", 10, -8)
  PlaceEditorFrame(MacroFrameTextButton, width - 68, editorHeight - 144,
    "TOPLEFT", MacroFrameScrollFrame, "TOPLEFT", 0, 0)
  local textState = originalLayout[MacroFrameText]
  Grow(MacroFrameText, width - 68 - (textState and textState.width or MacroFrameText:GetWidth()),
    editorHeight - 144 - (textState and textState.height or MacroFrameText:GetHeight()))
  for _, object in ipairs({ MacroFrameSelectedMacroBackground, MacroFrameSelectedMacroName,
    MacroFrameEnterMacroText, MacroFrameCharLimitText }) do ConcealEditorOriginal(object) end
  for _, button in pairs(buttons) do ConcealEditorOriginal(button.target, true) end
  HideDividerRegion(MacroExitButton)
  if MacroFrameScrollFrame.UpdateScrollChildRect then MacroFrameScrollFrame:UpdateScrollChildRect() end
end

DrawEditor = function()
  if not editor or not appliedWidth then return end
  local macro = snapshot[SelectedID()]
  local dirty = macro and MacroFrameText:GetText() ~= macro.body
  local blocked = Combat() or PopupShown()
  local binding = InClickBindingMode and InClickBindingMode()
  editor.name:SetText(macro and macro.name or "Select a macro")
  editor.scope:SetText(Scope() == "account" and "General macro" or "Character macro")
  editor.count:SetText((macro and MacroFrameText:GetNumLetters() or 0) .. " / 255")
  editor.status:SetText(macro and (dirty and (editor:GetWidth() < 422 and "Unsaved" or "Unsaved changes") or "Saved") or "")
  editor.status:SetShown(editor:GetWidth() >= 374)
  for key, button in pairs(editor.buttons) do
    local available = button.target:IsEnabled() and not blocked
    if key ~= "new" then available = available and macro ~= nil end
    if key == "save" or key == "cancel" then available = available and dirty end
    button:SetEnabled(available == true)
    button:SetDisabledTooltip(binding and CLICK_BINDING_BUTTON_DISABLED or nil)
  end
  editor:Show()
end

local function ApplyLayout()
  local frame = MacroFrame
  local state = originalLayout[frame]
  local originalWidth, originalHeight = state and state.width or frame:GetWidth(), state and state.height or frame:GetHeight()
  local width, height = math.max(originalWidth, PANEL_WIDTH), math.max(originalHeight, PANEL_HEIGHT)
  if UIParent then
    local scale = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
    width = math.max(originalWidth, math.min(width, UIParent:GetWidth() * scale - 40))
    height = math.max(originalHeight, math.min(height, UIParent:GetHeight() * scale - 80))
  end
  if appliedWidth == width and appliedHeight == height then return end
  local extraWidth, extraHeight = width - originalWidth, height - originalHeight
  local selectorState = originalLayout[frame.MacroSelector]
  local selectorHeight = height - math.min(EDITOR_HEIGHT, height - 190) - 74
  local extraSelectorHeight = selectorHeight - (selectorState and selectorState.height or frame.MacroSelector:GetHeight())
  Grow(frame, extraWidth, extraHeight)
  Grow(frame.MacroSelector, extraWidth, extraSelectorHeight)
  Grow(MacroHorizontalBarLeft, extraWidth)
  MoveDown(MacroHorizontalBarLeft, extraSelectorHeight)
  HideLegacyDivider()
  LayoutEditor(width, height)
  appliedWidth, appliedHeight = width, height
  UpdatePanelWidth()
end

local function RestoreLayout()
  for object, state in pairs(originalLayout) do
    if state.parent then
      object:SetParent(state.parent)
      object:SetFrameStrata(state.strata)
      object:SetFrameLevel(state.level)
    end
  end
  for object, state in pairs(originalLayout) do
    if state.width then object:SetWidth(state.width) end
    if state.height then object:SetHeight(state.height) end
    if state.points then
      object:ClearAllPoints()
      for _, point in ipairs(state.points) do object:SetPoint(unpack(point)) end
    end
    if state.alpha ~= nil then object:SetAlpha(state.alpha) end
    if state.mouseEnabled ~= nil then object:EnableMouse(state.mouseEnabled) end
    if state.shown ~= nil then object:SetShown(state.shown) end
  end
  appliedWidth, appliedHeight = nil, nil
  UpdatePanelWidth()
end

local function CreateBrowser()
  browser = CreateFrame("Frame", nil, MacroFrame, "InsetFrameTemplate")
  -- The selector is already padded inside the stock inset. Put the border at
  -- the native inset edges, with its bottom aligned to the editor divider.
  browser:SetPoint("TOPLEFT", MacroFrame.MacroSelector, "TOPLEFT", -8, 6)
  browser:SetPoint("BOTTOMRIGHT", MacroFrame.MacroSelector, "BOTTOMRIGHT", 1, 2)
  browser:SetFrameStrata("HIGH")
  browser:SetFrameLevel(MacroFrame.MacroSelector:GetFrameLevel() + 1)
  browser.Bg:Hide()
  browser.fill = browser:CreateTexture(nil, "BACKGROUND", nil, 1)
  browser.fill:SetPoint("TOPLEFT", 4, -4)
  browser.fill:SetPoint("BOTTOMRIGHT", -4, 4)
  browser.fill:SetColorTexture(BACKGROUND_R, BACKGROUND_G, BACKGROUND_B, 1)
  browser.scroll = CreateFrame("ScrollFrame", nil, browser)
  browser.scroll:SetPoint("TOPLEFT", 8, -8)
  browser.scroll:SetPoint("BOTTOMRIGHT", -26, 0)
  browser.scroll:EnableMouseWheel(true)
  browser.child = CreateFrame("Frame", nil, browser.scroll)
  browser.child:SetSize(294, 1)
  browser.scroll:SetScrollChild(browser.child)
  browser.scrollBar = CreateFrame("EventFrame", nil, browser.scroll, "MinimalScrollBar")
  browser.scrollBar:SetPoint("TOPLEFT", browser.scroll, "TOPRIGHT", 5, -2)
  browser.scrollBar:SetPoint("BOTTOMLEFT", browser.scroll, "BOTTOMRIGHT", 5, 6)
  browser.scrollBar:SetHideIfUnscrollable(false)
  browser.scrollBar:Show()
  ScrollUtil.InitScrollFrameWithScrollBar(browser.scroll, browser.scrollBar)
  browser.scroll:SetPanExtent(46)
  browser.buttons = {}
  browser.favorites = browser.child:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  browser.favorites:SetPoint("TOPLEFT", 3, -2)
  browser.empty = browser.child:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  browser.empty:SetPoint("TOPLEFT", 3, -22)
  browser.empty:SetText("Select a macro, then click Favorite.")
  browser.other = CreateFrame("Button", nil, browser.child)
  browser.other:SetSize(290, 20)
  browser.other:SetNormalFontObject("GameFontNormalSmall")
  browser.other:SetHighlightFontObject("GameFontHighlightSmall")
  browser.other:SetText("Other macros")
  browser.other:GetFontString():SetJustifyH("LEFT")
  browser.other:GetFontString():SetAllPoints()
  browser.other:SetScript("OnClick", function()
    if not enabled or Combat() or PopupShown() then return end
    local scope = Scope()
    character.collapsed[scope] = not character.collapsed[scope] or nil
    Refresh()
  end)
  favoriteButton = CreateFrame("Button", nil, MacroFrame, "SharedButtonTemplate")
  favoriteButton:SetNormalFontObject("GameFontNormalSmall")
  favoriteButton:SetHighlightFontObject("GameFontHighlightSmall")
  favoriteButton:SetDisabledFontObject("GameFontDisableSmall")
  favoriteButton:SetSize(94, 22)
  favoriteButton:SetPoint("LEFT", MacroEditButton, "RIGHT", 4, 0)
  favoriteButton:SetScript("OnClick", function() if not PopupShown() then Macros:ToggleFavorite(SelectedID()) end end)
  favoriteButton:SetScript("OnEnter", function(button)
    local description = Scope() == "account" and "General macro favorites are shared across all characters."
      or "Character macro favorites are saved for this character."
    Tooltip(button, "Favorite macro", description)
  end)
  favoriteButton:SetScript("OnLeave", HideTooltip)
end

local function DrawBrowser()
  if not browser then return end
  local scope, selected = Scope(), SelectedID()
  local favorites, others = Macros:GetGroups(scope)
  local viewportWidth = browser.scroll:GetWidth()
  local columns = math.max(1, math.floor(viewportWidth / 48))
  browser.child:SetWidth(viewportWidth)
  browser.other:SetWidth(math.max(1, viewportWidth - 4))
  if browser.scope ~= scope then browser.scope = scope; browser.scroll:SetVerticalScroll(0) end
  if browser.revealSelection and snapshot[selected] and not favoritesByID[selected] then character.collapsed[scope] = nil end
  for _, button in ipairs(browser.buttons) do button:Hide() end
  browser.favorites:SetText("Favorites (" .. #favorites .. ")")
  browser.empty:SetShown(#favorites == 0)
  local used, selectedTop, y = 0, nil, 22
  local function DrawGroup(macros)
    for index, macro in ipairs(macros) do
      used = used + 1
      local button = browser.buttons[used]
      if not button then
        button = IconButton(browser.child, 36)
        button.Name = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        button.Name:SetPoint("BOTTOM", 0, 4)
        button.Name:SetSize(36, 10)
        button:RegisterForDrag("LeftButton")
        button:SetScript("OnClick", ChooseMacro)
        button:SetScript("OnDragStart", function(self)
          if enabled and not Combat() and not PopupShown() then PickupMacro(self.macro.id) end
        end)
        button:SetScript("OnEnter", function(self)
          Tooltip(self, self.macro.name, favoritesByID[self.macro.id] and "Favorite macro" or nil)
        end)
        browser.buttons[used] = button
      end
      local top = y + math.floor((index - 1) / columns) * 46
      button:ClearAllPoints()
      button:SetPoint("TOPLEFT", 5 + ((index - 1) % columns) * 48, -top)
      button.macro = macro
      button.Icon:SetTexture(macro.icon)
      StyleMacroLabel(button, macro.name)
      button:SetChecked(macro.id == selected)
      button:SetEnabled(not Combat() and not PopupShown())
      button:Show()
      if macro.id == selected then selectedTop = top end
    end
    y = y + math.ceil(#macros / columns) * 46
  end
  DrawGroup(favorites)
  if #favorites == 0 then y = y + 19 end
  browser.other:ClearAllPoints()
  browser.other:SetPoint("TOPLEFT", 3, -y)
  local collapsed = character.collapsed[scope]
  browser.other:SetText((collapsed and "+ " or "- ") .. "Other macros (" .. #others .. ")")
  browser.other:SetEnabled(not Combat() and not PopupShown())
  y = y + 24
  if not collapsed then DrawGroup(others) end
  browser.child:SetHeight(math.max(1, y))
  local maximum = math.max(0, y - browser.scroll:GetHeight())
  local offset = math.min(browser.scroll:GetVerticalScroll(), maximum)
  if browser.revealSelection and selectedTop then
    if selectedTop < offset then offset = selectedTop
    elseif selectedTop + 36 > offset + browser.scroll:GetHeight() then offset = selectedTop + 36 - browser.scroll:GetHeight() end
  end
  browser.revealSelection = nil
  browser.scroll:SetVerticalScroll(math.max(0, math.min(offset, maximum)))
  favoriteButton:SetText(favoritesByID[selected] and "Unfavorite" or "Favorite")
  favoriteButton:SetEnabled(snapshot[selected] ~= nil and not Combat() and not PopupShown())
  browser:Show(); favoriteButton:Show()
  MacroFrame.MacroSelector:Hide()
end

local function DrawRecent()
  if not recent then return end
  local icons = Macros:GetRecentIcons()
  local visible = enabled and #icons > 0 and MacroPopupFrame.IconSelector:IsShown()
  recent:SetShown(visible)
  -- The stock grid has fixed dimensions, so adding a footer leaves every icon visible.
  MacroPopupFrame:SetHeight(recent.originalHeight + (visible and 60 or 0))
  local selected = NormalizeIcon(MacroPopupFrame.BorderBox.SelectedIconArea.SelectedIconButton:GetIconTexture())
  for index, button in ipairs(recent.buttons) do
    local icon = icons[index]
    button.icon = icon
    button.Icon:SetTexture(icon)
    button:SetChecked(icon ~= nil and icon == selected)
    button:SetEnabled(not Combat())
    button:SetShown(visible and icon ~= nil)
  end
end

local function CreateRecent()
  local popup = MacroPopupFrame
  recent = CreateFrame("Frame", nil, popup.BorderBox)
  recent:SetPoint("TOPLEFT", popup.IconSelector, "BOTTOMLEFT", 3, -4)
  recent:SetSize(480, 56)
  recent.originalHeight = popup:GetHeight()
  recent.buttons = {}
  recent:Hide()
  local label = recent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint("TOPLEFT", 0, 0)
  label:SetText("Recently used")
  for index = 1, RECENT_LIMIT do
    local button = IconButton(recent, 32)
    button:SetPoint("TOPLEFT", (index - 1) * 40, -18)
    button:SetScript("OnClick", function(self)
      if not enabled or Combat() or not self.icon then return end
      local selected = popup.BorderBox.SelectedIconArea.SelectedIconButton
      selected:SetIconTexture(self.icon)
      -- A recent icon remains usable when the current Spells/Items filter excludes it.
      popup.IconSelector:SetSelectedIndex(popup:GetIndexOfIcon(self.icon))
      popup:SetSelectedIconText()
      DrawRecent()
    end)
    button:SetScript("OnEnter", function(self) Tooltip(self, "Recently used icon", "Click to select this icon.") end)
    recent.buttons[index] = button
  end
end

Refresh = function()
  if not enabled then return end
  if Combat() then DrawEditor(); return end
  Macros:Reconcile()
  if browser and MacroFrame:IsShown() then ApplyLayout(); DrawBrowser(); DrawEditor() end
end

QueueRefresh = function()
  if enabled then core:Defer(OWNER .. ".refresh", 0, Refresh, OWNER) end
end

local function EditedMacro(index, name, icon, body)
  if not enabled then return end
  -- Post-hooks see the old snapshot, even if UPDATE_MACROS already fired inside EditMacro.
  -- Our UI hooks defer reconciliation until this hook has migrated the identity.
  if type(index) == "string" then
    local found
    for id, macro in pairs(snapshot) do
      if macro.name == index then if found then return QueueRefresh() end; found = id end
    end
    index = found
  end
  local record = favoritesByID[index]
  if record then
    record.name, record.body = name or record.name, body or record.body
    record.icon = NormalizeIcon(icon) or record.icon
  end
  Macros:Reconcile()
  QueueRefresh()
end

local function DeletedMacro(index)
  if not enabled then return end
  if type(index) == "string" then
    local found
    for id, macro in pairs(snapshot) do
      if macro.name == index then if found then return QueueRefresh() end; found = id end
    end
    index = found
  end
  local record = favoritesByID[index]
  if record then
    local favorites = FavoriteList(record.scope)
    for position, candidate in ipairs(favorites) do
      if candidate == record then table.remove(favorites, position); break end
    end
  end
  Macros:Reconcile()
  QueueRefresh()
end

Install = function()
  if installed or not enabled or Combat() then return end
  local frame, popup = MacroFrame, MacroPopupFrame
  if not frame or not frame.MacroSelector or not popup or not popup.IconSelector then return end
  if type(frame.SelectMacro) ~= "function" or type(frame.GetMacroDataIndex) ~= "function"
    or type(popup.OkayButton_OnClick) ~= "function" then return end
  if not frame.SelectedMacroButton or not MacroFrameTextBackground or not MacroFrameScrollFrame
    or not MacroFrameTextButton or not MacroFrameText or not MacroEditButton or not MacroNewButton
    or not MacroDeleteButton or not MacroCancelButton or not MacroSaveButton or not MacroExitButton then return end
  CreateBrowser(); CreateRecent(); CreateEditor()
  installed = true
  frame:HookScript("OnShow", function()
    if enabled then browser.scope = nil; browser.revealSelection = false; QueueRefresh() end
  end)
  hooksecurefunc(frame, "ChangeTab", function()
    if enabled then browser.scope = nil; browser.revealSelection = false; QueueRefresh() end
  end)
  hooksecurefunc(frame, "Update", QueueRefresh)
  hooksecurefunc(frame, "UpdateButtons", QueueRefresh)
  MacroFrameText:HookScript("OnTextChanged", function()
    if enabled then
      core:Defer(OWNER .. ".editor", 0, function()
        if enabled and frame:IsShown() then DrawEditor() end
      end, OWNER)
    end
  end)
  hooksecurefunc(frame, "SelectMacro", function(_, index, scrollToSelected)
    if enabled then browser.revealSelection = scrollToSelected == true; QueueRefresh() end
  end)
  popup:HookScript("OnShow", function() if enabled then DrawRecent(); QueueRefresh() end end)
  popup:HookScript("OnHide", QueueRefresh)
  hooksecurefunc(popup.BorderBox.SelectedIconArea.SelectedIconButton, "SetIconTexture", function()
    if enabled and popup:IsShown() then DrawRecent() end
  end)
  hooksecurefunc(popup, "UpdateStateFromCursorType", function()
    if enabled and popup:IsShown() then DrawRecent() end
  end)
  hooksecurefunc(popup, "OkayButton_OnClick", function()
    if not enabled then return end
    -- The stock handler has now successfully created/edited the selected macro.
    Macros:RememberIcon(popup.BorderBox.SelectedIconArea.SelectedIconButton:GetIconTexture())
    DrawRecent()
    QueueRefresh()
  end)
  Refresh()
end

local module = {
  name = "Macro Panel",
  description = "Groups favorite macros above the others and adds recently used icons to the macro icon picker.",
  defaultEnabled = true,
}

function module:OnEnable()
  enabled = true
  Database()
  if not hooksInstalled then
    hooksInstalled = true
    hooksecurefunc("EditMacro", EditedMacro)
    hooksecurefunc("DeleteMacro", DeletedMacro)
    hooksecurefunc("CreateMacro", function()
      if enabled then Macros:Reconcile(); QueueRefresh() end
    end)
  end
  eventFrame = eventFrame or CreateFrame("Frame")
  eventFrame:SetScript("OnEvent", function(_, event, addon)
    if event == "ADDON_LOADED" and addon ~= "Blizzard_MacroUI" then return end
    if event == "PLAYER_REGEN_DISABLED" then
      if browser then
        for _, button in ipairs(browser.buttons) do button:Disable() end
        browser.other:Disable(); favoriteButton:Disable()
      end
      if recent then for _, button in ipairs(recent.buttons) do button:Disable() end end
      DrawEditor()
      return
    end
    Install(); QueueRefresh()
    if recent and PopupShown() and not Combat() then DrawRecent() end
  end)
  for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "UPDATE_MACROS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
    "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
    eventFrame:RegisterEvent(event)
  end
  Macros:Reconcile()
  Install(); QueueRefresh()
  if installed and PopupShown() and not Combat() then DrawRecent() end
end

function module:OnDisable()
  enabled = false
  core:CancelDeferredOwner(OWNER)
  if eventFrame then eventFrame:UnregisterAllEvents() end
  if browser then
    browser:Hide(); favoriteButton:Hide(); editor:Hide()
    MacroFrame.MacroSelector:Show()
    RestoreLayout()
  end
  if recent then recent:Hide(); MacroPopupFrame:SetHeight(recent.originalHeight) end
end

core:RegisterModule(OWNER, module)
