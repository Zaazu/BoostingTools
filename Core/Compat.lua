local _, ns = ...
local Secrets = ns.Secrets

--- Thin Retail (12.1.7) compatibility adapter.
--- Isolates client-specific API tuples and secret-value checks so Forever/Classic
--- adapters can be added later without changing Database, Migration, Store, or Loggers.
local Compat = {
	client = "retail",
	MAX_TRADE_SLOTS = MAX_TRADE_ITEMS or 7,
	TRADE_ENCHANT_SLOT = TRADE_ENCHANT_SLOT or 7,
	MAX_MAIL_SEND_ATTACHMENTS = ATTACHMENTS_MAX_SEND or 12,
	MAX_MAIL_RECEIVE_ATTACHMENTS = ATTACHMENTS_MAX_RECEIVE or 16,
}
ns.Compat = Compat

local cachedPlayerRealm = nil
local cachedPlayerFullName = nil

function Compat.GetServerTime()
	if type(GetServerTime) == "function" then
		local t = Secrets.SafeNumber(GetServerTime(), nil)
		if t then
			return t
		end
	end
	return time()
end

function Compat.GetNormalizedRealmName()
	if type(GetNormalizedRealmName) == "function" then
		local realm = Secrets.SafeString(GetNormalizedRealmName(), nil)
		if realm then
			cachedPlayerRealm = realm
			return realm
		end
	end
	return cachedPlayerRealm or ""
end

function Compat:RefreshPlayerIdentity()
	if type(UnitFullName) ~= "function" then
		return
	end

	local name, realm = UnitFullName("player")
	local safeName = Secrets.SafeString(name, nil)
	local safeRealm = Secrets.SafeString(realm, nil) or self.GetNormalizedRealmName()

	if safeName then
		if safeRealm and safeRealm ~= "" then
			cachedPlayerRealm = safeRealm
			cachedPlayerFullName = safeName .. "-" .. safeRealm
		else
			cachedPlayerFullName = safeName
		end
	end
end

function Compat:GetPlayerFullName()
	if not cachedPlayerFullName or not cachedPlayerFullName:find("-", 1, true) then
		self:RefreshPlayerIdentity()
	end
	return cachedPlayerFullName or ""
end

--- Resolves a unit's "Name-Realm", respecting Retail's SecretWhenUnitIdentityRestricted.
--- @return string|nil fullName, boolean isRestricted
function Compat:GetUnitFullName(unit)
	if type(UnitFullName) ~= "function" then
		return nil, false
	end

	local name, realm = UnitFullName(unit)
	if not Secrets.CanAccess(name) or not Secrets.CanAccess(realm) then
		return nil, true
	end

	local safeName = Secrets.SafeString(name, nil)
	if not safeName then
		return nil, false
	end

	local safeRealm = Secrets.SafeString(realm, nil)
	if not safeRealm or safeRealm == "" then
		safeRealm = self.GetNormalizedRealmName()
	end

	if safeRealm and safeRealm ~= "" then
		return safeName .. "-" .. safeRealm, false
	end

	return safeName, false
end

--- Appends the player's normalized realm to a bare character name when missing.
function Compat:NormalizePlayerName(rawName)
	local safeName = Secrets.SafeString(rawName, nil)
	if not safeName then
		return ""
	end

	local trimmed = safeName:match("^%s*(.-)%s*$")
	if trimmed == "" then
		return ""
	end

	if not trimmed:find("-", 1, true) then
		local realm = self.GetNormalizedRealmName()
		if realm ~= "" then
			return trimmed .. "-" .. realm
		end
	end

	return trimmed
end

function Compat.GetCurrentZone()
	if type(GetRealZoneText) == "function" then
		local zone = Secrets.SafeString(GetRealZoneText(), nil)
		if zone then
			return zone
		end
	end
	if type(GetZoneText) == "function" then
		local zone = Secrets.SafeString(GetZoneText(), nil)
		if zone then
			return zone
		end
	end
	return ""
end

