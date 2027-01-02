local _, ns = ...

local UIFormat = {}
ns.UIFormat = UIFormat

function UIFormat.PlaySound(soundKitKey)
	if type(PlaySound) == "function" and SOUNDKIT and soundKitKey and SOUNDKIT[soundKitKey] then
		PlaySound(SOUNDKIT[soundKitKey])
	end
end

local GOLD_ICON = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:2:0|t"
local SILVER_ICON = "|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:2:0|t"
local COPPER_ICON = "|TInterface\\MoneyFrame\\UI-CopperIcon:12:12:2:0|t"
local GOLD_ICON_DIM = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:2:0:64:64:0:64:0:64:140:140:140|t"

local MONTH_ABBR = {
	"Jan", "Feb", "Mar", "Apr", "May", "Jun",
	"Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
}

local QUALITY_HEX = {
	[0] = "ff9d9d9d",
	[1] = "ffffffff",
	[2] = "ff1eff00",
	[3] = "ff0070dd",
	[4] = "ffa335ee",
	[5] = "ffff8000",
	[6] = "ffe6cc80",
	[7] = "ff00ccff",
	[8] = "ff00ccff",
}

local QUALITY_RGB = {
	[0] = { 0.62, 0.62, 0.62 },
	[1] = { 1.00, 1.00, 1.00 },
	[2] = { 0.12, 1.00, 0.00 },
	[3] = { 0.00, 0.44, 0.87 },
	[4] = { 0.64, 0.21, 0.93 },
	[5] = { 1.00, 0.50, 0.00 },
	[6] = { 0.90, 0.80, 0.50 },
	[7] = { 0.00, 0.80, 1.00 },
	[8] = { 0.00, 0.80, 1.00 },
}

local function FormatThousands(num)
	if type(BreakUpLargeNumbers) == "function" then
		return BreakUpLargeNumbers(num)
	end
	local str = tostring(math.floor(num or 0))
	local formatted = str:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return formatted:gsub("^,", "")
end

function UIFormat.GetQualityHex(quality)
	return QUALITY_HEX[quality] or "ffffffff"
end

function UIFormat.GetQualityRGB(quality)
	local rgb = QUALITY_RGB[quality]
	if rgb then
		return rgb[1], rgb[2], rgb[3]
	end
	return 1, 1, 1
end

local cachedCurrentYear = nil
local cachedCurrentYearAt = 0

local function GetCurrentYear()
	local now = ns.Compat.GetServerTime()
	if not cachedCurrentYear or (now - cachedCurrentYearAt) >= 60 then
		cachedCurrentYear = date("*t", now).year
		cachedCurrentYearAt = now
	end
	return cachedCurrentYear
end

--- Ledger date + clock split for crisp tabular alignment (e.g. "23 Dec" / "21:40", "18 Nov '25" for prior years)
function UIFormat.FormatLedgerTimeParts(timestamp)
	if type(timestamp) ~= "number" or timestamp <= 0 then
		return "--", ""
	end
	local t = date("*t", timestamp)
	local nowYear = GetCurrentYear()
	local month = MONTH_ABBR[t.month] or tostring(t.month)
	local datePart
	if t.year ~= nowYear then
		datePart = string.format("%02d %s |cff9c8c6c'%02d|r", t.day, month, t.year % 100)
	else
		datePart = string.format("%02d %s", t.day, month)
	end
	local clockPart = string.format("%02d:%02d", t.hour, t.min)
	return datePart, clockPart
end

function UIFormat.FormatFullTimestamp(timestamp)
	if type(timestamp) ~= "number" or timestamp <= 0 then
		return "--"
	end
	return date("%Y/%m/%d %H:%M:%S (%a)", timestamp)
end

function UIFormat.FormatRelativeAgo(timestamp, now)
	local L = ns.L
	if type(timestamp) ~= "number" or timestamp <= 0 then
		return "--"
	end
	local current = now or (ns.Compat and ns.Compat.GetServerTime()) or time()
	local diff = math.max(0, current - timestamp)
	if diff < 60 then
		return L.UI_TP_AGO_JUST_NOW
	elseif diff < 3600 then
		return string.format(L.UI_TP_AGO_MIN, math.floor(diff / 60))
	elseif diff < 86400 then
		return string.format(L.UI_TP_AGO_HOUR, math.floor(diff / 3600))
	elseif diff < 86400 * 30 then
		return string.format(L.UI_TP_AGO_DAY, math.floor(diff / 86400))
	end
	return string.format(L.UI_TP_AGO_MONTH, math.floor(diff / (86400 * 30)))
end

