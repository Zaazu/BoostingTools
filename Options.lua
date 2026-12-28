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

local function RegisterBooleanOption(category, varSuffix, key, tbl, label, tooltip, eventKey)
	local setting = Settings.RegisterAddOnSetting(
		category,
		addonName .. "_" .. varSuffix,
		key,
		tbl,
		Settings.VarType.Boolean,
		label,
		true
	)
	setting:SetValueChangedCallback(function(_, value)
		ns.Events:Trigger("SETTINGS_CHANGED", eventKey, value)
	end)
	Settings.CreateCheckbox(category, setting, tooltip)
	return setting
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

	-- Trade Logging section
	AddSectionHeader(layout, L.OPTIONS_SECTION_TRADE)
	RegisterBooleanOption(category, "TRADE_ENABLED", "enabled", tradeSettings, L.OPTIONS_TRADE_ENABLED, L.OPTIONS_TRADE_ENABLED_TOOLTIP, "trade.enabled")

	-- Mail Logging section
	AddSectionHeader(layout, L.OPTIONS_SECTION_MAIL)
	RegisterBooleanOption(category, "MAIL_ENABLED", "enabled", mailSettings, L.OPTIONS_MAIL_ENABLED, L.OPTIONS_MAIL_ENABLED_TOOLTIP, "mail.enabled")
	RegisterBooleanOption(category, "MAIL_LOG_SENT", "logSent", mailSettings, L.OPTIONS_MAIL_LOG_SENT, L.OPTIONS_MAIL_LOG_SENT_TOOLTIP, "mail.logSent")
	RegisterBooleanOption(category, "MAIL_LOG_RECEIVED", "logReceived", mailSettings, L.OPTIONS_MAIL_LOG_RECEIVED, L.OPTIONS_MAIL_LOG_RECEIVED_TOOLTIP, "mail.logReceived")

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
	GameTooltip:AddLine(string.format(L.COMPARTMENT_COUNTS, ns.Store:GetMailCount(), ns.Store:GetTradeCount()), 0.85, 0.83, 0.78)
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
