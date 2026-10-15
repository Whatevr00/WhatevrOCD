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
local failEnable = {}
local failSlash
local managerEventFrame = { events={}, scripts={} }
function managerEventFrame:RegisterEvent(event) self.events[event] = true end
function managerEventFrame:UnregisterAllEvents() wipe(self.events) end
function managerEventFrame:SetScript(event, callback) self.scripts[event] = callback end
CreateFrame = function() return managerEventFrame end
local function Component(name)
  return {
    InitializeStore=function() calls[#calls + 1] = name .. ":store" end,
    EnableIntegration=function() calls[#calls + 1] = name .. ":enable"; if failEnable[name] then error("expected failure") end end,
    DisableIntegration=function() calls[#calls + 1] = name .. ":disable" end,
    RegisterSettings=function() calls[#calls + 1] = name .. ":settings" end,
  }
end
local ownershipListener
local ownership = {
  RegisterListener=function(_, _, callback) ownershipListener = callback; return true end,
  UnregisterListener=function() return true end,
  MarkDirty=function() calls[#calls + 1] = "ownership:dirty" end,
  Reconcile=function() calls[#calls + 1] = "ownership:reconcile"; return 0 end,
}
local core = {
  AutoBankDeposit=Component("bank"),
  Restocking=Component("restocking"),
  AutoJunkLoot=Component("junk"),
  ItemOwnership=ownership,
  SettingsHelpers={ CanRegister=function() return false end },
  RegisterModule=function(_, id, module) registeredModule = module; registeredModule.id = id end,
  RegisterSlashSubcommand=function(_, command, handler)
    if command == failSlash then return false end
    slash[command] = handler
    return true
  end,
  UnregisterSlashSubcommand=function(_, command, handler) if slash[command] == handler then slash[command] = nil; return true end return false end,
  TryOptionalRegistration=function(_, _, callback) return callback() end,
}
function core:RunProtected(_, _, callback) return pcall(callback) end
function core.SafeCall(callback, ...) if type(callback)~="function" then return false end return pcall(callback, ...) end
function core:ParseItemID(value)
  if type(value) == "number" then value = math.floor(value); return value > 0 and value or nil end
  local itemID = type(value) == "string" and tonumber(value:match("item:(%d+)") or value:match("^%s*(%d+)%s*$"))
  return itemID and itemID > 0 and math.floor(itemID) or nil
end
local deferred = {}
function core:Defer(key, _, callback)
  if deferred[key] then deferred[key].callback = callback; return true end
  local pending = { callback=callback }
  deferred[key] = pending
  C_Timer.After(0, function()
    if deferred[key] ~= pending then return end
    deferred[key] = nil
    pending.callback()
  end)
  return true
end
function core:CancelDeferred(key) local present = deferred[key] ~= nil; deferred[key] = nil; return present end
function core:CancelDeferredOwner() local count = 0; for key in pairs(deferred) do deferred[key] = nil; count = count + 1 end; return count end

assert(loadfile("WhatevrInventoryManager.lua"))("WhatevrOCD", core)
Check(registeredModule and registeredModule.id == "inventoryAutomation", "one Inventory Automation module must own the lifecycle")
registeredModule:OnEnable()
Check(core.InventoryManager ~= nil, "Inventory Manager controller must be registered")
Check(core.InventoryManager:IsEnabled(), "Inventory Manager must be the shared enabled-state authority")
Check(managerEventFrame.events.ITEM_DATA_LOAD_RESULT, "Inventory Manager must centrally own item-data load events")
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
local createdFrames = {}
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
  function value:SetText(text) self.text = text end
  function value:GetText() return self.text or "" end
  function value:CreateFontString() return Frame() end
  for _, method in ipairs({ "SetJustifyH", "SetAutoFocus", "SetMultiLine", "SetFontObject", "SetFocus", "HighlightText", "HideCharCount" }) do
    value[method] = function() end
  end
  return value
end
CreateFrame = function(_, name, _, template)
  local value = Frame(name)
  if template == "ButtonFrameTemplate" then value.CloseButton = Frame(); value.Inset = Frame() end
  if template == "InputScrollFrameTemplate" then value.EditBox = Frame(); value.CharCount = Frame() end
  if name then createdFrames[name] = value end
  return value
end
PanelTemplates_TabResize = function() end
PanelTemplates_SelectTab = function(tab) tab.selected = true end
PanelTemplates_DeselectTab = function(tab) tab.selected = false end

local created, refreshed, pageRefs, refreshErrors = {}, {}, {}, {}
local function PageFactory(id)
  return function()
    created[#created + 1] = id
    local page = Frame()
    function page:Refresh()
      refreshed[id] = (refreshed[id] or 0) + 1
      if refreshErrors[id] then error("simulated refresh failure") end
    end
    pageRefs[id] = page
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
local flakyAttempts = 0
core.InventoryManager:RegisterPage("flaky", 40, function()
  flakyAttempts = flakyAttempts + 1
  if flakyAttempts == 1 then error("simulated page failure") end
  return PageFactory("flaky")()
end)
Check(core.InventoryManager:SelectTab("flaky") == false and pageRefs.deposits.shown, "a failed page must leave the previous working page selected")
Check(core.InventoryManager:SelectTab("flaky") == false and flakyAttempts == 1 and pageRefs.flaky == nil,
  "a partially failed lazy page must remain quarantined until reload")
core.InventoryManager:SelectTab("deposits")
local beforeRefresh = refreshed.deposits
core.InventoryManager:RefreshSelected(); core.InventoryManager:RefreshSelected(); core.InventoryManager:RefreshSelected()
Check(#timers == 1, "multiple refresh requests in one frame must be coalesced")
table.remove(timers, 1)()
Check(refreshed.deposits == beforeRefresh + 1, "the coalesced refresh must update the visible page once")
refreshErrors.deposits = true
local attemptsBeforeFailure = refreshed.deposits
Check(core.InventoryManager:RefreshSelectedNow() == false and refreshed.deposits == attemptsBeforeFailure + 1,
  "a page refresh failure must be contained")
Check(core.InventoryManager:RefreshSelectedNow() == false and refreshed.deposits == attemptsBeforeFailure + 1,
  "automatic refreshes must remain quarantined after failure")
Check(core.InventoryManager:SelectTab("deposits") and refreshed.deposits == attemptsBeforeFailure + 2,
  "manually reopening a tab must permit one recovery attempt")
refreshErrors.deposits = nil
Check(core.InventoryManager:SelectTab("deposits") and refreshed.deposits == attemptsBeforeFailure + 3,
  "a successful manual refresh must clear the quarantine")

C_Item = {
  GetItemInfo=function() error("protected item") end,
  RequestLoadItemDataByID=function() return true end,
}
local failedDisplay = core.InventoryManager:GetItemDisplay(501)
Check(failedDisplay.failed and not failedDisplay.pending, "failed item reads must not be cached as pending data")
C_Item.GetItemInfo = function() return nil end
local pendingDisplay = core.InventoryManager:GetItemDisplay(502)
Check(pendingDisplay.pending and not pendingDisplay.failed, "unavailable item metadata must be cached explicitly as pending")
C_Item.GetItemInfo = function(itemID) return "Loaded " .. itemID, "item:" .. itemID, 2, nil, nil, nil, nil, nil, nil, 123 end
managerEventFrame.scripts.OnEvent(managerEventFrame, "ITEM_DATA_LOAD_RESULT", 502, true)
Check(core.InventoryManager:GetItemDisplay(502).loaded, "loaded item data must replace its pending placeholder")
local refreshSelected = core.InventoryManager.RefreshSelected
local unrelatedRefreshes = 0
core.InventoryManager.RefreshSelected = function() unrelatedRefreshes = unrelatedRefreshes + 1 end
managerEventFrame.scripts.OnEvent(managerEventFrame, "ITEM_DATA_LOAD_RESULT", 999999, true)
Check(unrelatedRefreshes == 0, "unrelated item-load events must not refresh Inventory Manager pages")
core.InventoryManager.RefreshSelected = refreshSelected

C_Item.GetItemInfo = function() return nil end
local rejectedRequests = 0
C_Item.RequestLoadItemDataByID = function() rejectedRequests = rejectedRequests + 1; error("item data unavailable") end
Check(core.InventoryManager:GetItemDisplay(505).failed and core.InventoryManager:GetItemDisplay(505).failed,
  "rejected load requests must leave an explicit failed display")
Check(rejectedRequests == 1, "repeated display reads must not keep requesting unavailable item data")

local loads = 0
C_Item.GetItemInfo = function() return nil end
C_Item.RequestLoadItemDataByID = function() loads = loads + 1 end
Check(core.InventoryManager:GetItemDisplay(503).pending, "unloaded items must request metadata")
managerEventFrame.scripts.OnEvent(managerEventFrame, "ITEM_DATA_LOAD_RESULT", 503, false)
Check(core.InventoryManager:GetItemDisplay(503).failed, "failed load results must leave the pending state")
local retry = deferred["inventoryManager.itemData.503"]
Check(retry ~= nil, "failed loads must schedule one automatic retry")
core:CancelDeferred("inventoryManager.itemData.503")
retry.callback()
Check(loads == 2 and core.InventoryManager:GetItemDisplay(503).pending, "the automatic retry must request metadata once")
managerEventFrame.scripts.OnEvent(managerEventFrame, "ITEM_DATA_LOAD_RESULT", 503, false)
Check(core.InventoryManager:GetItemDisplay(503).failed and not deferred["inventoryManager.itemData.503"],
  "a second failure must remain failed without an unbounded retry")
core.InventoryManager:SelectTab("deposits")
Check(core.InventoryManager:GetItemDisplay(503).pending and loads == 3, "reopening a tab must permit a manual retry")
managerEventFrame.scripts.OnEvent(managerEventFrame, "ITEM_DATA_LOAD_RESULT", 503, false)
C_Item.GetItemInfo = function() return "Recovered", "item:503", 2 end
managerEventFrame.scripts.OnEvent(managerEventFrame, "ITEM_DATA_LOAD_RESULT", 503, true)
Check(core.InventoryManager:GetItemDisplay(503).loaded and not deferred["inventoryManager.itemData.503"],
  "a late success must recover and cancel a queued retry")

local junkRefreshes = 0
core.AutoJunkLoot.RequestBaganatorRefresh = function() junkRefreshes = junkRefreshes + 1 end
core.AutoJunkLoot.Rules = { RefreshAll=function() error("ownership must not discard static metadata") end }
ownershipListener({ [503]="restocking" })
Check(junkRefreshes == 1, "ownership changes must refresh classification without clearing metadata")

local importAttempts = 0
core.InventoryManager:ShowImport({
  title="Import", instructions="Paste data", actionText="Import",
  import=function()
    importAttempts = importAttempts + 1
    if importAttempts == 1 then error("simulated import failure") end
    return { imported=2 }
  end,
  summary=function(result) return ("Imported %d entries."):format(result.imported) end,
})
local transfer = createdFrames.WhatevrOCD_InventoryTransfer
Check(pcall(transfer.action.scripts.OnClick), "an import exception must be contained by the dialog")
Check(transfer.instructions.text:find("Import failed", 1, true), "an import failure must leave actionable feedback in the dialog")
transfer.action.scripts.OnClick()
Check(transfer.instructions.text == "Imported 2 entries.", "a failed import must remain retryable in the same dialog")

C_Item.GetItemInfo = function() return nil end
core.InventoryManager:GetItemDisplay(504)
managerEventFrame.scripts.OnEvent(managerEventFrame, "ITEM_DATA_LOAD_RESULT", 504, false)
local cancelledRetry = deferred["inventoryManager.itemData.504"]
Check(cancelledRetry ~= nil, "a load retry must be pending before disable")
registeredModule:OnDisable()
Check(not deferred["inventoryManager.itemData.504"], "disabling the manager must cancel item-data retries")
local loadsBeforeDisable = loads
cancelledRetry.callback()
Check(loads == loadsBeforeDisable, "stale item-data retries must not run after disable")
Check(not next(slash), "disabling Inventory Automation must unregister every entry point")
Check(not next(managerEventFrame.events), "disabling Inventory Automation must stop shared item-data events")
Check(not core.InventoryManager:IsEnabled(), "disabling Inventory Automation must update the shared state")
Check(table.concat(calls, ",", #calls - 2) == "junk:disable,restocking:disable,bank:disable", "components must disable in reverse descriptor order")

calls = {}
failEnable.restocking = true
Check(not pcall(function() registeredModule:OnEnable() end), "a component enable failure must propagate to the module lifecycle")
registeredModule:OnDisable()
Check(table.concat(calls, ",") == "bank:store,restocking:store,junk:store,bank:enable,restocking:enable,restocking:disable,bank:disable", "partial startup must unwind only attempted and enabled components")
failEnable.restocking = nil

calls = {}
failSlash = "warbank"
Check(not pcall(function() registeredModule:OnEnable() end), "a slash-command collision must fail Inventory Manager startup")
Check(not next(slash), "a slash-command collision must roll back commands registered during that attempt")
registeredModule:OnDisable()
failSlash = nil

Check(core.InventoryManager:GetItemDisplay("not-an-item") == nil, "the shared display cache must reject invalid item IDs")

Enum = { ItemQuality={ Uncommon=2 } }
WhatevrOCDDB = { junkSeller={ neverSell={ [999]=true }, warbandJunk={} } }
WhatevrOCDCharDB = { junkSeller={ characterJunk={} } }
local storeCore = {
  RegisterDatabaseRootKey=function() end,
  PruneDatabaseTable=function(_, database, allowed) for key in pairs(database) do if not allowed[key] then database[key] = nil end end end,
  ItemOwnership={},
}
storeCore.ParseItemID = core.ParseItemID
assert(loadfile("WhatevrAutoJunkLoot_store.lua"))("WhatevrOCD", storeCore)
storeCore.AutoJunkLoot:InitializeStore()
Check(WhatevrOCDDB.junkSeller.neverSell == nil, "obsolete Never Sell data must be pruned")

print("WhatevrInventoryAutomation tests passed")
