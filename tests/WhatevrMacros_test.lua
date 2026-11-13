local function Check(value, message) assert(value, message) end
local function Copy(value)
  if type(value) ~= "table" then return value end
  local result = {}; for key, child in pairs(value) do result[key] = Copy(child) end; return result
end
local combat, frames, timers = false, {}, {}
local accountMacros = {
  { name = "Alpha", icon = 101, body = "/say a" },
  { name = "Beta", icon = 102, body = "/say b" },
  { name = "Gamma", icon = 103, body = "/say c" },
}
local characterMacros = { { name = "Personal", icon = 104, body = "/say personal" } }
Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }
WhatevrOCDDB, WhatevrOCDCharDB = {}, {}
InCombatLockdown = function() return combat end
GetNumMacros = function() return #accountMacros, #characterMacros end
local function Macro(id) return id and (id <= 120 and accountMacros[id] or characterMacros[id - 120]) end
GetMacroInfo = function(id)
  local macro = Macro(id)
  if macro then return macro.name, macro.icon, macro.body end
end
local function Sort(store, target)
  table.sort(store, function(a, b) return a.name < b.name end)
  for index, macro in ipairs(store) do if macro == target then return index end end
end
local function Emit(event, ...)
  for _, frame in ipairs(frames) do
    if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
  end
  -- Blizzard's own event handler runs synchronously inside macro API calls.
  if event == "UPDATE_MACROS" and MacroFrame and MacroFrame:IsShown() then MacroFrame:Update() end
