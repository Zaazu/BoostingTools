local addonName, ns = ...
local L = ns.L
local Secrets = ns.Secrets

local Options = {}
ns.Options = Options

local POPUP_CLEAR_V1_BACKUP = "BOOSTINGTOOLS_CLEAR_V1_BACKUP"

local function RegisterClearBackupPopup()
	if not StaticPopupDialogs or StaticPopupDialogs[POPUP_CLEAR_V1_BACKUP] then
		return
	end

	StaticPopupDialogs[POPUP_CLEAR_V1_BACKUP] = {
		text = L.POPUP_CLEAR_V1_BACKUP_TEXT,
		button1 = L.POPUP_CONFIRM_DELETE,
		button2 = L.POPUP_CANCEL,
		OnAccept = function()
			if ns.Migration:ClearLegacyBackup() then
				ns.Print(L.V1_BACKUP_CLEARED)
			else
				ns.Print(L.V1_BACKUP_NONE)
			end
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}
end

local function RequestClearLegacyBackup()
	if not ns.Migration:HasLegacyBackup() then
		ns.Print(L.V1_BACKUP_NONE)
		return
	end

	local summary = ns.Migration:GetLegacyBackupSummary()
	if type(StaticPopup_Show) == "function" then
		StaticPopup_Show(POPUP_CLEAR_V1_BACKUP, summary.tradeCount, summary.mailCount)
	else
		ns.Migration:ClearLegacyBackup()
		ns.Print(L.V1_BACKUP_CLEARED)
	end
end

local function AddSectionHeader(layout, text)
	if layout and type(layout.AddInitializer) == "function" and type(CreateSettingsListSectionHeaderInitializer) == "function" then
		layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
	end
end

function Options:Initialize()
	if self.category then
		return
	end

	RegisterClearBackupPopup()

	if not (Settings
		and Settings.RegisterVerticalLayoutCategory
		and Settings.RegisterAddOnSetting
		and Settings.CreateCheckbox
		and Settings.RegisterAddOnCategory)
	then
		ns.Print(L.OPTIONS_UNAVAILABLE)
		return
	end

	local tradeSettings = ns.DB:GetTradeSettings()
	local mailSettings = ns.DB:GetMailSettings()

	local category, layout = Settings.RegisterVerticalLayoutCategory(L.ADDON_NAME)

	-- Trade Logging section
	AddSectionHeader(layout, L.OPTIONS_SECTION_TRADE)

	local tradeEnabledSetting = Settings.RegisterAddOnSetting(
		category,
		addonName .. "_TRADE_ENABLED",
		"enabled",
		tradeSettings,
		Settings.VarType.Boolean,
		L.OPTIONS_TRADE_ENABLED,
		true
	)
	tradeEnabledSetting:SetValueChangedCallback(function(_, value)
		ns.Events:Trigger("SETTINGS_CHANGED", "trade.enabled", value)
	end)
	Settings.CreateCheckbox(category, tradeEnabledSetting, L.OPTIONS_TRADE_ENABLED_TOOLTIP)

	-- Mail Logging section
	AddSectionHeader(layout, L.OPTIONS_SECTION_MAIL)

	local mailEnabledSetting = Settings.RegisterAddOnSetting(
		category,
		addonName .. "_MAIL_ENABLED",
		"enabled",
		mailSettings,
		Settings.VarType.Boolean,
		L.OPTIONS_MAIL_ENABLED,
		true
	)
	mailEnabledSetting:SetValueChangedCallback(function(_, value)
		ns.Events:Trigger("SETTINGS_CHANGED", "mail.enabled", value)
	end)
	Settings.CreateCheckbox(category, mailEnabledSetting, L.OPTIONS_MAIL_ENABLED_TOOLTIP)

	local mailSentSetting = Settings.RegisterAddOnSetting(
		category,
		addonName .. "_MAIL_LOG_SENT",
		"logSent",
		mailSettings,
		Settings.VarType.Boolean,
		L.OPTIONS_MAIL_LOG_SENT,
		true
	)
	mailSentSetting:SetValueChangedCallback(function(_, value)
		ns.Events:Trigger("SETTINGS_CHANGED", "mail.logSent", value)
	end)
	Settings.CreateCheckbox(category, mailSentSetting, L.OPTIONS_MAIL_LOG_SENT_TOOLTIP)

	local mailReceivedSetting = Settings.RegisterAddOnSetting(
		category,
		addonName .. "_MAIL_LOG_RECEIVED",
		"logReceived",
		mailSettings,
		Settings.VarType.Boolean,
		L.OPTIONS_MAIL_LOG_RECEIVED,
		true
	)
	mailReceivedSetting:SetValueChangedCallback(function(_, value)
		ns.Events:Trigger("SETTINGS_CHANGED", "mail.logReceived", value)
	end)
	Settings.CreateCheckbox(category, mailReceivedSetting, L.OPTIONS_MAIL_LOG_RECEIVED_TOOLTIP)

	-- Data & Migration section
	AddSectionHeader(layout, L.OPTIONS_SECTION_DATA)

	if layout and type(layout.AddInitializer) == "function" and type(CreateSettingsButtonInitializer) == "function" then
		local clearBackupInitializer = CreateSettingsButtonInitializer(
			L.OPTIONS_CLEAR_V1_BACKUP_LABEL,
			L.OPTIONS_CLEAR_V1_BACKUP_BUTTON,
			RequestClearLegacyBackup,
			L.OPTIONS_CLEAR_V1_BACKUP_TOOLTIP,
			true
		)
		layout:AddInitializer(clearBackupInitializer)
	end

	Settings.RegisterAddOnCategory(category)
	self.category = category
end

function Options:Open()
	if Secrets.IsInCombatLockdown() then
		ns.Print(L.CANNOT_OPEN_IN_COMBAT)
		return
	end

	if self.category and Settings and type(Settings.OpenToCategory) == "function" then
		Settings.OpenToCategory(self.category:GetID())
	else
		ns.Print(L.OPTIONS_UNAVAILABLE)
	end
end

local function PrintStatus()
	local backup = ns.Migration:GetLegacyBackupSummary()
	local backupText = backup.exists
		and string.format(L.STATUS_BACKUP_PRESENT, backup.tradeCount, backup.mailCount)
		or L.STATUS_BACKUP_ABSENT

	ns.Print(string.format(
		L.STATUS_SUMMARY,
		ns.Store:GetTradeCount(),
		ns.Store:GetMailCount(),
		backupText
	))
end

SLASH_BOOSTINGTOOLS1 = "/boostingtools"
SLASH_BOOSTINGTOOLS2 = "/btools"
SlashCmdList.BOOSTINGTOOLS = function(input)
	local command = type(input) == "string" and input:lower():match("^%s*(%S*)") or ""
	if command == "" or command == "options" or command == "settings" then
		Options:Open()
	elseif command == "status" then
		PrintStatus()
	else
		ns.Print(L.SLASH_HELP)
	end
end
