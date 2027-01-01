local _, ns = ...

-- Realm flag icons in Media/Flags/ are converted from flag-icons (https://flagicons.lipis.dev/, MIT License).

local RealmTooltip = {}
ns.RealmTooltip = RealmTooltip

local Secrets = ns.Secrets

local initialized = false
local libRealmInfo = nil
local realmInfoCache = {}

local function GetLibRealmInfo()
	if libRealmInfo ~= nil then
		return libRealmInfo or nil
	end
	if type(LibStub) == "table" then
		libRealmInfo = LibStub("LibRealmInfo", true) or false
	else
		libRealmInfo = false
	end
	return libRealmInfo or nil
end

local function BuildFlagMarkup(flagCode)
	if type(flagCode) ~= "string" or flagCode == "" then
		return nil
	end
	local addonFolder = ns.addonName or "BoostingTools"
	local texturePath = "Interface\\AddOns\\" .. addonFolder .. "\\Media\\Flags\\" .. flagCode .. ".tga"
	return "|T" .. texturePath .. ":12:16:0:0:64:64:0:64:8:56|t"
end

local function ResolveLocaleParts(locale, region, timezone)
	if type(locale) ~= "string" or locale == "" then
		return nil, nil, nil
	end

	local L = ns.L
	if locale == "enUS" or locale == "enGB" then
		if region == "EU" then
			return L.REALM_LANG_ENGLISH, "EU", "GB"
		elseif region == "US" and timezone == "AEST" then
			return L.REALM_LANG_ENGLISH, "OC", "AU"
		else
			return L.REALM_LANG_ENGLISH, "US", "US"
		end
	elseif locale == "deDE" then
		return L.REALM_LANG_GERMAN, "DE", "DE"
	elseif locale == "frFR" then
		return L.REALM_LANG_FRENCH, "FR", "FR"
	elseif locale == "esES" then
		return L.REALM_LANG_SPANISH, "ES", "ES"
	elseif locale == "esMX" then
		return L.REALM_LANG_SPANISH, "MX", "MX"
	elseif locale == "itIT" then
		return L.REALM_LANG_ITALIAN, "IT", "IT"
	elseif locale == "ruRU" then
		return L.REALM_LANG_RUSSIAN, "RU", "RU"
	elseif locale == "ptBR" then
		return L.REALM_LANG_PORTUGUESE, "BR", "BR"
	elseif locale == "ptPT" then
		return L.REALM_LANG_PORTUGUESE, "PT", nil
	elseif locale == "koKR" then
		return L.REALM_LANG_KOREAN, "KR", "KR"
	elseif locale == "zhTW" then
		return L.REALM_LANG_CHINESE, "TW", "TW"
	elseif locale == "zhCN" then
		return L.REALM_LANG_CHINESE, "CN", "CN"
	end

	return locale, nil, nil
end

local function FormatRealmLanguage(info, settings)
	if type(info) ~= "table" then
		return nil
	end

	local languageName, regionCode, flagCode = ResolveLocaleParts(info.locale, info.region, info.timezone)
	local showFlag = settings.showFlag ~= false
	local showLanguage = settings.showLanguage ~= false
	local showRegionCode = settings.showRegionCode ~= false

	local parts = {}
	if showFlag and flagCode then
		local flag = BuildFlagMarkup(flagCode)
		if flag then
			parts[#parts + 1] = flag
		end
	end

	if showLanguage and languageName then
		if showRegionCode and regionCode then
			parts[#parts + 1] = languageName .. " (" .. regionCode .. ")"
		else
			parts[#parts + 1] = languageName
		end
	elseif showRegionCode and regionCode then
		parts[#parts + 1] = regionCode
	end

	if #parts == 0 then
		return nil
	end
	return table.concat(parts, " ")
end

local function ResolveRealmInfo(realmName)
	if type(realmName) ~= "string" or realmName == "" then
		return nil
	end

	local cached = realmInfoCache[realmName]
	if cached ~= nil then
		return cached or nil
	end

	local lri = GetLibRealmInfo()
	if not lri or type(lri.GetRealmInfo) ~= "function" then
		return nil
	end

	local ok, _, _, _, _, locale, _, region, timezone = pcall(lri.GetRealmInfo, lri, realmName)
	if not ok or not locale then
		realmInfoCache[realmName] = false
		return nil
	end

	local info = {
		locale = locale,
		region = region,
		timezone = timezone,
	}
	realmInfoCache[realmName] = info
	return info
end

local function GetOwnRealmName()
	if type(GetRealmName) == "function" then
		local own = Secrets.SafeString(GetRealmName(), nil)
		if own then
			return own
		end
	end
	if type(GetNormalizedRealmName) == "function" then
		return Secrets.SafeString(GetNormalizedRealmName(), nil)
	end
	return nil
end

local function ExtractUnitRealm(unit, data)
	if type(UnitFullName) == "function" then
		local name, unitRealm = UnitFullName(unit)
		if Secrets.CanAccess(name) and Secrets.CanAccess(unitRealm) then
			if type(unitRealm) == "string" and unitRealm ~= "" then
				return unitRealm
			elseif type(name) == "string" and name ~= "" then
				return GetOwnRealmName()
			end
		end
	end

	local guid = (data and Secrets.SafeString(data.guid, nil))
		or (type(UnitGUID) == "function" and Secrets.SafeString(UnitGUID(unit), nil))
	if guid and guid:match("^Player%-") and type(GetPlayerInfoByGUID) == "function" then
		local _, _, _, _, _, guidName, guidRealm = GetPlayerInfoByGUID(guid)
		if Secrets.CanAccess(guidName) and Secrets.CanAccess(guidRealm) then
			if type(guidRealm) == "string" and guidRealm ~= "" then
				return guidRealm
			elseif type(guidName) == "string" and guidName ~= "" then
				return GetOwnRealmName()
			end
		end
	end

	return nil
end

local function OnUnitTooltipPostCall(tooltip, data)
	if tooltip ~= GameTooltip then
		return
	end
	if tooltip.IsForbidden and tooltip:IsForbidden() then
		return
	end
	local settings = ns.DB and ns.DB:GetTooltipSettings()
	if not (settings and settings.showRealmLanguage) then
		return
	end
	if not (settings.showFlag or settings.showLanguage or settings.showRegionCode) then
		return
	end

	if type(tooltip.GetUnit) ~= "function" then
		return
	end
	local _, unit = tooltip:GetUnit()
	if not unit or not Secrets.CanAccess(unit) or type(unit) ~= "string" then
		return
	end
	if type(UnitIsPlayer) ~= "function" or not Secrets.SafeBoolean(UnitIsPlayer(unit), false) then
		return
	end

	local realmName = ExtractUnitRealm(unit, data)
	if not realmName then
		return
	end

	local info = ResolveRealmInfo(realmName)
	if not info then
		return
	end

	local label = FormatRealmLanguage(info, settings)
	if not label then
		return
	end

	tooltip:AddLine(label, 1, 1, 1)
end

function RealmTooltip:Initialize()
	if initialized then
		return
	end

	if TooltipDataProcessor
		and type(TooltipDataProcessor.AddTooltipPostCall) == "function"
		and Enum
		and Enum.TooltipDataType
		and Enum.TooltipDataType.Unit
	then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnUnitTooltipPostCall)
		initialized = true
	end
end
