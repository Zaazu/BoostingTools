local _, ns = ...

local TradeLogger = {}
ns.TradeLogger = TradeLogger

local Secrets = ns.Secrets
local Compat = ns.Compat

local activeTrade = nil
local closeFallbackTimer = nil
local acceptHookInstalled = false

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

local function CopySlotMap(slotMap)
	local copy = {}
	if type(slotMap) ~= "table" then
		return copy
	end
	for slot = 1, Compat.MAX_TRADE_SLOTS do
		local item = slotMap[slot]
		if item then
			copy[slot] = item
		end
	end
	return copy
end

local function HasAnyOffer(offer)
	if type(offer) ~= "table" then
		return false
	end
	if (offer.playerMoney or 0) > 0 or (offer.targetMoney or 0) > 0 then
		return true
	end
	if type(offer.playerSlots) == "table" and next(offer.playerSlots) ~= nil then
		return true
	end
	if type(offer.targetSlots) == "table" and next(offer.targetSlots) ~= nil then
		return true
	end
	return false
end

local function SnapshotOffer(trade)
	return {
		playerMoney = trade.playerMoney or 0,
		targetMoney = trade.targetMoney or 0,
		playerSlots = CopySlotMap(trade.playerSlots),
		targetSlots = CopySlotMap(trade.targetSlots),
	}
end

local function ReadLiveOffer()
	local playerMoney, targetMoney = Compat.GetTradeMoney()
	local playerSlots = {}
	local targetSlots = {}
	for slot = 1, Compat.MAX_TRADE_SLOTS do
		playerSlots[slot] = Compat:GetTradeItem("player", slot)
		targetSlots[slot] = Compat:GetTradeItem("target", slot)
	end
	return {
		playerMoney = playerMoney or 0,
		targetMoney = targetMoney or 0,
		playerSlots = playerSlots,
		targetSlots = targetSlots,
	}
end

local function ApplyOfferToTrade(trade, offer)
	trade.playerMoney = offer.playerMoney or 0
	trade.targetMoney = offer.targetMoney or 0
	trade.playerSlots = CopySlotMap(offer.playerSlots)
	trade.targetSlots = CopySlotMap(offer.targetSlots)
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

local function IsTradeWindowActive(trade)
	if not trade or trade.closed or trade.committed then
		return false
	end
	if TradeFrame and not TradeFrame:IsShown() then
		return false
	end
	return true
end

local function IsEitherAccepted(trade)
	return trade and (trade.playerAccepted or trade.targetAccepted)
end

local function RefreshAllTradeSlots(trade, nonDestructive)
	for slot = 1, Compat.MAX_TRADE_SLOTS do
		local pItem = Compat:GetTradeItem("player", slot)
		if pItem or not nonDestructive then
			trade.playerSlots[slot] = pItem
		end
		local tItem = Compat:GetTradeItem("target", slot)
		if tItem or not nonDestructive then
			trade.targetSlots[slot] = tItem
		end
	end
end

local function RefreshTradeMoney(trade, nonDestructive)
	local pMoney, tMoney = Compat.GetTradeMoney()
	if pMoney > 0 or not nonDestructive then
		trade.playerMoney = pMoney
	end
	if tMoney > 0 or not nonDestructive then
		trade.targetMoney = tMoney
	end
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

