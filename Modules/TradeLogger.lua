local _, ns = ...

local TradeLogger = {}
ns.TradeLogger = TradeLogger

local Secrets = ns.Secrets
local Compat = ns.Compat

local activeTrade = nil
local closeFallbackTimer = nil

local TRADE_ERROR_REASONS = nil

local function GetTradeErrorReasons()
	if TRADE_ERROR_REASONS then
		return TRADE_ERROR_REASONS
	end
	TRADE_ERROR_REASONS = {}
	local pairsToMap = {
		{ ERR_TRADE_BAG_FULL, "bag_full" },
		{ ERR_TRADE_TARGET_BAG_FULL, "target_bag_full" },
		{ ERR_TRADE_MAX_COUNT_EXCEEDED, "max_count_exceeded" },
		{ ERR_TRADE_TARGET_MAX_COUNT_EXCEEDED, "target_max_count_exceeded" },
		{ ERR_TRADE_TOO_FAR, "too_far" },
		{ ERR_TRADE_BOUND_ITEM, "bound_item" },
		{ ERR_TRADE_QUEST_ITEM, "quest_item" },
		{ ERR_TRADE_TEMP_ENCHANT_BOUND, "temp_enchant_bound" },
		{ ERR_TRADE_WRONG_REALM, "wrong_realm" },
		{ ERR_TRADE_NOT_ON_TAPLIST, "not_on_taplist" },
	}
	for i = 1, #pairsToMap do
		local msg = pairsToMap[i][1]
		if type(msg) == "string" and msg ~= "" then
			TRADE_ERROR_REASONS[msg] = pairsToMap[i][2]
		end
	end
	return TRADE_ERROR_REASONS
end

local function CancelCloseFallback()
	if closeFallbackTimer and type(closeFallbackTimer.Cancel) == "function" then
		closeFallbackTimer:Cancel()
	end
	closeFallbackTimer = nil
end

