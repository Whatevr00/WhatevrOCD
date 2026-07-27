local addonName, core = ...

local defaults = {
  enabled = true,
  warbandEnabled = true,
  items = {},
  warbandItems = {},
}

local settingsPanel
local bankOpen = false

local function normalizeItemSet(items)
  for itemID, selected in pairs(items) do
    local numericID = tonumber(itemID)
    if not numericID or numericID < 1 or selected ~= true then
      items[itemID] = nil
    elseif numericID ~= itemID then
      items[itemID] = nil
      items[numericID] = true
    end
  end
end

local function ensureDB()
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.autoBankDeposit = WhatevrOCDDB.autoBankDeposit or {}

  local db = WhatevrOCDDB.autoBankDeposit
  if type(db.enabled) ~= "boolean" then
    db.enabled = defaults.enabled
  end
  if type(db.warbandEnabled) ~= "boolean" then
    db.warbandEnabled = defaults.warbandEnabled
  end
  if type(db.items) ~= "table" then
    db.items = {}
  end
  if type(db.warbandItems) ~= "table" then
    db.warbandItems = {}
  end

  db.autoDepositEarmarked = nil
  normalizeItemSet(db.items)
  normalizeItemSet(db.warbandItems)
  for itemID in pairs(db.warbandItems) do
    db.items[itemID] = nil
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

