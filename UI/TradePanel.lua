local _, ns = ...

local TradePanel = {}
ns.TradePanel = TradePanel

local UIFormat = ns.UIFormat
local Compat = ns.Compat

local TRADE_OFFSET_X = -5 -- aligns DefaultPanelTemplate left border (x=-8) with TradeFrame PortraitFrameTemplate (x=-13)
local TRADE_AREA_WIDTH = 349 -- 344 (TradeFrame) - TRADE_OFFSET_X
local HISTORY_PANE_WIDTH = 380
local RAIL_PANE_WIDTH = 40
local FOOTER_HEIGHT = 34
local EXPANDED_TOTAL_WIDTH = TRADE_AREA_WIDTH + HISTORY_PANE_WIDTH
local COLLAPSED_TOTAL_WIDTH = TRADE_AREA_WIDTH + RAIL_PANE_WIDTH
local SCROLL_WIDTH = 328
local CARD_WIDTH = 322
local CARD_GAP = 6
local MINI_SLOT_SIZE = 34
local MINI_SLOT_GAP = 5
local RECENT_ALERT_WINDOW = 1800 -- 30 minutes
local MAX_RENDERED_CARDS = 60

local LOWER_STRATA = {
	TOOLTIP = "FULLSCREEN_DIALOG",
	FULLSCREEN_DIALOG = "FULLSCREEN",
	FULLSCREEN = "DIALOG",
	DIALOG = "HIGH",
	HIGH = "MEDIUM",
	MEDIUM = "LOW",
	LOW = "BACKGROUND",
}

local TIMEFRAME_SECONDS = {
	["24h"] = 86400,
	["7d"] = 86400 * 7,
	["30d"] = 86400 * 30,
}

local panelFrame = nil
local eventFrame = nil
local tradeHookInstalled = false

local activeTargetName = ""
local activeTargetRestricted = false
local expandedTradeId = nil
local previewMode = false
local previewTrades = nil
local lastFilteredTrades = {}
local lastAccounting = nil

local function PlayClickSound(isOff)
	if UIFormat and UIFormat.PlaySound then
		UIFormat.PlaySound(isOff and "IG_MAINMENU_OPTION_CHECKBOX_OFF" or "IG_MAINMENU_OPTION_CHECKBOX_ON")
	end
end

local function GetPanelSettings()
	return ns.DB:GetTradePanelSettings()
end

local function NormalizeNameKey(name)
	if type(name) ~= "string" or name == "" then
		return ""
	end
	local normalized = Compat:NormalizePlayerName(name)
	return normalized:lower()
end

local function ShortName(fullName)
	if type(fullName) ~= "string" or fullName == "" then
		return ""
	end
	return fullName:match("^([^%-]+)") or fullName
end

local function PluralTradeWord(count)
	local L = ns.L
	return count == 1 and L.UI_TP_TRADE_SINGULAR or L.UI_TP_TRADE_PLURAL
end

local function FormatRelativeAgo(ts, now)
	return UIFormat.FormatRelativeAgo(ts, now)
end

local function HandleItemClick(item)
	if not item or not item.link then
		return
	end
	if IsModifiedClick("CHATLINK") or IsShiftKeyDown() then
		if ChatEdit_InsertLink then
			ChatEdit_InsertLink(item.link)
		end
	end
end

local function ShowItemTooltip(owner, item)
	if not item then
		return
	end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	if item.link then
		GameTooltip:SetHyperlink(item.link)
	else
		local r, g, b = UIFormat.GetQualityRGB(item.quality)
		GameTooltip:SetText(item.name or ns.L.UI_UNKNOWN_ITEM, r, g, b)
		if item.count and item.count > 1 then
			GameTooltip:AddLine(string.format(ns.L.UI_STACK_COUNT, item.count), 0.85, 0.85, 0.85)
		end
	end
	GameTooltip:Show()
end

local function ShowOfferTooltip(owner, entry, sideKey)
	if not entry then
		return
	end
	local L = ns.L
	local isGive = sideKey == "give"
	local items = ns.Store.GetTradeItemsForDisplay(entry, isGive and "give" or "recv")
	local money = isGive and (entry.playerMoney or 0) or (entry.targetMoney or 0)
	if #items == 0 and money <= 0 then
		return
	end

	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:AddDoubleLine(
		isGive and L.UI_COL_YOUR_OFFER or L.UI_COL_TARGET_OFFER,
		UIFormat.FormatMoneyExact(money, false),
		1, 0.82, 0,
		1, 1, 1
	)

	if #items > 0 then
		GameTooltip:AddLine(" ")
		for i = 1, #items do
			local it = items[i]
			local r, g, b = UIFormat.GetQualityRGB(it.quality)
			GameTooltip:AddDoubleLine(
				it.name or L.UI_UNKNOWN_ITEM,
				"x" .. tostring(it.count or 1),
				r, g, b,
				0.78, 0.80, 0.84
			)
		end
	else
		GameTooltip:AddLine(L.UI_TP_OFFER_NO_ITEMS, 0.56, 0.58, 0.63)
	end

	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.UI_TP_OFFER_CLICK_EXPAND, 0.60, 0.62, 0.67)
	GameTooltip:Show()
end

local function ShowAccountingTooltip(owner)
	local stats = lastAccounting
	if not stats then
		return
	end
	local L = ns.L
	GameTooltip:SetOwner(owner, "ANCHOR_TOP")
	GameTooltip:AddDoubleLine(
		L.UI_TP_SUMMARY_TITLE,
		string.format(L.UI_TP_SUMMARY_DONE, stats.doneCount),
		1, 0.82, 0,
		0.65, 0.67, 0.72
	)
	GameTooltip:AddLine(" ")
	GameTooltip:AddDoubleLine(
		L.UI_TP_SUMMARY_IN,
		UIFormat.FormatMoneyExact(stats.inCopper, false),
		0.36, 0.88, 0.52,
		1, 1, 1
	)
	GameTooltip:AddDoubleLine(
		L.UI_TP_SUMMARY_OUT,
		UIFormat.FormatMoneyExact(stats.outCopper, false),
		1.00, 0.49, 0.46,
		1, 1, 1
	)

	if stats.voidCount > 0 then
		GameTooltip:AddLine(" ")
		local voidLabel = string.format(L.UI_TP_SUMMARY_VOID_EXCLUDED, stats.voidCount, PluralTradeWord(stats.voidCount))
		if stats.voidCopper > 0 then
			GameTooltip:AddDoubleLine(
				voidLabel,
				UIFormat.FormatMoneyExact(stats.voidCopper, false),
				1.00, 0.58, 0.56,
				0.72, 0.70, 0.68
			)
		else
			GameTooltip:AddLine(voidLabel, 1.00, 0.58, 0.56)
		end
	end

	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.UI_TP_SUMMARY_VOID_NOTE, 0.65, 0.64, 0.60, true)
	GameTooltip:AddLine(L.UI_FOOTER_GOLD_TOOLTIP, 0.55, 0.58, 0.63, true)
	GameTooltip:Show()
end

