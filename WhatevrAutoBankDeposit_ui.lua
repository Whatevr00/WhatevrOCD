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
  page.lists = {}
  local function Create(destination, title, note)
    return manager:CreateItemList(page, {
      title=title, note=note,
      emptyText=destination == "personal" and "No character-only deposits" or "No Warband deposits",
      emptyHint="Add an item above or drag one into this list.",
      placeholder="Item ID or item link", dragHint="",
      quietRemove=true, removeText="Remove", feedbackDuration=2,
      removeTooltipTitle="Remove deposit assignment",
      removeTooltipText="Removes the deposit assignment. Keeps the item.",
      setEnabled=function(value) bankDeposit:SetDestinationEnabled(destination,value) end,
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
  page.lists.warband = Create("warband", "Warband Deposits", "Shared across your Warband.")
  page.lists.warband:SetPoint("TOPLEFT", 0, 0); page.lists.warband:SetPoint("BOTTOMRIGHT", page, "BOTTOM", -14, 0)
  page.lists.personal = Create("personal", function() return manager:GetCharacterListTitle("Deposits") end, "Saved for this character only.")
  page.lists.personal:ClearAllPoints(); page.lists.personal:SetPoint("TOPLEFT", page, "TOP", 14, 0)
  page.lists.personal:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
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

