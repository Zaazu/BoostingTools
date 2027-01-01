local _, ns = ...

local FilterPopover = {}
ns.FilterPopover = FilterPopover

local POPOVER_WIDTH = 286
local INNER_WIDTH = POPOVER_WIDTH - 28
local SEGMENT_HEIGHT = 26
local SLIDE_DURATION = 0.14
local CHECKBOX_ROW_HEIGHT = 24

local COLOR_GOLD_BG = { 0.30, 0.23, 0.11, 0.95 }
local COLOR_GOLD_BORDER = { 0.80, 0.64, 0.33, 1.0 }
local COLOR_GOLD_TEXT = { 1.00, 0.82, 0.00 }

local function EaseOutCubic(t)
	local inv = 1 - t
	return 1 - inv * inv * inv
end

local function PlayOptionSound(isOff)
	if ns.UIFormat and ns.UIFormat.PlaySound then
		ns.UIFormat.PlaySound(isOff and "IG_MAINMENU_OPTION_CHECKBOX_OFF" or "IG_MAINMENU_OPTION_CHECKBOX_ON")
	end
end

--- Creates a WoW-styled segmented control with a smooth sliding selection pill.
local function CreateSegmentedControl(parent, width, height)
	local track = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	track:SetSize(width, height)
	track:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 10,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	track:SetBackdropColor(0.05, 0.06, 0.08, 0.95)
	track:SetBackdropBorderColor(0.28, 0.25, 0.20, 0.9)

	local pill = CreateFrame("Frame", nil, track, "BackdropTemplate")
	pill:SetHeight(height - 4)
	pill:SetFrameLevel(track:GetFrameLevel() + 1)
	pill:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 10,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	pill:SetBackdropColor(COLOR_GOLD_BG[1], COLOR_GOLD_BG[2], COLOR_GOLD_BG[3], COLOR_GOLD_BG[4])
	pill:SetBackdropBorderColor(COLOR_GOLD_BORDER[1], COLOR_GOLD_BORDER[2], COLOR_GOLD_BORDER[3], COLOR_GOLD_BORDER[4])

	local sheen = pill:CreateTexture(nil, "ARTWORK")
	sheen:SetHeight(math.floor((height - 6) * 0.45))
	sheen:SetPoint("TOPLEFT", pill, "TOPLEFT", 2, -2)
	sheen:SetPoint("TOPRIGHT", pill, "TOPRIGHT", -2, -2)
	sheen:SetColorTexture(1, 0.94, 0.78, 0.12)
	pill.Sheen = sheen

	track.Pill = pill
	track.Buttons = {}
	track.options = {}
	track.selectedValue = nil
	track.anim = nil

	local function ApplyPillStyle(opt)
		local bg = (opt and opt.bg) or COLOR_GOLD_BG
		local border = (opt and opt.border) or COLOR_GOLD_BORDER
		pill:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 0.95)
		pill:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
	end

	local function LayoutSegmentContent(btn, opt)
		btn.Text:ClearAllPoints()
		if opt.badgeKind and ns.UIFormat and ns.UIFormat.ApplyBadgeIcon(btn.Icon, opt.badgeKind) then
			local iconW = btn.Icon:GetWidth()
			local textW = math.ceil(btn.Text:GetStringWidth())
			local gap = 4
			local totalW = iconW + gap + textW
			local iconOffsetX = -(totalW * 0.5) + (iconW * 0.5)
			btn.Icon:ClearAllPoints()
			btn.Icon:SetPoint("CENTER", btn, "CENTER", iconOffsetX, 0)
			btn.Text:SetPoint("LEFT", btn.Icon, "RIGHT", gap, 0)
		else
			btn.Icon:Hide()
			btn.Text:SetPoint("CENTER", btn, "CENTER", 0, 0)
		end
	end

	local function UpdateButtonColors()
		for i = 1, #track.options do
			local btn = track.Buttons[i]
			local opt = track.options[i]
			local isSelected = opt.value == track.selectedValue
			local isTintedArrow = (opt.badgeKind == "sent" or opt.badgeKind == "received")
			if isSelected then
				local tc = opt.textColor or COLOR_GOLD_TEXT
				btn.Text:SetTextColor(tc[1], tc[2], tc[3])
				if btn.Icon and btn.Icon:IsShown() then
					if isTintedArrow then
						btn.Icon:SetVertexColor(tc[1], tc[2], tc[3], 1.0)
					else
						btn.Icon:SetAlpha(1.0)
					end
				end
			elseif btn.isHovered then
				btn.Text:SetTextColor(0.95, 0.91, 0.80)
				if btn.Icon and btn.Icon:IsShown() then
					if isTintedArrow then
						btn.Icon:SetVertexColor(0.95, 0.91, 0.80, 1.0)
					else
						btn.Icon:SetAlpha(0.92)
					end
				end
			else
				btn.Text:SetTextColor(0.65, 0.63, 0.59)
				if btn.Icon and btn.Icon:IsShown() then
					if isTintedArrow then
						btn.Icon:SetVertexColor(0.65, 0.63, 0.59, 1.0)
					else
						btn.Icon:SetAlpha(0.72)
					end
				end
			end
		end
	end

	local function PositionPill(x, w)
		pill:ClearAllPoints()
		pill:SetPoint("LEFT", track, "LEFT", x, 0)
		pill:SetWidth(w)
		track.currentX = x
		track.currentW = w
	end

	track:SetScript("OnUpdate", function(self, elapsed)
		local anim = self.anim
		if not anim then
			return
		end
		anim.elapsed = anim.elapsed + elapsed
		local progress = math.min(1, anim.elapsed / SLIDE_DURATION)
		local eased = EaseOutCubic(progress)
		local x = anim.fromX + (anim.toX - anim.fromX) * eased
		local w = anim.fromW + (anim.toW - anim.fromW) * eased
		PositionPill(x, w)
		if progress >= 1 then
			self.anim = nil
		end
	end)

	function track:SetValue(value, animate)
		self.selectedValue = value
		local targetIdx = 1
		for i = 1, #self.options do
			if self.options[i].value == value then
				targetIdx = i
				break
			end
		end

		local count = #self.options
		if count == 0 then
			pill:Hide()
			return
		end

		local usableW = width - 4
		local segW = usableW / count
		local targetX = 2 + (targetIdx - 1) * segW
		local targetW = segW

		ApplyPillStyle(self.options[targetIdx])
		pill:Show()

		if animate and self.currentX ~= nil and self.currentW ~= nil and (math.abs(self.currentX - targetX) > 0.5) then
			self.anim = {
				fromX = self.currentX,
				fromW = self.currentW,
				toX = targetX,
				toW = targetW,
				elapsed = 0,
			}
		else
			self.anim = nil
			PositionPill(targetX, targetW)
		end

		UpdateButtonColors()
	end

	function track:SetOptions(options, selectedValue, onSelect)
		self.options = options or {}
		local count = #self.options
		local usableW = width - 4
		local segW = count > 0 and (usableW / count) or usableW

		for i = 1, count do
			local opt = self.options[i]
			local btn = self.Buttons[i]
			if not btn then
				btn = CreateFrame("Button", nil, track)
				btn:SetFrameLevel(track:GetFrameLevel() + 2)

				local icon = btn:CreateTexture(nil, "ARTWORK")
				icon:SetSize(11, 11)
				icon:Hide()
				btn.Icon = icon

				local text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
				text:SetPoint("CENTER", btn, "CENTER", 0, 0)
				text:SetWordWrap(false)
				btn.Text = text

				btn:SetScript("OnEnter", function(b)
					b.isHovered = true
					UpdateButtonColors()
				end)
				btn:SetScript("OnLeave", function(b)
					b.isHovered = false
					UpdateButtonColors()
				end)
				self.Buttons[i] = btn
			end

			btn:ClearAllPoints()
			btn:SetPoint("LEFT", track, "LEFT", 2 + (i - 1) * segW, 0)
			btn:SetSize(segW, height - 4)
			btn.Text:SetText(opt.label)
			LayoutSegmentContent(btn, opt)
			btn:SetScript("OnClick", function()
				if track.selectedValue == opt.value then
					return
				end
				PlayOptionSound()
				track:SetValue(opt.value, true)
				if onSelect then
					onSelect(opt.value)
				end
			end)
			btn:Show()
		end

		for i = count + 1, #self.Buttons do
			self.Buttons[i]:Hide()
		end

		self:SetValue(selectedValue, false)
	end

	function track:RelayoutContent()
		for i = 1, #self.options do
			if self.Buttons[i] then
				LayoutSegmentContent(self.Buttons[i], self.options[i])
			end
		end
		UpdateButtonColors()
	end

	return track
