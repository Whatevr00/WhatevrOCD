-- Paragon Reputation bar integration for WhatevrOCD
-- Based on Paragon Reputation 1.78 by Fail US-Ragnaros

local _,core = ...

local initialized = false

local function CreateBarOverlay(bar)
  local overlay = CreateFrame("Frame",nil,bar)
  overlay:SetAllPoints(bar)
  overlay:SetFrameLevel(bar:GetFrameLevel())

  overlay.bar = overlay:CreateTexture(nil,"ARTWORK")
  local texture = bar:GetStatusBarTexture():GetTexture()
  bar.LeftTexture:SetDrawLayer("ARTWORK",1)
  bar.RightTexture:SetDrawLayer("ARTWORK",1)
  overlay.bar:SetTexture(texture == 136570 and "Interface\\TARGETINGFRAME\\UI-StatusBar" or texture)
  overlay.bar:SetPoint("TOP",overlay)
  overlay.bar:SetPoint("BOTTOM",overlay)
  overlay.bar:SetPoint("LEFT",overlay)

  overlay.edge = overlay:CreateTexture(nil,"ARTWORK")
  overlay.edge:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
  overlay.edge:SetPoint("CENTER",overlay.bar,"RIGHT")
  overlay.edge:SetBlendMode("ADD")
  overlay.edge:SetSize(38,38)

  bar.WhatevrOCDParagonOverlay = overlay
end

function core:InitializeParagonReputation()
  if initialized then
    return
  end
  initialized = true

  local function UpdateBar(self)
    if not self.Content or not self.Content.ReputationBar then
      return
    end

    local reputationBar = self.Content.ReputationBar
    local overlay = reputationBar.WhatevrOCDParagonOverlay

    if self.factionID and C_Reputation.IsFactionParagonForCurrentPlayer(self.factionID) then
      local currentValue,threshold,_,hasRewardPending = C_Reputation.GetFactionParagonInfo(self.factionID)
      local r,g,b = 0,.5,.9
      local value = currentValue%threshold

      if hasRewardPending then
        self.Content.ParagonIcon.factionID = self.factionID
        self.Content.ParagonIcon:SetPoint("CENTER",self,"RIGHT",4,0)
        self.Content.ParagonIcon.Glow:SetShown(true)
        self.Content.ParagonIcon.Check:SetShown(true)
        self.Content.ParagonIcon:Show()

        local over = math.max(value,1)/threshold
        if not overlay then
          CreateBarOverlay(reputationBar)
          overlay = reputationBar.WhatevrOCDParagonOverlay
        end
        overlay:Show()
        overlay.bar:SetWidth(overlay:GetWidth()*over)
        overlay.bar:SetVertexColor(r+.15,g+.15,b+.15)
        overlay.edge:SetVertexColor(r+.25,g+.25,b+.25,(over > .05 and .75) or 0)
        value = value+threshold
      else
        self.Content.ParagonIcon:Hide()
        if overlay then
          overlay:Hide()
        end
      end

      reputationBar:SetMinMaxValues(0,threshold)
      reputationBar:SetValue(value)
      reputationBar:SetStatusBarColor(r,g,b)
      reputationBar.barProgressText = HIGHLIGHT_FONT_COLOR_CODE.." "..format(REPUTATION_PROGRESS_FORMAT,BreakUpLargeNumbers(value),BreakUpLargeNumbers(threshold))..FONT_COLOR_CODE_CLOSE
      reputationBar.BarText:SetText("Paragon")
      reputationBar.reputationStandingText = "Paragon"
    elseif overlay then
      overlay:Hide()
    end
  end

  for _,child in ipairs({ReputationFrame.ScrollBox.ScrollTarget:GetChildren()}) do
    UpdateBar(child)
  end
  hooksecurefunc(ReputationEntryMixin,"Initialize",UpdateBar)
end
