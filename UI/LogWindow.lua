local _, ns = ...

local LogWindow = {}
ns.LogWindow = LogWindow

local UIFormat = ns.UIFormat
local Secrets = ns.Secrets

local MIN_WIDTH = 900
local MIN_HEIGHT = 600
local MAX_WIDTH = 1520
local MAX_HEIGHT = 960
local DEFAULT_WIDTH = 1120
local DEFAULT_HEIGHT = 680
local ROW_HEIGHT = 28

local POPUP_DELETE_ALL = "BOOSTINGTOOLS_DELETE_ALL_LOGS"
local POPUP_LEGACY_BACKUP_NAG = "BOOSTINGTOOLS_LEGACY_BACKUP_NAG"

local mainFrame = nil
local currentTab = "trade" -- "trade" | "mail"
local selectedId = nil
local filteredEntries = {}
local searchDebounceTimer = nil
local undoState = nil
local undoTimer = nil
local legacyBackupNagShown = false

local tabSearch = {
	mail = "",
	trade = "",
}

local tabSort = {
	mail = { col = "timestamp", dir = "desc" },
	trade = { col = "timestamp", dir = "desc" },
}

local tabFilters = {
	mail = {
		timeframe = "all", -- "all" | "24h" | "7d" | "30d"
		direction = "all", -- "all" | "sent" | "received"
		thisCharacterOnly = false,
		goldOnly = false,
		playersOnly = false,
	},
	trade = {
		timeframe = "all",
		status = "all", -- "all" | "completed" | "void"
		thisCharacterOnly = false,
		goldOnly = false,
	},
}

local TIMEFRAME_SECONDS = {
	["24h"] = 86400,
	["7d"] = 86400 * 7,
	["30d"] = 86400 * 30,
}

local MAIL_COLUMNS = {
	{ key = "timestamp", labelKey = "UI_COL_SERVER_TIME", width = 142, align = "LEFT" },
	{ key = "direction", labelKey = "UI_COL_TYPE", width = 84, align = "LEFT" },
	{ key = "sender", labelKey = "UI_COL_SENDER", flex = 0.9, minWidth = 115, align = "LEFT" },
	{ key = "receiver", labelKey = "UI_COL_RECEIVER", flex = 0.9, minWidth = 115, align = "LEFT" },
	{ key = "subject", labelKey = "UI_COL_SUBJECT", flex = 1.0, minWidth = 100, align = "LEFT" },
	{ key = "body", labelKey = "UI_COL_BODY", flex = 1.0, minWidth = 100, align = "LEFT" },
	{ key = "attachments", labelKey = "UI_COL_ATTACHMENTS", width = 162, align = "RIGHT" },
}

local TRADE_COLUMNS = {
	{ key = "timestamp", labelKey = "UI_COL_SERVER_TIME", width = 142, align = "LEFT" },
	{ key = "status", labelKey = "UI_COL_STATUS", width = 84, align = "LEFT" },
	{ key = "player", labelKey = "UI_COL_YOU", flex = 0.95, minWidth = 105, align = "LEFT" },
	{ key = "target", labelKey = "UI_COL_TARGET", flex = 0.95, minWidth = 105, align = "LEFT" },
	{ key = "zone", labelKey = "UI_COL_LOCATION", flex = 0.85, minWidth = 95, align = "LEFT" },
	{ key = "give", labelKey = "UI_COL_YOUR_OFFER", width = 162, align = "RIGHT" },
	{ key = "recv", labelKey = "UI_COL_TARGET_OFFER", width = 162, align = "RIGHT" },
}

local computedColumns = {}

local function GetActiveColumnDefs()
	return currentTab == "mail" and MAIL_COLUMNS or TRADE_COLUMNS
end

local function ComputeColumnLayout(availableWidth)
	local defs = GetActiveColumnDefs()
	local targetW = math.max(1, math.floor(availableWidth))
	local fixedSum = 0
	local flexWeight = 0
	local lastFlexIdx = nil

	for i = 1, #defs do
		local def = defs[i]
		if def.width then
			fixedSum = fixedSum + def.width
		else
			flexWeight = flexWeight + (def.flex or 1)
			lastFlexIdx = i
		end
	end

	local remaining = math.max(0, targetW - fixedSum)
	local widths = {}
	local totalW = 0

	for i = 1, #defs do
		local def = defs[i]
		local w
		if def.width then
			w = def.width
		else
			local share = flexWeight > 0 and (remaining * ((def.flex or 1) / flexWeight)) or 80
			w = math.max(def.minWidth or 80, math.floor(share))
		end
		widths[i] = w
		totalW = totalW + w
	end

	-- Guarantee columns never exceed availableWidth (prevents scrollbar overlap at narrow window sizes)
	if totalW > targetW then
		local overflow = totalW - targetW
		local flexTotal = 0
		for i = 1, #defs do
			if not defs[i].width then
				flexTotal = flexTotal + widths[i]
			end
		end
		if flexTotal > 0 then
			for i = 1, #defs do
				if not defs[i].width and overflow > 0 then
					local cut = math.min(widths[i] - 32, math.ceil(overflow * (widths[i] / flexTotal)))
					if cut > 0 then
						widths[i] = widths[i] - cut
						totalW = totalW - cut
					end
				end
			end
		end
		if totalW > targetW then
			local scale = targetW / totalW
			totalW = 0
			for i = 1, #defs do
				widths[i] = math.max(24, math.floor(widths[i] * scale))
				totalW = totalW + widths[i]
			end
		end
	end

	if totalW < targetW and lastFlexIdx then
		widths[lastFlexIdx] = widths[lastFlexIdx] + (targetW - totalW)
	end

	local layout = {}
	local x = 0
	for i = 1, #defs do
		local def = defs[i]
		local w = widths[i]
		layout[i] = {
			key = def.key,
			labelKey = def.labelKey,
			align = def.align,
			x = x,
			width = w,
		}
		x = x + w
	end

	computedColumns = layout
	return layout
end

local function GetActiveFilterCount(tab)
	local targetTab = tab or currentTab
	local f = tabFilters[targetTab]
	local count = 0
	if f.timeframe ~= "all" then count = count + 1 end
	if f.thisCharacterOnly then count = count + 1 end
	if f.goldOnly then count = count + 1 end
	if targetTab == "mail" then
		if f.direction ~= "all" then count = count + 1 end
		if f.playersOnly then count = count + 1 end
	else
		if f.status ~= "all" then count = count + 1 end
	end
	return count
end

local function ResetTabFilters()
	local f = tabFilters[currentTab]
	f.timeframe = "all"
	f.thisCharacterOnly = false
	f.goldOnly = false
	if currentTab == "mail" then
		f.direction = "all"
		f.playersOnly = false
	else
		f.status = "all"
	end
	LogWindow:Refresh()
end

local function GetPrimaryCounterparty(tab, entry)
	if tab == "mail" then
		return entry.direction == "sent" and (entry.receiver or "") or (entry.sender or "")
	end
	return entry.target or ""
end

local function BuildFilteredAndSorted()
	local f = tabFilters[currentTab]
	local query = tabSearch[currentTab]
	local tfSec = TIMEFRAME_SECONDS[f.timeframe]
	local sinceTs = tfSec and (ns.Compat.GetServerTime() - tfSec) or nil

	local activeChar = f.thisCharacterOnly and ns.Compat:GetPlayerFullName() or nil
	if activeChar == "" then
		activeChar = nil
	end

	local list
	if currentTab == "mail" then
		list = ns.Store:QueryMails({
			query = query,
			sinceTimestamp = sinceTs,
			character = activeChar,
			direction = f.direction ~= "all" and f.direction or nil,
			goldOnly = f.goldOnly,
			playersOnly = f.playersOnly,
		})
	else
		list = ns.Store:QueryTrades({
			query = query,
			sinceTimestamp = sinceTs,
			character = activeChar,
			status = f.status ~= "all" and f.status or nil,
			goldOnly = f.goldOnly,
		})
	end

	local sortCfg = tabSort[currentTab]
	local col = sortCfg.col
	local asc = sortCfg.dir == "asc"

	table.sort(list, function(a, b)
		local va, vb
		if col == "timestamp" then
			va, vb = a.timestamp or 0, b.timestamp or 0
		elseif col == "attachments" then
			va = (a.money or 0) + (a.codAmount or 0) + #(a.items or {}) * 10
			vb = (b.money or 0) + (b.codAmount or 0) + #(b.items or {}) * 10
		elseif col == "give" then
			va = (a.playerMoney or 0) + ns.Store.CountTradeItemsForDisplay(a, "give") * 10
			vb = (b.playerMoney or 0) + ns.Store.CountTradeItemsForDisplay(b, "give") * 10
		elseif col == "recv" then
			va = (a.targetMoney or 0) + ns.Store.CountTradeItemsForDisplay(a, "recv") * 10
			vb = (b.targetMoney or 0) + ns.Store.CountTradeItemsForDisplay(b, "recv") * 10
		else
			va = tostring(a[col] or ""):lower()
			vb = tostring(b[col] or ""):lower()
		end

		if va == vb then
			return (a.id or 0) > (b.id or 0)
		end
		if asc then
			return va < vb
		end
		return va > vb
	end)

	filteredEntries = list
	return list
