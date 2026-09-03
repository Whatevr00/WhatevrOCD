local _, core = ...
core:RegisterDatabaseRootKey("character", "restocking")

local restocking = core.Restocking or {}
core.Restocking = restocking

local characterDB

local function withOwnershipTransaction(callback)
  return core.ItemOwnership:WithTransaction(callback)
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
  if bankDeposit and bankDeposit.SetRestockingManaged then
    for itemID in pairs(characterDB.rules) do bankDeposit:SetRestockingManaged(itemID, true) end
  end
end

function restocking:GetRules()
  self:InitializeStore()
  return characterDB.rules
end

function restocking:HasRule(value)
  local itemID = core.ItemOwnership:ParseItemID(value)
  return itemID and self:GetRules()[itemID] ~= nil or false
end

function restocking:AddRule(value, target, bank)
  local itemID = core.ItemOwnership:ParseItemID(value)
  target = math.floor(tonumber(target) or 1)
  bank = bank == "personal" and "personal" or "warband"
  if not itemID or target < 1 then return nil end

  local rules = self:GetRules()
  local previous = rules[itemID]
  core.ItemOwnership:Claim(itemID, core.ItemOwnership.Owner.RESTOCKING, function()
    rules[itemID] = { target = target, bank = bank }
    local bankDeposit = core.AutoBankDeposit
    if bankDeposit and bankDeposit.SetRestockingManaged then bankDeposit:SetRestockingManaged(itemID, true) end
  end)
  return itemID, previous ~= nil
end

function restocking:RemoveRule(value)
  local itemID = core.ItemOwnership:ParseItemID(value)
  if not itemID then return false end
  local rules = self:GetRules()
  local removed = rules[itemID] ~= nil
  rules[itemID] = nil
  local bankDeposit = core.AutoBankDeposit
  if removed and bankDeposit and bankDeposit.SetRestockingManaged then
    bankDeposit:SetRestockingManaged(itemID, false)
  end
  if removed then core.ItemOwnership:Release(itemID, core.ItemOwnership.Owner.RESTOCKING) end
  return removed
end

function restocking:SetTarget(value, target)
  local itemID = core.ItemOwnership:ParseItemID(value)
  target = math.floor(tonumber(target) or 0)
  local rule = itemID and self:GetRules()[itemID]
  if not rule or target < 1 then return false end
  rule.target = target
  return true
end

function restocking:SetBank(value, bank)
  local itemID = core.ItemOwnership:ParseItemID(value)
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
    local itemID, target = core.ItemOwnership:ParseItemID(itemText), tonumber(targetText)
    bank = bank and bank:lower()
    if itemID and target and target >= 1 and (bank == "personal" or bank == "warband") then
      parsed[itemID] = { target = math.floor(target), bank = bank }
    elseif line:match("%S") then
      invalid = invalid + 1
    end
  end

  local result = { added = 0, updated = 0, duplicate = 0, invalid = invalid, changed = {} }
  local rules = self:GetRules()
  withOwnershipTransaction(function()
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
  end)
  return result
end
