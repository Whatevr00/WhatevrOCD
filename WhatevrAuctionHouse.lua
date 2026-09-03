-- WhatevrAuctionHouse.lua

local _, core = ...
core:RegisterDatabaseRootKey("account", "auctionHouse")
local db
local totalsFrame
local auctionsFrame
local uiAttached = false
local UpdateTotals
local runtimeEnabled = false
local events = CreateFrame("Frame")

local function EnsureDatabase()
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.auctionHouse = type(WhatevrOCDDB.auctionHouse) == "table" and WhatevrOCDDB.auctionHouse or {}
  db = WhatevrOCDDB.auctionHouse
  if type(db.showOwnedAuctionTotals) ~= "boolean" then db.showOwnedAuctionTotals = true end
  core:PruneDatabaseTable(db, { showOwnedAuctionTotals=true })
end
local function GetDatabase() if not db then EnsureDatabase() end; return db end

local function CreateTotalsFrame()
  if totalsFrame then return totalsFrame end
  auctionsFrame = AuctionHouseFrame and AuctionHouseFrame.AuctionsFrame
  local anchor = auctionsFrame and auctionsFrame.CancelAuctionButton
  if not anchor then return nil end
  totalsFrame = CreateFrame("Frame", "WhatevrOCD_AuctionTotals", anchor)
  totalsFrame:SetSize(210, 32)
  totalsFrame:SetPoint("RIGHT", anchor, "LEFT", -10, 0)
  totalsFrame.Text = totalsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  totalsFrame.Text:SetAllPoints()
  totalsFrame.Text:SetJustifyH("RIGHT")
  totalsFrame.Text:SetJustifyV("MIDDLE")
  return totalsFrame
end

local function AttachAuctionHouseUI()
  if uiAttached then return true end
  auctionsFrame = AuctionHouseFrame and AuctionHouseFrame.AuctionsFrame
  if not auctionsFrame or not CreateTotalsFrame() then return false end
  auctionsFrame:HookScript("OnShow", function() UpdateTotals() end)
  uiAttached = true
  return true
end

local function CalculateTotals()
  local sold, listed = 0, 0
  for _, auction in ipairs(C_AuctionHouse.GetOwnedAuctions() or {}) do
    local amount = tonumber(auction.buyoutAmount) or 0
    if auction.status == Enum.AuctionStatus.Sold then
      sold = sold + amount
    else
      listed = listed + amount * (tonumber(auction.quantity) or 0)
    end
  end
  return sold, listed
end

UpdateTotals = function()
  if not runtimeEnabled or not GetDatabase().showOwnedAuctionTotals then
    if totalsFrame then totalsFrame:Hide() end
    return
  end
  if not AttachAuctionHouseUI() then return end
  totalsFrame:Show()
  if not auctionsFrame:IsShown() then return end
  if C_AuctionHouse.HasFullOwnedAuctionResults
    and not C_AuctionHouse.HasFullOwnedAuctionResults() then
    totalsFrame.Text:SetText("Loading auction totals…")
    return
  end
  local sold, listed = CalculateTotals()
  totalsFrame.Text:SetText(("Sold: %s\nListed: %s"):format(GetMoneyString(sold, true), GetMoneyString(listed, true)))
end

local function RefreshEvents()
  events:UnregisterAllEvents()
  if not runtimeEnabled or not GetDatabase().showOwnedAuctionTotals then return end
  events:RegisterEvent("AUCTION_HOUSE_SHOW")
  events:RegisterEvent("OWNED_AUCTIONS_UPDATED")
  if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Blizzard_AuctionHouseUI") then
    AttachAuctionHouseUI()
  else
    events:RegisterEvent("ADDON_LOADED")
  end
end

events:SetScript("OnEvent", function(self, event, loadedAddon)
  if not runtimeEnabled or not GetDatabase().showOwnedAuctionTotals then return end
  if event == "ADDON_LOADED" then
    if loadedAddon ~= "Blizzard_AuctionHouseUI" then return end
    self:UnregisterEvent("ADDON_LOADED")
    AttachAuctionHouseUI()
  elseif event == "AUCTION_HOUSE_SHOW" then
    AttachAuctionHouseUI()
    UpdateTotals()
  elseif auctionsFrame and auctionsFrame:IsShown() then
    UpdateTotals()
  end
end)

core:RegisterGeneralSetting({
  id = "WHATEVROCD_AUCTION_SHOW_OWNED_TOTALS",
  label = "Show Sold and Listed Totals",
  tooltip = "Shows formatted sold and currently listed auction values on the Auctions page.",
  section = "Auction House",
  default = true,
  settingsCategory = "blizzardUI",
  settingsSection = "Auction House",
  get = function() return GetDatabase().showOwnedAuctionTotals == true end,
  set = function(value)
    GetDatabase().showOwnedAuctionTotals = value == true
    RefreshEvents()
    UpdateTotals()
  end,
})

local module = { id="auctionHouse", name="Auction House", defaultEnabled=true, showInModules=false }
function module:OnEnable()
  EnsureDatabase()
  runtimeEnabled = true
  RefreshEvents()
end
function module:OnDisable()
  runtimeEnabled = false
  events:UnregisterAllEvents()
  if totalsFrame then totalsFrame:Hide() end
end
core:RegisterModule(module.id, module)
