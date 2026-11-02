local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value,message) if not value then error(message,2) end end
local H=assert(loadfile("tests/helpers/InventoryHarness.lua"))()
local core=H.core
UnitName=function() return "Main" end
GetRealmName=function() return "Realm" end
UnitClass=function() return "Mage","MAGE" end
WhatevrOCDCharDB.gold.excluded=true
WhatevrOCDCharDB.gold.exclusionMigrated=false
local account,main=core.Gold:GetSettings()
Check(account.characters["test-player"].name=="Main" and account.characters["test-player"].realm=="Realm","logging in must register only the current character")
Check(account.characters["test-player"].class=="MAGE","current character class must be stored for offline class colors")
Check(main.exclusionMigrated and account.excludedCharacters["test-player"],"legacy per-character exclusions must migrate once")
account.characters.alt={name="Other",realm="Realm"}
GetPlayerInfoByGUID=function(guid) if guid=="alt" then return "Warrior","WARRIOR" end end
Check(not core.Gold:SetCharacterExcluded("unknown",true),"only known characters may be edited")
Check(core.Gold:SetCharacterExcluded("alt",true) and account.excludedCharacters.alt,"other known characters must be editable without logging into them")
local rows=core.Gold:GetCharacters()
Check(rows[1].current and rows[1].guid=="test-player" and rows[2].excluded,"roster must show current character first and preserve exclusions")
Check(rows[2].class=="WARRIOR","available GUID class metadata must fill older roster entries")
local version=core.Gold:GetCharacterVersion()
core.Gold:SetCharacterExcluded("alt",true)
Check(core.Gold:GetCharacterVersion()==version,"unchanged exclusions must not rebuild the roster")
Check(rows[1].target==15000 and rows[2].target==15000,"characters without overrides must show the shared cap")
core.Gold:SetSetting("target",25000)
Check(core.Gold:GetCharacterVersion()>version and core.Gold:GetCharacters()[2].target==25000,"default cap changes must invalidate and update inherited roster caps")
core.Gold:SetSetting("target",111,"character")
Check(core.Gold:GetCharacters()[1].target==111 and core.Gold:GetCharacters()[2].target==25000,"custom caps must affect only their character")
core.Gold:SetSetting("target",nil,"character")
Check(core.Gold:GetCharacters()[1].target==25000 and not account.characters["test-player"].target,"clearing an override must restore the default cap")
-- Simulate another login while keeping account-wide saved data.
core.BankCoordinator.RegisterPhase=function() return true end
core.RegisterDatabaseRootKey=function() end
WhatevrOCDCharDB.gold={excluded=false,target=123}
UnitGUID=function() return "alt" end
UnitName=function() return "Other" end
UnitClass=function() return "Warrior","WARRIOR" end
H:Load("WhatevrGold.lua")
local _,alt=core.Gold:GetSettings()
Check(core.Gold:GetCharacters()[1].class=="WARRIOR","saved class colors must survive another login")
Check(core.Gold:GetCharacters()[1].target==123,"current custom cap must be saved in the shared roster")
Check(alt.excluded and alt.target==123,"remote exclusions must apply on the excluded character's next login without changing its target")
core.Gold:SetCharacterExcluded("test-player",false)
WhatevrOCDCharDB.gold=main
UnitGUID=function() return "test-player" end
H:Load("WhatevrGold.lua")
local _,restored=core.Gold:GetSettings()
Check(not restored.excluded and restored.exclusionMigrated,"stale per-character data must not restore an exclusion removed remotely")
Check(core.Gold:GetCharacters()[2].target==123,"other characters must retain their saved cap across logins")
-- New characters opt in, while explicit legacy and roster settings survive.
WhatevrOCDCharDB.gold=nil
UnitGUID=function() return "new-alt" end
UnitName=function() return "New alt" end
H:Load("WhatevrGold.lua")
local _,fresh=core.Gold:GetSettings()
Check(fresh.excluded and account.excludedCharacters["new-alt"],"a new character must default to disabled in both stores")
core.Gold:SetCharacterExcluded("new-alt",false)
H:Load("WhatevrGold.lua")
Check(not select(2,core.Gold:GetSettings()).excluded,"opting in must survive reload")
WhatevrOCDCharDB.gold={excluded=false}
UnitGUID=function() return "legacy-enabled" end
H:Load("WhatevrGold.lua")
Check(not select(2,core.Gold:GetSettings()).excluded,"explicit existing character preferences must remain enabled")
WhatevrOCDCharDB.gold=nil
UnitGUID=function() return "new-alt" end
H:Load("WhatevrGold.lua")
Check(not select(2,core.Gold:GetSettings()).excluded,"known roster characters must preserve their enabled preference even without a local store")
Check(H.mutations==0,"roster edits must not transfer gold or scan other characters")
print("Whatevr gold roster tests passed")
