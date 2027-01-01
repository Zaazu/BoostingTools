local _, ns = ...

local DetailPopout = {}
ns.DetailPopout = DetailPopout

local UIFormat = ns.UIFormat

local POPOUT_WIDTH = 384
local SLOT_SIZE = 44
local SLOT_GAP = 6
local CONTENT_WIDTH = POPOUT_WIDTH - 48

local popoutFrame = nil
local currentTab = nil
local currentEntry = nil
local callbacks = nil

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

local function ShowItemSlotTooltip(owner, item)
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

local function CreateSlotButton(parent)
	local btn = CreateFrame("Button", nil, parent)
	btn:SetSize(SLOT_SIZE, SLOT_SIZE)

	local bg = btn:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.06, 0.07, 0.09, 0.9)
	btn.Bg = bg

	local icon = btn:CreateTexture(nil, "ARTWORK")
	icon:SetPoint("TOPLEFT", 1, -1)
	icon:SetPoint("BOTTOMRIGHT", -1, 1)
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	btn.Icon = icon

	local border = btn:CreateTexture(nil, "OVERLAY")
	border:SetAllPoints(btn)
	border:SetTexture("Interface\\Common\\WhiteIconFrame")
	border:Hide()
	btn.QualityBorder = border

	local frameBorder = btn:CreateTexture(nil, "BORDER")
	frameBorder:SetAllPoints(btn)
	frameBorder:SetTexture("Interface\\Buttons\\UI-Quickslot2")
	frameBorder:SetTexCoord(0.18, 0.82, 0.18, 0.82)
	btn.FrameBorder = frameBorder

	local count = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	count:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 3)
	count:SetJustifyH("RIGHT")
	btn.Count = count

	btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

	btn:SetScript("OnEnter", function(self)
		if self.item then
			ShowItemSlotTooltip(self, self.item)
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

local function BindSlotButton(btn, item)
	btn.item = item
	if not item then
		btn.Icon:SetTexture(nil)
		btn.Icon:Hide()
		btn.QualityBorder:Hide()
		btn.FrameBorder:Show()
		btn.Count:SetText("")
		btn.Bg:SetAlpha(0.45)
		btn:EnableMouse(false)
		return
	end

	btn.Icon:SetTexture(item.icon or 134400)
	btn.Icon:Show()
	btn.FrameBorder:Hide()
	btn.Bg:SetAlpha(0.95)
	btn:EnableMouse(true)

	local r, g, b = UIFormat.GetQualityRGB(item.quality)
	btn.QualityBorder:SetVertexColor(r, g, b, 1)
	btn.QualityBorder:Show()

	if item.count and item.count > 1 then
		btn.Count:SetText(tostring(item.count))
	else
		btn.Count:SetText("")
	end
end

local function CreateCard(parent)
	local card = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
	card:SetWidth(CONTENT_WIDTH)
	return card
end

local function CreateKeyValueRow(card, labelText, anchorTo, yOffset)
	local label = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	label:SetTextColor(0.62, 0.60, 0.56)
	label:SetJustifyH("LEFT")
	label:SetText(labelText)
	if anchorTo then
		label:SetPoint("TOPLEFT", anchorTo, "BOTTOMLEFT", 0, yOffset or -6)
	else
		label:SetPoint("TOPLEFT", card, "TOPLEFT", 10, yOffset or -10)
	end

	local value = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	value:SetJustifyH("RIGHT")
	value:SetPoint("TOPLEFT", label, "TOPRIGHT", 8, 0)
	value:SetPoint("RIGHT", card, "RIGHT", -10, 0)
	value:SetWordWrap(false)

	return label, value
end

local function PopulateItemList(container, rows, items)
	local y = 0
	for i = 1, #items do
		local item = items[i]
		local row = rows[i]
		if not row then
			row = CreateFrame("Button", nil, container)
			row:SetHeight(18)
			row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

			local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			nameText:SetPoint("LEFT", row, "LEFT", 4, 0)
			nameText:SetPoint("RIGHT", row, "RIGHT", -36, 0)
			nameText:SetJustifyH("LEFT")
			nameText:SetWordWrap(false)
			row.NameText = nameText

			local qtyText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			qtyText:SetPoint("RIGHT", row, "RIGHT", -4, 0)
			qtyText:SetJustifyH("RIGHT")
			qtyText:SetTextColor(0.65, 0.67, 0.72)
			row.QtyText = qtyText

			row:SetScript("OnEnter", function(self)
				if self.item then
					ShowItemSlotTooltip(self, self.item)
				end
			end)
			row:SetScript("OnLeave", function()
				GameTooltip:Hide()
			end)
			row:SetScript("OnClick", function(self)
				if self.item then
					HandleItemClick(self.item)
				end
			end)

			rows[i] = row
		end

		row.item = item
		local hex = UIFormat.GetQualityHex(item.quality)
		row.NameText:SetText("|c" .. hex .. "[" .. (item.name or ns.L.UI_UNKNOWN_ITEM) .. "]|r")
		row.QtyText:SetText("x" .. tostring(item.count or 1))

		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -y)
		row:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, -y)
		row:Show()
		y = y + 18
	end

	for i = #items + 1, #rows do
		rows[i]:Hide()
	end

	return y
