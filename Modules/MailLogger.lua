local _, ns = ...

local MailLogger = {}
ns.MailLogger = MailLogger

local Secrets = ns.Secrets
local Compat = ns.Compat

local pendingOutgoing = nil
local inboxSnapshot = {}
local sessionLoggedFingerprints = {}
local isReadingInboxText = false
local hooksInstalled = false

local function FormatCopperPlain(copper)
	copper = math.floor(tonumber(copper) or 0)
	local gold = math.floor(copper / 10000)
	local silver = math.floor((copper % 10000) / 100)
	local remCopper = copper % 100

	if gold > 0 then
		return string.format("%dg %ds %dc", gold, silver, remCopper)
	elseif silver > 0 then
		return string.format("%ds %dc", silver, remCopper)
	end
	return string.format("%dc", remCopper)
end

local function BuildInvoiceBody(invoice)
	local itemName = invoice.itemName or ""
	local multipleSale = invoice.count and invoice.count > 1
	if multipleSale and type(AUCTION_MAIL_ITEM_STACK) == "string" then
		itemName = string.format(AUCTION_MAIL_ITEM_STACK, itemName, invoice.count)
	end

	local counterparty = invoice.playerName
	if not counterparty or counterparty == "" then
		if invoice.invoiceType == "buyer" then
			counterparty = AUCTION_HOUSE_MAIL_MULTIPLE_SELLERS or "Multiple Sellers"
		else
			counterparty = AUCTION_HOUSE_MAIL_MULTIPLE_BUYERS or "Multiple Buyers"
		end
	end

	if invoice.invoiceType == "buyer" then
		return string.format(
			"%s %s\n%s %s\n%s %s",
			ITEM_PURCHASED_COLON or "Item Purchased:",
			itemName,
			SOLD_BY_COLON or "Sold By:",
			counterparty,
			AMOUNT_PAID_COLON or "Amount Paid:",
			FormatCopperPlain(invoice.bid)
		)
	elseif invoice.invoiceType == "seller" then
		local unitPrice = multipleSale and (invoice.bid / invoice.count) or invoice.bid
		local countSuffix = multipleSale and string.format(" (%d)", invoice.count) or ""
		local netReceived = (invoice.bid or 0) + (invoice.deposit or 0) - (invoice.consignment or 0)
		return string.format(
			"%s %s\n%s %s\n%s %s%s\n%s %s\n%s %s\n%s %s",
			ITEM_SOLD_COLON or "Item Sold:",
			itemName,
			PURCHASED_BY_COLON or "Purchased By:",
			counterparty,
			SALE_PRICE_COLON or "Sale Price:",
			FormatCopperPlain(unitPrice),
			countSuffix,
			DEPOSIT_COLON or "Deposit:",
			FormatCopperPlain(invoice.deposit),
			AUCTION_HOUSE_CUT_COLON or "Auction House Cut:",
			FormatCopperPlain(invoice.consignment),
			AMOUNT_RECEIVED_COLON or "Amount Received:",
			FormatCopperPlain(netReceived)
		)
	end

	return ""
end

local function BuildMailFingerprint(header)
	local now = Compat.GetServerTime()
	local approxSentBucket = math.floor((now - ((30 - (header.daysLeft or 0)) * 86400)) / 120)
	return table.concat({
		header.sender or "",
		header.subject or "",
		tostring(header.money or 0),
		tostring(header.codAmount or 0),
		tostring(header.itemCount or 0),
		header.wasReturned and "1" or "0",
		tostring(approxSentBucket),
	}, "\31")
end

local function RefreshInboxSnapshot()
	inboxSnapshot = {}
	if type(GetInboxNumItems) ~= "function" then
		return
	end

	local numItems = Secrets.SafeNumber(GetInboxNumItems(), 0)
	for index = 1, numItems do
		local header = Compat.GetInboxHeader(index)
		if header then
			inboxSnapshot[index] = {
				wasRead = header.wasRead,
				header = header,
				fingerprint = BuildMailFingerprint(header),
			}
		end
	end
end

