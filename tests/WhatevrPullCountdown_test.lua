local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local controller,defaults
local enabled=true
local seconds=10
local domains={active=true}
function domains:RegisterDomain(_,_,value) defaults=value end
function domains:RegisterController(_,value) controller=value end
function domains:IsEnabled(_,key) return self.active and enabled and key=="pullTimer" end
function domains:Get(_,key) if key=="pullSeconds" then return seconds end return defaults[key] end
local events={}
CreateFrame=function()
  function events:SetScript(_,fn) self.callback=fn end
  function events:RegisterEvent() end
  function events:UnregisterAllEvents() end
  return events
end
SlashCmdList={};hash_SlashCmdList={}
local subcommands={}
local core={FeatureDomains=domains}
function core.SafeCall(fn,...) if type(fn)=="function" then return pcall(fn,...) end return false end
function core:RunProtected(_,_,fn) fn() end
function core:RegisterSlashSubcommand(command,fn) assert(not subcommands[command]);subcommands[command]=fn end
function core:UnregisterSlashSubcommand(command,fn) if subcommands[command]==fn then subcommands[command]=nil end end
function core:Defer(_,_,fn) fn() end
function core:CancelDeferredOwner() end
local warnings=0
function core:PrintWarning() warnings=warnings+1 end
local combat=false
InCombatLockdown=function() return combat end
local counts={}
C_PartyInfo={DoCountdown=function(value) counts[#counts+1]=value end}
Constants={PartyCountdownConstants={MaxCountdownSeconds=600}}
assert(loadfile("WhatevrShortcuts.lua"))("WhatevrOCD",core)
assert(defaults.pullTimer and defaults.pullSeconds==10,"pull command and default duration must migrate enabled")
controller.Initialize()
local handler=SlashCmdList.WHATEVROCDSHORTCUTPULLTIMER
assert(handler and SLASH_WHATEVROCDSHORTCUTPULLTIMER1=="/pull")
handler("");assert(counts[#counts]==10,"no argument must use the migrated default")
handler("5");assert(counts[#counts]==5,"explicit duration must be used")
subcommands.pull("pull 7");assert(counts[#counts]==7,"the core subcommand must accept the full dispatched message")
subcommands.pull("pull");assert(counts[#counts]==10)
handler("0");assert(counts[#counts]==0,"zero must be forwarded to the native cancellation API")
handler("-5");assert(counts[#counts]==0)
handler("99999");assert(counts[#counts]==600,"countdowns must respect the client maximum")
handler("4.9");assert(counts[#counts]==4)
seconds=12;handler("invalid");assert(counts[#counts]==12,"invalid input must use the saved default")
local before=#counts;combat=true;handler("5");assert(#counts==before and warnings==1,"combat must block the countdown and explain why")
combat=false
local other=function() end
SLASH_OTHERPULL1="/pull";SlashCmdList.OTHERPULL=other
controller.Apply()
assert(not SlashCmdList.WHATEVROCDSHORTCUTPULLTIMER and SLASH_OTHERPULL1=="/pull" and SlashCmdList.OTHERPULL==other,"another command owner must be preserved")
assert(subcommands.pull,"the /what pull fallback must remain available")
subcommands.pull("pull 3");assert(counts[#counts]==3)
enabled=false;controller.Apply();assert(not subcommands.pull and SlashCmdList.OTHERPULL==other)
before=#counts;handler("5");assert(#counts==before,"an old cached handler must stop working when disabled")
SLASH_OTHERPULL1=nil;SlashCmdList.OTHERPULL=nil;enabled=true;controller.Apply()
assert(SlashCmdList.WHATEVROCDSHORTCUTPULLTIMER)
hash_SlashCmdList["/PULL"]=SlashCmdList.WHATEVROCDSHORTCUTPULLTIMER
domains.active=false;controller.Disable()
assert(not subcommands.pull and not SLASH_WHATEVROCDSHORTCUTPULLTIMER1 and not hash_SlashCmdList["/PULL"],"shutdown must release aliases and cached command ownership")
print("Pull countdown migration tests passed")
