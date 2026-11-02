local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

InCombatLockdown = function() return false end
MAX_ACCOUNT_MACROS = 120
local created = {}
C_Item = {
  GetItemCount=function(itemID)
    if itemID == 101 then error("protected count") end
    return 1
  end,
}
GetMacroIndexByName = function(name) return name == "Broken" and 1 or 0 end
GetMacroInfo = function(index)
  if index == 1 then error("protected macro metadata") end
end
GetNumMacros = function() return 0 end
CreateMacro = function(name)
  created[#created + 1] = name
  return #created + 1
end

local messages = {}
local potion = {
  enabled=true,
  Catalog={
    { name="Broken", items={ { id=101, name="Broken Potion" } } },
    { name="Working", items={ { id=202, name="Working Potion" } } },
  },
  CatalogItemIDs={ [101]=true, [202]=true },
  ValidateCatalog=function() return true end,
  IsItemEnabled=function() return true end,
  GetMacroOwnership=function() return nil end,
  SetOwnedMacroBody=function() end,
  RefreshMacroStatus=function() end,
}
local core = { AutoPotion=potion }
function core:Print(message) messages[#messages + 1] = message end
function core:RunProtected(_, _, callback) return pcall(callback) end
function core:Defer(_, _, callback) callback(); return true end
function core:CancelDeferredOwner() return 0 end

assert(loadfile("WhatevrAutoPotion_macros.lua"))("WhatevrOCD", core)
Check(pcall(function() potion:HaveCatalogCountsChanged() end), "protected item counts must not abort inventory checks")
potion:ReconcileMacros()
local statuses = potion:GetMacroStatuses()
Check(statuses.Broken and statuses.Broken.state == "error", "a protected macro read must mark only that macro failed")
Check(statuses.Working and statuses.Working.state == "ready" and created[1] == "Working",
  "a failed macro must not prevent later potion macros from reconciling")

-- A second character can update the shared macro while this character's
-- saved ownership record still contains the previous selection.
local currentBody = "#showtooltip item:203\n/use item:203"
local ownedBody = "#showtooltip item:204\n/use item:204"
local edits = 0
potion.Catalog = { { name="Working", items={
  { id=202, name="Preferred Potion" },
  { id=203, name="Other Character's Potion" },
  { id=204, name="Previously Selected Potion" },
} } }
GetMacroIndexByName = function() return 2 end
GetMacroInfo = function() return "Working", 1, currentBody end
potion.GetMacroOwnership = function() return { body=ownedBody } end
potion.SetOwnedMacroBody = function(_, _, body) ownedBody = body end
EditMacro = function(_, _, _, body)
  edits = edits + 1
  currentBody = body
  return 2
end
potion:ReconcileMacros()
Check(statuses.Working.state == "ready" and edits == 1,
  "generated macros must be recognized despite another character's stale ownership record")
currentBody = "#showtooltip"
potion:ReconcileMacros()
Check(statuses.Working.state == "ready" and edits == 2,
  "an owned macro with all items disabled on another character must recover")
currentBody = "#showtooltip item:203\n/use item:203\n/say custom"
potion:ReconcileMacros()
Check(statuses.Working.state == "conflict" and edits == 2,
  "custom additions must remain untouched even with an ownership record")
currentBody = "#showtooltip item:999\n/use item:999"
potion:ReconcileMacros()
Check(statuses.Working.state == "conflict" and edits == 2,
  "items outside the catalogue must not be adopted")

local countReads, selectedBody = {}, nil
potion.Catalog = {{ name="Efficient", sequenceGroups={"first", "second"}, items={
  {id=301, name="Disabled", group="first"},
  {id=302, name="First", group="first"},
  {id=303, name="Second", group="second"},
}}}
potion.IsItemEnabled = function(_, id) return id ~= 301 end
C_Item.GetItemCount = function(id) countReads[id] = (countReads[id] or 0) + 1; return 1 end
GetMacroIndexByName = function() return 0 end
CreateMacro = function(_, _, body) selectedBody = body; return 10 end
potion:ReconcileMacros()
Check(selectedBody == "#showtooltip\n/castsequence reset=combat item:302, item:303",
  "filtering count lookups must preserve sequence selection and priority")
Check(not countReads[301] and countReads[302] == 1 and countReads[303] == 1,
  "macro selection must only read counts for enabled items in the requested group")
countReads = {}
C_Item.GetItemCount = function(id) countReads[id] = (countReads[id] or 0) + 1; return 0 end
potion:ReconcileMacros()
Check(countReads[302] == 1 and countReads[303] == 1,
  "unowned fallback selection must reuse eligibility without additional count lookups")
print("WhatevrAutoPotionSafety tests passed")
