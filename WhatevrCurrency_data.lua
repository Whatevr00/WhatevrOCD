-- WhatevrCurrency_data.lua
-- Authoritative seasonal content, display order, and section definitions.

local _, core = ...

core.CurrencyData = {
  { name="Crests", entries={
    {type="currency",id=3442,labelOverride="Adventurer",color={1.000,0.965,0.620},isCrest=true},
    {type="currency",id=3443,labelOverride="Veteran",color={0.192,1.000,0.000},isCrest=true},
    {type="currency",id=3444,labelOverride="Champion",color={0.000,0.929,1.000},isCrest=true},
    {type="currency",id=3445,labelOverride="Hero",color={0.808,0.373,1.000},isCrest=true},
    {type="currency",id=3446,labelOverride="Myth",color={1.000,0.576,0.121},isCrest=true},
  }},
  { name="Seasonal", entries={
    {type="item",id=269862,labelOverride="Vault Token",color={1.000,0.890,0.486}},
    {type="item",id=274476,labelOverride="Spark",color={0.631,0.949,0.631}},
    {type="item",id=268552,labelOverride="Voidcore",color={1.000,0.478,0.698}},
    {type="item",id=268650,labelOverride="Voidshard",color={0.678,0.847,0.902}},
    {type="currency",id=3418,labelOverride="Bonus Roll",color={1.000,0.396,0.388}},
    {type="currency",id=3465,labelOverride="Catalyst",color={0.949,0.639,0.357}},
  }},
  { name="World", entries={
    {type="currency",id=3316,labelOverride="Voidlight",color={0.196,0.384,0.886}},
    {type="currency",id=3392,labelOverride="Anguish",color={0.914,0.212,0.212}},
    {type="currency",id=3400,labelOverride="Void Sample",color={0.686,0.373,0.949}},
    {type="currency",id=3405,labelOverride="Field Accolade",color={0.898,1.000,0.784}},
    {type="currency",id=3376,labelOverride="DunDun",color={0.729,0.965,0.298}},
    {type="currency",id=3377,labelOverride="Abundance",color={0.141,0.749,0.580}},
    {type="item",id=245345,labelOverride="Fused Vitality",color={0.631,0.949,0.631}},
  }},
  { name="Delve", entries={
    {type="currency",id=3310,labelOverride="Coffer Keys",color={0.898,1.000,0.784},isCofferKeys=true},
    {type="currency",id=3028,labelOverride="Bountiful Keys",color={1.000,0.890,0.486}},
    {type="currency",id=3356,labelOverride="Untainted Mana",color={0.812,0.686,0.980}},
  }},
  { name="Moxie", entries={
    {type="currency",id=3262,labelOverride="Jewelcrafting",color={0.898,0.357,0.659},professionSkillLine=755},
    {type="currency",id=3266,labelOverride="Tailoring",color={0.898,0.357,0.659},professionSkillLine=197},
    {type="currency",id=3258,labelOverride="Enchanting",color={0.898,0.357,0.659},professionSkillLine=333},
    {type="currency",id=3256,labelOverride="Alchemy",color={0.898,0.357,0.659},professionSkillLine=171},
    {type="currency",id=3261,labelOverride="Inscription",color={0.898,0.357,0.659},professionSkillLine=773},
    {type="currency",id=3257,labelOverride="Blacksmithing",color={0.898,0.357,0.659},professionSkillLine=164},
    {type="currency",id=3263,labelOverride="Leatherworking",color={0.898,0.357,0.659},professionSkillLine=165},
    {type="currency",id=3259,labelOverride="Engineering",color={0.898,0.357,0.659},professionSkillLine=202},
    {type="currency",id=3264,labelOverride="Mining",color={0.898,0.357,0.659},professionSkillLine=186},
    {type="currency",id=3260,labelOverride="Herbalism",color={0.898,0.357,0.659},professionSkillLine=182},
    {type="currency",id=3265,labelOverride="Skinning",color={0.898,0.357,0.659},professionSkillLine=393},
  }},
}