local function QueryTargetTrades()
	local targetKey = NormalizeNameKey(activeTargetName)
	if targetKey == "" then
		return {}, {}, {
			inCopper = 0,
			outCopper = 0,
			netCopper = 0,
			doneCount = 0,
			voidCount = 0,
			voidCopper = 0,
		}
	end

	local settings = GetPanelSettings()
	local now = Compat.GetServerTime()
	local tfWindow = TIMEFRAME_SECONDS[settings.timeframe]
	local currentPlayerKey = NormalizeNameKey(Compat:GetPlayerFullName())

	local allTrades = (previewMode and type(previewTrades) == "table") and previewTrades or ns.Store:GetTrades()
	local allForTarget = {}
	local filtered = {}

	local inCopper = 0
	local outCopper = 0
	local doneCount = 0
	local voidCount = 0
	local voidCopper = 0

	for i = 1, #allTrades do
		local entry = allTrades[i]
		if not entry.targetRestricted and NormalizeNameKey(entry.target) == targetKey then
			allForTarget[#allForTarget + 1] = entry
		end
	end

	table.sort(allForTarget, function(a, b)
		if (a.timestamp or 0) == (b.timestamp or 0) then
			return (a.id or 0) > (b.id or 0)
		end
		return (a.timestamp or 0) > (b.timestamp or 0)
	end)

	for i = 1, #allForTarget do
		local entry = allForTarget[i]
		local match = true
		if settings.thisCharOnly and NormalizeNameKey(entry.player) ~= currentPlayerKey then
			match = false
		elseif settings.completedOnly and entry.status ~= "completed" then
			match = false
		elseif tfWindow and (now - (entry.timestamp or 0)) > tfWindow then
			match = false
		end

		if match then
			filtered[#filtered + 1] = entry
			if entry.status == "completed" then
				doneCount = doneCount + 1
				inCopper = inCopper + (entry.targetMoney or 0)
				outCopper = outCopper + (entry.playerMoney or 0)
			else
				voidCount = voidCount + 1
				voidCopper = voidCopper + (entry.playerMoney or 0) + (entry.targetMoney or 0)
			end
		end
	end

	return allForTarget, filtered, {
		inCopper = inCopper,
		outCopper = outCopper,
		netCopper = inCopper - outCopper,
		doneCount = doneCount,
		voidCount = voidCount,
		voidCopper = voidCopper,
	}
end

local function CreateMiniCheckbox(parent, labelText)
	local btn = CreateFrame("Button", nil, parent)
	btn:SetHeight(20)

	local box = btn:CreateTexture(nil, "ARTWORK")
	box:SetPoint("LEFT", btn, "LEFT", 0, 0)
	box:SetAtlas("common-dropdown-ticksquare", true)
	btn.Box = box

	local check = btn:CreateTexture(nil, "OVERLAY")
	check:SetPoint("CENTER", box, "CENTER", 2, 1)
	check:SetAtlas("common-dropdown-icon-checkmark-yellow", true)
	check:Hide()
	btn.Check = check

	local text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("LEFT", box, "RIGHT", 5, 0)
	text:SetWordWrap(false)
	text:SetText(labelText)
	btn.Text = text

	btn:SetWidth(math.ceil(box:GetWidth() + 5 + text:GetStringWidth()) + 4)

	local function RefreshLabelColor(self, hovered)
		if self.isDisabled then
			self.Text:SetTextColor(0.45, 0.45, 0.45)
		elseif hovered then
			self.Text:SetTextColor(1, 0.96, 0.84)
		elseif self.isChecked then
			self.Text:SetTextColor(0.94, 0.90, 0.82)
		else
			self.Text:SetTextColor(0.75, 0.73, 0.69)
		end
	end

	btn:SetScript("OnEnter", function(self)
		RefreshLabelColor(self, true)
		if not self.isDisabled and self.tooltipText then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(self.tooltipText, 0.95, 0.92, 0.84, 1, true)
			GameTooltip:Show()
		end
	end)
	btn:SetScript("OnLeave", function(self)
		RefreshLabelColor(self, false)
		GameTooltip:Hide()
	end)

	function btn:SetCheckedState(checked)
		self.isChecked = checked == true
		self.Check:SetShown(self.isChecked)
		RefreshLabelColor(self, false)
	end

	function btn:SetDisabledState(disabled)
		self.isDisabled = disabled == true
		self:SetEnabled(not self.isDisabled)
		self.Box:SetDesaturated(self.isDisabled)
		self.Box:SetAlpha(self.isDisabled and 0.45 or 1.0)
		self.Check:SetDesaturated(self.isDisabled)
		self.Check:SetAlpha(self.isDisabled and 0.45 or 1.0)
		RefreshLabelColor(self, false)
	end

	return btn
end

local function CreateMiniItemSlot(parent)
	local btn = CreateFrame("Button", nil, parent)
	btn:SetSize(MINI_SLOT_SIZE, MINI_SLOT_SIZE)

	local bg = btn:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.06, 0.07, 0.09, 0.92)

	local icon = btn:CreateTexture(nil, "ARTWORK")
	icon:SetPoint("TOPLEFT", 1, -1)
	icon:SetPoint("BOTTOMRIGHT", -1, 1)
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	btn.Icon = icon

	local qualityBorder = btn:CreateTexture(nil, "OVERLAY")
	qualityBorder:SetAllPoints(btn)
	qualityBorder:SetTexture("Interface\\Common\\WhiteIconFrame")
	btn.QualityBorder = qualityBorder

	local count = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	count:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
	count:SetJustifyH("RIGHT")
	btn.Count = count

	btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

	btn:SetScript("OnEnter", function(self)
		if self.item then
			ShowItemTooltip(self, self.item)
		end
	end)
	btn:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	btn:SetScript("OnClick", function(self)
		if self.item then
			HandleItemClick(self.item)
		end
	end)

	return btn
end

local function BindMiniItemSlot(btn, item)
	btn.item = item
	btn.Icon:SetTexture(item.icon or 134400)
	local r, g, b = UIFormat.GetQualityRGB(item.quality)
	btn.QualityBorder:SetVertexColor(r, g, b, 1)
	if item.count and item.count > 1 then
		btn.Count:SetText(tostring(item.count))
	else
		btn.Count:SetText("")
	end
	btn:Show()
end

local function CreateOfferMiniBox(card, sideKey)
	local isGive = sideKey == "give"
	local box = CreateFrame("Button", nil, card, "BackdropTemplate")
	box:SetHeight(25)
	box:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 8,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	box:SetBackdropColor(0.06, 0.07, 0.09, 0.88)
	box:SetBackdropBorderColor(0.20, 0.22, 0.27, 0.85)

	local label = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	label:SetPoint("LEFT", box, "LEFT", 5, 0)
	label:SetText(isGive and ns.L.UI_TP_GIVE or ns.L.UI_TP_RECV)
	if isGive then
		label:SetTextColor(0.84, 0.65, 0.35)
	else
		label:SetTextColor(0.36, 0.77, 0.84)
	end
	box.Label = label

	local bagIcon = box:CreateTexture(nil, "ARTWORK")
	bagIcon:SetAtlas("ParagonReputation_Bag", false)
	bagIcon:SetSize(11, 13)
	bagIcon:SetPoint("LEFT", label, "RIGHT", 4, 0)
	box.BagIcon = bagIcon

	local bagCount = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	bagCount:SetPoint("LEFT", bagIcon, "RIGHT", 2, 0)
	bagCount:SetWordWrap(false)
	box.BagCount = bagCount

	local goldText = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	goldText:SetPoint("LEFT", bagCount, "RIGHT", 2, 0)
	goldText:SetPoint("RIGHT", box, "RIGHT", -5, 0)
	goldText:SetJustifyH("RIGHT")
	goldText:SetWordWrap(false)
	box.GoldText = goldText

	box:SetScript("OnEnter", function(self)
		if card.entry then
			local items = ns.Store.GetTradeItemsForDisplay(card.entry, sideKey)
			local money = isGive and (card.entry.playerMoney or 0) or (card.entry.targetMoney or 0)
			if #items > 0 or money > 0 then
				self:SetBackdropBorderColor(0.56, 0.46, 0.28, 1)
				ShowOfferTooltip(self, card.entry, sideKey)
			end
		end
	end)
	box:SetScript("OnLeave", function(self)
		self:SetBackdropBorderColor(0.20, 0.22, 0.27, 0.85)
		GameTooltip:Hide()
	end)
	box:SetScript("OnClick", function()
		if card.entry then
			if expandedTradeId == card.entry.id then
				expandedTradeId = nil
			else
				expandedTradeId = card.entry.id
			end
			GameTooltip:Hide()
			TradePanel:Refresh()
		end
	end)

	return box
end

local function CreateTradeCard(parent)
	local L = ns.L
	local card = CreateFrame("Button", nil, parent, "BackdropTemplate")
	card:SetWidth(CARD_WIDTH)
	card:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 10,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})

	local accent = card:CreateTexture(nil, "OVERLAY")
	accent:SetWidth(3)
	accent:SetPoint("TOPLEFT", card, "TOPLEFT", 2, -2)
	accent:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 2, 2)
	accent:SetColorTexture(1, 0.82, 0, 1)
	accent:Hide()
	card.Accent = accent

	-- Header Row: Date/Clock + optional Alt badge (left) | Status badge + Chevron (right)
	local dateText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	dateText:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -7)
	dateText:SetWordWrap(false)
	card.DateText = dateText

	local clockText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	clockText:SetPoint("LEFT", dateText, "RIGHT", 5, 0)
	clockText:SetTextColor(0.54, 0.57, 0.62)
	clockText:SetWordWrap(false)
	card.ClockText = clockText

	local timeHit = CreateFrame("Button", nil, card)
	timeHit:SetPoint("TOPLEFT", dateText, "TOPLEFT", -2, 2)
	timeHit:SetPoint("BOTTOMRIGHT", clockText, "BOTTOMRIGHT", 2, -2)
	timeHit:SetScript("OnEnter", function(self)
		if not card.isExpanded then
			card:SetBackdropColor(0.11, 0.13, 0.17, 0.96)
			card:SetBackdropBorderColor(0.42, 0.35, 0.24, 0.95)
			card:SetAlpha(1.0)
		end
		if card.entry and card.entry.timestamp then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(FormatRelativeAgo(card.entry.timestamp), 1, 0.82, 0)
			GameTooltip:AddLine(UIFormat.FormatFullTimestamp(card.entry.timestamp), 0.72, 0.74, 0.78)
			GameTooltip:Show()
		end
	end)
	timeHit:SetScript("OnLeave", function()
		if not card.isExpanded then
			card:SetBackdropColor(0.08, 0.09, 0.12, 0.94)
			card:SetBackdropBorderColor(0.20, 0.22, 0.27, 0.88)
			card:SetAlpha(card.isVoid and 0.82 or 1.0)
		end
		GameTooltip:Hide()
	end)
	timeHit:SetScript("OnClick", function()
		if not card.entry then
			return
		end
		if expandedTradeId == card.entry.id then
			expandedTradeId = nil
		else
			expandedTradeId = card.entry.id
		end
		GameTooltip:Hide()
		TradePanel:Refresh()
	end)
	card.TimeHit = timeHit

	local altBadge = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	altBadge:SetPoint("LEFT", clockText, "RIGHT", 6, 0)
	altBadge:SetTextColor(0.80, 0.74, 0.60)
	altBadge:SetWordWrap(false)
	altBadge:Hide()
	card.AltBadge = altBadge

	local chevron = card:CreateTexture(nil, "ARTWORK")
	chevron:SetAtlas("auctionhouse-ui-sortarrow", false)
	chevron:SetSize(9, 9)
	chevron:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -10)
	card.Chevron = chevron

	local statusText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	statusText:SetPoint("RIGHT", chevron, "LEFT", -6, 0)
	statusText:SetWordWrap(false)
	card.StatusText = statusText

	local statusIcon = card:CreateTexture(nil, "ARTWORK")
	statusIcon:SetPoint("RIGHT", statusText, "LEFT", -4, 0)
	statusIcon:SetSize(12, 12)
	card.StatusIcon = statusIcon

	-- Compact Give / Recv 2-column strip
	local halfW = math.floor((CARD_WIDTH - 22) / 2)
	local giveBox = CreateOfferMiniBox(card, "give")
	giveBox:SetWidth(halfW)
	giveBox:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -28)
	card.GiveBox = giveBox

	local recvBox = CreateOfferMiniBox(card, "recv")
	recvBox:SetWidth(halfW)
	recvBox:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -28)
	card.RecvBox = recvBox

	-- Expanded Details Area
	local exp = CreateFrame("Frame", nil, card)
	exp:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -58)
	exp:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -58)
	exp:Hide()
	card.Expanded = exp

	local divider = exp:CreateTexture(nil, "ARTWORK")
	divider:SetHeight(1)
	divider:SetPoint("TOPLEFT", exp, "TOPLEFT", 0, 0)
	divider:SetPoint("TOPRIGHT", exp, "TOPRIGHT", 0, 0)
	divider:SetColorTexture(0.32, 0.28, 0.22, 0.7)

	local charLabel = exp:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	charLabel:SetPoint("TOPLEFT", exp, "TOPLEFT", 0, -6)
	charLabel:SetTextColor(0.56, 0.58, 0.63)
	charLabel:SetText(L.UI_TP_CHAR)

	local charText = exp:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	charText:SetPoint("LEFT", charLabel, "RIGHT", 6, 0)
	charText:SetPoint("RIGHT", exp, "RIGHT", 0, 0)
	charText:SetJustifyH("RIGHT")
	charText:SetWordWrap(false)
	exp.CharText = charText

	local zoneLabel = exp:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	zoneLabel:SetPoint("TOPLEFT", exp, "TOPLEFT", 0, -24)
	zoneLabel:SetTextColor(0.56, 0.58, 0.63)
	zoneLabel:SetText(L.UI_TP_ZONE)

	local zoneText = exp:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	zoneText:SetPoint("LEFT", zoneLabel, "RIGHT", 6, 0)
	zoneText:SetPoint("RIGHT", exp, "RIGHT", 0, 0)
	zoneText:SetJustifyH("RIGHT")
	zoneText:SetWordWrap(false)
	exp.ZoneText = zoneText

	local reasonLabel = exp:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	reasonLabel:SetPoint("TOPLEFT", exp, "TOPLEFT", 0, -42)
	reasonLabel:SetTextColor(0.56, 0.58, 0.63)
	reasonLabel:SetText(L.UI_COL_REASON .. ":")
	reasonLabel:Hide()
	exp.ReasonLabel = reasonLabel

	local reasonText = exp:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	reasonText:SetPoint("LEFT", reasonLabel, "RIGHT", 6, 0)
	reasonText:SetPoint("RIGHT", exp, "RIGHT", 0, 0)
	reasonText:SetJustifyH("RIGHT")
	reasonText:SetWordWrap(false)
	reasonText:SetTextColor(1.0, 0.52, 0.48)
	reasonText:Hide()
	exp.ReasonText = reasonText

	local gaveGoldValue = exp:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	gaveGoldValue:SetJustifyH("RIGHT")
	gaveGoldValue:SetWordWrap(false)
	gaveGoldValue:Hide()
	exp.GaveGoldValue = gaveGoldValue

	local recvGoldValue = exp:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	recvGoldValue:SetJustifyH("RIGHT")
	recvGoldValue:SetWordWrap(false)
	recvGoldValue:Hide()
	exp.RecvGoldValue = recvGoldValue

	local giveItemsLabel = exp:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	giveItemsLabel:SetTextColor(0.95, 0.78, 0.41)
	giveItemsLabel:Hide()
	exp.GiveItemsLabel = giveItemsLabel

	exp.GiveSlots = {}
	for i = 1, 6 do
		local slot = CreateMiniItemSlot(exp)
		slot:Hide()
		exp.GiveSlots[i] = slot
	end

	local recvItemsLabel = exp:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	recvItemsLabel:SetTextColor(0.42, 0.83, 0.90)
	recvItemsLabel:Hide()
	exp.RecvItemsLabel = recvItemsLabel

	exp.RecvSlots = {}
	for i = 1, 6 do
		local slot = CreateMiniItemSlot(exp)
		slot:Hide()
		exp.RecvSlots[i] = slot
	end

	local copyBtn = CreateFrame("Button", nil, exp, "UIPanelButtonTemplate")
	copyBtn:SetSize(98, 22)
	local copyIcon = type(CreateAtlasMarkup) == "function"
		and CreateAtlasMarkup("friends-icon-battlenet-copy", 12, 12, 0, 0)
		or "|A:friends-icon-battlenet-copy:12:12:0:0|a"
	copyBtn:SetText(copyIcon .. " " .. L.UI_COPY_PROOF)
	copyBtn:SetScript("OnClick", function()
		if card.entry then
			local proof = UIFormat.BuildEntryProofText("trade", card.entry)
			ns.CopyDialog:Show(L.UI_COPY_PROOF_TITLE, L.UI_COPY_HINT, proof)
		end
	end)
	exp.CopyBtn = copyBtn

	card:SetScript("OnEnter", function(self)
		if not self.isExpanded then
			self:SetBackdropColor(0.11, 0.13, 0.17, 0.96)
			self:SetBackdropBorderColor(0.42, 0.35, 0.24, 0.95)
			self:SetAlpha(1.0)
		end
	end)
	card:SetScript("OnLeave", function(self)
		if not self.isExpanded then
			self:SetBackdropColor(0.08, 0.09, 0.12, 0.94)
			self:SetBackdropBorderColor(0.20, 0.22, 0.27, 0.88)
			self:SetAlpha(self.isVoid and 0.82 or 1.0)
		end
	end)
	card:SetScript("OnClick", function(self)
		if not self.entry then
			return
		end
		if expandedTradeId == self.entry.id then
			expandedTradeId = nil
		else
			expandedTradeId = self.entry.id
		end
		GameTooltip:Hide()
		TradePanel:Refresh()
	end)

	return card