end

FilterPopover.CreateSegmentedControl = CreateSegmentedControl

local function CreateSectionLabel(parent, text)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	fs:SetTextColor(0.62, 0.60, 0.56)
	fs:SetJustifyH("LEFT")
	fs:SetText(text)
	return fs
end

local function CreateCheckboxRow(parent, width)
	local btn = CreateFrame("Button", nil, parent)
	btn:SetSize(width, CHECKBOX_ROW_HEIGHT)

	local hover = btn:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	hover:SetColorTexture(1, 0.92, 0.72, 0.08)

	local box = btn:CreateTexture(nil, "ARTWORK")
	box:SetPoint("LEFT", btn, "LEFT", 4, 0)
	box:SetAtlas("common-dropdown-ticksquare", true)
	btn.Box = box

	local check = btn:CreateTexture(nil, "OVERLAY")
	check:SetPoint("CENTER", box, "CENTER", 2, 1)
	check:SetAtlas("common-dropdown-icon-checkmark-yellow", true)
	check:Hide()
	btn.Check = check

	local text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	text:SetPoint("LEFT", box, "RIGHT", 8, 0)
	text:SetPoint("RIGHT", btn, "RIGHT", -4, 0)
	text:SetJustifyH("LEFT")
	text:SetWordWrap(false)
	btn.Text = text

	return btn
