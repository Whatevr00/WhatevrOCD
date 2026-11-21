-- Modified right-click behavior, Auction House controls, quiz answers, quests, and friend notes.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrRightClickModifier.lua
-- Gate modified right-click behavior through the configured feature state.

local _, core = ...
core:RegisterDatabaseRootKey("account", "rightClickModifier")

local MODE_ALWAYS = "always"
local MODE_DEBOUNCED = "debounced"
local MODE_NEVER = "never"
local VALID_MODES = { [MODE_ALWAYS]=true, [MODE_DEBOUNCED]=true, [MODE_NEVER]=true }
local DB_KEYS = { enabled=true, inCombat=true, outOfCombat=true, debounceSeconds=true }
local db
local hookInstalled = false
local runtimeEnabled = false

local function EnsureDatabase()
  WhatevrOCDDB = WhatevrOCDDB or {}
  if type(WhatevrOCDDB.rightClickModifier) ~= "table" then WhatevrOCDDB.rightClickModifier = {} end
  db = WhatevrOCDDB.rightClickModifier
  if type(db.enabled) ~= "boolean" then db.enabled = true end
  db.inCombat = VALID_MODES[db.inCombat] and db.inCombat or MODE_DEBOUNCED
  db.outOfCombat = VALID_MODES[db.outOfCombat] and db.outOfCombat or MODE_NEVER
  db.debounceSeconds = math.max(0, math.min(2, tonumber(db.debounceSeconds) or 0.2))
  core:PruneDatabaseTable(db, DB_KEYS)
end
local function GetDatabase() if not db then EnsureDatabase() end; return db end

local lastStopTime = 0
local function ShouldStopMouselook(mode, currentTime)
  if mode == MODE_ALWAYS then return true end
  if mode == MODE_DEBOUNCED then
    return currentTime - lastStopTime > db.debounceSeconds
  end
  return false
end

local function HandleWorldMouseUp(_, button)
  if button ~= "RightButton" or not runtimeEnabled or not db.enabled or not IsMouselooking() then return end
  local mode = UnitAffectingCombat("player") and db.inCombat or db.outOfCombat
  local currentTime = GetTime()
  if ShouldStopMouselook(mode, currentTime) then
    lastStopTime = currentTime
    MouselookStop()
  end
end

local function EnsureHook()
  if hookInstalled then return true end
  if not WorldFrame or type(WorldFrame.HookScript) ~= "function" then return false end
  hookInstalled = pcall(WorldFrame.HookScript, WorldFrame, "OnMouseUp", function(...)
    local arguments = { n=select("#", ...), ... }
    core:RunProtected("rightClickModifier.mouseUp", "Right Click Modifier mouse callback", function()
      HandleWorldMouseUp(unpack(arguments, 1, arguments.n))
    end)
  end)
  return hookInstalled
end

core:RegisterGeneralSetting({
  id = "WHATEVROCD_FEATURE_RIGHTCLICKMODIFIER",
  label = "Right Click Modifier",
  tooltip = "Adjusts right-click mouselook behavior.",
  default = true,
  order = 60,
  settingsCategory = "blizzardUI",
  settingsSection = "Mouse and Camera",
  get = function() return GetDatabase().enabled end,
  set = function(value)
    GetDatabase().enabled = value == true
    if runtimeEnabled and db.enabled then EnsureHook() end
  end,
})

local module = { id="rightClickModifier", name="Right Click Modifier", defaultEnabled=true, showInModules=false }
function module:OnEnable()
  EnsureDatabase()
  runtimeEnabled = true
  if db.enabled then EnsureHook() end
end
function module:OnDisable() runtimeEnabled = false end
core:RegisterModule(module.id, module)
-- END FEATURE: WhatevrRightClickModifier.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAuctionHouse.lua
-- Manage Auction House tab, filter, and item-level display preferences.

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

local SafeField = assert(core.SafeFieldValue, "WhatevrOCD safe value helpers must load first")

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
-- END FEATURE: WhatevrAuctionHouse.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAnniversaryQuiz.lua
local _, core = ...
local SafeCall = assert(core.SafeCallValues, "WhatevrOCD safe value helpers must load first")
local SafeField = assert(core.SafeFieldValue, "WhatevrOCD safe value helpers must load first")
local Quiz = {}
core.AnniversaryQuiz = Quiz

