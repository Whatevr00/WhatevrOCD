local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

WhatevrOCDDB = {}
Enum = { AuctionStatus={ Sold=1 } }
C_AddOns = { IsAddOnLoaded=function() return true end }
C_AuctionHouse = {
  HasFullOwnedAuctionResults=function() return true end,
  GetOwnedAuctions=function() return {} end,
}
GetMoneyString = function(value) return tostring(value) end

local eventFrame = { events={} }
function eventFrame:RegisterEvent(event) self.events[event] = true end
function eventFrame:UnregisterEvent(event) self.events[event] = nil end
function eventFrame:UnregisterAllEvents() for event in pairs(self.events) do self.events[event] = nil end end
function eventFrame:SetScript(_, callback) self.callback = callback end

local auctionsFrame = { shown=true }
function auctionsFrame:IsShown() return self.shown end
function auctionsFrame:HookScript(_, callback) self.onShow = callback end
auctionsFrame.CancelAuctionButton = {}
AuctionHouseFrame = { AuctionsFrame=auctionsFrame }

local candidates = {}
local createdEventFrame = false
CreateFrame = function(_, _, parent)
  if not createdEventFrame and parent == nil then
    createdEventFrame = true
    return eventFrame
  end
  local candidate = { shown=false }
  candidates[#candidates + 1] = candidate
  function candidate:SetSize()
    if #candidates == 1 then error("simulated construction failure") end
  end
  function candidate:SetPoint() end
  function candidate:Show() self.shown = true end
  function candidate:Hide() self.shown = false end
  function candidate:CreateFontString()
    local text = {}
    for _, method in ipairs({ "SetAllPoints", "SetJustifyH", "SetJustifyV" }) do text[method] = function() end end
    function text:SetText(value) self.value = value end
    return text
  end
  return candidate
end

local module
local core = {
  RegisterDatabaseRootKey=function() end,
  RegisterGeneralSetting=function() end,
  PruneDatabaseTable=function(_, database, allowed)
    for key in pairs(database) do if not allowed[key] then database[key] = nil end end
  end,
  RegisterModule=function(_, _, value) module = value end,
}
function core:RunProtected(_, _, callback) return pcall(callback) end
function core.SafeCallValues(callback, ...)
  local succeeded, a, b, c, d, e, f, g, h = core.SafeCall(callback, ...)
  if succeeded then return a, b, c, d, e, f, g, h end
end
function core.SafeFieldValue(object, field)
  local succeeded, result = core.SafeField(object, field)
  if succeeded then return result end
end
function core.SafeField(value,key) if type(value)~="table" then return false end return pcall(function() return value[key] end) end

assert(loadfile("WhatevrAuctionHouse.lua"))("WhatevrOCD", core)
Check(pcall(function() module:OnEnable() end), "a totals-frame construction failure must not abort module startup")
Check(#candidates == 1 and not candidates[1].Text, "a partially constructed frame must not be treated as ready")
eventFrame.callback(eventFrame, "AUCTION_HOUSE_SHOW")
Check(#candidates == 2 and candidates[2] ~= candidates[1] and candidates[2].shown,
  "a later Auction House event must retry with a fresh frame and publish it only after setup")
Check(candidates[2].Text.value == "Sold: 0\nListed: 0", "the recovered totals frame must render normally")

print("WhatevrAuctionHouse tests passed")
