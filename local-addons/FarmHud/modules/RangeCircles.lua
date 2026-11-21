-- Draw configurable gathering and healing range circles with pooled line segments.

local _, ns = ...;
local L = ns.L;

local maxYards = 40/0.2047; -- Convert the 40-yard healing radius to the full HUD scale.
local hcScale = 0.2047; -- Scale corresponding to a 40-yard healing radius.
local gcScale = {
	0.45, -- Base gathering-circle scale.
	0.60, -- Gathering-circle scale for continent map 1978.
		  -- Use this scale for continent map 1978.
	0.80, -- Gathering-circle scale for continent map 2274 and later supported maps.
		  -- Use this scale for continent map 2274 and later supported maps.
}

local updateOptions
local module = {
	dbDefaults = {
		-- Saved circle fields: name, visible, color, scale, thickness, lineScale, onMinimap.
		{"GatherCircle",true,{0,1,0,0.35},false,2,1,true},
		{"HealCircle",true,{0,.7,1,0.35},false,2,1,true},
		{false,true,{1,1,1,0.5},0.5,2,1,false},
	},
	OnShow = {frame="FarmHudRangeCircles",func="Update"},
	OnHide = {frame="FarmHudRangeCircles",func="Update"},
	Update = {frame="FarmHudRangeCircles",func="Update"},
	events = {}
}

local function UpdateCircle(parent,circleType,index,force)
	local label,scale,show,color,circle,thick,lineScale,onMinimap,_
	if circleType=="default" then
		local currentContinent = ns.GetContinentID() or 0;
		label,show,color,_,thick,lineScale,onMinimap = unpack(FarmHudDB.defaultCircles[index]);
		if index==1 then
			scale = gcScale[1];
			if currentContinent==1978 then
				scale = gcScale[2];
			elseif currentContinent>=2274 and currentContinent<=2393 then -- Use the enlarged scale for these maps.
				scale = gcScale[3];
			elseif currentContinent>2393 then
				scale = gcScale[2];
			end
		elseif index==2 then
			scale = hcScale;
		end
		if parent.CirclesDefault[index]==nil then
			parent.CirclesDefault[index] = CreateFrame("Frame",nil,parent,"FarmHudCircleLineTemplate")
		end
		circle = parent.CirclesDefault[index];
	elseif circleType=="custom" then
		label,show,color,scale,thick,lineScale,onMinimap = unpack(FarmHudDB.rangeCircles[index]);
		if parent.CirclesCustom[index]==nil then
			if #parent.CirclesCustomUnused>0 then
				tinsert(parent.CirclesCustom,tremove(parent.CirclesCustomUnused,1));
			else
				parent.CirclesCustom[index] = CreateFrame("Frame",nil,parent,"FarmHudCircleLineTemplate")
			end
		end
		circle = parent.CirclesCustom[index];
	end
	if parent.currentParent=="Minimap" and lineScale==1 then
		lineScale=2; -- Enlarge the minimap circle to retain a visible outline.
	end
	circle.info = {}
	circle.info.type = circleType
	circle.info.index = index
	circle.info.label = label
	circle.info.scale = scale
	circle.info.lineScale = lineScale;
	circle.info.color = color
	circle.info.thickness = thick or 1;
	circle.info.onMinimap = onMinimap;

	circle:UpdateDraw(force);
	local cParent = parent.currentParent
	circle:SetShown((cParent=="Minimap" and onMinimap) or (cParent=="FarmHud" and show));
	circle.dirty = nil
end

FarmHudRangeCirclesMixin = {}

