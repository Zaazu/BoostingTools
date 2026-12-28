local _, ns = ...

local Export = {}
ns.Export = Export

local function EscapeCSVField(value)
	local str = value ~= nil and tostring(value) or ""
	if str:find('[,"\r\n]') then
		return '"' .. str:gsub('"', '""') .. '"'
	end
	return str
end

function Export.EncodeCSV(headers, rows)
	local lines = {}

	local headerCells = {}
	for i = 1, #headers do
		headerCells[i] = EscapeCSVField(headers[i])
	end
	lines[1] = table.concat(headerCells, ",")

	for r = 1, #rows do
		local row = rows[r]
		local cells = {}
		for c = 1, #headers do
			cells[c] = EscapeCSVField(row[c])
		end
		lines[r + 1] = table.concat(cells, ",")
	end

	return table.concat(lines, "\n")
end

local function FormatItemList(items)
	if type(items) ~= "table" or #items == 0 then
		return ""
	end
	local formatted = {}
	for i = 1, #items do
		local item = items[i]
		local name = item.name or ""
		local idPart = item.id and ("(" .. tostring(item.id) .. ")") or ""
		local count = item.count or 1
		formatted[i] = string.format("[%s%s]x%d", name, idPart, count)
	end
	return table.concat(formatted, "; ")
end

local function FormatTimestamp(timestamp)
	if type(timestamp) ~= "number" or timestamp <= 0 then
		return ""
	end
	return date("%Y-%m-%d %H:%M:%S", timestamp)
end

function Export:TradesToCSV(entries)
	local list = entries or ns.Store:GetTrades()
	local headers = {
		"ID",
		"Timestamp",
		"Zone",
		"Player",
		"Target",
		"PlayerCopper",
		"PlayerItemCount",
		"PlayerItems",
		"TargetCopper",
		"TargetItemCount",
		"TargetItems",
		"Status",
		"Reason",
	}

	local rows = {}
	for i = 1, #list do
		local entry = list[i]
		local pItems = ns.Store.GetTradeItemsForDisplay(entry, "give")
		local tItems = ns.Store.GetTradeItemsForDisplay(entry, "recv")
		rows[i] = {
			entry.id or "",
			FormatTimestamp(entry.timestamp),
			entry.zone or "",
			entry.player or "",
			entry.targetRestricted and "Restricted" or (entry.target or ""),
			entry.playerMoney or 0,
			#pItems,
			FormatItemList(pItems),
			entry.targetMoney or 0,
			#tItems,
			FormatItemList(tItems),
			entry.status or "",
			entry.reason or "",
		}
	end

	return self.EncodeCSV(headers, rows)
end

function Export:MailsToCSV(entries)
	local list = entries or ns.Store:GetMails()
	local headers = {
		"ID",
		"Timestamp",
		"Direction",
		"Sender",
		"Receiver",
		"Subject",
		"Body",
		"MoneyCopper",
		"CODCopper",
		"IsAH",
		"ItemCount",
		"Items",
	}

	local rows = {}
	for i = 1, #list do
		local entry = list[i]
		local items = entry.items or {}
		rows[i] = {
			entry.id or "",
			FormatTimestamp(entry.timestamp),
			entry.direction or "",
			entry.sender or "",
			entry.receiver or "",
			entry.subject or "",
			entry.body or "",
			entry.money or 0,
			entry.codAmount or 0,
			entry.isAH and "true" or "false",
			#items,
			FormatItemList(items),
		}
	end

	return self.EncodeCSV(headers, rows)
end

function Export:TradesToJSON(entries)
	local list = entries or ns.Store:GetTrades()
	return ns.Compat.SerializeJSON(list)
end

function Export:MailsToJSON(entries)
	local list = entries or ns.Store:GetMails()
	return ns.Compat.SerializeJSON(list)
end
