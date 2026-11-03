local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

issecretvalue = function(value) return type(value) == "table" and value.secret == true end
WhatevrOCDDB = {}
local shiftHeld, nativeValue = false, "0"
IsShiftKeyDown = function() return shiftHeld end
C_CVar = { GetCVar=function() return nativeValue end, SetCVar=function(_, value) nativeValue = value end }
local eventFrame = { events={} }
function eventFrame:RegisterEvent(event) self.events[event] = true end
function eventFrame:UnregisterEvent(event) self.events[event] = nil end
function eventFrame:SetScript(_, callback) self.callback = callback end
CreateFrame = function() return eventFrame end

Enum = { TooltipDataType={ Item=1, Currency=2, Spell=3, UnitAura=4, Achievement=5, Quest=6, Unit=7 } }
local callbacks = {}
TooltipDataProcessor = {
  AddTooltipPostCall=function(tooltipType, callback) callbacks[tooltipType] = callback end,
}

local module
local core = {
  RegisterDatabaseRootKey=function() end,
  PruneDatabaseTable=function(_, database, allowed) for key in pairs(database) do if not allowed[key] then database[key] = nil end end end,
  RegisterGeneralSetting=function() end,
  IsModuleEnabled=function() return true end,
  SetModuleEnabled=function() end,
  RegisterModule=function(_, _, value) module = value end,
}
function core.IsUsableObject(object)
  if not object or issecretvalue(object) then return false end
  local succeeded, method = pcall(function() return object.IsForbidden end)
  if not succeeded then return false end
  if type(method) == "function" then
    local checked, forbidden = pcall(method, object)
    if not checked or issecretvalue(forbidden) or forbidden == true then return false end
  end
  return true
end
function core.SafeMethod(object, methodName, ...)
  if not core.IsUsableObject(object) then return false end
  local succeeded, method = pcall(function() return object[methodName] end)
  if not succeeded or type(method) ~= "function" then return false end
  return pcall(method, object, ...)
end
function core.SafeField(object,field) if not core.IsUsableObject(object) then return false end return pcall(function() return object[field] end) end
function core:RunProtected(_, _, callback) callback() end
assert(loadfile("WhatevrTooltipID.lua"))("WhatevrOCD", core)
module:OnEnable()

local function Tooltip()
  local tooltip = { lines=0, shown=false, visible=true, hooks={}, rebuilds=0 }
  function tooltip:IsForbidden() return false end
  function tooltip:HasScript() return true end
  function tooltip:HookScript(event, callback) self.hooks[event] = callback end
  function tooltip:AddDoubleLine()
    self.lines = self.lines + 1
    local function Text()
      return {visible=true,Show=function(self) self.visible=true end,Hide=function(self) self.visible=false end}
    end
    self["TextLeft"..self.lines],self["TextRight"..self.lines]=Text(),Text()
  end
  function tooltip:NumLines() return self.lines end
  function tooltip:Show() self.shown = true end
  function tooltip:IsShown() return self.visible end
  function tooltip:SetData(tooltipType, data)
    if self.hooks.OnTooltipCleared then self.hooks.OnTooltipCleared(self) end
    self.tooltipType, self.data = tooltipType, data
    self.lines = tooltipType == Enum.TooltipDataType.UnitAura and C_CVar and nativeValue == "1" and 1 or 0
    callbacks[tooltipType](self, data)
  end
  function tooltip:RebuildFromTooltipInfo()
    self.rebuilds = self.rebuilds + 1
    if self.data then self:SetData(self.tooltipType, self.data) end
  end
  return tooltip
end

local normal = Tooltip()
normal:SetData(Enum.TooltipDataType.Item, { id=123, dataInstanceID=1 })
Check(normal.lines == 0 and nativeValue == "0", "IDs must remain hidden without Shift")
local function Shift(value, key)
  shiftHeld = value
  eventFrame.callback(eventFrame, "MODIFIER_STATE_CHANGED", key or "LSHIFT")