end

local function SaveWindowGeometry()
	if not mainFrame then
		return
	end
	local ui = ns.DB:GetUISettings()
	ui.width = math.floor(mainFrame:GetWidth() + 0.5)
	ui.height = math.floor(mainFrame:GetHeight() + 0.5)
	local point, _, relPoint, x, y = mainFrame:GetPoint(1)
	if point then
		ui.point = point
		ui.relPoint = relPoint or point
		ui.x = math.floor((x or 0) + 0.5)
		ui.y = math.floor((y or 0) + 0.5)
	end
end

local function ResetWindowGeometry()
	if not mainFrame then
		return
	end
	mainFrame:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)
	mainFrame:ClearAllPoints()
	mainFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	SaveWindowGeometry()
	LogWindow:RelayoutTable()
	ns.DetailPopout:UpdateDockMode()
end

local function HideToast()
	if undoTimer and type(undoTimer.Cancel) == "function" then
		undoTimer:Cancel()
	end
	undoTimer = nil
	if mainFrame and mainFrame.Toast then
		mainFrame.Toast:Hide()
	end
end

local function ShowToast(message, allowUndo)
	if not mainFrame or not mainFrame.Toast then
		return
	end
	HideToast()

	local toast = mainFrame.Toast
	toast.Text:SetText(message)
	toast.UndoBtn:SetShown(allowUndo == true)

	local textW = math.max(120, toast.Text:GetStringWidth())
	local extraW = allowUndo and 84 or 28
	toast:SetWidth(math.min(460, textW + extraW))
	toast:Show()

	if C_Timer and type(C_Timer.NewTimer) == "function" then
		undoTimer = C_Timer.NewTimer(allowUndo and 5.0 or 2.8, function()
			toast:Hide()
			if allowUndo then
				undoState = nil
			end
		end)
	end
end

local function ShowBagHoverTooltip(owner, tab, entry, sideKey)
	local L = ns.L
	local items, money, isCOD, title
	if tab == "mail" then
		items = entry.items or {}
		isCOD = (entry.codAmount or 0) > 0
		money = isCOD and entry.codAmount or (entry.money or 0)
		title = L.UI_TOOLTIP_MAIL_ATTACHMENTS
	elseif sideKey == "give" then
		items = ns.Store.GetTradeItemsForDisplay(entry, "give")
		money = entry.playerMoney or 0
		isCOD = false
		title = L.UI_COL_YOUR_OFFER
	else
		items = ns.Store.GetTradeItemsForDisplay(entry, "recv")
		money = entry.targetMoney or 0
		isCOD = false
		title = L.UI_COL_TARGET_OFFER
	end

	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:AddDoubleLine(title, UIFormat.FormatMoneyExact(money, isCOD), 1, 0.82, 0, 1, 1, 1)
	if #items > 0 then
		GameTooltip:AddLine(" ")
		for i = 1, #items do
			local it = items[i]
			local r, g, b = UIFormat.GetQualityRGB(it.quality)
			GameTooltip:AddDoubleLine(it.name or L.UI_UNKNOWN_ITEM, "x" .. tostring(it.count or 1), r, g, b, 0.8, 0.8, 0.85)
		end
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.UI_TOOLTIP_CLICK_FOR_DETAILS, 0.55, 0.58, 0.62)
	GameTooltip:Show()
end

local function DeleteEntryWithUndo(tab, entry)
	if not entry then
		return
	end
	local removed, idx
	if tab == "mail" then
		removed, idx = ns.Store:DeleteMail(entry.id)
	else
		removed, idx = ns.Store:DeleteTrade(entry.id)
	end
	if not removed then
		return
	end

	undoState = {
		tab = tab,
		entry = removed,
		index = idx,
	}

	if selectedId == entry.id then
		selectedId = nil
		ns.DetailPopout:Hide()
	end

	ShowToast(ns.L.UI_ENTRY_DELETED, true)
end

local function UndoLastDelete()
	if not undoState then
		return
	end
	local state = undoState
	undoState = nil
	if state.tab == "mail" then
		ns.Store:InsertMailAt(state.entry, state.index)
	else
		ns.Store:InsertTradeAt(state.entry, state.index)
	end
	ShowToast(ns.L.UI_ENTRY_RESTORED, false)
end

local function FilterByEntryCounterparty(tab, entry)
	local counterparty = GetPrimaryCounterparty(tab, entry)
	if not counterparty or counterparty == "" then
		return
	end
	tabSearch[currentTab] = counterparty
	if mainFrame and mainFrame.SearchBox then
		mainFrame.SearchBox:SetText(counterparty)
	end
	LogWindow:Refresh()
	ShowToast(string.format(ns.L.UI_FILTERED_BY, counterparty), false)
end

local function CopyEntryProof(tab, entry)
	local proof = UIFormat.BuildEntryProofText(tab, entry)
	ns.CopyDialog:Show(ns.L.UI_COPY_PROOF_TITLE, ns.L.UI_COPY_HINT, proof)
end

--- Attaches a verified native Blizzard atlas icon to a Blizzard_Menu button via Compositor.
local function AddMenuIconButton(rootDescription, atlas, text, callback, opts)
	local btn = rootDescription:CreateButton(text, callback)
	btn:AddInitializer(function(button)
		local size = (opts and opts.size) or 14
		local icon = button:AttachTexture()
		icon:SetAtlas(atlas, false)
		icon:SetSize(size, size)
		icon:SetPoint("LEFT", button, "LEFT", 0, 0)
		if opts and opts.r then
			icon:SetVertexColor(opts.r, opts.g, opts.b, opts.a or 1)
		end
		if button.fontString then
			button.fontString:ClearAllPoints()
			button.fontString:SetPoint("LEFT", icon, "RIGHT", 6, 0)
		end
	end)
	return btn
end

local function OpenRowContextMenu(owner, entry)
	if not (MenuUtil and type(MenuUtil.CreateContextMenu) == "function") then
		return
	end

	local L = ns.L
	local tab = currentTab
	local counterparty = GetPrimaryCounterparty(tab, entry)
	local shortName = counterparty:match("^([^%-]+)") or counterparty

	MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
		AddMenuIconButton(rootDescription, "common-search-magnifyingglass", L.UI_CTX_INSPECT, function()
			LogWindow:SelectEntry(entry.id, true)
		end, { r = 0.95, g = 0.84, b = 0.52 })

		if shortName ~= "" then
			AddMenuIconButton(rootDescription, "groupfinder-icon-friend", string.format(L.UI_CTX_FILTER_PLAYER, shortName), function()
				FilterByEntryCounterparty(tab, entry)
			end)
		end

		AddMenuIconButton(rootDescription, "friends-icon-battlenet-copy", L.UI_CTX_COPY_PROOF, function()
			CopyEntryProof(tab, entry)
		end)

		rootDescription:CreateDivider()

		AddMenuIconButton(rootDescription, "common-icon-delete", "|cffff7c75" .. L.UI_CTX_DELETE .. "|r", function()
			DeleteEntryWithUndo(tab, entry)
		end, { r = 1.0, g = 0.48, b = 0.45 })
	end)
end

local function RegisterLegacyBackupNagPopup()
	if not StaticPopupDialogs or StaticPopupDialogs[POPUP_LEGACY_BACKUP_NAG] then
		return
	end
	local L = ns.L
	StaticPopupDialogs[POPUP_LEGACY_BACKUP_NAG] = {
		text = L.POPUP_LEGACY_BACKUP_NAG_TEXT,
		button1 = L.POPUP_CLEAR_V1_NOW,
		button2 = L.POPUP_REMIND_LATER,
		OnAccept = function()
			local function OpenConfirm()
				if ns.Options and type(ns.Options.RequestClearLegacyBackup) == "function" then
					ns.Options:RequestClearLegacyBackup()
				end
			end
			if C_Timer and type(C_Timer.After) == "function" then
				C_Timer.After(0, OpenConfirm)
			else
				OpenConfirm()
			end
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}
end

local function MaybeShowLegacyBackupNag()
	if legacyBackupNagShown then
		return
	end
	if not (ns.Migration and type(ns.Migration.HasLegacyBackup) == "function" and ns.Migration:HasLegacyBackup()) then
		return
	end
	RegisterLegacyBackupNagPopup()
	if type(StaticPopup_Show) ~= "function" then
		return
	end
	legacyBackupNagShown = true
	local summary = ns.Migration:GetLegacyBackupSummary()
	StaticPopup_Show(POPUP_LEGACY_BACKUP_NAG, summary.tradeCount, summary.mailCount)
end

