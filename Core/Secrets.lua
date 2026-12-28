local _, ns = ...

local Secrets = {}
ns.Secrets = Secrets

local hasIsSecretValue = type(issecretvalue) == "function"
local hasCanAccessValue = type(canaccessvalue) == "function"
local hasCanAccessAllValues = type(canaccessallvalues) == "function"

--- Returns true when the value is nil or safely readable by addon Lua in this context.
function Secrets.CanAccess(value)
	if value == nil then
		return true
	end
	if hasIsSecretValue and issecretvalue(value) then
		return false
	end
	if hasCanAccessValue and not canaccessvalue(value) then
		return false
	end
	return true
end

--- Returns true when every supplied argument is safely readable by addon Lua.
function Secrets.CanAccessAll(...)
	local count = select("#", ...)
	if count == 0 then
		return true
	end
	if hasCanAccessAllValues and not canaccessallvalues(...) then
		return false
	end
	if hasIsSecretValue then
		for i = 1, count do
			local value = select(i, ...)
			if value ~= nil and issecretvalue(value) then
				return false
			end
		end
	end
	return true
end

function Secrets.SafeString(value, fallback)
	if not Secrets.CanAccess(value) then
		return fallback
	end
	if type(value) == "string" and value ~= "" then
		return value
	end
	return fallback
end

function Secrets.SafeNumber(value, fallback)
	if not Secrets.CanAccess(value) then
		return fallback
	end
	if type(value) == "number" then
		return value
	end
	return fallback
end

function Secrets.SafeBoolean(value, fallback)
	if not Secrets.CanAccess(value) then
		return fallback
	end
	if type(value) == "boolean" then
		return value
	end
	return fallback
end

function Secrets.IsInCombatLockdown()
	return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

function Secrets.IsRestrictionActive(restrictionType)
	if not (C_RestrictedActions and type(C_RestrictedActions.IsAddOnRestrictionActive) == "function") then
		return false
	end
	if restrictionType == nil then
		return false
	end
	return C_RestrictedActions.IsAddOnRestrictionActive(restrictionType) == true
end
