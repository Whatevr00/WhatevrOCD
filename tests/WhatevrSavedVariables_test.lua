local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

WhatevrOCDDB = {
  favoriteContacts = {
    realms = {
      [1] = {
        contacts = { old={ recipient="  Alice-Realm  ", icon=123, note=" Main " } },
        mailSlots = { [1]="old" },
        craftingOrderSlots = { [2]="old" },
      },
    },
    obsolete = true,
  },
}
GetRealmID = function() return 1 end
local core = {
  RegisterDatabaseRootKey=function() end,
  PruneDatabaseTable=function(_, database, allowed) for key in pairs(database) do if not allowed[key] then database[key] = nil end end end,
}

assert(loadfile("WhatevrFavoriteContacts_store.lua"))("WhatevrOCD", core)
core.FavoriteContacts.Store:Initialize()
local root = WhatevrOCDDB.favoriteContacts
Check(root.version == 3 and root.realms == nil and root.obsolete == nil, "legacy Favorite Contacts roots must migrate and prune")
local store = root.store
local id = store.mailSlots[1]
Check(id and store.craftingOrderSlots[2] == id, "legacy slot assignments must preserve their shared contact")
Check(store.contacts[id].recipient == "Alice-Realm" and store.contacts[id].note == "Main", "migrated contacts must normalize text")

WhatevrOCDDB.favoriteContacts = {
  version=3,
  store={
    contacts={ good={recipient="Bob",icon=456,kind="manual",classID=1,classFile="WARRIOR",specID=71,lastSeen=123}, bad={recipient="",icon=456} },
    mailSlots={ [1]="good", [2]="missing", invalid="good" },
    craftingOrderSlots="invalid",
    nextManualID="4",
  },
}
core.FavoriteContacts.Store:Initialize()
store = WhatevrOCDDB.favoriteContacts.store
Check(store.contacts.good and not store.contacts.bad and store.mailSlots[1] == "good" and store.mailSlots[2] == nil, "current stores must discard malformed contacts and dangling slots")
Check(store.contacts.good.classID == nil and store.contacts.good.classFile == nil and store.contacts.good.specID == nil and store.contacts.good.lastSeen == nil,
  "current contacts must prune unused character metadata")
Check(type(store.craftingOrderSlots) == "table" and store.nextManualID == 4, "current stores must restore malformed containers and numeric counters")

WhatevrOCDDB.favoriteContacts = {
  store={ mailSlots={ [3]={recipient="Carol",icon=789,note=""} } },
}
core.FavoriteContacts.Store:Initialize()
store = WhatevrOCDDB.favoriteContacts.store
Check(store.mailSlots[3] and store.contacts[store.mailSlots[3]].recipient == "Carol", "partially versioned direct stores must migrate without losing contacts")

WhatevrOCDDB.favoriteContacts = {
  version=3,
  store={ contacts={}, mailSlots={}, craftingOrderSlots={} },
}
UnitFullName = function() return "Daria", "ExampleRealm" end
UnitClass = function() return "Warrior", "WARRIOR", 1 end
core.FavoriteContacts.Icons = { GetClassIcon=function(_, classID) return classID == 1 and "ClassIcon_Warrior" end }
core.FavoriteContacts.Store:Initialize()
local characterID = core.FavoriteContacts.Store:RecordPlayer()
local character = core.FavoriteContacts.Store:GetContactByID(characterID)
Check(character.icon == "ClassIcon_Warrior" and character.customIcon == false,
  "recorded characters must use a stable class icon by default")
core.FavoriteContacts.Store:SaveContact(characterID, character.recipient, 987654, "Tank")
core.FavoriteContacts.Store:RecordPlayer()
character = core.FavoriteContacts.Store:GetContactByID(characterID)
Check(character.icon == 987654 and character.note == "Tank" and character.customIcon == true,
  "edited character icons and notes must survive automatic roster refreshes")

local H = assert(loadfile("tests/helpers/InventoryHarness.lua"))()
WhatevrProfsDB = nil
WhatevrOCDDB.auctionMail = {
  enabled=true, recipient=" Auctioneer-Realm ", migrated="invalid", obsolete=true,
  items={ [100]=true, [200]=false, ["300"]=true },
  ignored={
    ["Player-Realm"]={ [100]=true, [200]=false },
    ["Empty-Realm"]={}, ["Invalid-Realm"]={ bad=true }, broken=false,
  },
}
-- Reload just the store feature so it reads the saved data above.
H.core.databaseRootKeys.account.auctionMail = nil
assert(loadfile("WhatevrAuctionMail.lua"))("WhatevrOCD", H.core)
local mail = H.core.AuctionMail
local settings = mail:GetSettings()
Check(settings.enabled and settings.recipient == "Auctioneer-Realm" and settings.items[100],
  "Auction Mail cleanup must preserve current settings")
Check(settings.obsolete == nil and settings.migrated == nil and settings.items[200] == nil and settings.items["300"] == nil,
  "Auction Mail must prune obsolete fields and malformed item entries")
Check(settings.ignored["Player-Realm"][100] and settings.ignored["Player-Realm"][200] == nil
  and settings.ignored["Empty-Realm"] == nil and settings.ignored["Invalid-Realm"] == nil and settings.ignored.broken == nil,
  "Auction Mail cleanup must preserve valid exclusions and discard empty or malformed containers")
WhatevrProfsDB = { auctionMailItems={400}, auctionMailRecipient="Stale-Realm" }
mail:MigrateLegacy()
Check(settings.migrated == true and settings.recipient == "Auctioneer-Realm" and not settings.items[400],
  "late legacy imports must preserve current Auction Mail settings after cleanup")

print("WhatevrSavedVariables tests passed")
