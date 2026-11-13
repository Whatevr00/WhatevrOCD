local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value, message)
    if not value then error(message, 2) end
end
local unpack = unpack or table.unpack
wipe = function(t) for key in pairs(t) do t[key] = nil end end
local restrictedValues = setmetatable({}, {__mode="k"})
issecretvalue = function(value) return type(value) == "table" and restrictedValues[value] == true end
local function Restricted()
    local value = setmetatable({}, {
        __index=function() error("restricted value inspected", 0) end,
        __tostring=function() error("restricted value formatted", 0) end,
        __add=function() error("restricted value used in arithmetic", 0) end,
    })
    restrictedValues[value] = true
    return value
end
local timers, frames, errors = {}, {}, {}
local combat = false
InCombatLockdown = function() return combat end
geterrorhandler = function() return function(message) errors[#errors + 1] = message end end
C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
local function Flush()
    local pending = timers
    timers = {}
    for _, callback in ipairs(pending) do callback() end
end
local failHook, hookCounts = nil, {}
hooksecurefunc = function(object, method, callback)
    if type(object) == "string" then callback, method, object = method, object, _G end
    if method == failHook then failHook = nil; error("injected hook failure") end
    hookCounts[method] = (hookCounts[method] or 0) + 1
    local original = object[method]
    object[method] = function(...)
        local results = {original(...)}
        callback(...)
        return unpack(results)
    end
end
local function Region()
    local r = {
        shown=true, alpha=0.8, desaturation=0.2, text="old", textScale=1,
        font={"original.ttf", 11, ""}, color={0.2, 0.3, 0.4, 1},
        shadow={0, 0, 0, 0.3}, offset={2, -2},
        points={{"CENTER", false, "CENTER", 3, 4}},
    }
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:IsShown() return self.shown end
    function r:SetShown(value) self.shown = value end
    function r:GetAlpha() return self.alpha end
    function r:SetAlpha(value) self.alpha = value end
    function r:GetDesaturation() return self.desaturation end
    function r:SetDesaturation(value) self.desaturation = value end
    function r:GetText() return self.text end
    function r:SetText(value) self.text = value end
    function r:GetFont() return unpack(self.font) end
    function r:SetFont(...) self.font = {...}; return true end
    function r:SetFontObject(object) self.font = {unpack(object.font)} end
    function r:SetTextHeight(height) self.font[2] = height end
    function r:SetFontHeight(height) self.font[2] = height end
    function r:GetTextScale() return self.textScale end
    function r:SetTextScale(scale) self.textScale = scale end
    function r:SetTextToFit(text) self.text = text; self.textScale = self.textScale * 0.6 end
    function r:GetTextColor() return unpack(self.color) end
    function r:SetTextColor(...) self.color = {...} end
    function r:GetShadowColor() return unpack(self.shadow) end
    function r:SetShadowColor(...) self.shadow = {...} end
    function r:GetShadowOffset() return unpack(self.offset) end
    function r:SetShadowOffset(...) self.offset = {...} end
    function r:GetNumPoints() return #self.points end
    function r:GetPoint(index) return unpack(self.points[index]) end
    function r:ClearAllPoints() self.points = {} end
    function r:SetPoint(...) self.points[#self.points + 1] = {...} end
    function r:SetAllPoints() end
    function r:SetColorTexture() end
    return r
end
CreateFrame = function()
    local frame = {events={}}
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterAllEvents() wipe(self.events) end
    function frame:SetScript(_, callback) self.callback = callback end
    frames[#frames + 1] = frame
    return frame
end
local binding = "1"
local bindingOverrides = {}
GetBindingKey = function(command)
    if bindingOverrides[command] == false then return nil end
    return bindingOverrides[command] or binding
end
UnitClass = function() return "Mage", "MAGE" end
C_ClassColor = {GetClassColor=function() return {GetRGBA=function() return 0.4, 0.8, 1, 1 end} end}
Enum = {LuaCurveType={Step=1}}
local curveCreates, failCurveAt = 0, nil
C_CurveUtil = {CreateCurve=function()
    curveCreates = curveCreates + 1
    if curveCreates == failCurveAt then error("injected curve failure") end
    return {
        points={},
        SetType=function() end,
        AddPoint=function(self, x, y) self.points[#self.points + 1] = {x=x, y=y} end,
    }
end}
local function Duration(remaining)
    return {EvaluateRemainingDuration=function(_, curve)
        Check(curve and #curve.points == 2, "a complete curve must be available")
        return curve.points[remaining > 0 and 2 or 1].y
    end}
end
ActionButton_UpdateRangeIndicator = function() end
local cooldownReads, actionReads, lookupCalls = 0, 0, 0
local cooldownState, locState, remaining = {isActive=false, isOnGCD=false}, nil, 10
GetActionInfo = function(slot) actionReads = actionReads + 1; return "spell", slot * 100 end
C_ActionBar = {
    UsesActionText=function() return true end,
    GetActionCooldown=function()
        cooldownReads = cooldownReads + 1
        return cooldownState
    end,
    GetActionLossOfControlCooldownInfo=function() return locState end,
    GetActionLossOfControlCooldownDuration=function() return Duration(remaining) end,
    GetActionCooldownDuration=function(_, ignoreGCD)
        Check(ignoreGCD == true, "icon dimming must exclude the GCD")
        return Duration(cooldownState.isOnGCD and 0 or remaining)
    end,
    FindSpellActionButtons=function()
        lookupCalls = lookupCalls + 1
        return {1}
    end,
}
local function Button(index)
    local b = Region()
    b.action, b.bindingAction = index, "ACTIONBUTTON" .. index
    b.icon, b.Name, b.Count, b.HotKey = Region(), Region(), Region(), Region()
    b.cooldown = {swipe=true, threshold=3, text=Region(), scripts={}}
    function b:GetName() return "ActionButton" .. index end
    function b:CreateTexture() return Region() end
    function b:UpdateCooldown() self.cooldown:SetDrawSwipe(true) end
    function b:UpdateAction() self.Name:Show(); self.HotKey:Show() end
    function b:UpdateHotkeys(buttonType)
        self.bindingAction = (buttonType or "ACTIONBUTTON") .. index
        local key = GetBindingKey(self.bindingAction) or GetBindingKey("CLICK " .. self:GetName() .. ":LeftButton")
        self.HotKey:SetText(key or "[]")
        self.HotKey:SetShown(key ~= nil)
    end
    function b.cooldown:GetDrawSwipe() return self.swipe end
    function b.cooldown:SetDrawSwipe(value) self.swipe = value end
    function b.cooldown:GetCountdownMillisecondsThreshold() return self.threshold end
    function b.cooldown:SetCountdownMillisecondsThreshold(value) self.threshold = value end
    function b.cooldown:GetCountdownFontString() return self.text end
    function b.cooldown:GetParent() return b end
    function b.cooldown:HookScript(event, callback)
        self.scripts[event] = callback
        hookCounts[event] = (hookCounts[event] or 0) + 1
    end
    return b
end
ActionButton1, ActionButton2 = Button(1), Button(2)
local b = ActionButton1
local core = {}
function core:RegisterDatabaseRootKey() end
function core:RegisterDatabaseMigration() end
function core:PruneDatabaseTable(t, keys) for key in pairs(t) do if not keys[key] then t[key] = nil end end end
function core:RegisterModule(_, module) self.module = module end
WhatevrOCDDB = {actionBarTweaks={showMacroNames=false, showKeybinds=false, macroFontSize=10}}
assert(loadfile("WhatevrActionBarTweaks.lua"))("WhatevrOCD", core)
local eventFrame = frames[1]
local function Event(event, ...) eventFrame.callback(eventFrame, event, ...) end

-- A failure after the first curve must not publish a partially initialized set.
failCurveAt = 3
local enabled = pcall(core.module.OnEnable, core.module)
Check(not enabled, "curve initialization failure should propagate to core rollback")
core.module:OnDisable()
failCurveAt = nil

-- A failed second hook must not prevent recovery or duplicate successful hooks.
failHook = "UpdateAction"
core.module:OnEnable()
Flush()
Check(curveCreates == 9, "retry must rebuild all six curves after a partial failure")
Check(WhatevrOCDDB.actionBarTweaks.macroFontSize == 12 and b.Name.font[2] == 12,
    "macro names must default to the custom font at size twelve")
local savedSize = WhatevrOCDDB.actionBarTweaks.macroFontSize
WhatevrOCDDB.actionBarTweaks.macroFontSize = 10
core.ActionBarTweaksShared.EnsureDatabase()
Check(WhatevrOCDDB.actionBarTweaks.macroFontSize == 10, "the default upgrade must not overwrite later size choices")
WhatevrOCDDB.actionBarTweaks.macroFontSize = savedSize
Check(#errors == 1, "the injected hook failure should be reported")
Check(hookCounts.UpdateCooldown == 2 and hookCounts.UpdateAction == 1, "partial hooks should be installed independently")
Event("PLAYER_ENTERING_WORLD")
Flush()
Check(hookCounts.UpdateCooldown == 2 and hookCounts.UpdateAction == 2, "retry must install only the missing hook")
Check(hookCounts.SetText == 2 and hookCounts.OnCooldownDone == 2, "retry must not duplicate text or cooldown completion hooks")

-- Blizzard overwrites presentation while our requested settings stay unchanged.
b:UpdateAction()
Check(not b.Name.shown and not b.HotKey.shown, "action updates must reapply text visibility")
b:UpdateCooldown()
Flush()
Check(not b.cooldown.swipe, "cooldown updates must reapply the selected swipe mode")
b.cooldown.threshold = 99
Event("ACTIONBAR_UPDATE_COOLDOWN")
Flush()
Check(b.cooldown.threshold == 0, "countdown formatting must recover from an external overwrite")
WhatevrOCDDB.actionBarTweaks.showKeybinds = true
core.ActionBarTweaksShared.ApplySettings()
Flush()
Check(b.HotKey.shown and b.HotKey.text == "1", "re-enabling keybinds must regenerate cleared text")

-- Failed targeted lookup must refresh all buttons; an already queued full batch skips scans.
C_ActionBar.FindSpellActionButtons = function() lookupCalls = lookupCalls + 1; error("lookup unavailable") end
cooldownReads = 0
Event("SPELL_UPDATE_COOLDOWN", 100)
Flush()
Check(cooldownReads >= 2, "a failed lookup must refresh both buttons")
lookupCalls, actionReads = 0, 0
Event("ACTIONBAR_UPDATE_COOLDOWN")
Event("SPELL_UPDATE_COOLDOWN", 100)
Event("BAG_UPDATE_COOLDOWN")
Check(lookupCalls == 0 and actionReads == 0, "a queued full refresh must skip redundant source resolution")
Flush()
C_ActionBar.FindSpellActionButtons = function() return {1} end
cooldownReads = 0
Event("SPELL_UPDATE_CHARGES", 100)
Flush()
Check(cooldownReads == 1, "successful targeted lookup should refresh only one button")

-- Disable restores all captured properties, regenerates current binding text,
-- and invalidates callbacks already queued by the previous enabled generation.
Event("ACTIONBAR_UPDATE_COOLDOWN")
binding = "2"
core.module:OnDisable()
Flush()
Check(b.cooldown.swipe and b.cooldown.threshold == 3, "disable must restore original cooldown presentation")
Check(b.cooldown.text.color[1] == 0.2, "disable must restore countdown text color")
Check(b.Name.font[1] == "original.ttf" and b.Name.font[2] == 11, "disable must restore macro font")
Check(b.Name.color[1] == 0.2 and b.Name.points[1][4] == 3 and b.Name.shown, "disable must restore macro color, anchors and visibility")
Check(b.Count.font[2] == 11 and b.Count.shadow[4] == 0.3 and b.Count.offset[1] == 2, "disable must restore count presentation")
Check(b.alpha == 0.8 and b.icon.alpha == 0.8 and b.icon.desaturation == 0.2, "disable must restore original alpha and desaturation")
Check(b.HotKey.text == "2" and b.HotKey.shown, "disable must use the current binding")
Check(not next(eventFrame.events), "disabled module must unregister events")
core.module:OnEnable()
Flush()
Check(b.Name.font[2] == 12 and not b.cooldown.swipe, "re-enable must apply styling again")
Check(hookCounts.SetText == 2 and hookCounts.UpdateAction == 2, "re-enable must not duplicate hooks")

-- Restoration during combat waits; a re-enable cancels the pending restore.
combat = true
core.module:OnDisable()
Check(eventFrame.events.PLAYER_REGEN_ENABLED and not b.cooldown.swipe, "combat disable must defer restoration")
core.module:OnEnable()
combat = false
Event("PLAYER_REGEN_ENABLED")
Flush()
Check(not b.cooldown.swipe, "re-enable must cancel a pending disabled-state restore")
combat = true
core.module:OnDisable()
binding = "3"
combat = false
Event("PLAYER_REGEN_ENABLED")
Check(b.cooldown.swipe and b.HotKey.text == "3", "combat end must restore presentation and current binding")
Check(not next(eventFrame.events), "deferred restoration must unregister its event")
Check(#errors == 1, "no unexpected module errors should occur")

-- Live button fading is independent of icon cooldown presentation.
core.module:OnEnable()
Flush()
b:SetAlpha(0.35)
cooldownState = {isActive=true, isOnGCD=false}
Event("ACTIONBAR_UPDATE_COOLDOWN")
Flush()
Check(b.alpha == 0.35 and b.icon.alpha == 0.10 and b.icon.desaturation == 1, "Dark mode must dim only the icon")
WhatevrOCDDB.actionBarTweaks.barDimMode.bar1 = "clear"
cooldownReads = 0
core.ActionBarTweaksShared.ApplySettings()
Flush()
Check(cooldownReads == 2, "a full settings batch must style each button's cooldown only once")
Check(b.icon.alpha == 0.33 and b.cooldown.swipe, "Clear mode must use its icon alpha and swipe")

-- A shared cooldown must be less prominent than its source action.
C_Spell = {GetLastCategoryCooldownSource=function() return 200, nil end}
cooldownState.activeCategory = 5
Event("ACTIONBAR_UPDATE_COOLDOWN")
Flush()
Check(b.icon.alpha == 0.60 and b.icon.desaturation == 0.55, "Clear shared cooldown must use shared curves")
Check(ActionButton2.icon.alpha == 0.33 and ActionButton2.icon.desaturation == 1, "source action must retain full cooldown emphasis")
WhatevrOCDDB.actionBarTweaks.barDimMode.bar1 = "dark"
core.ActionBarTweaksShared.ApplySettings()
Flush()
Check(b.icon.alpha == 0.40 and b.icon.desaturation == 0.55, "Dark shared cooldown must use shared curves")
cooldownState = {isActive=true, isOnGCD=true}
Event("ACTIONBAR_UPDATE_COOLDOWN")
Flush()
Check(b.icon.alpha == 1 and b.icon.desaturation == 0 and b.cooldown.swipe, "GCD-only updates must keep icons ready and show the swipe")
locState = {isActive=true, shouldReplaceNormalCooldown=true}
Event("ACTIONBAR_UPDATE_COOLDOWN")
Flush()
Check(b.icon.alpha == 0.10 and b.icon.desaturation == 1, "loss of control must take precedence over a GCD-only duration")
cooldownState = {isActive=false, isOnGCD=false}
Event("ACTIONBAR_UPDATE_COOLDOWN")
Flush()
Check(b.icon.alpha == 0.10 and b.icon.desaturation == 1, "standalone loss of control must dim otherwise-ready actions")
cooldownState = nil
Event("ACTIONBAR_UPDATE_COOLDOWN")
Flush()
Check(b.icon.alpha == 0.10, "loss of control must work even without normal cooldown information")
locState = nil
cooldownState = {isActive=true, isOnGCD=false}
remaining = 0
cooldownReads = 0
b.cooldown.scripts.OnCooldownDone(b.cooldown)
b.cooldown.scripts.OnCooldownDone(b.cooldown)
Check(cooldownReads == 0, "native cooldown completion must defer addon reads and styling until the callback returns")
Check(#timers == 1, "completion callbacks must share one deferred refresh")
Flush()
Check(b.icon.alpha == 1 and b.icon.desaturation == 0, "queued completion must restore the ready icon")
Check(b.alpha == 0.35, "cooldown completion must preserve external button fading")

-- Count getter lookups, not just calls: even a cached property used to recheck
-- whether its getter existed on every cooldown update.
local snapshotLookups = 0
local getAlpha = b.icon.GetAlpha
b.icon.GetAlpha = nil
setmetatable(b.icon, {__index=function(_, key)
    if key == "GetAlpha" then snapshotLookups = snapshotLookups + 1; return getAlpha end
end})
for _ = 1, 5 do Event("ACTIONBAR_UPDATE_COOLDOWN"); Flush() end
Check(snapshotLookups == 0, "completed snapshots should avoid repeated property traversal")
b.icon.GetAlpha = getAlpha
setmetatable(b.icon, nil)

-- Restart clears old range state; subsequent native range callbacks remain authoritative.
ActionButton_UpdateRangeIndicator(b, true, false)
Check(b.__WAB_OutOfRangeTint.shown, "native out-of-range feedback should show the tint")
core.module:OnDisable()
Check(b.alpha == 0.35, "disable must also preserve external whole-button alpha")
core.module:OnEnable()
Flush()
Check(not b.__WAB_OutOfRangeTint.shown, "restart must not display stale out-of-range state")
ActionButton_UpdateRangeIndicator(b, true, false)
Check(b.__WAB_OutOfRangeTint.shown, "fresh range updates must work after restarting")

-- A missing first optional frame must not hide the remaining frames from iteration.
ExtraActionBarFrame = nil
ExtraAbilityContainer = {mouse=true}
function ExtraAbilityContainer:IsMouseEnabled() return self.mouse end
function ExtraAbilityContainer:EnableMouse(value) self.mouse = value end
ZoneAbilityFrame = {Style={mouse=true}}
ZoneAbilityFrame.Style.IsMouseEnabled = ExtraAbilityContainer.IsMouseEnabled
ZoneAbilityFrame.Style.EnableMouse = ExtraAbilityContainer.EnableMouse
WhatevrOCDDB.actionBarTweaks.extraActionArtClickThrough = true
core.ActionBarTweaksShared.ApplySettings()
Flush()
Check(not ExtraAbilityContainer.mouse and not ZoneAbilityFrame.Style.mouse, "available art frames must become click-through despite a missing earlier frame")

-- A failed property must not block other restoration, and a transient failure gets retried.
local setFont = b.Name.SetFont
local failedRestores = 0
b.Name.SetFont = function()
    failedRestores = failedRestores + 1
    error("injected restore failure")
end
core.module:OnDisable()
Check(b.Name.color[1] == 0.2 and b.Name.shown and b.Count.font[2] == 11, "one failed property must not block independent restoration")
Check(ExtraAbilityContainer.mouse and ZoneAbilityFrame.Style.mouse, "disable must restore available art frames")
b.Name.SetFont = setFont
Flush()
Check(b.Name.font[2] == 11 and failedRestores == 1, "transient restoration failures must recover on retry")

-- Persistent failures stop after three attempts, and re-enabling cancels old retries.
core.module:OnEnable()
Flush()
b.Name.SetFont = function() failedRestores = failedRestores + 1; error("injected restore failure") end
failedRestores = 0
core.module:OnDisable()
for _ = 1, 5 do Flush() end
Check(failedRestores == 3 and #timers == 0, "persistent restoration failures must have a bounded retry count")
b.Name.SetFont = setFont
core.module:OnEnable()
Flush()
b.Name.SetFont = function() error("injected restore failure") end
core.module:OnDisable()
b.Name.SetFont = setFont
core.module:OnEnable()
Flush()
Check(b.Name.font[2] == 12, "re-enabling must invalidate the previous restoration retry")
core.module:OnDisable()
Flush()

-- Source scan errors cannot escape the event handler. A failed scan falls back
-- to the protected full refresh and identical errors are reported once.
core.module:OnEnable()
Flush()
local getActionInfo = GetActionInfo
local scanErrors = #errors
GetActionInfo = function() error("injected source scan failure", 0) end
for _ = 1, 2 do
    Check(pcall(Event, "BAG_UPDATE_COOLDOWN"), "source lookup errors must be contained")
    GetActionInfo = getActionInfo
    cooldownReads = 0
    Flush()
    Check(cooldownReads == 2, "failed source scans must fall back to refreshing every button")
    GetActionInfo = function() error("injected source scan failure", 0) end
end
Check(#errors == scanErrors + 1, "identical scan failures must be reported only once")
GetActionInfo = function() return "macro", 1 end
GetMacroSpell = function() error("injected macro lookup failure", 0) end
Check(pcall(Event, "BAG_UPDATE_COOLDOWN"), "macro lookup errors must also be contained")
GetActionInfo = getActionInfo
GetMacroSpell = nil
cooldownReads = 0
Flush()
Check(cooldownReads == 2, "macro lookup failures must also trigger the full refresh")

-- SetFont can report failure without throwing; restoration must keep the
-- saved font until a successful retry, without blocking unrelated properties.
local fontRejects = 0
b.Name.SetFont = function() fontRejects = fontRejects + 1; return false end
core.module:OnDisable()
Check(b.Name.font[2] == 12 and b.Name.color[1] == 0.2, "a rejected font restore must not block color restoration")
b.Name.SetFont = setFont
Flush()
Check(fontRejects == 1 and b.Name.font[2] == 11, "a false font result must schedule a restoration retry")

-- A rejected custom font must try the fallback and cache only a successful font.
local triedFonts = {}
b.Name.SetFont = function(self, file, ...)
    triedFonts[#triedFonts + 1] = file
    if file:find("MyFont.ttf", 1, true) then return false end
    return setFont(self, file, ...)
end
core.module:OnEnable()
Check(#triedFonts == 2 and b.Name.font[1] == "Fonts\\FRIZQT__.TTF", "custom font rejection must apply the fallback")
Flush()
Check(#triedFonts == 4, "a rejected font must retry after login")
Check(b.Name.font[1] == "Fonts\\FRIZQT__.TTF", "pending retries must keep a readable fallback font")
b.Name.SetFont = setFont
Flush()
Check(b.Name.font[1]:find("MyFont.ttf", 1, true) and b.Name.font[2] == 12,
    "a transient failure must recover the custom font without restarting the game")
Check(#timers == 0, "a successful font retry must stop scheduling work")
core.module:OnDisable()
Flush()
-- A permanently missing font must use bounded retries without affecting peers.
triedFonts = {}
b.Name.SetFont = function(self, file, ...)
    triedFonts[#triedFonts + 1] = file
    if file:find("MyFont.ttf", 1, true) then return false end
    return setFont(self, file, ...)
end
core.module:OnEnable()
for pass = 1, 5 do Flush() end
Check(#triedFonts == 8 and #timers == 0, "a permanent font failure must stop after three retries")
Check(ActionButton2.Name.font[1]:find("MyFont.ttf", 1, true), "one failed label must not force other labels onto the fallback")
b.Name.SetFont = setFont
Event("PLAYER_ENTERING_WORLD")
Flush()
Check(b.Name.font[1]:find("MyFont.ttf", 1, true), "a new world entry must permit font loading after exhausted retries")
core.module:OnDisable()
Flush()
b.Name.SetFont = function() return false end
core.module:OnEnable()
Flush()
Check(b.Name.font[1] == "original.ttf", "failed font writes must leave the existing font intact")
b.Name.SetFont = setFont
core.module:OnDisable()
Flush()
-- Match Blizzard's default-to-Bar-1 behavior: the caller must pass buttonType,
-- including when a previously corrupted bindingAction claims the wrong bar.
MultiBarBottomLeftButton1 = Button(1)
local secondary = MultiBarBottomLeftButton1
secondary.buttonType = "MULTIACTIONBAR1BUTTON"
function secondary:GetName() return "MultiBarBottomLeftButton1" end
bindingOverrides.ACTIONBUTTON1 = "1"
bindingOverrides.MULTIACTIONBAR1BUTTON1 = "SHIFT-7"
core.module:OnEnable()
Flush()
Check(secondary.bindingAction == "MULTIACTIONBAR1BUTTON1" and secondary.HotKey.text == "SHIFT-7",
    "secondary bars must refresh their own binding rather than Bar 1")
secondary.bindingAction = "ACTIONBUTTON1"
Event("UPDATE_BINDINGS")
Flush()
Check(secondary.HotKey.text == "SHIFT-7" and secondary.bindingAction == "MULTIACTIONBAR1BUTTON1",
    "refresh must repair a previously overwritten binding identifier")
bindingOverrides.MULTIACTIONBAR1BUTTON1 = false
bindingOverrides["CLICK MultiBarBottomLeftButton1:LeftButton"] = "CTRL-9"
Event("UPDATE_BINDINGS")
Flush()
Check(secondary.HotKey.text == "CTRL-9" and secondary.HotKey.shown, "native click bindings must remain visible")
bindingOverrides["CLICK MultiBarBottomLeftButton1:LeftButton"] = false
Event("UPDATE_BINDINGS")
Flush()
Check(not secondary.HotKey.shown, "native unbound visibility must not be overridden")
bindingOverrides.MULTIACTIONBAR1BUTTON1 = "ALT-8"
core.module:OnDisable()
Check(secondary.bindingAction == "MULTIACTIONBAR1BUTTON1" and secondary.HotKey.text == "ALT-8",
    "disable restoration must also pass the secondary bar type")
Flush()
-- Font size changes apply to already initialized buttons without reloading,
-- with one shared size for all bars and normal disable recovery.
core.module:OnEnable()
Flush()
Check(b.Name.font[2] == 12 and secondary.Name.font[2] == 12, "all bars must default to macro font size 12")
WhatevrOCDDB.actionBarTweaks.macroFontSize = 18
core.ActionBarTweaksShared.ApplySettings()
Flush()
Check(b.Name.font[2] == 18 and secondary.Name.font[2] == 18, "the shared font slider must update all initialized bars")
b.Name:SetFont("original.ttf", 8, "")
secondary.Name:SetFont("original.ttf", 8, "")
Event("PLAYER_ENTERING_WORLD")
Flush()
Check(b.Name.font[2] == 18 and secondary.Name.font[2] == 18,
    "login font resets must recover the saved size")
cooldownReads = 0
secondary.Name:SetFont("original.ttf", 8, "")
Flush()
Check(secondary.Name.font[2] == 18,
    "a late direct font reset must recover without any action or login event")
Check(cooldownReads == 0, "font correction must not refresh action-bar cooldowns")
secondary.Name:SetFontObject({font={"original.ttf", 9, ""}})
Flush()
Check(secondary.Name.font[2] == 18,
    "a late font-object reset must also recover the saved size")
secondary.Name:SetTextHeight(8)
Flush()
Check(secondary.Name.font[2] == 18,
    "a late text-height reset must recover the saved macro size")
Check(cooldownReads == 0, "text-height correction must not refresh cooldowns")
secondary.Name:SetFontHeight(7)
Flush()
Check(secondary.Name.font[2] == 18, "font-height changes must recover the saved macro size")
secondary.Name:SetTextScale(0.5)
Flush()
Check(secondary.Name.textScale == 0.5 and WhatevrOCDDB.actionBarTweaks.macroFontSize == 18,
    "font styling must leave unrelated text scaling alone")
Check(not hookCounts.SetTextScale and not hookCounts.SetTextToFit,
    "macro font styling must not install speculative text-fitting hooks")
Check(#timers == 0, "our font correction must not queue itself repeatedly")
core.module:OnDisable()
Flush()
Check(b.Name.font[2] == 11 and secondary.Name.font[2] == 11, "custom sizes must restore on disable")
local sizes = core.ActionBarTweaksShared
Check(sizes.NormalizeMacroFontSize(100, 12) == 32 and sizes.NormalizeMacroFontSize(-2, 12) == 8, "font sizes must respect slider bounds")
Check(sizes.NormalizeMacroFontSize(0/0, 12) == 12 and sizes.NormalizeMacroFontSize("bad", 14) == 14, "invalid saved sizes must use defaults")
-- Loss of control must update through its own registered events, without any
-- accompanying normal cooldown event. Bursts should use one refresh batch.
core.module:OnEnable()
Flush()
Check(eventFrame.events.LOSS_OF_CONTROL_ADDED and eventFrame.events.LOSS_OF_CONTROL_UPDATE,
    "loss-of-control events must be registered")
cooldownState = {isActive=false, isOnGCD=false}
locState = {isActive=true, shouldReplaceNormalCooldown=true}
remaining = 10
local function RegisteredEvent(event, ...)
    if eventFrame.events[event] then Event(event, ...) end
end
RegisteredEvent("LOSS_OF_CONTROL_ADDED")
RegisteredEvent("LOSS_OF_CONTROL_UPDATE")
Check(#timers == 1, "loss-of-control bursts must coalesce into one batch")
Flush()
Check(b.icon.alpha == 0.10 and b.icon.desaturation == 1, "loss-of-control event alone must dim the icon")
locState = nil
RegisteredEvent("LOSS_OF_CONTROL_UPDATE")
Flush()
Check(b.icon.alpha == 1 and b.icon.desaturation == 0, "loss-of-control removal alone must clear the dim")
core.module:OnDisable()
Check(not eventFrame.events.LOSS_OF_CONTROL_UPDATE, "disable must unregister loss-of-control events")
Flush()

-- Optional anchor capture failures must not block icon cooldowns or publish a
-- partial snapshot. Recovering the getter must preserve both original anchors.
local originalGetPoint = b.Name.GetPoint
b.Name.points = {{"TOPLEFT", false, "TOPLEFT", 2, 3}, {"BOTTOMRIGHT", false, "BOTTOMRIGHT", -2, -3}}
b.Name.GetPoint = function(self, index)
    if index == 2 then error("injected anchor read failure", 0) end
    return originalGetPoint(self, index)
end
cooldownState = {isActive=true, isOnGCD=false}
b.icon:SetAlpha(1)
b.icon:SetDesaturation(0)
core.module:OnEnable()
Flush()
Check(b.icon.alpha == 0.10 and b.icon.desaturation == 1, "failed anchor capture must not block icon cooldown feedback")
Check(#b.Name.points == 2, "unreadable original anchors must not be replaced")
b.Name.GetPoint = originalGetPoint
core.ActionBarTweaksShared.ApplySettings()
Flush()
Check(#b.Name.points == 1, "text styling should resume when anchors become readable")
core.module:OnDisable()
Flush()
Check(#b.Name.points == 2 and b.Name.points[2][4] == -2, "restoration must use the complete recovered anchor snapshot")

-- Restricted anchors are deferred without formatting or overwriting them.
local restrictedOffset = Restricted()
b.Name.GetPoint = function(self, index)
    if index == 2 then return "BOTTOMRIGHT", false, "BOTTOMRIGHT", restrictedOffset, -3 end
    return originalGetPoint(self, index)
end
b.icon:SetAlpha(1)
core.module:OnEnable()
Flush()
Check(b.icon.alpha == 0.10 and #b.Name.points == 2, "restricted anchors must not block icons or get overwritten")
b.Name.GetPoint = originalGetPoint
core.ActionBarTweaksShared.ApplySettings()
Flush()
core.module:OnDisable()
Flush()
Check(#b.Name.points == 2, "restricted anchor capture must recover without losing original points")

-- A cosmetic font getter failure also cannot prevent essential cooldown work.
local originalGetFont = b.Name.GetFont
b.Name.GetFont = function() error("injected font read failure", 0) end
b.icon:SetAlpha(1)
core.module:OnEnable()
Flush()
Check(b.icon.alpha == 0.10, "failed font capture must not block icon cooldown feedback")
b.Name.GetFont = originalGetFont
core.ActionBarTweaksShared.ApplySettings()
Flush()

-- Restricted event values and lookup results must take the full-refresh path.
local expectedErrors = #errors
secondary.action = 3
local restrictedID = Restricted()
local originalFindSlots = C_ActionBar.FindSpellActionButtons
local restrictedLookups = 0
C_ActionBar.FindSpellActionButtons = function(id)
    restrictedLookups = restrictedLookups + 1
    Check(not issecretvalue(id), "restricted spell IDs must never reach targeted lookup")
    return originalFindSlots(id)
end
cooldownReads = 0
Event("SPELL_UPDATE_COOLDOWN", restrictedID)
Flush()
Check(restrictedLookups == 0 and cooldownReads == 3, "restricted event IDs must refresh all buttons without lookup")
C_ActionBar.FindSpellActionButtons = function() return {restrictedID} end
cooldownReads = 0
Event("SPELL_UPDATE_CHARGES", 100)
Flush()
Check(cooldownReads == 3, "restricted action-slot results must trigger a full refresh")
C_ActionBar.FindSpellActionButtons = originalFindSlots
cooldownState = {isActive=true, isOnGCD=false, activeCategory=5}
C_Spell.GetLastCategoryCooldownSource = function() return restrictedID, nil end
Event("ACTIONBAR_UPDATE_COOLDOWN")
Flush()
Check(b.icon.alpha == 0.10 and b.icon.desaturation == 1, "restricted category sources must use full dim without comparing IDs")

-- Successful item/macro source resolution and shared cooldown classification.
GetActionInfo = function(slot)
    if slot == 1 then return "item", 500 end
    if slot == 2 then return "macro", 7 end
    return "spell", 300
end
GetMacroSpell = function() return nil end
GetMacroItem = function(id) Check(id == 7, "correct macro must be resolved"); return "Item", "item:500" end
C_Item = {GetItemInfoInstant=function(link) Check(link == "item:500", "macro item link must be resolved"); return 500 end}
C_Spell.GetLastCategoryCooldownSource = function() return nil, 500 end
cooldownReads = 0
Event("SPELL_UPDATE_COOLDOWN", nil, nil, nil, nil, 500)
Flush()
Check(cooldownReads == 2, "item-source event must target both the direct item and its macro")
Check(b.icon.alpha == 0.10 and ActionButton2.icon.alpha == 0.10, "direct and macro source actions must get full dim")
C_Spell.GetLastCategoryCooldownSource = function() return nil, 600 end
Event("BAG_UPDATE_COOLDOWN")
Flush()
Check(b.icon.alpha == 0.40 and ActionButton2.icon.alpha == 0.40, "shared item cooldowns must dim direct and macro actions consistently")
GetMacroSpell = function() return 200 end
GetMacroItem = function() return nil end
C_Spell.GetLastCategoryCooldownSource = function() return 200, nil end
C_ActionBar.FindSpellActionButtons = function(id) return id == 200 and {2} or {} end
cooldownReads = 0
Event("SPELL_UPDATE_COOLDOWN", 200)
Flush()
Check(cooldownReads == 1 and ActionButton2.icon.alpha == 0.10, "spell macro must refresh as the source of its cooldown")

-- An action replacement before a queued refresh must use the new slot state,
-- and changing away from an out-of-range action must clear its old tint.
local getCooldown = C_ActionBar.GetActionCooldown
C_ActionBar.GetActionCooldown = function(slot)
    if slot == 4 then return {isActive=false, isOnGCD=false} end
    return getCooldown(slot)
end
ActionButton_UpdateRangeIndicator(b, true, false)
b:UpdateCooldown()
b.action = 4
b:UpdateAction()
Flush()
Check(b.icon.alpha == 1 and b.icon.desaturation == 0 and not b.__WAB_OutOfRangeTint.shown,
    "queued cooldown updates must reflect the replacement action and clear stale range tint")
b.action = 1
b:UpdateAction()
Flush()
Check(b.icon.alpha == 0.40, "returning to an active shared cooldown must restore its current dim")
core.module:OnDisable()
Flush()
Check(#errors == expectedErrors, "restricted fallbacks and successful source transitions must not produce errors")

-- Optional classification failures must fall back to ordinary dimming in both
-- modes, report once, and resume shared emphasis after the API recovers.
core.module:OnEnable()
Flush()
local classificationErrors = #errors
GetMacroSpell = function() error("injected category classification failure", 0) end
for _, mode in ipairs({"dark", "clear"}) do
    WhatevrOCDDB.actionBarTweaks.barDimMode.bar1 = mode
    ActionButton2.icon:SetAlpha(1)
    ActionButton2.icon:SetDesaturation(0)
    Event("ACTIONBAR_UPDATE_COOLDOWN")
    Flush()
    Check(ActionButton2.icon.alpha == (mode == "dark" and 0.10 or 0.33)
        and ActionButton2.icon.desaturation == 1,
        "classification failure must use full dim rather than leave an active macro bright")
end
Check(#errors == classificationErrors + 1, "identical classification failures must be reported once")
GetMacroSpell = function() return 200 end
C_Spell.GetLastCategoryCooldownSource = function() return 999, nil end
Event("ACTIONBAR_UPDATE_COOLDOWN")
Flush()
Check(ActionButton2.icon.alpha == 0.60 and ActionButton2.icon.desaturation == 0.55,
    "shared classification must recover after a transient lookup failure")

-- Identical IDs need only one lookup; distinct IDs must still contribute both
-- sets of slots, and base-only events must not be dropped.
local searchedIDs = {}
C_ActionBar.FindSpellActionButtons = function(id)
    searchedIDs[#searchedIDs + 1] = id
    return id == 200 and {2} or {3}
end
cooldownReads = 0
Event("SPELL_UPDATE_COOLDOWN", 200, 200)
Flush()
Check(#searchedIDs == 1 and searchedIDs[1] == 200 and cooldownReads == 1,
    "identical spell and base-spell IDs must use one targeted lookup")
searchedIDs = {}
cooldownReads = 0
Event("SPELL_UPDATE_COOLDOWN", 200, 300)
Flush()
Check(#searchedIDs == 2 and searchedIDs[1] == 200 and searchedIDs[2] == 300 and cooldownReads == 2,
    "distinct spell and base-spell IDs must refresh the union of their slots")
searchedIDs = {}
Event("SPELL_UPDATE_COOLDOWN", nil, 300)
Flush()
Check(#searchedIDs == 1 and searchedIDs[1] == 300, "base-only events must still perform their lookup")
core.module:OnDisable()
Flush()
-- Unreadable cooldown properties must remain untouched until they can be saved.
do
    local probe = Button(6)
    ActionButton6 = probe
    cooldownState = {isActive=true, isOnGCD=false}
    WhatevrOCDDB.actionBarTweaks.barDimMode.bar1 = "dark"
    WhatevrOCDDB.actionBarTweaks.showCooldownDecimals = true
    local readSwipe = probe.cooldown.GetDrawSwipe
    local readThreshold = probe.cooldown.GetCountdownMillisecondsThreshold
    local readColor = probe.cooldown.text.GetTextColor
    probe.cooldown.GetDrawSwipe = function() return Restricted() end
    probe.cooldown.GetCountdownMillisecondsThreshold = function() return Restricted() end
    probe.cooldown.text.GetTextColor = function() return Restricted(), 0.3, 0.4, 1 end
    core.module:OnEnable()
    Flush()
    Check(probe.cooldown.swipe and probe.cooldown.threshold == 3 and probe.cooldown.text.color[1] == 0.2,
        "uncaptured cooldown properties must not be overwritten")
    Check(probe.icon.alpha == 0.10, "unreadable cosmetic properties must not block cooldown dimming")
    probe.cooldown.GetDrawSwipe = readSwipe
    probe.cooldown.GetCountdownMillisecondsThreshold = readThreshold
    probe.cooldown.text.GetTextColor = readColor
    core.ActionBarTweaksShared.ApplySettings()
    Flush()
    Check(not probe.cooldown.swipe and probe.cooldown.threshold == 10 and probe.cooldown.text.color[1] == 0.4,
        "cooldown styling must resume after the original properties become readable")
    core.module:OnDisable()
    Flush()
    Check(probe.cooldown.swipe and probe.cooldown.threshold == 3 and probe.cooldown.text.color[1] == 0.2,
        "disable must restore the complete original cooldown presentation")
end

-- A styling error must not prevent this button's independent hooks from loading.
do
    local probe = Button(7)
    ActionButton7 = probe
    local updateHotkeys, failed = probe.UpdateHotkeys, false
    probe.UpdateHotkeys = function(self, ...)
        if not failed then failed = true; error("temporary hotkey styling failure") end
        return updateHotkeys(self, ...)
    end
    core.module:OnEnable()
    Flush()
    Check(probe.__WAB_ActionHooked and probe.Name.__WAB_NameSetFontHooked,
        "styling recovery must retain the action and font hooks without another world entry")
    probe.Name:SetFont("original.ttf", 7, "")
    Flush()
    Check(probe.Name.font[2] == WhatevrOCDDB.actionBarTweaks.macroFontSize,
        "font corrections must still work after a transient initialization failure")
    probe:UpdateAction()
    Check(probe.Name.shown == (WhatevrOCDDB.actionBarTweaks.showMacroNames ~= false),
        "action callbacks must still reapply settings after initialization recovers")
    core.module:OnDisable()
    Flush()
end

-- Module startup must leave late Settings registration with the core scheduler.
do
    local pending, ready, registered = nil, false, false
    function core:TryOptionalRegistration(id, callback, priority)
        Check(id == "settings.actionBarTweaks" and priority == 20, "action-bar settings must use their own optional registration")
        pending = callback
        return callback()
    end
    core.ActionBarTweaksShared.CreateSettings = function()
        if not ready then return nil end
        registered = true
        return true
    end
    core.module:OnEnable()
    Flush()
    Check(pending and not registered, "unavailable Settings must leave a retry callback registered")
    ready = true
    Check(pending() and registered, "Settings must register later without re-enabling the module")
    core.module:OnDisable()
    Flush()
end

print("Action-bar regression tests passed")