end
Shift(true)
Check(normal.lines == 1 and not normal.shown, "Tooltip ID must add an item ID without recursively showing the tooltip")
callbacks[Enum.TooltipDataType.Item](normal, { id=123, dataInstanceID=1 })
Check(normal.lines == 1, "Tooltip ID must not duplicate an already processed ID")
Check(nativeValue == "1", "Holding Shift must enable Blizzard's native aura IDs")
local rebuilds = normal.rebuilds
Shift(true, "RSHIFT")
Check(normal.rebuilds == rebuilds, "Pressing the second Shift must not rebuild when Shift was already held")
Shift(false)
Check(normal.lines == 0 and nativeValue == "0", "Releasing Shift must remove the visible ID and disable native aura IDs")
Shift(true)
Check(normal.lines == 1, "Pressing Shift again must restore exactly one ID")

-- ShoppingTooltipTemplate clears handler state when lines are cleared. A generic
-- rebuild sets append=false, clears that state, then inserts into a nil infoList.
local shopping, paired = Tooltip(), Tooltip()
local function Shopping(tooltip, id)
  tooltip.CompareHeader={}
  tooltip.data={id=id,dataInstanceID=id}
  function tooltip:ClearLines()
    self.infoList=nil;self.lines=0;self.headerVisible=false;self.deltas=nil
    if self.hooks.OnTooltipCleared then self.hooks.OnTooltipCleared(self) end
  end
  function tooltip:ProcessInfo(info)
    if not info.append then self.infoList={};self:ClearLines()
    elseif not self.infoList then self.infoList={} end
    table.insert(self.infoList,info)
    callbacks[Enum.TooltipDataType.Item](self,info.tooltipData)
  end
  function tooltip:RebuildFromTooltipInfo()
    self.rebuilds=self.rebuilds+1
    self:ProcessInfo({tooltipData=self.data,append=false})
  end
end
Shopping(shopping,211016);Shopping(paired,211017)
local comparisonItem,anchor={},{}
local comparisonRefreshes=0
TooltipComparisonManager={tooltip=normal,comparisonItem=comparisonItem,anchorFrame=anchor}
function TooltipComparisonManager:CompareItem(item,owner,frame)
  Check(item==comparisonItem and owner==normal and frame==anchor,"comparison ownership and anchor must be preserved")
  comparisonRefreshes=comparisonRefreshes+1
  for _,tooltip in ipairs({shopping,paired}) do
    tooltip:ClearLines();tooltip.headerVisible=true
    tooltip:ProcessInfo({tooltipData=tooltip.data,append=true})
    tooltip.deltas="native comparison deltas"
  end
end
TooltipComparisonManager:CompareItem(comparisonItem,normal,anchor)
comparisonRefreshes=0
Shift(false)
Check(comparisonRefreshes==1 and shopping.lines==0 and paired.lines==0,"releasing Shift must refresh both comparison windows through their owner")
Shift(true)
Check(comparisonRefreshes==2 and shopping.lines==1 and paired.lines==1,"holding Shift must restore one ID in each comparison window")
Check(shopping.rebuilds==0 and paired.rebuilds==0,"comparison windows must never enter the unsafe generic rebuild")
Check(shopping.headerVisible and paired.headerVisible and shopping.deltas and paired.deltas,"comparison refresh must retain native headers and deltas")
normal.visible=false
Shift(false)
Check(comparisonRefreshes==2,"a hidden comparison owner must not be refreshed or shown again")
normal.visible=true
Shift(true)

local forbidden = Tooltip()
function forbidden:IsForbidden() error("protected object") end
Check(pcall(callbacks[Enum.TooltipDataType.Item], forbidden, { id=123 }), "a protected tooltip check must not escape as an error")
Check(forbidden.lines == 0, "an unreadable tooltip must be skipped")

local broken = Tooltip()
function broken:AddDoubleLine() error("changed tooltip implementation") end
Check(pcall(callbacks[Enum.TooltipDataType.Item], broken, { id=456 }), "a tooltip mutation failure must be contained")
Check(broken.__WhatevrTooltipIDState.id == nil, "a failed tooltip mutation must remain retryable")

local secretData = { secret=true }
Check(pcall(callbacks[Enum.TooltipDataType.Item], Tooltip(), secretData), "secret tooltip data must be skipped safely")

