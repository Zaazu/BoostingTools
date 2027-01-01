local _, ns = ...

local TradeAnnouncer = {}
ns.TradeAnnouncer = TradeAnnouncer

local Compat = ns.Compat
local MAX_CHAT_BYTES = 255

local function FormatGoldCount(gold)
	if type(BreakUpLargeNumbers) == "function" then
		local formatted = BreakUpLargeNumbers(gold)
		if type(formatted) == "string" and formatted ~= "" then
			return formatted
		end
	end
	local s = tostring(math.floor(gold))
	while true do
		local nextStr, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
		s = nextStr
		if k == 0 then
			break
		end
	end
	return s
end

local function FormatMoneyWords(copper)
	local amount = type(copper) == "number" and math.floor(copper) or 0
	if amount <= 0 then
		return nil
	end

	local L = ns.L
	local g = math.floor(amount / 10000)
	local s = math.floor((amount % 10000) / 100)
	local c = amount % 100

	local parts = {}
	if g > 0 then
		parts[#parts + 1] = FormatGoldCount(g) .. " " .. L.ANNOUNCE_GOLD
	end
	if s > 0 then
		parts[#parts + 1] = tostring(s) .. " " .. L.ANNOUNCE_SILVER
	end
	if c > 0 then
		parts[#parts + 1] = tostring(c) .. " " .. L.ANNOUNCE_COPPER
	end

	if #parts == 0 then
		return nil
	end
	return table.concat(parts, " ")
end

local function FormatItemToken(item, plainOnly)
	if type(item) ~= "table" then
		return nil
	end
	local L = ns.L
	local label
	if not plainOnly and type(item.link) == "string" and item.link ~= "" then
		label = item.link
	else
		label = "[" .. (item.name or L.UI_UNKNOWN_ITEM) .. "]"
	end

	local count = type(item.count) == "number" and math.floor(item.count) or 1
	if count > 1 then
		return label .. "x" .. tostring(count)
	end
	return label
end

local function BuildItemTokens(items, plainOnly)
	local tokens = {}
	if type(items) ~= "table" then
		return tokens
	end
	for i = 1, #items do
		local tok = FormatItemToken(items[i], plainOnly)
		if tok then
			tokens[#tokens + 1] = tok
		end
	end
	return tokens
end

local function BuildOfferClause(moneyText, itemTokens)
	local L = ns.L
	local hasMoney = type(moneyText) == "string" and moneyText ~= ""
	local hasItems = type(itemTokens) == "table" and #itemTokens > 0

	if hasMoney and hasItems then
		return moneyText .. " " .. L.ANNOUNCE_AND .. " " .. table.concat(itemTokens, ", ")
	elseif hasMoney then
		return moneyText
	elseif hasItems then
		return table.concat(itemTokens, ", ")
	end
	return nil
end

-- Splits a single offer ("I gave ..." / "I received ...") across <= 255-byte lines
-- at item boundaries so WoW item links are never truncated mid-hyperlink.
local function BuildOfferLines(prefixTemplate, contPrefix, moneyText, items)
	local tokens = BuildItemTokens(items, false)
	local clause = BuildOfferClause(moneyText, tokens)
	if not clause then
		return {}
	end

	local fullSentence = string.format(prefixTemplate, clause)
	if #fullSentence <= MAX_CHAT_BYTES then
		return { fullSentence }
	end

	local L = ns.L
	local lines = {}
	local current = nil
	local hasMoney = type(moneyText) == "string" and moneyText ~= ""

	if hasMoney then
		current = string.format(prefixTemplate, moneyText)
	end

	for i = 1, #items do
		local tok = FormatItemToken(items[i], false)
		if tok then
			local candidate
			if not current then
				candidate = string.format(prefixTemplate, tok)
			elseif #lines == 0 and hasMoney and i == 1 then
				-- Strip trailing period from money sentence before joining "and [Item]"
				local base = current:gsub("%.$", "")
				candidate = base .. " " .. L.ANNOUNCE_AND .. " " .. tok .. "."
			else
				local base = current:gsub("%.$", "")
				candidate = base .. ", " .. tok .. "."
			end

			if #candidate <= MAX_CHAT_BYTES then
				current = candidate
			else
				if current then
					lines[#lines + 1] = current
				end
				local nextLine = contPrefix .. " " .. tok .. "."
				if #nextLine > MAX_CHAT_BYTES then
					local plainTok = FormatItemToken(items[i], true) or ""
					nextLine = contPrefix .. " " .. plainTok .. "."
				end
				current = nextLine
			end
		end
	end

	if current then
		lines[#lines + 1] = current
	end
	return lines
end

--- Builds one or more <= 255-byte chat announcement lines for a committed trade entry.
function TradeAnnouncer:BuildMessages(entry)
	if type(entry) ~= "table" then
		return {}
	end

	local L = ns.L
	local targetName = (not entry.targetRestricted and type(entry.target) == "string" and entry.target ~= "")
		and entry.target
		or L.UI_RESTRICTED_TARGET

	if entry.status ~= "completed" then
		return { string.format(L.ANNOUNCE_TRADE_CANCELLED, targetName) }
	end

	local header = string.format(L.ANNOUNCE_TRADE_COMPLETED, targetName)
	local giveItems = ns.Store and ns.Store.GetTradeItemsForDisplay(entry, "give") or (entry.playerItems or {})
	local recvItems = ns.Store and ns.Store.GetTradeItemsForDisplay(entry, "recv") or (entry.targetItems or {})

	local gaveMoney = FormatMoneyWords(entry.playerMoney)
	local recvMoney = FormatMoneyWords(entry.targetMoney)

	local gaveLines = BuildOfferLines(L.ANNOUNCE_TRADE_GAVE, L.ANNOUNCE_TRADE_GAVE_CONT, gaveMoney, giveItems)
	local recvLines = BuildOfferLines(L.ANNOUNCE_TRADE_RECEIVED, L.ANNOUNCE_TRADE_RECEIVED_CONT, recvMoney, recvItems)

	local messages = {}
	local current = header

	local function AppendLines(lineList)
		for i = 1, #lineList do
			local seg = lineList[i]
			if #current + 1 + #seg <= MAX_CHAT_BYTES then
				current = current .. " " .. seg
			else
				messages[#messages + 1] = current
				current = seg
			end
		end
	end

	AppendLines(gaveLines)
	AppendLines(recvLines)
	messages[#messages + 1] = current

	return messages
end

--- Announces a committed trade according to the user's Trade Announce settings.
function TradeAnnouncer:Announce(entry)
	if type(entry) ~= "table" then
		return false
	end

	local ts = ns.DB and ns.DB:GetTradeSettings()
	if not ts or not ts.enabled or not ts.announceEnabled then
		return false
	end

	local chatType = nil
	local whisperTarget = nil
	if ts.announceChannel == "whisper" then
		if entry.targetRestricted or type(entry.target) ~= "string" or entry.target == "" then
			return false
		end
		chatType = "WHISPER"
		whisperTarget = entry.target
	else
		chatType = Compat.GetActiveGroupChatType()
		if not chatType then
			return false
		end
	end

	local messages = self:BuildMessages(entry)
	if #messages == 0 then
		return false
	end

	local sentAny = false
	for i = 1, #messages do
		if Compat.SendChatMessage(messages[i], chatType, whisperTarget) then
			sentAny = true
		end
	end
	return sentAny
end
