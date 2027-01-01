local _, ns = ...

-- Dev-only test suite (/bttest <subcommand>).
-- Excluded automatically from CurseForge releases via .pkgmeta and #@debug@ in BoostingTools.toc.

local openedTradeFrame = false
local tradeHideHooked = false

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
				openedTradeFrame = false
			end)
		end
		if not TradeFrame:IsShown() then
			openedTradeFrame = true
			ShowUIPanel(TradeFrame)
		end
	end

	return ns.TradePanel:ShowPreview(targetName, restricted)
end

local function CloseTradePreview()
	local inCombat = ns.Secrets and ns.Secrets.IsInCombatLockdown()
	if openedTradeFrame and not inCombat and TradeFrame and TradeFrame:IsShown() and type(HideUIPanel) == "function" then
		openedTradeFrame = false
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
