local _, ns = ...

local L = {
	ADDON_NAME = "BoostingTools",
	CHAT_PREFIX = "|cff33ccffBoostingTools:|r",

	OPTIONS_SECTION_TRADE = "Trade Logging",
	OPTIONS_TRADE_ENABLED = "Log trades",
	OPTIONS_TRADE_ENABLED_TOOLTIP = "Record completed, cancelled, and failed player trades.",

	OPTIONS_SECTION_MAIL = "Mail Logging",
	OPTIONS_MAIL_ENABLED = "Log mail",
	OPTIONS_MAIL_ENABLED_TOOLTIP = "Master toggle for incoming and outgoing mail logging.",
	OPTIONS_MAIL_LOG_SENT = "Log sent mail",
	OPTIONS_MAIL_LOG_SENT_TOOLTIP = "Record outgoing mail when sent successfully.",
	OPTIONS_MAIL_LOG_RECEIVED = "Log received mail",
	OPTIONS_MAIL_LOG_RECEIVED_TOOLTIP = "Record incoming mail when opened or looted.",

	OPTIONS_SECTION_DATA = "Data & Migration",
	OPTIONS_CLEAR_V1_BACKUP_LABEL = "Legacy v1 Backup",
	OPTIONS_CLEAR_V1_BACKUP_BUTTON = "Clear v1 Backup",
	OPTIONS_CLEAR_V1_BACKUP_TOOLTIP = "Permanently deletes the legacy BToolsDB v1 backup. Your migrated v2 logs in BoostingToolsDB will not be affected.",

	POPUP_CLEAR_V1_BACKUP_TEXT = "Permanently delete the legacy BoostingTools v1 backup (BToolsDB: %d trades, %d mails)?\n\nYour migrated v2 logs in BoostingToolsDB will remain intact.",
	POPUP_CONFIRM_DELETE = "Delete",
	POPUP_CANCEL = "Cancel",

	V1_BACKUP_CLEARED = "Legacy v1 backup (BToolsDB) cleared. Reload UI or log out to commit the change to disk.",
	V1_BACKUP_NONE = "No legacy v1 backup (BToolsDB) is present.",

	MIGRATION_SUMMARY = "Migrated %d trade(s) and %d mail(s) from v1. Legacy BToolsDB is kept as a backup until cleared in Settings.",
	STATUS_SUMMARY = "v2 active: %d trade(s) logged, %d mail(s) logged. Legacy v1 backup: %s.",
	STATUS_BACKUP_PRESENT = "present (%d trades, %d mails)",
	STATUS_BACKUP_ABSENT = "none",

	SLASH_HELP = "Commands: /btools (open settings), /btools status (show log and backup counts).",
	OPTIONS_UNAVAILABLE = "Addon options are unavailable in this client state.",
	CANNOT_OPEN_IN_COMBAT = "Cannot open options during combat.",
}

setmetatable(L, {
	__index = function(_, key)
		return key
	end,
})

ns.L = L
