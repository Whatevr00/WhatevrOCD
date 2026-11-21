-- Choose potion macros, reconcile owned copies, and register priority-list settings.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoPotion_data.lua
local _, core = ...

local potion = core.AutoPotion or {}
core.AutoPotion = potion

potion.Catalog = {
  {
    name = "AutoHpot",
    label = "Auto Health Potion",
    sequenceGroups = { "healthstone", "healthPotion" },
    items = {
      { id = 5512, group = "healthstone", name = "Healthstone" },
      { id = 271884, group = "healthPotion", name = "Concentrated Silvermoon Health Potion (Rank 2)" },
      { id = 271883, group = "healthPotion", name = "Concentrated Silvermoon Health Potion (Rank 1)" },
      { id = 241304, group = "healthPotion", name = "Silvermoon Health Potion (Rank 2)" },
      { id = 241305, group = "healthPotion", name = "Silvermoon Health Potion (Rank 1)" },
      { id = 258138, group = "healthPotion", name = "Potent Healing Potion" },
    },
  },
  {
    name = "AutoBpot",
    label = "Auto Battle Potion",
    items = {
      { id = 245898, name = "Fleeting Light's Potential (Rank 2)" },
      { id = 245897, name = "Fleeting Light's Potential (Rank 1)" },
      { id = 241308, name = "Light's Potential (Rank 2)" },
      { id = 241309, name = "Light's Potential (Rank 1)" },
      { id = 245902, name = "Fleeting Potion of Recklessness (Rank 2)" },
      { id = 245903, name = "Fleeting Potion of Recklessness (Rank 1)" },
      { id = 241288, name = "Potion of Recklessness (Rank 2)" },
      { id = 241289, name = "Potion of Recklessness (Rank 1)" },
    },
  },
}

local validated
local validationError