local function RegisterDeleteAllPopup()
	if not StaticPopupDialogs or StaticPopupDialogs[POPUP_DELETE_ALL] then
		return
	end
	local L = ns.L
	StaticPopupDialogs[POPUP_DELETE_ALL] = {
		text = L.UI_DELETE_ALL_CONFIRM_TEXT,
		button1 = L.POPUP_CONFIRM_DELETE,
		button2 = L.POPUP_CANCEL,
		OnAccept = function(_, data)
			if data == "mail" then
				ns.Store:ClearMails()
			else
				ns.Store:ClearTrades()
			end
			undoState = nil
			selectedId = nil
			ns.DetailPopout:Hide()
			ShowToast(data == "mail" and L.UI_CLEARED_MAILS or L.UI_CLEARED_TRADES, false)
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}
end

local function RequestDeleteAll()
	local L = ns.L
	local count = currentTab == "mail" and ns.Store:GetMailCount() or ns.Store:GetTradeCount()
	if count == 0 then
		ShowToast(currentTab == "mail" and L.UI_MAIL_ALREADY_EMPTY or L.UI_TRADE_ALREADY_EMPTY, false)
		return
	end

	local tabLabel = currentTab == "mail" and L.UI_TAB_MAIL or L.UI_TAB_TRADE
	if type(StaticPopup_Show) == "function" then
		local dialog = StaticPopup_Show(POPUP_DELETE_ALL, count, tabLabel)
		if dialog then
			dialog.data = currentTab
		end
	end
end

local function UpdateFooterGold()
	if not mainFrame or not mainFrame.FooterGoldBtn then
		return
	end

	local L = ns.L
	local inCopper = 0
	local outCopper = 0

	if currentTab == "mail" then
		for i = 1, #filteredEntries do
			local e = filteredEntries[i]
			if e.direction == "received" then
				inCopper = inCopper + (e.money or 0)
			elseif e.direction == "sent" then
				outCopper = outCopper + (e.money or 0)
			end
		end
	else
		for i = 1, #filteredEntries do
			local e = filteredEntries[i]
			if e.status == "completed" then
				inCopper = inCopper + (e.targetMoney or 0)
				outCopper = outCopper + (e.playerMoney or 0)
			end
		end
	end

	local mode = ns.DB:GetUISettings().footerGoldMode or "net"
	if mode == "inout" then
		mainFrame.FooterGoldBtn.Text:SetText(string.format(
			"|cff55e07d%s +|r %s   |cff555964|||r   |cffff7870%s -|r %s",
			L.UI_FOOTER_IN,
			UIFormat.FormatMoneyExact(inCopper, false),
			L.UI_FOOTER_OUT,
			UIFormat.FormatMoneyExact(outCopper, false)
		))
	else
		local net = inCopper - outCopper
		local sign = net > 0 and "|cff55e07d+|r" or (net < 0 and "|cffff7870-|r" or "")
		mainFrame.FooterGoldBtn.Text:SetText(string.format(
			"|cffc7ad78%s|r  %s%s",
			L.UI_FOOTER_NET,
			sign,
			UIFormat.FormatMoneyExact(net, false)
		))
	end

	local width = math.max(120, mainFrame.FooterGoldBtn.Text:GetStringWidth() + 20)
	mainFrame.FooterGoldBtn:SetWidth(width)
end

local function HandleRowClick(row, button)
	if not row.entry then
		return
	end
	if button == "RightButton" then
		if IsShiftKeyDown() then
			DeleteEntryWithUndo(row.tab, row.entry)
		else
			OpenRowContextMenu(row, row.entry)
		end
	else
		LogWindow:SelectEntry(row.entry.id)
	end
end

local function CreateTableRow(row)
	row:SetHeight(ROW_HEIGHT)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	local bg = row:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	row.Bg = bg

	local hover = row:CreateTexture(nil, "ARTWORK")
	hover:SetAllPoints()
	hover:SetColorTexture(1, 0.92, 0.72, 0.08)
	hover:Hide()
	row.HoverBg = hover

	local accent = row:CreateTexture(nil, "OVERLAY")
	accent:SetWidth(3)
	accent:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
	accent:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
	accent:SetColorTexture(1, 0.82, 0, 1)
	accent:Hide()
	row.SelectedAccent = accent

	local sep = row:CreateTexture(nil, "BORDER")
	sep:SetHeight(1)
	sep:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
	sep:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
	sep:SetColorTexture(0.24, 0.25, 0.30, 0.45)

	row.Cells = {}
	for i = 1, 7 do
		local isTimeCol = (i == 1)
		local isAttachCol = (i == 6 or i == 7)
		local cell = CreateFrame((isTimeCol or isAttachCol) and "Button" or "Frame", nil, row)
		cell:SetHeight(ROW_HEIGHT)

		local fs = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		fs:SetWordWrap(false)
		fs:SetPoint("LEFT", cell, "LEFT", 6, 0)
		fs:SetPoint("RIGHT", cell, "RIGHT", -6, 0)
		cell.Text = fs

		if i == 1 then
			local clock = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			clock:SetWordWrap(false)
			clock:SetJustifyH("RIGHT")
			clock:SetPoint("RIGHT", cell, "RIGHT", -6, 0)
			clock:SetTextColor(0.55, 0.58, 0.63)
			cell.ClockText = clock
			fs:ClearAllPoints()
			fs:SetPoint("LEFT", cell, "LEFT", 6, 0)
			fs:SetPoint("RIGHT", clock, "LEFT", -4, 0)
			fs:SetJustifyH("LEFT")

			cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			cell:SetScript("OnEnter", function(self)
				row.HoverBg:Show()
				if row.entry and row.entry.timestamp then
					GameTooltip:SetOwner(self, "ANCHOR_TOP")
					GameTooltip:SetText(UIFormat.FormatRelativeAgo(row.entry.timestamp), 1, 0.82, 0)
					GameTooltip:AddLine(UIFormat.FormatFullTimestamp(row.entry.timestamp), 0.72, 0.74, 0.78)
					GameTooltip:Show()
				end
			end)
			cell:SetScript("OnLeave", function()
				row.HoverBg:Hide()
				GameTooltip:Hide()
			end)
			cell:SetScript("OnClick", function(_, button)
				HandleRowClick(row, button)
			end)
		elseif i == 2 then
			local badgeIcon = cell:CreateTexture(nil, "ARTWORK")
			badgeIcon:SetPoint("LEFT", cell, "LEFT", 6, 0)
			badgeIcon:SetSize(12, 12)
			badgeIcon:Hide()
			cell.BadgeIcon = badgeIcon
			fs:ClearAllPoints()
			fs:SetPoint("LEFT", badgeIcon, "RIGHT", 5, 0)
			fs:SetPoint("RIGHT", cell, "RIGHT", -4, 0)
			fs:SetJustifyH("LEFT")
		end

		if isAttachCol then
			local bagIcon = cell:CreateTexture(nil, "ARTWORK")
			bagIcon:SetAtlas("ParagonReputation_Bag", false)
			bagIcon:SetSize(13, 15)
			bagIcon:SetPoint("LEFT", cell, "LEFT", 6, 0)
			bagIcon:Hide()
			cell.BagIcon = bagIcon

			local bagText = cell:CreateFontString(nil, "OVERLAY", "GameFontNormal")
			bagText:SetSize(28, 18)
			bagText:SetPoint("LEFT", bagIcon, "RIGHT", 2, 0)
			bagText:SetJustifyH("LEFT")
			cell.BagText = bagText

			cell:EnableMouse(false)
			cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			cell:SetScript("OnEnter", function(self)
				row.HoverBg:Show()
				if row.entry and self.hasDetails and self.sideKey then
					ShowBagHoverTooltip(self, row.tab, row.entry, self.sideKey)
				end
			end)
			cell:SetScript("OnLeave", function()
				row.HoverBg:Hide()
				GameTooltip:Hide()
			end)
			cell:SetScript("OnClick", function(_, button)
				HandleRowClick(row, button)
			end)
		end

		row.Cells[i] = cell
	end

	row:SetScript("OnEnter", function(self)
		self.HoverBg:Show()
	end)
	row:SetScript("OnLeave", function(self)
		self.HoverBg:Hide()
	end)

	row:SetScript("OnClick", function(self, button)
		HandleRowClick(self, button)
	end)
end

local function ApplyCellLayoutToRow(row)
	for i = 1, #row.Cells do
		local cell = row.Cells[i]
		local col = computedColumns[i]
		if col then
			cell:ClearAllPoints()
			cell:SetPoint("TOPLEFT", row, "TOPLEFT", col.x, 0)
			cell:SetWidth(col.width)
			cell:Show()
			if i ~= 1 then
				cell.Text:SetJustifyH(col.align or "LEFT")
			end
		else
			cell:Hide()
		end
	end
end

