local _, ns = ...

local Store = {}
ns.Store = Store

local tradeById = nil
local mailById = nil
local tradeSearchIndex = nil
local mailSearchIndex = nil

local function BuildItemSearchText(items)
	if type(items) ~= "table" or #items == 0 then
		return ""
	end
	local parts = {}
	for i = 1, #items do
		local item = items[i]
		if type(item) == "table" then
			if item.name and item.name ~= "" then
				parts[#parts + 1] = item.name
			end
			if item.id then
				parts[#parts + 1] = tostring(item.id)
			end
			if item.enchant and item.enchant ~= "" then
				parts[#parts + 1] = item.enchant
			end
		end
	end
	return table.concat(parts, " ")
end

local MONTH_ABBR_LOWER = {
	"jan", "feb", "mar", "apr", "may", "jun",
	"jul", "aug", "sep", "oct", "nov", "dec",
}

local function BuildSearchDateText(timestamp)
	if type(timestamp) ~= "number" or timestamp <= 0 then
		return ""
	end
	local t = date("*t", timestamp)
	local month = MONTH_ABBR_LOWER[t.month] or ""
	return string.format(
		"%04d/%02d/%02d %02d %s '%02d %02d:%02d:%02d",
		t.year, t.month, t.day, t.day, month, t.year % 100, t.hour, t.min, t.sec
	)
end

local function BuildTradeSearchText(entry)
	local dateStr = BuildSearchDateText(entry.timestamp)
	local statusAlias = entry.status == "completed" and "done" or "void"
	return table.concat({
		dateStr,
		entry.zone or "",
		entry.player or "",
		entry.target or "",
		entry.status or "",
		statusAlias,
		entry.reason or "",
		tostring(entry.playerMoney or 0),
		tostring(entry.targetMoney or 0),
		BuildItemSearchText(entry.playerItems),
		BuildItemSearchText(entry.targetItems),
	}, " "):lower()
end

local function BuildMailSearchText(entry)
	local dateStr = BuildSearchDateText(entry.timestamp)
	local dirAlias = entry.direction == "received" and "recv" or ""
	return table.concat({
		dateStr,
		entry.direction or "",
		dirAlias,
		entry.sender or "",
		entry.receiver or "",
		entry.subject or "",
		entry.body or "",
		tostring(entry.money or 0),
		tostring(entry.codAmount or 0),
		BuildItemSearchText(entry.items),
	}, " "):lower()
end

local function EnsureTradeIdMap()
	if tradeById then
		return tradeById
	end
	tradeById = {}
	local trades = ns.DB:GetTradesTable()
	for i = 1, #trades do
		local entry = trades[i]
		if type(entry) == "table" and entry.id then
			tradeById[entry.id] = entry
		end
	end
	return tradeById
end

local function EnsureMailIdMap()
	if mailById then
		return mailById
	end
	mailById = {}
	local mails = ns.DB:GetMailsTable()
	for i = 1, #mails do
		local entry = mails[i]
		if type(entry) == "table" and entry.id then
			mailById[entry.id] = entry
		end
	end
	return mailById
end

local function EnsureTradeSearchIndex()
	if tradeSearchIndex then
		return tradeSearchIndex
	end
	tradeSearchIndex = {}
	local trades = ns.DB:GetTradesTable()
	for i = 1, #trades do
		local entry = trades[i]
		if type(entry) == "table" and entry.id then
			tradeSearchIndex[entry.id] = BuildTradeSearchText(entry)
		end
	end
	return tradeSearchIndex
end

local function EnsureMailSearchIndex()
	if mailSearchIndex then
		return mailSearchIndex
	end
	mailSearchIndex = {}
	local mails = ns.DB:GetMailsTable()
	for i = 1, #mails do
		local entry = mails[i]
		if type(entry) == "table" and entry.id then
			mailSearchIndex[entry.id] = BuildMailSearchText(entry)
		end
	end
	return mailSearchIndex
end

local function TokenizeQuery(query)
	if type(query) ~= "string" then
		return nil
	end
	local trimmed = query:match("^%s*(.-)%s*$")
	if trimmed == "" then
		return nil
	end
	local tokens = {}
	for token in trimmed:lower():gmatch("%S+") do
		tokens[#tokens + 1] = token
	end
	return #tokens > 0 and tokens or nil
end

local function MatchesTokens(haystack, tokens)
	for i = 1, #tokens do
		if not haystack:find(tokens[i], 1, true) then
			return false
		end
	end
	return true
end

function Store:Initialize()
	tradeById = nil
	mailById = nil
	tradeSearchIndex = nil
	mailSearchIndex = nil
end

function Store:GetTrades()
	return ns.DB:GetTradesTable()
end

function Store:GetMails()
	return ns.DB:GetMailsTable()
end

function Store:GetTradeCount()
	return #ns.DB:GetTradesTable()
end

function Store:GetMailCount()
	return #ns.DB:GetMailsTable()
end

function Store:GetTradeById(id)
	return EnsureTradeIdMap()[id]
end

function Store:GetMailById(id)
	return EnsureMailIdMap()[id]
end

function Store:AddTrade(entry)
	if type(entry) ~= "table" then
		return nil
	end

	if type(entry.id) ~= "number" then
		entry.id = ns.DB:AllocateTradeId()
	end

	local trades = ns.DB:GetTradesTable()
	trades[#trades + 1] = entry

	if tradeById then
		tradeById[entry.id] = entry
	end
	if tradeSearchIndex then
		tradeSearchIndex[entry.id] = BuildTradeSearchText(entry)
	end

	ns.Events:Trigger("TRADE_LOGGED", entry)
	ns.Events:Trigger("LOGS_CHANGED", "trade")
	return entry
end

function Store:AddMail(entry)
	if type(entry) ~= "table" then
		return nil
	end

	if type(entry.id) ~= "number" then
		entry.id = ns.DB:AllocateMailId()
	end

	local mails = ns.DB:GetMailsTable()
	mails[#mails + 1] = entry

	if mailById then
		mailById[entry.id] = entry
	end
	if mailSearchIndex then
		mailSearchIndex[entry.id] = BuildMailSearchText(entry)
	end

	ns.Events:Trigger("MAIL_LOGGED", entry)
	ns.Events:Trigger("LOGS_CHANGED", "mail")
	return entry
end

function Store:DeleteTrade(id)
	local trades = ns.DB:GetTradesTable()
	for i = #trades, 1, -1 do
		if trades[i].id == id then
			local removed = table.remove(trades, i)
			if tradeById then
				tradeById[id] = nil
			end
			if tradeSearchIndex then
				tradeSearchIndex[id] = nil
			end
			ns.Events:Trigger("TRADE_DELETED", id)
			ns.Events:Trigger("LOGS_CHANGED", "trade")
			return removed, i
		end
	end
	return nil, nil
end

function Store:InsertTradeAt(entry, index)
	if type(entry) ~= "table" then
		return nil
	end
	local trades = ns.DB:GetTradesTable()
	local pos = math.max(1, math.min(index or (#trades + 1), #trades + 1))
	table.insert(trades, pos, entry)
	if tradeById and entry.id then
		tradeById[entry.id] = entry
	end
	if tradeSearchIndex and entry.id then
		tradeSearchIndex[entry.id] = BuildTradeSearchText(entry)
	end
	ns.Events:Trigger("TRADE_LOGGED", entry)
	ns.Events:Trigger("LOGS_CHANGED", "trade")
	return entry
end

function Store:DeleteMail(id)
	local mails = ns.DB:GetMailsTable()
	for i = #mails, 1, -1 do
		if mails[i].id == id then
			local removed = table.remove(mails, i)
			if mailById then
				mailById[id] = nil
			end
			if mailSearchIndex then
				mailSearchIndex[id] = nil
			end
			ns.Events:Trigger("MAIL_DELETED", id)
			ns.Events:Trigger("LOGS_CHANGED", "mail")
			return removed, i
		end
	end
	return nil, nil
end

function Store:InsertMailAt(entry, index)
	if type(entry) ~= "table" then
		return nil
	end
	local mails = ns.DB:GetMailsTable()
	local pos = math.max(1, math.min(index or (#mails + 1), #mails + 1))
	table.insert(mails, pos, entry)
	if mailById and entry.id then
		mailById[entry.id] = entry
	end
	if mailSearchIndex and entry.id then
		mailSearchIndex[entry.id] = BuildMailSearchText(entry)
	end
	ns.Events:Trigger("MAIL_LOGGED", entry)
	ns.Events:Trigger("LOGS_CHANGED", "mail")
	return entry
end

function Store.IsSystemMail(entry)
	if type(entry) ~= "table" then
		return false
	end
	if entry.isSystem ~= nil then
		return entry.isSystem == true
	end
	if entry.isAH == true then
		return true
	end
	if entry.direction == "received" then
		local sender = entry.sender
		if type(sender) == "string" and sender ~= "" and (not sender:find("-", 1, true) or sender:find(" ", 1, true)) then
			return true
		end
	end
	return false
end

function Store.CountTradeItemsForDisplay(entry, side)
	local source = side == "give" and entry.playerItems or entry.targetItems
	if type(source) ~= "table" then
		return 0
	end
	local count = 0
	for i = 1, #source do
		local item = source[i]
		if type(item) == "table" and not item.isEnchantSlot and (item.slot or i) <= 6 then
			count = count + 1
		end
	end
	return count
end

function Store.GetTradeItemsForDisplay(entry, side)
	local source = side == "give" and entry.playerItems or entry.targetItems
	local items = {}
	if type(source) ~= "table" then
		return items
	end
	for i = 1, #source do
		local item = source[i]
		if type(item) == "table" and not item.isEnchantSlot and (item.slot or i) <= 6 then
			items[#items + 1] = item
		end
	end
	return items
end

function Store:GetKnownCharacters()
	local seen = {}
	local list = {}

	local function AddChar(name)
		if type(name) == "string" and name ~= "" and name:find("-", 1, true) and not seen[name] then
			seen[name] = true
			list[#list + 1] = name
		end
	end

	local current = ns.Compat and ns.Compat:GetPlayerFullName() or ""
	AddChar(current)

	local trades = ns.DB:GetTradesTable()
	for i = 1, #trades do
		AddChar(trades[i].player)
	end

	local mails = ns.DB:GetMailsTable()
	for i = 1, #mails do
		local m = mails[i]
		if m.direction == "sent" then
			AddChar(m.sender)
		elseif m.direction == "received" then
			AddChar(m.receiver)
		end
	end

	return list
end

function Store:ClearTrades()
	local trades = ns.DB:GetTradesTable()
	for i = #trades, 1, -1 do
		trades[i] = nil
	end
	tradeById = nil
	tradeSearchIndex = nil
	ns.Events:Trigger("TRADES_CLEARED")
	ns.Events:Trigger("LOGS_CHANGED", "trade")
end

function Store:ClearMails()
	local mails = ns.DB:GetMailsTable()
	for i = #mails, 1, -1 do
		mails[i] = nil
	end
	mailById = nil
	mailSearchIndex = nil
	ns.Events:Trigger("MAILS_CLEARED")
	ns.Events:Trigger("LOGS_CHANGED", "mail")
end

--- Queries trades with optional filter criteria (UI-ready):
---   filter = { query, sinceTimestamp, character, partner, status, goldOnly, newestFirst }
function Store:QueryTrades(filter)
	filter = filter or {}
	local trades = ns.DB:GetTradesTable()
	local tokens = TokenizeQuery(filter.query)
	local index = tokens and EnsureTradeSearchIndex() or nil
	local results = {}

	local startIdx = filter.newestFirst and #trades or 1
	local endIdx = filter.newestFirst and 1 or #trades
	local step = filter.newestFirst and -1 or 1

	for i = startIdx, endIdx, step do
		local entry = trades[i]
		local match = true

		if filter.sinceTimestamp and (entry.timestamp or 0) < filter.sinceTimestamp then
			match = false
		elseif filter.status == "void" and entry.status == "completed" then
			match = false
		elseif filter.status and filter.status ~= "void" and entry.status ~= filter.status then
			match = false
		elseif filter.goldOnly and (entry.playerMoney or 0) <= 0 and (entry.targetMoney or 0) <= 0 then
			match = false
		elseif filter.character and entry.player ~= filter.character then
			match = false
		elseif filter.partner and entry.target ~= filter.partner then
			match = false
		elseif tokens then
			local haystack = index[entry.id] or BuildTradeSearchText(entry)
			if not MatchesTokens(haystack, tokens) then
				match = false
			end
		end

		if match then
			results[#results + 1] = entry
		end
	end

	return results
end

--- Queries mails with optional filter criteria (UI-ready):
---   filter = { query, sinceTimestamp, character, direction, codOnly, goldOnly, playersOnly, newestFirst }
function Store:QueryMails(filter)
	filter = filter or {}
	local mails = ns.DB:GetMailsTable()
	local tokens = TokenizeQuery(filter.query)
	local index = tokens and EnsureMailSearchIndex() or nil
	local results = {}

	local startIdx = filter.newestFirst and #mails or 1
	local endIdx = filter.newestFirst and 1 or #mails
	local step = filter.newestFirst and -1 or 1

	for i = startIdx, endIdx, step do
		local entry = mails[i]
		local match = true

		if filter.sinceTimestamp and (entry.timestamp or 0) < filter.sinceTimestamp then
			match = false
		elseif filter.direction and entry.direction ~= filter.direction then
			match = false
		elseif filter.codOnly and (entry.codAmount or 0) <= 0 then
			match = false
		elseif filter.goldOnly and (entry.money or 0) <= 0 and (entry.codAmount or 0) <= 0 then
			match = false
		elseif filter.playersOnly and Store.IsSystemMail(entry) then
			match = false
		elseif filter.character and entry.sender ~= filter.character and entry.receiver ~= filter.character then
			match = false
		elseif tokens then
			local haystack = index[entry.id] or BuildMailSearchText(entry)
			if not MatchesTokens(haystack, tokens) then
				match = false
			end
		end

		if match then
			results[#results + 1] = entry
		end
	end

	return results
end