local function maximumMacroLength(definition)
  if not definition.sequenceGroups then
    local longest = 0
    for _, item in ipairs(definition.items) do
      longest = math.max(longest, #("#showtooltip item:%d\n/use item:%d"):format(item.id, item.id))
    end
    return longest
  end
  local tokens = {}
  for _, item in ipairs(definition.items) do tokens[#tokens + 1] = "item:" .. item.id end
  return #("#showtooltip\n/castsequence reset=combat " .. table.concat(tokens, ", "))
end

function potion:ValidateCatalog()
  if validated ~= nil then return validated, validationError end
  local macroNames, itemIDs = {}, {}
  for macroIndex, definition in ipairs(self.Catalog) do
    if type(definition.name) ~= "string" or definition.name == "" then
      validationError = "macro entry " .. macroIndex .. " has no valid name"
      break
    elseif macroNames[definition.name] then
      validationError = "duplicate macro name " .. definition.name
      break
    elseif type(definition.items) ~= "table" or #definition.items == 0 then
      validationError = definition.name .. " has no potion entries"
      break
    end
    macroNames[definition.name] = true

    local groups
    if definition.sequenceGroups then
      groups = {}
      for _, group in ipairs(definition.sequenceGroups) do
        if type(group) ~= "string" or group == "" or groups[group] then
          validationError = definition.name .. " has an invalid or duplicate sequence group"
          break
        end
        groups[group] = true
      end
    end
    if validationError then break end

    for priority, item in ipairs(definition.items) do
      if type(item.id) ~= "number" or item.id < 1 or item.id % 1 ~= 0 then
        validationError = ("%s priority %d has an invalid item ID"):format(definition.name, priority)
        break
      elseif type(item.name) ~= "string" or item.name == "" then
        validationError = ("%s item %d has no display name"):format(definition.name, item.id)
        break
      elseif itemIDs[item.id] then
        validationError = ("item %d is duplicated in the potion catalogue"):format(item.id)
        break
      elseif groups and not groups[item.group] then
        validationError = ("%s item %d references unknown group %s"):format(
          definition.name, item.id, tostring(item.group)
        )
        break
      end
      itemIDs[item.id] = true
    end
    if validationError then break end
    if maximumMacroLength(definition) > (MAX_MACRO_LENGTH or 255) then
      validationError = definition.name .. " can generate a macro longer than Blizzard permits"
      break
    end
  end
  validated = validationError == nil
  self.CatalogItemIDs = itemIDs
  return validated, validationError
end
-- END FEATURE: WhatevrAutoPotion_data.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoPotion_store.lua
local _, core = ...
core:RegisterDatabaseRootKey("account", "potionMacros")
local potion = core.AutoPotion
if not potion then return end

local db

local function newDB()
  return {
    disabledItems = {},
    ownedMacros = {},
    itemOrder = {},
  }
end

function potion:InitializeStore()
  if db then return end
  self:ValidateCatalog()
  WhatevrOCDDB = WhatevrOCDDB or {}
  if type(WhatevrOCDDB.potionMacros) ~= "table" then WhatevrOCDDB.potionMacros = newDB() end
  db = WhatevrOCDDB.potionMacros
  if type(db.disabledItems) ~= "table" then db.disabledItems = {} end
  if type(db.ownedMacros) ~= "table" then db.ownedMacros = {} end
  if type(db.itemOrder) ~= "table" then db.itemOrder = {} end

  local validIDs = self.CatalogItemIDs or {}
  for itemID, disabled in pairs(db.disabledItems) do
    if type(itemID) ~= "number" or not validIDs[itemID] or disabled ~= true then
      db.disabledItems[itemID] = nil
    end
  end
  local validMacros = {}
  for _, definition in ipairs(self.Catalog) do
    validMacros[definition.name] = true
    local saved=db.itemOrder[definition.name]
    if type(saved)=="table" then
      local items,seen,ordered,ids={},{},{},{}
      for _,item in ipairs(definition.items) do items[item.id]=item end
      local function Add(id)
        if items[id] and not seen[id] then
          seen[id]=true;ordered[#ordered+1]=items[id];ids[#ids+1]=id
        end
      end
      for _,id in ipairs(saved) do Add(id) end
      for _,item in ipairs(definition.items) do Add(item.id) end
      definition.items=ordered;db.itemOrder[definition.name]=ids
    else db.itemOrder[definition.name]=nil end
  end
  for name in pairs(db.itemOrder) do if not validMacros[name] then db.itemOrder[name]=nil end end
  for macroName, state in pairs(db.ownedMacros) do
    if not validMacros[macroName] or type(state) ~= "table" or type(state.body) ~= "string" then
      db.ownedMacros[macroName] = nil
    elseif #state.body > (MAX_MACRO_LENGTH or 255) then
      db.ownedMacros[macroName] = nil
    else
      core:PruneDatabaseTable(state, { body=true })
    end
  end
  core:PruneDatabaseTable(db, { disabledItems=true, ownedMacros=true, itemOrder=true })
end

function potion:GetItemPriority(macroName,itemID)
  self:InitializeStore()
  for _,definition in ipairs(self.Catalog) do
    if definition.name==macroName then
      for index,item in ipairs(definition.items) do if item.id==itemID then return index,#definition.items end end
    end
  end
end

function potion:MoveItem(macroName,itemID,direction)
  if direction~=-1 and direction~=1 then return false end
  local index,count=self:GetItemPriority(macroName,itemID)
  if not index or index+direction<1 or index+direction>count then return false end
  for _,definition in ipairs(self.Catalog) do
    if definition.name==macroName then
      local items=definition.items
      items[index],items[index+direction]=items[index+direction],items[index]
      local order={}
      for _,item in ipairs(items) do order[#order+1]=item.id end
      db.itemOrder[macroName]=order
      return true
    end
  end
  return false
end

function potion:IsItemEnabled(itemID)
  self:InitializeStore()
  return db.disabledItems[itemID] ~= true
end

function potion:SetItemEnabled(itemID, enabled)
  self:InitializeStore()
  if not (self.CatalogItemIDs and self.CatalogItemIDs[itemID]) then return false end
  if enabled then db.disabledItems[itemID]=nil else db.disabledItems[itemID]=true end
  return true
end

function potion:GetMacroOwnership(macroName)
  self:InitializeStore()
  return db.ownedMacros[macroName]
end

function potion:SetOwnedMacroBody(macroName, body)
  self:InitializeStore()
  db.ownedMacros[macroName] = { body = body }
end
-- END FEATURE: WhatevrAutoPotion_store.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoPotion_macros.lua
local _, core = ...
local potion = core.AutoPotion
if not potion then return end

local macroIndexes = {}
local statuses = {}
local reportedIssues = {}
local updatePending = false
local catalogCounts = {}
local catalogCountsInitialized = false
local IsSecretValue = issecretvalue or function() return false end
local MacroConsts = Constants and Constants.MacroConsts
local maxAccountMacros = (MacroConsts and MacroConsts.MAX_ACCOUNT_MACROS) or MAX_ACCOUNT_MACROS or 120

local function printIssue(key, message)
  if reportedIssues[key] == message then return end
  reportedIssues[key] = message
  core:Print(message, "Auto Potion")
end

local function clearIssue(key)
  reportedIssues[key] = nil
end

local function getItemCount(itemID)
  if C_Item and type(C_Item.GetItemCount) == "function" then
    local succeeded, count = pcall(C_Item.GetItemCount, itemID, false, false, false)
    if succeeded and not IsSecretValue(count) and type(count) == "number" then return count, true end
    return 0, false
  end
  if type(GetItemCount) == "function" then
    local succeeded, count = pcall(GetItemCount, itemID, false, false)
    if succeeded and not IsSecretValue(count) and type(count) == "number" then return count, true end
  end
  return 0, false
end

local function getMacroInfo(macroIndex)
  if type(GetMacroInfo) ~= "function" then return false end
  local succeeded, name, icon, body = pcall(GetMacroInfo, macroIndex)
  if not succeeded or IsSecretValue(name) or IsSecretValue(icon) or IsSecretValue(body) then return false end
  return true, name, icon, body
end

local function getMacroCounts()
  if type(GetNumMacros) ~= "function" then error("macro counts are unavailable", 0) end
  local succeeded, account, character = pcall(GetNumMacros)
  if not succeeded or IsSecretValue(account) or IsSecretValue(character)
    or type(account) ~= "number" or (character ~= nil and type(character) ~= "number") then
    error("macro counts are unavailable", 0)
  end
  return account, character or 0
end

function potion:HaveCatalogCountsChanged()
  self:ValidateCatalog()
  local changed = not catalogCountsInitialized
  local current = {}
  for itemID in pairs(self.CatalogItemIDs or {}) do
    local count, readable = getItemCount(itemID)
    if not readable then
      count = catalogCounts[itemID] or 0
      printIssue("count:" .. itemID, "Item count for " .. itemID .. " is temporarily unavailable.")
    else
      clearIssue("count:" .. itemID)
    end
    current[itemID] = count
    if catalogCounts[itemID] ~= count then changed = true end
  end
  catalogCounts = current
  catalogCountsInitialized = true
  return changed
end

local function firstEnabled(items, group, requireOwned)
  for _, item in ipairs(items) do
    if (not group or item.group == group)
      and potion:IsItemEnabled(item.id)
      and (not requireOwned or getItemCount(item.id) > 0) then
      return item
    end
  end
end

local function buildMacro(definition)
  if not definition.sequenceGroups then
    local item = firstEnabled(definition.items, nil, true) or firstEnabled(definition.items)
    if not item then return "#showtooltip", {} end
    return ("#showtooltip item:%d\n/use item:%d"):format(item.id, item.id), { item.name }
  end

  local selected = {}
  local seen={}
  for _,candidate in ipairs(definition.items) do
    local group=candidate.group
    if group and not seen[group] and potion:IsItemEnabled(candidate.id) and getItemCount(candidate.id)>0 then
      seen[group]=true
      selected[#selected+1]=candidate
    end
  end
  if #selected == 0 then
    local fallback = firstEnabled(definition.items)
    if not fallback then return "#showtooltip", {} end
    return ("#showtooltip item:%d\n/use item:%d"):format(fallback.id, fallback.id), { fallback.name }
  elseif #selected == 1 then
    local item = selected[1]
    return ("#showtooltip item:%d\n/use item:%d"):format(item.id, item.id), { item.name }
  end

  local tokens, names = {}, {}
  for _, item in ipairs(selected) do
    tokens[#tokens + 1] = "item:" .. item.id
    names[#names + 1] = item.name
  end
  return "#showtooltip\n/castsequence reset=combat " .. table.concat(tokens, ", "), names
end

local function isDefinitionItem(definition, itemID)
  for _, item in ipairs(definition.items) do
    if item.id == itemID then return true end
  end
  return false
end

local function getDefinitionItem(definition, itemID)
  for _, item in ipairs(definition.items) do
    if item.id == itemID then return item end
  end
end

local function normalizeMacroBody(body)
  if type(body) ~= "string" then return nil end
  body = body:gsub("\r\n", "\n"):gsub("\r", "\n")
  body = body:gsub("[ \t]+\n", "\n"):gsub("[ \t]+$", "")
  return body:gsub("^\n+", ""):gsub("\n+$", "")
end

local function isRecognizedGeneratedBody(definition, body)
  body = normalizeMacroBody(body)
  if not body then return false end
  local tooltipID, useID = body:match("^#showtooltip item:(%d+)\n/use item:(%d+)$")
  tooltipID, useID = tonumber(tooltipID), tonumber(useID)
  if tooltipID and tooltipID == useID and isDefinitionItem(definition, tooltipID) then return true end
  if not definition.sequenceGroups then return false end
  local sequence = body:match("^#showtooltip\n/castsequence reset=combat (.+)$")
  if not sequence then return false end
  local count, seen = 0, {}
  for token in sequence:gmatch("[^,]+") do
    local itemID = tonumber(token:match("^%s*item:(%d+)%s*$"))
    count = count + 1
    local item = itemID and getDefinitionItem(definition, itemID)
    if not item or not item.group or seen[item.group] then return false end
    seen[item.group] = true
  end
  return count > 0 and count <= #definition.sequenceGroups
end

local function findMacros(macroName)
  local accountCount, characterCount = getMacroCounts()
  local matches = {}
  local function addMatch(index)
    local readable, name, _, body = getMacroInfo(index)
    if readable and name == macroName then matches[#matches + 1] = { index=index, body=body } end
  end
  -- Retain the first account macro when available, otherwise a character copy.
  -- Reconcile imported character copies against that single retained macro.
  for index = 1, accountCount do addMatch(index) end
  for index = 1, characterCount do addMatch(maxAccountMacros + index) end
  if #matches == 0 then
    local direct = macroIndexes[macroName]
    if type(GetMacroIndexByName) == "function" then
      local succeeded, value = pcall(GetMacroIndexByName, macroName)
      if succeeded and not IsSecretValue(value) and type(value) == "number" then direct = value end
    end
    if direct and direct > 0 then
      local readable = getMacroInfo(direct)
      if not readable then error("macro metadata is unavailable", 0) end
      addMatch(direct)
    end
  end
  macroIndexes[macroName] = matches[1] and matches[1].index
  return matches, accountCount
end

local function isOwnedMacro(definition, body, desiredBody, ownership)
  local normalized = normalizeMacroBody(body)
  return normalized ~= nil and (normalized == normalizeMacroBody(desiredBody)
    or (ownership and normalized == normalizeMacroBody(ownership.body))
    or isRecognizedGeneratedBody(definition, body)
    or (ownership and normalized == "#showtooltip"))
end

local function getActionInfo(slot)
  local actionType, actionID = GetActionInfo(slot)
  if IsSecretValue(actionType) or IsSecretValue(actionID) then error("action bar metadata is unavailable", 0) end
  return actionType, actionID
end

local function removeDuplicates(matches)
  if #matches < 2 then return true end
  local cursorType = GetCursorInfo()
  if IsSecretValue(cursorType) or cursorType ~= nil then return false end
  local keeper = matches[1].index
  local duplicates, slots = {}, {}
  for index = 2, #matches do duplicates[matches[index].index] = true end
  -- Rebind duplicates across every player action page before deleting them,
  -- because DeleteMacro clears buttons that still reference the deleted entry.
  for slot = 1, 180 do
    local actionType, actionID = getActionInfo(slot)
    if actionType == "macro" and duplicates[actionID] then slots[#slots + 1] = slot end
  end
  if #slots > 0 then
    for _, slot in ipairs(slots) do
      local succeeded, message = pcall(function()
        PickupMacro(keeper)
        local cursorType, cursorID = GetCursorInfo()
        if IsSecretValue(cursorType) or IsSecretValue(cursorID) or cursorType ~= "macro" or cursorID ~= keeper then
          error("could not pick up the retained macro", 0)
        end
        PlaceAction(slot)
      end)
      ClearCursor()
      if not succeeded then error(message, 0) end
      local actionType, actionID = getActionInfo(slot)
      if actionType ~= "macro" or actionID ~= keeper then error("could not restore the macro's action bar slot", 0) end
    end
  end
  -- Delete duplicate macros in descending index order so lower pending
  -- indices and the retained entry remain valid.
  for index = #matches, 2, -1 do
    local accountBefore, characterBefore = getMacroCounts()
    DeleteMacro(matches[index].index)
    wipe(macroIndexes)
    local accountAfter, characterAfter = getMacroCounts()
    if accountAfter + characterAfter ~= accountBefore + characterBefore - 1 then
      error("a duplicate macro could not be deleted", 0)
    end
  end
  return true
end

local function setStatus(definition, state, message, selected)
  statuses[definition.name] = {
    state = state,
    message = message,
    selected = selected or {},
  }
end

local function statusSelection(selected)
  return #selected > 0 and table.concat(selected, " → ") or "No enabled items"
end

local function reconcileMacro(definition)
  local desiredBody, selected = buildMacro(definition)
  local matches, accountCount = findMacros(definition.name)
  if #matches == 0 then
    if accountCount >= maxAccountMacros then
      local message = definition.name .. " could not be created because the account macro list is full."
      setStatus(definition, "error", message, selected)
      printIssue(definition.name, message)
      return
    end
    local succeeded, created = pcall(CreateMacro, definition.name, "INV_MISC_QUESTIONMARK", desiredBody, false)
    if not succeeded or not created then
      local message = definition.name .. " could not be created by Blizzard's macro API."
      setStatus(definition, "error", message, selected)
      printIssue(definition.name, message)
      return
    end
    macroIndexes[definition.name] = created
    potion:SetOwnedMacroBody(definition.name, desiredBody)
    clearIssue(definition.name)
    setStatus(definition, "ready", statusSelection(selected), selected)
    return
  end

  local macroIndex, currentBody = matches[1].index, matches[1].body
  local ownership = potion:GetMacroOwnership(definition.name)
  local normalizedCurrentBody = normalizeMacroBody(currentBody)
  local normalizedDesiredBody = normalizeMacroBody(desiredBody)
  -- Shared macro contents may have changed on another character; ownership
  -- checks must allow the previously generated body saved by either character.
  for _, match in ipairs(matches) do
    if not isOwnedMacro(definition, match.body, desiredBody, ownership) then
      local message = definition.name .. " already exists and is not owned by WhatevrOCD; it was left unchanged."
      setStatus(definition, "conflict", message, selected)
      printIssue(definition.name, message)
      return
    end
  end

  if normalizedCurrentBody ~= normalizedDesiredBody then
    local succeeded, result = pcall(EditMacro, macroIndex, definition.name, nil, desiredBody)
    if not succeeded or not result then
      local message = definition.name .. " could not be updated by Blizzard's macro API."
      setStatus(definition, "error", message, selected)
      printIssue(definition.name, message)
      return
    end
  end
  if not removeDuplicates(matches) then
    updatePending = true
    setStatus(definition, "waiting", "Duplicate cleanup deferred until the cursor is empty.", selected)
    return
  end
  potion:SetOwnedMacroBody(definition.name, desiredBody)
  clearIssue(definition.name)
  setStatus(definition, "ready", statusSelection(selected), selected)
end

local function notifyStatusChanged()
  if type(potion.RefreshMacroStatus) == "function" then potion:RefreshMacroStatus() end
end

function potion:ReconcileMacros()
  if not self.enabled then return end
  if InCombatLockdown and InCombatLockdown() then
    updatePending = true
    for _, definition in ipairs(self.Catalog) do
      local current = statuses[definition.name]
      setStatus(definition, "waiting", "Update deferred until combat ends.", current and current.selected)
    end
    notifyStatusChanged()
    return
  end
  updatePending = false
  local valid, errorMessage = self:ValidateCatalog()
  if not valid then
    printIssue("catalog", "catalogue validation failed: " .. tostring(errorMessage) .. ".")
    for _, definition in ipairs(self.Catalog) do
      setStatus(definition, "error", "Catalogue error: " .. tostring(errorMessage))
    end
    notifyStatusChanged()
    return
  end
  clearIssue("catalog")
  for _, definition in ipairs(self.Catalog) do
    local succeeded, message = core:RunProtected(
      "autoPotion.macro." .. definition.name,
      "Auto Potion macro '" .. definition.name .. "'",
      function() reconcileMacro(definition) end
    )
    if not succeeded then
      local statusMessage = definition.name .. " could not be reconciled: " .. tostring(message)
      setStatus(definition, "error", statusMessage)
      printIssue(definition.name, statusMessage)
    end
  end
  notifyStatusChanged()
end

function potion:ScheduleMacroUpdate()
  if not self.enabled then return end
  core:Defer("autoPotion.macroUpdate", 0, function()
    if potion.enabled then potion:ReconcileMacros() end
  end, "autoPotion")
end

function potion:ForceMacroRebuild()
  wipe(macroIndexes)
  self:ScheduleMacroUpdate()
end

function potion:InvalidateMacroIndexes()
  wipe(macroIndexes)
end

function potion:HasPendingMacroUpdate()
  return updatePending
end

function potion:GetMacroStatuses()
  return statuses
end

function potion:StopMacroUpdates()
  core:CancelDeferredOwner("autoPotion")
  updatePending = false
end
-- END FEATURE: WhatevrAutoPotion_macros.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoPotion_options.lua
local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel
local potion = core.AutoPotion
if not potion then return end

local settingsRegistered = false
local statusFrame

local function setItemEnabled(itemID, enabled)
  if not potion:SetItemEnabled(itemID, enabled) then return end
  potion:ScheduleMacroUpdate()
end

local function ItemLabel(item,priority)
  local link,icon
  if C_Item and C_Item.GetItemInfo then
    local _,cachedLink,_,_,_,_,_,_,_,cachedIcon=C_Item.GetItemInfo(item.id)
    link,icon=cachedLink,cachedIcon
  end
  icon=icon or C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(item.id) or 134400
  link=link or ("|cffffffff|Hitem:%d|h[%s]|h|r"):format(item.id,item.name)
  return ("%d. |T%s:32:32:0:0|t %s"):format(priority,tostring(icon),link),link
end

local function statusText(definition, status)
  local prefix = definition.name .. ": "
  if not status then return "|cff888888" .. prefix .. "Waiting for player login.|r" end
  if status.state == "ready" then
    local links={}
    for _,name in ipairs(status.selected or {}) do
      for _,item in ipairs(definition.items) do
        if item.name==name then
          local _,link=ItemLabel(item,0)
          links[#links+1]=link;break
        end
      end
    end
    return "|cff80ff80" .. prefix .. "|r" .. (#links>0 and table.concat(links," → ") or status.message)
  end
  if status.state == "waiting" then return "|cffffcc00" .. prefix .. status.message .. "|r" end
  return "|cffff6060" .. prefix .. status.message .. "|r"
end

local function refreshStatusFrame()
  if not statusFrame or not statusFrame.autoPotionStatusControls then return end
  local statuses = potion:GetMacroStatuses()
  local health, battle
  for _, definition in ipairs(potion.Catalog) do
    if definition.name == "AutoHpot" then health = statusText(definition, statuses[definition.name]) end
    if definition.name == "AutoBpot" then battle = statusText(definition, statuses[definition.name]) end
  end
  statusFrame.autoPotionStatusControls.health:SetText(health or "")
  statusFrame.autoPotionStatusControls.battle:SetText(battle or "")
  if SettingsPanel.Layout and statusFrame:IsShown() and (not statusFrame.IsVisible or statusFrame:IsVisible()) then SettingsPanel:Layout() end
end

local function initializeStatusFrame(frame)
  if not frame.cbrHandles then frame.cbrHandles = Settings.CreateCallbackHandleContainer() end
  local controls = frame.autoPotionStatusControls
  if not controls then
    controls = {}
    frame.autoPotionStatusControls = controls
    frame:EnableMouse(true)
    frame:SetHyperlinksEnabled(true)
    frame:SetScript("OnHyperlinkEnter",function(self,link)
      GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetHyperlink(link);GameTooltip:Show()
    end)
    frame:SetScript("OnHyperlinkLeave",GameTooltip_Hide)
    frame:SetScript("OnHyperlinkClick",function(self,link,text,button)
      if HandleModifiedItemClick and HandleModifiedItemClick(text or link) then return end
      if SetItemRef then SetItemRef(link,text,button,self) end
    end)
    controls.health = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    controls.health:SetPoint("TOPLEFT", 16, -12)
    controls.health:SetPoint("RIGHT", -16, 0)
    controls.health:SetJustifyH("LEFT")
    controls.health:SetWordWrap(true)
    controls.battle = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    controls.battle:SetPoint("TOPLEFT", controls.health, "BOTTOMLEFT", 0, -8)
    controls.battle:SetPoint("RIGHT", -16, 0)
    controls.battle:SetJustifyH("LEFT")
    controls.battle:SetWordWrap(true)
  end
  statusFrame = frame
  controls.health:Show()
  controls.battle:Show()
  refreshStatusFrame()
end

local function addStatusRow(category)
  local initializer = Settings.CreateElementInitializer("WhatevrOCD_AutoPotionStatusRowTemplate", {})
  function initializer:GetExtent()
    local controls=self.frame and self.frame.autoPotionStatusControls
    return controls and controls.health:GetStringHeight()+controls.battle:GetStringHeight()+34 or 76
  end
  function initializer:InitFrame(frame) initializeStatusFrame(frame) end
  SettingsPanel:GetLayout(category):AddInitializer(initializer)
end

function potion:RegisterSettings()
  if settingsRegistered then return true end
  if not core.SettingsHelpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox",
      "CreateElementInitializer", "RegisterAddOnCategory"
    )
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return false
  end
  local rootCategory = core.GetRootCategory and core:GetRootCategory()
  if not rootCategory then return false end
  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Auto Potion")
  if self.InitializeStore then self:InitializeStore() end

  local status=core.SettingsHelpers:AddHeader(category, "Macro Status")
  if status then
    status.layoutFullWidth=true
    status:GetData().action={label="Rebuild Macros",callback=function() potion:ForceMacroRebuild() end}
  end
  addStatusRow(category)

  for catalogIndex = 1, #self.Catalog do
    local definition = self.Catalog[catalogIndex]
    local itemRows={}
    local header=core.SettingsHelpers:AddHeader(category, definition.label)
    if header then header.layoutColumn=definition.name=="AutoHpot" and 1 or 2 end
    for priority, item in ipairs(definition.items) do
      local currentDefinition, currentPriority, currentItem = definition, priority, item
      local row=core.SettingsHelpers:AddCheckbox(
        category, "WHATEVROCD_AUTO_POTION_" .. currentDefinition.name:upper() .. "_" .. currentItem.id,
        ("%d. %s"):format(currentPriority, currentItem.name), true,
        function() return potion:IsItemEnabled(currentItem.id) end,
        function(value) setItemEnabled(currentItem.id, value == true) end
      )
      itemRows[currentItem.id]=row
      if row and row.GetData then
        local data=row:GetData()
        data.itemID=currentItem.id
        data.potionMacro=currentDefinition.name
        data.getLabel=function()
          local priority=potion.GetItemPriority and potion:GetItemPriority(currentDefinition.name,currentItem.id) or currentPriority
          return ItemLabel(currentItem,priority)
        end
        if potion.MoveItem then
          data.canMoveOrder=function(direction)
            local priority,count=potion:GetItemPriority(currentDefinition.name,currentItem.id)
            return priority and priority+direction>=1 and priority+direction<=count
          end
          data.moveOrder=function(direction)
            if not potion:MoveItem(currentDefinition.name,currentItem.id,direction) then return end
            local slots={}
            for index,entry in ipairs(category.rows or {}) do
              if entry.data.potionMacro==currentDefinition.name then slots[#slots+1]=index end
            end
            for index,item in ipairs(currentDefinition.items) do
              if slots[index] then category.rows[slots[index]]=itemRows[item.id] end
            end
            if SettingsPanel.GetDisplayPages then SettingsPanel:GetDisplayPages() end
            if SettingsPanel.Layout then SettingsPanel:Layout();SettingsPanel:RefreshValues() end
            potion:ScheduleMacroUpdate()
          end
        end
      end
    end
  end
  Settings.RegisterAddOnCategory(category)
  settingsRegistered = true
  return true
end

function potion:RefreshMacroStatus()
  refreshStatusFrame()
end
-- END FEATURE: WhatevrAutoPotion_options.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoPotion.lua
local _, core = ...
local potion = core.AutoPotion
if not potion then return end

local eventFrame = CreateFrame("Frame")
local runtimeEnabled = false
local inventoryUpdatePending = false
local inventoryListenerRegistered = false

local function scheduleInventoryUpdate()
  if core.IsInventoryBatchActive and core:IsInventoryBatchActive() then
    inventoryUpdatePending = true
    return
  end
  if potion:HaveCatalogCountsChanged() then potion:ScheduleMacroUpdate() end
end

local function HandleInventoryBatch(active)
  if not active and inventoryUpdatePending then
    inventoryUpdatePending = false
    if runtimeEnabled then scheduleInventoryUpdate() end
  end
end

local function onEventUnsafe(_, event)
  if event == "PLAYER_LOGIN" then
    potion:HaveCatalogCountsChanged()
    potion:ScheduleMacroUpdate()
  elseif event == "BAG_UPDATE_DELAYED" then
    scheduleInventoryUpdate()
  elseif event == "PLAYER_REGEN_ENABLED" then
    if potion:HasPendingMacroUpdate() then potion:ScheduleMacroUpdate() end
  elseif event == "CURSOR_CHANGED" then
    if potion:HasPendingMacroUpdate() then potion:ScheduleMacroUpdate() end
  elseif event == "UPDATE_MACROS" then
    potion:InvalidateMacroIndexes()
    potion:ScheduleMacroUpdate()
  end
end

local function onEvent(frame, event)
  core:RunProtected("autoPotion.event." .. tostring(event), "Auto Potion event '" .. tostring(event) .. "'", function()
    onEventUnsafe(frame, event)
  end)
end

local function enableRuntime()
  if runtimeEnabled then return end
  runtimeEnabled = true
  potion.enabled = true
  eventFrame:RegisterEvent("PLAYER_LOGIN")
  eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
  eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  eventFrame:RegisterEvent("CURSOR_CHANGED")
  eventFrame:RegisterEvent("UPDATE_MACROS")
  eventFrame:SetScript("OnEvent", onEvent)
end

local function disableRuntime()
  if not runtimeEnabled then return end
  runtimeEnabled = false
  inventoryUpdatePending = false
  potion.enabled = false
  potion:StopMacroUpdates()
  eventFrame:UnregisterAllEvents()
  eventFrame:SetScript("OnEvent", nil)
end

local module = {
  id = "autopotion",
  name = "Auto Potion",
  description = "Creates and maintains priority-based potion macros.",
  defaultEnabled = true,
}

function module:OnEnable()
  potion:InitializeStore()
  core:TryOptionalRegistration("settings.autoPotion", function() return potion:RegisterSettings() end, 20)
  if not inventoryListenerRegistered then
    inventoryListenerRegistered = core:RegisterInventoryBatchListener("autoPotion", HandleInventoryBatch) == true
  end
  enableRuntime()
  if IsLoggedIn and IsLoggedIn() then
    potion:HaveCatalogCountsChanged()
    potion:ScheduleMacroUpdate()
  end
end

function module:OnDisable()
  disableRuntime()
  if inventoryListenerRegistered then
    inventoryListenerRegistered = not core:UnregisterInventoryBatchListener("autoPotion", HandleInventoryBatch)
  end
end

core:RegisterModule(module.id, module)
-- END FEATURE: WhatevrAutoPotion.lua
  end
  InitializeFeature(...)
end
