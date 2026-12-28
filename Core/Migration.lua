local _, ns = ...

local Migration = {}
ns.Migration = Migration

local function SafeNumber(value, fallback)
	if type(value) == "number" then
		return value
	end
	if type(value) == "string" then
		local parsed = tonumber(value)
		if parsed then
			return parsed
		end
	end
	return fallback
end

local function SafeString(value, fallback)
	if type(value) == "string" then
		return value
	end
	return fallback
end

local function CollectOrderedEntries(sourceTable)
	local collected = {}
	if type(sourceTable) ~= "table" then
		return collected
	end

	for key, entry in pairs(sourceTable) do
		if type(entry) == "table" then
			collected[#collected + 1] = {
				sortTime = SafeNumber(entry.serverTime, 0),
				sortId = SafeNumber(entry.id, SafeNumber(key, 0)),
				entry = entry,
			}
		end
	end

	table.sort(collected, function(a, b)
		if a.sortTime ~= b.sortTime then
			return a.sortTime < b.sortTime
		end
		return a.sortId < b.sortId
	end)

	return collected
end

local function NormalizeLegacyItems(rawItems, isTrade)
	local result = {}
	if type(rawItems) ~= "table" then
		return result
	end

	local slots = {}
	for slotKey, item in pairs(rawItems) do
		if type(item) == "table" then
			local slot = SafeNumber(slotKey, 0)
			slots[#slots + 1] = { slot = slot, item = item }
		end
	end

	table.sort(slots, function(a, b)
		return a.slot < b.slot
	end)

	for i = 1, #slots do
		local slot = slots[i].slot
		local item = slots[i].item
		local link = SafeString(item.itemLink, nil)
		local itemID = SafeNumber(item.id, nil)
		if (not itemID or itemID <= 0) and link and ns.Compat then
			itemID = ns.Compat.ExtractItemID(link)
		end

		local normalized = {
			slot = slot > 0 and slot or i,
			id = itemID,
			name = SafeString(item.name, ""),
			count = SafeNumber(item.numItems, 1),
			quality = SafeNumber(item.quality, nil),
			icon = item.texture,
			link = link,
		}

		if isTrade then
			local enchant = SafeString(item.enchantment, nil)
			if enchant and enchant ~= "" then
				normalized.enchant = enchant
			end
			if normalized.slot == (ns.Compat and ns.Compat.TRADE_ENCHANT_SLOT or 7) then
				normalized.isEnchantSlot = true
			end
		else
			normalized.isCurrency = false
		end

		result[#result + 1] = normalized
	end

	return result
end

local function NormalizeTradeStatus(rawResult)
	if type(rawResult) ~= "string" then
		return "unknown"
	end
	local lowered = rawResult:lower()
	if lowered == "completed" then
		return "completed"
	elseif lowered == "cancelled" or lowered == "canceled" then
		return "cancelled"
	elseif lowered == "failed" then
		return "failed"
	end
	return "unknown"
end

local function NormalizeMailDirection(rawType)
	if type(rawType) ~= "string" then
		return "unknown"
	end
	local lowered = rawType:lower()
	if lowered == "sent" then
		return "sent"
	elseif lowered == "received" then
		return "received"
	end
	return "unknown"
end

function Migration:HasLegacyBackup()
	return type(_G.BToolsDB) == "table" and next(_G.BToolsDB) ~= nil
end

function Migration:GetLegacyBackupSummary()
	local summary = {
		exists = false,
		tradeCount = 0,
		mailCount = 0,
	}

	if not self:HasLegacyBackup() then
		return summary
	end

	summary.exists = true
	local global = _G.BToolsDB.global
	if type(global) == "table" then
		if type(global.tradeLog) == "table" then
			for _, v in pairs(global.tradeLog) do
				if type(v) == "table" then
					summary.tradeCount = summary.tradeCount + 1
				end
			end
		end
		if type(global.mailLog) == "table" then
			for _, v in pairs(global.mailLog) do
				if type(v) == "table" then
					summary.mailCount = summary.mailCount + 1
				end
			end
		end
	end

	return summary
end

function Migration:RunIfNeeded()
	local db = ns.DB
	local state = db:GetMigrationState()
	if state.v1Completed then
		return false
	end

	local legacy = _G.BToolsDB
	if type(legacy) ~= "table" or type(legacy.global) ~= "table" then
		return false
	end

	local global = legacy.global
	local trades = db:GetTradesTable()
	local mails = db:GetMailsTable()
	local tradesImported = 0
	local mailsImported = 0
	local skipped = 0

	-- Migrate trade log entries (non-destructive read from BToolsDB.global.tradeLog)
	if type(global.tradeLog) == "table" then
		local orderedTrades = CollectOrderedEntries(global.tradeLog)
		for _, rawEntry in pairs(global.tradeLog) do
			if type(rawEntry) ~= "table" then
				skipped = skipped + 1
			end
		end

		for i = 1, #orderedTrades do
			local old = orderedTrades[i].entry
			trades[#trades + 1] = {
				id = db:AllocateTradeId(),
				timestamp = SafeNumber(old.serverTime, 0),
				zone = SafeString(old.location, ""),
				player = SafeString(old.player, ""),
				target = SafeString(old.target, ""),
				playerMoney = SafeNumber(old.playerMoney, 0),
				targetMoney = SafeNumber(old.targetMoney, 0),
				playerItems = NormalizeLegacyItems(old.playerItems, true),
				targetItems = NormalizeLegacyItems(old.targetItems, true),
				status = NormalizeTradeStatus(old.result),
			}
			tradesImported = tradesImported + 1
		end
	end

	-- Migrate mail log entries (non-destructive read from BToolsDB.global.mailLog)
	if type(global.mailLog) == "table" then
		local orderedMails = CollectOrderedEntries(global.mailLog)
		for _, rawEntry in pairs(global.mailLog) do
			if type(rawEntry) ~= "table" then
				skipped = skipped + 1
			end
		end

		for i = 1, #orderedMails do
			local old = orderedMails[i].entry
			local isCOD = old.isCOD == true
			local amount = SafeNumber(old.attachedMoney, 0)

			mails[#mails + 1] = {
				id = db:AllocateMailId(),
				timestamp = SafeNumber(old.serverTime, 0),
				direction = NormalizeMailDirection(old.type),
				sender = SafeString(old.sender, ""),
				receiver = SafeString(old.receiver, ""),
				subject = SafeString(old.subject, ""),
				body = SafeString(old.body, ""),
				money = isCOD and 0 or amount,
				codAmount = isCOD and amount or 0,
				isAH = false,
				items = NormalizeLegacyItems(old.attachedItems, false),
			}
			mailsImported = mailsImported + 1
		end
	end

	-- Migrate compatible Trade, Mail, and Minimap toggles
	if type(global.settings) == "table" then
		if type(global.settings.trade) == "table" and type(global.settings.trade.logTrades) == "boolean" then
			db:GetTradeSettings().enabled = global.settings.trade.logTrades
		end
		if type(global.settings.mail) == "table" and type(global.settings.mail.logMail) == "boolean" then
			local mailSettings = db:GetMailSettings()
			mailSettings.logSent = global.settings.mail.logMail
			mailSettings.logReceived = global.settings.mail.logMail
		end
		if type(global.settings.minimap) == "table" and type(global.settings.minimap.hide) == "boolean" then
			db:GetMinimapSettings().hide = global.settings.minimap.hide
		end
	end

	state.v1Completed = true
	state.v1ImportedAt = ns.Compat and ns.Compat.GetServerTime() or time()
	state.v1TradesImported = tradesImported
	state.v1MailsImported = mailsImported
	state.v1Skipped = skipped

	ns.Events:Trigger("MIGRATION_COMPLETED", state)

	if tradesImported > 0 or mailsImported > 0 then
		local L = ns.L
		ns.Print(string.format(L.MIGRATION_SUMMARY, tradesImported, mailsImported))
	end

	return true
end

function Migration:ClearLegacyBackup()
	if not self:HasLegacyBackup() then
		return false
	end

	_G.BToolsDB = nil
	ns.Events:Trigger("LEGACY_BACKUP_CLEARED")
	return true
end
