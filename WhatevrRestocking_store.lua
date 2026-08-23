local _, core = ...

local restocking = core.Restocking or {}
core.Restocking = restocking

local characterDB

local function removeJunkAssignments(itemID)
  local junk = core.AutoJunkLoot
  if junk and junk.RemoveItemFromAllLists then junk:RemoveItemFromAllLists(itemID) end
end

local function beginJunkOwnershipUpdate()
  local junk = core.AutoJunkLoot
  if junk and junk.BeginOwnershipUpdate then junk:BeginOwnershipUpdate() end
end

local function endJunkOwnershipUpdate()
  local junk = core.AutoJunkLoot
  if junk and junk.EndOwnershipUpdate then junk:EndOwnershipUpdate() end
end

local function validateRule(itemID, rule)
  if type(itemID) ~= "number" or itemID < 1 or itemID % 1 ~= 0 or type(rule) ~= "table" then return nil end
  local target = math.floor(tonumber(rule.target) or 0)
  local bank = rule.bank == "personal" and "personal" or rule.bank == "warband" and "warband" or nil
  if target < 1 or not bank then return nil end
  return { target = target, bank = bank }
end

function restocking:InitializeStore()
  if characterDB then return end
  WhatevrOCDCharDB = WhatevrOCDCharDB or {}
  if type(WhatevrOCDCharDB.restocking) ~= "table" then
    WhatevrOCDCharDB.restocking = { rules = {} }
  end
  characterDB = WhatevrOCDCharDB.restocking
  characterDB.enabled = nil
  if type(characterDB.rules) ~= "table" then characterDB.rules = {} end

  local validated = {}
  for itemID, rule in pairs(characterDB.rules) do
    local clean = validateRule(itemID, rule)
    if clean then validated[itemID] = clean end
  end
  characterDB.rules = validated
  core:PruneDatabaseTable(characterDB, { rules=true })

  local bankDeposit = core.AutoBankDeposit
  beginJunkOwnershipUpdate()
  if bankDeposit and bankDeposit.RemoveItem then
    for itemID in pairs(characterDB.rules) do
      if bankDeposit.SetRestockingManaged then bankDeposit:SetRestockingManaged(itemID, true) end
      bankDeposit:RemoveItem(itemID, "personal")
      bankDeposit:RemoveItem(itemID, "warband")
      removeJunkAssignments(itemID)
    end
  else
    for itemID in pairs(characterDB.rules) do removeJunkAssignments(itemID) end
  end
  endJunkOwnershipUpdate()
end

function restocking:IsEnabled()
  return true
end

function restocking:GetItemID(value)
  local bankDeposit = core.AutoBankDeposit
  if bankDeposit and bankDeposit.GetItemID then return bankDeposit:GetItemID(value) end
  if type(value) == "number" then
    value = math.floor(value)
    return value > 0 and value or nil
  end
  if type(value) ~= "string" then return nil end
  local itemID = tonumber(value:match("|Hitem:(%d+):") or value:match("item:(%d+)") or value:match("^%s*(%d+)%s*$"))
  return itemID and itemID > 0 and math.floor(itemID) or nil
end

function restocking:GetRules()
  self:InitializeStore()
  return characterDB.rules
end

function restocking:HasRule(value)
  local itemID = self:GetItemID(value)
  return itemID and self:GetRules()[itemID] ~= nil or false
end

function restocking:AddRule(value, target, bank)
  local itemID = self:GetItemID(value)
  target = math.floor(tonumber(target) or 1)
  bank = bank == "personal" and "personal" or "warband"
  if not itemID or target < 1 then return nil end

  local rules = self:GetRules()
  local previous = rules[itemID]
  rules[itemID] = { target = target, bank = bank }
  local bankDeposit = core.AutoBankDeposit
  if bankDeposit then
    if bankDeposit.SetRestockingManaged then bankDeposit:SetRestockingManaged(itemID, true) end
    bankDeposit:RemoveItem(itemID, "personal")
    bankDeposit:RemoveItem(itemID, "warband")
  end
  removeJunkAssignments(itemID)
  return itemID, previous ~= nil
end

function restocking:RemoveRule(value)
  local itemID = self:GetItemID(value)
  if not itemID then return false end
  local rules = self:GetRules()
  local removed = rules[itemID] ~= nil
  rules[itemID] = nil
  local bankDeposit = core.AutoBankDeposit
  if removed and bankDeposit and bankDeposit.SetRestockingManaged then
    bankDeposit:SetRestockingManaged(itemID, false)
  end
  return removed
end

function restocking:SetTarget(value, target)
  local itemID = self:GetItemID(value)
  target = math.floor(tonumber(target) or 0)
  local rule = itemID and self:GetRules()[itemID]
  if not rule or target < 1 then return false end
  rule.target = target
  return true
end

function restocking:SetBank(value, bank)
  local itemID = self:GetItemID(value)
  local rule = itemID and self:GetRules()[itemID]
  if not rule or (bank ~= "personal" and bank ~= "warband") then return false end
  rule.bank = bank
  return true
end

function restocking:ExportRules()
  local itemIDs = {}
  for itemID in pairs(self:GetRules()) do itemIDs[#itemIDs + 1] = itemID end
  table.sort(itemIDs)
  local lines = {}
  for _, itemID in ipairs(itemIDs) do
    local rule = self:GetRules()[itemID]
    lines[#lines + 1] = ("%d,%d,%s"):format(itemID, rule.target, rule.bank)
  end
  return table.concat(lines, "\n")
end

function restocking:ImportRules(text)
  local parsed, invalid = {}, 0
  for line in tostring(text or ""):gmatch("[^\r\n]+") do
    local itemText, targetText, bank = line:match("^%s*([^,]+)%s*,%s*(%d+)%s*,%s*(%a+)%s*$")
    local itemID, target = self:GetItemID(itemText), tonumber(targetText)
    bank = bank and bank:lower()
    if itemID and target and target >= 1 and (bank == "personal" or bank == "warband") then
      parsed[itemID] = { target = math.floor(target), bank = bank }
    elseif line:match("%S") then
      invalid = invalid + 1
    end
  end

  local result = { added = 0, updated = 0, duplicate = 0, invalid = invalid, changed = {} }
  local rules = self:GetRules()
  beginJunkOwnershipUpdate()
  for itemID, imported in pairs(parsed) do
    local current = rules[itemID]
    if not current then
      result.added = result.added + 1
    elseif current.target == imported.target and current.bank == imported.bank then
      result.duplicate = result.duplicate + 1
    else
      result.updated = result.updated + 1
    end
    self:AddRule(itemID, imported.target, imported.bank)
    result.changed[#result.changed + 1] = itemID
  end
  endJunkOwnershipUpdate()
  return result
end
