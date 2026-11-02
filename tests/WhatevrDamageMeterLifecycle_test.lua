local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

wipe = function(value) for key in pairs(value) do value[key] = nil end end
local frame = { events={} }
function frame:RegisterEvent(event) self.events[event] = true end
function frame:UnregisterEvent(event) self.events[event] = nil end
function frame:UnregisterAllEvents() wipe(self.events) end
function frame:SetScript(_, callback) self.callback = callback end
CreateFrame = function() return frame end
IsInInstance = function() return false end
InCombatLockdown = function() return false end
DamageMeter = nil
WhatevrOCDDB = { damageMeter={titleSize=0/0} }

local core = { deferred={}, registrations={} }
function core:RegisterDatabaseRootKey() end
function core:RegisterDatabaseMigration() end
function core:RegisterModule(_, module) self.module = module end
function core:PruneDatabaseTable(database, allowed)
  for key in pairs(database) do if not allowed[key] then database[key] = nil end end
end
function core:RunProtected(_, _, callback) return pcall(callback) end
function core:Defer(key, _, callback, owner)
  local pending = self.deferred[key]
  if pending then pending.callback = callback; return true end
  pending = {callback=callback, owner=owner}
  self.deferred[key] = pending
  function pending:Fire()
    if core.deferred[key] ~= self then return end
    core.deferred[key] = nil
    self.callback()
  end
  return true
end
function core:CancelDeferredOwner(owner)
  for key, entry in pairs(self.deferred) do if entry.owner == owner then self.deferred[key] = nil end end
end
function core:TryOptionalRegistration(id, callback)
  self.registrations[id] = callback
  return callback()
end

assert(loadfile("WhatevrDamageMeter.lua"))("WhatevrOCD", core)
local ready, registered = false, false
core.DamageMeter.Options = { Register=function()
  if not ready then return false end
  registered = true
  return true
end }
core.module:OnEnable()
Check(core.DamageMeter.db.titleSize == 12, "invalid saved title sizes must fall back to the default")
Check(core.registrations["settings.damageMeter"] and not registered,
  "Damage Meter settings must stay registered for a later attempt")
ready = true
Check(core.registrations["settings.damageMeter"]() and registered,
  "Damage Meter settings must recover after Settings becomes ready")

local controller = core.DamageMeter.Controller
local styles, visibility, resets = 0, 0, 0
controller.ApplyStyles = function() styles = styles + 1; error("temporary style failure") end
controller.RefreshVisibility = function() visibility = visibility + 1 end
controller.MaybeResetForInstanceEntry = function() resets = resets + 1 end
controller:RequestStyle()
controller:RequestVisibility()
local refresh = core.deferred["damageMeter.refresh"]
Check(refresh ~= nil, "Damage Meter refreshes must use the managed scheduler")
refresh:Fire()
Check(styles == 1 and visibility == 1, "a style failure must not block independent visibility updates")
controller.ApplyStyles = function() styles = styles + 1 end
controller:RequestStyle()
controller:RequestStyle()
core.deferred["damageMeter.refresh"]:Fire()
Check(styles == 2, "style bursts must coalesce into one refresh")

controller:ScheduleResetCheck()
local reset = core.deferred["damageMeter.resetCheck"]
controller:ScheduleResetCheck()
Check(core.deferred["damageMeter.resetCheck"] == reset, "instance reset checks must coalesce")
controller:RequestStyle()
local stale = core.deferred["damageMeter.refresh"]
core.module:OnDisable()
Check(not next(core.deferred) and not next(frame.events), "disable must cancel deferred work and events")
core.module:OnEnable()
reset:Fire()
stale:Fire()
Check(resets == 0 and styles == 2, "callbacks from a previous enable must stay cancelled after re-enabling")
controller:ScheduleResetCheck()
core.deferred["damageMeter.resetCheck"]:Fire()
Check(resets == 1, "fresh reset checks must run normally after re-enabling")
core.module:OnDisable()

print("WhatevrDamageMeterLifecycle tests passed")
