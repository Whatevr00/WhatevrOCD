local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local core={}
local configuration,controller={},nil
local domains={active=true}
function domains:RegisterDomain(_,_,defaults) self.defaults=defaults end
function domains:Get(_,key) if configuration[key]~=nil then return configuration[key] end return self.defaults[key] end
function domains:IsEnabled(_,key) return self.active and self:Get(nil,key)==true end
function domains:RegisterController(_,value) controller=value end
core.FeatureDomains=domains
core.QualityOfLife={SetCVar=function() end,RestoreCVars=function() end}
core.SafeCall=function(fn,...) if type(fn)=="function" then return pcall(fn,...) end return false end
core.SafeCallValues=function(fn,...) if type(fn)=="function" then local ok,value=pcall(fn,...);if ok then return value end end end
function core:CancelDeferredOwner() end
function core:RunProtected(_,_,fn) fn() end
local frame={events={}}
function frame:SetScript(_,fn) self.callback=fn end
function frame:RegisterEvent(event) self.events[event]=true end
function frame:RegisterUnitEvent(event) self.events[event]=true end
function frame:UnregisterAllEvents() self.events={} end
CreateFrame=function() return frame end
local muted,calls={},0
MuteSoundFile=function(id) muted[id]=true;calls=calls+1 end
UnmuteSoundFile=function(id) muted[id]=nil end
for _,file in ipairs({"WhatevrPresets.lua","WhatevrAudio.lua"}) do assert(loadfile(file))("WhatevrOCD",core) end
assert(#core.LeatrixPreset.sounds==67,"catalog must reuse existing matches and add 25 groups")
local keys={}
for _,group in ipairs(core.LeatrixPreset.sounds) do
  assert(not keys[group.key],"sound controls must be unique");keys[group.key]=true
  assert(domains.defaults[group.key],"every selected group must default enabled")
end
controller.Initialize()
for _,id in ipairs({567612,551168,561144,5769388,7271224,7251817,2925336,5839837,5858404,5835268}) do
  assert(muted[id],"selected eating, class and dungeon sound must be muted: "..id)
end
assert(not frame.events.PLAYER_REGEN_DISABLED and not frame.events.PLAYER_REGEN_ENABLED,"unconditional sound selections must not add combat handlers")
local initial=calls;controller.Apply();assert(calls==initial,"unchanged configuration must not repeat native mute calls")
configuration.classSounds=false;controller.Apply()
assert(not muted[551168] and muted[567612] and muted[5858404],"class gate must affect only class sounds")
configuration.dungeonSounds=false;controller.Apply()
assert(not muted[5858404] and muted[567612],"dungeon gate must affect only dungeon dialogue")
configuration.classSounds=true;configuration.dungeonSounds=true;controller.Apply()
assert(muted[551168] and muted[5858404],"reenabling must restore selected groups")
configuration.sounds_misc_eating=false;controller.Apply()
assert(not muted[567612] and muted[551168],"individual checkbox must release only its sound selection")
local shared
local chimes,dreadwake
for _,group in ipairs(core.LeatrixPreset.sounds) do
  if group.key=="MuteChimes" then chimes=group end
  if group.key=="sounds_mounts_mount_the_dreadwake" then dreadwake=group end
end
for _,id in ipairs(chimes.ids) do for _,other in ipairs(dreadwake.ids) do if id==other then shared=id end end end
assert(shared,"fixture must exercise a real overlapping sound file")
configuration.sounds_mounts_mount_the_dreadwake=false;controller.Apply()
assert(muted[shared],"disabling Dreadwake must retain sound files still muted by Chimes")
configuration.MuteChimes=false;controller.Apply()
assert(not muted[shared],"last owner must release a shared sound")
controller.Disable();assert(not next(muted),"shutdown must release every sound owned by this controller")
print("EnhanceQoL selected sound migration tests passed")
