local _, core = ...

local FavoriteContacts = core.FavoriteContacts
local stages = { store=false, ui=false, settings=false, integrations=false }
local enabled = false
local loginFrame
local rosterFrame
local slashRegistered = false

local function Initialize()
  if not stages.store then
    if not core:RunProtected("favoriteContacts.initialize.store", "Favorite Contacts store initialization", function()
      FavoriteContacts.Store:Initialize()
      stages.store = true
    end) then return false end
  end
  core:RunProtected("favoriteContacts.recordPlayer", "Favorite Contacts player recording", function()
    FavoriteContacts.Store:RecordPlayer()
  end)
  if not stages.ui then
    if not core:RunProtected("favoriteContacts.initialize.ui", "Favorite Contacts UI initialization", function()
      FavoriteContacts.UI:Initialize()
      stages.ui = true
    end) then return false end
  end
  if FavoriteContacts.Options and not stages.settings then
    stages.settings = core:TryOptionalRegistration("settings.favoriteContacts",
      function() return FavoriteContacts.Options:RegisterSettings() end, 20) == true
  end
  if not stages.integrations then
    if not core:RunProtected("favoriteContacts.initialize.integrations", "Favorite Contacts integration initialization", function()
      FavoriteContacts.Integrations:Initialize()
      stages.integrations = true
    end) then return false end
  end
  return true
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
    core:RunProtected("favoriteContacts.roster." .. tostring(event), "Favorite Contacts roster refresh", function()
      if not stages.store then return end
      FavoriteContacts.Store:RecordPlayer()
      if stages.ui then FavoriteContacts.UI:RefreshAll() end
    end)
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
    core:RunProtected("favoriteContacts.login", "Favorite Contacts login initialization", function()
      if enabled then Initialize() end
    end)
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
  if stages.integrations then FavoriteContacts.Integrations:Shutdown(); stages.integrations = false end
  if stages.ui then FavoriteContacts.UI:Shutdown() end
end

core:RegisterModule(module.id, module)
