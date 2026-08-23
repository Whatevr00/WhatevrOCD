local _, core = ...
local junk = core.AutoJunkLoot
if not junk or not junk.Rules then return end

local pluginID = "whatevrocd_auto_junk_loot"
local registered = false

function junk:RegisterBaganatorPlugin()
  if registered then return true end
  if not Baganator or not Baganator.API or type(Baganator.API.RegisterJunkPlugin) ~= "function" then
    return false
  end
  Baganator.API.RegisterJunkPlugin("WhatevrOCD Auto Junk Loot", pluginID, function(bagID, slotID, _, _)
    if not junk.enabled then return false end
    local decision = junk.Rules:Classify(bagID, slotID)
    return decision == "sell"
  end)
  registered = true
  return true
end

function junk:RequestBaganatorRefresh()
  if registered and core.RequestBaganatorRefresh then core:RequestBaganatorRefresh() end
end
