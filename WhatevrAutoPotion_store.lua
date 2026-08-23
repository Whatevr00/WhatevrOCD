local _, core = ...
local potion = core.AutoPotion
if not potion then return end

local db

local function newDB()
  return {
    disabledItems = {},
    ownedMacros = {},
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

  local validIDs = self.CatalogItemIDs or {}
  for itemID, disabled in pairs(db.disabledItems) do
    if type(itemID) ~= "number" or not validIDs[itemID] or disabled ~= true then
      db.disabledItems[itemID] = nil
    end
  end
  local validMacros = {}
  for _, definition in ipairs(self.Catalog) do validMacros[definition.name] = true end
  for macroName, state in pairs(db.ownedMacros) do
    if not validMacros[macroName] or type(state) ~= "table" or type(state.body) ~= "string" then
      db.ownedMacros[macroName] = nil
    elseif #state.body > (MAX_MACRO_LENGTH or 255) then
      db.ownedMacros[macroName] = nil
    else
      core:PruneDatabaseTable(state, { body=true })
    end
  end
  core:PruneDatabaseTable(db, { disabledItems=true, ownedMacros=true })
end

function potion:IsItemEnabled(itemID)
  self:InitializeStore()
  return db.disabledItems[itemID] ~= true
end

function potion:SetItemEnabled(itemID, enabled)
  self:InitializeStore()
  if not (self.CatalogItemIDs and self.CatalogItemIDs[itemID]) then return false end
  db.disabledItems[itemID] = enabled and nil or true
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

function potion:ClearMacroOwnership(macroName)
  self:InitializeStore()
  db.ownedMacros[macroName] = nil
end
