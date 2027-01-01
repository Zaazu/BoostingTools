local _, ns = ...

local RealmTooltip = {}
ns.RealmTooltip = RealmTooltip

local Secrets = ns.Secrets

local initialized = false
local libRealmInfo = nil
local realmLabelCache = {}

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

local function FormatRealmLanguage(locale, region, timezone)
	if type(locale) ~= "string" or locale == "" then
		return nil
	end

	local L = ns.L
	if locale == "enUS" or locale == "enGB" then
		if region == "EU" then
			return L.REALM_LANG_ENGLISH .. " (EU)"
		elseif region == "US" and timezone == "AEST" then
			return L.REALM_LANG_ENGLISH .. " (OC)"
		end
		return L.REALM_LANG_ENGLISH .. " (US)"
	elseif locale == "deDE" then
		return L.REALM_LANG_GERMAN .. " (DE)"
	elseif locale == "frFR" then
		return L.REALM_LANG_FRENCH .. " (FR)"
	elseif locale == "esES" then
		return L.REALM_LANG_SPANISH .. " (ES)"
	elseif locale == "esMX" then
		return L.REALM_LANG_SPANISH .. " (MX)"
	elseif locale == "itIT" then
		return L.REALM_LANG_ITALIAN .. " (IT)"
	elseif locale == "ruRU" then
		return L.REALM_LANG_RUSSIAN .. " (RU)"
	elseif locale == "ptBR" then
		return L.REALM_LANG_PORTUGUESE .. " (BR)"
	elseif locale == "ptPT" then
		return L.REALM_LANG_PORTUGUESE .. " (PT)"
	elseif locale == "koKR" then
		return L.REALM_LANG_KOREAN .. " (KR)"
	elseif locale == "zhTW" then
		return L.REALM_LANG_CHINESE .. " (TW)"
	elseif locale == "zhCN" then
		return L.REALM_LANG_CHINESE .. " (CN)"
	end

	return locale
end

local function ResolveRealmLabel(realmName)
	if type(realmName) ~= "string" or realmName == "" then
		return nil
	end

	local cached = realmLabelCache[realmName]
	if cached ~= nil then
		return cached or nil
	end

	local lri = GetLibRealmInfo()
	if not lri or type(lri.GetRealmInfo) ~= "function" then
		return nil
	end

	local ok, _, _, _, _, locale, _, region, timezone = pcall(lri.GetRealmInfo, lri, realmName)
	if not ok or not locale then
		realmLabelCache[realmName] = false
		return nil
	end

	local label = FormatRealmLanguage(locale, region, timezone)
	realmLabelCache[realmName] = label or false
	return label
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
	if not (ns.DB and ns.DB:GetTooltipSettings().showRealmLanguage) then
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

	local label = ResolveRealmLabel(realmName)
	if not label then
		return
	end

	tooltip:AddLine(string.format("|cffffd200%s|r %s", ns.L.TOOLTIP_REALM_LABEL, label), 1, 1, 1)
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
