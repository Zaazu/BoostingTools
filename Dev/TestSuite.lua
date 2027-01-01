local _, ns = ...

-- Dev-only test suite (/bttest <subcommand>).
-- Excluded automatically from CurseForge releases via .pkgmeta and #@debug@ in BoostingTools.toc.

local openedTradeFrame = false
local tradeHideHooked = false

local SAMPLE_PLAYER_ITEMS = {
	{ name = "Tempered Potion", count = 20, quality = 3, itemID = 212265, fallbackIcon = "Interface\\Icons\\INV_Potion_93" },
	{ name = "Flask of Alchemical Chaos", count = 5, quality = 3, itemID = 212283, fallbackIcon = "Interface\\Icons\\INV_Alchemy_Elixir_05" },
	{ name = "Algari Mana Oil", count = 2, quality = 2, itemID = 224107, fallbackIcon = "Interface\\Icons\\INV_Potion_104" },
}

local SAMPLE_RECIPIENT_ITEMS = {
	{ name = "Radiant Ruby", count = 2, quality = 3, itemID = 213455, fallbackIcon = "Interface\\Icons\\INV_Misc_Gem_Ruby_02" },
	{ name = "Gleaming Shard", count = 10, quality = 3, itemID = 219952, fallbackIcon = "Interface\\Icons\\INV_Enchant_ShardBrilliantLarge" },
}

local SAMPLE_RECIPIENT_MONEY = 2500000000 -- 250,000g

local function ResolveSampleIcon(item)
	if item.itemID and C_Item and type(C_Item.GetItemInfoInstant) == "function" then
		local _, _, _, _, icon = C_Item.GetItemInfoInstant(item.itemID)
		if icon then
			return icon
		end
	end
	return item.fallbackIcon
end

local function SetTradePreviewSlot(prefix, slotIndex, item)
	local buttonText = _G[prefix .. slotIndex .. "Name"]
	local itemButton = _G[prefix .. slotIndex .. "ItemButton"]
	if not buttonText or not itemButton then
		return
	end

	if item then
		local icon = ResolveSampleIcon(item)
		buttonText:SetText(item.name or "")
		if item.quality and C_Item and type(C_Item.GetItemQualityColor) == "function" then
			local r, g, b = C_Item.GetItemQualityColor(item.quality)
			buttonText:SetTextColor(r, g, b)
		elseif NORMAL_FONT_COLOR then
			buttonText:SetTextColor(NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b)
		end
		if type(SetItemButtonTexture) == "function" then
			SetItemButtonTexture(itemButton, icon)
		end
		if type(SetItemButtonCount) == "function" then
			SetItemButtonCount(itemButton, item.count or 1)
		end
		if type(SetItemButtonQuality) == "function" then
			SetItemButtonQuality(itemButton, item.quality, nil, false, false, not icon)
		end
		itemButton.hasItem = icon and 1 or nil
	else
		buttonText:SetText("")
		if NORMAL_FONT_COLOR then
			buttonText:SetTextColor(NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b)
		end
		if type(SetItemButtonTexture) == "function" then
			SetItemButtonTexture(itemButton, nil)
		end
		if type(SetItemButtonCount) == "function" then
			SetItemButtonCount(itemButton, 0)
		end
		if type(SetItemButtonQuality) == "function" then
			SetItemButtonQuality(itemButton, nil, nil, false, false, true)
		end
		itemButton.hasItem = nil
	end
end

local function ClearTradeFramePreview()
	if not TradeFrame then
		return
	end
	local maxSlots = MAX_TRADE_ITEMS or 7
	for i = 1, maxSlots do
		SetTradePreviewSlot("TradePlayerItem", i, nil)
		SetTradePreviewSlot("TradeRecipientItem", i, nil)
	end
	if TradeFrame.RecipientOverlay and TradeFrame.RecipientOverlay.portrait then
		TradeFrame.RecipientOverlay.portrait:SetTexCoord(0, 1, 0, 1)
	end
	if TradeRecipientMoneyFrame and type(MoneyFrame_Update) == "function" then
		pcall(MoneyFrame_Update, TradeRecipientMoneyFrame, 0)
	end
end

