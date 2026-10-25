local _, core = ...

local potion = core.AutoPotion or {}
core.AutoPotion = potion

potion.Catalog = {
  {
    name = "AutoHpot",
    label = "Auto Health Potion",
    sequenceGroups = { "healthstone", "healthPotion" },
    items = {
      { id = 224464, group = "healthstone", name = "Demonic Healthstone" },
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