end
CreateMacro = function(name, icon, body, perCharacter)
  local store = perCharacter and characterMacros or accountMacros
  local macro = { name = name, icon = icon, body = body or "" }
  store[#store + 1] = macro
  local id = Sort(store, macro) + (perCharacter and 120 or 0)
  Emit("UPDATE_MACROS")
  return id
end
EditMacro = function(id, name, icon, body)
  local macro = assert(Macro(id), "invalid edit target")
  macro.name, macro.icon, macro.body = name or macro.name, icon or macro.icon, body or macro.body
  local result = Sort(id <= 120 and accountMacros or characterMacros, macro) + (id <= 120 and 0 or 120)
  Emit("UPDATE_MACROS")
  return result
end
DeleteMacro = function(id)
  table.remove(id <= 120 and accountMacros or characterMacros, id <= 120 and id or id - 120)
  Emit("UPDATE_MACROS")
end
hooksecurefunc = function(object, method, callback)
  if type(object) == "string" then object, method, callback = _G, object, method end
  local original = assert(object[method], "missing hooked method: " .. method)
  object[method] = function(...)
    local result = { original(...) }
    callback(...)
    return unpack(result)
  end
end

local function Widget(parent)
  local widget = { parent = parent, scripts = {}, events = {}, shown = true, enabled = true, width = 294, height = 146, points = {} }
  function widget:GetParent() return self.parent end
  function widget:SetParent(value) self.parent = value end
  function widget:GetFrameStrata() return self.strata or (self.parent and self.parent:GetFrameStrata()) or "MEDIUM" end
  function widget:GetAlpha() return self.alpha or 1 end
  function widget:SetAlpha(value) self.alpha = value end
  function widget:IsMouseEnabled() return self.mouseEnabled ~= false end
  function widget:EnableMouse(value) self.mouseEnabled = value end
  function widget:SetScript(name, callback) self.scripts[name] = callback end
  function widget:HookScript(name, callback)
    local old = self.scripts[name]
    self.scripts[name] = function(...) if old then old(...) end; callback(...) end
  end
  function widget:RegisterEvent(event) self.events[event] = true end
  function widget:UnregisterAllEvents() self.events = {} end
  function widget:SetSize(width, height) self.width, self.height = width, height end
  function widget:SetWidth(width) self.width = width end
  function widget:SetHeight(height) self.height = height end
  function widget:GetWidth()
    if self.allPoints then return self.allPoints:GetWidth() end
    local first, last = self.points[1], self.points[2]
    if self.parent and first and last and first[1] == "TOPLEFT" and last[1] == "BOTTOMRIGHT" then
      if type(first[2]) == "table" and first[2] == last[2] then
        return first[2]:GetWidth() + last[4] - first[4]
      end
      return self.parent:GetWidth() + last[2] - first[2]
    end
    return self.width
  end
  function widget:GetHeight()
    if self.allPoints then return self.allPoints:GetHeight() end
    local first, last = self.points[1], self.points[2]
    if self.parent and first and last and first[1] == "TOPLEFT" and last[1] == "BOTTOMRIGHT" then
      if type(first[2]) == "table" and first[2] == last[2] then
        return first[2]:GetHeight() + first[5] - last[5]
      end
      return self.parent:GetHeight() + first[3] - last[3]
    end
    return self.height
  end
  function widget:GetEffectiveScale() return self.scale or 1 end
  function widget:SetPoint(...) self.points[#self.points + 1] = { ... } end
  function widget:GetNumPoints() return #self.points end
  function widget:GetPoint(index) if self.points[index] then return unpack(self.points[index]) end end
  function widget:ClearAllPoints() self.points = {}; self.allPoints = nil end
  function widget:SetAllPoints(frame) self.allPoints = frame end
  function widget:SetFrameStrata(strata) self.strata = strata end
  function widget:SetFrameLevel(level) self.level = level end
  function widget:GetFrameLevel() return self.level or 10 end
  function widget:EnableMouseWheel(value) self.mouseWheel = value end
  function widget:SetHideIfUnscrollable(value) self.hideIfUnscrollable = value end
  function widget:SetScrollChild(child) self.child = child end
  function widget:SetVerticalScroll(offset) self.offset = offset end
  function widget:GetVerticalScroll() return self.offset or 0 end
  function widget:SetText(text)
    self.text = text
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
  end
  function widget:GetText() return self.text end
  function widget:GetNumLetters() return #(self.text or "") end
  function widget:SetFont(...) self.font = { ... }; return true end
  function widget:GetFont() return unpack(self.font or { "Fonts\\FRIZQT__.TTF", 12, "OUTLINE" }) end
  function widget:SetTextColor(...) self.textColor = { ... } end
  function widget:GetTextColor() return unpack(self.textColor or { 1, 0.82, 0, 1 }) end
  function widget:SetTextScale(value) self.textScale = value end
  function widget:GetTextScale() return self.textScale or 1 end
  function widget:SetTextToFit(text) self.text = text; self.fitText = text; self.textScale = self:GetTextScale() * 0.8 end
  function widget:SetShadowColor(...) self.shadowColor = { ... } end
  function widget:GetShadowColor() return unpack(self.shadowColor or { 0, 0, 0, 0.8 }) end
  function widget:SetShadowOffset(...) self.shadowOffset = { ... } end
  function widget:GetShadowOffset() return unpack(self.shadowOffset or { 1, -1 }) end
  function widget:SetJustifyH(value) self.justifyH = value end
  function widget:GetJustifyH() return self.justifyH or "CENTER" end
  function widget:SetJustifyV(value) self.justifyV = value end
  function widget:GetJustifyV() return self.justifyV or "MIDDLE" end
  function widget:SetWordWrap(value) self.wordWrap = value end
  function widget:CanWordWrap() return self.wordWrap == true end
  function widget:SetNonSpaceWrap(value) self.nonSpaceWrap = value end
  function widget:CanNonSpaceWrap() return self.nonSpaceWrap == true end
  function widget:SetMaxLines(value) self.maxLines = value end
  function widget:SetNormalFontObject() end
  function widget:SetHighlightFontObject() end
  function widget:SetDisabledFontObject() end
  function widget:SetDisabledTooltip(value) self.disabledTooltip = value end
  function widget:SetBackdropColor(...) self.backdropColor = { ... } end
  function widget:SetHighlightTexture() end
  function widget:SetNormalAtlas(atlas) self.normalTexture = self.normalTexture or Widget(self); self.normalTexture.atlas = atlas end
  function widget:GetNormalTexture() return self.normalTexture end
  function widget:SetPushedAtlas(atlas) self.pushedTexture = self.pushedTexture or Widget(self); self.pushedTexture.atlas = atlas end
  function widget:GetPushedTexture() return self.pushedTexture end
  function widget:SetHighlightAtlas(atlas) self.highlightTexture = self.highlightTexture or Widget(self); self.highlightTexture.atlas = atlas end
  function widget:GetHighlightTexture() return self.highlightTexture end
  function widget:SetCheckedTexture(texture)
    self.checkedTexture = self.checkedTexture or Widget(self)
    self.checkedTexture:SetTexture(texture)
  end
  function widget:GetCheckedTexture() return self.checkedTexture end
  function widget:SetBlendMode(mode) self.blendMode = mode end
  function widget:SetChecked(value) self.checked = value end
  function widget:SetEnabled(value) self.enabled = value end
  function widget:IsEnabled() return self.enabled end
  function widget:Disable() self.enabled = false end
  function widget:RegisterForDrag() end
  function widget:ClearFocus() self.focus = false end
  function widget:SetTexture(texture) self.texture = texture end
  function widget:SetTexCoord(...) self.texCoord = { ... } end
  function widget:SetColorTexture(...) self.color = { ... } end
  function widget:GetTexture() return self.texture end
  function widget:SetIconTexture(texture) self.Icon:SetTexture(texture) end
  function widget:GetIconTexture() return self.Icon:GetTexture() end
  function widget:Show()
    local changed = not self.shown; self.shown = true
    if changed and self.scripts.OnShow then self.scripts.OnShow(self) end
  end
  function widget:Hide()
    local changed = self.shown; self.shown = false
    if changed and self.scripts.OnHide then self.scripts.OnHide(self) end
  end
  function widget:SetShown(value) if value then self:Show() else self:Hide() end end
  function widget:IsShown() return self.shown end
  function widget:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
  function widget:CreateTexture() return Widget(self) end
  function widget:CreateFontString() return Widget(self) end
  function widget:GetFontString() self.fontString = self.fontString or Widget(self); return self.fontString end
  function widget:Click() if self.enabled and self.scripts.OnClick then self.scripts.OnClick(self) end end
  return widget
end
CreateFrame = function(kind, name, parent, template)
  local frame = Widget(parent)
  frame.kind, frame.template = kind, template
  if template == "InsetFrameTemplate" then frame.Bg, frame.NineSlice = Widget(frame), Widget(frame) end
  if template == "TooltipBackdropTemplate" then frame.NineSlice = Widget(frame) end
  frames[#frames + 1] = frame
  return frame
end
ScrollUtil = { InitScrollFrameWithScrollBar = function(scroll, bar)
  scroll.scrollBar = bar
  function scroll:SetPanExtent(value) self.panExtent = value end
end }
GameTooltip = Widget()
function GameTooltip:SetOwner() end
function GameTooltip:AddLine() end
local picked, bound, clickBinding
PickupMacro = function(id) picked = id end
InClickBindingMode = function() return clickBinding end
Enum = { ClickBindingType = { Macro = 1 } }
ClickBindingFrame = { HasNewSlot = function() return true end, AddNewAction = function(_, _, id) bound = id end }

local core = { modules = {}, roots = { account = {}, character = {} } }
function core:RegisterDatabaseRootKey(scope, key) self.roots[scope][key] = true end
function core:RegisterModule(id, module) self.modules[id] = module end
function core:PruneDatabaseTable(database, allowed) for key in pairs(database) do if not allowed[key] then database[key] = nil end end end
function core:Defer(key, _, callback) timers[key] = callback end
function core:CancelDeferredOwner() timers = {} end
local function Flush()
  local count = 0
  while next(timers) do
    local pending = timers; timers = {}
    for _, callback in pairs(pending) do callback() end
    count = count + 1; Check(count < 10, "refresh must settle without a timer loop")
  end
end

assert(loadfile("WhatevrMacros.lua"))("WhatevrOCD", core)
local module, macros = core.modules.macros, core.Macros
Check(module and module.defaultEnabled and core.roots.account.macros and core.roots.character.macros,
  "module and both saved-data roots must be registered")
module:OnEnable(); Flush()
Check(not MacroFrame, "enabling must not force Blizzard_MacroUI to load")
macros:ToggleFavorite(2)
local favorites, others = macros:GetGroups("account")
Check(#favorites == 1 and favorites[1].name == "Beta" and #others == 2, "favorites must be separated above others")
Check(#macros:GetGroups("character") == 0, "account favorites must not leak into the character macro scope")
macros:ToggleFavorite(121)
Check(macros:GetGroups("character")[1].name == "Personal", "character macros must have their own favorite group")
local beta = EditMacro(2, "Zulu", 505, "/say edited")
Flush()
Check(beta == 3 and macros:GetGroups("account")[1].name == "Zulu", "renaming and body edits together must retain the favorite")
Check(WhatevrOCDDB.macros.favorites[1].body == "/say edited", "shared favorite identity must update after edits")
-- Multiple operations in one frame must each use the latest slot map.
CreateMacro("Aardvark", 109, "/say new")
beta = EditMacro(4, "Omega", 506, "/say edited again")
DeleteMacro(2) -- Alpha, before the favorite.
Flush()
Check(macros:GetGroups("account")[1].name == "Omega", "creating and deleting preceding macros must not shift the favorite")
local favoriteID = macros:GetGroups("account")[1].id
DeleteMacro(favoriteID); Flush()
Check(#macros:GetGroups("account") == 0 and #WhatevrOCDCharDB.macros.favorites == 1,
  "deleting a favorite must remove its record without marking the next macro")
local sameBody = CreateMacro("SameBody", 110, "/say personal", true)
DeleteMacro(121); Flush()
Check(#macros:GetGroups("character") == 0, "a deleted favorite must not transfer to another macro with the same body")
macros:ToggleFavorite(1)
macros:ToggleFavorite(121)
local differentCharacter = WhatevrOCDCharDB
WhatevrOCDCharDB = {}; macros:Reconcile()
Check(#macros:GetGroups("account") == 1 and #macros:GetGroups("character") == 0,
  "General favorites must be shared while Character favorites remain local")
macros:ToggleFavorite(1)
WhatevrOCDCharDB = differentCharacter; macros:Reconcile()
Check(#macros:GetGroups("account") == 0 and #macros:GetGroups("character") == 1,
  "a shared unfavorite must apply on the original character without changing its local favorites")
macros:ToggleFavorite(121)

for icon = 200, 215 do macros:RememberIcon(icon) end
local icons = macros:GetRecentIcons()
Check(#icons == 12 and icons[1] == 215 and icons[12] == 204, "recent icons must be bounded and newest first")
macros:RememberIcon("208")
icons = macros:GetRecentIcons()
Check(#icons == 12 and icons[1] == 208 and icons[2] == 215, "reusing an icon must move it to the front without duplicates")
macros:RememberIcon(134400); macros:RememberIcon("Interface/Icons/INV_MISC_QUESTIONMARK")
macros:RememberIcon(0 / 0); macros:RememberIcon(math.huge); macros:RememberIcon({})
Check(macros:GetRecentIcons()[1] == 208, "placeholder and invalid icons must not enter history")
WhatevrOCDCharDB = {}; macros:Reconcile()
Check(macros:GetRecentIcons()[1] == 208, "recent icons must be shared across characters")

-- Load the stock panel later, with its selection indices left in native order.
UIParent = Widget()
UIParent:SetSize(1920, 1080)
MacroFrame = Widget()
MacroFrame:SetSize(338, 424)
MacroFrame.Inset = CreateFrame("Frame", nil, MacroFrame, "InsetFrameTemplate")
MacroFrame.macroBase, MacroFrame.selected = 0, 1
MacroFrame.MacroSelector = Widget(MacroFrame)
MacroFrame.MacroSelector:SetSize(319, 146)
MacroFrame.MacroSelector:SetPoint("TOPLEFT", MacroFrame, "TOPLEFT", 12, -66)
MacroHorizontalBarLeft = Widget(MacroFrame)
MacroHorizontalBarLeft:SetSize(256, 16)
MacroHorizontalBarLeft:SetPoint("TOPLEFT", MacroFrame, "TOPLEFT", 2, -210)
local horizontalBarRight = Widget(MacroFrame)
horizontalBarRight:SetPoint("LEFT", MacroHorizontalBarLeft, "RIGHT", 0, 0)
local unrelatedRegion = Widget(MacroFrame)
unrelatedRegion:SetPoint("TOPLEFT", MacroFrame, "TOPLEFT", 0, 0)
function MacroFrame:GetRegions() return MacroHorizontalBarLeft, horizontalBarRight, unrelatedRegion end
MacroFrameSelectedMacroBackground = Widget(MacroFrame)
MacroFrameSelectedMacroBackground:SetSize(64, 64)
MacroFrameSelectedMacroBackground:SetPoint("TOPLEFT", MacroFrame, "TOPLEFT", 5, -218)
MacroFrame.SelectedMacroButton = Widget(MacroFrame)
MacroFrame.SelectedMacroButton:SetSize(36, 36)
MacroFrame.SelectedMacroButton:SetPoint("TOPLEFT", MacroFrameSelectedMacroBackground, "TOPLEFT", 14, -14)
MacroFrameSelectedMacroName, MacroFrameEnterMacroText, MacroFrameCharLimitText = Widget(MacroFrame), Widget(MacroFrame), Widget(MacroFrame)
MacroFrameTextBackground = CreateFrame("Frame", nil, MacroFrame, "TooltipBackdropTemplate")
MacroFrameTextBackground:SetSize(322, 95)
MacroFrameTextBackground:SetPoint("TOPLEFT", MacroFrame, "TOPLEFT", 6, -289)
MacroFrameScrollFrame = Widget(MacroFrame)
MacroFrameScrollFrame:SetSize(286, 85)
MacroFrameTextButton = Widget(MacroFrame)
MacroFrameTextButton:SetSize(286, 85)
function MacroFrame:GetSelectedIndex() return self.selected end
function MacroFrame:GetMacroDataIndex(index) return self.macroBase + index end
function MacroFrame:Update() self:UpdateButtons() end
function MacroFrame:UpdateButtons()
  local hasMacro = self.selected and Macro(self:GetMacroDataIndex(self.selected)) ~= nil
  local numAccount, numCharacter = GetNumMacros()
  local count = self.macroBase == 0 and numAccount or numCharacter
  MacroNewButton:SetEnabled(count < (self.macroBase == 0 and 120 or 30) and not clickBinding)
  MacroDeleteButton:SetEnabled(hasMacro and not MacroPopupFrame:IsShown() and not clickBinding)
  MacroEditButton:SetEnabled(not MacroPopupFrame:IsShown() and not clickBinding)
end
function MacroFrame:ChangeTab(tab)
  self.macroBase = tab == 1 and 0 or 120
  self:SelectMacro(1, true)
  self:Update()
end
function MacroFrame:SaveMacro()
  if self.pendingBody then
    EditMacro(self:GetMacroDataIndex(self.selected), nil, nil, self.pendingBody)
    self.pendingBody = nil
  end
end
function MacroFrame:SelectMacro(index)
  self.selected = index
  MacroFrameText:SetText(index and select(3, GetMacroInfo(self:GetMacroDataIndex(index))) or "")
  self:UpdateButtons()
end
MacroFrameText, MacroEditButton = Widget(MacroFrameScrollFrame), Widget(MacroFrame)
MacroFrameText:SetSize(286, 85)
local originalEditorBody = select(3, GetMacroInfo(1))
MacroFrameText:SetText(originalEditorBody)
MacroNewButton, MacroDeleteButton, MacroSaveButton, MacroCancelButton, MacroExitButton =
  Widget(MacroFrame), Widget(MacroFrame), Widget(MacroFrame), Widget(MacroFrame), Widget(MacroFrame)
local saves, cancels, deletes = 0, 0, 0
MacroSaveButton:SetScript("OnClick", function()
  saves = saves + 1
  MacroFrame.pendingBody = MacroFrameText:GetText()
  MacroFrame:SaveMacro(); MacroFrame:Update()
end)
MacroCancelButton:SetScript("OnClick", function() cancels = cancels + 1; MacroFrame:Update() end)
MacroDeleteButton:SetScript("OnClick", function() deletes = deletes + 1 end)
MacroNewButton:SetScript("OnClick", function() MacroPopupFrame.mode = "new"; MacroPopupFrame:Show() end)
MacroEditButton:SetScript("OnClick", function() MacroPopupFrame.mode = "edit"; MacroPopupFrame:Show() end)
MacroPopupFrame = Widget(MacroFrame)
MacroPopupFrame.shown, MacroPopupFrame.height = false, 495
MacroPopupFrame.BorderBox = Widget(MacroPopupFrame)
MacroPopupFrame.BorderBox.SelectedIconArea = { SelectedIconButton = Widget(MacroPopupFrame) }
MacroPopupFrame.BorderBox.SelectedIconArea.SelectedIconButton.Icon = Widget(MacroPopupFrame)
MacroPopupFrame.IconSelector = Widget(MacroPopupFrame)
function MacroPopupFrame.IconSelector:SetSelectedIndex(index) self.selected = index end
function MacroPopupFrame:GetIndexOfIcon() return nil end -- The Items filter excludes our recent icon.
function MacroPopupFrame:SetSelectedIconText() end
function MacroPopupFrame:UpdateStateFromCursorType(hasCursor)
  self.IconSelector:SetShown(not hasCursor)
end
function MacroPopupFrame:UpdateMacroFramePanelWidth(shown)
  MacroFrame.panelWidth = MacroFrame:GetWidth() + (shown and 525 or 0)
end
function MacroPopupFrame:OkayButton_OnClick()
  self:Hide()
  local icon = self.BorderBox.SelectedIconArea.SelectedIconButton:GetIconTexture()
  if self.new then
    MacroFrame.selected = CreateMacro("NewMacro", icon, "")
  else
    MacroFrame.selected = EditMacro(MacroFrame:GetMacroDataIndex(MacroFrame.selected), nil, icon)
  end
  MacroFrame:SelectMacro(MacroFrame.selected, true)
  MacroFrame:Update()
end
Emit("ADDON_LOADED", "Blizzard_MacroUI"); Flush()
local browser, recent, toggle, editor
for _, frame in ipairs(frames) do
  if frame.buttons and frame.scroll then browser = frame end
  if frame.buttons and frame.originalHeight then recent = frame end
  if frame.template == "SharedButtonTemplate" and not frame.target then toggle = frame end
  if frame.buttons and frame.buttons.save then editor = frame end
end
Check(browser and recent and toggle and not MacroFrame.MacroSelector:IsShown(), "the grouped browser must replace only the visible stock grid")
Check(MacroFrame:GetWidth() == 480 and MacroFrame:GetHeight() == 700 and MacroFrame.panelWidth == 480,
  "the expanded window must register its actual width with Blizzard's panel positioning")
Check(browser.scroll:GetWidth() == 436 and browser.scroll:GetHeight() == 338,
  "the extra window width and height must increase the macro viewport")
Check(browser:GetWidth() == MacroFrame:GetWidth() - 10
  and MacroFrame.MacroSelector.points[1][4] + browser.points[1][4] == 4
  and MacroFrame.MacroSelector.points[1][5] + browser.points[1][5] == -60,
  "the inset border must align with the stock panel edges below the tabs")
Check(browser.scroll.points[1][3] == -8 and browser.scrollBar.points[2][5] == 6,
  "the list header and scrollbar arrows must have clearance from the inset border")
Check(editor and not editor.template and not editor.NineSlice and not editor.backdropColor
  and editor:GetWidth() == browser:GetWidth(),
  "the editor background must not bring back an extra outer border")
Check(MacroFrame.Inset:IsShown()
  and browser:IsShown() and editor:IsShown() and editor.field:IsShown(),
  "the lower panel background must preserve the stock inset and command field")
Check(editor.field == MacroFrameTextBackground and editor.field.template == "TooltipBackdropTemplate"
  and editor.buttons.save.template == "SharedGoldRedButtonTemplate" and editor.buttons.edit.template == "SharedButtonTemplate"
  and toggle.template == "SharedButtonTemplate", "the field and controls must use native WoW assets")
Check(not MacroHorizontalBarLeft:IsShown() and not horizontalBarRight:IsShown() and unrelatedRegion:IsShown(),
  "both legacy divider pieces must be hidden without affecting unrelated artwork")
Check(MacroFrameText:GetWidth() == 412 and MacroFrameScrollFrame:GetWidth() == 412
  and MacroFrameTextButton:GetWidth() == 412 and MacroFrameScrollFrame:GetHeight() == 140
  and MacroFrameTextButton:GetHeight() == 140, "the command viewport and click area must be taller together")
Check(MacroSaveButton:GetAlpha() == 0 and not MacroSaveButton:IsMouseEnabled() and not MacroExitButton:IsShown(),
  "the original controls must not draw through or intercept clicks on the compact editor")
Check(editor.buttons.cancel.points[1][2] == editor.buttons.save and editor.status:GetText() == "Saved"
  and not editor.buttons.save:IsEnabled(), "Save and Cancel must share a footer and reflect the saved state")
Check(not recent:IsShown(), "recent icons must initially follow popup visibility")
MacroFrameText:SetText("/say draft\n/say another line"); Flush()
Check(editor.buttons.save:IsEnabled() and editor.buttons.cancel:IsEnabled() and editor.status:GetText() == "Unsaved changes"
  and editor.count:GetText() == (#MacroFrameText:GetText() .. " / 255"), "typing must update the counter and Save/Cancel state")
editor.buttons.cancel:Click(); Flush()
Check(cancels == 1 and MacroFrameText:GetText() == originalEditorBody and Macro(1).body == originalEditorBody,
  "Cancel must invoke the native handler and restore saved commands without editing the macro")
MacroFrameText:SetText("/say saved with native buttons"); Flush()
editor.buttons.save:Click(); Flush()
Check(saves == 1 and Macro(1).body == "/say saved with native buttons" and not editor.buttons.save:IsEnabled(),
  "the modern Save button must invoke the existing save action")
editor.buttons.edit:Click(); Flush()
Check(MacroPopupFrame:IsShown() and MacroPopupFrame.mode == "edit" and not editor.buttons.new:IsEnabled(),
  "Edit must open the stock picker and block other compact actions")
MacroPopupFrame:Hide(); MacroFrame:Update(); Flush()
editor.buttons.new:Click(); Flush()
Check(MacroPopupFrame:IsShown() and MacroPopupFrame.mode == "new", "New must open the stock creation dialog")
MacroPopupFrame:Hide(); MacroFrame:Update(); Flush()
editor.buttons.delete:Click()
Check(deletes == 1, "Delete must retain the native confirmation action")
MacroFrame:SelectMacro(nil); Flush()
Check(not editor.buttons.delete:IsEnabled() and not editor.buttons.save:IsEnabled() and editor.buttons.new:IsEnabled(),
  "with no selection, only creating a macro must remain available")
MacroFrame:SelectMacro(1); Flush()
macros:ToggleFavorite(2)
favorites = macros:GetGroups("account")
Check(favorites[1].name == "Gamma" and browser.buttons[1].macro.id == 2, "the first visible button must be the favorite's actual macro")
browser.buttons[1]:Click(); Flush()
Check(MacroFrame.selected == 2 and MacroFrameText.text == "/say c", "clicking a sorted favorite must select the correct original macro")
MacroFrame.pendingBody = "/say saved edit"
browser.buttons[1]:Click(); Flush()
Check(MacroFrame.selected == 2 and Macro(2).body == "/say saved edit", "clicking the current macro must finish saving its edited body")
browser.buttons[1].scripts.OnDragStart(browser.buttons[1])
Check(picked == 2, "dragging a favorite must pick up its real macro ID")
clickBinding = true
browser.buttons[1]:Click(); Flush()
Check(bound == 2, "click binding must receive the real macro ID")
clickBinding = false
browser.other:Click(); Flush()
Check(WhatevrOCDCharDB.macros.collapsed.account and not browser.buttons[2]:IsShown(), "other macros must collapse without hiding favorites")
browser.other:Click(); Flush()
Check(browser.buttons[2]:IsShown(), "expanding other macros must restore their buttons")
browser.other:Click(); Flush()
MacroFrame:SelectMacro(1, true); Flush()
Check(not WhatevrOCDCharDB.macros.collapsed.account and browser.buttons[2]:IsShown(),
  "revealing an explicit native selection must expand Other macros")
browser.scroll:SetVerticalScroll(200)
MacroFrame:ChangeTab(2); Flush()
Check(browser.scope == "character" and browser.scroll:GetVerticalScroll() == 0, "switching tabs must start at the top")
MacroFrame:ChangeTab(1); Flush()
MacroFrame:SelectMacro(2, true); Flush()
local accountCopy, characterCopy = Copy(accountMacros), Copy(characterMacros)
toggle:Click(); Flush()
Check(#macros:GetGroups("account") == 0 and accountMacros[2].name == accountCopy[2].name and accountMacros[2].body == accountCopy[2].body,
  "favorite toggles must not modify underlying macros")
macros:ToggleFavorite(2)

MacroPopupFrame.BorderBox.SelectedIconArea.SelectedIconButton:SetIconTexture(301)
MacroPopupFrame:Show(); Flush()
Check(recent:IsShown() and MacroPopupFrame:GetHeight() == 555, "the recent strip must fit below the unchanged icon grid")
MacroPopupFrame:UpdateStateFromCursorType(true)
Check(not recent:IsShown() and MacroPopupFrame:GetHeight() == 495, "cursor-drag mode must hide recent icons with the native grid")
MacroPopupFrame:UpdateStateFromCursorType(false)
Check(recent:IsShown() and MacroPopupFrame:GetHeight() == 555, "clearing the cursor must restore recent icons")
Check(not toggle.enabled and not browser.buttons[1].enabled, "the browser must not change macros while the icon picker is open")
MacroPopupFrame:Hide(); Flush()
Check(macros:GetRecentIcons()[1] == 208, "canceling icon selection must not add to history")
MacroPopupFrame:Show(); Flush()
recent.buttons[1]:Click()
Check(MacroPopupFrame.BorderBox.SelectedIconArea.SelectedIconButton:GetIconTexture() == 208,
  "recent icons must be selectable even when absent from the active icon filter")
MacroPopupFrame:OkayButton_OnClick(); Flush()
Check(Macro(2).icon == 208 and macros:GetRecentIcons()[1] == 208,
  "confirming a recent choice must save the selected texture")
MacroPopupFrame.BorderBox.SelectedIconArea.SelectedIconButton:SetIconTexture(302)
MacroPopupFrame:Show(); Flush()
MacroPopupFrame:OkayButton_OnClick(); Flush()
Check(macros:GetRecentIcons()[1] == 302, "confirming a browsed icon must remember it")
MacroPopupFrame.new = true
MacroPopupFrame.BorderBox.SelectedIconArea.SelectedIconButton:SetIconTexture(303)
MacroPopupFrame:Show(); MacroPopupFrame:OkayButton_OnClick(); Flush()
Check(macros:GetRecentIcons()[1] == 303, "creating a macro must remember its confirmed icon")
MacroPopupFrame.new = nil

MacroFrameText:SetText("/say combat draft"); Flush()
combat = true; Emit("PLAYER_REGEN_DISABLED")
Check(not toggle.enabled and not browser.buttons[1].enabled and not recent.buttons[1].enabled, "macro controls must disable in combat")
Check(not editor.buttons.save:IsEnabled() and not editor.buttons.new:IsEnabled() and not editor.buttons.delete:IsEnabled(),
  "modern editor controls must also disable in combat")
local storedFavorites = #WhatevrOCDCharDB.macros.favorites
local storedSharedFavorites = #WhatevrOCDDB.macros.favorites
macros:ToggleFavorite(1)
Check(#WhatevrOCDCharDB.macros.favorites == storedFavorites and #WhatevrOCDDB.macros.favorites == storedSharedFavorites,
  "combat must prevent both shared and local favorite changes")
combat = false; Emit("PLAYER_REGEN_ENABLED"); Flush()
Check(toggle.enabled and browser.buttons[1].enabled, "macro controls must recover after combat")
Check(editor.buttons.save:IsEnabled() and editor.buttons.cancel:IsEnabled(), "the command draft must remain editable after combat")
editor.buttons.cancel:Click(); Flush()
local saved = Copy(WhatevrOCDCharDB.macros)
local savedShared = Copy(WhatevrOCDDB.macros.favorites)
module:OnDisable()
Check(not browser:IsShown() and not recent:IsShown() and not toggle:IsShown() and MacroFrame.MacroSelector:IsShown()
  and MacroPopupFrame:GetHeight() == 495, "disabling must restore the stock browser and picker dimensions")
Check(MacroHorizontalBarLeft:IsShown() and horizontalBarRight:IsShown(), "disabling must restore both stock divider textures")
Check(MacroFrame.Inset:IsShown(), "disabling must leave the stock full-window inset intact")
Check(not editor:IsShown() and MacroSaveButton:GetAlpha() == 1 and MacroSaveButton:IsMouseEnabled() and MacroExitButton:IsShown()
  and MacroFrameTextBackground:GetParent() == MacroFrame and MacroFrameScrollFrame:GetParent() == MacroFrame
  and MacroFrameScrollFrame:GetHeight() == 85 and MacroFrameTextBackground:GetHeight() == 95,
  "disabling must restore the native controls, parents and command field")
Check(MacroFrame:GetWidth() == 338 and MacroFrame:GetHeight() == 424 and MacroFrame.panelWidth == 338
  and MacroFrame.MacroSelector:GetWidth() == 319 and MacroFrame.MacroSelector:GetHeight() == 146
  and MacroFrameText:GetWidth() == 286 and MacroFrameTextBackground.points[1][5] == -289,
  "disabling must restore the original macro window, grid, editor width and anchors")
Check(not next(timers), "disabling must cancel pending refresh callbacks")
local history = macros:GetRecentIcons()[1]
macros:RememberIcon(999); EditMacro(1, nil, 777); Flush()
Check(macros:GetRecentIcons()[1] == history, "disabled hooks must not collect icon history")
module:OnEnable(); Flush()
Check(browser:IsShown() and not MacroFrame.MacroSelector:IsShown(), "reenabling must reuse the existing browser")
Check(MacroFrame.Inset:IsShown() and not editor.NineSlice and not editor.backdropColor,
  "reenabling must keep the stock inset without restoring an extra editor border")
Check(not MacroHorizontalBarLeft:IsShown() and not horizontalBarRight:IsShown(), "reenabling must hide the overlapping divider again")
Check(#WhatevrOCDCharDB.macros.favorites == #saved.favorites and #WhatevrOCDDB.macros.favorites == #savedShared,
  "shared and local favorite records must survive disabling and reenabling")
MacroPopupFrame:Show(); Flush(); module:OnDisable(); module:OnEnable(); Flush()
Check(recent:IsShown() and MacroPopupFrame:GetHeight() == 555, "reenabling with the picker open must restore the recent strip")
Check(MacroFrame.panelWidth == 1005, "the open icon picker must be included when repositioning the expanded panel")
MacroPopupFrame:Hide(); Flush()

local duplicate1 = CreateMacro("Duplicate", 800, "/say duplicate")
local duplicate2 = CreateMacro("Duplicate", 801, "/say duplicate")
-- Resolve by icon because duplicate-name ordering is intentionally unspecified.
for id = 1, #accountMacros do
  if Macro(id).icon == 800 then duplicate1 = id elseif Macro(id).icon == 801 then duplicate2 = id end
end
macros:ToggleFavorite(duplicate2)
favorites = macros:GetGroups("account")
local duplicateFavorite
for _, macro in ipairs(favorites) do if macro.name == "Duplicate" then duplicateFavorite = macro end end
Check(duplicateFavorite and duplicateFavorite.icon == 801, "duplicate names and bodies must prefer the favorited icon")
local duplicateButton
for _, button in ipairs(browser.buttons) do if button:IsShown() and button.macro.id == duplicate1 then duplicateButton = button end end
Check(duplicateButton, "duplicate macro rows must remain visible")
duplicateButton:Click(); Flush()
Check(MacroFrame.selected == duplicate1, "duplicate identities must still select their actual native slot")
local identical = CreateMacro("Identical", 802, "/say identical")
CreateMacro("Identical", 802, "/say identical"); Flush()
macros:ToggleFavorite(identical)
local identicalCount = 0
for _, macro in ipairs(macros:GetGroups("account")) do if macro.name == "Identical" then identicalCount = identicalCount + 1 end end
Check(identicalCount == 1, "equivalent duplicate macros must support a favorite without duplicating its record")

for index = #accountMacros + 1, 52 do CreateMacro(("Layout%02d"):format(index), 900 + index, "/say layout " .. index) end
Flush()
favorites, others = macros:GetGroups("account")
Check(browser.buttons[#favorites + 1].points[1][3] == browser.buttons[#favorites + 9].points[1][3]
  and browser.buttons[#favorites + 10].points[1][3] < browser.buttons[#favorites + 9].points[1][3],
  "the wider browser must fit nine macros across before wrapping")
Check(browser.scrollBar:IsShown() and browser.child:GetHeight() > browser.scroll:GetHeight(),
  "large macro collections must remain scrollable above the taller command field")
UIParent:SetSize(430, 680)
Emit("DISPLAY_SIZE_CHANGED"); Flush()
Check(MacroFrame:GetWidth() == 390 and MacroFrame:GetHeight() == 600
  and browser.child:GetWidth() == browser.scroll:GetWidth(), "the larger panel must adapt its window and columns to a smaller screen")
for _, button in ipairs(browser.buttons) do
  if button:IsShown() then Check(button.points[1][2] + button:GetWidth() <= browser.child:GetWidth(), "macro columns must remain inside the viewport") end
end
UIParent:SetSize(1920, 1080)
Emit("UI_SCALE_CHANGED"); Flush()
Check(MacroFrame:GetWidth() == 480 and MacroFrame:GetHeight() == 700
  and MacroFrameScrollFrame:GetHeight() == 140 and MacroFrameTextBackground:GetParent() == editor,
  "resizing repeatedly must preserve the compact editor without accumulating offsets")

-- Differently scaled/wider bar labels must not leak into the uniform menu grid.
local matchedButton = browser.buttons[1]
ActionButton1, ActionButton2 = Widget(), Widget()
ActionButton1:SetSize(45, 45); ActionButton2:SetSize(45, 45)
ActionButton1.Name, ActionButton2.Name = Widget(ActionButton1), Widget(ActionButton2)
ActionButton1.Name:SetText("Unrelated macro")
ActionButton1.Name:SetFont("common-macro.ttf", 12, "OUTLINE")
ActionButton1.Name:SetSize(72, 30)
ActionButton1.Name:SetTextScale(0.4)
ActionButton2.Name:SetText(matchedButton.macro.name)
ActionButton2.Name:SetFont("matching-macro.ttf", 12, "OUTLINE")
ActionButton2.Name:SetSize(90, 40)
ActionButton2.Name:SetPoint("BOTTOM", ActionButton2, "BOTTOM", 0, 4)
ActionButton2.Name:SetTextScale(0.9)
ActionButton2.scale = 1.25
Emit("UPDATE_MACROS"); Flush()
local preview = matchedButton.Name
for _, button in ipairs(browser.buttons) do
  if button:IsShown() then
    local label = button.Name
    Check(label.font[1] == "common-macro.ttf" and math.abs(label.font[2] - 9.6) < 0.001 and label.textScale == 1,
      "all menu labels must share one font size regardless of individual bar scales")
    Check(label:GetWidth() <= button.Icon:GetWidth() and not label.wordWrap and not label.nonSpaceWrap and label.maxLines == 1,
      "labels must stay inside the icon on one line")
  end
end
ActionButton2.Name:SetTextScale(0.75); Emit("UPDATE_MACROS"); Flush()
Check(preview.textScale == 1 and math.abs(preview.font[2] - 9.6) < 0.001 and ActionButton2.Name:GetTextScale() == 0.75,
  "individual text fitting must not resize menu labels or mutate bar labels")
ActionButton1.Name:SetFont("common-macro.ttf", 18, "OUTLINE"); Flush()
Check(math.abs(preview.font[2] - 14.4) < 0.001 and preview:GetWidth() == 30 and preview.textScale == 1,
  "shared font-setting changes must update size without widening labels or fitting individual names")
local longName = "Unlock Pet Fami"
CreateMacro(longName, 1001, "/say long name"); Flush()
local longButton
for _, button in ipairs(browser.buttons) do if button:IsShown() and button.macro.name == longName then longButton = button end end
Check(longButton and longButton.Name:GetWidth() <= longButton.Icon:GetWidth(), "long names must obey the same icon bounds")
longButton.scripts.OnEnter(longButton)
Check(GameTooltip.text == longName, "the tooltip must retain the complete name when a label is truncated")
ActionButton1, ActionButton2 = nil, nil

-- Upgrade the first character's mixed legacy list, then keep shared choices
-- authoritative when other characters with older local lists load.
local function FavoriteRecord(scope, id)
  local name, icon, body = GetMacroInfo(id)
  return { scope = scope, name = name, icon = icon, body = body, lastID = id }
end
local legacyGeneral, legacyPersonal = FavoriteRecord("account", 1), FavoriteRecord("character", 121)
WhatevrOCDDB = { macros = { recentIcons = { 401 } } }
WhatevrOCDCharDB = {}
macros:Reconcile()
Check(#WhatevrOCDDB.macros.favorites == 0 and not WhatevrOCDDB.macros.favoritesInitialized,
  "loading an empty alt first must leave migration open for an existing General favorite list")
WhatevrOCDCharDB = { macros = { favorites = { Copy(legacyGeneral), Copy(legacyPersonal) } } }
macros:Reconcile()
Check(WhatevrOCDDB.macros.favoritesInitialized and #WhatevrOCDDB.macros.favorites == 1
  and WhatevrOCDDB.macros.favorites[1].name == legacyGeneral.name
  and #WhatevrOCDCharDB.macros.favorites == 1 and WhatevrOCDCharDB.macros.favorites[1].scope == "character",
  "upgrade must move General favorites into shared storage and retain Character favorites locally")
local migratedCharacter = WhatevrOCDCharDB
WhatevrOCDCharDB = { macros = { favorites = { FavoriteRecord("account", 2) } } }
macros:Reconcile()
Check(#macros:GetGroups("account") == 1 and macros:GetGroups("account")[1].name == legacyGeneral.name
  and #macros:GetGroups("character") == 0 and #WhatevrOCDCharDB.macros.favorites == 0,
  "older local General favorites must not override an existing shared list")
macros:ToggleFavorite(1)
WhatevrOCDCharDB = { macros = { favorites = { Copy(legacyGeneral) } } }
macros:Reconcile()
Check(#macros:GetGroups("account") == 0 and #WhatevrOCDDB.macros.favorites == 0,
  "an empty shared list must not import stale General favorites from another character")
macros:ToggleFavorite(1)
WhatevrOCDCharDB = migratedCharacter; macros:Reconcile()
Check(#macros:GetGroups("account") == 1 and #macros:GetGroups("character") == 1,
  "favoriting a General macro on another character must appear alongside this character's local favorites")
local renamedShared = EditMacro(1, "ZZShared", nil, "/say shared edit"); Flush()
WhatevrOCDCharDB = {}; macros:Reconcile()
Check(macros:GetGroups("account")[1].name == "ZZShared" and WhatevrOCDDB.macros.favorites[1].body == "/say shared edit",
  "shared favorites must retain rename and body edits across characters")
DeleteMacro(renamedShared); Flush()
WhatevrOCDCharDB = migratedCharacter; macros:Reconcile()
Check(#macros:GetGroups("account") == 0 and #WhatevrOCDDB.macros.favorites == 0 and #macros:GetGroups("character") == 1,
  "deleting a shared favorite must remove its shared record without deleting Character favorites")

-- Sanitize saved data without requiring a maintained catalogue of icon names.
WhatevrOCDDB = { macros = { obsolete = true, recentIcons = { "401", 401, false, 134400, "Interface/Icons/INV_SWORD_01" } } }
WhatevrOCDCharDB = { macros = { obsolete = true, favorites = { false, { scope = "bad", name = "X", body = "" } }, collapsed = { account = true, bad = true } } }
macros:Reconcile()
icons = macros:GetRecentIcons()
Check(#icons == 2 and icons[1] == 401 and icons[2] == "interface\\icons\\inv_sword_01", "saved icons must normalize and deduplicate")
Check(WhatevrOCDDB.macros.obsolete == nil and WhatevrOCDCharDB.macros.obsolete == nil and #WhatevrOCDCharDB.macros.favorites == 0
  and not WhatevrOCDCharDB.macros.collapsed.bad, "malformed saved metadata must be pruned")
print("Macro favorites, native selection, editing, recent icons and lifecycle tests passed")