local function CaptureOutgoingMail(receiver, subject, body)
	local settings = ns.DB:GetMailSettings()
	if not settings.enabled or not settings.logSent then
		pendingOutgoing = nil
		return
	end

	local safeReceiver = Compat:NormalizePlayerName(receiver)
	local safeSubject = Secrets.SafeString(subject, "")
	local safeBody = Secrets.SafeString(body, "")
	local sendMoney = type(GetSendMailMoney) == "function" and Secrets.SafeNumber(GetSendMailMoney(), 0) or 0
	local codAmount = type(GetSendMailCOD) == "function" and Secrets.SafeNumber(GetSendMailCOD(), 0) or 0

	local items = {}
	for slot = 1, Compat.MAX_MAIL_SEND_ATTACHMENTS do
		local item = Compat:GetSendMailItem(slot)
		if item then
			items[#items + 1] = item
		end
	end

	pendingOutgoing = {
		direction = "sent",
		sender = Compat:GetPlayerFullName(),
		receiver = safeReceiver,
		subject = safeSubject,
		body = safeBody,
		money = codAmount > 0 and 0 or sendMoney,
		codAmount = codAmount,
		isAH = false,
		isSystem = false,
		items = items,
	}
end

local function CaptureIncomingMail(index, readBodyNow)
	local settings = ns.DB:GetMailSettings()
	if not settings.enabled or not settings.logReceived then
		return
	end

	index = Secrets.SafeNumber(index, nil)
	if not index or index <= 0 then
		return
	end

	local prev = inboxSnapshot[index]
	if prev and prev.wasRead then
		return
	end

	local header = Compat.GetInboxHeader(index) or (prev and prev.header)
	if not header then
		return
	end

	-- Only log mails that were unread prior to this interaction (prevents re-logging already-read mails)
	if not prev and header.wasRead then
		return
	end

	local fingerprint = (prev and prev.fingerprint) or BuildMailFingerprint(header)
	if sessionLoggedFingerprints[fingerprint] then
		if prev then
			prev.wasRead = true
		end
		return
	end

	sessionLoggedFingerprints[fingerprint] = true
	if prev then
		prev.wasRead = true
	end

	local sender = header.sender
	if header.canReply then
		sender = Compat:NormalizePlayerName(sender)
	end

	local body = ""
	local isAH = false
	local invoice = Compat.GetInboxInvoice(index)
	if invoice then
		isAH = true
		body = BuildInvoiceBody(invoice)
	elseif readBodyNow and type(GetInboxText) == "function" then
		isReadingInboxText = true
		local rawBody = GetInboxText(index)
		isReadingInboxText = false
		body = Secrets.SafeString(rawBody, "")
	end

	local items = {}
	for slot = 1, Compat.MAX_MAIL_RECEIVE_ATTACHMENTS do
		local item = Compat:GetInboxItem(index, slot)
		if item then
			items[#items + 1] = item
		end
	end

	ns.Store:AddMail({
		timestamp = Compat.GetServerTime(),
		direction = "received",
		sender = sender,
		receiver = Compat:GetPlayerFullName(),
		subject = header.subject or "",
		body = body,
		money = header.codAmount > 0 and 0 or (header.money or 0),
		codAmount = header.codAmount or 0,
		isAH = isAH,
		isSystem = (not header.canReply) or header.isGM or isAH,
		items = items,
	})
end

local function InstallHooks()
	if hooksInstalled then
		return
	end
	hooksInstalled = true

	if type(hooksecurefunc) ~= "function" then
		return
	end

	if type(SendMail) == "function" then
		hooksecurefunc("SendMail", function(receiver, subject, body)
			CaptureOutgoingMail(receiver, subject, body)
		end)
	end

	if type(GetInboxText) == "function" then
		hooksecurefunc("GetInboxText", function(index)
			if isReadingInboxText then
				return
			end
			CaptureIncomingMail(index, true)
		end)
	end

	if type(AutoLootMailItem) == "function" then
		hooksecurefunc("AutoLootMailItem", function(index)
			CaptureIncomingMail(index, true)
		end)
	end

	if type(TakeInboxMoney) == "function" then
		hooksecurefunc("TakeInboxMoney", function(index)
			CaptureIncomingMail(index, true)
		end)
	end

	if type(TakeInboxItem) == "function" then
		hooksecurefunc("TakeInboxItem", function(index)
			CaptureIncomingMail(index, true)
		end)
	end
end

local function OnEvent(_, event)
	if event == "MAIL_SEND_SUCCESS" then
		if pendingOutgoing then
			pendingOutgoing.timestamp = Compat.GetServerTime()
			ns.Store:AddMail(pendingOutgoing)
			pendingOutgoing = nil
		end
	elseif event == "MAIL_FAILED" then
		pendingOutgoing = nil
	elseif event == "MAIL_SHOW" or event == "MAIL_INBOX_UPDATE" then
		RefreshInboxSnapshot()
	elseif event == "MAIL_CLOSED" then
		pendingOutgoing = nil
		inboxSnapshot = {}
		sessionLoggedFingerprints = {}
	end
end

function MailLogger:Initialize()
	if self.frame then
		return
	end

	InstallHooks()

	local frame = CreateFrame("Frame")
	frame:RegisterEvent("MAIL_SEND_SUCCESS")
	frame:RegisterEvent("MAIL_FAILED")
	frame:RegisterEvent("MAIL_SHOW")
	frame:RegisterEvent("MAIL_INBOX_UPDATE")
	frame:RegisterEvent("MAIL_CLOSED")
	frame:SetScript("OnEvent", OnEvent)

	self.frame = frame
end
