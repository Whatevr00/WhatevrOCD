local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local events,tasks={},{}
local enabled=true
local domains={active=true}
function domains:IsEnabled(_,key) return self.active and enabled and key=="fillDeleteConfirmation" end
local function Widget()
  local w={shown=true,enabled=false,height=100,text="",hooks={},typed=0,clicks=0}
  function w:IsShown() return self.shown end
  function w:SetShown(value) if value then self:Show() else self:Hide() end end
  function w:Show() self.shown=true end
  function w:Hide() self.shown=false; if self.hooks.OnHide then self.hooks.OnHide(self) end end
  function w:HookScript(key,fn) self.hooks[key]=fn end
  function w:GetHeight() return self.height end
  function w:SetHeight(value) self.height=value end
  function w:GetText() return self.text end
  function w:SetText(value) self.text=value;self.typed=self.typed+1 end
  function w:ClearFocus() self.focused=false end
  function w:IsEnabled() return self.enabled end
  function w:SetEnabled(value) self.enabled=value end
  function w:Enable() self.enabled=true end
  function w:Click() self.clicks=self.clicks+1 end
  return w
end
CreateFrame=function()
  function events:SetScript(_,fn) self.callback=fn end
  function events:RegisterEvent(key) self.event=key end
  function events:UnregisterAllEvents() self.event=nil end
  return events
end
local core={FeatureDomains=domains}
function core.SafeCallValues(fn,...) if type(fn)=="function" then return fn(...) end end
function core.SafeMethod(object,key,...) if object and type(object[key])=="function" then return true,object[key](object,...) end return false end
function core.SafeFieldValue(object,key) return object and object[key] end
function core:Defer(key,_,fn) tasks[key]=fn end
function core:CancelDeferredOwner() tasks={} end
function core:RunProtected(_,_,fn) fn() end
local function Flush() local work=tasks;tasks={};for _,fn in pairs(work) do fn() end end
local link="|cffa335ee|Hitem:123|h[Important Item]|h|r"
GetCursorInfo=function() return "item",123,link end
DELETE_GOOD_ITEM="Destroy %s?\n\nType DELETE (exactly) to confirm."
DELETE_GOOD_QUEST_ITEM="Destroy quest item %s?\n\nType DELETE (exactly) to confirm."
local enter=function() end
local leave=function() end
local originalEnter=function() end
StaticPopupDialogs={
  DELETE_GOOD_ITEM={OnHyperlinkEnter=enter,OnHyperlinkLeave=leave},
  DELETE_ITEM={OnHyperlinkEnter=originalEnter},DELETE_QUEST_ITEM={},DELETE_GOOD_QUEST_ITEM={},
}
local popup
StaticPopup_FindVisible=function(which) if popup and popup.which==which and popup.shown then return popup end end
local function Popup(which)
  local p=Widget();p.which=which;p.Text=Widget();p.edit=Widget();p.button=Widget()
  p.Text.text=which:find("GOOD",1,true) and "Destroy Important Item?\n\nType DELETE (exactly) to confirm." or "Destroy Important Item?"
  p.edit.shown=which:find("GOOD",1,true)~=nil
  p.button.enabled=not p.edit.shown
  function p:GetEditBox() return self.edit end
  function p:GetButton1() return self.button end
  return p
end
assert(loadfile("WhatevrEasyDestroy.lua"))("WhatevrOCD",core)
local destroy=core.EasyDestroy
destroy:Apply()
assert(events.event=="DELETE_ITEM_CONFIRM" and StaticPopupDialogs.DELETE_ITEM.OnHyperlinkEnter==enter,"easy destroy must add native hyperlink handlers")
popup=Popup("DELETE_GOOD_ITEM")
local oldText=popup.Text.text
destroy:HandlePopup(popup.which);Flush()
assert(not popup.edit.shown and popup.button.enabled,"valuable-item dialog must hide the input and enable manual confirmation")
assert(popup.edit.typed==0 and popup.button.clicks==0,"easy destroy must never fill DELETE or click the confirm button")
assert(popup.Text.text:find(link,1,true) and not popup.Text.text:find("Type DELETE",1,true),"localized typing instruction must be replaced by the item link")
assert(popup.height==140)
destroy:HandlePopup(popup.which);Flush();assert(popup.height==140,"duplicate callbacks must not grow the dialog")
popup:Hide()
assert(popup.Text.text==oldText and popup.height==100 and popup.edit.shown and not popup.button.enabled,"hiding must restore shared popup controls")
for _,which in ipairs({"DELETE_ITEM","DELETE_QUEST_ITEM","DELETE_GOOD_QUEST_ITEM"}) do
  popup=Popup(which);events.callback();Flush()
  assert(popup.Text.text:find(link,1,true) and popup.button.enabled and not popup.edit.shown,"every destruction dialog must receive the easy-destroy layout")
  popup:Hide()
end
popup=Popup("DELETE_GOOD_ITEM");destroy:HandlePopup(popup.which);enabled=false;Flush()
assert(popup.edit.shown and not popup.button.enabled,"disabling before deferred work must preserve the native dialog")
enabled=true;destroy:HandlePopup(popup.which);Flush();enabled=false;destroy:Apply()
assert(popup.edit.shown and not popup.button.enabled and popup.height==100,"disabling while open must restore typing and button state")
assert(StaticPopupDialogs.DELETE_ITEM.OnHyperlinkEnter==originalEnter and not events.event,"disable must restore hyperlink configuration and remove the listener")
enabled=true;destroy:Apply();Flush();popup:Hide()
popup=Popup("DELETE_GOOD_ITEM");destroy:HandlePopup(popup.which)
local replaced=popup;popup=Popup("DELETE_GOOD_ITEM");Flush()
assert(replaced.edit.shown and popup.edit.shown,"pending work must not modify a replacement popup")
popup.Text.text="Destroy "..link.."?\n\nType DELETE (exactly) to confirm."
destroy:HandlePopup(popup.which);Flush();assert(popup.height==100,"existing item links must not be duplicated")
domains.active=false;destroy:Disable()
assert(popup.edit.shown and not popup.button.enabled and not next(tasks),"module shutdown must restore open controls and cancel pending work")
domains.active=true;destroy:Apply();popup:Hide()
GetCursorInfo=function() return "battlepet",123,"pet-link" end
LinkUtil={ExtractLink=function() return "battlepet","123:25:3","Pet Name" end}
BAG_ITEM_QUALITY_COLORS={[3]={WrapTextInColorCode=function(_,text) return "|cff0070dd"..text.."|r" end}}
LEVEL="Level"
popup=Popup("DELETE_ITEM");destroy:HandlePopup(popup.which);Flush()
assert(popup.Text.text:find("Pet Name (Level 25)",1,true) and popup.button.clicks==0,"caged pets must retain LTP's colored name and level display")
destroy:Disable()
print("Easy item destroy tests passed")