end

local function CreateItemSection(parent, maxSlots, titleColor)
	local card = CreateCard(parent)

	local title = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	title:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -10)
	if titleColor then
		title:SetTextColor(titleColor[1], titleColor[2], titleColor[3])
	end
	card.Title = title

	local gold = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	gold:SetPoint("TOPRIGHT", card, "TOPRIGHT", -10, -10)
	gold:SetJustifyH("RIGHT")
	card.Gold = gold

	local slots = {}
	local cols = 6
	for i = 1, maxSlots do
		local btn = CreateSlotButton(card)
		local col = (i - 1) % cols
		local row = math.floor((i - 1) / cols)
		local x = 10 + col * (SLOT_SIZE + SLOT_GAP)
		local y = -30 - row * (SLOT_SIZE + SLOT_GAP)
		btn:SetPoint("TOPLEFT", card, "TOPLEFT", x, y)
		slots[i] = btn
	end
	card.Slots = slots

	local numRows = math.ceil(maxSlots / cols)
	local gridBottomOffset = 30 + numRows * SLOT_SIZE + (numRows - 1) * SLOT_GAP

	local listHolder = CreateFrame("Frame", nil, card)
	listHolder:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -(gridBottomOffset + 8))
	listHolder:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -(gridBottomOffset + 8))
	card.ListHolder = listHolder
	card.ListRows = {}
	card.GridBottomOffset = gridBottomOffset

	return card
end

local function UpdateItemSection(card, titleText, moneyText, items)
	card.Title:SetText(titleText)
	card.Gold:SetText(moneyText)

	for i = 1, #card.Slots do
		BindSlotButton(card.Slots[i], items[i])
	end

	local listHeight = PopulateItemList(card.ListHolder, card.ListRows, items)
	if listHeight > 0 then
		card.ListHolder:SetHeight(listHeight)
		card.ListHolder:Show()
		card:SetHeight(card.GridBottomOffset + 16 + listHeight)
	else
		card.ListHolder:SetHeight(1)
		card.ListHolder:Hide()
		card:SetHeight(card.GridBottomOffset + 10)
	end
end