local function addItem(itemID, destination)
  itemID = getItemID(itemID)
  if not itemID then
    return false
  end

  local db = ensureDB()
  if destination == "warband" then
    db.items[itemID] = nil
    db.warbandItems[itemID] = true
  else
    db.warbandItems[itemID] = nil
    db.items[itemID] = true
  end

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
  description:SetText("Assign specific items to your personal bank or warband bank. Matching items move automatically when you open the bank.")

  local enabled = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  enabled:SetPoint("TOPLEFT", description, "BOTTOMLEFT", -3, -14)
  enabled.Text:SetText("Auto-deposit personal bank items")
  enabled:SetScript("OnClick", function(self)
    ensureDB().enabled = self:GetChecked() == true
  end)
  panel.enabledCheck = enabled

  local warbandEnabled = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  warbandEnabled:SetPoint("TOPLEFT", enabled, "BOTTOMLEFT", 0, -8)
  warbandEnabled.Text:SetText("Auto-deposit warband bank items")
  warbandEnabled:SetScript("OnClick", function(self)
    ensureDB().warbandEnabled = self:GetChecked() == true
  end)
  panel.warbandEnabledCheck = warbandEnabled

  local inputLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  inputLabel:SetPoint("TOPLEFT", warbandEnabled, "BOTTOMLEFT", 3, -18)
  inputLabel:SetText("Add an item")

  local input = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
  input:SetSize(260, 30)
  input:SetPoint("TOPLEFT", inputLabel, "BOTTOMLEFT", 4, -5)
  input:SetAutoFocus(false)
  input:SetMaxLetters(255)
  input:SetTextInsets(6, 6, 0, 0)
  input:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
  end)
  panel.input = input

  local personalButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  personalButton:SetSize(90, 24)
  personalButton:SetPoint("LEFT", input, "RIGHT", 8, 0)
  personalButton:SetText("Personal")
  panel.personalButton = personalButton

  local warbandButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  warbandButton:SetSize(90, 24)
  warbandButton:SetPoint("LEFT", personalButton, "RIGHT", 6, 0)
  warbandButton:SetText("Warband")
  panel.warbandButton = warbandButton

  local hint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", input, "BOTTOMLEFT", 0, -5)
  hint:SetText("Enter an item ID or link, then choose its destination. You can also drag an item onto either button.")

  local feedback = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  feedback:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -4)
  feedback:SetJustifyH("LEFT")
  feedback:SetText(" ")
  panel.feedback = feedback

  local function submitItem(destination)
    if addItem(input:GetText(), destination) then
      input:SetText("")
      input:ClearFocus()
      feedback:SetText(destination == "warband" and "|cff80c0ffAssigned to warband bank.|r" or "|cff80ff80Assigned to personal bank.|r")
    else
      feedback:SetText("|cffff6060Enter a valid item ID or item link.|r")
    end
  end

  local function receiveDraggedItem(destination)
    local cursorType, itemID, itemLink = GetCursorInfo()
    if cursorType == "item" and addItem(itemLink or itemID, destination) then
      ClearCursor()
      input:SetText("")
      feedback:SetText(destination == "warband" and "|cff80c0ffAssigned to warband bank.|r" or "|cff80ff80Assigned to personal bank.|r")
    end
  end

  input:SetScript("OnEnterPressed", function()
    submitItem("personal")
  end)
  input:SetScript("OnReceiveDrag", function()
    local cursorType, itemID, itemLink = GetCursorInfo()
    if cursorType == "item" then
      input:SetText(itemLink or tostring(itemID))
      ClearCursor()
      feedback:SetText("Choose Personal or Warband.")
    end
  end)
  personalButton:SetScript("OnClick", function()
    submitItem("personal")
  end)
  personalButton:SetScript("OnReceiveDrag", function()
    receiveDraggedItem("personal")
  end)
  warbandButton:SetScript("OnClick", function()
    submitItem("warband")
  end)
  warbandButton:SetScript("OnReceiveDrag", function()
    receiveDraggedItem("warband")
  end)

  local listTitle = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  listTitle:SetPoint("TOPLEFT", feedback, "BOTTOMLEFT", 0, -14)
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
    warbandEnabled:SetChecked(db.warbandEnabled)

    local entries = {}
    for itemID, selected in pairs(db.items) do
      if selected == true then
        entries[#entries + 1] = { itemID = itemID, destination = "personal" }
      end
    end
    for itemID, selected in pairs(db.warbandItems) do
      if selected == true then
        entries[#entries + 1] = { itemID = itemID, destination = "warband" }
      end
    end
    table.sort(entries, function(left, right)
      if left.destination ~= right.destination then
        return left.destination == "personal"
      end
      return left.itemID < right.itemID
    end)

    for index, row in ipairs(self.rows) do
      row:Hide()
    end

    emptyText:SetShown(#entries == 0)
    list:SetHeight(math.max(1, #entries * 38))
    for index, entry in ipairs(entries) do
      local itemID = entry.itemID
      local destination = entry.destination
      local row = acquireRow(index)
      local name, icon = getItemDisplay(itemID)
      local destinationText = destination == "warband"
        and "|cff80c0ffWarband bank|r"
        or "|cff80ff80Personal bank|r"
      row:SetPoint("TOP", 0, -((index - 1) * 38))
      row.icon:SetTexture(icon)
      row.name:SetText(name .. "  |cff888888(" .. itemID .. ")|r  -  " .. destinationText)
      row.remove:SetScript("OnClick", function()
        local currentDB = ensureDB()
        if destination == "warband" then
          currentDB.warbandItems[itemID] = nil
        else
          currentDB.items[itemID] = nil
        end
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

local function getSourceBags()
  local sourceBags = {}
  local seen = {}
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    sourceBags[#sourceBags + 1] = bag
    seen[bag] = true
  end
  local reagentBag = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  if reagentBag and not seen[reagentBag] then
    sourceBags[#sourceBags + 1] = reagentBag
  end
  return sourceBags
end

local function getBankBags(bankType)
  local bankBags = {}
  if not (Enum and Enum.BagIndex and Enum.BankType) then
    return bankBags
  end

  if bankType == Enum.BankType.Account and Enum.BagIndex.AccountBankTab_1 then
    for index = 1, 5 do
      local bag = Enum.BagIndex["AccountBankTab_" .. index]
      if bag then
        bankBags[#bankBags + 1] = bag
      end
    end
  elseif bankType == Enum.BankType.Character and Enum.BagIndex.CharacterBankTab_1 then
    for index = 1, 6 do
      local bag = Enum.BagIndex["CharacterBankTab_" .. index]
      if bag then
        bankBags[#bankBags + 1] = bag
      end
    end
  elseif bankType == Enum.BankType.Character and Enum.BagIndex.Bank then
    bankBags[1] = Enum.BagIndex.Bank
  end
  return bankBags
end

local function isItemAllowedInBank(bankType, bag, slot)
  if not C_Bank
    or not C_Bank.IsItemAllowedInBankType
    or not ItemLocation
    or not ItemLocation.CreateFromBagAndSlot then
    return true
  end

  local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
  local succeeded, allowed = pcall(C_Bank.IsItemAllowedInBankType, bankType, location)
  return not succeeded or allowed == true
end

local function depositConfiguredItems(itemSet, bankType, bankLabel, onComplete)
  local function finish()
    if onComplete then
      onComplete()
    end
  end

  if not bankOpen
    or InCombatLockdown()
    or not bankType
    or not C_Container
    or not C_Container.GetContainerNumSlots then
    finish()
    return
  end

  if C_Bank and C_Bank.FetchBankLockedReason and C_Bank.FetchBankLockedReason(bankType) then
    UIErrorsFrame:AddMessage("Auto Bank Deposit skipped: " .. bankLabel .. " is unavailable.", 1, 0.1, 0.1, 1)
    finish()
    return
  end

  local bankBags = getBankBags(bankType)
  if #bankBags == 0 then
    finish()
    return
  end

  local queuedSlots = {}
  for _, bag in ipairs(getSourceBags()) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info
        and info.itemID
        and itemSet[info.itemID]
        and isItemAllowedInBank(bankType, bag, slot) then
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
      finish()
      return
    end

    local queued = queuedSlots[index]
    if not queued then
      finish()
      return
    end

    local info = C_Container.GetContainerItemInfo(queued.bag, queued.slot)
    if info and info.itemID == queued.itemID and itemSet[info.itemID] then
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
          UIErrorsFrame:AddMessage("Auto Bank Deposit stopped: " .. bankLabel .. " is full.", 1, 0.1, 0.1, 1)
          finish()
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

local function runConfiguredDeposits()
  local db = ensureDB()
  local tasks = {}
  local characterBank = Enum and Enum.BankType and Enum.BankType.Character
  local warbandBank = Enum and Enum.BankType and Enum.BankType.Account

  if db.enabled and next(db.items) then
    tasks[#tasks + 1] = {
      itemSet = db.items,
      bankType = characterBank,
      label = "your personal bank",
    }
  end
  if db.warbandEnabled and next(db.warbandItems) then
    tasks[#tasks + 1] = {
      itemSet = db.warbandItems,
      bankType = warbandBank,
      label = "your warband bank",
    }
  end

  local index = 0
  local function runNext()
    index = index + 1
    local task = tasks[index]
    if task then
      depositConfiguredItems(task.itemSet, task.bankType, task.label, runNext)
    end
  end
  runNext()
end

local function enableAutoDeposit()
  local eventFrame = CreateFrame("Frame")
  eventFrame:RegisterEvent("BANKFRAME_OPENED")
  eventFrame:RegisterEvent("BANKFRAME_CLOSED")
  eventFrame:SetScript("OnEvent", function(_, event)
    bankOpen = event == "BANKFRAME_OPENED"
    if bankOpen then
      C_Timer.After(0.1, runConfiguredDeposits)
    end
  end)
end

local module = {
  id = "autoBankDeposit",
  name = "Auto Bank Deposit",
  description = "Moves selected items from your bags into your personal or warband bank when it opens.",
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