-- Runs synchronously right when the player clicks Trade (AcceptTrade), before the
-- server executes the trade and clears slots/money prior to TRADE_CLOSED.
local function OnPlayerAcceptTrade()
	local trade = activeTrade
	if not IsTradeWindowActive(trade) then
		return
	end
	RefreshTradeTarget(trade)
	local live = ReadLiveOffer()
	if HasAnyOffer(live) or not HasAnyOffer(trade) then
		ApplyOfferToTrade(trade, live)
	end
	trade.acceptedSnapshot = SnapshotOffer(trade)
	trade.playerAccepted = true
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

	-- On trade completion, WoW frequently clears trade slots and money via
	-- TRADE_PLAYER_ITEM_CHANGED / TRADE_MONEY_CHANGED / TRADE_UPDATE before
	-- TRADE_CLOSED fires. Prefer the frozen acceptedSnapshot when available.
	local finalOffer = trade
	if status == "completed" and trade.acceptedSnapshot then
		if HasAnyOffer(trade.acceptedSnapshot) or not HasAnyOffer(trade) then
			finalOffer = trade.acceptedSnapshot
		end
	elseif not HasAnyOffer(trade) and trade.acceptedSnapshot and HasAnyOffer(trade.acceptedSnapshot) then
		finalOffer = trade.acceptedSnapshot
	end

	local entry = {
		timestamp = Compat.GetServerTime(),
		zone = Compat.GetCurrentZone(),
		player = trade.player,
		target = trade.target or "",
		targetRestricted = trade.targetRestricted and true or nil,
		playerMoney = finalOffer.playerMoney or 0,
		targetMoney = finalOffer.targetMoney or 0,
		playerItems = CompactSlots(finalOffer.playerSlots),
		targetItems = CompactSlots(finalOffer.targetSlots),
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
		playerAccepted = false,
		targetAccepted = false,
		acceptedSnapshot = nil,
		player = Compat:GetPlayerFullName(),
		target = targetName or "",
		targetRestricted = isRestricted,
		playerMoney = 0,
		targetMoney = 0,
		playerSlots = {},
		targetSlots = {},
	}

	activeTrade = trade
	RefreshAllTradeSlots(trade, false)
	RefreshTradeMoney(trade, false)
end

local function OnEvent(_, event, arg1, arg2)
	if event == "TRADE_SHOW" then
		BeginTradeSession()
	elseif event == "TRADE_UPDATE" then
		if IsTradeWindowActive(activeTrade) then
			local protect = IsEitherAccepted(activeTrade)
			RefreshTradeTarget(activeTrade)
			RefreshAllTradeSlots(activeTrade, protect)
			RefreshTradeMoney(activeTrade, protect)
		end
	elseif event == "TRADE_PLAYER_ITEM_CHANGED" then
		if IsTradeWindowActive(activeTrade) then
			local slot = Secrets.SafeNumber(arg1, nil)
			if slot and slot >= 1 and slot <= Compat.MAX_TRADE_SLOTS then
				local item = Compat:GetTradeItem("player", slot)
				if item or not IsEitherAccepted(activeTrade) then
					activeTrade.playerSlots[slot] = item
				end
			end
		end
	elseif event == "TRADE_TARGET_ITEM_CHANGED" then
		if IsTradeWindowActive(activeTrade) then
			local slot = Secrets.SafeNumber(arg1, nil)
			if slot and slot >= 1 and slot <= Compat.MAX_TRADE_SLOTS then
				local item = Compat:GetTradeItem("target", slot)
				if item or not IsEitherAccepted(activeTrade) then
					activeTrade.targetSlots[slot] = item
				end
			end
		end
	elseif event == "GET_ITEM_INFO_RECEIVED" then
		-- Non-destructive only: fill in newly cached item links/names without ever wiping slots
		if IsTradeWindowActive(activeTrade) then
			RefreshAllTradeSlots(activeTrade, true)
		end
	elseif event == "TRADE_MONEY_CHANGED" or event == "PLAYER_TRADE_MONEY" then
		if IsTradeWindowActive(activeTrade) then
			RefreshTradeMoney(activeTrade, IsEitherAccepted(activeTrade))
		end
	elseif event == "TRADE_ACCEPT_UPDATE" then
		if IsTradeWindowActive(activeTrade) then
			local pAcc = Secrets.SafeNumber(arg1, 0) == 1
			local tAcc = Secrets.SafeNumber(arg2, 0) == 1
			activeTrade.playerAccepted = pAcc
			activeTrade.targetAccepted = tAcc
			RefreshTradeTarget(activeTrade)

			if pAcc or tAcc then
				local live = ReadLiveOffer()
				if HasAnyOffer(live) then
					ApplyOfferToTrade(activeTrade, live)
					activeTrade.acceptedSnapshot = SnapshotOffer(activeTrade)
				elseif not activeTrade.acceptedSnapshot and HasAnyOffer(activeTrade) then
					activeTrade.acceptedSnapshot = SnapshotOffer(activeTrade)
				end
			end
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

	if not acceptHookInstalled and type(hooksecurefunc) == "function" and type(AcceptTrade) == "function" then
		acceptHookInstalled = true
		hooksecurefunc("AcceptTrade", OnPlayerAcceptTrade)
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
