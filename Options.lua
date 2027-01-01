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

function Options:RequestClearLegacyBackup()
	RegisterClearBackupPopup()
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
		local initializer = CreateSettingsListSectionHeaderInitializer(text)
		layout:AddInitializer(initializer)
		return initializer
	end
	return nil
end

local function RegisterBooleanOption(category, varSuffix, key, tbl, label, tooltip, eventKey, defaultVal)
	local defaultValue = defaultVal ~= nil and defaultVal or true
	if defaultVal == false then
		defaultValue = false
	end
	local setting = Settings.RegisterAddOnSetting(
		category,
		addonName .. "_" .. varSuffix,
		key,
		tbl,
		Settings.VarType.Boolean,
		label,
		defaultValue
	)
	setting:SetValueChangedCallback(function(_, value)
		ns.Events:Trigger("SETTINGS_CHANGED", eventKey, value)
	end)
	local initializer = Settings.CreateCheckbox(category, setting, tooltip)
	return setting, initializer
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
	local tooltipSettings = ns.DB:GetTooltipSettings()

	local category, layout = Settings.RegisterVerticalLayoutCategory(L.ADDON_NAME)

	-- General section
	AddSectionHeader(layout, L.OPTIONS_SECTION_GENERAL)
	if type(Settings.RegisterProxySetting) == "function" then
		local minimapSetting = Settings.RegisterProxySetting(
			category,
			addonName .. "_MINIMAP_BUTTON",
			Settings.VarType.Boolean,
			L.OPTIONS_MINIMAP_BUTTON,
			true,
			function()
				return ns.MinimapButton and ns.MinimapButton:IsShown() or false
			end,
			function(value)
				if ns.MinimapButton and ns.MinimapButton.SetShown then
					ns.MinimapButton:SetShown(value == true)
				end
			end
		)
		Settings.CreateCheckbox(category, minimapSetting, L.OPTIONS_MINIMAP_BUTTON_TOOLTIP)
	end

	-- Player Tooltips section
	AddSectionHeader(layout, L.OPTIONS_SECTION_TOOLTIPS)
	local _, realmLangInit = RegisterBooleanOption(
		category,
		"TOOLTIP_REALM_LANGUAGE",
		"showRealmLanguage",
		tooltipSettings,
		L.OPTIONS_TOOLTIP_REALM_LANGUAGE,
		L.OPTIONS_TOOLTIP_REALM_LANGUAGE_TOOLTIP,
		"tooltip.showRealmLanguage",
		true
	)
	local function IsRealmTooltipEnabled()
		return tooltipSettings.showRealmLanguage == true
	end
	local _, showFlagInit = RegisterBooleanOption(
		category,
		"TOOLTIP_SHOW_FLAG",
		"showFlag",
		tooltipSettings,
		L.OPTIONS_TOOLTIP_SHOW_FLAG,
		L.OPTIONS_TOOLTIP_SHOW_FLAG_TOOLTIP,
		"tooltip.showFlag",
		true
	)
	local _, showLanguageInit = RegisterBooleanOption(
		category,
		"TOOLTIP_SHOW_LANGUAGE",
		"showLanguage",
		tooltipSettings,
		L.OPTIONS_TOOLTIP_SHOW_LANGUAGE,
		L.OPTIONS_TOOLTIP_SHOW_LANGUAGE_TOOLTIP,
		"tooltip.showLanguage",
		true
	)
	local _, showRegionCodeInit = RegisterBooleanOption(
		category,
		"TOOLTIP_SHOW_REGION_CODE",
		"showRegionCode",
		tooltipSettings,
		L.OPTIONS_TOOLTIP_SHOW_REGION_CODE,
		L.OPTIONS_TOOLTIP_SHOW_REGION_CODE_TOOLTIP,
		"tooltip.showRegionCode",
		true
	)
	if realmLangInit then
		local children = { showFlagInit, showLanguageInit, showRegionCodeInit }
		for i = 1, #children do
			local child = children[i]
			if child and type(child.SetParentInitializer) == "function" then
				child:SetParentInitializer(realmLangInit, IsRealmTooltipEnabled)
			end
		end
	end

	-- Trade Logging section
	AddSectionHeader(layout, L.OPTIONS_SECTION_TRADE)
	RegisterBooleanOption(category, "TRADE_ENABLED", "enabled", tradeSettings, L.OPTIONS_TRADE_ENABLED, L.OPTIONS_TRADE_ENABLED_TOOLTIP, "trade.enabled", true)
	RegisterBooleanOption(category, "TRADE_SHOW_QUICK_PANEL", "showQuickPanel", tradeSettings, L.OPTIONS_TRADE_QUICK_PANEL, L.OPTIONS_TRADE_QUICK_PANEL_TOOLTIP, "trade.showQuickPanel", true)
	RegisterBooleanOption(category, "TRADE_ANNOUNCE_ENABLED", "announceEnabled", tradeSettings, L.OPTIONS_TRADE_ANNOUNCE, L.OPTIONS_TRADE_ANNOUNCE_TOOLTIP, "trade.announceEnabled", false)
	if type(Settings.CreateDropdown) == "function" and type(Settings.CreateControlTextContainer) == "function" then
		local channelSetting = Settings.RegisterAddOnSetting(
			category,
			addonName .. "_TRADE_ANNOUNCE_CHANNEL",
			"announceChannel",
			tradeSettings,
			Settings.VarType.String,
			L.OPTIONS_TRADE_ANNOUNCE_CHANNEL,
			"group"
		)
		channelSetting:SetValueChangedCallback(function(_, value)
			ns.Events:Trigger("SETTINGS_CHANGED", "trade.announceChannel", value)
		end)
		local function GetAnnounceChannelOptions()
			local container = Settings.CreateControlTextContainer()
			container:Add("group", L.UI_TP_CHANNEL_GROUP)
			container:Add("whisper", L.UI_TP_CHANNEL_WHISPER)
			return container:GetData()
		end
		Settings.CreateDropdown(category, channelSetting, GetAnnounceChannelOptions, L.OPTIONS_TRADE_ANNOUNCE_CHANNEL_TOOLTIP)
	end

	-- Mail Logging section
	AddSectionHeader(layout, L.OPTIONS_SECTION_MAIL)
	RegisterBooleanOption(category, "MAIL_LOG_SENT", "logSent", mailSettings, L.OPTIONS_MAIL_LOG_SENT, L.OPTIONS_MAIL_LOG_SENT_TOOLTIP, "mail.logSent")
	RegisterBooleanOption(category, "MAIL_LOG_RECEIVED", "logReceived", mailSettings, L.OPTIONS_MAIL_LOG_RECEIVED, L.OPTIONS_MAIL_LOG_RECEIVED_TOOLTIP, "mail.logReceived")

	-- Character Info Overlay section
	AddSectionHeader(layout, L.OPTIONS_SECTION_CHAR_INFO)
	if type(Settings.RegisterProxySetting) == "function" then
		local charInfoEnabledSetting = Settings.RegisterProxySetting(
			category,
			addonName .. "_CHAR_INFO_ENABLED",
			Settings.VarType.Boolean,
			L.OPTIONS_CHAR_INFO_ENABLED,
			false,
			function()
				return ns.DB:GetCharInfoSettings().enabled == true
			end,
			function(value)
				if ns.CharInfoOverlay and ns.CharInfoOverlay.SetEnabled then
					ns.CharInfoOverlay:SetEnabled(value == true)
				end
			end
		)
		Settings.CreateCheckbox(category, charInfoEnabledSetting, L.OPTIONS_CHAR_INFO_ENABLED_TOOLTIP)

		local charInfoLockedSetting = Settings.RegisterProxySetting(
			category,
			addonName .. "_CHAR_INFO_LOCKED",
			Settings.VarType.Boolean,
			L.OPTIONS_CHAR_INFO_LOCKED,
			false,
			function()
				return ns.DB:GetCharInfoSettings().locked == true
			end,
			function(value)
				if ns.CharInfoOverlay and ns.CharInfoOverlay.SetLocked then
					ns.CharInfoOverlay:SetLocked(value == true)
				end
			end
		)
		Settings.CreateCheckbox(category, charInfoLockedSetting, L.OPTIONS_CHAR_INFO_LOCKED_TOOLTIP)
	end

	if layout and type(layout.AddInitializer) == "function" and type(CreateSettingsButtonInitializer) == "function" then
		local resetCharInfoInitializer = CreateSettingsButtonInitializer(
			L.OPTIONS_CHAR_INFO_RESET_LABEL,
			L.OPTIONS_CHAR_INFO_RESET_BUTTON,
			function()
				if ns.CharInfoOverlay and ns.CharInfoOverlay.ResetGeometry then
					ns.CharInfoOverlay:ResetGeometry(true)
				end
			end,
			L.OPTIONS_CHAR_INFO_RESET_TOOLTIP,
			true
		)
		layout:AddInitializer(resetCharInfoInitializer)
	end

	-- Data & Migration section (only shown while legacy v1 backup BToolsDB exists)
	if ns.Migration and type(ns.Migration.HasLegacyBackup) == "function" and ns.Migration:HasLegacyBackup() then
		local function HasLegacyBackupPredicate()
			return ns.Migration and ns.Migration:HasLegacyBackup() or false
		end

		local dataHeader = AddSectionHeader(layout, L.OPTIONS_SECTION_DATA)
		if dataHeader and type(dataHeader.AddShownPredicate) == "function" then
			dataHeader:AddShownPredicate(HasLegacyBackupPredicate)
		end

		if layout and type(layout.AddInitializer) == "function" and type(CreateSettingsButtonInitializer) == "function" then
			local clearBackupInitializer = CreateSettingsButtonInitializer(
				L.OPTIONS_CLEAR_V1_BACKUP_LABEL,
				L.OPTIONS_CLEAR_V1_BACKUP_BUTTON,
				function()
					Options:RequestClearLegacyBackup()
				end,
				L.OPTIONS_CLEAR_V1_BACKUP_TOOLTIP,
				true
			)
			if type(clearBackupInitializer.AddShownPredicate) == "function" then
				clearBackupInitializer:AddShownPredicate(HasLegacyBackupPredicate)
			end
			layout:AddInitializer(clearBackupInitializer)
		end

		ns.Events:Register("LEGACY_BACKUP_CLEARED", function()
			if SettingsPanel and SettingsPanel:IsShown() and SettingsInbound and type(SettingsInbound.RepairDisplay) == "function" then
				SettingsInbound.RepairDisplay()
			end
		end)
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
	local raw = type(input) == "string" and input:lower() or ""
	local command, subcommand = raw:match("^%s*(%S*)%s*(%S*)")
	command = command or ""
	subcommand = subcommand or ""
	if command == "" then
		if ns.LogWindow and ns.LogWindow.Toggle then
			ns.LogWindow:Toggle()
		else
			Options:Open()
		end
	elseif command == "mail" or command == "maillog" then
		if ns.LogWindow and ns.LogWindow.Show then
			ns.LogWindow:Show("mail")
		end
	elseif command == "trade" or command == "tradelog" then
		if ns.LogWindow and ns.LogWindow.Show then
			ns.LogWindow:Show("trade")
		end
	elseif command == "overlay" then
		if ns.CharInfoOverlay then
			if subcommand == "lock" then
				ns.CharInfoOverlay:ToggleLocked(true)
			elseif subcommand == "unlock" then
				ns.CharInfoOverlay:SetLocked(false, true)
			elseif subcommand == "reset" then
				ns.CharInfoOverlay:ResetGeometry(true)
			else
				ns.CharInfoOverlay:Toggle(true)
			end
		end
	elseif command == "minimap" then
		if ns.MinimapButton and ns.MinimapButton.Toggle then
			ns.MinimapButton:Toggle()
		end
	elseif command == "options" or command == "settings" or command == "config" then
		Options:Open()
	elseif command == "status" then
		PrintStatus()
	else
		ns.Print(L.SLASH_HELP)
	end
end

-- Retail Minimap Addon Compartment handlers (must be global in _G per Blizzard_Minimap/AddonCompartment.lua)
function BoostingTools_OnAddonCompartmentClick(_, buttonName)
	if buttonName == "RightButton" then
		Options:Open()
	elseif ns.LogWindow and ns.LogWindow.Toggle then
		ns.LogWindow:Toggle()
	end
end

function BoostingTools_OnAddonCompartmentEnter(_, menuButtonFrame)
	if not GameTooltip then
		return
	end
	GameTooltip:SetOwner(menuButtonFrame, "ANCHOR_LEFT")
	GameTooltip:SetText(L.ADDON_NAME, 1, 0.82, 0)
	GameTooltip:AddLine(string.format(L.COMPARTMENT_COUNTS, ns.Store:GetTradeCount(), ns.Store:GetMailCount()), 0.85, 0.83, 0.78)
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.COMPARTMENT_LEFT_CLICK, 0.9, 0.9, 0.9)
	GameTooltip:AddLine(L.COMPARTMENT_RIGHT_CLICK, 0.9, 0.9, 0.9)
	GameTooltip:Show()
end

function BoostingTools_OnAddonCompartmentLeave()
	if GameTooltip then
		GameTooltip:Hide()
	end
end
