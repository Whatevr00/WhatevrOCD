local _, core = ...

local FavoriteContacts = core.FavoriteContacts
local created = false
local enabled = false
local loginFrame
local rosterFrame
local slashRegistered = false

local function Initialize()
  if not created then
    FavoriteContacts.Store:Initialize()
    FavoriteContacts.Store:RecordPlayer()
    FavoriteContacts.UI:Initialize()
    if FavoriteContacts.Options then
      core:TryOptionalRegistration("settings.favoriteContacts", function() return FavoriteContacts.Options:RegisterSettings() end, 20)
    end
    created = true
  end
  FavoriteContacts.Integrations:Initialize()
end

local function OpenContacts()
  if not enabled then return end
  Initialize()
  local category = FavoriteContacts.settingsCategory
  if category and Settings and Settings.OpenToCategory then Settings.OpenToCategory(category:GetID()) end
  FavoriteContacts.UI:OpenManager()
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
  if not slashRegistered and core.RegisterSlashSubcommand then
    slashRegistered = core:RegisterSlashSubcommand("contacts", OpenContacts) == true
  end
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
  if slashRegistered and core.UnregisterSlashSubcommand then
    slashRegistered = not core:UnregisterSlashSubcommand("contacts", OpenContacts)
  end
  if not created then return end
  FavoriteContacts.Integrations:Shutdown()
  FavoriteContacts.UI:Shutdown()
end

core:RegisterModule(module.id, module)
