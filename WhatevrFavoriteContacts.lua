local _, core = ...

local FavoriteContacts = core.FavoriteContacts
local created = false
local enabled = false
local loginFrame

local function Initialize()
  if not created then
    created = true
    FavoriteContacts.Store:Initialize()
    FavoriteContacts.UI:Initialize()
  end
  FavoriteContacts.Integrations:Initialize()
end

local module = {
  id = "favoritecontacts",
  name = "Favorite Contacts",
  description = "Adds favorite recipient buttons to Mail and Crafting Orders.",
  defaultEnabled = true,
}

function module:OnEnable()
  if enabled then return end
  enabled = true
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
  if loginFrame then loginFrame:UnregisterEvent("PLAYER_LOGIN") end
  if not created then return end
  FavoriteContacts.Integrations:Shutdown()
  FavoriteContacts.UI:Shutdown()
end

core:RegisterModule(module.id, module)
