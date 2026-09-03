local _, core = ...
local bankDeposit = core.AutoBankDeposit
local manager = core.InventoryManager
if not bankDeposit or not manager then return end

local function FailureText(reason)
  return reason == "restocking"
    and "|cffff6060Item is managed on the Restocking tab.|r"
    or "|cffff6060Enter a valid item ID or item link.|r"
end

local function CreatePage(parent)
  local page = CreateFrame("Frame", nil, parent)
  local description = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  description:SetPoint("BOTTOMLEFT", 0, 0); description:SetPoint("BOTTOMRIGHT", 0, 0); description:SetJustifyH("LEFT")
  description:SetText("Assign each item to one deposit destination. Items deposit automatically when that bank is available.")
  page.lists = {}
  local function Create(destination, title, note)
    return manager:CreateItemList(page, {
      title=title, note=note,
      getItems=function() return bankDeposit:GetItemSet(destination) end,
      add=function(value)
        local itemID, duplicate, _, reason = bankDeposit:AddItem(value, destination)
        return itemID ~= nil and reason == nil, duplicate, reason, itemID
      end,
      remove=function(itemID) return bankDeposit:RemoveItem(itemID, destination) end,
      failureText=FailureText,
      successText=function(duplicate) return duplicate and "|cffffcc00Item is already assigned.|r" or "|cff80ff80Item assigned.|r" end,
      externalRefresh=true,
    })
  end
  page.lists.warband = Create("warband", "Warband Deposits", "List synced across Warband.")
  page.lists.warband:SetPoint("TOPLEFT", 0, 0); page.lists.warband:SetPoint("BOTTOMLEFT", description, "TOPLEFT", 0, 14)
  page.lists.personal = Create("personal", "Personal Deposits", "List saved as Character only.")
  page.lists.personal:ClearAllPoints(); page.lists.personal:SetPoint("TOPLEFT", page.lists.warband, "TOPRIGHT", 28, 0)
  page.lists.personal:SetPoint("BOTTOMLEFT", page.lists.warband, "BOTTOMRIGHT", 28, 0)
  function page:Refresh()
    self.lists.warband:Refresh()
    self.lists.personal:Refresh()
  end
  function page:ContainsItem(itemID)
    return bankDeposit:GetItemSet("warband")[itemID] == true or bankDeposit:GetItemSet("personal")[itemID] == true
  end
  return page
end

manager:RegisterPage("deposits", 20, CreatePage)

function bankDeposit:ShowExport(destination)
  if not manager:IsEnabled() then return end
  manager:ShowExport({
    title=destination == "personal" and "Export Personal Deposits" or "Export Warband Deposits",
    instructions="One item ID per line. Press Ctrl+C to copy the selected list.",
    text=self:ExportItems(destination),
  })
end

function bankDeposit:ShowImport(destination)
  if not manager:IsEnabled() then return end
  manager:ShowImport({
    title=destination == "personal" and "Import Personal Deposits" or "Import Warband Deposits",
    instructions="Paste one item ID or item link per line, then click Import List.",
    actionText="Import List",
    import=function(text) return bankDeposit:ImportItems(text, destination) end,
    summary=function(result)
      manager:InvalidateItems(result.changed)
      return ("|cff80ff80Added %d.|r |cffffcc00Duplicates %d; restocking conflicts %d; invalid %d.|r")
        :format(result.added, result.duplicate, result.conflict or 0, result.invalid)
    end,
  })
end
