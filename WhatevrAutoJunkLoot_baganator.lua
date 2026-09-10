local _, core = ...
local junk = core.AutoJunkLoot
if not junk or not junk.Rules then return end

local pluginID = "whatevrocd_auto_junk_loot"
local registered = false

local function ClassifyForBaganator(bagID, slotID)
  if not junk.enabled then return false end
  local succeeded, decision = core:RunProtected("baganator.junkClassification",
    "Baganator junk classification", function() return junk.Rules:Classify(bagID, slotID) end)
  return succeeded and decision == "sell" or false
end

function junk:RegisterBaganatorPlugin()
  if registered then return true end
  if not Baganator or not Baganator.API or type(Baganator.API.RegisterJunkPlugin) ~= "function" then
    return false
  end
  registered = pcall(Baganator.API.RegisterJunkPlugin, "WhatevrOCD Auto Junk Loot", pluginID, ClassifyForBaganator)
  return registered
end

function junk:RequestBaganatorRefresh()
  if registered and core.RequestBaganatorRefresh then core:RequestBaganatorRefresh() end
end