local HISTORIANS = { [110034]=true, [110035]=true } -- Historian NPCs: Llore and Ju'pa.
-- Recognized answer IDs adapted from A Time to Reflect Solver v1.0.5
-- (Wago revision 6): https://wago.io/CNuQmnmvt/6
-- Match option IDs so question language and option order do not affect selection.
-- Exclude the source's unresolved ID 0.
local ANSWERS = {
  [111284] = true, -- Answer: Blackrock
  [46229] = true, -- Answer: Loque'nahak
  [46219] = true, -- Answer: Right eye; left arm
  [111336] = true, -- Answer: Pelagos
  [46036] = true, -- Answer: A Luckydo
  [111342] = true, -- Answer: Ysera
  [111327] = true, -- Answer: The Helm of Domination
  [111290] = true, -- Answer: Prophet Velen
  [111340] = true, -- Answer: Rogue
  [111323] = true, -- Answer: The Fourth War
  [111330] = true, -- Answer: Ritual of absolution
  [111351] = true, -- Answer: Malygos
  [111346] = true, -- Answer: Majordomo Selistra
  [111311] = true, -- Answer: Magni Bronzebeard
  [111320] = true, -- Answer: Vulpera
  [111308] = true, -- Answer: Fruit of the Arcan'dor
  [111300] = true, -- Answer: Silithus
  [111314] = true, -- Answer: Xal'atath
  [111302] = true, -- Answer: Lion's Rest.
  [111287] = true, -- Answer: Kairozdormu
  [111295] = true, -- Answer: Argus
  [46026] = true, -- Answer: Nefarian
  [46206] = true, -- Answer: Auberdine
  [42185] = true, -- Answer: K'aresh
  [46094] = true, -- Answer: Devilsaur
  [111278] = true, -- Answer: The blood of Mannoroth
  [111355] = true, -- Answer: Khan
  [45687] = true, -- Answer: Jiang
  [46212] = true, -- Answer: You breathe fire.
  [46019] = true, -- Answer: Blood Elves.
  [46101] = true, -- Answer: Thandol Span.
  [42214] = true, -- Answer: Toothgnasher
  [46004] = true, -- Answer: Quilboar
  [41660] = true, -- Answer: Frostwolf clan.
  [42026] = true, -- Answer: Acherus
  [42088] = true, -- Answer: Calissa Harrington
  [41711] = true, -- Answer: Blue dragonflight
  [42192] = true, -- Answer: Red pox.
  [41706] = true, -- Answer: Mag'har
  [42098] = true, -- Answer: Nobundo
  [41546] = true, -- Answer: Sharp claw
  [42220] = true, -- Answer: Mord'rethar
  [41683] = true, -- Answer: Cenarion Circle
  [42162] = true, -- Answer: Norgannon
  [41532] = true, -- Answer: Talak
  [41544] = true, -- Answer: Mueh'zala
  [41539] = true, -- Answer: Sayaad
  [42032] = true, -- Answer: Sky'ree
  [42169] = true, -- Answer: Defective elekk turd
  [42210] = true, -- Answer: Holia Sunshield
  [41536] = true, -- Answer: Tatai
  [42157] = true, -- Answer: Draka's Fury
  [42086] = true, -- Answer: Queen Mia Greymane
  [41716] = true, -- Answer: Coilfang Reservoir
  [41686] = true, -- Answer: Mur'ghouls
  [42020] = true, -- Answer: Nordrassil
  [46175] = true, -- Answer: War of the Shifting Sands
  [42025] = true, -- Answer: Tainted grain
  [41674] = true, -- Answer: Archdruid
  [46001] = true, -- Answer: Warden
  [42156] = true, -- Answer: Mirador
  [41523] = true, -- Answer: Belan shi
  [42184] = true, -- Answer: Tiffin Ellerlan Wrynn
  [41528] = true, -- Answer: Giles
  [41676] = true, -- Answer: Gelbin Mekkatorque
  [42091] = true, -- Answer: Teron Gorefiend
  [42179] = true, -- Answer: Xavius
  [42166] = true, -- Answer: Veranus
  [42099] = true, -- Answer: Tenebron, Vesperon, and Shadron
  [42176] = true, -- Answer: King Terenas Menethil II
  [46106] = true, -- Answer: The Barrens
  [46155] = true, -- Answer: Copeland
  [46108] = true, -- Answer: Archmage Antonidas
  [46194] = true, -- Answer: Broxigar
  [46202] = true, -- Answer: Taretha Foxton
  [46139] = true, -- Answer: Alexandros
  [46017] = true, -- Answer: Sha
  [46214] = true, -- Answer: Piccolo of the Flaming Fire
  [46166] = true, -- Answer: Aedelas Blackmoore
  [46010] = true, -- Answer: Vashj
  [46088] = true, -- Answer: Benedictus
  [46069] = true, -- Answer: Tanaris
  [46063] = true, -- Answer: Harpy
  [45699] = true, -- Answer: Argus Wake
  [46225] = true, -- Answer: Dioniss aca
  [46134] = true, -- Answer: Bolvar Fordragon
  [46159] = true, -- Answer: Venture Company
  [46148] = true, -- Answer: Majordomo Staghelm
  [46192] = true, -- Answer: Liu Lang
  [46185] = true, -- Answer: Fruit Vendor
  [45705] = true, -- Answer: Aliden
  [46031] = true, -- Answer: "the righteous one!"
  [46085] = true, -- Answer: Maiev Shadowsong
  [46237] = true, -- Answer: Tyranastrasz
  [46073] = true, -- Answer: Azshara
  [46080] = true, -- Answer: Bloodfang
  [45695] = true, -- Answer: Devoted Ones
  [46146] = true, -- Answer: Magtheridon
  [46168] = true, -- Answer: Ner'zhul
  [46130] = true, -- Answer: Hillsbrad Foothills
}

