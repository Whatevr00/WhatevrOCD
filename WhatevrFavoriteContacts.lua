local _, core = ...

local FavoriteContacts = core.FavoriteContacts
local created = false
local enabled = false
local loginFrame
local rosterFrame

local function Initialize()
  if not created then
    FavoriteContacts.Store:Initialize()
    FavoriteContacts.Store:RecordPlayer()
    FavoriteContacts.UI:Initialize()
    if FavoriteContacts.Options then FavoriteContacts.Options:RegisterSettings() end
    created = true
  end
  FavoriteContacts.Integrations:Initialize()
end

local function CreateRosterListener()
  if rosterFrame then return end
  rosterFrame = CreateFrame("Frame")
  rosterFrame:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_SPECIALIZATION_CHANGED" and unit ~= "player" then return end
    FavoriteContacts.Store:RecordPlayer()
    FavoriteContacts.UI:RefreshAll()
  end)
end

local module = {
  id = "favoritecontacts",
  name = "Favorite Contacts",
  description = "Adds account-wide favorite recipient buttons to Mail and Crafting Orders.",
  defaultEnabled = true,
}

function module:OnEnable()
  if enabled then return end
  enabled = true
  CreateRosterListener()
  rosterFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
  rosterFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
  if IsLoggedIn() then
    Initialize()
    return
  end
  loginFrame = loginFrame or CreateFrame("Frame")
  loginFrame:RegisterEvent("PLAYER_LOGIN")
  loginFrame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    if enabled then Initialize() end
  end)
end

function module:OnDisable()
  if not enabled then return end
  enabled = false
  if rosterFrame then rosterFrame:UnregisterAllEvents() end
  if loginFrame then loginFrame:UnregisterEvent("PLAYER_LOGIN") end
  if not created then return end
  FavoriteContacts.Integrations:Shutdown()
  FavoriteContacts.UI:Shutdown()
end

core:RegisterModule(module.id, module)
