local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local core={SafeCallValues=function(fn,...) if fn then return fn(...) end end}
GetCurrentRegion=function() return 1 end
UnitGUID=function() return "Player-11-example" end
GetRealmName=function() return "Tichondrius" end
assert(loadfile("WhatevrTooltipRealm_data.lua"))("WhatevrOCD",core)
assert(loadfile("WhatevrTooltipRealms.lua"))("WhatevrOCD",core)
local realms=core.TooltipRealms
local info=realms:Get("Tichondrius")
assert(info.name=="Tichondrius" and info.region=="US" and info.locale=="enUS")
assert(info.rules==nil,"removed realm-type details must not be retained in runtime records")
assert(realms:FromFullName("Example-Tichondrius")==info)
assert(realms:Get("CenarionCircle").name=="Cenarion Circle","realm normalization must support compact names")
local connected=realms:Get("Cenarion Circle").connected
assert(connected and #connected>1,"bundled connected-realm groups must be available")
assert(realms:Flag(info):find("WhatevrOCD",1,true) and not realms:Flag(info):find("EnhanceQoL",1,true),"flags must use our own assets")
assert(realms:Get("not-a-real-realm")==nil and realms:FromFullName(nil)==nil,"unknown/missing realms must not be guessed")
assert(realms:Flag({region="US",locale="enUS",timezone="Australia/Sydney"}):find("flag_oce",1,true),"Oceanic realms must use the Oceanic flag")
UnitGUID=function() return nil end;GetCurrentRegion=function() return 3 end
assert(realms:Get("Aegwynn").region=="EU","lookup must respect region for duplicate realm names")
for locale,filename in pairs({deDE="flag_de",enGB="flag_enGB",enUS="flag_enUS",esES="flag_esES",esMX="flag_esMX",frFR="flag_frFR",itIT="flag_itIT",koKR="flag_koKR",ptBR="flag_ptBR",ptPT="flag_ptPT",ruRU="flag_ruRU",zhCN="flag_zhCN",zhTW="flag_zhTW"}) do
  assert(realms:Flag({region="EU",locale=locale})=="Interface\\AddOns\\WhatevrOCD\\Textures\\RealmFlags\\"..filename..".tga",
    "precomputed flag paths must preserve each locale")
end
assert(not realms:Flag({region="US",locale="unknown"}),"unknown locales must not acquire a guessed flag")
print("Tooltip realm data tests passed")