--- Returns the active group chat channel ("INSTANCE_CHAT", "RAID", or "PARTY"), or nil when solo.
function Compat.GetActiveGroupChatType()
	local instanceCategory = LE_PARTY_CATEGORY_INSTANCE or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
	if type(IsInGroup) == "function" and Secrets.SafeBoolean(IsInGroup(instanceCategory), false) then
		return "INSTANCE_CHAT"
	end
	if type(IsInRaid) == "function" and Secrets.SafeBoolean(IsInRaid(), false) then
		return "RAID"
	end
	if type(IsInGroup) == "function" and Secrets.SafeBoolean(IsInGroup(), false) then
		return "PARTY"
	end
	return nil
end

--- Sends a chat message using Retail 12.1.7's C_ChatInfo.SendChatMessage (with legacy fallback).
function Compat.SendChatMessage(message, chatType, target)
	if type(message) ~= "string" or message == "" or type(chatType) ~= "string" or chatType == "" then
		return false
	end
	if not Secrets.CanAccessAll(message, chatType, target) then
		return false
	end

	local sendFn = (C_ChatInfo and type(C_ChatInfo.SendChatMessage) == "function" and C_ChatInfo.SendChatMessage)
		or (type(SendChatMessage) == "function" and SendChatMessage)
		or nil
	if not sendFn then
		return false
	end

	local ok = pcall(sendFn, message, chatType, nil, target)
	return ok == true
end

function Compat.ExtractItemID(itemLink)
	local safeLink = Secrets.SafeString(itemLink, nil)
	if not safeLink then
		return nil
	end
	local id = safeLink:match("item:(%d+)")
	return id and tonumber(id) or nil
end

--- Reads a trade slot (1..7) on Retail 12.1.7.
--- Retail signatures (Blizzard_UIPanels_Game/Mainline/TradeFrame.lua):
---   GetTradePlayerItemInfo(id) -> name, texture, numItems, quality, enchantment, canLoseTransmog, isBound, itemID
---   GetTradeTargetItemInfo(id) -> name, texture, numItems, quality, isUsable, enchantment, itemID
function Compat:GetTradeItem(side, slot)
	local name, texture, numItems, quality, enchantment, itemID, link

	if side == "player" then
		if type(GetTradePlayerItemInfo) ~= "function" then
			return nil
		end
		local _
		name, texture, numItems, quality, enchantment, _, _, itemID = GetTradePlayerItemInfo(slot)
		if type(GetTradePlayerItemLink) == "function" then
			link = GetTradePlayerItemLink(slot)
		end
	else
		if type(GetTradeTargetItemInfo) ~= "function" then
			return nil
		end
		local _
		name, texture, numItems, quality, _, enchantment, itemID = GetTradeTargetItemInfo(slot)
		if type(GetTradeTargetItemLink) == "function" then
			link = GetTradeTargetItemLink(slot)
		end
	end

	local safeName = Secrets.SafeString(name, nil)
	if not safeName then
		return nil
	end

	local safeLink = Secrets.SafeString(link, nil)
	local safeItemID = Secrets.SafeNumber(itemID, nil)
	if (not safeItemID or safeItemID <= 0) and safeLink then
		safeItemID = self.ExtractItemID(safeLink)
	end

	local safeEnchant = Secrets.SafeString(enchantment, nil)

	return {
		slot = slot,
		id = safeItemID,
		name = safeName,
		count = Secrets.SafeNumber(numItems, 1),
		quality = Secrets.SafeNumber(quality, nil),
		icon = Secrets.CanAccess(texture) and texture or nil,
		link = safeLink,
		enchant = safeEnchant,
		isEnchantSlot = (slot == self.TRADE_ENCHANT_SLOT) or nil,
	}
end

--- Reads trade copper amounts via safe globals (never touches forbidden TradePlayerInputMoneyFrame).
function Compat.GetTradeMoney()
	local playerMoney = type(GetPlayerTradeMoney) == "function" and Secrets.SafeNumber(GetPlayerTradeMoney(), 0) or 0
	local targetMoney = type(GetTargetTradeMoney) == "function" and Secrets.SafeNumber(GetTargetTradeMoney(), 0) or 0
	return playerMoney, targetMoney
end