local function BindAttachmentCell(cell, items, money, isCOD, sideKey)
	local count = #items
	cell.sideKey = sideKey
	cell.hasDetails = (count > 0) or ((money or 0) > 0)
	cell:EnableMouse(cell.hasDetails)

	if count > 0 then
		cell.BagIcon:SetDesaturated(false)
		cell.BagIcon:SetAlpha(1.0)
		cell.BagText:SetText("|cffd7b26dx" .. tostring(count) .. "|r")
	else
		cell.BagIcon:SetDesaturated(true)
		cell.BagIcon:SetAlpha(0.32)
		cell.BagText:SetText("|cff525660x0|r")
	end
	cell.BagIcon:Show()
	cell.BagText:Show()

	cell.Text:ClearAllPoints()
	cell.Text:SetPoint("LEFT", cell.BagText, "RIGHT", 2, 0)
	cell.Text:SetPoint("RIGHT", cell, "RIGHT", -6, 0)
	cell.Text:SetJustifyH("RIGHT")
	cell.Text:SetText(UIFormat.FormatMoneyRounded(money, isCOD))
end

local function ResetNormalCell(cell)
	if cell.BagIcon then
		cell.BagIcon:Hide()
	end
	if cell.BagText then
		cell.BagText:Hide()
		cell.sideKey = nil
		cell.hasDetails = false
		cell:EnableMouse(false)
		cell.Text:ClearAllPoints()
		cell.Text:SetPoint("LEFT", cell, "LEFT", 6, 0)
		cell.Text:SetPoint("RIGHT", cell, "RIGHT", -6, 0)
	end
end

local function InitializeTableRow(row, elementData)
	if not row.Cells then
		CreateTableRow(row)
	end

	local entry = elementData.entry
	local idx = elementData.index
	local tab = elementData.tab

	row.entry = entry
	row.tab = tab
	row.HoverBg:Hide()
	ApplyCellLayoutToRow(row)

	local isSelected = selectedId ~= nil and entry.id == selectedId
	row.SelectedAccent:SetShown(isSelected)
	if isSelected then
		row.Bg:SetColorTexture(0.24, 0.19, 0.11, 0.85)
	elseif idx % 2 == 0 then
		row.Bg:SetColorTexture(0.09, 0.10, 0.13, 0.82)
	else
		row.Bg:SetColorTexture(0.06, 0.07, 0.09, 0.82)
	end

	local datePart, clockPart = UIFormat.FormatLedgerTimeParts(entry.timestamp)
	row.Cells[1].Text:SetText(datePart)
	row.Cells[1].ClockText:SetText(clockPart)

	if tab == "mail" then
		local isSys = ns.Store.IsSystemMail(entry)
		UIFormat.ApplyBadgeIcon(row.Cells[2].BadgeIcon, entry.direction == "sent" and "sent" or "received")
		row.Cells[2].Text:SetText(UIFormat.FormatMailDirectionBadge(entry.direction))
		row.Cells[3].Text:SetText(UIFormat.FormatEntity(entry.sender, isSys, false))
		row.Cells[4].Text:SetText(UIFormat.FormatEntity(entry.receiver, false, false))

		local subj = (type(entry.subject) == "string" and entry.subject ~= "") and entry.subject or ("|cff686c75" .. ns.L.UI_NO_SUBJECT .. "|r")
		row.Cells[5].Text:SetText(subj)

		ResetNormalCell(row.Cells[6])
		local bodyPreview = type(entry.body) == "string" and entry.body:gsub("[\r\n]+", " ") or ""
		row.Cells[6].Text:SetText("|cff969aa3" .. bodyPreview .. "|r")

		local isCOD = (entry.codAmount or 0) > 0
		local goldAmount = isCOD and entry.codAmount or (entry.money or 0)
		BindAttachmentCell(row.Cells[7], entry.items or {}, goldAmount, isCOD, "mail")
	else
		UIFormat.ApplyBadgeIcon(row.Cells[2].BadgeIcon, entry.status == "completed" and "completed" or "void")
		row.Cells[2].Text:SetText(UIFormat.FormatTradeStatusBadge(entry.status))
		row.Cells[3].Text:SetText(UIFormat.FormatEntity(entry.player, false, false))
		row.Cells[4].Text:SetText(UIFormat.FormatEntity(entry.target, false, entry.targetRestricted))
		row.Cells[5].Text:SetText("|cffcbc5b9" .. (entry.zone or "") .. "|r")

		local giveItems = ns.Store.GetTradeItemsForDisplay(entry, "give")
		local recvItems = ns.Store.GetTradeItemsForDisplay(entry, "recv")
		BindAttachmentCell(row.Cells[6], giveItems, entry.playerMoney or 0, false, "give")
		BindAttachmentCell(row.Cells[7], recvItems, entry.targetMoney or 0, false, "recv")
	end
end

local function UpdateHeaders()
	if not mainFrame or not mainFrame.HeaderButtons then
		return
	end
	local L = ns.L
	local sortCfg = tabSort[currentTab]

	for i = 1, #mainFrame.HeaderButtons do
		local btn = mainFrame.HeaderButtons[i]
		local col = computedColumns[i]
		if col then
			btn.colKey = col.key
			btn:ClearAllPoints()
			btn:SetPoint("TOPLEFT", mainFrame.HeaderBar, "TOPLEFT", col.x, 0)
			btn:SetWidth(col.width)
			btn:Show()

			local label = L[col.labelKey] or col.key
			local isSorted = sortCfg.col == col.key
			local isRight = col.align == "RIGHT"
			btn.Text:SetText(label)
			btn.Text:SetJustifyH(col.align or "LEFT")
			btn.Text:ClearAllPoints()
			if isSorted then
				btn.Text:SetTextColor(1, 0.82, 0)
				btn.ActiveBar:Show()
				btn.SortArrow:ClearAllPoints()
				if sortCfg.dir == "asc" then
					btn.SortArrow:SetTexCoord(0, 1, 1, 0)
				else
					btn.SortArrow:SetTexCoord(0, 1, 0, 1)
				end
				if isRight then
					btn.SortArrow:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
					btn.Text:SetPoint("LEFT", btn, "LEFT", 6, 0)
					btn.Text:SetPoint("RIGHT", btn.SortArrow, "LEFT", -4, 0)
				else
					btn.Text:SetPoint("LEFT", btn, "LEFT", 6, 0)
					btn.Text:SetPoint("RIGHT", btn, "RIGHT", -18, 0)
					local textW = math.min(math.ceil(btn.Text:GetStringWidth()), math.max(0, col.width - 24))
					btn.SortArrow:SetPoint("LEFT", btn, "LEFT", 6 + textW + 4, 0)
				end
				btn.SortArrow:Show()
			else
				btn.Text:SetPoint("LEFT", btn, "LEFT", 6, 0)
				btn.Text:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
				btn.Text:SetTextColor(0.78, 0.75, 0.68)
				btn.ActiveBar:Hide()
				btn.SortArrow:Hide()
			end
		else
			btn:Hide()
		end
	end
end

local function SetupActionsDropdown(dropdown)
	local L = ns.L
	dropdown:SetText(L.UI_ACTIONS)

	dropdown:SetupMenu(function(_, rootDescription)
		local count = #filteredEntries
		AddMenuIconButton(rootDescription, "common-icons-blueprints", string.format(L.UI_ACTION_EXPORT_CSV, count), function()
			if count == 0 then
				ShowToast(L.UI_NO_VISIBLE_EXPORT, false)
				return
			end
			local csv = currentTab == "mail" and ns.Export:MailsToCSV(filteredEntries) or ns.Export:TradesToCSV(filteredEntries)
			local title = currentTab == "mail" and L.UI_EXPORT_MAIL_CSV or L.UI_EXPORT_TRADE_CSV
			ns.CopyDialog:Show(title, L.UI_COPY_HINT, csv)
		end)

		AddMenuIconButton(rootDescription, "common-icons-blueprints", string.format(L.UI_ACTION_EXPORT_JSON, count), function()
			if count == 0 then
				ShowToast(L.UI_NO_VISIBLE_EXPORT, false)
				return
			end
			local json, err = currentTab == "mail" and ns.Export:MailsToJSON(filteredEntries) or ns.Export:TradesToJSON(filteredEntries)
			if not json then
				ShowToast(err or L.UI_EXPORT_FAILED, false)
				return
			end
			local title = currentTab == "mail" and L.UI_EXPORT_MAIL_JSON or L.UI_EXPORT_TRADE_JSON
			ns.CopyDialog:Show(title, L.UI_COPY_HINT, json)
		end)

		AddMenuIconButton(rootDescription, "UI-RefreshButton", L.UI_ACTION_RESET_WINDOW, function()
			ResetWindowGeometry()
		end, { r = 0.92, g = 0.85, b = 0.65 })

		AddMenuIconButton(rootDescription, "questlog-icon-setting", L.UI_ACTION_OPEN_SETTINGS, function()
			if ns.Options and ns.Options.Open then
				ns.Options:Open()
			end
		end)

		rootDescription:CreateDivider()

		local delLabel = currentTab == "mail" and L.UI_ACTION_DELETE_ALL_MAIL or L.UI_ACTION_DELETE_ALL_TRADES
		AddMenuIconButton(rootDescription, "common-icon-delete", "|cffff7c75" .. delLabel .. "|r", function()
			RequestDeleteAll()
		end, { r = 1.0, g = 0.48, b = 0.45 })
	end)
