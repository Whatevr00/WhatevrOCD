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
  local description = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  description:SetPoint("BOTTOMLEFT", 0, 0); description:SetPoint("BOTTOMRIGHT", 0, 0); description:SetJustifyH("LEFT")
  description:SetText("Assigning an item to one junk list removes it from the other. Deposits and Restocking always take priority.")
  page.lists = {}
  local function Create(scope, title, note)
    return manager:CreateItemList(page, {
      title=title, note=note, emptyText="No items marked as junk.",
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
  page.lists.warband = Create("warband", "Warband Junk", "Junk list synced across your Warband.")
  page.lists.warband:SetPoint("TOPLEFT", 0, 0); page.lists.warband:SetPoint("BOTTOMLEFT", description, "TOPLEFT", 0, 14)
  page.lists.character = Create("character", "Character Junk", "Junk list saved for this character only.")
  page.lists.character:ClearAllPoints(); page.lists.character:SetPoint("TOPLEFT", page.lists.warband, "TOPRIGHT", 28, 0)
  page.lists.character:SetPoint("BOTTOMLEFT", page.lists.warband, "BOTTOMRIGHT", 28, 0)
  function page:Refresh()
    self.lists.warband:Refresh()
    self.lists.character:Refresh()
  end
  function page:ContainsItem(itemID) return junk:IsManualJunk(itemID) end
  return page
end

manager:RegisterPage("junk", 10, CreatePage)

function junk:OnItemData(itemID)
  if itemID then manager:InvalidateItem(itemID) end
end

function junk:ShowExport(scope)
  if not manager:IsEnabled() then return end
  local label = scope == "warband" and "Warband Junk" or "Character Junk"
  manager:ShowExport({ title="Export " .. label, instructions="One item ID per line. Press Ctrl+C to copy the selected list.", text=self:ExportItems(scope) })
end

function junk:ShowImport(scope)
  if not manager:IsEnabled() then return end
  local label = scope == "warband" and "Warband Junk" or "Character Junk"
  manager:ShowImport({
    title="Import " .. label,
    instructions="Paste one item ID or item link per line, then click Import List.",
    actionText="Import List",
    import=function(text) return junk:ImportItems(text, scope) end,
    summary=function(result)
      manager:InvalidateItems(result.changedItems)
      return ("|cff80ff80Added %d.|r |cffffcc00Duplicates %d; ownership conflicts %d; invalid %d.|r")
        :format(result.added, result.duplicate, result.conflict, result.invalid)
    end,
  })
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
    merchantButton:SetText("Inventory Manager")
    merchantButton:SetScript("OnClick", function() manager:Toggle("junk") end)
  end
  merchantButton:ClearAllPoints()
  local dropdown = MerchantFrame.FilterDropdown or MerchantFrameLootFilter
  if dropdown then merchantButton:SetPoint("RIGHT", dropdown, "LEFT", -8, 0)
  else merchantButton:SetPoint("TOPRIGHT", MerchantFrame, "TOPRIGHT", -292, -58) end
  merchantButton:SetShown(self:GetSetting("showMerchantButton"))
end