function FarmHudRangeCirclesMixin:Update(force)
	self.currentParent=FarmHud:IsShown() and "FarmHud" or "Minimap";
	if self:GetParent()~=_G[self.currentParent] then
		self:SetParent(_G[self.currentParent])
		self:ClearAllPoints();
		self:SetPoint("CENTER")
	end

	local s = min(_G[self.currentParent]:GetSize());
	self:SetSize(s,s);

	force = force or self.lastSize ~= s;
	self.lastSize = s;
	if not self.CirclesDefault then
		self.CirclesDefault = {}
		self.CirclesCustom = {};
		self.CirclesCustomUnused = {};
	end
	for i=1, #self.CirclesCustom do
		self.CirclesCustom[i].dirty=true
	end
	for index=1, #FarmHudDB.defaultCircles do
		UpdateCircle(self,"default",index,force)
	end
	for index=1, #FarmHudDB.rangeCircles do
		UpdateCircle(self,"custom",index,force)
	end
	for i=#self.CirclesCustom, 1, -1 do
		if self.CirclesCustom[i].dirty then
			self.CirclesCustom[i]:Hide()
			tinsert(self.CirclesCustomUnused,tremove(self.CirclesCustom,i));
		end
	end
end

local function opt(info,value,...)
	local key = info[#info];
	local circleType,circleIndex = info[#info-1]:match("^(.+)_(%d+)$"); circleIndex=tonumber(circleIndex);
	local keyIndex = { CircleName=1, CircleShow=2, CircleColor=3, CircleYards=4, CircleLineThickness=5, CircleLineScale=6, CircleMinimap=7 };
	local tbl = FarmHudDB[circleType=="default" and "defaultCircles" or "rangeCircles"];

	if value~=nil then
		if (...) then
			value = {value,...}
		end
		if keyIndex[key]==4 then
			value = value/maxYards; -- Store the displayed yard value as an internal scale.
		end
		tbl[circleIndex][keyIndex[key]] = value;
		updateOptions()
		FarmHudRangeCircles:Update()
		return
	end

	local result = tbl[circleIndex][keyIndex[key]];
	local defCircle = module.dbDefaults[circleType~="default" and 3 or circleIndex];

	if circleType and circleIndex and #tbl[circleIndex]~=#defCircle then
		-- Extend saved circle entries with missing fields from the current defaults.
		for i=1, #defCircle do
			if tbl[circleIndex][i]==nil then
				tbl[circleIndex][i] = defCircle[i];
			end
		end
	end

	if keyIndex[key]==4 then
		result = result*maxYards; -- Convert the stored scale back to yards for the control.
	end
	if type(result)=="table" then
		return unpack(result)
	end

	return result
end

local function func(info)
	local circleType,circleIndex = info[#info-1]:match("^(.+)_(%d+)$"); circleIndex=tonumber(circleIndex);
	if circleType=="circle" and info[#info]=="CircleDelete" and circleIndex and FarmHudDB.rangeCircles[circleIndex] then
		tremove(FarmHudDB.rangeCircles,circleIndex)
	elseif circleType=="default" and info[#info]=="CircleResetColor" then
		FarmHudDB.defaultCircles[circleIndex][3] = CopyTable(module.dbDefaults[circleIndex][3])
	end
	updateOptions();
	FarmHudRangeCircles:Update(true);
end

local options = {
	rangeCircles = {
		type = "group", order = 2,
		name = L["RangeCircles"],
		args = {
			welcome = {
				type = "description", fontSize = "large", order = 1,
				name = L["RangeCirclesWelcome"]
			},
			desc = {
				type = "description", fontSize = "medium", order = 2,
				name = L["RangeCirclesDesc"]
			},
			defaultCirclesHeader = {
				type="header", order = 3,
				name=DEFAULT,
			},
			defaultCircles = {
				type = "group", order = 4, inline = true,
				name = "",
				get = opt,
				set = opt,
				func = func,
				args = {}
			},
			customCirclesHeader = {
				type="header", order = 5,
				name=CHANNEL_CATEGORY_CUSTOM or VIDEO_QUALITY_LABEL6,
			},
			add_circle = {
				type = "execute", order = 6,
				name = ADD,
			},
			customCircles = {
				type = "group", order = 7, inline = true,
				name = "",
				get = opt,
				set = opt,
				func = func,
				args = {}
			}
		}
	}
}

local defaultCircleTpl = {
	type = "group", order = 0, inline=true,
	name = "",
	args = {
		CircleShow = {
			type = "toggle", order = 1,
			name = SHOW, desc = L["RangeCircleShowDesc"]
		},
		CircleMinimap = {
			type = "toggle", order = 2,
			name =  MINIMAP_LABEL , desc = L["RangeCircleShowOnMinimapDesc"]
		},

		CircleColor = {
			type = "color", order = 3,
			name = COLOR, desc = L["RangeCircleColorDesc"],
			hasAlpha = true
		},
		CircleResetColor = {
			type = "execute", order = 4,
			name = L["ResetColor"],
		},

		CircleLineThickness = {
			type = "range", order = 5, width = "double",
			name = L["RangeCircleLineThickness"], desc=L["RangeCircleLineThicknessDesc"],
			min=1, max=15, step=1,
		},

	}
}

local customCircleTpl = {
	type = "group", order = 0, inline=true,
	name = "",
	args = {
		CircleShow = CopyTable(defaultCircleTpl.args.CircleShow),
		CircleMinimap = CopyTable(defaultCircleTpl.args.CircleMinimap),

		CircleColor = CopyTable(defaultCircleTpl.args.CircleColor),
		CircleName = {
			type = "input", order = 4,
			name = NAME, desc = L["RangeCircleNameDesc"]
		},

		CircleLineThickness = CopyTable(defaultCircleTpl.args.CircleLineThickness),

		CircleYards = {
			type = "range", order = 6, width = "double",
			name = L["Range"], desc = L["RangeCircleYardsDesc"],
			min=5, max=floor(maxYards), step=1
		},

		hidden_separator = {
			type = "description", order=-2, width="full", fontSize="large",
			name = " "
		},

		CircleDelete = {
			type = "execute", order = -1,
			name = DELETE, desc = L["RangeCircleDeleteDesc"]
		},
	}
}

function updateOptions(oPrefix,oTbl,dbTbl,tpl)
	if not oTbl then
		if #options.rangeCircles.args.defaultCircles==0 then
			if FarmHudDB.defaultCircles==nil then
				ns:debugPrint("defaultCircles nil")
			end
			updateOptions(
				"default",
				options.rangeCircles.args.defaultCircles,
				FarmHudDB.defaultCircles,
				defaultCircleTpl
			)
		end
		if FarmHudDB.rangeCircles==nil then
			ns:debugPrint("rangeCircles nil")
		end
		updateOptions(
			"circle",
			options.rangeCircles.args.customCircles,
			FarmHudDB.rangeCircles,
			customCircleTpl
		)
		return;
	end
	wipe(oTbl.args);
	for i,v in ipairs(dbTbl) do
		oTbl.args[oPrefix.."_"..i] = CopyTable(tpl);
		oTbl.args[oPrefix.."_"..i].name =  L[v[1]] or v[1];
		oTbl.args[oPrefix.."_"..i].order = i + (oPrefix=="default" and 0 or 20);
	end
end

function options.rangeCircles.args.add_circle.func(info)
	local n = #FarmHudDB.rangeCircles + 1;
	local tmp = CopyTable(module.dbDefaults[3]);
	tmp[1] = (SELF_HIGHLIGHT_MODE_CIRCLE or L["Circle"]).." "..n;
	tinsert(FarmHudDB.rangeCircles,tmp)
	updateOptions();
	FarmHudRangeCircles:Update(true);
end

function module.AddOptions()
	return options
end

function module.events.PLAYER_LOGIN()
	if not FarmHudDB.defaultCircles then
		FarmHudDB.defaultCircles = {}
	end
	if not FarmHudDB.rangeCircles then
		FarmHudDB.rangeCircles = {}
	end
	if not FarmHudDB.defaultCircles[1] then
		FarmHudDB.defaultCircles[1] = CopyTable(module.dbDefaults[1])
	end
	if not FarmHudDB.defaultCircles[2] then
		FarmHudDB.defaultCircles[2] = CopyTable(module.dbDefaults[2])
	end
	updateOptions()
	hooksecurefunc(FarmHud,"SetScales",function()
		FarmHudRangeCircles:Update(true)
	end)
	FarmHudRangeCircles:Update();
end

function module.events.PLAYER_ENTERING_WORLD()
	if FarmHud:IsVisible() then
		C_Timer.After(.3,function()
			FarmHudRangeCircles:Update();
		end);
	end
end

function module.events.ZONE_CHANGED()
	if not FarmHud.playerIsLoggedIn then return end
	FarmHudRangeCircles:Update()
end

-- Draw pooled line segments for FarmHudCircleLineTemplate.

FarmHudCircleLineMixin = {}
FarmHudCircleLineMixin.info = {
	label = "dummy",
	steps = 48,
	color = {1,1,1,.3},
	scale = .5,
	lineScale = 1,
	thickness = 1,
};

local function GetRadiusAndSteps(self)
	-- Scale the parent to 25% for smoother lines, so calculations use a radius
-- four times the displayed radius.
	local diameter = FarmHudRangeCircles:GetHeight();
	local radius = diameter/2*self.info.scale;

	-- Calculate the segment count and angular step for this circle.
	local Steps = floor(360/2*self.info.scale)
	local s = 48;
	Steps = (Steps<32 and 32) or (Steps<s and s) or floor(Steps/s)*s;
	local step = math.pi * 2 / Steps;

	return radius, Steps, step;
end

function FarmHudCircleLineMixin:UpdateDraw(force)
	-- Allocate the pool used to retain reusable line segments.
	if not self.linePool then
		self.linePool={};
		self.linePoolUnused={};
	end

	-- Mark pooled segments unused before selecting the current circle's segments.
	for i=1, #self.linePool do
		self.linePool[i].dirty=true;
	end

	if self.info.lineScale==nil then
		self.info.lineScale = 1;
	end
	local radius, Steps, step = GetRadiusAndSteps(self)
	local half_step = step*self.info.lineScale/2;

	-- Check which line properties changed before updating the segment.
	local updateLine,updateThickness,updateColor = force or false,force or false,force or false;
	if self.linePool[1] then
		local line = self.linePool[1];
		if line.info.scale~=self.info.scale or line.info.steps~=Steps or line.info.lineScale~=self.info.lineScale then
			updateLine = true;
		end
		if line.info.thickness~=self.info.thickness then
			updateThickness = true;
		end
		local c1, c2 = line.info.color,self.info.color;
		if c1[1]~=c2[1] or c1[2]~=c2[2] or c1[3]~=c2[3] or c1[4]~=c2[4] then
			updateColor = true;
		end
	else
		updateLine,updateColor = true,true;
	end

	for i=0, Steps-1 do
		local lineIndex = i+1;
		local angle = i*step;

		local forceUpdate,circleLine = false,self.linePool[lineIndex];
		if not circleLine and #self.linePoolUnused>0 then
			circleLine = tremove(self.linePoolUnused,1);
			tinsert(self.linePool,circleLine);
			forceUpdate = true;
		elseif not circleLine then

			circleLine = self:CreateLine();
			circleLine.info = {}
			tinsert(self.linePool,circleLine)
			forceUpdate = true;
		end

		if circleLine and not circleLine:IsShown() then
			forceUpdate = true;
		end

		if updateLine or forceUpdate then
			circleLine:SetStartPoint("CENTER", self, radius*math.cos(angle-half_step), radius*math.sin(angle-half_step));
			circleLine:SetEndPoint(  "CENTER", self, radius*math.cos(angle+half_step), radius*math.sin(angle+half_step));
			circleLine:Show();
			circleLine.info.steps = Steps;
			circleLine.info.scale = self.info.scale;
			circleLine.info.lineScale = self.info.lineScale;
		end

		if updateThickness or forceUpdate then
			-- Use four times the desired line thickness to compensate for the parent's 25% scale.
			circleLine:SetThickness(self.info.thickness)
			circleLine.info.thickness = self.info.thickness;
		end

		if updateColor or forceUpdate then
			circleLine:SetColorTexture(unpack(self.info.color))
			circleLine.info.color = CopyTable(self.info.color);
		end
		circleLine.dirty=nil;
	end

	-- Hide pooled segments not used by the current circle.
	for i=#self.linePool, 1, -1 do
		local line = self.linePool[i];
		if line.dirty==true then
			line:Hide();
			wipe(line.info)
			line.dirty=nil;
			tinsert(self.linePoolUnused,tremove(self.linePool,i))
		end
	end
end

ns.modules["RangeCircles"] = module;