end

function FilterPopover:Create(mainFrame, parentToolbar, controller)
	local L = ns.L

	-- Native Blizzard Filter trigger button (matches WowStyle1FilterDropdownTemplate look + red-X reset button)
	local trigger = CreateFrame("Button", nil, parentToolbar)
	trigger:SetSize(112, 22)

	local btnBg = trigger:CreateTexture(nil, "BACKGROUND")
	btnBg:SetAtlas("common-dropdown-b-button", false)
	btnBg:SetPoint("TOPLEFT", trigger, "TOPLEFT", -4, 4)
	btnBg:SetPoint("BOTTOMRIGHT", trigger, "BOTTOMRIGHT", 4, -4)
	trigger.Bg = btnBg

	local btnText = trigger:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	btnText:SetPoint("CENTER", trigger, "CENTER", 0, 0)
	btnText:SetText(L.UI_FILTERS)
	trigger.Text = btnText

	local resetBtn = CreateFrame("Button", nil, trigger, "UIResetButtonTemplate")
	resetBtn:SetPoint("CENTER", trigger, "TOPRIGHT", -2, 0)
	resetBtn:Hide()
	resetBtn:SetScript("OnClick", function()
		PlayOptionSound(true)
		if controller.onReset then
			controller.onReset()
		end
	end)
	resetBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UI_FILTER_RESET)
		GameTooltip:Show()
	end)
	resetBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	trigger.ResetButton = resetBtn

	trigger:SetScript("OnEnter", function()
		btnBg:SetAtlas("common-dropdown-b-button-hover", false)
	end)
	trigger:SetScript("OnLeave", function()
		btnBg:SetAtlas("common-dropdown-b-button", false)
	end)
	trigger:SetScript("OnMouseDown", function()
		btnBg:SetAtlas("common-dropdown-b-button-pressed", false)
		btnText:SetPoint("CENTER", trigger, "CENTER", 1, -1)
	end)
	trigger:SetScript("OnMouseUp", function()
		btnBg:SetAtlas("common-dropdown-b-button-hover", false)
		btnText:SetPoint("CENTER", trigger, "CENTER", 0, 0)
	end)

	-- WoW-styled Popover Frame (uses Retail's native common-dropdown-bg menu backdrop)
	local pop = CreateFrame("Frame", "BoostingToolsFilterPopover", mainFrame)
	pop:SetWidth(POPOVER_WIDTH)
	pop:SetFrameStrata("DIALOG")
	pop:EnableMouse(true)
	pop:SetClampedToScreen(true)
	pop:Hide()

	local popBg = pop:CreateTexture(nil, "BACKGROUND")
	popBg:SetAtlas("common-dropdown-bg", false)
	popBg:SetPoint("TOPLEFT", pop, "TOPLEFT", -10, 4)
	popBg:SetPoint("BOTTOMRIGHT", pop, "BOTTOMRIGHT", 10, -10)
	popBg:SetAlpha(0.97)

	-- Header row
	local titleText = pop:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	titleText:SetPoint("TOPLEFT", pop, "TOPLEFT", 14, -12)
	titleText:SetTextColor(0.95, 0.80, 0.42)
	pop.TitleText = titleText

	local headerReset = CreateFrame("Button", nil, pop)
	headerReset:SetHeight(18)
	headerReset:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -14, -10)
	local headerResetText = headerReset:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	headerResetText:SetPoint("RIGHT", headerReset, "RIGHT", 0, 0)
	headerResetText:SetText(L.UI_FILTER_RESET)
	headerResetText:SetTextColor(0.66, 0.64, 0.59)
	headerReset:SetWidth(math.max(74, headerResetText:GetStringWidth() + 4))
	headerReset:SetScript("OnEnter", function() headerResetText:SetTextColor(1, 0.82, 0) end)
	headerReset:SetScript("OnLeave", function() headerResetText:SetTextColor(0.66, 0.64, 0.59) end)
	headerReset:SetScript("OnClick", function()
		PlayOptionSound(true)
		if controller.onReset then
			controller.onReset()
		end
	end)
	pop.HeaderReset = headerReset

	local topDivider = pop:CreateTexture(nil, "ARTWORK")
	topDivider:SetHeight(1)
	topDivider:SetPoint("TOPLEFT", pop, "TOPLEFT", 14, -32)
	topDivider:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -14, -32)
	topDivider:SetColorTexture(0.45, 0.37, 0.24, 0.65)

	-- Section 1: TIMEFRAME sliding segmented control
	local tfLabel = CreateSectionLabel(pop, L.UI_FILTER_TIMEFRAME:upper())
	tfLabel:SetPoint("TOPLEFT", topDivider, "BOTTOMLEFT", 0, -10)

	local tfControl = CreateSegmentedControl(pop, INNER_WIDTH, SEGMENT_HEIGHT)
	tfControl:SetPoint("TOPLEFT", tfLabel, "BOTTOMLEFT", 0, -6)
	pop.TimeframeControl = tfControl

	-- Section 2: TYPE / STATUS sliding segmented control
	local modeLabel = CreateSectionLabel(pop, L.UI_COL_TYPE:upper())
	modeLabel:SetPoint("TOPLEFT", tfControl, "BOTTOMLEFT", 0, -12)
	pop.ModeLabel = modeLabel

	local modeControl = CreateSegmentedControl(pop, INNER_WIDTH, SEGMENT_HEIGHT)
	modeControl:SetPoint("TOPLEFT", modeLabel, "BOTTOMLEFT", 0, -6)
	pop.ModeControl = modeControl

	-- Section 3: OPTIONS checkboxes
	local optDivider = pop:CreateTexture(nil, "ARTWORK")
	optDivider:SetHeight(1)
	optDivider:SetPoint("TOPLEFT", modeControl, "BOTTOMLEFT", 0, -12)
	optDivider:SetWidth(INNER_WIDTH)
	optDivider:SetColorTexture(0.32, 0.30, 0.26, 0.65)
	pop.OptDivider = optDivider

	local optLabel = CreateSectionLabel(pop, L.UI_FILTER_OPTIONS:upper())
	optLabel:SetPoint("TOPLEFT", optDivider, "BOTTOMLEFT", 0, -10)

	local optHolder = CreateFrame("Frame", nil, pop)
	optHolder:SetPoint("TOPLEFT", optLabel, "BOTTOMLEFT", 0, -4)
	optHolder:SetWidth(INNER_WIDTH)
	pop.OptHolder = optHolder
	pop.OptRows = {}

	-- Close automatically on outside click without stealing clicks via a blocker frame
	pop:SetScript("OnShow", function(self)
		self:RegisterEvent("GLOBAL_MOUSE_DOWN")
		if self.ModeControl and self.ModeControl.RelayoutContent then
			self.ModeControl:RelayoutContent()
		end
	end)
	pop:SetScript("OnHide", function(self)
		self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
	end)
	pop:SetScript("OnEvent", function(self, event)
		if event == "GLOBAL_MOUSE_DOWN" then
			if not self:IsMouseOver() and not trigger:IsMouseOver() then
				self:Hide()
			end
		end
	end)

	trigger:SetScript("OnClick", function()
		if pop:IsShown() then
			PlayOptionSound(true)
			pop:Hide()
		else
			PlayOptionSound(false)
			FilterPopover:Refresh(false)
			pop:ClearAllPoints()
			pop:SetPoint("TOPLEFT", trigger, "BOTTOMLEFT", 0, -6)
			pop:Show()
			pop:Raise()
		end
	end)

	self.trigger = trigger
	self.popover = pop
	self.controller = controller
	return trigger, pop
