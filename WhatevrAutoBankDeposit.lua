local addonName, core = ...

local defaults = {
  enabled = true,
  autoDepositEarmarked = false,
  items = {},
}

local settingsPanel
local bankOpen = false

local function ensureDB()
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.autoBankDeposit = WhatevrOCDDB.autoBankDeposit or {}

  local db = WhatevrOCDDB.autoBankDeposit
  if type(db.enabled) ~= "boolean" then
    db.enabled = defaults.enabled
  end
  if type(db.autoDepositEarmarked) ~= "boolean" then
    db.autoDepositEarmarked = defaults.autoDepositEarmarked
  end
  if type(db.items) ~= "table" then
    db.items = {}
  end

  for itemID, selected in pairs(db.items) do
    local numericID = tonumber(itemID)
    if not numericID or numericID < 1 or selected ~= true then
      db.items[itemID] = nil
    elseif numericID ~= itemID then
      db.items[itemID] = nil
      db.items[numericID] = true
    end
  end

  return db
end

local function getItemID(value)
  if type(value) == "number" then
    return value > 0 and math.floor(value) or nil
  end
  if type(value) ~= "string" then
    return nil
  end

  local itemID = value:match("|Hitem:(%d+):") or value:match("item:(%d+)") or value:match("^%s*(%d+)%s*$")
  itemID = tonumber(itemID)
  return itemID and itemID > 0 and itemID or nil
end

local function getItemDisplay(itemID)
  local item = Item and Item:CreateFromItemID(itemID)
  local name = (item and item:GetItemName()) or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID))
  local icon = (item and item:GetItemIcon()) or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID))
  return name or ("Item " .. itemID), icon or 134400
end

local function refreshSettingsPanel()
  if settingsPanel and settingsPanel.RefreshItems then
    settingsPanel:RefreshItems()
  end
end

local function addItem(itemID)
  itemID = getItemID(itemID)
  if not itemID then
    return false
  end

  local db = ensureDB()
  db.items[itemID] = true

  if C_Item and C_Item.RequestLoadItemDataByID then
    C_Item.RequestLoadItemDataByID(itemID)
  end
  refreshSettingsPanel()
  return true
end

