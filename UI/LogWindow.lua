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
local ROW_HEIGHT = 26

local POPUP_DELETE_ALL = "BOOSTINGTOOLS_DELETE_ALL_LOGS"

local mainFrame = nil
local currentTab = "mail" -- "mail" | "trade"
local selectedId = nil
local filteredEntries = {}
local searchDebounceTimer = nil
local undoState = nil
local undoTimer = nil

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
		character = "all",
		goldOnly = false,
		playersOnly = false,
	},
	trade = {
		timeframe = "all",
		status = "all", -- "all" | "completed" | "void"
		character = "all",
		goldOnly = false,
	},
}

local TIMEFRAME_SECONDS = {
	["24h"] = 86400,
	["7d"] = 86400 * 7,
	["30d"] = 86400 * 30,
}

local MAIL_COLUMNS = {
	{ key = "timestamp", labelKey = "UI_COL_SERVER_TIME", width = 128, align = "LEFT" },
	{ key = "direction", labelKey = "UI_COL_TYPE", width = 66, align = "LEFT" },
	{ key = "sender", labelKey = "UI_COL_SENDER", width = 155, align = "LEFT" },
	{ key = "receiver", labelKey = "UI_COL_RECEIVER", width = 155, align = "LEFT" },
	{ key = "subject", labelKey = "UI_COL_SUBJECT", flex = 1.0, minWidth = 110, align = "LEFT" },
	{ key = "body", labelKey = "UI_COL_BODY", flex = 1.0, minWidth = 110, align = "LEFT" },
	{ key = "attachments", labelKey = "UI_COL_ATTACHMENTS", width = 148, align = "RIGHT" },
}

local TRADE_COLUMNS = {
	{ key = "timestamp", labelKey = "UI_COL_SERVER_TIME", width = 128, align = "LEFT" },
	{ key = "status", labelKey = "UI_COL_STATUS", width = 66, align = "LEFT" },
	{ key = "zone", labelKey = "UI_COL_LOCATION", flex = 0.85, minWidth = 115, align = "LEFT" },
	{ key = "player", labelKey = "UI_COL_YOU", flex = 0.9, minWidth = 135, align = "LEFT" },
	{ key = "target", labelKey = "UI_COL_TARGET", flex = 0.9, minWidth = 135, align = "LEFT" },
	{ key = "give", labelKey = "UI_COL_YOUR_OFFER", width = 148, align = "RIGHT" },
	{ key = "recv", labelKey = "UI_COL_TARGET_OFFER", width = 148, align = "RIGHT" },
}

local computedColumns = {}

local function GetActiveColumnDefs()
	return currentTab == "mail" and MAIL_COLUMNS or TRADE_COLUMNS
end

local function ComputeColumnLayout(availableWidth)
	local defs = GetActiveColumnDefs()
	local fixedSum = 0
	local flexWeight = 0

	for i = 1, #defs do
		local def = defs[i]
		if def.width then
			fixedSum = fixedSum + def.width
		else
			flexWeight = flexWeight + (def.flex or 1)
		end
	end

	local remaining = math.max(0, availableWidth - fixedSum)
	local layout = {}
	local x = 0

	for i = 1, #defs do
		local def = defs[i]
		local w
		if def.width then
			w = def.width
		else
			local share = flexWeight > 0 and (remaining * ((def.flex or 1) / flexWeight)) or 100
			w = math.max(def.minWidth or 80, math.floor(share))
		end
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

local function IsDefaultFilters(tab)
	local f = tabFilters[tab or currentTab]
	if f.timeframe ~= "all" or f.character ~= "all" or f.goldOnly then
		return false
	end
	if (tab or currentTab) == "mail" then
		return f.direction == "all" and not f.playersOnly
	else
		return f.status == "all"
	end
end