end

function FilterPopover:UpdateTriggerBadge()
	if not self.trigger or not self.controller then
		return
	end
	local L = ns.L
	local count = self.controller.getActiveCount and self.controller.getActiveCount() or 0
	if count > 0 then
		self.trigger.Text:SetText(string.format("%s (%d)", L.UI_FILTERS, count))
		self.trigger.ResetButton:Show()
	else
		self.trigger.Text:SetText(L.UI_FILTERS)
		self.trigger.ResetButton:Hide()
	end
end

function FilterPopover:Refresh(animateSegments)
	self:UpdateTriggerBadge()
	if not self.popover or not self.controller then
		return
	end

	local L = ns.L
	local pop = self.popover
	local tab = self.controller.getTab()
	local f = self.controller.getFilters()
	local isMail = tab == "mail"

	pop.TitleText:SetText(isMail and L.UI_MAIL_FILTERS_TITLE or L.UI_TRADE_FILTERS_TITLE)

	-- Timeframe 4-way segmented control
	local tfOptions = {
		{ value = "all", label = L.UI_TF_SHORT_ALL },
		{ value = "24h", label = L.UI_TF_SHORT_24H },
		{ value = "7d", label = L.UI_TF_SHORT_7D },
		{ value = "30d", label = L.UI_TF_SHORT_30D },
	}
	if not pop.tfInitialized or not animateSegments then
		pop.TimeframeControl:SetOptions(tfOptions, f.timeframe, function(val)
			local filters = self.controller.getFilters()
			filters.timeframe = val
			self.controller.onChanged()
		end)
		pop.tfInitialized = true
	else
		pop.TimeframeControl:SetValue(f.timeframe, true)
	end

	-- Type (Mail) / Status (Trade) 3-way segmented control
	pop.ModeLabel:SetText(isMail and L.UI_COL_TYPE:upper() or L.UI_COL_STATUS:upper())
	local modeOptions
	local modeValue
	if isMail then
		modeValue = f.direction
		modeOptions = {
			{ value = "all", label = L.UI_FILTER_ALL },
			{
				value = "sent",
				label = L.UI_TYPE_SENT,
				badgeKind = "sent",
				bg = { 0.25, 0.18, 0.08, 0.95 },
				border = { 0.72, 0.53, 0.22, 1.0 },
				textColor = { 0.95, 0.78, 0.41 },
			},
			{
				value = "received",
				label = L.UI_TYPE_RECV,
				badgeKind = "received",
				bg = { 0.08, 0.20, 0.24, 0.95 },
				border = { 0.24, 0.54, 0.62, 1.0 },
				textColor = { 0.42, 0.83, 0.90 },
			},
		}
	else
		modeValue = f.status
		modeOptions = {
			{ value = "all", label = L.UI_FILTER_ALL },
			{
				value = "completed",
				label = L.UI_STATUS_DONE,
				badgeKind = "completed",
				bg = { 0.08, 0.22, 0.13, 0.95 },
				border = { 0.22, 0.56, 0.34, 1.0 },
				textColor = { 0.36, 0.88, 0.52 },
			},
			{
				value = "void",
				label = L.UI_STATUS_VOID,
				badgeKind = "void",
				bg = { 0.24, 0.09, 0.09, 0.95 },
				border = { 0.62, 0.24, 0.22, 1.0 },
				textColor = { 1.00, 0.49, 0.46 },
			},
		}
	end

	if pop.lastModeTab ~= tab or not animateSegments then
		pop.ModeControl:SetOptions(modeOptions, modeValue, function(val)
			local filters = self.controller.getFilters()
			if self.controller.getTab() == "mail" then
				filters.direction = val
			else
				filters.status = val
			end
			self.controller.onChanged()
		end)
		pop.lastModeTab = tab
	else
		pop.ModeControl:SetValue(modeValue, true)
	end

	-- Options checkboxes
	local checkboxes = {
		{ key = "thisCharacterOnly", label = L.UI_FILTER_THIS_CHARACTER },
		{ key = "goldOnly", label = L.UI_FILTER_GOLD_ONLY },
	}
	if isMail then
		checkboxes[#checkboxes + 1] = { key = "playersOnly", label = L.UI_FILTER_PLAYERS_ONLY }
	end

	for i = 1, #checkboxes do
		local opt = checkboxes[i]
		local row = pop.OptRows[i]
		if not row then
			row = CreateCheckboxRow(pop.OptHolder, INNER_WIDTH)
			pop.OptRows[i] = row
		end
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", pop.OptHolder, "TOPLEFT", 0, -((i - 1) * CHECKBOX_ROW_HEIGHT))
		local checked = f[opt.key] == true
		row.Check:SetShown(checked)
		row.Text:SetText(opt.label)
		if checked then
			row.Text:SetTextColor(0.96, 0.92, 0.82)
		else
			row.Text:SetTextColor(0.78, 0.76, 0.72)
		end
		row:SetScript("OnClick", function()
			local filters = self.controller.getFilters()
			local nextVal = not filters[opt.key]
			filters[opt.key] = nextVal
			PlayOptionSound(not nextVal)
			self.controller.onChanged()
		end)
		row:Show()
	end

	for i = #checkboxes + 1, #pop.OptRows do
		pop.OptRows[i]:Hide()
	end

	local optH = #checkboxes * CHECKBOX_ROW_HEIGHT
	pop.OptHolder:SetHeight(optH)

	-- Dynamic exact popover height
	-- Header (32) + TF section (54) + Mode section (56) + Opt section (12 + 1 + 10 + 12 + 4 + optH) + bottom pad (14)
	local totalHeight = 32 + 54 + 56 + 39 + optH + 14
	pop:SetHeight(totalHeight)
end

function FilterPopover:Hide()
	if self.popover then
		self.popover:Hide()
	end
end

function FilterPopover:IsShown()
	return self.popover ~= nil and self.popover:IsShown()
end
