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

local function getAccountMacroCount()
  if type(GetNumMacros) ~= "function" then return 0, false end
  local succeeded, count = pcall(GetNumMacros)
  if not succeeded or IsSecretValue(count) or type(count) ~= "number" then return 0, false end
  return count, true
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
    local count = getItemCount(item.id)
    if (not group or item.group == group)
      and potion:IsItemEnabled(item.id)
      and (not requireOwned or count > 0) then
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
  for _, group in ipairs(definition.sequenceGroups) do
    local item = firstEnabled(definition.items, group, true)
    if item then selected[#selected + 1] = item end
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
  local count = 0
  for token in sequence:gmatch("[^,]+") do
    local itemID = tonumber(token:match("^%s*item:(%d+)%s*$"))
    count = count + 1
    local item = itemID and getDefinitionItem(definition, itemID)
    if not item or item.group ~= definition.sequenceGroups[count] then return false end
  end
  return count > 0 and count <= #definition.sequenceGroups
end

local function findAccountMacro(macroName)
  local cached = macroIndexes[macroName]
  if cached then
    local readable, currentName = getMacroInfo(cached)
    if readable and currentName == macroName and cached <= (MAX_ACCOUNT_MACROS or 120) then return cached end
    macroIndexes[macroName] = nil
  end
  local direct = 0
  if type(GetMacroIndexByName) == "function" then
    local succeeded, value = pcall(GetMacroIndexByName, macroName)
    if succeeded and not IsSecretValue(value) and type(value) == "number" then direct = value end
  end
  if direct and direct > 0 and direct <= (MAX_ACCOUNT_MACROS or 120) then
    macroIndexes[macroName] = direct
    return direct
  end
  local accountCount = getAccountMacroCount()
  for macroIndex = 1, accountCount do
    local readable, currentName = getMacroInfo(macroIndex)
    if readable and currentName == macroName then
      macroIndexes[macroName] = macroIndex
      return macroIndex
    end
  end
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
  local macroIndex = findAccountMacro(definition.name)
  if not macroIndex then
    local accountCount, countReadable = getAccountMacroCount()
    if not countReadable then error("account macro count is unavailable", 0) end
    if accountCount >= (MAX_ACCOUNT_MACROS or 120) then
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

  local readable, _, _, currentBody = getMacroInfo(macroIndex)
  if not readable then error("macro metadata is unavailable", 0) end
  local ownership = potion:GetMacroOwnership(definition.name)
  local normalizedCurrentBody = normalizeMacroBody(currentBody)
  local normalizedDesiredBody = normalizeMacroBody(desiredBody)
  local normalizedOwnedBody = ownership and normalizeMacroBody(ownership.body)
  -- Account macros are shared across characters, whose saved ownership bodies
  -- can differ after another character updates the selected potion.
  local owned = normalizedCurrentBody == normalizedDesiredBody
    or (ownership and normalizedCurrentBody == normalizedOwnedBody)
    or isRecognizedGeneratedBody(definition, currentBody)
    or (ownership and normalizedCurrentBody == "#showtooltip")
  if not owned then
    local message = definition.name .. " already exists and is not owned by WhatevrOCD; it was left unchanged."
    setStatus(definition, "conflict", message, selected)
    printIssue(definition.name, message)
    return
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