local function PopulateTradeFramePreview(targetName, restricted)
	if not TradeFrame then
		return
	end

	-- Hide stale accept highlights left visible when TradeFrame is opened outside a real trade
	if TradeHighlightPlayer then TradeHighlightPlayer:Hide() end
	if TradeHighlightRecipient then TradeHighlightRecipient:Hide() end
	if TradeHighlightPlayerEnchant then TradeHighlightPlayerEnchant:Hide() end
	if TradeHighlightRecipientEnchant then TradeHighlightRecipientEnchant:Hide() end
	if TradeFrameTradeButton and TradeFrameTradeButton.WarningIcon then
		TradeFrameTradeButton.WarningIcon:Hide()
	end

	-- Player side (LEFT)
	if type(TradeFrame.SetPortraitToUnit) == "function" then
		TradeFrame:SetPortraitToUnit("player")
	end
	if TradeFramePlayerNameText then
		local playerName = (type(GetUnitName) == "function" and GetUnitName("player")) or UnitName("player") or "Player"
		TradeFramePlayerNameText:SetText(playerName)
	end

	-- Recipient side (RIGHT)
	if TradeFrameRecipientNameText then
		local displayTarget
		if restricted then
			displayTarget = "Unknown"
		elseif type(targetName) == "string" and targetName ~= "" then
			displayTarget = targetName:match("^([^%-]+)") or targetName
		else
			displayTarget = "Recipient"
		end
		TradeFrameRecipientNameText:SetText(displayTarget)
	end

	local recipientPortrait = TradeFrame.RecipientOverlay and TradeFrame.RecipientOverlay.portrait
	if recipientPortrait then
		recipientPortrait:SetTexCoord(0, 1, 0, 1)
		local portraitUnit = nil
		if not restricted and UnitExists("target") then
			portraitUnit = "target"
		elseif UnitExists("party1") then
			portraitUnit = "party1"
		elseif UnitExists("focus") then
			portraitUnit = "focus"
		end

		if portraitUnit and type(SetPortraitTexture) == "function" then
			SetPortraitTexture(recipientPortrait, portraitUnit)
		elseif type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS["MAGE"] then
			recipientPortrait:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
			local l, r, t, b = unpack(CLASS_ICON_TCOORDS["MAGE"])
			recipientPortrait:SetTexCoord(l, r, t, b)
		elseif type(SetPortraitTexture) == "function" then
			SetPortraitTexture(recipientPortrait, "player")
		end
	end

	-- Populate sample trade slots (1..6) and clear unused / enchant slot (7)
	local maxSlots = MAX_TRADE_ITEMS or 7
	for i = 1, maxSlots do
		SetTradePreviewSlot("TradePlayerItem", i, SAMPLE_PLAYER_ITEMS[i])
		SetTradePreviewSlot("TradeRecipientItem", i, SAMPLE_RECIPIENT_ITEMS[i])
	end

	-- Recipient money display (TradePlayerInputMoneyFrame is forbidden by Blizzard)
	if TradeRecipientMoneyFrame and type(MoneyFrame_Update) == "function" then
		pcall(MoneyFrame_Update, TradeRecipientMoneyFrame, SAMPLE_RECIPIENT_MONEY)
	end
end

local function PickSampleTradeTarget()
	local trades = ns.Store and ns.Store:GetTrades() or {}
	local counts = {}
	local bestName = ""
	local bestCount = 0

	for i = 1, #trades do
		local entry = trades[i]
		if type(entry) == "table" and not entry.targetRestricted and type(entry.target) == "string" and entry.target ~= "" then
			local key = entry.target:lower()
			local c = (counts[key] or 0) + 1
			counts[key] = c
			if c > bestCount then
				bestCount = c
				bestName = entry.target
			end
		end
	end

	return bestName, bestCount
end

local function OpenTradePreview(targetName, restricted)
	local inCombat = ns.Secrets and ns.Secrets.IsInCombatLockdown()
	if not inCombat and TradeFrame and type(ShowUIPanel) == "function" then
		if not tradeHideHooked then
			tradeHideHooked = true
			TradeFrame:HookScript("OnHide", function()
				if openedTradeFrame then
					openedTradeFrame = false
					ClearTradeFramePreview()
				end
			end)
		end
		if not TradeFrame:IsShown() then
			openedTradeFrame = true
			ShowUIPanel(TradeFrame)
		end
		if openedTradeFrame then
			PopulateTradeFramePreview(targetName, restricted)
		end
	end

	return ns.TradePanel:ShowPreview(targetName, restricted)
end