local function CompactSlots(slotMap)
	local items = {}
	for slot = 1, Compat.MAX_TRADE_SLOTS do
		local item = slotMap[slot]
		if item then
			items[#items + 1] = item
		end
	end
	return items
end

local function RefreshAllTradeSlots(trade)
	for slot = 1, Compat.MAX_TRADE_SLOTS do
		trade.playerSlots[slot] = Compat:GetTradeItem("player", slot)
		trade.targetSlots[slot] = Compat:GetTradeItem("target", slot)
	end
end

local function RefreshTradeMoney(trade)
	trade.playerMoney, trade.targetMoney = Compat.GetTradeMoney()
end

local function RefreshTradeTarget(trade)
	if trade.target and trade.target ~= "" then
		return
	end
	local targetName, isRestricted = Compat:GetUnitFullName("NPC")
	if isRestricted then
		trade.targetRestricted = true
	elseif targetName and targetName ~= "" then
		trade.target = targetName
		trade.targetRestricted = false
	end
end

local function CommitTrade(trade, status, reason)
	if not trade or trade.committed then
		return
	end

	trade.committed = true
	if activeTrade == trade then
		activeTrade = nil
	end
	CancelCloseFallback()

	local settings = ns.DB:GetTradeSettings()
	if not settings.enabled then
		return
	end

	local entry = {
		timestamp = Compat.GetServerTime(),
		zone = Compat.GetCurrentZone(),
		player = trade.player,
		target = trade.target or "",
		targetRestricted = trade.targetRestricted and true or nil,
		playerMoney = trade.playerMoney or 0,
		targetMoney = trade.targetMoney or 0,
		playerItems = CompactSlots(trade.playerSlots),
		targetItems = CompactSlots(trade.targetSlots),
		status = status,
		reason = reason,
	}

	ns.Store:AddTrade(entry)

	if ns.TradeAnnouncer and type(ns.TradeAnnouncer.Announce) == "function" then
		ns.TradeAnnouncer:Announce(entry)
	end
end

local function BeginTradeSession()
	if activeTrade and not activeTrade.committed then
		CommitTrade(activeTrade, "cancelled", "superseded")
	end
	CancelCloseFallback()

	local targetName, isRestricted = Compat:GetUnitFullName("NPC")

	local trade = {
		committed = false,
		closed = false,
		player = Compat:GetPlayerFullName(),
		target = targetName or "",
		targetRestricted = isRestricted,
		playerMoney = 0,
		targetMoney = 0,
		playerSlots = {},
		targetSlots = {},
	}

	activeTrade = trade
	RefreshAllTradeSlots(trade)
	RefreshTradeMoney(trade)
end

local function OnEvent(_, event, arg1, arg2)
	if event == "TRADE_SHOW" then
		BeginTradeSession()
	elseif event == "TRADE_UPDATE" then
		if activeTrade and not activeTrade.closed then
			RefreshTradeTarget(activeTrade)
			RefreshAllTradeSlots(activeTrade)
			RefreshTradeMoney(activeTrade)
		end
	elseif event == "TRADE_PLAYER_ITEM_CHANGED" then
		if activeTrade and not activeTrade.closed then
			local slot = Secrets.SafeNumber(arg1, nil)
			if slot and slot >= 1 and slot <= Compat.MAX_TRADE_SLOTS then
				activeTrade.playerSlots[slot] = Compat:GetTradeItem("player", slot)
			end
		end
	elseif event == "TRADE_TARGET_ITEM_CHANGED" then
		if activeTrade and not activeTrade.closed then
			local slot = Secrets.SafeNumber(arg1, nil)
			if slot and slot >= 1 and slot <= Compat.MAX_TRADE_SLOTS then
				activeTrade.targetSlots[slot] = Compat:GetTradeItem("target", slot)
			end
		end
	elseif event == "GET_ITEM_INFO_RECEIVED" then
		if activeTrade and not activeTrade.closed then
			RefreshAllTradeSlots(activeTrade)
		end
	elseif event == "TRADE_MONEY_CHANGED" or event == "PLAYER_TRADE_MONEY" then
		if activeTrade and not activeTrade.closed then
			RefreshTradeMoney(activeTrade)
		end
	elseif event == "TRADE_ACCEPT_UPDATE" then
		if activeTrade and not activeTrade.closed then
			RefreshTradeTarget(activeTrade)
			RefreshAllTradeSlots(activeTrade)
			RefreshTradeMoney(activeTrade)
		end
	elseif event == "TRADE_CLOSED" then
		if activeTrade and not activeTrade.committed then
			local closingTrade = activeTrade
			closingTrade.closed = true
			CancelCloseFallback()
			if C_Timer and type(C_Timer.NewTimer) == "function" then
				closeFallbackTimer = C_Timer.NewTimer(0.5, function()
					CommitTrade(closingTrade, "cancelled", "closed")
				end)
			else
				CommitTrade(closingTrade, "cancelled", "closed")
			end
		end
	elseif event == "UI_INFO_MESSAGE" then
		if not activeTrade or activeTrade.committed then
			return
		end
		local message = Secrets.SafeString(arg2, nil)
		if not message then
			return
		end
		if message == ERR_TRADE_COMPLETE then
			CommitTrade(activeTrade, "completed", nil)
		elseif message == ERR_TRADE_CANCELLED then
			CommitTrade(activeTrade, "cancelled", "cancelled")
		end
	elseif event == "UI_ERROR_MESSAGE" then
		if not activeTrade or activeTrade.committed then
			return
		end
		local message = Secrets.SafeString(arg2, nil)
		if not message then
			return
		end
		local reason = GetTradeErrorReasons()[message]
		if reason then
			CommitTrade(activeTrade, "failed", reason)
		end
	end
end

function TradeLogger:Initialize()
	if self.frame then
		return
	end

	local frame = CreateFrame("Frame")
	frame:RegisterEvent("TRADE_SHOW")
	frame:RegisterEvent("TRADE_UPDATE")
	frame:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED")
	frame:RegisterEvent("TRADE_TARGET_ITEM_CHANGED")
	frame:RegisterEvent("TRADE_MONEY_CHANGED")
	frame:RegisterEvent("PLAYER_TRADE_MONEY")
	frame:RegisterEvent("TRADE_ACCEPT_UPDATE")
	frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	frame:RegisterEvent("TRADE_CLOSED")
	frame:RegisterEvent("UI_INFO_MESSAGE")
	frame:RegisterEvent("UI_ERROR_MESSAGE")
	frame:SetScript("OnEvent", OnEvent)

	self.frame = frame
end
