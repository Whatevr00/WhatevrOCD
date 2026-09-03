local function Check(condition, message)
  if not condition then error(message, 2) end
end

unpack = unpack or table.unpack
wipe = wipe or function(value) for key in pairs(value) do value[key] = nil end end
local timers = {}
C_Timer = { After=function(_, callback) timers[#timers + 1] = callback end }

local registeredModule
local slash = {}
local calls = {}
local function Component(name)
  return {
    InitializeStore=function() calls[#calls + 1] = name .. ":store" end,
    EnableIntegration=function() calls[#calls + 1] = name .. ":enable" end,
    DisableIntegration=function() calls[#calls + 1] = name .. ":disable" end,
    RegisterSettings=function() calls[#calls + 1] = name .. ":settings" end,
  }
end
local ownership = {
  RegisterListener=function() return true end,
  UnregisterListener=function() return true end,
  MarkDirty=function() calls[#calls + 1] = "ownership:dirty" end,
  Reconcile=function() calls[#calls + 1] = "ownership:reconcile"; return 0 end,
}
local core = {
  AutoBankDeposit=Component("bank"),
  Restocking=Component("restocking"),
  AutoJunkLoot=Component("junk"),
  ItemOwnership=ownership,
  RegisterModule=function(_, id, module) registeredModule = module; registeredModule.id = id end,
  RegisterSlashSubcommand=function(_, command, handler) slash[command] = handler; return true end,
  UnregisterSlashSubcommand=function(_, command, handler) if slash[command] == handler then slash[command] = nil; return true end return false end,
}

assert(loadfile("WhatevrInventoryManager.lua"))("WhatevrOCD", core)
Check(registeredModule and registeredModule.id == "inventoryAutomation", "one Inventory Automation module must own the lifecycle")
registeredModule:OnEnable()
Check(core.InventoryManager ~= nil, "Inventory Manager controller must be registered")
Check(core.InventoryManager:IsEnabled(), "Inventory Manager must be the shared enabled-state authority")
Check(slash.inventory and slash.junk and slash.warbank and slash.restock, "inventory entry points must be registered together")
Check(calls[#calls] == "ownership:reconcile", "startup must finish by reconciling ownership")
Check(table.concat(calls, ",", 1, 6) == "bank:store,restocking:store,junk:store,bank:enable,restocking:enable,junk:enable", "components must initialize and enable in descriptor order")

local opened
local originalToggle = core.InventoryManager.Toggle
core.InventoryManager.Toggle = function(_, tab) opened = tab end
slash.junk(); Check(opened == "junk", "junk command must open Junk")
slash.warbank(); Check(opened == "deposits", "warbank command must open Deposits")
slash.restock(); Check(opened == "restocking", "restock command must open Restocking")
core.InventoryManager.Toggle = originalToggle

UIParent = {}
UISpecialFrames = {}
local function Frame(name)
  local value = { shown=false, name=name }
  function value:Hide() self.shown = false end
  function value:Show() local changed = not self.shown; self.shown = true; if changed and self.scripts and self.scripts.OnShow then self.scripts.OnShow(self) end end
  function value:IsShown() return self.shown end
  function value:SetShown(shown) self.shown = shown == true end
  function value:SetScript(event, callback) self.scripts = self.scripts or {}; self.scripts[event] = callback end
  function value:GetName() return self.name end
  for _, method in ipairs({ "SetSize", "SetPoint", "SetToplevel", "SetClampedToScreen", "SetMovable", "EnableMouse", "RegisterForDrag", "SetTitle", "Raise", "ClearAllPoints", "SetText" }) do
    value[method] = function() end
  end
  return value
end
CreateFrame = function(_, name, _, template)
  local value = Frame(name)
  if template == "ButtonFrameTemplate" then value.CloseButton = Frame(); value.Inset = Frame() end
  return value
end
PanelTemplates_TabResize = function() end
PanelTemplates_SelectTab = function(tab) tab.selected = true end
PanelTemplates_DeselectTab = function(tab) tab.selected = false end

local created, refreshed = {}, {}
local function PageFactory(id)
  return function()
    created[#created + 1] = id
    local page = Frame()
    function page:Refresh() refreshed[id] = (refreshed[id] or 0) + 1 end
    return page
  end
end
core.InventoryManager:RegisterPage("restocking", 30, PageFactory("restocking"))
core.InventoryManager:RegisterPage("junk", 10, PageFactory("junk"))
core.InventoryManager:RegisterPage("deposits", 20, PageFactory("deposits"))
core.InventoryManager:Show("junk")
Check(table.concat(created, ",") == "junk", "opening the manager must construct only the selected page")
core.InventoryManager:SelectTab("deposits")
Check(table.concat(created, ",") == "junk,deposits", "pages must be ordered and constructed only when selected")
local beforeRefresh = refreshed.deposits
core.InventoryManager:RefreshSelected(); core.InventoryManager:RefreshSelected(); core.InventoryManager:RefreshSelected()
Check(#timers == 1, "multiple refresh requests in one frame must be coalesced")
table.remove(timers, 1)()
Check(refreshed.deposits == beforeRefresh + 1, "the coalesced refresh must update the visible page once")

registeredModule:OnDisable()
Check(not next(slash), "disabling Inventory Automation must unregister every entry point")
Check(not core.InventoryManager:IsEnabled(), "disabling Inventory Automation must update the shared state")
Check(table.concat(calls, ",", #calls - 2) == "junk:disable,restocking:disable,bank:disable", "components must disable in reverse descriptor order")

Enum = { ItemQuality={ Uncommon=2 } }
WhatevrOCDDB = { junkSeller={ neverSell={ [999]=true }, warbandJunk={} } }
WhatevrOCDCharDB = { junkSeller={ characterJunk={} } }
local storeCore = {
  RegisterDatabaseRootKey=function() end,
  PruneDatabaseTable=function(_, database, allowed) for key in pairs(database) do if not allowed[key] then database[key] = nil end end end,
  ItemOwnership={ ParseItemID=function(_, value)
    if type(value) == "number" then value = math.floor(value); return value > 0 and value or nil end
    local itemID = type(value) == "string" and tonumber(value:match("item:(%d+)") or value:match("^%s*(%d+)%s*$"))
    return itemID and itemID > 0 and math.floor(itemID) or nil
  end },
}
assert(loadfile("WhatevrAutoJunkLoot_store.lua"))("WhatevrOCD", storeCore)
storeCore.AutoJunkLoot:InitializeStore()
Check(WhatevrOCDDB.junkSeller.neverSell == nil, "obsolete Never Sell data must be pruned")

print("WhatevrInventoryAutomation tests passed")