local function BuildMailView(content)
	local L = ns.L
	local view = CreateFrame("Frame", nil, content)
	view:SetPoint("TOPLEFT")
	view:SetWidth(CONTENT_WIDTH)

	-- Meta card
	local meta = CreateCard(view)
	meta:SetPoint("TOPLEFT", view, "TOPLEFT", 0, 0)
	local l1, senderVal = CreateKeyValueRow(meta, L.UI_COL_SENDER, nil, -10)
	local l2, receiverVal = CreateKeyValueRow(meta, L.UI_COL_RECEIVER, l1, -6)
	local _, timeVal = CreateKeyValueRow(meta, L.UI_COL_SERVER_TIME, l2, -8)
	meta:SetHeight(72)

	-- Subject & Body card
	local bodyCard = CreateCard(view)
	bodyCard:SetPoint("TOPLEFT", meta, "BOTTOMLEFT", 0, -8)

	local subjectText = bodyCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	subjectText:SetPoint("TOPLEFT", bodyCard, "TOPLEFT", 10, -10)
	subjectText:SetPoint("TOPRIGHT", bodyCard, "TOPRIGHT", -10, -10)
	subjectText:SetWidth(CONTENT_WIDTH - 20)
	subjectText:SetJustifyH("LEFT")
	subjectText:SetWordWrap(true)

	local divider = bodyCard:CreateTexture(nil, "ARTWORK")
	divider:SetHeight(1)
	divider:SetPoint("TOPLEFT", subjectText, "BOTTOMLEFT", 0, -6)
	divider:SetPoint("TOPRIGHT", subjectText, "BOTTOMRIGHT", 0, -6)
	divider:SetColorTexture(0.35, 0.30, 0.22, 0.65)

	local bodyText = bodyCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	bodyText:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", 0, -6)
	bodyText:SetPoint("TOPRIGHT", divider, "BOTTOMRIGHT", 0, -6)
	bodyText:SetWidth(CONTENT_WIDTH - 20)
	bodyText:SetJustifyH("LEFT")
	bodyText:SetWordWrap(true)
	bodyText:SetTextColor(0.84, 0.81, 0.76)

	-- Attachments (12 slots)
	local attachCard = CreateItemSection(view, 12, { 0.85, 0.70, 0.43 })
	attachCard:SetPoint("TOPLEFT", bodyCard, "BOTTOMLEFT", 0, -8)

	view.Meta = meta
	view.SenderVal = senderVal
	view.ReceiverVal = receiverVal
	view.TimeVal = timeVal
	view.BodyCard = bodyCard
	view.SubjectText = subjectText
	view.BodyText = bodyText
	view.AttachCard = attachCard

	return view
end

local function BuildTradeView(content)
	local L = ns.L
	local view = CreateFrame("Frame", nil, content)
	view:SetPoint("TOPLEFT")
	view:SetWidth(CONTENT_WIDTH)

	-- Meta card
	local meta = CreateCard(view)
	meta:SetPoint("TOPLEFT", view, "TOPLEFT", 0, 0)
	local l1, youVal = CreateKeyValueRow(meta, L.UI_COL_YOU, nil, -10)
	local l2, targetVal = CreateKeyValueRow(meta, L.UI_COL_TARGET, l1, -6)
	local l3, zoneVal = CreateKeyValueRow(meta, L.UI_COL_LOCATION, l2, -6)
	local l4, timeVal = CreateKeyValueRow(meta, L.UI_COL_SERVER_TIME, l3, -6)
	local reasonLabel, reasonVal = CreateKeyValueRow(meta, L.UI_COL_REASON, l4, -6)
	reasonVal:SetTextColor(1.0, 0.49, 0.46)

	local giveCard = CreateItemSection(view, 6, { 0.95, 0.78, 0.41 })
	giveCard:SetPoint("TOPLEFT", meta, "BOTTOMLEFT", 0, -8)

	local recvCard = CreateItemSection(view, 6, { 0.42, 0.83, 0.90 })
	recvCard:SetPoint("TOPLEFT", giveCard, "BOTTOMLEFT", 0, -8)

	view.Meta = meta
	view.YouVal = youVal
	view.TargetVal = targetVal
	view.ZoneVal = zoneVal
	view.TimeVal = timeVal
	view.ReasonLabel = reasonLabel
	view.ReasonVal = reasonVal
	view.GiveCard = giveCard
	view.RecvCard = recvCard

	return view
end

