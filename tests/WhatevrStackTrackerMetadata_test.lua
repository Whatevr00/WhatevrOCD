local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value, message) if not value then error(message, 2) end end
SlashCmdList = {}
issecretvalue = function(value) return type(value)=="table" and value.secret==true end
C_Timer = { After=function() end }
CreateFrame = function() return { RegisterEvent=function() end, SetScript=function() end } end
local core = {}
assert(loadfile("WhatevrOCD.lua"))("WhatevrOCD", core)
local instantReads, iconReads = 0, 0
C_Item = {
  GetItemInfo=function(id) return "Tracked", "item:" .. id, 3, nil, nil, nil, nil, nil, "", 987 end,
  GetItemInfoInstant=function(id) instantReads = instantReads + 1; return id, nil, nil, "", 456 end,
  GetItemIconByID=function() iconReads = iconReads + 1; return 123 end,
  GetItemCount=function() return 7 end,
}
WhatevrOCDDB = { stackTracker={ trackedItemID=100, buttonPos={point="CENTER",relativePoint="CENTER",x=1,y=2} } }
assert(loadfile("WhatevrStackTracker.lua"))("WhatevrOCD", core)
core.StackTracker:Initialize()
local id, name, link, quality, icon, count = core.StackTracker:GetTrackedItemInfo()
Check(id == 100 and name == "Tracked" and link == "item:100" and quality == 3 and icon == 987 and count == 7,
  "tracker metadata must retain the tenth GetItemInfo result through the safe-call boundary")
Check(instantReads == 0 and iconReads == 0, "resolved metadata must not perform redundant icon API lookups")
local position = WhatevrOCDDB.stackTracker.buttonPos
for _ = 1, 20 do core.StackTracker:GetCountScope(); core.StackTracker:GetShowButton() end
Check(WhatevrOCDDB.stackTracker.buttonPos == position, "reading tracker settings must not allocate a new saved position table")
local function FreshTracker()
  local candidate = {}
  assert(loadfile("WhatevrOCD.lua"))("WhatevrOCD", candidate)
  WhatevrOCDDB = {stackTracker={trackedItemID=100}}
  assert(loadfile("WhatevrStackTracker.lua"))("WhatevrOCD", candidate)
  candidate.StackTracker:Initialize()
  return candidate.StackTracker
end
C_Item.GetItemInfo = function() error("protected metadata") end
local fallbackTracker = FreshTracker()
local _, fallbackName, _, _, fallbackIcon = fallbackTracker:GetTrackedItemInfo()
Check(fallbackName == nil and fallbackIcon == 456, "a failed metadata read must use its icon fallback without exposing an error as the item name")
C_Item.GetItemInfo = function() return "Protected", "item:100", 3, nil,nil,nil,nil,nil,nil,{secret=true} end
fallbackTracker = FreshTracker()
local _, _, _, _, secretFallbackIcon = fallbackTracker:GetTrackedItemInfo()
Check(secretFallbackIcon == 456, "the tenth metadata result must be secret-checked before using it as an icon")
C_Item.GetItemInfo, C_Item.GetItemInfoInstant, C_Item.GetItemIconByID = nil, nil, nil
local unavailableTracker = FreshTracker()
local _, _, _, _, unavailableIcon, _, failed = unavailableTracker:GetTrackedItemInfo()
Check(unavailableIcon == nil and failed, "missing item APIs must leave an explicit failed metadata state")
print("WhatevrStackTrackerMetadata tests passed")
