local addonName, ns = ...

ns.addonName = addonName

local Events = {}
local listeners = {}

function Events:Register(eventName, callback, owner)
	if type(eventName) ~= "string" or type(callback) ~= "function" then
		return
	end

	local bucket = listeners[eventName]
	if not bucket then
		bucket = {}
		listeners[eventName] = bucket
	end

	for i = 1, #bucket do
		if bucket[i].callback == callback and bucket[i].owner == owner then
			return
		end
	end

	bucket[#bucket + 1] = {
		callback = callback,
		owner = owner,
	}
end

function Events:Unregister(eventName, callback, owner)
	local bucket = listeners[eventName]
	if not bucket then
		return
	end

	for i = #bucket, 1, -1 do
		local entry = bucket[i]
		if entry.callback == callback and (owner == nil or entry.owner == owner) then
			table.remove(bucket, i)
		end
	end
end

function Events:Trigger(eventName, ...)
	local bucket = listeners[eventName]
	if not bucket or #bucket == 0 then
		return
	end

	local snapshot = {}
	for i = 1, #bucket do
		snapshot[i] = bucket[i]
	end

	for i = 1, #snapshot do
		local entry = snapshot[i]
		if entry.owner ~= nil then
			entry.callback(entry.owner, ...)
		else
			entry.callback(...)
		end
	end
end

ns.Events = Events

function ns.Print(message)
	local L = ns.L
	local prefix = (L and L.CHAT_PREFIX) or "|cff33ccffBoosting Tools:|r"
	print(prefix .. " " .. tostring(message))
end

local lifecycleFrame = CreateFrame("Frame")
lifecycleFrame:RegisterEvent("ADDON_LOADED")
lifecycleFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
lifecycleFrame:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 ~= addonName then
			return
		end

		self:UnregisterEvent("ADDON_LOADED")

		if ns.Compat and ns.Compat.RefreshPlayerIdentity then
			ns.Compat:RefreshPlayerIdentity()
		end

		if ns.DB and ns.DB.Initialize then
			ns.DB:Initialize()
		end

		if ns.Migration and ns.Migration.RunIfNeeded then
			ns.Migration:RunIfNeeded()
		end

		if ns.Store and ns.Store.Initialize then
			ns.Store:Initialize()
		end

		if ns.TradeLogger and ns.TradeLogger.Initialize then
			ns.TradeLogger:Initialize()
		end

		if ns.MailLogger and ns.MailLogger.Initialize then
			ns.MailLogger:Initialize()
		end

		if ns.RealmTooltip and ns.RealmTooltip.Initialize then
			ns.RealmTooltip:Initialize()
		end

		if ns.LogWindow and ns.LogWindow.Initialize then
			ns.LogWindow:Initialize()
		end

		if ns.TradePanel and ns.TradePanel.Initialize then
			ns.TradePanel:Initialize()
		end

		if ns.CharInfoOverlay and ns.CharInfoOverlay.Initialize then
			ns.CharInfoOverlay:Initialize()
		end

		if ns.MinimapButton and ns.MinimapButton.Initialize then
			ns.MinimapButton:Initialize()
		end

		if ns.Options and ns.Options.Initialize then
			ns.Options:Initialize()
		end

		ns.Events:Trigger("ADDON_READY")
	elseif event == "PLAYER_ENTERING_WORLD" then
		if ns.Compat and ns.Compat.RefreshPlayerIdentity then
			ns.Compat:RefreshPlayerIdentity()
		end
	end
end)