end

local TAB_MAIL_ICON = type(CreateAtlasMarkup) == "function"
	and CreateAtlasMarkup("ui-hud-minimap-mail-up", 16, 12, 0, 0)
	or "|A:ui-hud-minimap-mail-up:12:16:0:0|a"
local TAB_TRADE_ICON = type(CreateAtlasMarkup) == "function"
	and CreateAtlasMarkup("uitools-icon-refresh", 14, 14, 0, 0)
	or "|A:uitools-icon-refresh:14:14:0:0|a"
local TAB_CLEAR_BACKUP_ICON = type(CreateAtlasMarkup) == "function"
	and CreateAtlasMarkup("common-icon-delete", 14, 14, 0, 0, 255, 140, 120)
	or "|A:common-icon-delete:14:14:0:0:255:140:120|a"

local function UpdateTabs()
	if not mainFrame or not mainFrame.Tabs then
		return
	end
	local L = ns.L
	mainFrame.Tab1:SetText(string.format("%s %s (%d)", TAB_TRADE_ICON, L.UI_TAB_TRADE, ns.Store:GetTradeCount()))
	mainFrame.Tab2:SetText(string.format("%s %s (%d)", TAB_MAIL_ICON, L.UI_TAB_MAIL, ns.Store:GetMailCount()))

	if type(PanelTemplates_TabResize) == "function" then
		PanelTemplates_TabResize(mainFrame.Tab1, 0)
		PanelTemplates_TabResize(mainFrame.Tab2, 0)
	end
	if type(PanelTemplates_SetTab) == "function" then
		PanelTemplates_SetTab(mainFrame, currentTab == "trade" and 1 or 2)
	end

	if mainFrame.ClearBackupTab then
		local hasBackup = ns.Migration and type(ns.Migration.HasLegacyBackup) == "function" and ns.Migration:HasLegacyBackup()
		if hasBackup then
			mainFrame.ClearBackupTab:SetText(string.format("%s |cffff9478%s|r", TAB_CLEAR_BACKUP_ICON, L.OPTIONS_CLEAR_V1_BACKUP_BUTTON))
			if type(PanelTemplates_DeselectTab) == "function" then
				PanelTemplates_DeselectTab(mainFrame.ClearBackupTab)
			end
			if type(PanelTemplates_TabResize) == "function" then
				PanelTemplates_TabResize(mainFrame.ClearBackupTab, 0)
			end
			mainFrame.ClearBackupTab:Show()
		else
			mainFrame.ClearBackupTab:Hide()
		end
	end
end

function LogWindow:RelayoutTable()
	if not mainFrame or not mainFrame.ScrollBox then
		return
	end
	local width = mainFrame.ScrollBox:GetWidth()
	if not width or width <= 0 then
		return
	end
	ComputeColumnLayout(width)
	UpdateHeaders()
	mainFrame.ScrollBox:ForEachFrame(function(row)
		ApplyCellLayoutToRow(row)
	end)
end

function LogWindow:SwitchTab(tab)
	if tab ~= "mail" and tab ~= "trade" then
		return
	end
	if currentTab == tab and mainFrame then
		return
	end
	UIFormat.PlaySound("IG_CHARACTER_INFO_TAB")
	currentTab = tab
	selectedId = nil
	ns.FilterPopover:Hide()
	ns.DetailPopout:Hide()

	if mainFrame and mainFrame.SearchBox then
		mainFrame.SearchBox:SetText(tabSearch[currentTab])
		mainFrame.SearchBox.Instructions:SetText(
			currentTab == "mail" and ns.L.UI_SEARCH_MAIL_PLACEHOLDER or ns.L.UI_SEARCH_TRADE_PLACEHOLDER
		)
	end

	self:RelayoutTable()
	self:Refresh()
end

function LogWindow:SelectEntry(id, forceOpen)
	if not forceOpen and selectedId == id then
		UIFormat.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_OFF")
		selectedId = nil
		ns.DetailPopout:Hide()
		self:Refresh()
		return
	end

	UIFormat.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
	selectedId = id
	self:Refresh()
end