--- Rounded whole-gold for fast table scanning (~ suffix whenever rounded)
function UIFormat.FormatMoneyRounded(copperTotal, isCOD)
	local absCopper = math.abs(math.floor((copperTotal or 0) + 0.5))
	local codPrefix = isCOD and "|cffff5555[CoD]|r " or ""

	if absCopper == 0 then
		return codPrefix .. "|cff70747e0|r" .. GOLD_ICON_DIM
	end

	local remainder = absCopper % 10000
	local roundedGold = math.floor((absCopper / 10000) + 0.5)
	local tilde = remainder ~= 0 and "|cffb89b62~|r" or ""

	return codPrefix .. "|cfff3e3b5" .. FormatThousands(roundedGold) .. "|r" .. tilde .. GOLD_ICON
end

--- Compact gold for narrow pills/mini-boxes: abbreviates >= 1,000g in thousands (e.g. "1.5k", "250k", "2500k", "9999k")
function UIFormat.FormatMoneyCompact(copperTotal, isCOD)
	local absCopper = math.abs(math.floor((copperTotal or 0) + 0.5))
	local codPrefix = isCOD and "|cffff5555[CoD]|r " or ""

	if absCopper == 0 then
		return codPrefix .. "|cff70747e0|r" .. GOLD_ICON_DIM
	end
	if absCopper < 10000 then
		return UIFormat.FormatMoneyExact(absCopper, isCOD)
	end

	local wholeGold = math.floor(absCopper / 10000)
	if wholeGold >= 100000 then
		local thousands = math.floor(wholeGold / 1000)
		return codPrefix .. "|cfff3e3b5" .. tostring(thousands) .. "k|r" .. GOLD_ICON
	elseif wholeGold >= 1000 then
		local tenths = math.floor(wholeGold / 100)
		local formatted = string.format("%.1f", tenths / 10):gsub("%.0$", "")
		return codPrefix .. "|cfff3e3b5" .. formatted .. "k|r" .. GOLD_ICON
	end

	return UIFormat.FormatMoneyRounded(absCopper, isCOD)
end

