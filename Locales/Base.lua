local _, ns = ...

local L = {
	ADDON_NAME = "BoostingTools",
	CHAT_PREFIX = "|cff33ccffBoostingTools:|r",

	-- Settings
	OPTIONS_SECTION_GENERAL = "General",
	OPTIONS_MINIMAP_BUTTON = "Show minimap button",
	OPTIONS_MINIMAP_BUTTON_TOOLTIP = "Show or hide the BoostingTools minimap button.",

	OPTIONS_SECTION_TRADE = "Trade Logging",
	OPTIONS_TRADE_ENABLED = "Log trades",
	OPTIONS_TRADE_ENABLED_TOOLTIP = "Record completed, cancelled, and failed player trades.",

	OPTIONS_SECTION_MAIL = "Mail Logging",
	OPTIONS_MAIL_LOG_SENT = "Log sent mail",
	OPTIONS_MAIL_LOG_SENT_TOOLTIP = "Record outgoing mail when sent successfully.",
	OPTIONS_MAIL_LOG_RECEIVED = "Log received mail",
	OPTIONS_MAIL_LOG_RECEIVED_TOOLTIP = "Record incoming mail when opened or looted.",

	OPTIONS_SECTION_DATA = "Data & Migration",
	OPTIONS_CLEAR_V1_BACKUP_LABEL = "Legacy v1 Backup",
	OPTIONS_CLEAR_V1_BACKUP_BUTTON = "Clear v1 Backup",
	OPTIONS_CLEAR_V1_BACKUP_TOOLTIP = "Permanently deletes the legacy BoostingTools v1 backup. Your migrated logs and any new data in BoostingTools will not be affected.",

	POPUP_CLEAR_V1_BACKUP_TEXT = "Permanently delete the legacy BoostingTools v1 backup (BToolsDB: %d trades, %d mails)?\n\nYour migrated logs and any new data in BoostingTools will not be affected.",
	POPUP_CONFIRM_DELETE = "Delete",
	POPUP_CANCEL = "Cancel",
	POPUP_LEGACY_BACKUP_NAG_TEXT = "|cffffd200Welcome to BoostingTools v2!|r\n\nBoostingTools has been rewritten from the ground up for performance and usability.\n\nYour old v1 data is still saved as a backup (BToolsDB: %d trades, %d mails).\n\n|cffff5555It is recommended to review your migrated logs and delete the legacy backup for performance reasons.|r",
	POPUP_CLEAR_V1_NOW = "Clear v1 Backup",
	POPUP_REMIND_LATER = "Remind Me Later",

	V1_BACKUP_CLEARED = "Legacy v1 backup (BToolsDB) cleared. Reload UI or log out to commit the change to disk.",
	V1_BACKUP_NONE = "No legacy v1 backup (BToolsDB) is present.",

	MIGRATION_SUMMARY = "Migrated %d trade(s) and %d mail(s) from v1. Legacy BToolsDB is kept as a backup until cleared in Settings.",
	STATUS_SUMMARY = "v2 active: %d trade(s) logged, %d mail(s) logged. Legacy v1 backup: %s.",
	STATUS_BACKUP_PRESENT = "present (%d trades, %d mails)",
	STATUS_BACKUP_ABSENT = "none",

	SLASH_HELP = "Commands: /btools (toggle log window), /btools mail, /btools trade, /btools minimap, /btools settings, /btools status.",
	OPTIONS_UNAVAILABLE = "Addon options are unavailable in this client state.",
	CANNOT_OPEN_IN_COMBAT = "Cannot open options during combat.",

	-- Addon Compartment & Minimap Button
	COMPARTMENT_LEFT_CLICK = "Left-click: Toggle Mail & Trade Log",
	COMPARTMENT_RIGHT_CLICK = "Right-click: Open Settings",
	COMPARTMENT_COUNTS = "%d mail(s), %d trade(s) logged",
	MINIMAP_DRAG_HINT = "Drag: Move minimap button",
	MINIMAP_SHOWN_MSG = "Minimap button shown.",
	MINIMAP_HIDDEN_MSG = "Minimap button hidden. Type /btools minimap to show it again.",

	-- Main Log Window & Tabs
	UI_TAB_MAIL = "Mail Log",
	UI_TAB_TRADE = "Trade Log",
	UI_SEARCH_MAIL_PLACEHOLDER = "Search mail: players, subjects, items...",
	UI_SEARCH_TRADE_PLACEHOLDER = "Search trades: players, zones, items...",
	UI_FILTERS = "Filters",
	UI_ACTIONS = "Actions",
	UI_ENTRY_COUNTER = "Showing %d of %d",

	-- Columns
	UI_COL_SERVER_TIME = "Server Time",
	UI_COL_TYPE = "Type",
	UI_COL_STATUS = "Status",
	UI_COL_SENDER = "Sender",
	UI_COL_RECEIVER = "Receiver",
	UI_COL_SUBJECT = "Subject",
	UI_COL_BODY = "Body",
	UI_COL_ATTACHMENTS = "Attachments",
	UI_COL_LOCATION = "Location",
	UI_COL_YOU = "You",
	UI_COL_TARGET = "Target",
	UI_COL_YOUR_OFFER = "Your Offer (Give)",
	UI_COL_TARGET_OFFER = "Target Offer (Recv)",
	UI_COL_REASON = "Reason",

	-- Badges & Entities
	UI_TYPE_SENT = "Sent",
	UI_TYPE_RECV = "Recv",
	UI_STATUS_DONE = "Done",
	UI_STATUS_VOID = "Void",
	UI_NPC_BADGE = "NPC",
	UI_RESTRICTED_TARGET = "Restricted",
	UI_NO_SUBJECT = "(No Subject)",
	UI_NO_BODY = "No message body.",
	UI_UNKNOWN_ITEM = "Unknown Item",
	UI_STACK_COUNT = "Stack Count: %d",

	-- Trade Failure / Cancel Reasons
	TRADE_REASON_CANCELLED = "Cancelled",
	TRADE_REASON_CLOSED = "Window Closed",
	TRADE_REASON_SUPERSEDED = "Replaced by New Trade",
	TRADE_REASON_BAG_FULL = "Inventory Full",
	TRADE_REASON_TARGET_BAG_FULL = "Target Inventory Full",
	TRADE_REASON_MAX_COUNT_EXCEEDED = "Item Limit Reached",
	TRADE_REASON_TARGET_MAX_COUNT_EXCEEDED = "Target Item Limit Reached",
	TRADE_REASON_TOO_FAR = "Target Too Far",
	TRADE_REASON_BOUND_ITEM = "Soulbound Item",
	TRADE_REASON_QUEST_ITEM = "Quest Item",
	TRADE_REASON_TEMP_ENCHANT_BOUND = "Temporary Enchant Bound",
	TRADE_REASON_WRONG_REALM = "Wrong Realm",
	TRADE_REASON_NOT_ON_TAPLIST = "Not Eligible for Loot",

	-- Filter Popover
	UI_MAIL_FILTERS_TITLE = "MAIL FILTERS",
	UI_TRADE_FILTERS_TITLE = "TRADE FILTERS",
	UI_FILTER_RESET = "Reset Filters",
	UI_FILTER_TIMEFRAME = "Timeframe",
	UI_TF_SHORT_ALL = "All",
	UI_TF_SHORT_24H = "24h",
	UI_TF_SHORT_7D = "7d",
	UI_TF_SHORT_30D = "30d",
	UI_FILTER_ALL = "All",
	UI_FILTER_OPTIONS = "Options",
	UI_FILTER_THIS_CHARACTER = "This character only",
	UI_FILTER_GOLD_ONLY = "Gold only (> 0g)",
	UI_FILTER_PLAYERS_ONLY = "Players only (hide NPC/AH)",

	-- Actions Menu & Export
	UI_ACTION_EXPORT_CSV = "Export Visible to CSV (%d)",
	UI_ACTION_EXPORT_JSON = "Export Visible to JSON (%d)",
	UI_ACTION_RESET_WINDOW = "Reset Window Size",
	UI_ACTION_OPEN_SETTINGS = "Open Settings",
	UI_ACTION_DELETE_ALL_MAIL = "Delete All Mail...",
	UI_ACTION_DELETE_ALL_TRADES = "Delete All Trades...",
	UI_NO_VISIBLE_EXPORT = "No visible entries to export.",
	UI_EXPORT_FAILED = "Export is unavailable in this client.",
	UI_EXPORT_MAIL_CSV = "Export Mail Log (CSV)",
	UI_EXPORT_TRADE_CSV = "Export Trade Log (CSV)",
	UI_EXPORT_MAIL_JSON = "Export Mail Log (JSON)",
	UI_EXPORT_TRADE_JSON = "Export Trade Log (JSON)",

	-- Copy Dialog
	UI_COPY_DIALOG_TITLE = "Copy Data",
	UI_COPY_PROOF_TITLE = "Copy Audit Proof",
	UI_COPY_HINT = "Press Ctrl+C to copy and close.",
	UI_COPY_LARGE_SUMMARY = "Full export ready (%d lines, %.1f KB) - press Ctrl+C to copy and close. Preview (first %d lines):",
	UI_COPY_COPIED = "Copied to clipboard.",
	UI_SELECT_ALL = "Select All",
	UI_CLOSE = "Close",

	-- Detail Popout
	UI_POPOUT_MAIL_SENT = "Mail Sent",
	UI_POPOUT_MAIL_RECEIVED = "Mail Received",
	UI_POPOUT_TRADE_DETAILS = "Trade Details",
	UI_PREV_ENTRY = "Previous Entry (Up)",
	UI_NEXT_ENTRY = "Next Entry (Down)",
	UI_ATTACHMENTS_HEADER = "Attachments (%d/%d)",
	UI_YOUR_OFFER_HEADER = "Your Offer (%d/%d)",
	UI_TARGET_OFFER_HEADER = "Target Offer (%d/%d)",
	UI_COPY_PROOF = "Copy Proof",
	UI_FILTER_PLAYER = "Filter Player",

	-- Row Context Menu, Delete & Undo
	UI_CTX_INSPECT = "Inspect Details",
	UI_CTX_FILTER_PLAYER = "Filter by %s",
	UI_CTX_COPY_PROOF = "Copy Proof (Discord)",
	UI_CTX_DELETE = "Delete Entry (Shift+RC)",
	UI_ENTRY_DELETED = "Entry deleted.",
	UI_ENTRY_RESTORED = "Entry restored.",
	UI_UNDO = "Undo",
	UI_FILTERED_BY = "Filtered by %s",
	UI_DELETE_ALL_CONFIRM_TEXT = "Permanently delete all %d recorded entries in %s?",
	UI_CLEARED_MAILS = "Cleared all Mail Log entries.",
	UI_CLEARED_TRADES = "Cleared all Trade Log entries.",
	UI_MAIL_ALREADY_EMPTY = "The Mail Log is already empty.",
	UI_TRADE_ALREADY_EMPTY = "The Trade Log is already empty.",

	-- Tooltips, Empty State & Footer
	UI_TOOLTIP_MAIL_ATTACHMENTS = "Mail Attachments",
	UI_TOOLTIP_CLICK_FOR_DETAILS = "Click row for full item grid & exact details.",
	UI_EMPTY_MAIL_TITLE = "No mail entries recorded",
	UI_EMPTY_TRADE_TITLE = "No trade entries recorded",
	UI_EMPTY_RECORDED_DESC = "New transactions will appear here automatically as you send mail or trade in-game.",
	UI_EMPTY_MATCH_TITLE = "No matching entries",
	UI_EMPTY_MATCH_DESC = "No rows match your current search or active filters.",
	UI_RESET_SEARCH_FILTERS = "Reset Search & Filters",
	UI_FOOTER_HINTS = "Click: Inspect  |  Right-Click: Menu  |  Shift+RC: Delete  |  Up/Down: Navigate",
	UI_FOOTER_NET = "NET",
	UI_FOOTER_IN = "IN",
	UI_FOOTER_OUT = "OUT",
	UI_FOOTER_GOLD_TOOLTIP = "Click to toggle between Net balance and In / Out breakdown.",
}

setmetatable(L, {
	__index = function(_, key)
		return key
	end,
})

ns.L = L