local aura = Tooltip()
aura:SetData(Enum.TooltipDataType.UnitAura, { spellId=789, dataInstanceID=2 })
Check(aura.lines == 1, "Native aura IDs must not get a duplicate addon line")
Shift(false)
Check(aura.lines == 0, "Releasing Shift must rebuild an open aura tooltip too")
Shift(true)
Check(aura.lines == 1, "Holding Shift must restore the native aura ID")
module:OnDisable()
Check(normal.lines == 0 and aura.lines == 0 and nativeValue == "0", "Disabling must remove our IDs and restore the original aura setting")
Check(shopping.lines==0 and paired.lines==0,"disabling must also remove comparison IDs without a generic rebuild")
Check(not eventFrame.events.MODIFIER_STATE_CHANGED, "Disabled module must stop listening for modifier changes")

-- Preserve the user's pre-existing native aura ID preference on disable/logout.
nativeValue = "1"
shiftHeld = false
module:OnEnable()
Check(nativeValue == "0", "Enabled module must gate even an originally enabled aura setting behind Shift")
module:OnDisable()
Check(nativeValue == "1", "Disabling must restore an originally enabled aura ID setting")
module:OnEnable()
eventFrame.callback(eventFrame, "PLAYER_LOGOUT")
Check(nativeValue == "1" and not WhatevrOCDDB.tooltipID.nativeAuraManaged, "Logout must restore the original aura ID setting")
module:OnDisable()

-- If the native CVar is unavailable, readable aura IDs use the same Shift gate.
C_CVar = nil
module:OnEnable()
aura:SetData(Enum.TooltipDataType.UnitAura, { spellId=789, dataInstanceID=3 })
Check(aura.lines == 0, "Fallback aura IDs must stay hidden without Shift")
Shift(true)
Check(aura.lines == 1, "Fallback aura IDs must appear while Shift is held")
Shift(false)
Check(aura.lines == 0, "Fallback aura IDs must disappear on release")
module:OnDisable()

-- Unit tooltip replay can send secret line-unit arguments through tainted
-- Blizzard rules. Even a readable GetUnit result is not permission to replay it.
C_CVar=nil
local combat=false
InCombatLockdown=function() return combat end
module:OnEnable()
local npc=Tooltip()
function npc:GetUnit() return "NPC","mouseover" end
local replayFailures=0
function npc:RebuildFromTooltipInfo() replayFailures=replayFailures+1;error("secret unit reached UnitPlayerControlled") end
shiftHeld=false
npc:SetData(Enum.TooltipDataType.Unit,{guid="Creature-0-0-0-0-1234-0000000000",dataInstanceID=50})
local nativeRow={text="native unit information"};npc.nativeRow=nativeRow
Shift(true)
Check(npc.lines==1 and npc.TextRight1.visible and replayFailures==0,"NPC IDs must appear without replaying native unit data")
Shift(false)
Check(not npc.TextLeft1.visible and not npc.TextRight1.visible and npc.nativeRow==nativeRow,
  "releasing Shift must hide only our unit ID row")
Shift(true)
Check(npc.lines==1 and npc.TextRight1.visible,"repeated Shift presses must reuse the existing ID row")
local secret={secret=true}
function npc:GetUnit() return secret,secret end
Shift(false);Shift(true)
Check(replayFailures==0 and npc.lines==1,"secret unit tokens must never enter a tooltip rebuild")
-- GameTooltip can be visible without ever reaching our data callback.
local restricted=Tooltip()
function restricted:GetUnit() return secret,secret end
function restricted:RebuildFromTooltipInfo() replayFailures=replayFailures+1 end
GameTooltip=restricted
Shift(false);Shift(true)
Check(replayFailures==0,"untracked restricted GameTooltip must also be left to Blizzard")
local itemRebuilds=normal.rebuilds
local compareRebuilds=comparisonRefreshes
combat=true
Shift(false);Shift(true)
Check(normal.rebuilds==itemRebuilds and comparisonRefreshes==compareRebuilds,
  "combat must not force replay of item or comparison tooltip data either")
combat=false
module:OnDisable()
Check(not npc.TextRight1.visible and replayFailures==0,"disabling must hide our unit IDs without replay")
GameTooltip=nil

print("WhatevrTooltipID tests passed")
