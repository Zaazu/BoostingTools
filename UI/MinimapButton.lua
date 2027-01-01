local _, ns = ...

local MinimapButton = {}
ns.MinimapButton = MinimapButton

local OBJECT_NAME = "BoostingTools"
local ICON_TEXTURE = "Interface\\AddOns\\" .. (ns.addonName or "BoostingTools") .. "\\Media\\MinimapIcon.tga"

local ldbIcon = nil
local registered = false

local function AddMenuIconButton(rootDescription, atlas, text, callback, opts)
	local btn = rootDescription:CreateButton(text, callback)
	btn:AddInitializer(function(button)
		local width = (opts and opts.width) or (opts and opts.size) or 14
		local height = (opts and opts.height) or (opts and opts.size) or 14
		local icon = button:AttachTexture()
		icon:SetAtlas(atlas, false)
		icon:SetSize(width, height)
		icon:SetPoint("LEFT", button, "LEFT", 0, 0)
		if opts and opts.r then
			icon:SetVertexColor(opts.r, opts.g, opts.b, opts.a or 1)
		end
		if button.fontString then
			button.fontString:ClearAllPoints()
			button.fontString:SetPoint("LEFT", icon, "RIGHT", 6, 0)
		end
	end)
	return btn
end

local function OpenContextMenu(owner)
	if not (MenuUtil and type(MenuUtil.CreateContextMenu) == "function") then
		if ns.Options and ns.Options.Open then
			ns.Options:Open()
		end
		return
	end

	if GameTooltip then
		GameTooltip:Hide()
	end

	local L = ns.L
	local mailCount = ns.Store and ns.Store:GetMailCount() or 0
	local tradeCount = ns.Store and ns.Store:GetTradeCount() or 0

	MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
		rootDescription:CreateTitle(L.ADDON_NAME)

		AddMenuIconButton(
			rootDescription,
			"uitools-icon-refresh",
			string.format("%s |cff8a8e98(%d)|r", L.UI_TAB_TRADE, tradeCount),
			function()
				if ns.LogWindow and ns.LogWindow.Show then
					ns.LogWindow:Show("trade")
				end
			end,
			{ size = 14 }
		)

		AddMenuIconButton(
			rootDescription,
			"ui-hud-minimap-mail-up",
			string.format("%s |cff8a8e98(%d)|r", L.UI_TAB_MAIL, mailCount),
			function()
				if ns.LogWindow and ns.LogWindow.Show then
					ns.LogWindow:Show("mail")
				end
			end,
			{ width = 16, height = 12 }
		)

		rootDescription:CreateDivider()
		rootDescription:CreateTitle(L.MINIMAP_MENU_OVERLAY)

		rootDescription:CreateCheckbox(
			L.MINIMAP_MENU_SHOW_OVERLAY,
			function()
				return ns.DB:GetCharInfoSettings().enabled == true
			end,
			function()
				if ns.CharInfoOverlay and ns.CharInfoOverlay.Toggle then
					ns.CharInfoOverlay:Toggle(false)
				end
			end
		)

		rootDescription:CreateCheckbox(
			L.MINIMAP_MENU_LOCK_OVERLAY,
			function()
				return ns.DB:GetCharInfoSettings().locked == true
			end,
			function()
				if ns.CharInfoOverlay and ns.CharInfoOverlay.ToggleLocked then
					ns.CharInfoOverlay:ToggleLocked(false)
				end
			end
		)

		AddMenuIconButton(
			rootDescription,
			"UI-RefreshButton",
			L.MINIMAP_MENU_RESET_OVERLAY,
			function()
				if ns.CharInfoOverlay and ns.CharInfoOverlay.ResetGeometry then
					ns.CharInfoOverlay:ResetGeometry(true)
				end
			end,
			{ size = 14, r = 0.92, g = 0.85, b = 0.65 }
		)

		rootDescription:CreateDivider()

		AddMenuIconButton(
			rootDescription,
			"questlog-icon-setting",
			L.UI_ACTION_OPEN_SETTINGS,
			function()
				if ns.Options and ns.Options.Open then
					ns.Options:Open()
				end
			end,
			{ size = 14 }
		)

		if ns.Migration and type(ns.Migration.HasLegacyBackup) == "function" and ns.Migration:HasLegacyBackup() then
			AddMenuIconButton(
				rootDescription,
				"common-icon-delete",
				"|cffff7c75" .. L.OPTIONS_CLEAR_V1_BACKUP_BUTTON .. "|r",
				function()
					if ns.Options and ns.Options.RequestClearLegacyBackup then
						ns.Options:RequestClearLegacyBackup()
					end
				end,
				{ size = 14, r = 1.0, g = 0.48, b = 0.45 }
			)
		end
	end)
end

function MinimapButton:Initialize()
	if registered then
		return
	end

	if type(LibStub) ~= "table" then
		return
	end

	local ldb = LibStub("LibDataBroker-1.1", true)
	local icon = LibStub("LibDBIcon-1.0", true)
	if not ldb or not icon then
		return
	end

	local L = ns.L
	local minimapDB = ns.DB:GetMinimapSettings()

	local dataObject = ldb:GetDataObjectByName(OBJECT_NAME) or ldb:NewDataObject(OBJECT_NAME, {
		type = "launcher",
		text = L.ADDON_NAME,
		icon = ICON_TEXTURE,
		OnClick = function(clickedFrame, button)
			if button == "RightButton" then
				OpenContextMenu(clickedFrame)
			elseif ns.LogWindow and ns.LogWindow.Toggle then
				ns.LogWindow:Toggle()
			end
		end,
		OnTooltipShow = function(tooltip)
			if not tooltip then
				return
			end
			tooltip:SetText(L.ADDON_NAME, 1, 0.82, 0)
			tooltip:AddLine(string.format(L.COMPARTMENT_COUNTS, ns.Store:GetTradeCount(), ns.Store:GetMailCount()), 0.85, 0.83, 0.78)
			tooltip:AddLine(" ")
			tooltip:AddLine(L.COMPARTMENT_LEFT_CLICK, 0.9, 0.9, 0.9)
			tooltip:AddLine(L.MINIMAP_RIGHT_CLICK, 0.9, 0.9, 0.9)
			tooltip:AddLine(L.MINIMAP_DRAG_HINT, 0.65, 0.67, 0.72)
		end,
	})

	icon:Register(OBJECT_NAME, dataObject, minimapDB)
	ldbIcon = icon
	registered = true
end

function MinimapButton:IsShown()
	return not ns.DB:GetMinimapSettings().hide
end

function MinimapButton:SetShown(shown)
	local minimapDB = ns.DB:GetMinimapSettings()
	minimapDB.hide = not shown

	if ldbIcon and registered then
		if shown then
			ldbIcon:Show(OBJECT_NAME)
		else
			ldbIcon:Hide(OBJECT_NAME)
		end
	end

	ns.Events:Trigger("SETTINGS_CHANGED", "minimap.hide", minimapDB.hide)
end

function MinimapButton:Toggle()
	local show = not self:IsShown()
	self:SetShown(show)
	ns.Print(show and ns.L.MINIMAP_SHOWN_MSG or ns.L.MINIMAP_HIDDEN_MSG)
end