end

local function BindOfferMiniBox(box, items, money, isVoid)
	local count = #items
	if count > 0 then
		box.BagIcon:SetDesaturated(false)
		box.BagIcon:SetAlpha(1.0)
		box.BagCount:SetText("|cffd7b26dx" .. tostring(count) .. "|r")
	else
		box.BagIcon:SetDesaturated(true)
		box.BagIcon:SetAlpha(0.32)
		box.BagCount:SetText("|cff525660x0|r")
	end
	box.BagIcon:Show()
	box.BagCount:Show()

	local goldStr = UIFormat.FormatMoneyCompact(money, false)
	if isVoid and (money or 0) > 0 then
		box.GoldText:SetAlpha(0.65)
	else
		box.GoldText:SetAlpha(1.0)
	end
	box.GoldText:SetText(goldStr)
end

local function BindTradeCard(card, entry, showAltBadge, currentPlayerKey)
	local L = ns.L
	local isExpanded = expandedTradeId == entry.id
	local isDone = entry.status == "completed"
	local isVoid = not isDone

	card.entry = entry
	card.isExpanded = isExpanded
	card.isVoid = isVoid

	local datePart, clockPart = UIFormat.FormatLedgerTimeParts(entry.timestamp)
	card.DateText:SetText(datePart)
	card.ClockText:SetText(clockPart)

	if showAltBadge and NormalizeNameKey(entry.player) ~= currentPlayerKey then
		card.AltBadge:SetText("[" .. ShortName(entry.player) .. "]")
		card.AltBadge:Show()
	else
		card.AltBadge:Hide()
	end

	UIFormat.ApplyBadgeIcon(card.StatusIcon, isDone and "completed" or "void")
	card.StatusText:SetText(UIFormat.FormatTradeStatusBadge(entry.status))

	if isExpanded then
		card.Chevron:SetTexCoord(0, 1, 1, 0)
		card.Chevron:SetVertexColor(1, 0.82, 0, 1)
		card.Accent:Show()
		card:SetBackdropColor(0.12, 0.11, 0.09, 0.98)
		card:SetBackdropBorderColor(0.62, 0.50, 0.28, 1)
		card:SetAlpha(1.0)
	else
		card.Chevron:SetTexCoord(0, 1, 0, 1)
		card.Chevron:SetVertexColor(0.65, 0.67, 0.72, 1)
		card.Accent:Hide()
		card:SetBackdropColor(0.08, 0.09, 0.12, 0.94)
		card:SetBackdropBorderColor(0.20, 0.22, 0.27, 0.88)
		card:SetAlpha(isVoid and 0.82 or 1.0)
	end

	local giveItems = ns.Store.GetTradeItemsForDisplay(entry, "give")
	local recvItems = ns.Store.GetTradeItemsForDisplay(entry, "recv")
	BindOfferMiniBox(card.GiveBox, giveItems, entry.playerMoney or 0, isVoid)
	BindOfferMiniBox(card.RecvBox, recvItems, entry.targetMoney or 0, isVoid)

	if not isExpanded then
		card.Expanded:Hide()
		card:SetHeight(60)
		return 60
	end

	local exp = card.Expanded
	exp:Show()

	exp.CharText:SetText(UIFormat.FormatEntity(entry.player, false, false))
	exp.ZoneText:SetText((entry.zone and entry.zone ~= "") and entry.zone or "--")

	local y = 43
	local reasonText = isVoid and UIFormat.GetTradeReasonText(entry.reason) or nil
	if reasonText then
		exp.ReasonLabel:Show()
		exp.ReasonText:SetText(reasonText)
		exp.ReasonText:Show()
		y = y + 18
	else
		exp.ReasonLabel:Hide()
		exp.ReasonText:Hide()
	end

	local playerMoney = entry.playerMoney or 0
	local targetMoney = entry.targetMoney or 0
	local showGiveSection = #giveItems > 0 or playerMoney > 0
	local showRecvSection = #recvItems > 0 or targetMoney > 0

	if showGiveSection or showRecvSection then
		y = y + 6
	end

	-- Gave section (header + exact gold + items row)
	if showGiveSection then
		exp.GiveItemsLabel:ClearAllPoints()
		exp.GiveItemsLabel:SetPoint("TOPLEFT", exp, "TOPLEFT", 0, -y)
		exp.GiveItemsLabel:SetText(#giveItems > 0 and string.format(L.UI_TP_GAVE_ITEMS, #giveItems) or L.UI_TP_GAVE_SECTION)
		exp.GiveItemsLabel:Show()

		if playerMoney > 0 then
			exp.GaveGoldValue:ClearAllPoints()
			exp.GaveGoldValue:SetPoint("TOPRIGHT", exp, "TOPRIGHT", 0, -y)
			exp.GaveGoldValue:SetText(UIFormat.FormatMoneyExact(playerMoney, false))
			exp.GaveGoldValue:Show()
		else
			exp.GaveGoldValue:Hide()
		end

		if #giveItems > 0 then
			y = y + 20
			for i = 1, 6 do
				local slot = exp.GiveSlots[i]
				if giveItems[i] then
					slot:ClearAllPoints()
					slot:SetPoint("TOPLEFT", exp, "TOPLEFT", (i - 1) * (MINI_SLOT_SIZE + MINI_SLOT_GAP), -y)
					BindMiniItemSlot(slot, giveItems[i])
				else
					slot:Hide()
				end
			end
			y = y + MINI_SLOT_SIZE + 8
		else
			for i = 1, 6 do
				exp.GiveSlots[i]:Hide()
			end
			y = y + 22
		end
	else
		exp.GiveItemsLabel:Hide()
		exp.GaveGoldValue:Hide()
		for i = 1, 6 do
			exp.GiveSlots[i]:Hide()
		end
	end

	-- Received section (header + exact gold + items row)
	if showRecvSection then
		exp.RecvItemsLabel:ClearAllPoints()
		exp.RecvItemsLabel:SetPoint("TOPLEFT", exp, "TOPLEFT", 0, -y)
		exp.RecvItemsLabel:SetText(#recvItems > 0 and string.format(L.UI_TP_RECV_ITEMS, #recvItems) or L.UI_TP_RECV_SECTION)
		exp.RecvItemsLabel:Show()

		if targetMoney > 0 then
			exp.RecvGoldValue:ClearAllPoints()
			exp.RecvGoldValue:SetPoint("TOPRIGHT", exp, "TOPRIGHT", 0, -y)
			exp.RecvGoldValue:SetText(UIFormat.FormatMoneyExact(targetMoney, false))
			exp.RecvGoldValue:Show()
		else
			exp.RecvGoldValue:Hide()
		end

		if #recvItems > 0 then
			y = y + 20
			for i = 1, 6 do
				local slot = exp.RecvSlots[i]
				if recvItems[i] then
					slot:ClearAllPoints()
					slot:SetPoint("TOPLEFT", exp, "TOPLEFT", (i - 1) * (MINI_SLOT_SIZE + MINI_SLOT_GAP), -y)
					BindMiniItemSlot(slot, recvItems[i])
				else
					slot:Hide()
				end
			end
			y = y + MINI_SLOT_SIZE + 8
		else
			for i = 1, 6 do
				exp.RecvSlots[i]:Hide()
			end
			y = y + 22
		end
	else
		exp.RecvItemsLabel:Hide()
		exp.RecvGoldValue:Hide()
		for i = 1, 6 do
			exp.RecvSlots[i]:Hide()
		end
	end

	exp.CopyBtn:ClearAllPoints()
	exp.CopyBtn:SetPoint("TOPRIGHT", exp, "TOPRIGHT", 0, -y)
	y = y + 26

	exp:SetHeight(y)
	local totalH = 58 + y + 6
	card:SetHeight(totalH)
	return totalH
end

local function DockUnifiedPanel(frame, totalWidth)
	if not frame then
		return
	end
	if previewMode and not (TradeFrame and TradeFrame:IsShown()) then
		frame:SetFrameStrata("LOW")
		frame:SetSize(totalWidth, 446 + FOOTER_HEIGHT)
		frame:ClearAllPoints()
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
		return
	end
	if not TradeFrame then
		return
	end

	local tradeStrata = TradeFrame:GetFrameStrata() or "MEDIUM"
	frame:SetFrameStrata(LOWER_STRATA[tradeStrata] or "LOW")
	frame:SetWidth(totalWidth)
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", TradeFrame, "TOPLEFT", TRADE_OFFSET_X, 0)
	frame:SetPoint("BOTTOMLEFT", TradeFrame, "BOTTOMLEFT", TRADE_OFFSET_X, -FOOTER_HEIGHT)
end

local function GetChannelLabel(channelKey)
	local L = ns.L
	if channelKey == "whisper" then
		return L.UI_TP_CHANNEL_WHISPER
	end
	return L.UI_TP_CHANNEL_GROUP
end

function TradePanel:RefreshControlsBar()
	if not panelFrame or not panelFrame.ChkLog then
		return
	end

	local ts = ns.DB:GetTradeSettings()
	local logEnabled = ts.enabled == true
	panelFrame.ChkLog:SetCheckedState(logEnabled)
	panelFrame.ChkAnnounce:SetCheckedState(ts.announceEnabled == true)
	panelFrame.ChkAnnounce:SetDisabledState(not logEnabled)
	panelFrame.ChannelDropdown:OverrideText(GetChannelLabel(ts.announceChannel))
	panelFrame.ChannelDropdown:SetEnabled(logEnabled)
	panelFrame.ChannelDropdown:SetAlpha(not logEnabled and 0.5 or (ts.announceEnabled and 1.0 or 0.72))
end

local function CreateTradePanel()
	if panelFrame then
		return panelFrame
	end

	local L = ns.L
	local f = CreateFrame("Frame", "BoostingToolsTradeHistoryPanel", UIParent, "DefaultPanelTemplate")
	f:SetSize(EXPANDED_TOTAL_WIDTH, 446 + FOOTER_HEIGHT)
	f:SetFrameStrata("LOW")
	f:SetFrameLevel(100)
	f:EnableMouse(true)
	f:SetClampedToScreen(true)
	f:Hide()

	if f.TitleContainer and f.TitleContainer.TitleText then
		local titleIcon = type(CreateAtlasMarkup) == "function"
			and CreateAtlasMarkup("uitools-icon-refresh", 14, 14, 0, 0)
			or "|A:uitools-icon-refresh:14:14:0:0|a"
		f.TitleContainer.TitleText:ClearAllPoints()
		f.TitleContainer.TitleText:SetPoint("LEFT", f.TitleContainer, "LEFT", TRADE_AREA_WIDTH + 10, 0)
		f.TitleContainer.TitleText:SetPoint("RIGHT", f.TitleContainer, "RIGHT", -108, 0)
		f.TitleContainer.TitleText:SetJustifyH("LEFT")
		f.TitleContainer.TitleText:SetText(titleIcon .. " " .. L.UI_TP_TITLE)
	end

	local nineSliceLevel = (f.NineSlice and type(f.NineSlice.GetFrameLevel) == "function")
		and f.NineSlice:GetFrameLevel()
		or (f:GetFrameLevel() + 500)
	local headerLevel = math.max(f:GetFrameLevel() + 510, nineSliceLevel + 10)

	-- Header Action Buttons (above DefaultPanelTemplate NineSlice)
	local collapseBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	collapseBtn:SetSize(22, 20)
	collapseBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -3)
	collapseBtn:SetFrameLevel(headerLevel)
	local collapseIcon = collapseBtn:CreateTexture(nil, "OVERLAY")
	collapseIcon:SetPoint("CENTER", collapseBtn, "CENTER", -1, 0)
	collapseIcon:SetAtlas("common-dropdown-icon-back", true)
	collapseBtn.Icon = collapseIcon
	collapseBtn:SetScript("OnClick", function()
		PlayClickSound(true)
		local settings = GetPanelSettings()
		settings.collapsed = true
		GameTooltip:Hide()
		TradePanel:Refresh()
	end)
	collapseBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UI_TP_COLLAPSE_TOOLTIP)
		GameTooltip:Show()
	end)
	collapseBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.CollapseBtn = collapseBtn

	local fullLogBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	fullLogBtn:SetSize(78, 20)
	fullLogBtn:SetPoint("RIGHT", collapseBtn, "LEFT", -3, 0)
	fullLogBtn:SetFrameLevel(headerLevel)
	local fullLogIcon = type(CreateAtlasMarkup) == "function"
		and CreateAtlasMarkup("common-search-magnifyingglass", 11, 11, 0, 0, 242, 214, 132)
		or "|A:common-search-magnifyingglass:11:11:0:0:242:214:132|a"
	fullLogBtn:SetText(fullLogIcon .. " " .. L.UI_TP_FULL_LOG)
	fullLogBtn:SetScript("OnClick", function()
		PlayClickSound(false)
		if ns.LogWindow and type(ns.LogWindow.OpenFiltered) == "function" then
			ns.LogWindow:OpenFiltered("trade", activeTargetName)
		elseif ns.LogWindow and type(ns.LogWindow.Show) == "function" then
			ns.LogWindow:Show("trade")
		end
	end)
	fullLogBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UI_TP_FULL_LOG_TOOLTIP, 0.95, 0.92, 0.84, 1, true)
		GameTooltip:Show()
	end)
	fullLogBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.FullLogBtn = fullLogBtn

	local function OnExpandRailEnter(owner)
		local count = f.totalTargetCount or 0
		GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
		GameTooltip:SetText(string.format(L.UI_TP_EXPAND_TOOLTIP, count, PluralTradeWord(count)))
		GameTooltip:Show()
	end

	local function ExpandFromRail()
		PlayClickSound()
		local settings = GetPanelSettings()
		settings.collapsed = false
		GameTooltip:Hide()
		TradePanel:Refresh()
	end

	-- Collapsed Title-Bar Expand Button (same slot as CollapseBtn when collapsed)
	local expandBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	expandBtn:SetSize(22, 20)
	expandBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -3)
	expandBtn:SetFrameLevel(headerLevel)
	expandBtn:Hide()
	local expandIcon = expandBtn:CreateTexture(nil, "OVERLAY")
	expandIcon:SetPoint("CENTER", expandBtn, "CENTER", 1, 0)
	expandIcon:SetAtlas("common-dropdown-icon-next", true)
	expandBtn:SetScript("OnClick", ExpandFromRail)
	expandBtn:SetScript("OnEnter", OnExpandRailEnter)
	expandBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.ExpandBtn = expandBtn

	-- Collapsed Right-Side Rail Area (x = TRADE_AREA_WIDTH .. end, down into Footer)
	local rail = CreateFrame("Button", nil, f)
	rail:SetPoint("TOPLEFT", f, "TOPLEFT", TRADE_AREA_WIDTH, -24)
	rail:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 4)
	rail:SetFrameLevel(f:GetFrameLevel() + 6)
	rail:Hide()

	local railIcon = rail:CreateTexture(nil, "ARTWORK")
	railIcon:SetAtlas("uitools-icon-refresh", false)
	railIcon:SetSize(18, 18)
	railIcon:SetPoint("CENTER", rail, "CENTER", 0, 26)

	local railFooterSep = rail:CreateTexture(nil, "ARTWORK")
	railFooterSep:SetSize(1, 18)
	railFooterSep:SetPoint("BOTTOMLEFT", rail, "BOTTOMLEFT", 1, 6)
	railFooterSep:SetColorTexture(0.38, 0.34, 0.26, 0.55)

	local railBadge = CreateFrame("Frame", nil, rail, "BackdropTemplate")
	railBadge:SetSize(26, 20)
	railBadge:SetPoint("BOTTOM", rail, "BOTTOM", 0, 5)
	railBadge:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 8,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	railBadge:SetBackdropColor(0.10, 0.11, 0.14, 0.92)
	railBadge:SetBackdropBorderColor(0.48, 0.44, 0.36, 0.95)

	local railCount = railBadge:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	railCount:SetPoint("CENTER", railBadge, "CENTER", 0, 0)
	railCount:SetTextColor(1, 0.82, 0)
	f.RailCountText = railCount

	rail:SetScript("OnEnter", OnExpandRailEnter)
	rail:SetScript("OnLeave", function() GameTooltip:Hide() end)
	rail:SetScript("OnClick", ExpandFromRail)
	f.CollapsedRail = rail

	-- Expanded Content Container (right of TradeFrame, above Footer)
	local body = CreateFrame("Frame", nil, f)
	body:SetPoint("TOPLEFT", f, "TOPLEFT", TRADE_AREA_WIDTH, -24)
	body:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, FOOTER_HEIGHT)
	f.ExpandedBody = body

	-- Top Summary & Quick Filters Area
	local topArea = CreateFrame("Frame", nil, body)
	topArea:SetPoint("TOPLEFT", body, "TOPLEFT", 12, -4)
	topArea:SetPoint("TOPRIGHT", body, "TOPRIGHT", -12, -4)
	topArea:SetHeight(52)
	f.TopArea = topArea

	local withLabel = topArea:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	withLabel:SetPoint("LEFT", topArea, "TOPLEFT", 0, -10)
	withLabel:SetTextColor(0.55, 0.58, 0.63)
	withLabel:SetText(L.UI_TP_WITH)

	local lastPill = CreateFrame("Frame", nil, topArea, "BackdropTemplate")
	lastPill:SetHeight(20)
	lastPill:SetPoint("TOPRIGHT", topArea, "TOPRIGHT", 0, 0)
	lastPill:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 8,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	lastPill:SetBackdropColor(0.07, 0.08, 0.10, 0.92)
	lastPill:SetBackdropBorderColor(0.32, 0.29, 0.24, 0.9)
	local lastPillText = lastPill:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	lastPillText:SetPoint("CENTER", lastPill, "CENTER", 0, 0)
	lastPillText:SetTextColor(0.72, 0.70, 0.65)
	lastPill.Text = lastPillText
	f.LastPill = lastPill

	local targetNameText = topArea:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	targetNameText:SetPoint("LEFT", withLabel, "RIGHT", 5, 0)
	targetNameText:SetPoint("RIGHT", lastPill, "LEFT", -6, 0)
	targetNameText:SetJustifyH("LEFT")
	targetNameText:SetWordWrap(false)
	f.TargetNameText = targetNameText

	-- Recent-trade duplicate-payout heads-up strip (hidden unless recent completed trade <= 30m)
	local recentAlert = CreateFrame("Frame", nil, topArea, "BackdropTemplate")
	recentAlert:SetHeight(26)
	recentAlert:SetPoint("TOPLEFT", topArea, "TOPLEFT", 0, -24)
	recentAlert:SetPoint("TOPRIGHT", topArea, "TOPRIGHT", 0, -24)
	recentAlert:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 8,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	recentAlert:SetBackdropColor(0.20, 0.15, 0.07, 0.95)
	recentAlert:SetBackdropBorderColor(0.65, 0.49, 0.20, 1)
	recentAlert:Hide()

	local alertIcon = recentAlert:CreateTexture(nil, "ARTWORK")
	alertIcon:SetAtlas("auctionhouse-icon-clock", false)
	alertIcon:SetSize(13, 13)
	alertIcon:SetPoint("LEFT", recentAlert, "LEFT", 7, 0)

	local alertText = recentAlert:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	alertText:SetPoint("LEFT", alertIcon, "RIGHT", 5, 0)
	alertText:SetPoint("RIGHT", recentAlert, "RIGHT", -6, 0)
	alertText:SetJustifyH("LEFT")
	alertText:SetWordWrap(false)
	alertText:SetTextColor(0.96, 0.84, 0.56)
	recentAlert.Text = alertText
	f.RecentAlert = recentAlert

	-- Quick Filters Row
	local filterRow = CreateFrame("Frame", nil, topArea)
	filterRow:SetHeight(22)
	filterRow:SetPoint("BOTTOMLEFT", topArea, "BOTTOMLEFT", 0, 0)
	filterRow:SetPoint("BOTTOMRIGHT", topArea, "BOTTOMRIGHT", 0, 0)
	f.FilterRow = filterRow

	local chkChar = CreateMiniCheckbox(filterRow, L.UI_TP_THIS_CHAR)
	chkChar:SetPoint("LEFT", filterRow, "LEFT", 0, 0)
	chkChar:SetScript("OnClick", function()
		local settings = GetPanelSettings()
		settings.thisCharOnly = not settings.thisCharOnly
		PlayClickSound(not settings.thisCharOnly)
		TradePanel:Refresh()
	end)
	f.ChkChar = chkChar

	local chkDone = CreateMiniCheckbox(filterRow, L.UI_TP_DONE_ONLY)
	chkDone:SetPoint("LEFT", chkChar, "RIGHT", 10, 0)
	chkDone.tooltipText = L.UI_TP_DONE_ONLY_TOOLTIP
	chkDone:SetScript("OnClick", function()
		local settings = GetPanelSettings()
		settings.completedOnly = not settings.completedOnly
		PlayClickSound(not settings.completedOnly)
		TradePanel:Refresh()
	end)
	f.ChkDone = chkDone

	-- Compact 4-way sliding Timeframe segmented pill (shared with FilterPopover)
	local tfControl = ns.FilterPopover.CreateSegmentedControl(filterRow, 134, 22)
	tfControl:SetPoint("RIGHT", filterRow, "RIGHT", 0, 0)
	tfControl:SetOptions({
		{ value = "all", label = L.UI_TF_SHORT_ALL },
		{ value = "24h", label = L.UI_TF_SHORT_24H },
		{ value = "7d", label = L.UI_TF_SHORT_7D },
		{ value = "30d", label = L.UI_TF_SHORT_30D },
	}, GetPanelSettings().timeframe, function(val)
		local settings = GetPanelSettings()
		settings.timeframe = val
		TradePanel:Refresh(true)
	end)
	f.TimeframeControl = tfControl

	-- Scrollable Trade Card Inset
	local inset = CreateFrame("Frame", nil, body, "InsetFrameTemplate")
	inset:SetPoint("TOPLEFT", topArea, "BOTTOMLEFT", -2, -6)
	inset:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -10, 4)
	f.Inset = inset

	local scrollFrame = CreateFrame("ScrollFrame", nil, inset)
	scrollFrame:SetPoint("TOPLEFT", inset, "TOPLEFT", 6, -6)
	scrollFrame:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -24, 6)

	local scrollBar = CreateFrame("EventFrame", nil, inset, "MinimalScrollBar")
	scrollBar:SetPoint("TOPLEFT", scrollFrame, "TOPRIGHT", 5, 0)
	scrollBar:SetPoint("BOTTOMLEFT", scrollFrame, "BOTTOMRIGHT", 5, 0)
	ScrollUtil.InitScrollFrameWithScrollBar(scrollFrame, scrollBar)

	local scrollContent = CreateFrame("Frame", nil, scrollFrame)
	scrollContent:SetSize(SCROLL_WIDTH, 200)
	scrollFrame:SetScrollChild(scrollContent)
	f.ScrollFrame = scrollFrame
	f.ScrollContent = scrollContent
	f.Cards = {}

	-- Empty / Restricted State Overlay inside Inset
	local empty = CreateFrame("Frame", nil, inset)
	empty:SetAllPoints(scrollFrame)
	empty:Hide()

	local emptyIcon = empty:CreateTexture(nil, "ARTWORK")
	emptyIcon:SetAtlas("uitools-icon-refresh", false)
	emptyIcon:SetSize(24, 24)
	emptyIcon:SetPoint("CENTER", empty, "CENTER", 0, 34)
	emptyIcon:SetVertexColor(0.65, 0.54, 0.34, 0.85)

	local emptyTitle = empty:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	emptyTitle:SetPoint("TOP", emptyIcon, "BOTTOM", 0, -8)
	empty.Title = emptyTitle

	local emptyDesc = empty:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	emptyDesc:SetPoint("TOP", emptyTitle, "BOTTOM", 0, -5)
	emptyDesc:SetWidth(260)
	emptyDesc:SetJustifyH("CENTER")
	emptyDesc:SetWordWrap(true)
	emptyDesc:SetTextColor(0.62, 0.64, 0.69)
	empty.Desc = emptyDesc

	local showAllBtn = CreateFrame("Button", nil, empty, "UIPanelButtonTemplate")
	showAllBtn:SetSize(124, 22)
	showAllBtn:SetPoint("TOP", emptyDesc, "BOTTOM", 0, -10)
	showAllBtn:Hide()
	showAllBtn:SetScript("OnClick", function()
		PlayClickSound()
		local settings = GetPanelSettings()
		settings.thisCharOnly = false
		settings.completedOnly = false
		settings.timeframe = "all"
		TradePanel:Refresh(true)
	end)
	empty.ShowAllBtn = showAllBtn
	f.EmptyState = empty

	-- Unified Bottom Footer (spans TradeFrame controls on left + History accounting on right)
	local footer = CreateFrame("Frame", nil, f)
	footer:SetHeight(FOOTER_HEIGHT - 4)
	footer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 6, 4)
	footer:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 4)
	footer:SetFrameLevel(f:GetFrameLevel() + 5)
	f.Footer = footer

	local footerTopRule = footer:CreateTexture(nil, "ARTWORK")
	footerTopRule:SetHeight(1)
	footerTopRule:SetPoint("TOPLEFT", footer, "TOPLEFT", TRADE_AREA_WIDTH - 4, 2)
	footerTopRule:SetPoint("TOPRIGHT", footer, "TOPRIGHT", -4, 2)
	footerTopRule:SetColorTexture(0.36, 0.32, 0.25, 0.50)
	f.FooterTopRule = footerTopRule

	-- Left Half of Footer: Trade Controls (fixed width under TradeFrame so collapse/expand never shifts them)
	local footerControls = CreateFrame("Frame", nil, footer)
	footerControls:SetPoint("TOPLEFT", footer, "TOPLEFT", 0, 0)
	footerControls:SetPoint("BOTTOMLEFT", footer, "BOTTOMLEFT", 0, 0)
	footerControls:SetWidth(TRADE_AREA_WIDTH - 7)

	local chkLog = CreateMiniCheckbox(footerControls, L.UI_TP_BAR_LOG_TRADE)
	chkLog:SetPoint("LEFT", footerControls, "LEFT", 6, 0)
	chkLog.tooltipText = L.UI_TP_BAR_LOG_TRADE_TOOLTIP
	chkLog:SetScript("OnClick", function()
		local ts = ns.DB:GetTradeSettings()
		ts.enabled = not ts.enabled
		PlayClickSound(not ts.enabled)
		ns.Events:Trigger("SETTINGS_CHANGED", "trade.enabled", ts.enabled)
		TradePanel:RefreshControlsBar()
	end)
	f.ChkLog = chkLog

	local channelDropdown = CreateFrame("DropdownButton", nil, footerControls, "WowStyle1DropdownTemplate")
	channelDropdown:SetSize(88, 22)
	channelDropdown:SetPoint("RIGHT", footerControls, "RIGHT", -4, 0)
	channelDropdown:OverrideText(GetChannelLabel(ns.DB:GetTradeSettings().announceChannel))
	channelDropdown:SetupMenu(function(_, rootDescription)
		local channels = {
			{ key = "group", label = L.UI_TP_CHANNEL_GROUP },
			{ key = "whisper", label = L.UI_TP_CHANNEL_WHISPER },
		}
		for i = 1, #channels do
			local ch = channels[i]
			rootDescription:CreateRadio(
				ch.label,
				function()
					return ns.DB:GetTradeSettings().announceChannel == ch.key
				end,
				function()
					local ts = ns.DB:GetTradeSettings()
					ts.announceChannel = ch.key
					ts.announceEnabled = true
					ns.Events:Trigger("SETTINGS_CHANGED", "trade.announceChannel", ts.announceChannel)
					ns.Events:Trigger("SETTINGS_CHANGED", "trade.announceEnabled", ts.announceEnabled)
					TradePanel:RefreshControlsBar()
				end
			)
		end
	end)
	f.ChannelDropdown = channelDropdown

	local chkAnnounce = CreateMiniCheckbox(footerControls, L.UI_TP_BAR_ANNOUNCE_IN)
	chkAnnounce:SetPoint("RIGHT", channelDropdown, "LEFT", -6, 0)
	chkAnnounce.tooltipText = L.UI_TP_BAR_ANNOUNCE_TOOLTIP
	chkAnnounce:SetScript("OnClick", function()
		local ts = ns.DB:GetTradeSettings()
		ts.announceEnabled = not ts.announceEnabled
		PlayClickSound(not ts.announceEnabled)
		ns.Events:Trigger("SETTINGS_CHANGED", "trade.announceEnabled", ts.announceEnabled)
		TradePanel:RefreshControlsBar()
	end)
	f.ChkAnnounce = chkAnnounce

	-- Right Half of Footer: Trade History Count & Accounting (shown when expanded)
	local footerSummary = CreateFrame("Frame", nil, footer)
	footerSummary:SetPoint("TOPLEFT", footerControls, "TOPRIGHT", 6, 0)
	footerSummary:SetPoint("BOTTOMRIGHT", footer, "BOTTOMRIGHT", -4, 0)
	f.FooterSummary = footerSummary

	local footerSep = footerSummary:CreateTexture(nil, "ARTWORK")
	footerSep:SetSize(1, 18)
	footerSep:SetPoint("LEFT", footerSummary, "LEFT", 0, 0)
	footerSep:SetColorTexture(0.38, 0.34, 0.26, 0.55)

	local countText = footerSummary:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	countText:SetPoint("LEFT", footerSummary, "LEFT", 10, 0)
	countText:SetTextColor(0.62, 0.64, 0.69)
	f.FooterCount = countText

	local goldToggle = CreateFrame("Button", nil, footerSummary, "BackdropTemplate")
	goldToggle:SetHeight(22)
	goldToggle:SetPoint("RIGHT", footerSummary, "RIGHT", -2, 0)
	goldToggle:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 10,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	goldToggle:SetBackdropColor(0.06, 0.07, 0.09, 0.92)
	goldToggle:SetBackdropBorderColor(0.42, 0.35, 0.23, 0.85)

	local goldToggleText = goldToggle:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	goldToggleText:SetPoint("CENTER", goldToggle, "CENTER", 0, 0)
	goldToggle.Text = goldToggleText

	goldToggle:SetScript("OnClick", function(self)
		PlayClickSound()
		local settings = GetPanelSettings()
		settings.goldMode = settings.goldMode == "inout" and "net" or "inout"
		TradePanel:Refresh()
		if GameTooltip:IsOwned(self) then
			ShowAccountingTooltip(self)
		end
	end)
	goldToggle:SetScript("OnEnter", function(self)
		self:SetBackdropBorderColor(0.82, 0.66, 0.34, 1)
		ShowAccountingTooltip(self)
	end)
	goldToggle:SetScript("OnLeave", function(self)
		self:SetBackdropBorderColor(0.42, 0.35, 0.23, 0.85)
		GameTooltip:Hide()
	end)
	f.FooterGoldBtn = goldToggle

	f:SetScript("OnHide", function()
		GameTooltip:Hide()
	end)

	panelFrame = f
	return f
