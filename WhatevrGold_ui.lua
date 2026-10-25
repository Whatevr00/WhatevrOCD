local _, core = ...
local manager, gold = core.InventoryManager, core.Gold
local Read = core.SafeCallValues

local function Group(value)
  local text = tostring(math.floor(value))
  repeat
    local count
    text, count = text:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
    if count == 0 then return text end
  until false
end

local function Money(value)
  if type(value) ~= "number" then return "Unavailable" end
  if value > 0 and value < 10000 then return "<1 g" end
  return Group(value / 10000) .. " g"
end

local function ClassColor(class)
  local color=class and (Read(C_ClassColor and C_ClassColor.GetClassColor,class)
    or RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
  local r,g,b
  if color then
    r,g,b=Read(color.GetRGB,color)
    r,g,b=r or color.r,g or color.g,b or color.b
  end
  return r or 1,g or 1,b or 1
end

local function Text(parent, value, x, y, style)
  local text = parent:CreateFontString(nil, "ARTWORK", style or "GameFontHighlight")
  text:SetPoint("TOPLEFT", x, y)
  text:SetJustifyH("LEFT")
  text:SetText(value)
  return text
end

local function Card(parent, height)
  local card = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
  card:SetHeight(height)
  return card
end

local function CreatePage(parent)
  local page = CreateFrame("Frame", nil, parent)
  manager:CreatePageHeading(page,"Gold",
    "Keep a set amount on this character. Move the rest to your Warband bank.")

  local shared, ignored = Card(page, 430), Card(page, 430)
  shared:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -52)
  shared:SetPoint("TOPRIGHT", page, "TOP", -8, -52)
  ignored:SetPoint("TOPLEFT", page, "TOP", 8, -52)
  ignored:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -52)
  Text(shared, "Default for all characters", 16, -14, "GameFontNormalLarge")
  Text(shared, "Keep this much gold", 16, -40)
  manager:CreateDivider(shared,-122)
  local characterRules=Text(shared, "", 16, -130, "GameFontNormal")
  Text(ignored, "Ignored characters", 16, -14, "GameFontNormalLarge")
  Text(ignored, "Checked characters will not move gold.", 16, -40, "GameFontHighlight")

  local function Setting(key, value, scope)
    gold:SetSetting(key, value, scope)
    page:Refresh()
  end
  local excluded = manager:CreateCheck(shared, "Disable for this character", 12, -150, function(value) Setting("excluded", value, "character") end)
  local override = manager:CreateCheck(shared, "Use a different target", 12, -184, function(value)
    local account = gold:GetSettings()
    Setting("target", value and account.target or nil, "character")
  end)
  local characterHint = Text(shared, "", 16, -286, "GameFontHighlightSmall")
  characterHint:ClearAllPoints()
  characterHint:SetPoint("BOTTOMLEFT", shared, "BOTTOMLEFT", 16, 16)
  characterHint:SetPoint("BOTTOMRIGHT", shared, "BOTTOMRIGHT", -16, 16)

  local function TargetEditor(parentCard, y, scope, width)
    local editor = CreateFrame("Frame", nil, parentCard)
    editor.scope = scope
    editor:SetPoint("TOPLEFT", 16, y); editor:SetPoint("TOPRIGHT", -16, y); editor:SetHeight(74)
    local edit = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
    edit:SetSize(width, 30); edit:SetPoint("TOPLEFT", 4, 0)
    edit:SetAutoFocus(false); edit:SetNumeric(true); edit:SetMaxLetters(9)
    edit:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    local message = Text(editor, "", 0, -40, "GameFontHighlightSmall")
    message:SetPoint("TOPRIGHT", editor, "TOPRIGHT", 0, -40)
    local messageKey = "gold.ui.targetFeedback." .. scope
    local function ClearMessage()
      core:CancelDeferred(messageKey); message:SetText("")
    end
    editor:HookScript("OnHide", ClearMessage)
    local save
    local function SavedValue()
      local account, current = gold:GetSettings()
      return scope == "character" and (current.target or account.target) or account.target
    end
    function editor:Reset()
      self.dirty = false; self.syncing = true
      edit:SetText(tostring(SavedValue()))
      self.syncing = false; ClearMessage()
      if save then save:Disable() end
    end
    local function Commit()
      if not editor.dirty then return end
      if not edit:GetText():match("^%d+$") or not gold:SetSetting("target", edit:GetText(), scope) then
        message:SetText("|cffff6060Enter a whole amount from 0 to 999,999,999.|r")
        return
      end
      editor:Reset(); edit:ClearFocus()
      message:SetText("|cff80ff80Target saved.|r")
      core:Defer(messageKey, 2, function() message:SetText("") end, "inventoryAutomation")
      page:Refresh()
    end
    save = manager:CreateButton(editor, "Save", 0, 0, 74, Commit)
    save:ClearAllPoints(); save:SetPoint("LEFT",edit,"RIGHT",10,0)
    save:Disable()
    edit:SetScript("OnTextChanged", function()
      if editor.syncing then return end
      editor.dirty = edit:GetText() ~= tostring(SavedValue())
      save:SetEnabled(editor.dirty); ClearMessage()
      page:Refresh()
    end)
    edit:SetScript("OnEnterPressed", Commit)
    edit:SetScript("OnEscapePressed", function() editor:Reset(); edit:ClearFocus(); page:Refresh() end)
    function editor:Sync()
      if not self.dirty and not edit:HasFocus() and edit:GetText() ~= tostring(SavedValue()) then
        self.syncing = true; edit:SetText(tostring(SavedValue())); self.syncing = false
      end
    end
    return editor
  end
  local defaultTarget = TargetEditor(shared, -64, "account", 88)
  local characterTarget = TargetEditor(shared, -220, "character", 88)

  local scroll = CreateFrame("Frame", nil, ignored, "WowScrollBoxList")
  scroll:SetPoint("TOPLEFT", 12, -66); scroll:SetPoint("BOTTOMRIGHT", -28, 42)
  local bar = CreateFrame("EventFrame", nil, ignored, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 5, 0); bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 5, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(42)
  view:SetElementInitializer("Button", function(row, data)
    if not row.goldInitialized then
      row.goldInitialized=true
      row:RegisterForClicks("LeftButtonUp")
      row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      row.check=manager:CreateCheck(row, "", 0, -4, function(value) gold:SetCharacterExcluded(row.guid,value) end)
      row.name=Text(row, "", 34, -5)
      row.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -150, -5)
      row.name:SetWordWrap(false)
      row.realm=row:CreateFontString(nil,"ARTWORK","GameFontDisableSmall")
      row.realm:SetPoint("TOPRIGHT",row,"TOPRIGHT",-4,-7); row.realm:SetWidth(134); row.realm:SetJustifyH("RIGHT")
      row.cap=row:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall")
      row.cap:SetPoint("TOPLEFT",row,"TOPLEFT",34,-23); row.cap:SetPoint("TOPRIGHT",row,"TOPRIGHT",-4,-23); row.cap:SetJustifyH("LEFT")
      row.realm:SetWordWrap(false)
      row.currentDivider=manager:CreateDivider(row,-40)
      row:SetScript("OnClick", function() gold:SetCharacterExcluded(row.guid,not row.check:GetChecked()) end)
    end
    row.guid=data.guid
    row.currentDivider:SetShown(data.current==true)
    row.check:SetChecked(data.excluded)
    row.name:SetTextColor(ClassColor(data.class))
    row.name:SetText(data.name)
    row.realm:SetText(data.realm)
    row.cap:SetText(data.excluded and "|cffffcc00Disabled|r" or "Target: " .. Group(data.target) .. " g")
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(scroll, bar, view)
  if ScrollUtil.AddManagedScrollBarVisibilityBehavior then ScrollUtil.AddManagedScrollBarVisibilityBehavior(scroll,bar) end
  local rosterHint=Text(ignored, "Characters appear here after logging in with this addon.", 16, -286, "GameFontDisableSmall")
  rosterHint:ClearAllPoints()
  rosterHint:SetPoint("BOTTOMLEFT", ignored, "BOTTOMLEFT", 16, 16)
  rosterHint:SetPoint("BOTTOMRIGHT", ignored, "BOTTOMRIGHT", -16, 16)

  local carriedCard, bankCard = Card(page, 70), Card(page, 70)
  carriedCard:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
  carriedCard:SetPoint("BOTTOMRIGHT", page, "BOTTOM", -8, 0)
  bankCard:SetPoint("BOTTOMLEFT", page, "BOTTOM", 8, 0)
  bankCard:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
  local function BalanceRow(card,label)
    local amount=card:CreateFontString(nil,"ARTWORK","GameFontNormalLarge")
    amount:SetPoint("RIGHT",card,"RIGHT",-16,0); amount:SetJustifyH("RIGHT")
    local name=card:CreateFontString(nil,"ARTWORK","GameFontHighlight")
    name:SetPoint("LEFT",card,"LEFT",16,0); name:SetPoint("RIGHT",amount,"LEFT",-12,0)
    name:SetJustifyH("LEFT"); name:SetWordWrap(false); name:SetText(label)
    return amount
  end
  local carried=BalanceRow(carriedCard,"On this character")
  local bank=BalanceRow(bankCard,"Warband bank")
  local lastRosterVersion
  function page:Refresh()
    local account, current = gold:GetSettings()
    local _,class=Read(UnitClass,"player")
    local r,g,b=ClassColor(class)
    characterRules:SetText(("|cff%02x%02x%02x%s|r Rules"):format(
      math.floor(r*255+0.5),math.floor(g*255+0.5),math.floor(b*255+0.5),Read(UnitName,"player") or "Character"))
    excluded:SetChecked(current.excluded); override:SetChecked(current.target ~= nil)
    defaultTarget:Sync()
    characterTarget:SetShown(current.target ~= nil)
    if current.target ~= nil then characterTarget:Sync()
    elseif characterTarget.dirty then characterTarget:Reset() end
    local target = current.target or account.target
    characterHint:SetText(current.excluded and "|cffffcc00Disabled|r" or
      (current.target ~= nil and "Character target: " or "Using the default: ") .. Group(target) .. " g")
    carried:SetText(Money(Read(GetMoney)))
    local bankType = Enum and Enum.BankType and Enum.BankType.Account
    bank:SetText(Money(bankType and Read(C_Bank and C_Bank.FetchDepositedMoney, bankType)))
    local version=gold:GetCharacterVersion()
    if lastRosterVersion~=version then
      scroll:SetDataProvider(CreateDataProvider(gold:GetCharacters()),true)
      lastRosterVersion=gold:GetCharacterVersion()
    end
  end
  page:SetScript("OnShow", function(self)
    for _, event in ipairs({"PLAYER_MONEY", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED"}) do self:RegisterEvent(event) end
  end)
  page:SetScript("OnHide", function(self)
    self:UnregisterAllEvents()
    defaultTarget:Reset(); characterTarget:Reset()
  end)
  page:SetScript("OnEvent", function() manager:RefreshSelected() end)
  return page
end
manager:RegisterPage("gold", 40, CreatePage, "Gold")

local settingsRegistered = false
function gold:RegisterSettings()
  if settingsRegistered then return true end
  local settings = core.SettingsAPI or _G.Settings
  local helpers = core.SettingsHelpers
  if not settings or not helpers or not helpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox", "RegisterAddOnCategory") then return false end
  local parent = manager:GetSettingsCategory()
  if not parent then return false end
  local category = settings.RegisterVerticalLayoutSubcategory(parent, "Gold")
  helpers:AddHeader(category, "Gold Balancing")
  helpers:AddCheckbox(category, "WHATEVROCD_GOLD_ENABLED", "Enable Automatic Gold Balancing", false,
    function() return gold:GetSettings().enabled end,
    function(value) gold:SetSetting("enabled", value) end,
    "Automatically balances gold with your saved target when an available Warband bank opens. New characters start disabled.")
  helpers:AddCheckbox(category, "WHATEVROCD_GOLD_WITHDRAW", "Top up from the bank when below target", true,
    function() return gold:GetSettings().withdraw end,
    function(value) gold:SetSetting("withdraw", value) end,
    "When off, only excess gold is deposited.")
  settings.RegisterAddOnCategory(category)
  settingsRegistered = true
  return true
end