function Quiz:IsQuizNPC(npcID)
  return type(npcID) == "number" and HISTORIANS[npcID] == true
end

function Quiz:TryAnswer(npcID)
  if not self:IsQuizNPC(npcID) then return false end
  local options = SafeCall(C_GossipInfo and C_GossipInfo.GetOptions)
  if type(options) ~= "table" then return false end
  local answerID
  for _, option in ipairs(options) do
    local optionID = SafeField(option, "gossipOptionID")
    if type(optionID) == "number" and ANSWERS[optionID] then
      -- Leave the menu manual unless it contains exactly one recognized answer.
      if answerID then return false end
      answerID = optionID
    end
  end
  if not answerID then return false end
  return core.SafeCall(C_GossipInfo.SelectOption, answerID)
end
-- END FEATURE: WhatevrAnniversaryQuiz.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutoQuest.lua
-- Handle quest and historian interactions while respecting modifier overrides.

local _, core = ...
core:RegisterDatabaseRootKey("account", "autoQuest")
local db
local toggleFrame
local eventFrame
local moduleEnabled = false
local editModeLoader
local ensureEditModeIntegration
local QUEST_EVENTS = {
  "GOSSIP_SHOW",
  "QUEST_DETAIL",
  "QUEST_PROGRESS",
  "QUEST_COMPLETE",
  "QUEST_ACCEPT_CONFIRM",
}
local SafeCall = assert(core.SafeCallValues, "WhatevrOCD safe value helpers must load first")
local SafeField = assert(core.SafeFieldValue, "WhatevrOCD safe value helpers must load first")

local function ParseNPCID(value)
  local id = tonumber(value)
  if id and id > 0 and id < math.huge and id % 1 == 0 then return id end
end

local function EnsureDatabase()
  WhatevrOCDDB = WhatevrOCDDB or {}
  if type(WhatevrOCDDB.autoQuest) ~= "table" then
    WhatevrOCDDB.autoQuest = { enabled=false, x=0, y=-180 }
  end
  db = WhatevrOCDDB.autoQuest
  local hadLegacyAnchors = db.point ~= nil or db.relativePoint ~= nil
  db.enabled = db.enabled == true
  db.x = hadLegacyAnchors and 0 or (tonumber(db.x) or 0)
  db.y = hadLegacyAnchors and -180 or (tonumber(db.y) or -180)
  db.point = nil
  db.relativePoint = nil
  local ignoredNPCs = {}
  for key, value in pairs(type(db.ignoredNPCs) == "table" and db.ignoredNPCs or {}) do
    local id = ParseNPCID(key)
    if id and (value == true or type(value) == "string") then ignoredNPCs[id] = value end
  end
  db.ignoredNPCs = ignoredNPCs
  core:PruneDatabaseTable(db, { enabled=true, x=true, y=true, ignoredNPCs=true })
end
local function GetDatabase()
  if not db then EnsureDatabase() end
  return db
end

local function GetUnitNPCID(unit)
  local guid = SafeCall(UnitGUID, unit)
  if type(guid) ~= "string" then return end
  local kind, id = guid:match("^(%a+)%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-")
  if kind == "Creature" or kind == "Vehicle" then return ParseNPCID(id) end
end