local function CloseTradePreview()
	local inCombat = ns.Secrets and ns.Secrets.IsInCombatLockdown()
	if openedTradeFrame and not inCombat and TradeFrame and TradeFrame:IsShown() and type(HideUIPanel) == "function" then
		openedTradeFrame = false
		ClearTradeFramePreview()
		HideUIPanel(TradeFrame)
	end
	ns.TradePanel:Hide()
end

local subcommands = {}

subcommands.trade = function(rest)
	if not (ns.TradePanel and ns.TradePanel.ShowPreview) then
		return
	end

	local arg = type(rest) == "string" and rest:match("^%s*(.-)%s*$") or ""
	local lower = arg:lower()

	if lower == "off" or lower == "close" or lower == "hide" or (arg == "" and (ns.TradePanel:IsPreviewActive() or openedTradeFrame)) then
		CloseTradePreview()
		ns.Print("Trade panel preview closed.")
		return
	end

	if lower == "restricted" then
		local shown = OpenTradePreview("", true)
		if shown then
			ns.Print("Previewing Trade panel (restricted target state). Press Esc or type /bttest trade to close.")
		else
			ns.Print("Trade window opened, but 'Show Trade panel while trading' is disabled in Settings.")
		end
		return
	end

	if arg ~= "" then
		local shown = OpenTradePreview(arg, false)
		if shown then
			ns.Print("Previewing Trade panel for: " .. arg .. " (press Esc or type /bttest trade to close).")
		else
			ns.Print("Trade window opened, but 'Show Trade panel while trading' is disabled in Settings.")
		end
		return
	end

	local sampleName, sampleCount = PickSampleTradeTarget()
	if sampleName == "" then
		sampleName = "TestBuyer-Kazzak"
	end
	local shown = OpenTradePreview(sampleName, false)
	if shown then
		ns.Print(string.format("Previewing Trade panel for %s (%d trade(s)). Press Esc or type /bttest trade to close.", sampleName, sampleCount))
	else
		ns.Print("Trade window opened, but 'Show Trade panel while trading' is disabled in Settings.")
	end
end

subcommands.announce = function()
	if not (ns.TradeAnnouncer and type(ns.TradeAnnouncer.BuildMessages) == "function") then
		ns.Print("TradeAnnouncer is not loaded.")
		return
	end

	local samples = {
		{
			label = "Both gold + items",
			entry = {
				status = "completed",
				target = "Buyer-Draenor",
				playerMoney = 123456,
				targetMoney = 500000000,
				playerItems = {
					{ name = "Tempered Potion", count = 10 },
					{ name = "Flask of Alchemical Chaos", count = 5 },
					{ name = "Algari Mana Oil", count = 1 },
				},
				targetItems = {
					{ name = "Radiant Ruby", count = 2 },
				},
			},
		},
		{
			label = "Gave gold only",
			entry = {
				status = "completed",
				target = "Booster-Kazzak",
				playerMoney = 1500000000,
				targetMoney = 0,
				playerItems = {},
				targetItems = {},
			},
		},
		{
			label = "Received items only",
			entry = {
				status = "completed",
				target = "Buyer-Draenor",
				playerMoney = 0,
				targetMoney = 0,
				playerItems = {},
				targetItems = {
					{ name = "Gleaming Shard", count = 20 },
				},
			},
		},
		{
			label = "Cancelled",
			entry = {
				status = "cancelled",
				target = "Buyer-Draenor",
				playerMoney = 500000,
				targetMoney = 0,
				playerItems = {},
				targetItems = {},
			},
		},
	}

	ns.Print("Trade announcement preview (local only, nothing sent to chat):")
	for i = 1, #samples do
		local lines = ns.TradeAnnouncer:BuildMessages(samples[i].entry)
		for j = 1, #lines do
			print(string.format("|cff8a8e98[%s]|r %s", samples[i].label, lines[j]))
		end
	end
end

SLASH_BOOSTINGTOOLS_TEST1 = "/bttest"
SlashCmdList.BOOSTINGTOOLS_TEST = function(input)
	local raw = type(input) == "string" and input or ""
	local sub, rest = raw:match("^%s*(%S+)%s*(.-)%s*$")
	sub = sub and sub:lower() or ""

	local handler = subcommands[sub]
	if handler then
		handler(rest or "")
		return
	end

	ns.Print("Test commands: /bttest trade [Name-Realm / restricted / off], /bttest announce")
end