function DetailPopout:Create(mainFrame, actionCallbacks)
	if popoutFrame then
		return popoutFrame
	end

	callbacks = actionCallbacks or {}
	local L = ns.L

	local f = CreateFrame("Frame", "BoostingToolsDetailPopout", mainFrame, "DefaultPanelTemplate")
	f:SetWidth(POPOUT_WIDTH)
	f:EnableMouse(true)
	f:Hide()

	local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButtonDefaultAnchors")
	closeBtn:SetScript("OnClick", function()
		if callbacks.onClose then
			callbacks.onClose()
		else
			f:Hide()
		end
	end)
	f.CloseButton = closeBtn

	-- Header strip (Badge + Prev/Next navigation)
	local headerBar = CreateFrame("Frame", nil, f)
	headerBar:SetHeight(24)
	headerBar:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -28)
	headerBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -28)

	local statusIcon = headerBar:CreateTexture(nil, "ARTWORK")
	statusIcon:SetPoint("LEFT", headerBar, "LEFT", 2, 0)
	statusIcon:SetSize(12, 12)
	statusIcon:Hide()
	f.StatusIcon = statusIcon

	local statusBadge = headerBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	statusBadge:SetPoint("LEFT", statusIcon, "RIGHT", 5, 0)
	f.StatusBadge = statusBadge

	local nextBtn = CreateFrame("Button", nil, headerBar, "UIPanelButtonTemplate")
	nextBtn:SetSize(26, 22)
	nextBtn:SetPoint("RIGHT", headerBar, "RIGHT", 0, 0)
	local nextIcon = nextBtn:CreateTexture(nil, "OVERLAY")
	nextIcon:SetPoint("CENTER", nextBtn, "CENTER", 1, 0)
	nextIcon:SetAtlas("common-dropdown-icon-next", true)
	nextBtn.Icon = nextIcon
	nextBtn:SetScript("OnClick", function()
		UIFormat.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		if callbacks.onStep then
			callbacks.onStep(1)
		end
	end)
	nextBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UI_NEXT_ENTRY)
		GameTooltip:Show()
	end)
	nextBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.NextBtn = nextBtn

	local prevBtn = CreateFrame("Button", nil, headerBar, "UIPanelButtonTemplate")
	prevBtn:SetSize(26, 22)
	prevBtn:SetPoint("RIGHT", nextBtn, "LEFT", -4, 0)
	local prevIcon = prevBtn:CreateTexture(nil, "OVERLAY")
	prevIcon:SetPoint("CENTER", prevBtn, "CENTER", -1, 0)
	prevIcon:SetAtlas("common-dropdown-icon-back", true)
	prevBtn.Icon = prevIcon
	prevBtn:SetScript("OnClick", function()
		UIFormat.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		if callbacks.onStep then
			callbacks.onStep(-1)
		end
	end)
	prevBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UI_PREV_ENTRY)
		GameTooltip:Show()
	end)
	prevBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.PrevBtn = prevBtn

	-- Scrollable content area
	local scrollFrame = CreateFrame("ScrollFrame", nil, f)
	scrollFrame:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -56)
	scrollFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -28, 42)

	local scrollBar = CreateFrame("EventFrame", nil, f, "MinimalScrollBar")
	scrollBar:SetPoint("TOPLEFT", scrollFrame, "TOPRIGHT", 4, 0)
	scrollBar:SetPoint("BOTTOMLEFT", scrollFrame, "BOTTOMRIGHT", 4, 0)
	ScrollUtil.InitScrollFrameWithScrollBar(scrollFrame, scrollBar)

	local content = CreateFrame("Frame", nil, scrollFrame)
	content:SetSize(CONTENT_WIDTH, 400)
	scrollFrame:SetScrollChild(content)
	f.ScrollFrame = scrollFrame
	f.Content = content

	f.MailView = BuildMailView(content)
	f.TradeView = BuildTradeView(content)
	f.MailView:Hide()
	f.TradeView:Hide()

	-- Bottom action buttons (Copy Proof + Filter Player)
	local copyBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	copyBtn:SetHeight(24)
	copyBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 10)
	copyBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -3, 10)
	copyBtn:SetText(L.UI_COPY_PROOF)
	copyBtn:SetScript("OnClick", function()
		UIFormat.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		if currentEntry and callbacks.onCopyProof then
			callbacks.onCopyProof(currentTab, currentEntry)
		end
	end)
	f.CopyBtn = copyBtn

	local filterBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	filterBtn:SetHeight(24)
	filterBtn:SetPoint("BOTTOMLEFT", f, "BOTTOM", 3, 10)
	filterBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 10)
	filterBtn:SetText(L.UI_FILTER_PLAYER)
	filterBtn:SetScript("OnClick", function()
		UIFormat.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		if currentEntry and callbacks.onFilterPlayer then
			callbacks.onFilterPlayer(currentTab, currentEntry)
		end
	end)
	f.FilterBtn = filterBtn

	f.MainFrame = mainFrame
	popoutFrame = f
	return f
