local _, ns = ...

local DB = {
	CURRENT_SCHEMA = 2,
}
ns.DB = DB

local function EnsureTable(parent, key)
	if type(parent[key]) ~= "table" then
		parent[key] = {}
	end
	return parent[key]
end

local function ComputeNextId(list, currentNext)
	local maxId = 0
	if type(list) == "table" then
		for i = 1, #list do
			local entry = list[i]
			if type(entry) == "table" and type(entry.id) == "number" and entry.id > maxId then
				maxId = entry.id
			end
		end
	end

	local candidate = type(currentNext) == "number" and currentNext or 1
	if candidate <= maxId then
		return maxId + 1
	end
	return candidate
end

function DB:Initialize()
	if type(BoostingToolsDB) ~= "table" then
		BoostingToolsDB = {}
	end

	local db = BoostingToolsDB
	local version = type(db.schemaVersion) == "number" and db.schemaVersion or 0

	-- Handle upgrade from initial starter scaffold (schemaVersion == 1 with top-level `enabled`)
	local legacyStarterEnabled = nil
	if version == 1 and type(db.enabled) == "boolean" then
		legacyStarterEnabled = db.enabled
		db.enabled = nil
	end

	local meta = EnsureTable(db, "meta")
	local migrations = EnsureTable(db, "migrations")
	local settings = EnsureTable(db, "settings")
	local tradeSettings = EnsureTable(settings, "trade")
	local mailSettings = EnsureTable(settings, "mail")
	local uiSettings = EnsureTable(settings, "ui")
	local trades = EnsureTable(db, "trades")
	local mails = EnsureTable(db, "mails")

	if type(uiSettings.footerGoldMode) ~= "string" then
		uiSettings.footerGoldMode = "net"
	end

	if type(tradeSettings.enabled) ~= "boolean" then
		tradeSettings.enabled = legacyStarterEnabled ~= nil and legacyStarterEnabled or true
	end

	if type(mailSettings.enabled) ~= "boolean" then
		mailSettings.enabled = legacyStarterEnabled ~= nil and legacyStarterEnabled or true
	end
	if type(mailSettings.logSent) ~= "boolean" then
		mailSettings.logSent = true
	end
	if type(mailSettings.logReceived) ~= "boolean" then
		mailSettings.logReceived = true
	end

	if type(migrations.v1Completed) ~= "boolean" then
		migrations.v1Completed = false
	end
	if type(migrations.v1TradesImported) ~= "number" then
		migrations.v1TradesImported = 0
	end
	if type(migrations.v1MailsImported) ~= "number" then
		migrations.v1MailsImported = 0
	end
	if type(migrations.v1Skipped) ~= "number" then
		migrations.v1Skipped = 0
	end

	meta.nextTradeId = ComputeNextId(trades, meta.nextTradeId)
	meta.nextMailId = ComputeNextId(mails, meta.nextMailId)

	db.schemaVersion = self.CURRENT_SCHEMA
	self.root = db
	return db
end

function DB:GetRoot()
	if not self.root then
		return self:Initialize()
	end
	return self.root
end

function DB:GetTradeSettings()
	return self:GetRoot().settings.trade
end

function DB:GetMailSettings()
	return self:GetRoot().settings.mail
end

function DB:GetUISettings()
	return self:GetRoot().settings.ui
end

function DB:GetTradesTable()
	return self:GetRoot().trades
end

function DB:GetMailsTable()
	return self:GetRoot().mails
end

function DB:GetMigrationState()
	return self:GetRoot().migrations
end

function DB:AllocateTradeId()
	local meta = self:GetRoot().meta
	local id = meta.nextTradeId
	meta.nextTradeId = id + 1
	return id
end

function DB:AllocateMailId()
	local meta = self:GetRoot().meta
	local id = meta.nextMailId
	meta.nextMailId = id + 1
	return id
end
