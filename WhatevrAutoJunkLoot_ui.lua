local _, core = ...
local junk = core.AutoJunkLoot
local manager = core.InventoryManager
if not junk or not manager then return end

local merchantButton

local function FailureText(reason)
  return reason == "bank-managed"
    and "|cffff6060Item is managed on the Deposits or Restocking tab.|r"
    or "|cffff6060Enter a valid item ID or item link.|r"
end

local function CreatePage(parent)
  local page = CreateFrame("Frame", nil, parent)
  page.lists = {}
  local function Create(scope, title, note)
    return manager:CreateItemList(page, {
      title=title, note=note,
      emptyText=scope == "character" and "No character-only junk" or "No Warband junk",
      emptyHint="Add an item above or drag one into this list.",
      placeholder="Item ID or item link", dragHint="",
      quietRemove=true, removeText="Remove", feedbackDuration=2,
      getItems=function() return junk:GetList(scope) end,
      add=function(value)
        local itemID, duplicate, _, reason = junk:AddItem(value, scope)
        return itemID ~= nil and reason == nil, duplicate, reason, itemID
      end,
      remove=function(itemID) return junk:RemoveItem(itemID, scope) end,
      failureText=FailureText,
      successText=function(duplicate)
        return duplicate and "|cffffcc00Item is already on this list.|r"
          or "|cff80ff80Item marked as junk; the other junk assignment was removed.|r"
      end,
      externalRefresh=true,
    })
  end
  page.lists.warband = Create("warband", "Warband Junk", "Shared across your Warband.")
  page.lists.warband:SetPoint("TOPLEFT", 0, 0); page.lists.warband:SetPoint("BOTTOMRIGHT", page, "BOTTOM", -14, 0)
  page.lists.character = Create("character", function() return manager:GetCharacterListTitle("Junk") end, "Saved for this character only.")
  page.lists.character:ClearAllPoints(); page.lists.character:SetPoint("TOPLEFT", page, "TOP", 14, 0)
  page.lists.character:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
  function page:Refresh()
    self.lists.warband:Refresh()
    self.lists.character:Refresh()
  end
  function page:ContainsItem(itemID) return junk:IsManualJunk(itemID) end
  return page
end

manager:RegisterPage("junk", 10, CreatePage)

function junk:ShowExport(scope)
  if not manager:IsEnabled() then return end
  local label = scope == "warband" and "Warband Junk" or "Character Junk"
  manager:ShowExport({ title="Export " .. label, instructions="One item ID per line. Press Ctrl+C to copy the selected list.", text=self:ExportItems(scope) })
end

function junk:UpdateMerchantButton()
  if not MerchantFrame then return end
  if not manager:IsEnabled() then
    if merchantButton then merchantButton:Hide() end
    return
  end
  if not merchantButton then
    merchantButton = CreateFrame("Button", nil, MerchantFrame, "SharedButtonTemplate")
    merchantButton:SetSize(128, 32)
    merchantButton:SetText("Junk List")
    merchantButton:SetScript("OnClick", function() manager:Toggle("junk") end)
  end
  merchantButton:ClearAllPoints()
  local dropdown = MerchantFrame.FilterDropdown or MerchantFrameLootFilter
  if dropdown then merchantButton:SetPoint("RIGHT", dropdown, "LEFT", -8, 0)
  else merchantButton:SetPoint("TOPRIGHT", MerchantFrame, "TOPRIGHT", -292, -58) end
  merchantButton:SetShown(self:GetSetting("showMerchantButton"))
end