end

function DetailPopout:UpdateDockMode()
	if not popoutFrame or not popoutFrame.MainFrame then
		return
	end

	local main = popoutFrame.MainFrame
	local uiRight = UIParent:GetRight() or 1280
	local mainRight = main:GetRight() or 0
	local fitsExternal = (uiRight - mainRight) >= (POPOUT_WIDTH + 12)

	popoutFrame:ClearAllPoints()
	if fitsExternal then
		popoutFrame:SetPoint("TOPLEFT", main, "TOPRIGHT", 2, -6)
		popoutFrame:SetPoint("BOTTOMLEFT", main, "BOTTOMRIGHT", 2, 6)
		popoutFrame:SetFrameLevel(main:GetFrameLevel() + 2)
	else
		popoutFrame:SetPoint("TOPRIGHT", main, "TOPRIGHT", -6, -62)
		popoutFrame:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", -6, 30)
		popoutFrame:SetFrameLevel(main:GetFrameLevel() + 520)
	end
end

function DetailPopout:ShowEntry(tab, entry, index, totalCount)
	if not popoutFrame or not entry then
		return
	end

	local L = ns.L
	currentTab = tab
	currentEntry = entry

	local canPrev = index > 1
	local canNext = index < totalCount
	popoutFrame.PrevBtn:SetEnabled(canPrev)
	popoutFrame.PrevBtn.Icon:SetAtlas(canPrev and "common-dropdown-icon-back" or "common-dropdown-icon-back-disabled", true)
	popoutFrame.NextBtn:SetEnabled(canNext)
	popoutFrame.NextBtn.Icon:SetAtlas(canNext and "common-dropdown-icon-next" or "common-dropdown-icon-next-disabled", true)

	self:UpdateDockMode()
	popoutFrame:Show()

	if tab == "mail" then
		local title = entry.direction == "sent" and L.UI_POPOUT_MAIL_SENT or L.UI_POPOUT_MAIL_RECEIVED
		if popoutFrame.TitleContainer and popoutFrame.TitleContainer.TitleText then
			popoutFrame.TitleContainer.TitleText:SetText(title)
		end
		UIFormat.ApplyBadgeIcon(popoutFrame.StatusIcon, entry.direction == "sent" and "sent" or "received")
		popoutFrame.StatusBadge:SetText(UIFormat.FormatMailDirectionBadge(entry.direction))

		local mv = popoutFrame.MailView
		local isSys = ns.Store.IsSystemMail(entry)
		mv.SenderVal:SetText(UIFormat.FormatEntity(entry.sender, isSys, false))
		mv.ReceiverVal:SetText(UIFormat.FormatEntity(entry.receiver, false, false))
		mv.TimeVal:SetText(UIFormat.FormatFullTimestamp(entry.timestamp))

		local subject = (type(entry.subject) == "string" and entry.subject ~= "") and entry.subject or L.UI_NO_SUBJECT
		local body = (type(entry.body) == "string" and entry.body ~= "") and entry.body or L.UI_NO_BODY
		mv.SubjectText:SetText(subject)
		mv.BodyText:SetText(body)

		local subjH = math.max(16, mv.SubjectText:GetStringHeight())
		local bodyH = math.max(24, mv.BodyText:GetStringHeight())
		mv.BodyCard:SetHeight(10 + subjH + 13 + bodyH + 12)

		local items = entry.items or {}
		local isCOD = (entry.codAmount or 0) > 0
		local goldAmount = isCOD and entry.codAmount or (entry.money or 0)
		UpdateItemSection(
			mv.AttachCard,
			string.format(L.UI_ATTACHMENTS_HEADER, #items, 12),
			UIFormat.FormatMoneyExact(goldAmount, isCOD),
			items
		)

		local totalH = mv.Meta:GetHeight() + 8 + mv.BodyCard:GetHeight() + 8 + mv.AttachCard:GetHeight() + 12
		mv:SetHeight(totalH)
		popoutFrame.Content:SetHeight(totalH)

		mv:Show()
		popoutFrame.TradeView:Hide()
	else
		if popoutFrame.TitleContainer and popoutFrame.TitleContainer.TitleText then
			popoutFrame.TitleContainer.TitleText:SetText(L.UI_POPOUT_TRADE_DETAILS)
		end
		UIFormat.ApplyBadgeIcon(popoutFrame.StatusIcon, entry.status == "completed" and "completed" or "void")
		local badgeText = UIFormat.FormatTradeStatusBadge(entry.status)
		local reasonText = UIFormat.GetTradeReasonText(entry.reason)
		if entry.status ~= "completed" and reasonText then
			badgeText = badgeText .. "  |cffb89a96(" .. reasonText .. ")|r"
		end
		popoutFrame.StatusBadge:SetText(badgeText)

		local tv = popoutFrame.TradeView
		tv.YouVal:SetText(UIFormat.FormatEntity(entry.player, false, false))
		tv.TargetVal:SetText(UIFormat.FormatEntity(entry.target, false, entry.targetRestricted))
		tv.ZoneVal:SetText((entry.zone and entry.zone ~= "") and entry.zone or "--")
		tv.TimeVal:SetText(UIFormat.FormatFullTimestamp(entry.timestamp))

		if entry.status ~= "completed" and reasonText then
			tv.ReasonLabel:Show()
			tv.ReasonVal:SetText(reasonText)
			tv.ReasonVal:Show()
			tv.Meta:SetHeight(108)
		else
			tv.ReasonLabel:Hide()
			tv.ReasonVal:Hide()
			tv.Meta:SetHeight(90)
		end

		local giveItems = ns.Store.GetTradeItemsForDisplay(entry, "give")
		local recvItems = ns.Store.GetTradeItemsForDisplay(entry, "recv")

		UpdateItemSection(
			tv.GiveCard,
			string.format(L.UI_YOUR_OFFER_HEADER, #giveItems, 6),
			UIFormat.FormatMoneyExact(entry.playerMoney or 0, false),
			giveItems
		)
		UpdateItemSection(
			tv.RecvCard,
			string.format(L.UI_TARGET_OFFER_HEADER, #recvItems, 6),
			UIFormat.FormatMoneyExact(entry.targetMoney or 0, false),
			recvItems
		)

		local totalH = tv.Meta:GetHeight() + 8 + tv.GiveCard:GetHeight() + 8 + tv.RecvCard:GetHeight() + 12
		tv:SetHeight(totalH)
		popoutFrame.Content:SetHeight(totalH)

		tv:Show()
		popoutFrame.MailView:Hide()
	end

	popoutFrame.ScrollFrame:SetVerticalScroll(0)
end

function DetailPopout:Hide()
	currentEntry = nil
	if popoutFrame then
		popoutFrame:Hide()
	end
end

function DetailPopout:IsShown()
	return popoutFrame ~= nil and popoutFrame:IsShown()
end
