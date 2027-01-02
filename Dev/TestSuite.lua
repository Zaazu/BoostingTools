local _, ns = ...

-- Dev-only test suite (/bttest <subcommand>).
-- Excluded automatically from CurseForge releases via .pkgmeta and #@debug@ in BoostingTools.toc.

local openedTradeFrame = false
local tradeHideHooked = false

local SAMPLE_PLAYER_ITEMS = {
	{ name = "Tempered Potion", count = 200, quality = 3, itemID = 212265, fallbackIcon = "Interface\\Icons\\INV_Potion_93" },
	{ name = "Flask of Alchemical Chaos", count = 20, quality = 3, itemID = 212283, fallbackIcon = "Interface\\Icons\\INV_Alchemy_Elixir_05" },
	{ name = "Algari Mana Oil", count = 10, quality = 2, itemID = 224107, fallbackIcon = "Interface\\Icons\\INV_Potion_104" },
	{ name = "Cavedweller's Delight", count = 200, quality = 1, itemID = 212244, fallbackIcon = "Interface\\Icons\\INV_Potion_54" },
	{ name = "Authority of Radiant Power", count = 5, quality = 4, itemID = 223781, fallbackIcon = "Interface\\Icons\\INV_Misc_EnchantedScroll" },
	{ name = "Feast of the Midnight Masquerade", count = 20, quality = 3, itemID = 222733, fallbackIcon = "Interface\\Icons\\INV_Misc_Food_15" },
}

local SAMPLE_RECIPIENT_ITEMS = {
	{ name = "Radiant Ruby", count = 20, quality = 3, itemID = 213455, fallbackIcon = "Interface\\Icons\\INV_Misc_Gem_Ruby_02" },
	{ name = "Gleaming Shard", count = 999, quality = 3, itemID = 219952, fallbackIcon = "Interface\\Icons\\INV_Enchant_ShardBrilliantLarge" },
	{ name = "Refulgent Crystal", count = 50, quality = 4, itemID = 219955, fallbackIcon = "Interface\\Icons\\INV_Enchant_ShardNexusLarge" },
	{ name = "Null Stone", count = 15, quality = 4, itemID = 210939, fallbackIcon = "Interface\\Icons\\INV_Ore_FelIron" },
	{ name = "Profaned Tinderbox", count = 100, quality = 3, itemID = 221758, fallbackIcon = "Interface\\Icons\\INV_Misc_EngGizmos_20" },
	{ name = "Storm Dust", count = 999, quality = 2, itemID = 219946, fallbackIcon = "Interface\\Icons\\INV_Enchant_DustArcane" },
}

local MAX_GOLD_COPPER = 99999999999 -- 9,999,999g 99s 99c (WoW character gold cap)
local SAMPLE_RECIPIENT_MONEY = MAX_GOLD_COPPER
local DUMMY_TARGET_NAME = "Thunderwhisker-TwistingNether"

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

local function BuildMockItemList(sourceList, countLimit)
	local out = {}
	local limit = math.min(#sourceList, countLimit or #sourceList)
	for i = 1, limit do
		local src = sourceList[i]
		out[i] = {
			slot = i,
			name = src.name,
			count = src.count,
			quality = src.quality,
			itemID = src.itemID,
			icon = ResolveSampleIcon(src),
		}
	end
	return out
end

local function BuildDummyTrades(targetName)
	local now = (ns.Compat and ns.Compat.GetServerTime()) or time()
	local currentPlayer = (ns.Compat and ns.Compat:GetPlayerFullName()) or "Player-Kazzak"
	if currentPlayer == "" then
		currentPlayer = "Player-Kazzak"
	end

	return {
		{
			id = -1001,
			timestamp = now - 720, -- 12m ago (triggers recent-trade heads-up banner)
			status = "completed",
			player = currentPlayer,
			target = targetName,
			zone = "City of Threads - Lower District",
			playerMoney = MAX_GOLD_COPPER,
			targetMoney = MAX_GOLD_COPPER,
			playerItems = BuildMockItemList(SAMPLE_PLAYER_ITEMS, 6),
			targetItems = BuildMockItemList(SAMPLE_RECIPIENT_ITEMS, 6),
		},
		{
			id = -1002,
			timestamp = now - (5 * 3600), -- 5h ago (alt character badge)
			status = "completed",
			player = "Shadowalt-TwistingNether",
			target = targetName,
			zone = "Nerub-ar Palace",
			playerMoney = 0,
			targetMoney = 2500000000, -- 250,000g
			playerItems = {},
			targetItems = BuildMockItemList(SAMPLE_RECIPIENT_ITEMS, 2),
		},
		{
			id = -1003,
			timestamp = now - (2 * 86400), -- 2d ago (cancelled trade with gold)
			status = "cancelled",
			reason = "cancelled",
			player = currentPlayer,
			target = targetName,
			zone = "Dornogal",
			playerMoney = 5000000000, -- 500,000g
			targetMoney = 0,
			playerItems = BuildMockItemList(SAMPLE_PLAYER_ITEMS, 1),
			targetItems = {},
		},
		{
			id = -1004,
			timestamp = now - (5 * 86400), -- 5d ago (pure gold payout)
			status = "completed",
			player = currentPlayer,
			target = targetName,
			zone = "Valdrakken",
			playerMoney = 12500000000, -- 1,250,000g
			targetMoney = 0,
			playerItems = {},
			targetItems = {},
		},
		{
			id = -1005,
			timestamp = now - (14 * 86400), -- 14d ago (failed trade on alt)
			status = "failed",
			reason = "target_busy",
			player = "Bankalt-Kazzak",
			target = targetName,
			zone = "Orgrimmar",
			playerMoney = 0,
			targetMoney = 0,
			playerItems = {},
			targetItems = {},
		},
		{
			id = -1006,
			timestamp = now - (45 * 86400), -- 45d ago (outside 30d window)
			status = "completed",
			player = currentPlayer,
			target = targetName,
			zone = "Dornogal",
			playerMoney = 0,
			targetMoney = 7500000000, -- 750,000g
			playerItems = BuildMockItemList(SAMPLE_PLAYER_ITEMS, 3),
			targetItems = {},
		},
	}
end

local function OpenTradePreview(targetName, restricted, mockTrades, autoExpandId)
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

	return ns.TradePanel:ShowPreview(targetName, restricted, mockTrades, autoExpandId)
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

	local dummyTrades = BuildDummyTrades(DUMMY_TARGET_NAME)
	local shown = OpenTradePreview(DUMMY_TARGET_NAME, false, dummyTrades, dummyTrades[1].id)
	if shown then
		ns.Print(string.format("Previewing Trade panel with %d dummy trade(s) for %s (stress test). Press Esc or type /bttest trade to close.", #dummyTrades, DUMMY_TARGET_NAME))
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