local function HandleSlash(message)
  local action, argument = message:match("^%s*%S+%s+(%S+)%s*(.-)%s*$")
  action = action and action:lower()
  if action == "status" then
    local enabled = GetDatabase().enabled == true
    local checked = toggleFrame and toggleFrame.CheckButton and toggleFrame.CheckButton:GetChecked() == true
    local listening = eventFrame and SafeCall(eventFrame.IsEventRegistered, eventFrame, "QUEST_DETAIL") == true
    core:Print(("Auto Quest: saved %s; floating checkbox %s; module %s; quest listener %s."):format(
      enabled and "on" or "off", checked and "on" or "off", moduleEnabled and "on" or "off", listening and "on" or "off"))
    if C_AddOns and SafeCall(C_AddOns.IsAddOnLoaded, "Leatrix_Plus") then
      local setting = type(LeaPlusDB) == "table" and LeaPlusDB.AutomateQuests
      core:Print("Leatrix Plus quest automation: " .. tostring(setting or "unknown") .. ".")
    end
    return
  end
  local ignoredNPCs = GetDatabase().ignoredNPCs
  if action == "list" then
    local ids = {}
    for id in pairs(ignoredNPCs) do ids[#ids + 1] = id end
    table.sort(ids)
    if #ids == 0 then core:Print("No NPCs are excluded from Auto Quest."); return end
    for _, id in ipairs(ids) do
      local name = ignoredNPCs[id]
      core:Print(("Auto Quest excludes NPC %d%s."):format(id, type(name) == "string" and (" (" .. name .. ")") or ""))
    end
  elseif action == "ignore" or action == "allow" then
    local useTarget = argument == ""
    local id = useTarget and GetUnitNPCID("target") or ParseNPCID(argument)
    if not id then core:Print("Target an NPC or enter a positive whole NPC ID."); return end
    if action == "ignore" then
      ignoredNPCs[id] = (useTarget and SafeCall(UnitName, "target")) or true
      core:Print(("Auto Quest now ignores NPC %d on all characters."):format(id))
    else
      ignoredNPCs[id] = nil
      core:Print(("NPC %d is no longer excluded from Auto Quest."):format(id))
    end
  else
    core:Print("Auto Quest: /what autoquest status, ignore [NPC ID], allow [NPC ID], or list. Omit the ID to use your target.")
  end
end

if type(core.RegisterSlashSubcommand) == "function" then
  core:RegisterSlashSubcommand("autoquest", HandleSlash)
end

local function ClampTogglePosition(frame, x, y)
  local parentWidth, parentHeight = UIParent:GetSize()
  local frameWidth, frameHeight = frame:GetSize()
  local maxX = math.max(0, (parentWidth - frameWidth) * 0.5)
  local maxY = math.max(0, (parentHeight - frameHeight) * 0.5)
  return math.max(-maxX, math.min(maxX, x)), math.max(-maxY, math.min(maxY, y))
end

local function SaveTogglePosition(frame)
  local frameX, frameY = frame:GetCenter()
  local parentX, parentY = UIParent:GetCenter()
  if not frameX or not frameY or not parentX or not parentY then return end
  db.x, db.y = ClampTogglePosition(frame, frameX - parentX, frameY - parentY)
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER", db.x, db.y)
end

local function HandleQuestEvent(_, event)
  -- Check feature state inside callbacks too: event unregistration cannot
  -- stop a callback whose dispatch has already started.
  if not moduleEnabled or GetDatabase().enabled ~= true then return end
  local npcID = GetUnitNPCID("npc")
  if npcID and GetDatabase().ignoredNPCs[npcID] then return end
  if event == "GOSSIP_SHOW" then
    local activeQuests = SafeCall(C_GossipInfo and C_GossipInfo.GetActiveQuests)
    for _, questInfo in ipairs(type(activeQuests) == "table" and activeQuests or {}) do
      local questID = SafeField(questInfo, "questID")
      if SafeField(questInfo, "isComplete") == true and type(questID) == "number" then
        SafeCall(C_GossipInfo.SelectActiveQuest, questID)
        return
      end
    end
    local availableQuests = SafeCall(C_GossipInfo and C_GossipInfo.GetAvailableQuests)
    for _, questInfo in ipairs(type(availableQuests) == "table" and availableQuests or {}) do
      local questID = SafeField(questInfo, "questID")
      if SafeField(questInfo, "isIgnored") == false and type(questID) == "number" then
        SafeCall(C_GossipInfo.SelectAvailableQuest, questID)
        return
      end
    end
    if core.AnniversaryQuiz then core.AnniversaryQuiz:TryAnswer(npcID) end
  elseif event == "QUEST_DETAIL" then
    if SafeCall(QuestGetAutoAccept) == true then
      SafeCall(AcknowledgeAutoAcceptQuest)
    else
      SafeCall(AcceptQuest)
    end
  elseif event == "QUEST_PROGRESS" then
    if SafeCall(IsQuestCompletable) == true then SafeCall(CompleteQuest) end
  elseif event == "QUEST_COMPLETE" then
    local choices = SafeCall(GetNumQuestChoices)
    if type(choices) == "number" and choices <= 1 then SafeCall(GetQuestReward, 1) end
  elseif event == "QUEST_ACCEPT_CONFIRM" then
    SafeCall(ConfirmAcceptQuest)
  end
end

local function SetEnabled(enabled)
  GetDatabase().enabled = enabled == true
  if toggleFrame and toggleFrame.CheckButton then
    toggleFrame.CheckButton:SetChecked(db.enabled)
  end
  if core.SettingsPanel then core.SettingsPanel:RefreshValues() end
  if not eventFrame then return end
  eventFrame:UnregisterAllEvents()
  if moduleEnabled and db.enabled then
    for _, event in ipairs(QUEST_EVENTS) do eventFrame:RegisterEvent(event) end
  end
end

local function CreateToggleFrame()
  if toggleFrame then
    if ensureEditModeIntegration then ensureEditModeIntegration() end
    return
  end
  local newFrame = CreateFrame("Frame", nil, UIParent)
  newFrame:Hide()
  newFrame:SetSize(108, 30)
  newFrame:SetPoint("CENTER", UIParent, "CENTER", db.x, db.y)
  newFrame:SetClampedToScreen(true)
  newFrame:SetMovable(true)
  newFrame:SetFrameStrata("MEDIUM")

  local left = newFrame:CreateTexture(nil, "BACKGROUND")
  left:SetTexture("Interface/Buttons/WHITE8X8")
  left:SetPoint("TOPLEFT", newFrame, "TOPLEFT", -10, 0)
  left:SetPoint("BOTTOMLEFT", newFrame, "BOTTOMLEFT", -10, 0)
  left:SetWidth(12)
  left:SetGradient("HORIZONTAL", CreateColor(0,0,0,0), CreateColor(0,0,0,0.6))
  local right = newFrame:CreateTexture(nil, "BACKGROUND")
  right:SetTexture("Interface/Buttons/WHITE8X8")
  right:SetPoint("TOPRIGHT", newFrame, "TOPRIGHT", 10, 0)
  right:SetPoint("BOTTOMRIGHT", newFrame, "BOTTOMRIGHT", 10, 0)
  right:SetWidth(12)
  right:SetGradient("HORIZONTAL", CreateColor(0,0,0,0.6), CreateColor(0,0,0,0))
  local center = newFrame:CreateTexture(nil, "BACKGROUND")
  center:SetColorTexture(0,0,0,0.6)
  center:SetPoint("TOPLEFT", left, "TOPRIGHT")
  center:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")

  local check = CreateFrame("CheckButton", nil, newFrame, "UICheckButtonTemplate")
  newFrame.CheckButton = check
  check:SetSize(26,26)
  check:SetPoint("LEFT",5,0)
  check.Text:SetFontObject(GameFontNormal)
  check.Text:SetText("Auto Quest")
  check.Text:ClearAllPoints()
  check.Text:SetPoint("BOTTOMLEFT",check,"BOTTOMRIGHT",0,6)
  check.Text:SetTextColor(1,0.82,0)
  newFrame:SetWidth(5+check:GetWidth()+check.Text:GetStringWidth()+6)
  check:SetHitRectInsets(0,-check.Text:GetStringWidth()-6,0,0)
  check:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  check:SetScript("OnClick",function(self, button)
    if button == "RightButton" then
      self:SetChecked(GetDatabase().enabled)
      HandleSlash("autoquest ignore")
    else
      SetEnabled(self:GetChecked())
      core:Print(GetDatabase().enabled and "Auto Quest enabled." or "Auto Quest disabled.")
    end
  end)

  local editMode = false
  local function SetEditMode(active)
    editMode = active == true
    newFrame:EnableMouse(editMode)
    if editMode then newFrame:RegisterForDrag("LeftButton") else newFrame:RegisterForDrag() end
    check:EnableMouse(not editMode)
  end
  newFrame:SetScript("OnDragStart",function(self) if editMode then self:StartMoving() end end)
  newFrame:SetScript("OnDragStop",function(self)
    self:StopMovingOrSizing()
    SaveTogglePosition(self)
  end)

  local function HookEditMode()
    if not EditModeManagerFrame or newFrame.editModeHooked then return false end
    local hooks = newFrame.editModeHooks
    if not hooks then hooks = {}; newFrame.editModeHooks = hooks end
    if not hooks.show and type(EditModeManagerFrame.HookScript) == "function" then
      hooks.show = pcall(EditModeManagerFrame.HookScript, EditModeManagerFrame, "OnShow", function() pcall(SetEditMode, true) end)
    end
    if not hooks.hide and type(EditModeManagerFrame.HookScript) == "function" then
      hooks.hide = pcall(EditModeManagerFrame.HookScript, EditModeManagerFrame, "OnHide", function() pcall(SetEditMode, false) end)
    end
    newFrame.editModeHooked = hooks.show and hooks.hide
    if not newFrame.editModeHooked then return false end
    local succeeded, shown = pcall(EditModeManagerFrame.IsShown, EditModeManagerFrame)
    if succeeded then pcall(SetEditMode, shown == true) end
    return newFrame.editModeHooked
  end
  ensureEditModeIntegration = function()
    if HookEditMode() then return end
    editModeLoader = editModeLoader or CreateFrame("Frame")
    editModeLoader:RegisterEvent("ADDON_LOADED")
    editModeLoader:SetScript("OnEvent",function(self,_,addon)
      core:RunProtected("autoQuest.editModeLoader", "Auto Quest Edit Mode loader", function()
        if addon == "Blizzard_EditMode" and HookEditMode() then self:UnregisterAllEvents() end
      end)
    end)
  end
  toggleFrame = newFrame
  ensureEditModeIntegration()
  return true
end

core:RegisterGeneralSetting({
  id="WHATEVROCD_AUTO_QUEST",
  label="Auto Quest",
  tooltip="Automatically accepts quests, turns in quests without multiple reward choices, and selects known anniversary quiz answers for Historian Llore and Historian Ju'pa. Unknown answers stay manual. To exclude an NPC on all characters, target it and use /what autoquest ignore. Use /what autoquest allow to remove an exclusion, or /what autoquest list to view exclusions.",
  default=false,
  order=10,
  settingsCategory="automation",
  settingsSection="Quests and NPC Interaction",
  get=function() return GetDatabase().enabled end,
  set=SetEnabled,
})

local module={id="autoQuest",name="Auto Quest",defaultEnabled=true,showInModules=false}
function module:OnEnable()
  EnsureDatabase()
  moduleEnabled = true
  eventFrame = eventFrame or CreateFrame("Frame")
  eventFrame:SetScript("OnEvent", function(frame, event)
    core:RunProtected("autoQuest.event." .. tostring(event), "Auto Quest event '" .. tostring(event) .. "'", function()
      HandleQuestEvent(frame, event)
    end)
  end)
  CreateToggleFrame()
  toggleFrame:Show()
  SetEnabled(db.enabled)
end
function module:OnDisable()
  moduleEnabled = false
  if eventFrame then
    eventFrame:UnregisterAllEvents()
    eventFrame:SetScript("OnEvent", nil)
  end
  if editModeLoader then editModeLoader:UnregisterAllEvents() end
  if toggleFrame then toggleFrame:Hide() end
end
core:RegisterModule(module.id,module)
-- END FEATURE: WhatevrAutoQuest.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrFriendNotes.lua
-- Extend friend-note editing with the configured account and character behavior.

local addonName, core = ...
core:RegisterDatabaseRootKey("account", "friendNotes")
local db
local eventFrame
local hooked = false
local hookFlags = {}
local refreshScheduled = false
local refreshPending = false
local runtimeEnabled = false
local SafeMethod = assert(core.SafeMethod, "WhatevrOCD safe object helpers must load first")
local SafeMethodResults = assert(core.SafeMethodResults, "WhatevrOCD safe enumeration helper must load first")
local WOW, BNET = _G.FRIENDS_BUTTON_TYPE_WOW, _G.FRIENDS_BUTTON_TYPE_BNET
local FRIEND_EVENTS = {
  "FRIENDLIST_UPDATE",
  "BN_FRIEND_INFO_CHANGED",
  "BN_FRIEND_ACCOUNT_ONLINE",
  "BN_FRIEND_ACCOUNT_OFFLINE",
}

local function EnsureDatabase()
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.friendNotes = type(WhatevrOCDDB.friendNotes)=="table" and WhatevrOCDDB.friendNotes or {}
  db=WhatevrOCDDB.friendNotes
  if type(db.enabled)~="boolean" then db.enabled=false end
  core:PruneDatabaseTable(db, { enabled=true })
end
local function GetDatabase() if not db then EnsureDatabase() end; return db end

local function GetCurrentRowData(button,elementData)
  if button then
    local succeeded,data=SafeMethod(button,"GetData")
    if succeeded and data then return data end
  end
  return elementData or (button and button.elementData)
end

local function GetRowIdentity(button,data)
  if not button then return nil,nil end
  return (data and (data.buttonType or data.FriendType or data.type)) or button.buttonType or button.FriendType or button.type,
    (data and (data.id or data.index)) or button.id or button.index
end

local function NonEmpty(value)
  return type(value)=="string" and value~="" and value or nil
end

local function GetDisplayName(rowType,index)
  if rowType==WOW and C_FriendList and C_FriendList.GetFriendInfoByIndex then
    local info=C_FriendList.GetFriendInfoByIndex(index)
    if info then return NonEmpty(info.notes) or NonEmpty(info.note),NonEmpty(info.name),info.isFavorite==true end
  elseif rowType==BNET and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
    local account=C_BattleNet.GetFriendAccountInfo(index)
    if account then
      local nativeName
      if account.bnetAccountID and C_BattleNet.GetCustomTitleFriendName then
        local enabled=not C_BattleNet.AreTitleFriendCustomNamesEnabled or C_BattleNet.AreTitleFriendCustomNamesEnabled()
        if enabled then nativeName=C_BattleNet.GetCustomTitleFriendName(account.bnetAccountID) end
      end
      return NonEmpty(nativeName) or NonEmpty(account.note),NonEmpty(account.accountName) or NonEmpty(account.battleTag),account.isFavorite==true
    end
  end
  return nil,nil,nil
end

local function FindFavoriteTexture(button)
  if button.__WhatevrFavoriteTextureResolved then return button.__WhatevrFavoriteTexture end
  local texture=button.Favorite or button.FavoriteIcon or button.FavoriteStar or button.FavoriteIconTexture
  if not (texture and texture.GetObjectType and texture:GetObjectType()=="Texture") then
    local succeeded, regions = SafeMethodResults(button, "GetRegions")
    for index = 1, succeeded and regions.n or 0 do
      local region = regions[index]
      local gotType,objectType=SafeMethod(region,"GetObjectType")
      if gotType and objectType=="Texture" then
        local _,atlas=SafeMethod(region,"GetAtlas")
        local _,name=SafeMethod(region,"GetName")
        if (atlas and atlas:lower():find("favorite")) or (name and name:lower():find("favorite")) then texture=region; break end
      end
    end
  end
  button.__WhatevrFavoriteTexture=texture
  button.__WhatevrFavoriteTextureResolved=true
  return texture
end

local function PositionFavorite(button,nameText,isFavorite)
  local texture=FindFavoriteTexture(button)
  if not texture then return end
  SafeMethod(texture,"SetShown",isFavorite==true)
  if not isFavorite then return end
  SafeMethod(texture,"ClearAllPoints")
  if nameText then SafeMethod(texture,"SetPoint","RIGHT",nameText,"LEFT",0,-14)
  else SafeMethod(texture,"SetPoint","LEFT",button,"LEFT",6,-14) end
  SafeMethod(texture,"SetDrawLayer","ARTWORK")
end

local function UpdateRowUnsafe(button,elementData)
  if not runtimeEnabled or not db.enabled or not button then return end
  local gotShown,shown=SafeMethod(button,"IsShown")
  if not gotShown or not shown then return end
  local data=GetCurrentRowData(button,elementData)
  if (data and data.gameAccountInfo) or button.gameAccountInfo then PositionFavorite(button,button.Name or button.name,false); return end
  local nameText=button.Name or button.name
  if not (nameText and nameText.SetText) then return end
  local rowType,index=GetRowIdentity(button,data)
  if not index or (rowType~=WOW and rowType~=BNET) then PositionFavorite(button,nameText,false); return end
  local preferred,defaultName,isFavorite=GetDisplayName(rowType,index)
  SafeMethod(nameText,"SetText",(preferred and preferred~="" and preferred) or defaultName or "")
  PositionFavorite(button,nameText,isFavorite)
end

local function UpdateRow(button,elementData)
  core:RunProtected("friendNotes.row." .. tostring(button), "Friend Notes row", function()
    UpdateRowUnsafe(button,elementData)
  end)
end

local function ApplyVisibleRows()
  local scrollBox=_G.FriendsListFrame and _G.FriendsListFrame.ScrollBox
  if scrollBox and scrollBox.ForEachFrame then scrollBox:ForEachFrame(UpdateRow) end
  local legacy=_G.FriendsFrameFriendsScrollFrame
  if legacy and legacy.buttons then for _,button in ipairs(legacy.buttons) do UpdateRow(button) end end
end

local function IsFriendsListVisible()
  local container=_G.FriendsListFrame or _G.FriendsFrame
  local succeeded,shown=SafeMethod(container,"IsShown")
  return succeeded and shown==true
end

local function RefreshVisibleRows()
  if not runtimeEnabled or not db.enabled then return end
  refreshPending=true
  if refreshScheduled or not IsFriendsListVisible() then return end
  refreshScheduled=true
  core:Defer("friendNotes.refresh",0,function()
    refreshScheduled=false
    if not runtimeEnabled or not db.enabled or not refreshPending or not IsFriendsListVisible() then return end
    refreshPending=false
    ApplyVisibleRows()
  end,"friendNotes")
end

local function HookFriendsUI()
  if hooked then return true end
  local container=_G.FriendsListFrame or _G.FriendsFrame
  if not container then return false end
  if type(_G.FriendsFrame_UpdateFriends)~="function" then
    hookFlags.update=true
  elseif not hookFlags.update then
    hookFlags.update=pcall(hooksecurefunc,"FriendsFrame_UpdateFriends",RefreshVisibleRows)
  end
  local scrollBox=_G.FriendsListFrame and _G.FriendsListFrame.ScrollBox
  if not _G.FriendsListFrame then
    hookFlags.scroll=true
  elseif scrollBox and scrollBox.RegisterCallback and _G.ScrollBoxListMixin and not hookFlags.scroll then
    hookFlags.scroll=pcall(scrollBox.RegisterCallback,scrollBox,
      _G.ScrollBoxListMixin.Event.OnDataRangeChanged,RefreshVisibleRows,addonName)
  end
  if not hookFlags.show then hookFlags.show=SafeMethod(container,"HookScript","OnShow",RefreshVisibleRows) end
  hooked=hookFlags.update and hookFlags.scroll and hookFlags.show or false
  return hooked
end

local function UpdateEventRegistrations()
  if not eventFrame then return end
  eventFrame:UnregisterAllEvents()
  if not runtimeEnabled or not db.enabled then return end
  for _,event in ipairs(FRIEND_EVENTS) do eventFrame:RegisterEvent(event) end
  if C_BattleNet and C_BattleNet.GetCustomTitleFriendName then
    pcall(eventFrame.RegisterEvent,eventFrame,"BATTLE_NET_TITLE_FRIEND_CUSTOM_NAME_ENABLED_STATUS_UPDATED")
  end
  if not hooked then
    eventFrame:RegisterEvent("PLAYER_LOGIN")
    eventFrame:RegisterEvent("ADDON_LOADED")
  end
end

local function SetEnabled(enabled)
  GetDatabase().enabled=enabled==true
  if db.enabled then
    HookFriendsUI()
    UpdateEventRegistrations()
    RefreshVisibleRows()
  else
    refreshPending=false
    UpdateEventRegistrations()
    if type(_G.FriendsFrame_UpdateFriends)=="function" then pcall(_G.FriendsFrame_UpdateFriends) end
  end
end

core:RegisterGeneralSetting({
  id="WHATEVROCD_FEATURE_USEFRIENDNOTESASNAMES",
  label="Use Friend Notes as Names",
  tooltip="Uses native Battle.net custom names or friend notes in the Friends List.",
  default=false,
  order=70,
  settingsCategory="blizzardUI",
  settingsSection="Social",
  get=function() return GetDatabase().enabled end,
  set=SetEnabled,
})

local module={id="friendNotes",name="Friend Notes as Names",defaultEnabled=true,showInModules=false}
function module:OnEnable()
  EnsureDatabase()
  runtimeEnabled=true
  eventFrame=eventFrame or CreateFrame("Frame")
  eventFrame:SetScript("OnEvent",function()
    local wasHooked=hooked
    HookFriendsUI()
    if not wasHooked and hooked then UpdateEventRegistrations() end
    RefreshVisibleRows()
  end)
  if db.enabled then HookFriendsUI() end
  UpdateEventRegistrations()
  RefreshVisibleRows()
end
function module:OnDisable()
  runtimeEnabled=false
  refreshPending=false
  refreshScheduled=false
  core:CancelDeferredOwner("friendNotes")
  if eventFrame then eventFrame:UnregisterAllEvents() end
end
core:RegisterModule(module.id,module)
-- END FEATURE: WhatevrFriendNotes.lua
  end
  InitializeFeature(...)
end