--- Exact g/s/c with native coin icons for popout, tooltip, and footer
function UIFormat.FormatMoneyExact(copperTotal, isCOD)
	local absCopper = math.abs(math.floor((copperTotal or 0) + 0.5))
	local codPrefix = isCOD and "|cffff5555[CoD]|r " or ""

	if absCopper == 0 then
		return codPrefix .. "|cff888c960|r" .. COPPER_ICON
	end

	local g = math.floor(absCopper / 10000)
	local s = math.floor((absCopper % 10000) / 100)
	local c = absCopper % 100

	local parts = {}
	if g > 0 then
		parts[#parts + 1] = "|cfff3e3b5" .. FormatThousands(g) .. "|r" .. GOLD_ICON
	end
	if s > 0 or (g > 0 and c > 0) then
		local sText = g > 0 and string.format("%02d", s) or tostring(s)
		parts[#parts + 1] = "|cffcfd4dc" .. sText .. "|r" .. SILVER_ICON
	end
	if c > 0 or (g == 0 and s == 0) then
		local cText = (g > 0 or s > 0) and string.format("%02d", c) or tostring(c)
		parts[#parts + 1] = "|cffd6966b" .. cText .. "|r" .. COPPER_ICON
	end

	return codPrefix .. table.concat(parts, " ")
end

--- Plain-text exact gold for audit proof copy
function UIFormat.FormatMoneyPlain(copperTotal)
	local absCopper = math.abs(math.floor((copperTotal or 0) + 0.5))
	if absCopper == 0 then
		return "0g"
	end
	local g = math.floor(absCopper / 10000)
	local s = math.floor((absCopper % 10000) / 100)
	local c = absCopper % 100
	local parts = {}
	if g > 0 then
		parts[#parts + 1] = FormatThousands(g) .. "g"
	end
	if s > 0 then
		parts[#parts + 1] = tostring(s) .. "s"
	end
	if c > 0 then
		parts[#parts + 1] = tostring(c) .. "c"
	end
	return table.concat(parts, " ")
end

--- Whole-gold plain text for compact alerts (falls back to exact s/c under 1g)
function UIFormat.FormatMoneyWholePlain(copperTotal)
	local absCopper = math.abs(math.floor((copperTotal or 0) + 0.5))
	if absCopper >= 10000 then
		return FormatThousands(math.floor(absCopper / 10000)) .. "g"
	end
	return UIFormat.FormatMoneyPlain(absCopper)
end

--- Renders player name cleanly (no class color) with dimmed -Realm, or muted NPC + [NPC] tag
function UIFormat.FormatEntity(fullName, isSystem, isRestricted)
	local L = ns.L
	if isRestricted then
		return "|cffffaa44" .. L.UI_RESTRICTED_TARGET .. "|r"
	end
	if type(fullName) ~= "string" or fullName == "" then
		return "|cff6c7079--|r"
	end
	if isSystem then
		return "|cffb3aa98" .. fullName .. "|r |cffc7ad78[" .. L.UI_NPC_BADGE .. "]|r"
	end

	local dashIdx = fullName:find("-", 1, true)
	if dashIdx then
		local charName = fullName:sub(1, dashIdx - 1)
		local realmPart = fullName:sub(dashIdx)
		return "|cffeee9df" .. charName .. "|r|cff7f848f" .. realmPart .. "|r"
	end
	return "|cffeee9df" .. fullName .. "|r"
end

function UIFormat.GetTradeReasonText(reason)
	local L = ns.L
	if not reason or reason == "" then
		return nil
	end
	local key = "TRADE_REASON_" .. tostring(reason):upper()
	if rawget(L, key) then
		return L[key]
	end
	return tostring(reason)
end

-- Verified Retail 12.1.7 Blizzard atlases for unified Type / Status badges
local BADGE_ICONS = {
	sent = {
		atlas = "poi-traveldirections-arrow",
		width = 10,
		height = 12,
		rotation = -math.pi / 4, -- up-right
		desaturated = true,
		r = 0.953, g = 0.776, b = 0.412, -- matches |cfff3c669
	},
	received = {
		atlas = "poi-traveldirections-arrow",
		width = 10,
		height = 12,
		rotation = 3 * math.pi / 4, -- down-left
		desaturated = true,
		r = 0.420, g = 0.831, b = 0.902, -- matches |cff6bd4e6
	},
	completed = {
		atlas = "common-icon-checkmark",
		width = 14,
		height = 14,
		rotation = 0,
		desaturated = false,
		r = 1.00, g = 1.00, b = 1.00,
	},
	void = {
		atlas = "common-icon-redx",
		width = 14,
		height = 14,
		rotation = 0,
		desaturated = false,
		r = 1.00, g = 1.00, b = 1.00,
	},
}

function UIFormat.ApplyBadgeIcon(texture, kind)
	if not texture then
		return false
	end
	local spec = BADGE_ICONS[kind]
	if not spec then
		texture:Hide()
		return false
	end
	texture:SetAtlas(spec.atlas, false)
	texture:SetSize(spec.width, spec.height)
	texture:SetRotation(spec.rotation or 0)
	texture:SetDesaturated(spec.desaturated == true)
	texture:SetVertexColor(spec.r, spec.g, spec.b, 1)
	texture:Show()
	return true
end

function UIFormat.FormatTradeStatusBadge(status)
	local L = ns.L
	if status == "completed" then
		return "|cff5de084" .. L.UI_STATUS_DONE .. "|r"
	end
	return "|cffff7c75" .. L.UI_STATUS_VOID .. "|r"
end

function UIFormat.FormatMailDirectionBadge(direction)
	local L = ns.L
	if direction == "sent" then
		return "|cfff3c669" .. L.UI_TYPE_SENT .. "|r"
	end
	return "|cff6bd4e6" .. L.UI_TYPE_RECV .. "|r"
end

function UIFormat.BuildEntryProofText(tab, entry)
	local fullTime = UIFormat.FormatFullTimestamp(entry.timestamp)
	if tab == "mail" then
		local dirLabel = entry.direction == "sent" and "Sent" or "Received"
		local isCOD = (entry.codAmount or 0) > 0
		local goldAmount = isCOD and entry.codAmount or (entry.money or 0)
		local goldStr = (isCOD and "[CoD] " or "") .. UIFormat.FormatMoneyPlain(goldAmount)
		local items = entry.items or {}
		local itemText = ""
		if #items > 0 then
			local parts = {}
			for i = 1, #items do
				local it = items[i]
				local qty = (it.count and it.count > 1) and ("x" .. tostring(it.count)) or ""
				parts[i] = "[" .. (it.name or "Item") .. "]" .. qty
			end
			itemText = " + " .. table.concat(parts, ", ")
		end
		return string.format(
			"[%s] Mail %s (%s -> %s) | Subject: \"%s\" | Gold: %s%s",
			fullTime,
			dirLabel,
			entry.sender or "?",
			entry.receiver or "?",
			entry.subject or "",
			goldStr,
			itemText
		)
	else
		local statusWord = entry.status == "completed" and "Done" or "Void"
		local reasonText = UIFormat.GetTradeReasonText(entry.reason)
		if entry.status ~= "completed" and reasonText then
			statusWord = statusWord .. " (" .. reasonText .. ")"
		end
		local giveItems = ns.Store.GetTradeItemsForDisplay(entry, "give")
		local recvItems = ns.Store.GetTradeItemsForDisplay(entry, "recv")
		local giveStr = UIFormat.FormatMoneyPlain(entry.playerMoney) .. (#giveItems > 0 and string.format(" + %d item(s)", #giveItems) or "")
		local recvStr = UIFormat.FormatMoneyPlain(entry.targetMoney) .. (#recvItems > 0 and string.format(" + %d item(s)", #recvItems) or "")
		local targetLabel = entry.targetRestricted and "Restricted" or (entry.target or "?")
		return string.format(
			"[%s] Trade %s w/ %s (%s) -- Gave: %s | Recv: %s",
			fullTime,
			statusWord,
			targetLabel,
			entry.zone or "",
			giveStr,
			recvStr
		)
	end
end