function LogWindow:StepSelection(delta)
	if #filteredEntries == 0 then
		return
	end
	local idx = nil
	if selectedId then
		for i = 1, #filteredEntries do
			if filteredEntries[i].id == selectedId then
				idx = i
				break
			end
		end
	end
	local nextIdx = idx and math.max(1, math.min(#filteredEntries, idx + delta)) or 1
	selectedId = filteredEntries[nextIdx].id
	self:Refresh()
	if mainFrame and mainFrame.ScrollBox then
		mainFrame.ScrollBox:ScrollToElementDataIndex(nextIdx)
	end
end

function LogWindow:Refresh()
	if not mainFrame or not mainFrame:IsShown() then
		return
	end

	local L = ns.L
	UpdateTabs()
	BuildFilteredAndSorted()

	local totalCount = currentTab == "mail" and ns.Store:GetMailCount() or ns.Store:GetTradeCount()
	mainFrame.CounterText:SetText(string.format(L.UI_ENTRY_COUNTER, #filteredEntries, totalCount))
	ns.FilterPopover:Refresh(true)

	UpdateHeaders()
	UpdateFooterGold()

	local dataProvider = CreateDataProvider()
	for i = 1, #filteredEntries do
		dataProvider:Insert({
			index = i,
			tab = currentTab,
			entry = filteredEntries[i],
		})
	end
	mainFrame.ScrollBox:SetDataProvider(dataProvider, ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition)

	-- Empty state handling
	if #filteredEntries == 0 then
		local hasActiveSearchOrFilters = (tabSearch[currentTab] ~= "") or GetActiveFilterCount(currentTab) > 0
		if totalCount == 0 then
			mainFrame.EmptyTitle:SetText(currentTab == "mail" and L.UI_EMPTY_MAIL_TITLE or L.UI_EMPTY_TRADE_TITLE)
			mainFrame.EmptyDesc:SetText(L.UI_EMPTY_RECORDED_DESC)
			mainFrame.EmptyResetBtn:Hide()
		else
			mainFrame.EmptyTitle:SetText(L.UI_EMPTY_MATCH_TITLE)
			mainFrame.EmptyDesc:SetText(L.UI_EMPTY_MATCH_DESC)
			mainFrame.EmptyResetBtn:SetShown(hasActiveSearchOrFilters)
		end
		mainFrame.EmptyState:Show()
	else
		mainFrame.EmptyState:Hide()
	end

	-- Sync popout
	if selectedId then
		local foundEntry, foundIdx
		for i = 1, #filteredEntries do
			if filteredEntries[i].id == selectedId then
				foundEntry = filteredEntries[i]
				foundIdx = i
				break
			end
		end
		if foundEntry then
			ns.DetailPopout:ShowEntry(currentTab, foundEntry, foundIdx, #filteredEntries)
		else
			selectedId = nil
			ns.DetailPopout:Hide()
		end
	end
end

local function CreateMainWindow()
	if mainFrame then
		return mainFrame
	end

	RegisterDeleteAllPopup()
	local L = ns.L
	local ui = ns.DB:GetUISettings()

	local f = CreateFrame("Frame", "BoostingToolsMainFrame", UIParent, "ButtonFrameTemplate")
	local initW = math.max(MIN_WIDTH, math.min(MAX_WIDTH, ui.width or DEFAULT_WIDTH))
	local initH = math.max(MIN_HEIGHT, math.min(MAX_HEIGHT, ui.height or DEFAULT_HEIGHT))
	f:SetSize(initW, initH)

	if ui.point and ui.x and ui.y then
		f:SetPoint(ui.point, UIParent, ui.relPoint or ui.point, ui.x, ui.y)
	else
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	end

	if type(f.SetTitle) == "function" then
		f:SetTitle(L.ADDON_NAME)
	elseif f.TitleContainer and f.TitleContainer.TitleText then
		f.TitleContainer.TitleText:SetText(L.ADDON_NAME)
	end

	-- Replace Blizzard's smooth gold portrait circle with our unclipped gear emblem
	if type(ButtonFrameTemplate_HidePortrait) == "function" then
		ButtonFrameTemplate_HidePortrait(f)
	else
		if type(f.SetBorder) == "function" then
			f:SetBorder("ButtonFrameTemplateNoPortrait")
		end
		if type(f.SetPortraitShown) == "function" then
			f:SetPortraitShown(false)
		end
	end
	if type(f.SetTitleOffsets) == "function" then
		f:SetTitleOffsets(58, -24)
	end

	local addonFolder = ns.addonName or "BoostingTools"
	local gearIconPath = "Interface\\AddOns\\" .. addonFolder .. "\\Media\\Icon.tga"
	local easterEggPortrait = "Interface\\AddOns\\" .. addonFolder .. "\\Media\\Zaazu.tga"
	local easterEggSoundHandle = nil
	local easterEggFallbackTimer = nil
	local easterEggClickCount = 0
	local easterEggLastClick = 0
	local EASTER_EGG_CLICKS_REQUIRED = 5
	local EASTER_EGG_CLICK_WINDOW = 3.0

	local portraitBtn = CreateFrame("Button", nil, f)
	portraitBtn:SetSize(66, 66)
	portraitBtn:SetPoint("TOPLEFT", f, "TOPLEFT", -7, 11)
	portraitBtn:SetFrameLevel(f:GetFrameLevel() + 520)
	portraitBtn:RegisterForClicks("LeftButtonUp")
	portraitBtn:RegisterForDrag("LeftButton")
	portraitBtn:SetScript("OnDragStart", function()
		ns.FilterPopover:Hide()
		f:StartMoving()
	end)
	portraitBtn:SetScript("OnDragStop", function()
		f:StopMovingOrSizing()
		SaveWindowGeometry()
		ns.DetailPopout:UpdateDockMode()
	end)

	local gearTex = portraitBtn:CreateTexture(nil, "ARTWORK")
	gearTex:SetSize(78, 78)
	gearTex:SetPoint("CENTER", portraitBtn, "CENTER", 0, 0)
	gearTex:SetTexture(gearIconPath)

	-- Circle-masked Easter egg portrait centered inside the gear's inner medallion
	local eggTex = portraitBtn:CreateTexture(nil, "OVERLAY")
	eggTex:SetSize(44, 44)
	eggTex:SetPoint("CENTER", portraitBtn, "CENTER", 0, 0)
	eggTex:SetTexture(easterEggPortrait)
	eggTex:Hide()

	local eggMask = portraitBtn:CreateMaskTexture()
	eggMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	eggMask:SetAllPoints(eggTex)
	eggTex:AddMaskTexture(eggMask)

	local popAnim = nil
	local wiggleAnim = nil

	if type(eggTex.CreateAnimationGroup) == "function" then
		popAnim = eggTex:CreateAnimationGroup()
		local popUp = popAnim:CreateAnimation("Scale")
		popUp:SetOrder(1)
		popUp:SetDuration(0.13)
		popUp:SetScaleFrom(0.25, 0.25)
		popUp:SetScaleTo(1.18, 1.18)
		popUp:SetOrigin("CENTER", 0, 0)
		popUp:SetSmoothing("OUT")

		local popSettle = popAnim:CreateAnimation("Scale")
		popSettle:SetOrder(2)
		popSettle:SetDuration(0.10)
		popSettle:SetScaleFrom(1.18, 1.18)
		popSettle:SetScaleTo(1.0, 1.0)
		popSettle:SetOrigin("CENTER", 0, 0)
		popSettle:SetSmoothing("IN_OUT")

		wiggleAnim = eggTex:CreateAnimationGroup()
		wiggleAnim:SetLooping("REPEAT")

		local tiltRight = wiggleAnim:CreateAnimation("Rotation")
		tiltRight:SetOrder(1)
		tiltRight:SetDuration(0.14)
		tiltRight:SetDegrees(9)
		tiltRight:SetOrigin("CENTER", 0, 0)
		tiltRight:SetSmoothing("IN_OUT")

		local tiltLeft = wiggleAnim:CreateAnimation("Rotation")
		tiltLeft:SetOrder(2)
		tiltLeft:SetDuration(0.28)
		tiltLeft:SetDegrees(-18)
		tiltLeft:SetOrigin("CENTER", 0, 0)
		tiltLeft:SetSmoothing("IN_OUT")

		local tiltCenter = wiggleAnim:CreateAnimation("Rotation")
		tiltCenter:SetOrder(3)
		tiltCenter:SetDuration(0.14)
		tiltCenter:SetDegrees(9)
		tiltCenter:SetOrigin("CENTER", 0, 0)
		tiltCenter:SetSmoothing("IN_OUT")

		popAnim:SetScript("OnFinished", function()
			if easterEggSoundHandle or easterEggFallbackTimer then
				wiggleAnim:Play()
			end
		end)
	end

	local function ResetEasterEggPortrait()
		if easterEggFallbackTimer and type(easterEggFallbackTimer.Cancel) == "function" then
			easterEggFallbackTimer:Cancel()
		end
		easterEggFallbackTimer = nil
		easterEggSoundHandle = nil
		easterEggClickCount = 0
		easterEggLastClick = 0
		if popAnim then
			popAnim:Stop()
		end
		if wiggleAnim then
			wiggleAnim:Stop()
		end
		portraitBtn:UnregisterEvent("SOUNDKIT_FINISHED")
		eggTex:Hide()
	end

	portraitBtn:SetScript("OnEvent", function(_, event, finishedHandle)
		if event == "SOUNDKIT_FINISHED" and easterEggSoundHandle and finishedHandle == easterEggSoundHandle then
			ResetEasterEggPortrait()
		end
	end)

	portraitBtn:SetScript("OnClick", function()
		if easterEggSoundHandle or easterEggFallbackTimer then
			return
		end

		local now = type(GetTime) == "function" and GetTime() or time()
		if (now - easterEggLastClick) > EASTER_EGG_CLICK_WINDOW then
			easterEggClickCount = 0
		end
		easterEggClickCount = easterEggClickCount + 1
		easterEggLastClick = now

		if easterEggClickCount < EASTER_EGG_CLICKS_REQUIRED then
			return
		end
		easterEggClickCount = 0

		eggTex:Show()
		if popAnim then
			popAnim:Stop()
			if wiggleAnim then
				wiggleAnim:Stop()
			end
			popAnim:Play()
		end

		local willPlay, soundHandle = false, nil
		if type(PlaySound) == "function" then
			local ok, played, handle = pcall(PlaySound, 144100, "Master", true, true)
			if ok then
				willPlay, soundHandle = played, handle
			end
		end

		if willPlay and soundHandle then
			easterEggSoundHandle = soundHandle
			portraitBtn:RegisterEvent("SOUNDKIT_FINISHED")
			if C_Timer and type(C_Timer.NewTimer) == "function" then
				easterEggFallbackTimer = C_Timer.NewTimer(10, ResetEasterEggPortrait)
			end
		elseif C_Timer and type(C_Timer.NewTimer) == "function" then
			-- Sound muted/disabled fallback: flash the portrait briefly then restore
			easterEggFallbackTimer = C_Timer.NewTimer(2, ResetEasterEggPortrait)
		else
			ResetEasterEggPortrait()
		end
	end)

	f.ResetEasterEggPortrait = ResetEasterEggPortrait

	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:SetMovable(true)
	f:SetResizable(true)
	f:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
	f:EnableMouse(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self)
		ns.FilterPopover:Hide()
		self:StartMoving()
	end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		SaveWindowGeometry()
		ns.DetailPopout:UpdateDockMode()
	end)
	f:Hide()

	-- Re-anchor native Inset to give room for toolbar & footer
	if f.Inset then
		f.Inset:ClearAllPoints()
		f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -64)
		f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 30)
	end

	-- Settings gear button in top-right header next to CloseButton (matches CloseButton frameLevel above NineSlice)
	local settingsBtn = CreateFrame("Button", nil, f)
	settingsBtn:SetSize(25, 25)
	settingsBtn:SetFrameLevel(f.CloseButton:GetFrameLevel())
	settingsBtn:SetPoint("RIGHT", f.CloseButton, "LEFT", 1, -1)
	settingsBtn:SetNormalAtlas("common-dropdown-a-button-settings-shadowless")
	settingsBtn:SetPushedAtlas("common-dropdown-a-button-settings-pressed-shadowless")
	settingsBtn:SetHighlightAtlas("common-dropdown-a-button-settings-hover-shadowless")
	settingsBtn:SetScript("OnClick", function()
		UIFormat.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		if ns.Options and ns.Options.Open then
			ns.Options:Open()
		end
	end)
	settingsBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UI_ACTION_OPEN_SETTINGS)
		GameTooltip:Show()
	end)
	settingsBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

	-- Toolbar strip (clears the circular portrait on the left)
	local toolbar = CreateFrame("Frame", nil, f)
	toolbar:SetHeight(28)
	toolbar:SetPoint("TOPLEFT", f, "TOPLEFT", 64, -30)
	toolbar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -30)

	local searchBox = CreateFrame("EditBox", nil, toolbar, "SearchBoxTemplate")
	searchBox:SetSize(260, 22)
	searchBox:SetPoint("LEFT", toolbar, "LEFT", 0, 0)
	searchBox:SetAutoFocus(false)
	searchBox.Instructions:SetText(
		currentTab == "trade" and L.UI_SEARCH_TRADE_PLACEHOLDER or L.UI_SEARCH_MAIL_PLACEHOLDER
	)
	searchBox:HookScript("OnTextChanged", function(self)
		local text = self:GetText() or ""
		if text == tabSearch[currentTab] then
			return
		end
		tabSearch[currentTab] = text
		if searchDebounceTimer and type(searchDebounceTimer.Cancel) == "function" then
			searchDebounceTimer:Cancel()
		end
		if C_Timer and type(C_Timer.NewTimer) == "function" then
			searchDebounceTimer = C_Timer.NewTimer(0.12, function()
				LogWindow:Refresh()
			end)
		else
			LogWindow:Refresh()
		end
	end)
	searchBox:HookScript("OnEnterPressed", function(self)
		self:ClearFocus()
	end)
	searchBox:HookScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	f.SearchBox = searchBox

	local filterTrigger = ns.FilterPopover:Create(f, toolbar, {
		getTab = function() return currentTab end,
		getFilters = function() return tabFilters[currentTab] end,
		getActiveCount = function() return GetActiveFilterCount(currentTab) end,
		onChanged = function()
			LogWindow:Refresh()
		end,
		onReset = function()
			ResetTabFilters()
		end,
	})
	filterTrigger:SetPoint("LEFT", searchBox, "RIGHT", 10, 0)
	f.FilterTrigger = filterTrigger

	local actionsDropdown = CreateFrame("DropdownButton", nil, toolbar, "WowStyle1FilterDropdownTemplate")
	actionsDropdown.resizeToText = false
	actionsDropdown:SetSize(112, 22)
	if actionsDropdown.Text then
		actionsDropdown.Text:SetHeight(22)
	end
	actionsDropdown:SetPoint("RIGHT", toolbar, "RIGHT", 0, 0)
	SetupActionsDropdown(actionsDropdown)
	f.ActionsDropdown = actionsDropdown

	local counterText = toolbar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	counterText:SetPoint("RIGHT", actionsDropdown, "LEFT", -12, 0)
	counterText:SetTextColor(0.70, 0.68, 0.63)
	f.CounterText = counterText

	-- Sticky sortable column header bar inside Inset
	local inset = f.Inset
	local headerBar = CreateFrame("Frame", nil, inset)
	headerBar:SetHeight(26)
	headerBar:SetPoint("TOPLEFT", inset, "TOPLEFT", 4, -4)
	headerBar:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -24, -4)

	local headerBg = headerBar:CreateTexture(nil, "BACKGROUND")
	headerBg:SetAllPoints()
	headerBg:SetColorTexture(0.12, 0.13, 0.17, 0.95)

	local headerBottom = headerBar:CreateTexture(nil, "BORDER")
	headerBottom:SetHeight(1)
	headerBottom:SetPoint("BOTTOMLEFT", headerBar, "BOTTOMLEFT", 0, 0)
	headerBottom:SetPoint("BOTTOMRIGHT", headerBar, "BOTTOMRIGHT", 0, 0)
	headerBottom:SetColorTexture(0.45, 0.37, 0.24, 0.85)

	f.HeaderBar = headerBar
	f.HeaderButtons = {}

	for i = 1, 7 do
		local hBtn = CreateFrame("Button", nil, headerBar)
		hBtn:SetHeight(26)
		hBtn:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

		local text = hBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		text:SetPoint("LEFT", hBtn, "LEFT", 6, 0)
		text:SetPoint("RIGHT", hBtn, "RIGHT", -6, 0)
		text:SetWordWrap(false)
		hBtn.Text = text

		local sortArrow = hBtn:CreateTexture(nil, "OVERLAY")
		sortArrow:SetAtlas("auctionhouse-ui-sortarrow", false)
		sortArrow:SetSize(9, 9)
		sortArrow:Hide()
		hBtn.SortArrow = sortArrow

		local activeBar = hBtn:CreateTexture(nil, "OVERLAY")
		activeBar:SetHeight(2)
		activeBar:SetPoint("BOTTOMLEFT", hBtn, "BOTTOMLEFT", 2, 0)
		activeBar:SetPoint("BOTTOMRIGHT", hBtn, "BOTTOMRIGHT", -2, 0)
		activeBar:SetColorTexture(0.85, 0.68, 0.34, 1)
		activeBar:Hide()
		hBtn.ActiveBar = activeBar

		hBtn:SetScript("OnClick", function(self)
			if not self.colKey then
				return
			end
			UIFormat.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
			local st = tabSort[currentTab]
			if st.col == self.colKey then
				st.dir = st.dir == "asc" and "desc" or "asc"
			else
				st.col = self.colKey
				if self.colKey == "timestamp" or self.colKey == "attachments" or self.colKey == "give" or self.colKey == "recv" then
					st.dir = "desc"
				else
					st.dir = "asc"
				end
			end
			LogWindow:Refresh()
		end)

		f.HeaderButtons[i] = hBtn
	end

	-- Virtualized WowScrollBoxList + MinimalScrollBar
	local scrollBox = CreateFrame("Frame", nil, inset, "WowScrollBoxList")
	scrollBox:SetPoint("TOPLEFT", headerBar, "BOTTOMLEFT", 0, -1)
	scrollBox:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -24, 4)

	local scrollBar = CreateFrame("EventFrame", nil, inset, "MinimalScrollBar")
	scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 5, 0)
	scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 5, 0)

	local view = CreateScrollBoxListLinearView()
	view:SetElementExtent(ROW_HEIGHT)
	view:SetElementInitializer("Button", InitializeTableRow)
	ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

	f.ScrollBox = scrollBox
	f.ScrollBar = scrollBar

	-- Contextual Empty State
	local emptyState = CreateFrame("Frame", nil, inset)
	emptyState:SetAllPoints(scrollBox)
	emptyState:Hide()

	local emptyTitle = emptyState:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	emptyTitle:SetPoint("CENTER", emptyState, "CENTER", 0, 18)

	local emptyDesc = emptyState:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	emptyDesc:SetPoint("TOP", emptyTitle, "BOTTOM", 0, -6)
	emptyDesc:SetTextColor(0.65, 0.67, 0.72)

	local emptyResetBtn = CreateFrame("Button", nil, emptyState, "UIPanelButtonTemplate")
	emptyResetBtn:SetSize(160, 24)
	emptyResetBtn:SetPoint("TOP", emptyDesc, "BOTTOM", 0, -12)
	emptyResetBtn:SetText(L.UI_RESET_SEARCH_FILTERS)
	emptyResetBtn:SetScript("OnClick", function()
		UIFormat.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_OFF")
		tabSearch[currentTab] = ""
		searchBox:SetText("")
		ResetTabFilters()
	end)

	f.EmptyState = emptyState
	f.EmptyTitle = emptyTitle
	f.EmptyDesc = emptyDesc
	f.EmptyResetBtn = emptyResetBtn

	-- Footer Bar (Shortcut Hints + Clickable Net / In-Out Toggle)
	local footer = CreateFrame("Frame", nil, f)
	footer:SetHeight(24)
	footer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 4)
	footer:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -26, 4)

	local hints = footer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hints:SetPoint("LEFT", footer, "LEFT", 2, 0)
	hints:SetTextColor(0.56, 0.58, 0.63)
	hints:SetText(L.UI_FOOTER_HINTS)

	local goldToggle = CreateFrame("Button", nil, footer, "BackdropTemplate")
	goldToggle:SetHeight(20)
	goldToggle:SetPoint("RIGHT", footer, "RIGHT", -2, 0)
	goldToggle:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 10,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	goldToggle:SetBackdropColor(0.06, 0.07, 0.09, 0.9)
	goldToggle:SetBackdropBorderColor(0.45, 0.37, 0.24, 0.8)

	local goldToggleText = goldToggle:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	goldToggleText:SetPoint("CENTER", goldToggle, "CENTER", 0, 0)
	goldToggle.Text = goldToggleText

	goldToggle:SetScript("OnClick", function()
		UIFormat.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		local settings = ns.DB:GetUISettings()
		settings.footerGoldMode = settings.footerGoldMode == "inout" and "net" or "inout"
		UpdateFooterGold()
	end)
	goldToggle:SetScript("OnEnter", function(self)
		self:SetBackdropBorderColor(0.85, 0.68, 0.34, 1)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UI_FOOTER_GOLD_TOOLTIP)
		GameTooltip:Show()
	end)
	goldToggle:SetScript("OnLeave", function(self)
		self:SetBackdropBorderColor(0.45, 0.37, 0.24, 0.8)
		GameTooltip:Hide()
	end)
	f.FooterGoldBtn = goldToggle

	-- Bottom Blizzard Tabs (Auction House / Character Frame style)
	local tab1 = CreateFrame("Button", "BoostingToolsMainFrameTab1", f, "PanelTabButtonTemplate")
	tab1:SetID(1)
	tab1:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 12, 2)
	tab1:SetScript("OnClick", function()
		LogWindow:SwitchTab("trade")
	end)

	local tab2 = CreateFrame("Button", "BoostingToolsMainFrameTab2", f, "PanelTabButtonTemplate")
	tab2:SetID(2)
	tab2:SetPoint("LEFT", tab1, "RIGHT", 4, 0)
	tab2:SetScript("OnClick", function()
		LogWindow:SwitchTab("mail")
	end)

	local clearBackupTab = CreateFrame("Button", "BoostingToolsMainFrameClearBackupTab", f, "PanelTabButtonTemplate")
	clearBackupTab:SetPoint("LEFT", tab2, "RIGHT", 4, 0)
	clearBackupTab:SetScript("OnClick", function()
		UIFormat.PlaySound("IG_CHARACTER_INFO_TAB")
		if ns.Options and type(ns.Options.RequestClearLegacyBackup) == "function" then
			ns.Options:RequestClearLegacyBackup()
		end
	end)
	clearBackupTab:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L.OPTIONS_CLEAR_V1_BACKUP_BUTTON, 1, 0.82, 0)
		GameTooltip:AddLine(L.OPTIONS_CLEAR_V1_BACKUP_TOOLTIP, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	clearBackupTab:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	clearBackupTab:Hide()

	f.Tab1 = tab1
	f.Tab2 = tab2
	f.ClearBackupTab = clearBackupTab
	f.Tabs = { tab1, tab2 }
	if type(PanelTemplates_SetNumTabs) == "function" then
		PanelTemplates_SetNumTabs(f, 2)
		PanelTemplates_SetTab(f, 1)
	end

	-- Resize Grip + Live Size HUD (elevated pill frame above Inset/ScrollBox/NineSlice)
	local resizeHud = CreateFrame("Frame", nil, f, "BackdropTemplate")
	resizeHud:SetSize(88, 22)
	resizeHud:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -28, 36)
	resizeHud:SetFrameLevel(f:GetFrameLevel() + 530)
	resizeHud:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 10,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	resizeHud:SetBackdropColor(0.06, 0.07, 0.10, 0.95)
	resizeHud:SetBackdropBorderColor(0.75, 0.60, 0.32, 1)
	resizeHud:Hide()

	local resizeHudText = resizeHud:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	resizeHudText:SetPoint("CENTER", resizeHud, "CENTER", 0, 0)
	resizeHudText:SetTextColor(1, 0.82, 0)
	resizeHud.Text = resizeHudText
	f.ResizeHud = resizeHud

	local resizeBtn = CreateFrame("Button", nil, f, "PanelResizeButtonTemplate")
	resizeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
	resizeBtn:Init(f, MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
	resizeBtn:SetScript("OnDoubleClick", function()
		ResetWindowGeometry()
	end)
	resizeBtn:HookScript("OnMouseDown", function()
		ns.FilterPopover:Hide()
		resizeHud.Text:SetText(string.format("%d x %d", math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5)))
		resizeHud:Show()
	end)
	resizeBtn:HookScript("OnMouseUp", function()
		resizeHud:Hide()
		SaveWindowGeometry()
		LogWindow:RelayoutTable()
		ns.DetailPopout:UpdateDockMode()
	end)

	f:HookScript("OnSizeChanged", function(self, w, h)
		if resizeHud:IsShown() then
			resizeHud.Text:SetText(string.format("%d x %d", math.floor(w + 0.5), math.floor(h + 0.5)))
		end
		LogWindow:RelayoutTable()
		ns.DetailPopout:UpdateDockMode()
	end)

	-- Undo Toast Banner
	local toast = CreateFrame("Frame", nil, f, "BackdropTemplate")
	toast:SetHeight(30)
	toast:SetPoint("BOTTOM", f, "BOTTOM", 0, 36)
	toast:SetFrameLevel(f:GetFrameLevel() + 530)
	toast:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 12,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	toast:SetBackdropColor(0.08, 0.09, 0.12, 0.96)
	toast:SetBackdropBorderColor(0.75, 0.60, 0.32, 1)
	toast:Hide()

	local toastText = toast:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	toastText:SetPoint("LEFT", toast, "LEFT", 12, 0)
	toast.Text = toastText

	local undoBtn = CreateFrame("Button", nil, toast, "UIPanelButtonTemplate")
	undoBtn:SetSize(56, 20)
	undoBtn:SetPoint("RIGHT", toast, "RIGHT", -8, 0)
	undoBtn:SetText(L.UI_UNDO)
	undoBtn:SetScript("OnClick", function()
		UIFormat.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		UndoLastDelete()
	end)
	toast.UndoBtn = undoBtn
	f.Toast = toast

	-- Create right-side detail popout
	ns.DetailPopout:Create(f, {
		onClose = function()
			selectedId = nil
			ns.DetailPopout:Hide()
			LogWindow:Refresh()
		end,
		onStep = function(delta)
			LogWindow:StepSelection(delta)
		end,
		onCopyProof = function(tab, entry)
			CopyEntryProof(tab, entry)
		end,
		onFilterPlayer = function(tab, entry)
			FilterByEntryCounterparty(tab, entry)
		end,
	})

	-- Out-of-combat keyboard navigation (Up/Down rows, Esc closes popover/popout before window)
	local function EnsureKeyboardNavState(frame)
		if Secrets.IsInCombatLockdown() then
			return
		end
		frame:EnableKeyboard(true)
		frame:SetPropagateKeyboardInput(true)
	end

	EnsureKeyboardNavState(f)
	f:SetScript("OnKeyDown", function(self, key)
		if Secrets.IsInCombatLockdown() then
			return
		end
		if searchBox:HasFocus() then
			self:SetPropagateKeyboardInput(true)
			return
		end
		if key == "ESCAPE" and type(StaticPopup_Visible) == "function" and StaticPopup_Visible(POPUP_LEGACY_BACKUP_NAG) then
			self:SetPropagateKeyboardInput(true)
			return
		end
		if key == "UP" or key == "DOWN" or (key == "ESCAPE" and (ns.FilterPopover:IsShown() or ns.DetailPopout:IsShown())) then
			self:SetPropagateKeyboardInput(false)
			if key == "UP" then
				LogWindow:StepSelection(-1)
			elseif key == "DOWN" then
				LogWindow:StepSelection(1)
			elseif ns.FilterPopover:IsShown() then
				ns.FilterPopover:Hide()
			else
				selectedId = nil
				ns.DetailPopout:Hide()
				LogWindow:Refresh()
			end
			if C_Timer and type(C_Timer.After) == "function" then
				C_Timer.After(0, function()
					if not Secrets.IsInCombatLockdown() then
						self:SetPropagateKeyboardInput(true)
					end
				end)
			end
		else
			self:SetPropagateKeyboardInput(true)
		end
	end)

	f:SetScript("OnShow", function(self)
		UIFormat.PlaySound("IG_CHARACTER_INFO_OPEN")
		EnsureKeyboardNavState(self)
		LogWindow:RelayoutTable()
		LogWindow:Refresh()
		MaybeShowLegacyBackupNag()
	end)
	f:SetScript("OnHide", function()
		UIFormat.PlaySound("IG_CHARACTER_INFO_CLOSE")
		if f.ResetEasterEggPortrait then
			f.ResetEasterEggPortrait()
		end
		selectedId = nil
		ns.FilterPopover:Hide()
		ns.DetailPopout:Hide()
		HideToast()
		GameTooltip:Hide()
	end)

	if type(UISpecialFrames) == "table" then
		table.insert(UISpecialFrames, "BoostingToolsMainFrame")
	end

	mainFrame = f
	return f