end

local function UpdateFooterGold(stats)
	if not panelFrame or not panelFrame.FooterGoldBtn then
		return
	end
	local L = ns.L
	local settings = GetPanelSettings()
	local btn = panelFrame.FooterGoldBtn

	if settings.goldMode == "inout" then
		btn.Text:SetText(
			"|cff5de084+|r" .. UIFormat.FormatMoneyCompact(stats.inCopper, false)
			.. "  |cff4c505a|||r  "
			.. "|cffff7c75-|r" .. UIFormat.FormatMoneyCompact(stats.outCopper, false)
		)
	else
		local net = stats.netCopper
		local sign = net > 0 and "|cff5de084+|r" or (net < 0 and "|cffff7c75-|r" or "")
		btn.Text:SetText("|cffb89f68" .. L.UI_FOOTER_NET .. "|r " .. sign .. UIFormat.FormatMoneyCompact(math.abs(net), false))
	end

	btn:SetWidth(math.max(96, math.min(240, math.ceil(btn.Text:GetStringWidth()) + 16)))
end

local function IsPanelActive()
	return panelFrame ~= nil and panelFrame:IsShown()
end

function TradePanel:Refresh(animateSegments)
	if not panelFrame then
		return
	end
	if not previewMode and not (TradeFrame and TradeFrame:IsShown()) then
		return
	end

	local L = ns.L
	local f = panelFrame
	local settings = GetPanelSettings()
	local isCollapsed = settings.collapsed == true

	local allForTarget, filtered, stats = QueryTargetTrades()
	lastFilteredTrades = filtered
	lastAccounting = stats

	self:RefreshControlsBar()

	f.totalTargetCount = #allForTarget
	f.RailCountText:SetText(tostring(#allForTarget))

	if isCollapsed then
		if f.TitleContainer and f.TitleContainer.TitleText then
			f.TitleContainer.TitleText:Hide()
		end
		f.CollapseBtn:Hide()
		f.FullLogBtn:Hide()
		f.ExpandedBody:Hide()
		f.FooterSummary:Hide()
		f.FooterTopRule:Hide()
		f.ExpandBtn:Show()
		f.CollapsedRail:Show()
		DockUnifiedPanel(f, COLLAPSED_TOTAL_WIDTH)
		f:Show()
		return
	end

	if f.TitleContainer and f.TitleContainer.TitleText then
		f.TitleContainer.TitleText:Show()
	end
	f.ExpandBtn:Hide()
	f.CollapsedRail:Hide()
	f.CollapseBtn:Show()
	f.FullLogBtn:Show()
	f.ExpandedBody:Show()
	f.FooterSummary:Show()
	f.FooterTopRule:Show()
	DockUnifiedPanel(f, EXPANDED_TOTAL_WIDTH)
	f:Show()

	-- Target Identity & Recency Pill
	if activeTargetRestricted then
		f.TargetNameText:SetText(UIFormat.FormatEntity("", false, true))
		f.LastPill.Text:SetText("--")
		f.FullLogBtn:SetEnabled(false)
	else
		f.TargetNameText:SetText(UIFormat.FormatEntity(activeTargetName, false, false))
		f.FullLogBtn:SetEnabled(activeTargetName ~= "")

		local latestCompleted = nil
		for i = 1, #allForTarget do
			if allForTarget[i].status == "completed" then
				latestCompleted = allForTarget[i]
				break
			end
		end

		local now = Compat.GetServerTime()
		if latestCompleted then
			f.LastPill.Text:SetText(string.format(L.UI_TP_LAST_TRADE, FormatRelativeAgo(latestCompleted.timestamp, now)))
		elseif #allForTarget > 0 then
			f.LastPill.Text:SetText(L.UI_TP_NO_COMPLETED)
		else
			f.LastPill.Text:SetText(L.UI_TP_FIRST_TRADE)
		end

		-- Duplicate-payout heads-up alert (completed trade within last 30m)
		if latestCompleted and (now - (latestCompleted.timestamp or 0)) <= RECENT_ALERT_WINDOW then
			local ago = FormatRelativeAgo(latestCompleted.timestamp, now)
			local msg
			if (latestCompleted.playerMoney or 0) > 0 then
				msg = string.format(L.UI_TP_RECENT_GAVE, ago, UIFormat.FormatMoneyWholePlain(latestCompleted.playerMoney))
			elseif (latestCompleted.targetMoney or 0) > 0 then
				msg = string.format(L.UI_TP_RECENT_RECV, ago, UIFormat.FormatMoneyWholePlain(latestCompleted.targetMoney))
			else
				msg = string.format(L.UI_TP_RECENT_ITEMS, ago)
			end
			f.RecentAlert.Text:SetText(msg)
			f.RecentAlert:Show()
			f.TopArea:SetHeight(80)
		else
			f.RecentAlert:Hide()
			f.TopArea:SetHeight(52)
		end
	end

	if activeTargetRestricted then
		f.RecentAlert:Hide()
		f.TopArea:SetHeight(52)
	end

	f.LastPill:SetWidth(math.max(66, math.ceil(f.LastPill.Text:GetStringWidth()) + 14))

	-- Filter controls state
	f.ChkChar.tooltipText = string.format(L.UI_TP_THIS_CHAR_TOOLTIP, Compat:GetPlayerFullName())
	f.ChkChar:SetCheckedState(settings.thisCharOnly)
	f.ChkDone:SetCheckedState(settings.completedOnly)

	if f.TimeframeControl and f.TimeframeControl.selectedValue ~= settings.timeframe then
		f.TimeframeControl:SetValue(settings.timeframe, animateSegments == true)
	end

	-- Trade Cards or Empty/Restricted State
	if activeTargetRestricted then
		for i = 1, #f.Cards do
			f.Cards[i]:Hide()
		end
		f.EmptyState.Title:SetText(L.UI_TP_RESTRICTED_TITLE)
		f.EmptyState.Desc:SetText(L.UI_TP_RESTRICTED_DESC)
		f.EmptyState.ShowAllBtn:Hide()
		f.EmptyState:Show()
		f.ScrollContent:SetHeight(200)
	elseif #filtered == 0 then
		for i = 1, #f.Cards do
			f.Cards[i]:Hide()
		end
		if #allForTarget > 0 then
			f.EmptyState.Title:SetText(L.UI_TP_EMPTY_FILTERED_TITLE)
			f.EmptyState.Desc:SetText(string.format(L.UI_TP_EMPTY_FILTERED_DESC, #allForTarget, PluralTradeWord(#allForTarget)))
			f.EmptyState.ShowAllBtn:SetText(string.format(L.UI_TP_SHOW_ALL, #allForTarget))
			f.EmptyState.ShowAllBtn:Show()
		else
			f.EmptyState.Title:SetText(L.UI_TP_EMPTY_FIRST_TITLE)
			local shortTarget = ShortName(activeTargetName)
			f.EmptyState.Desc:SetText(string.format(L.UI_TP_EMPTY_FIRST_DESC, shortTarget ~= "" and shortTarget or L.UI_COL_TARGET))
			f.EmptyState.ShowAllBtn:Hide()
		end
		f.EmptyState:Show()
		f.ScrollContent:SetHeight(200)
	else
		f.EmptyState:Hide()
		local showAltBadge = not settings.thisCharOnly
		local currentPlayerKey = NormalizeNameKey(Compat:GetPlayerFullName())
		local renderCount = math.min(#filtered, MAX_RENDERED_CARDS)

		local y = 2
		for i = 1, renderCount do
			local card = f.Cards[i]
			if not card then
				card = CreateTradeCard(f.ScrollContent)
				f.Cards[i] = card
			end
			card:ClearAllPoints()
			card:SetPoint("TOPLEFT", f.ScrollContent, "TOPLEFT", 2, -y)
			local h = BindTradeCard(card, filtered[i], showAltBadge, currentPlayerKey)
			card:Show()
			y = y + h + CARD_GAP
		end

		for i = renderCount + 1, #f.Cards do
			f.Cards[i]:Hide()
		end

		f.ScrollContent:SetHeight(math.max(200, y + 4))
	end

	if type(f.ScrollFrame.UpdateScrollChildRect) == "function" then
		f.ScrollFrame:UpdateScrollChildRect()
	end

	-- Footer count & accounting
	if #filtered ~= #allForTarget then
		f.FooterCount:SetText(string.format(L.UI_TP_COUNT_FILTERED, #filtered, #allForTarget))
	else
		f.FooterCount:SetText(string.format(L.UI_TP_COUNT_SINGLE, #filtered, PluralTradeWord(#filtered)))
	end
	UpdateFooterGold(stats)
end

function TradePanel:ShowForCurrentTrade()
	previewMode = false
	previewTrades = nil
	local tradeSettings = ns.DB:GetTradeSettings()
	if not tradeSettings.showQuickPanel then
		self:Hide()
		return
	end
	if not TradeFrame or not TradeFrame:IsShown() then
		return
	end

	local targetName, isRestricted = Compat:GetUnitFullName("NPC")
	local nextTarget = targetName or ""
	local nextRestricted = isRestricted == true
	local alreadyShownSameTarget = IsPanelActive()
		and activeTargetName == nextTarget
		and activeTargetRestricted == nextRestricted

	activeTargetName = nextTarget
	activeTargetRestricted = nextRestricted
	if not alreadyShownSameTarget then
		expandedTradeId = nil
	end

	local f = CreateTradePanel()
	if not alreadyShownSameTarget then
		f.ScrollFrame:SetVerticalScroll(0)
	end
	self:Refresh()
end

function TradePanel:ShowPreview(targetName, restricted, mockTrades, autoExpandId)
	previewMode = true
	previewTrades = type(mockTrades) == "table" and mockTrades or nil
	activeTargetName = type(targetName) == "string" and targetName or ""
	activeTargetRestricted = restricted == true
	expandedTradeId = autoExpandId

	local tradeSettings = ns.DB:GetTradeSettings()
	if not tradeSettings.showQuickPanel then
		if panelFrame then
			panelFrame:Hide()
		end
		return false
	end

	local f = CreateTradePanel()
	f.ScrollFrame:SetVerticalScroll(0)
	self:Refresh(false)
	return true
end

function TradePanel:IsPreviewActive()
	return previewMode and IsPanelActive()
end

function TradePanel:Hide()
	previewMode = false
	previewTrades = nil
	if panelFrame then
		panelFrame:Hide()
	end
	expandedTradeId = nil
end

local function RefreshTargetIfPending()
	if not IsPanelActive() then
		return
	end
	if activeTargetName ~= "" and not activeTargetRestricted then
		return
	end
	local targetName, isRestricted = Compat:GetUnitFullName("NPC")
	if isRestricted then
		if not activeTargetRestricted then
			activeTargetRestricted = true
			TradePanel:Refresh()
		end
	elseif targetName and targetName ~= "" and targetName ~= activeTargetName then
		activeTargetName = targetName
		activeTargetRestricted = false
		TradePanel:Refresh()
	end
end

function TradePanel:Initialize()
	if eventFrame then
		return
	end

	eventFrame = CreateFrame("Frame")
	eventFrame:RegisterEvent("TRADE_SHOW")
	eventFrame:RegisterEvent("TRADE_UPDATE")
	eventFrame:RegisterEvent("TRADE_CLOSED")
	eventFrame:SetScript("OnEvent", function(_, event)
		if event == "TRADE_SHOW" then
			TradePanel:ShowForCurrentTrade()
		elseif event == "TRADE_UPDATE" then
			RefreshTargetIfPending()
		elseif event == "TRADE_CLOSED" then
			TradePanel:Hide()
		end
	end)

	if TradeFrame and not tradeHookInstalled then
		tradeHookInstalled = true
		TradeFrame:HookScript("OnShow", function()
			TradePanel:ShowForCurrentTrade()
		end)
		TradeFrame:HookScript("OnHide", function()
			TradePanel:Hide()
		end)
	end

	ns.Events:Register("LOGS_CHANGED", function()
		if IsPanelActive() then
			TradePanel:Refresh()
		end
	end)

	ns.Events:Register("SETTINGS_CHANGED", function(key, value)
		if key == "trade.showQuickPanel" then
			if value then
				if previewMode then
					local f = CreateTradePanel()
					f.ScrollFrame:SetVerticalScroll(0)
					TradePanel:Refresh(false)
				elseif TradeFrame and TradeFrame:IsShown() then
					TradePanel:ShowForCurrentTrade()
				end
			elseif panelFrame then
				panelFrame:Hide()
			end
		elseif key == "trade.enabled" or key == "trade.announceEnabled" or key == "trade.announceChannel" then
			if IsPanelActive() then
				TradePanel:RefreshControlsBar()
			end
		end
	end)
end
