-- WhatevrAuctionHouse.lua

local _, core = ...
core:RegisterDatabaseRootKey("account", "auctionHouse")
local db
local totalsFrame
local auctionsFrame
local uiAttached = false
local totalsFrameReady = false
local auctionHookInstalled = false
local UpdateTotals, SafeUpdateTotals
local runtimeEnabled = false
local events = CreateFrame("Frame")
local IsSecretValue = issecretvalue or function() return false end
local TryField = assert(core.SafeField, "WhatevrOCD safe field helper must load first")

local function SafeField(value, key)
  local succeeded,result=TryField(value,key)
  return succeeded and result or nil
end

local function SafeNumber(value)
  if value == nil or IsSecretValue(value) then return nil end
  local succeeded, result = pcall(tonumber, value)
  return succeeded and result or nil
end

local function EnsureDatabase()
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.auctionHouse = type(WhatevrOCDDB.auctionHouse) == "table" and WhatevrOCDDB.auctionHouse or {}
  db = WhatevrOCDDB.auctionHouse
  if type(db.showOwnedAuctionTotals) ~= "boolean" then db.showOwnedAuctionTotals = true end
  core:PruneDatabaseTable(db, { showOwnedAuctionTotals=true })
end
local function GetDatabase() if not db then EnsureDatabase() end; return db end

local function CreateTotalsFrame()
  if totalsFrameReady then return totalsFrame end
  auctionsFrame = AuctionHouseFrame and AuctionHouseFrame.AuctionsFrame
  local anchor = auctionsFrame and auctionsFrame.CancelAuctionButton
  if not anchor then return nil end
  local candidate = CreateFrame("Frame", nil, anchor)
  local succeeded, message = pcall(function()
    candidate:SetSize(210, 32)
    candidate:SetPoint("RIGHT", anchor, "LEFT", -10, 0)
    candidate.Text = candidate:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    candidate.Text:SetAllPoints()
    candidate.Text:SetJustifyH("RIGHT")
    candidate.Text:SetJustifyV("MIDDLE")
  end)
  if not succeeded then
    if candidate and type(candidate.Hide) == "function" then pcall(candidate.Hide, candidate) end
    error(message, 0)
  end
  totalsFrame = candidate
  totalsFrameReady = true
  return totalsFrame
end

local function AttachAuctionHouseUI()
  if uiAttached then return true end
  local succeeded, attached = core:RunProtected("auctionHouse.attachment", "Auction House attachment", function()
    auctionsFrame = AuctionHouseFrame and AuctionHouseFrame.AuctionsFrame
    if not auctionsFrame or not CreateTotalsFrame() then return false end
    if not auctionHookInstalled then
      auctionHookInstalled = pcall(auctionsFrame.HookScript, auctionsFrame, "OnShow", function() SafeUpdateTotals() end)
    end
    uiAttached = totalsFrameReady and auctionHookInstalled
    return uiAttached
  end)
  return succeeded and attached == true
end

local function CalculateTotals()
  if not C_AuctionHouse or type(C_AuctionHouse.GetOwnedAuctions) ~= "function" then return nil end
  local succeeded, auctions = pcall(C_AuctionHouse.GetOwnedAuctions)
  if not succeeded or type(auctions) ~= "table" or IsSecretValue(auctions) then return nil end
  local sold, listed = 0, 0
  for _, auction in ipairs(auctions) do
    local amount = SafeNumber(SafeField(auction, "buyoutAmount")) or 0
    local quantity = SafeNumber(SafeField(auction, "quantity")) or 0
    local status = SafeField(auction, "status")
    if status == Enum.AuctionStatus.Sold then
      sold = sold + amount
    else
      listed = listed + amount * quantity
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
  if C_AuctionHouse.HasFullOwnedAuctionResults then
    local succeeded, complete = pcall(C_AuctionHouse.HasFullOwnedAuctionResults)
    if not succeeded or IsSecretValue(complete) then totalsFrame.Text:SetText("Auction totals unavailable"); return end
    if not complete then totalsFrame.Text:SetText("Loading auction totals…"); return end
  end
  local sold, listed = CalculateTotals()
  if sold == nil then totalsFrame.Text:SetText("Auction totals unavailable"); return end
  totalsFrame.Text:SetText(("Sold: %s\nListed: %s"):format(GetMoneyString(sold, true), GetMoneyString(listed, true)))
end

SafeUpdateTotals = function()
  local succeeded = core:RunProtected("auctionHouse.totals", "Auction House totals", UpdateTotals)
  if succeeded then return true end
  if totalsFrame and totalsFrame.Text then pcall(totalsFrame.Text.SetText, totalsFrame.Text, "Auction totals unavailable") end
  return false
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
  core:RunProtected("auctionHouse.event." .. tostring(event),"Auction House event '" .. tostring(event) .. "'",function()
    if not runtimeEnabled or not GetDatabase().showOwnedAuctionTotals then return end
    if event == "ADDON_LOADED" then
      if loadedAddon ~= "Blizzard_AuctionHouseUI" then return end
      self:UnregisterEvent("ADDON_LOADED")
      AttachAuctionHouseUI()
    elseif event == "AUCTION_HOUSE_SHOW" then
      AttachAuctionHouseUI()
      SafeUpdateTotals()
    elseif auctionsFrame and auctionsFrame:IsShown() then
      SafeUpdateTotals()
    end
  end)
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
    SafeUpdateTotals()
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