end

function LogWindow:Initialize()
	ns.Events:Register("LOGS_CHANGED", function()
		if mainFrame and mainFrame:IsShown() then
			LogWindow:Refresh()
		end
	end)
	ns.Events:Register("LEGACY_BACKUP_CLEARED", function()
		UpdateTabs()
	end)
end

function LogWindow:Show(tab)
	local f = CreateMainWindow()
	local wasShown = f:IsShown()

	if (tab == "mail" or tab == "trade") and tab ~= currentTab then
		if wasShown then
			self:SwitchTab(tab)
			f:Raise()
			return
		end
		currentTab = tab
		selectedId = nil
		ns.FilterPopover:Hide()
		ns.DetailPopout:Hide()
		if f.SearchBox then
			f.SearchBox:SetText(tabSearch[currentTab])
			f.SearchBox.Instructions:SetText(
				currentTab == "mail" and ns.L.UI_SEARCH_MAIL_PLACEHOLDER or ns.L.UI_SEARCH_TRADE_PLACEHOLDER
			)
		end
	end

	if wasShown then
		f:Raise()
		self:Refresh()
	else
		f:Show()
		f:Raise()
	end
end

function LogWindow:Toggle()
	if mainFrame and mainFrame:IsShown() then
		mainFrame:Hide()
	else
		self:Show()
	end
end

function LogWindow:OpenFiltered(tab, searchText)
	local targetTab = (tab == "mail" or tab == "trade") and tab or "trade"
	tabSearch[targetTab] = type(searchText) == "string" and searchText or ""
	self:Show(targetTab)
	if mainFrame and mainFrame.SearchBox then
		mainFrame.SearchBox:SetText(tabSearch[targetTab])
	end
	self:Refresh()
end

function LogWindow:ShowToast(message)
	if mainFrame and mainFrame:IsShown() and type(message) == "string" and message ~= "" then
		ShowToast(message, false)
	end
end