--- Reads an outgoing mail attachment slot (Blizzard_MailFrame/MailFrame.lua).
function Compat:GetSendMailItem(slot)
	if type(GetSendMailItem) ~= "function" then
		return nil
	end

	local itemName, itemID, itemTexture, stackCount, quality = GetSendMailItem(slot)
	local safeName = Secrets.SafeString(itemName, nil)
	if not safeName then
		return nil
	end

	local safeLink = type(GetSendMailItemLink) == "function" and Secrets.SafeString(GetSendMailItemLink(slot), nil) or nil
	local safeItemID = Secrets.SafeNumber(itemID, nil) or self.ExtractItemID(safeLink)

	return {
		slot = slot,
		id = safeItemID,
		name = safeName,
		count = Secrets.SafeNumber(stackCount, 1),
		quality = Secrets.SafeNumber(quality, nil),
		icon = Secrets.CanAccess(itemTexture) and itemTexture or nil,
		link = safeLink,
		isCurrency = false,
	}
end

--- Reads inbox header metadata (Blizzard_MailFrame/MailFrame.lua).
function Compat.GetInboxHeader(index)
	if type(GetInboxHeaderInfo) ~= "function" then
		return nil
	end

	local _, _, sender, subject, money, codAmount, daysLeft, itemCount, wasRead, wasReturned, _, canReply, isGM =
		GetInboxHeaderInfo(index)

	local safeSender = Secrets.SafeString(sender, nil)
	if not safeSender then
		return nil
	end

	return {
		sender = safeSender,
		subject = Secrets.SafeString(subject, ""),
		money = Secrets.SafeNumber(money, 0),
		codAmount = Secrets.SafeNumber(codAmount, 0),
		daysLeft = Secrets.SafeNumber(daysLeft, 0),
		itemCount = Secrets.SafeNumber(itemCount, 0),
		wasRead = Secrets.SafeBoolean(wasRead, false),
		wasReturned = Secrets.SafeBoolean(wasReturned, false),
		canReply = Secrets.SafeBoolean(canReply, false),
		isGM = Secrets.SafeBoolean(isGM, false),
	}
end

--- Reads an inbox attachment slot (Retail 12.1.7 includes 7th return: isCurrency).
function Compat:GetInboxItem(mailIndex, attachIndex)
	if type(GetInboxItem) ~= "function" then
		return nil
	end

	local name, id, itemTexture, count, quality, _, isCurrency = GetInboxItem(mailIndex, attachIndex)
	local safeName = Secrets.SafeString(name, nil)
	if not safeName then
		return nil
	end

	local safeLink = type(GetInboxItemLink) == "function" and Secrets.SafeString(GetInboxItemLink(mailIndex, attachIndex), nil) or nil
	local safeItemID = Secrets.SafeNumber(id, nil) or self.ExtractItemID(safeLink)

	return {
		slot = attachIndex,
		id = safeItemID,
		name = safeName,
		count = Secrets.SafeNumber(count, 1),
		quality = Secrets.SafeNumber(quality, nil),
		icon = Secrets.CanAccess(itemTexture) and itemTexture or nil,
		link = safeLink,
		isCurrency = Secrets.SafeBoolean(isCurrency, false),
	}
end

--- Reads Auction House invoice info if the mail is an AH receipt.
function Compat.GetInboxInvoice(mailIndex)
	if type(GetInboxInvoiceInfo) ~= "function" then
		return nil
	end

	local invoiceType, itemName, playerName, bid, buyout, deposit, consignment, _, _, _, count, commerceAuction =
		GetInboxInvoiceInfo(mailIndex)

	local safeType = Secrets.SafeString(invoiceType, nil)
	if not safeType then
		return nil
	end

	return {
		invoiceType = safeType,
		itemName = Secrets.SafeString(itemName, ""),
		playerName = Secrets.SafeString(playerName, nil),
		bid = Secrets.SafeNumber(bid, 0),
		buyout = Secrets.SafeNumber(buyout, 0),
		deposit = Secrets.SafeNumber(deposit, 0),
		consignment = Secrets.SafeNumber(consignment, 0),
		count = Secrets.SafeNumber(count, 1),
		commerceAuction = Secrets.SafeBoolean(commerceAuction, false),
	}
end

function Compat.SerializeJSON(value)
	if C_EncodingUtil and type(C_EncodingUtil.SerializeJSON) == "function" then
		return C_EncodingUtil.SerializeJSON(value)
	end
	return nil, "JSON serialization is unavailable in this client."
end
