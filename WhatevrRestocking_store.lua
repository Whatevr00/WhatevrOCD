local _, core = ...
core:RegisterDatabaseRootKey("character", "restocking")

local restocking = core.Restocking or {}
core.Restocking = restocking

local characterDB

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
  local itemID = core:ParseItemID(value)
  return itemID and self:GetRules()[itemID] ~= nil or false
end

function restocking:AddRule(value, target, bank)
  local itemID = core:ParseItemID(value)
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
  local itemID = core:ParseItemID(value)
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
  local itemID = core:ParseItemID(value)
  target = math.floor(tonumber(target) or 0)
  local rule = itemID and self:GetRules()[itemID]
  if not rule or target < 1 then return false end
  if rule.target==target then return true end
  rule.target = target
  if core.ItemOwnership.NotifyReconciled then core.ItemOwnership:NotifyReconciled({[itemID]="restocking"}) end
  return true
end

function restocking:SetBank(value, bank)
  local itemID = core:ParseItemID(value)
  local rule = itemID and self:GetRules()[itemID]
  if not rule or (bank ~= "personal" and bank ~= "warband") then return false end
  if rule.bank==bank then return true end
  rule.bank = bank
  if core.ItemOwnership.NotifyReconciled then core.ItemOwnership:NotifyReconciled({[itemID]="restocking"}) end
  return true
end
