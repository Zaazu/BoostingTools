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

	local meta = EnsureTable(db, "meta")
	local migrations = EnsureTable(db, "migrations")
	local settings = EnsureTable(db, "settings")
	local tradeSettings = EnsureTable(settings, "trade")
	local mailSettings = EnsureTable(settings, "mail")
	local charInfoSettings = EnsureTable(settings, "charInfo")
	local tooltipSettings = EnsureTable(settings, "tooltip")
	local uiSettings = EnsureTable(settings, "ui")
	local tradePanelSettings = EnsureTable(uiSettings, "tradePanel")
	local minimapSettings = EnsureTable(settings, "minimap")
	local trades = EnsureTable(db, "trades")
	local mails = EnsureTable(db, "mails")

	if type(uiSettings.footerGoldMode) ~= "string" then
		uiSettings.footerGoldMode = "net"
	end
	if type(tradePanelSettings.collapsed) ~= "boolean" then
		tradePanelSettings.collapsed = false
	end
	if type(tradePanelSettings.thisCharOnly) ~= "boolean" then
		tradePanelSettings.thisCharOnly = false
	end
	if type(tradePanelSettings.completedOnly) ~= "boolean" then
		tradePanelSettings.completedOnly = false
	end
	if type(tradePanelSettings.timeframe) ~= "string" then
		tradePanelSettings.timeframe = "all"
	end
	if type(tradePanelSettings.goldMode) ~= "string" then
		tradePanelSettings.goldMode = "net"
	end
	if type(minimapSettings.hide) ~= "boolean" then
		minimapSettings.hide = false
	end
	if type(tooltipSettings.showRealmLanguage) ~= "boolean" then
		tooltipSettings.showRealmLanguage = true
	end
	if type(tooltipSettings.showFlag) ~= "boolean" then
		tooltipSettings.showFlag = true
	end
	if type(tooltipSettings.showLanguage) ~= "boolean" then
		tooltipSettings.showLanguage = true
	end
	if type(tooltipSettings.showRegionCode) ~= "boolean" then
		tooltipSettings.showRegionCode = true
	end

	if type(tradeSettings.enabled) ~= "boolean" then
		tradeSettings.enabled = true
	end
	if type(tradeSettings.showQuickPanel) ~= "boolean" then
		tradeSettings.showQuickPanel = true
	end
	if type(tradeSettings.announceEnabled) ~= "boolean" then
		tradeSettings.announceEnabled = false
	end
	if type(tradeSettings.announceChannel) ~= "string" then
		tradeSettings.announceChannel = "group"
	end

	mailSettings.enabled = nil
	if type(mailSettings.logSent) ~= "boolean" then
		mailSettings.logSent = true
	end
	if type(mailSettings.logReceived) ~= "boolean" then
		mailSettings.logReceived = true
	end

	if type(charInfoSettings.enabled) ~= "boolean" then
		charInfoSettings.enabled = false
	end
	if type(charInfoSettings.locked) ~= "boolean" then
		charInfoSettings.locked = false
	end
	if type(charInfoSettings.width) ~= "number" then
		charInfoSettings.width = 260
	end
	if type(charInfoSettings.height) ~= "number" then
		charInfoSettings.height = 84
	end
	if type(charInfoSettings.point) ~= "string" then
		charInfoSettings.point = "TOP"
	end
	if type(charInfoSettings.relPoint) ~= "string" then
		charInfoSettings.relPoint = "TOP"
	end
	if type(charInfoSettings.x) ~= "number" then
		charInfoSettings.x = 0
	end
	if type(charInfoSettings.y) ~= "number" then
		charInfoSettings.y = -24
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

function DB:GetCharInfoSettings()
	return self:GetRoot().settings.charInfo
end

function DB:GetTooltipSettings()
	return self:GetRoot().settings.tooltip
end

function DB:GetUISettings()
	return self:GetRoot().settings.ui
end

function DB:GetTradePanelSettings()
	return self:GetRoot().settings.ui.tradePanel
end

function DB:GetMinimapSettings()
	return self:GetRoot().settings.minimap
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
