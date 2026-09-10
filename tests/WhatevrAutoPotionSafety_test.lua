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

print("WhatevrAutoPotionSafety tests passed")