local function createSettingsPanel()
  if not Settings
    or not Settings.RegisterCanvasLayoutSubcategory
    or not Settings.RegisterAddOnCategory then
    return
  end

  local rootCategory = core and core.GetRootCategory and core:GetRootCategory() or nil
  if not rootCategory then
    return
  end

  local panel = CreateFrame("Frame", "WhatevrOCD_AutoBankDepositSettings")
  settingsPanel = panel

  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("Auto Bank Deposit")

  local description = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  description:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
  description:SetPoint("RIGHT", panel, "RIGHT", -24, 0)
  description:SetJustifyH("LEFT")
  description:SetText("Items on this list are moved from your bags into your personal bank when you open it.")

  local enabled = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  enabled:SetPoint("TOPLEFT", description, "BOTTOMLEFT", -3, -14)
  enabled.Text:SetText("Auto-deposit items from the custom list")
  enabled:SetScript("OnClick", function(self)
    ensureDB().enabled = self:GetChecked() == true
  end)
  panel.enabledCheck = enabled

  local earmarked = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  earmarked:SetPoint("TOPLEFT", enabled, "BOTTOMLEFT", 0, -8)
  earmarked.Text:SetText("Auto-deposit earmarked items")
  earmarked:SetScript("OnClick", function(self)
    ensureDB().autoDepositEarmarked = self:GetChecked() == true
  end)
  panel.earmarkedCheck = earmarked

  local earmarkedHint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  earmarkedHint:SetPoint("TOPLEFT", earmarked.Text, "BOTTOMLEFT", 0, -3)
  earmarkedHint:SetText("Uses your character bank tab deposit assignments.")

  local inputLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  inputLabel:SetPoint("TOPLEFT", earmarkedHint, "BOTTOMLEFT", 0, -18)
  inputLabel:SetText("Add an item")

  local input = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
  input:SetSize(300, 30)
  input:SetPoint("TOPLEFT", inputLabel, "BOTTOMLEFT", 4, -5)
  input:SetAutoFocus(false)
  input:SetMaxLetters(255)
  input:SetTextInsets(6, 6, 0, 0)
  input:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
  end)
  panel.input = input

  local addButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  addButton:SetSize(82, 24)
  addButton:SetPoint("LEFT", input, "RIGHT", 8, 0)
  addButton:SetText("Add")
  panel.addButton = addButton

  local hint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", input, "BOTTOMLEFT", 0, -5)
  hint:SetText("Enter an item ID, paste an item link, or drag an item here.")

  local feedback = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  feedback:SetPoint("LEFT", addButton, "RIGHT", 10, 0)
  feedback:SetJustifyH("LEFT")
  panel.feedback = feedback

  local function submitItem()
    if addItem(input:GetText()) then
      input:SetText("")
      input:ClearFocus()
      feedback:SetText("")
    else
      feedback:SetText("|cffff6060Enter a valid item ID or item link.|r")
    end
  end

  input:SetScript("OnEnterPressed", submitItem)
  input:SetScript("OnReceiveDrag", function()
    local cursorType, itemID, itemLink = GetCursorInfo()
    if cursorType == "item" and addItem(itemLink or itemID) then
      ClearCursor()
      input:SetText("")
      feedback:SetText("")
    end
  end)
  addButton:SetScript("OnClick", submitItem)

  local listTitle = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  listTitle:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -20)
  listTitle:SetText("Items to deposit")

  local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", listTitle, "BOTTOMLEFT", 0, -8)
  scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -48, 18)

  local list = CreateFrame("Frame", nil, scroll)
  list:SetSize(1, 1)
  scroll:SetScrollChild(list)
  scroll:SetScript("OnSizeChanged", function(_, width)
    list:SetWidth(math.max(1, width))
  end)

  panel.itemScroll = scroll
  panel.itemList = list
  panel.rows = {}

  local emptyText = list:CreateFontString(nil, "ARTWORK", "GameFontDisable")
  emptyText:SetPoint("TOPLEFT", 4, -4)
  emptyText:SetText("No items have been added.")
  panel.emptyText = emptyText

  local function acquireRow(index)
    local row = panel.rows[index]
    if row then
      return row
    end

    row = CreateFrame("Frame", nil, list)
    row:SetHeight(36)
    row:SetPoint("LEFT")
    row:SetPoint("RIGHT")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(30, 30)
    row.icon:SetPoint("LEFT", 2, 0)

    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 9, 0)
    row.name:SetJustifyH("LEFT")

    row.remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.remove:SetSize(70, 22)
    row.remove:SetPoint("RIGHT", -2, 0)
    row.remove:SetText("Remove")
    row.name:SetPoint("RIGHT", row.remove, "LEFT", -8, 0)

    panel.rows[index] = row
    return row
  end

  function panel:RefreshItems()
    local db = ensureDB()
    enabled:SetChecked(db.enabled)
    earmarked:SetChecked(db.autoDepositEarmarked)

    local itemIDs = {}
    for itemID, selected in pairs(db.items) do
      if selected == true then
        itemIDs[#itemIDs + 1] = itemID
      end
    end
    table.sort(itemIDs)

    for index, row in ipairs(self.rows) do
      row:Hide()
    end

    emptyText:SetShown(#itemIDs == 0)
    list:SetHeight(math.max(1, #itemIDs * 38))
    for index, itemID in ipairs(itemIDs) do
      local row = acquireRow(index)
      local name, icon = getItemDisplay(itemID)
      row:SetPoint("TOP", 0, -((index - 1) * 38))
      row.icon:SetTexture(icon)
      row.name:SetText(name .. "  |cff888888(" .. itemID .. ")|r")
      row.remove:SetScript("OnClick", function()
        ensureDB().items[itemID] = nil
        panel:RefreshItems()
      end)
      row:Show()
    end
  end

  panel:SetScript("OnShow", function(self)
    self:RefreshItems()
  end)

  local itemDataFrame = CreateFrame("Frame")
  itemDataFrame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
  itemDataFrame:SetScript("OnEvent", function()
    if panel:IsShown() then
      panel:RefreshItems()
    end
  end)

  local category = Settings.RegisterCanvasLayoutSubcategory(rootCategory, panel, "Auto Bank Deposit")
  Settings.RegisterAddOnCategory(category)
end

local function depositEarmarkedItems()
  local db = ensureDB()
  local bankType = Enum and Enum.BankType and Enum.BankType.Character
  if not db.autoDepositEarmarked
    or not bankOpen
    or not bankType
    or not C_Bank
    or not C_Bank.AutoDepositItemsIntoBank then
    return false
  end

  if C_Bank.DoesBankTypeSupportAutoDeposit
    and not C_Bank.DoesBankTypeSupportAutoDeposit(bankType) then
    return false
  end

  C_Bank.AutoDepositItemsIntoBank(bankType)
  return true
end

local function depositConfiguredItems()
  local db = ensureDB()
  if not db.enabled
    or not bankOpen
    or InCombatLockdown()
    or not C_Container
    or not C_Container.GetContainerNumSlots then
    return
  end

  local sourceBags = {}
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    sourceBags[#sourceBags + 1] = bag
  end
  if Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag then
    sourceBags[#sourceBags + 1] = Enum.BagIndex.ReagentBag
  end

  local bankBags = {}
  if Enum and Enum.BagIndex and Enum.BagIndex.CharacterBankTab_1 then
    for index = 1, 6 do
      local bag = Enum.BagIndex["CharacterBankTab_" .. index]
      if bag then
        bankBags[#bankBags + 1] = bag
      end
    end
  elseif Enum and Enum.BagIndex and Enum.BagIndex.Bank then
    bankBags[1] = Enum.BagIndex.Bank
  end

  if #bankBags == 0 then
    return
  end

  local queuedSlots = {}
  for _, bag in ipairs(sourceBags) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID and db.items[info.itemID] then
        queuedSlots[#queuedSlots + 1] = { bag = bag, slot = slot, itemID = info.itemID }
      end
    end
  end

  local function findBankTarget(itemID)
    local emptyBag, emptySlot
    local maxStack = C_Item and C_Item.GetItemMaxStackSizeByID and C_Item.GetItemMaxStackSizeByID(itemID)

    for _, bag in ipairs(bankBags) do
      for slot = 1, C_Container.GetContainerNumSlots(bag) do
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then
          if maxStack and info.itemID == itemID and info.stackCount < maxStack and not info.isLocked then
            return bag, slot
          end
        elseif not emptyBag then
          emptyBag, emptySlot = bag, slot
        end
      end
    end

    return emptyBag, emptySlot
  end

  local index = 1
  local lockedRetries = 0
  local transferRetries = 0
  local function depositNext()
    if not bankOpen then
      return
    end

    local queued = queuedSlots[index]
    if not queued then
      return
    end

    local info = C_Container.GetContainerItemInfo(queued.bag, queued.slot)
    if info and info.itemID == queued.itemID and db.items[info.itemID] then
      if info.isLocked then
        lockedRetries = lockedRetries + 1
        if lockedRetries <= 20 then
          C_Timer.After(0.05, depositNext)
          return
        end
      else
        local targetBag, targetSlot = findBankTarget(info.itemID)
        if targetBag then
          C_Container.PickupContainerItem(queued.bag, queued.slot)
          C_Container.PickupContainerItem(targetBag, targetSlot)
          ClearCursor()
          transferRetries = transferRetries + 1
          if transferRetries <= 20 then
            C_Timer.After(0.05, depositNext)
            return
          end
        else
          UIErrorsFrame:AddMessage("Auto Bank Deposit stopped: your character bank is full.", 1, 0.1, 0.1, 1)
          return
        end
      end
    end

    index = index + 1
    lockedRetries = 0
    transferRetries = 0
    C_Timer.After(0.05, depositNext)
  end

  depositNext()
end

local function enableAutoDeposit()
  local eventFrame = CreateFrame("Frame")
  eventFrame:RegisterEvent("BANKFRAME_OPENED")
  eventFrame:RegisterEvent("BANKFRAME_CLOSED")
  eventFrame:SetScript("OnEvent", function(_, event)
    bankOpen = event == "BANKFRAME_OPENED"
    if bankOpen then
      C_Timer.After(0.1, function()
        local depositedEarmarked = depositEarmarkedItems()
        C_Timer.After(depositedEarmarked and 0.5 or 0, depositConfiguredItems)
      end)
    end
  end)
end

local module = {
  id = "autoBankDeposit",
  name = "Auto Bank Deposit",
  description = "Moves selected items from your bags into your personal bank when it opens.",
  defaultEnabled = true,
}

function module:OnEnable()
  ensureDB()
  createSettingsPanel()
  enableAutoDeposit()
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