local function ResetTabFilters()
	if currentTab == "mail" then
		tabFilters.mail = {
			timeframe = "all",
			direction = "all",
			character = "all",
			goldOnly = false,
			playersOnly = false,
		}
	else
		tabFilters.trade = {
			timeframe = "all",
			status = "all",
			character = "all",
			goldOnly = false,
		}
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

	local list
	if currentTab == "mail" then
		local base = ns.Store:QueryMails({
			query = query,
			sinceTimestamp = sinceTs,
			character = f.character ~= "all" and f.character or nil,
			direction = f.direction ~= "all" and f.direction or nil,
		})
		list = {}
		for i = 1, #base do
			local e = base[i]
			local keep = true
			if f.goldOnly and (e.money or 0) <= 0 and (e.codAmount or 0) <= 0 then
				keep = false
			elseif f.playersOnly and ns.Store.IsSystemMail(e) then
				keep = false
			end
			if keep then
				list[#list + 1] = e
			end
		end
	else
		local base = ns.Store:QueryTrades({
			query = query,
			sinceTimestamp = sinceTs,
			character = f.character ~= "all" and f.character or nil,
		})
		list = {}
		for i = 1, #base do
			local e = base[i]
			local keep = true
			if f.status == "completed" and e.status ~= "completed" then
				keep = false
			elseif f.status == "void" and e.status == "completed" then
				keep = false
			elseif f.goldOnly and (e.playerMoney or 0) <= 0 and (e.targetMoney or 0) <= 0 then
				keep = false
			end
			if keep then
				list[#list + 1] = e
			end
		end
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
			va = (a.playerMoney or 0) + #ns.Store.GetTradeItemsForDisplay(a, "give") * 10
			vb = (b.playerMoney or 0) + #ns.Store.GetTradeItemsForDisplay(b, "give") * 10
		elseif col == "recv" then
			va = (a.targetMoney or 0) + #ns.Store.GetTradeItemsForDisplay(a, "recv") * 10
			vb = (b.targetMoney or 0) + #ns.Store.GetTradeItemsForDisplay(b, "recv") * 10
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

local function OpenRowContextMenu(owner, entry)
	if not (MenuUtil and type(MenuUtil.CreateContextMenu) == "function") then
		return
	end

	local L = ns.L
	local tab = currentTab
	local counterparty = GetPrimaryCounterparty(tab, entry)
	local shortName = counterparty:match("^([^%-]+)") or counterparty

	MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
		rootDescription:CreateButton(L.UI_CTX_INSPECT, function()
			LogWindow:SelectEntry(entry.id, true)
		end)

		if shortName ~= "" then
			rootDescription:CreateButton(string.format(L.UI_CTX_FILTER_PLAYER, shortName), function()
				FilterByEntryCounterparty(tab, entry)
			end)
		end

		rootDescription:CreateButton(L.UI_CTX_COPY_PROOF, function()
			CopyEntryProof(tab, entry)
		end)

		rootDescription:CreateDivider()

		rootDescription:CreateButton("|cffff7c75" .. L.UI_CTX_DELETE .. "|r", function()
			DeleteEntryWithUndo(tab, entry)
		end)
	end)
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
			"|cff55e07d%s +|r %s   |cff555964||r   |cffff7870%s -|r %s",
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

local function CreateTableRow(row)
	row:SetHeight(ROW_HEIGHT)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	local bg = row:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	row.Bg = bg

	local hover = row:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	hover:SetColorTexture(1, 0.92, 0.72, 0.08)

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
		local cell = CreateFrame("Frame", nil, row)
		cell:SetHeight(ROW_HEIGHT)

		local fs = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetWordWrap(false)
		fs:SetPoint("LEFT", cell, "LEFT", 6, 0)
		fs:SetPoint("RIGHT", cell, "RIGHT", -6, 0)
		cell.Text = fs

		if i == 1 then
			local clock = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			clock:SetWordWrap(false)
			clock:SetJustifyH("RIGHT")
			clock:SetPoint("RIGHT", cell, "RIGHT", -6, 0)
			clock:SetTextColor(0.55, 0.58, 0.63)
			cell.ClockText = clock
			fs:ClearAllPoints()
			fs:SetPoint("LEFT", cell, "LEFT", 6, 0)
			fs:SetPoint("RIGHT", clock, "LEFT", -4, 0)
			fs:SetJustifyH("LEFT")
		end

		if i == 6 or i == 7 then
			local bagBtn = CreateFrame("Button", nil, cell)
			bagBtn:SetSize(38, 18)
			bagBtn:SetPoint("LEFT", cell, "LEFT", 4, 0)
			bagBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")

			local bagText = bagBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
			bagText:SetAllPoints()
			bagText:SetJustifyH("CENTER")
			bagBtn.Text = bagText

			bagBtn:SetScript("OnEnter", function(self)
				if row.entry and self.itemCount and self.itemCount > 0 then
					ShowBagHoverTooltip(self, row.tab, row.entry, self.sideKey)
				end
			end)
			bagBtn:SetScript("OnLeave", function()
				GameTooltip:Hide()
			end)
			bagBtn:SetScript("OnClick", function(_, button)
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
			end)
			bagBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			cell.BagBtn = bagBtn
		end

		row.Cells[i] = cell
	end

	-- Time cell tooltip
	row.Cells[1]:EnableMouse(false)

	row:SetScript("OnEnter", function(self)
		if not self.entry then
			return
		end
		if self.tab == "trade" and self.entry.status ~= "completed" then
			local reasonText = UIFormat.GetTradeReasonText(self.entry.reason)
			if reasonText then
				GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
				GameTooltip:SetText(ns.L.UI_STATUS_VOID, 1, 0.49, 0.46)
				GameTooltip:AddLine(reasonText, 0.9, 0.85, 0.8)
				GameTooltip:AddLine(UIFormat.FormatFullTimestamp(self.entry.timestamp), 0.65, 0.67, 0.72)
				GameTooltip:Show()
				return
			end
		end
	end)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	row:SetScript("OnClick", function(self, button)
		if not self.entry then
			return
		end
		if button == "RightButton" then
			if IsShiftKeyDown() then
				DeleteEntryWithUndo(self.tab, self.entry)
			else
				OpenRowContextMenu(self, self.entry)
			end
		else
			LogWindow:SelectEntry(self.entry.id)
		end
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

local function BindAttachmentCell(cell, tab, items, money, isCOD, sideKey)
	local count = #items
	cell.BagBtn.itemCount = count
	cell.BagBtn.sideKey = sideKey
	if count > 0 then
		cell.BagBtn.Text:SetText("|cffd7b26dx" .. tostring(count) .. "|r")
		cell.BagBtn:EnableMouse(true)
		cell.BagBtn:Show()
	else
		cell.BagBtn.Text:SetText("|cff525660x0|r")
		cell.BagBtn:EnableMouse(false)
		cell.BagBtn:Show()
	end

	cell.Text:ClearAllPoints()
	cell.Text:SetPoint("LEFT", cell.BagBtn, "RIGHT", 2, 0)
	cell.Text:SetPoint("RIGHT", cell, "RIGHT", -6, 0)
	cell.Text:SetJustifyH("RIGHT")
	cell.Text:SetText(UIFormat.FormatMoneyRounded(money, isCOD))
end

local function ResetNormalCell(cell)
	if cell.BagBtn then
		cell.BagBtn:Hide()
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
		BindAttachmentCell(row.Cells[7], "mail", entry.items or {}, goldAmount, isCOD, "mail")
	else
		row.Cells[2].Text:SetText(UIFormat.FormatTradeStatusBadge(entry.status))
		row.Cells[3].Text:SetText("|cffcbc5b9" .. (entry.zone or "") .. "|r")
		row.Cells[4].Text:SetText(UIFormat.FormatEntity(entry.player, false, false))
		row.Cells[5].Text:SetText(UIFormat.FormatEntity(entry.target, false, entry.targetRestricted))

		local giveItems = ns.Store.GetTradeItemsForDisplay(entry, "give")
		local recvItems = ns.Store.GetTradeItemsForDisplay(entry, "recv")
		BindAttachmentCell(row.Cells[6], "trade", giveItems, entry.playerMoney or 0, false, "give")
		BindAttachmentCell(row.Cells[7], "trade", recvItems, entry.targetMoney or 0, false, "recv")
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
			if isSorted then
				local arrow = sortCfg.dir == "asc" and " ^" or " v"
				btn.Text:SetText(label .. arrow)
				btn.Text:SetTextColor(1, 0.82, 0)
				btn.ActiveBar:Show()
			else
				btn.Text:SetText(label)
				btn.Text:SetTextColor(0.78, 0.75, 0.68)
				btn.ActiveBar:Hide()
			end
			btn.Text:SetJustifyH(col.align or "LEFT")
		else
			btn:Hide()
		end
	end
end

local function SetupFilterDropdown(dropdown)
	local L = ns.L
	dropdown:SetText(L.UI_FILTERS)
	dropdown:SetIsDefaultCallback(function()
		return IsDefaultFilters(currentTab)
	end)
	dropdown:SetDefaultCallback(function()
		ResetTabFilters()
	end)

	dropdown:SetupMenu(function(_, rootDescription)
		local f = tabFilters[currentTab]

		rootDescription:CreateTitle(L.UI_FILTER_TIMEFRAME)
		local tfChoices = {
			{ "all", L.UI_TF_ALL },
			{ "24h", L.UI_TF_24H },
			{ "7d", L.UI_TF_7D },
			{ "30d", L.UI_TF_30D },
		}
		for i = 1, #tfChoices do
			local val, label = tfChoices[i][1], tfChoices[i][2]
			rootDescription:CreateRadio(
				label,
				function() return f.timeframe == val end,
				function()
					f.timeframe = val
					LogWindow:Refresh()
				end
			)
		end

		rootDescription:CreateDivider()

		if currentTab == "mail" then
			rootDescription:CreateTitle(L.UI_COL_TYPE)
			local dirChoices = {
				{ "all", L.UI_FILTER_ALL },
				{ "sent", L.UI_TYPE_SENT },
				{ "received", L.UI_TYPE_RECV },
			}
			for i = 1, #dirChoices do
				local val, label = dirChoices[i][1], dirChoices[i][2]
				rootDescription:CreateRadio(
					label,
					function() return f.direction == val end,
					function()
						f.direction = val
						LogWindow:Refresh()
					end
				)
			end
		else
			rootDescription:CreateTitle(L.UI_COL_STATUS)
			local stChoices = {
				{ "all", L.UI_FILTER_ALL },
				{ "completed", L.UI_STATUS_DONE },
				{ "void", L.UI_STATUS_VOID },
			}
			for i = 1, #stChoices do
				local val, label = stChoices[i][1], stChoices[i][2]
				rootDescription:CreateRadio(
					label,
					function() return f.status == val end,
					function()
						f.status = val
						LogWindow:Refresh()
					end
				)
			end
		end

		rootDescription:CreateDivider()

		local charSub = rootDescription:CreateButton(L.UI_FILTER_CHARACTER)
		charSub:CreateRadio(
			L.UI_FILTER_ALL_CHARACTERS,
			function() return f.character == "all" end,
			function()
				f.character = "all"
				LogWindow:Refresh()
			end
		)
		local chars = ns.Store:GetKnownCharacters()
		local currentChar = ns.Compat:GetPlayerFullName()
		for i = 1, #chars do
			local charName = chars[i]
			local display = charName == currentChar and (charName .. " (" .. L.UI_CURRENT_CHAR .. ")") or charName
			charSub:CreateRadio(
				display,
				function() return f.character == charName end,
				function()
					f.character = charName
					LogWindow:Refresh()
				end
			)
		end

		rootDescription:CreateDivider()
		rootDescription:CreateTitle(L.UI_FILTER_OPTIONS)

		rootDescription:CreateCheckbox(
			L.UI_FILTER_GOLD_ONLY,
			function() return f.goldOnly end,
			function()
				f.goldOnly = not f.goldOnly
				LogWindow:Refresh()
			end
		)

		if currentTab == "mail" then
			rootDescription:CreateCheckbox(
				L.UI_FILTER_PLAYERS_ONLY,
				function() return f.playersOnly end,
				function()
					f.playersOnly = not f.playersOnly
					LogWindow:Refresh()
				end
			)
		end
	end)
end

local function SetupActionsDropdown(dropdown)
	local L = ns.L
	dropdown:OverrideText(L.UI_ACTIONS)

	dropdown:SetupMenu(function(_, rootDescription)
		local count = #filteredEntries
		rootDescription:CreateButton(string.format(L.UI_ACTION_EXPORT_CSV, count), function()
			if count == 0 then
				ShowToast(L.UI_NO_VISIBLE_EXPORT, false)
				return
			end
			local csv = currentTab == "mail" and ns.Export:MailsToCSV(filteredEntries) or ns.Export:TradesToCSV(filteredEntries)
			local title = currentTab == "mail" and L.UI_EXPORT_MAIL_CSV or L.UI_EXPORT_TRADE_CSV
			ns.CopyDialog:Show(title, L.UI_COPY_HINT, csv)
		end)

		rootDescription:CreateButton(string.format(L.UI_ACTION_EXPORT_JSON, count), function()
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

		rootDescription:CreateButton(L.UI_ACTION_RESET_WINDOW, function()
			ResetWindowGeometry()
		end)

		rootDescription:CreateButton(L.UI_ACTION_OPEN_SETTINGS, function()
			if ns.Options and ns.Options.Open then
				ns.Options:Open()
			end
		end)

		rootDescription:CreateDivider()

		local delLabel = currentTab == "mail" and L.UI_ACTION_DELETE_ALL_MAIL or L.UI_ACTION_DELETE_ALL_TRADES
		rootDescription:CreateButton("|cffff7c75" .. delLabel .. "|r", function()
			RequestDeleteAll()
		end)
	end)
end

local function UpdateTabs()
	if not mainFrame or not mainFrame.Tabs then
		return
	end
	local L = ns.L
	mainFrame.Tab1:SetText(string.format("%s (%d)", L.UI_TAB_MAIL, ns.Store:GetMailCount()))
	mainFrame.Tab2:SetText(string.format("%s (%d)", L.UI_TAB_TRADE, ns.Store:GetTradeCount()))

	if type(PanelTemplates_TabResize) == "function" then
		PanelTemplates_TabResize(mainFrame.Tab1, 0)
		PanelTemplates_TabResize(mainFrame.Tab2, 0)
	end
	if type(PanelTemplates_SetTab) == "function" then
		PanelTemplates_SetTab(mainFrame, currentTab == "mail" and 1 or 2)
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
	currentTab = tab
	selectedId = nil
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
		selectedId = nil
		ns.DetailPopout:Hide()
		self:Refresh()
		return
	end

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
	mainFrame.FilterDropdown:ValidateResetState()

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
		local hasActiveSearchOrFilters = (tabSearch[currentTab] ~= "") or not IsDefaultFilters(currentTab)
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

	if type(f.SetPortraitToAsset) == "function" then
		f:SetPortraitToAsset("Interface\\Icons\\INV_Misc_Coin_02")
	elseif f.PortraitContainer and f.PortraitContainer.portrait then
		f.PortraitContainer.portrait:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
	end

	f:SetMovable(true)
	f:SetResizable(true)
	f:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
	f:EnableMouse(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self)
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

	-- Settings gear button in top-right header next to CloseButton
	local settingsBtn = CreateFrame("Button", nil, f)
	settingsBtn:SetSize(20, 20)
	settingsBtn:SetPoint("RIGHT", f.CloseButton, "LEFT", -2, 0)
	settingsBtn:SetNormalAtlas("GM-icon-settings")
	settingsBtn:SetHighlightAtlas("GM-icon-settings")
	settingsBtn:GetHighlightTexture():SetAlpha(0.4)
	settingsBtn:SetScript("OnClick", function()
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
	searchBox.Instructions:SetText(L.UI_SEARCH_MAIL_PLACEHOLDER)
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

	local filterDropdown = CreateFrame("DropdownButton", nil, toolbar, "WowStyle1FilterDropdownTemplate")
	filterDropdown:SetPoint("LEFT", searchBox, "RIGHT", 10, 0)
	SetupFilterDropdown(filterDropdown)
	f.FilterDropdown = filterDropdown

	local actionsDropdown = CreateFrame("DropdownButton", nil, toolbar, "WowStyle1DropdownTemplate")
	actionsDropdown:SetWidth(104)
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
	headerBar:SetHeight(24)
	headerBar:SetPoint("TOPLEFT", inset, "TOPLEFT", 4, -4)
	headerBar:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -22, -4)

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
		hBtn:SetHeight(24)
		hBtn:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

		local text = hBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		text:SetPoint("LEFT", hBtn, "LEFT", 6, 0)
		text:SetPoint("RIGHT", hBtn, "RIGHT", -6, 0)
		text:SetWordWrap(false)
		hBtn.Text = text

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
	scrollBox:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -22, 4)

	local scrollBar = CreateFrame("EventFrame", nil, inset, "MinimalScrollBar")
	scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 4, 0)
	scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 4, 0)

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
		LogWindow:SwitchTab("mail")
	end)

	local tab2 = CreateFrame("Button", "BoostingToolsMainFrameTab2", f, "PanelTabButtonTemplate")
	tab2:SetID(2)
	tab2:SetPoint("LEFT", tab1, "RIGHT", 4, 0)
	tab2:SetScript("OnClick", function()
		LogWindow:SwitchTab("trade")
	end)

	f.Tab1 = tab1
	f.Tab2 = tab2
	f.Tabs = { tab1, tab2 }
	if type(PanelTemplates_SetNumTabs) == "function" then
		PanelTemplates_SetNumTabs(f, 2)
		PanelTemplates_SetTab(f, 1)
	end

	-- Resize Grip + Live Size HUD
	local resizeHud = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	resizeHud:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -28, 34)
	resizeHud:SetTextColor(1, 0.82, 0)
	resizeHud:Hide()
	f.ResizeHud = resizeHud

	local resizeBtn = CreateFrame("Button", nil, f, "PanelResizeButtonTemplate")
	resizeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
	resizeBtn:Init(f, MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
	resizeBtn:SetScript("OnDoubleClick", function()
		ResetWindowGeometry()
	end)
	resizeBtn:HookScript("OnMouseDown", function()
		resizeHud:SetText(string.format("%d x %d", math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5)))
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
			resizeHud:SetText(string.format("%d x %d", math.floor(w + 0.5), math.floor(h + 0.5)))
		end
		LogWindow:RelayoutTable()
		ns.DetailPopout:UpdateDockMode()
	end)

	-- Undo Toast Banner
	local toast = CreateFrame("Frame", nil, f, "BackdropTemplate")
	toast:SetHeight(30)
	toast:SetPoint("BOTTOM", f, "BOTTOM", 0, 36)
	toast:SetFrameLevel(f:GetFrameLevel() + 20)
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

	-- Out-of-combat keyboard navigation (Up/Down rows, Esc closes popout before window)
	f:EnableKeyboard(true)
	f:SetPropagateKeyboardInput(true)
	f:SetScript("OnKeyDown", function(self, key)
		if Secrets.IsInCombatLockdown() then
			return
		end
		if searchBox:HasFocus() then
			self:SetPropagateKeyboardInput(true)
			return
		end
		if key == "UP" or key == "DOWN" or (key == "ESCAPE" and ns.DetailPopout:IsShown()) then
			self:SetPropagateKeyboardInput(false)
			if key == "UP" then
				LogWindow:StepSelection(-1)
			elseif key == "DOWN" then
				LogWindow:StepSelection(1)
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

	f:SetScript("OnShow", function()
		LogWindow:RelayoutTable()
		LogWindow:Refresh()
	end)
	f:SetScript("OnHide", function()
		selectedId = nil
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
end

function LogWindow:Show(tab)
	local f = CreateMainWindow()
	if tab == "mail" or tab == "trade" then
		currentTab = tab
	end
	f:Show()
	f:Raise()
	self:RelayoutTable()
	self:Refresh()
end

function LogWindow:Toggle()
	if mainFrame and mainFrame:IsShown() then
		mainFrame:Hide()
	else
		self:Show()
	end
end
