local _, ns = ...

local MinimapButton = {}
ns.MinimapButton = MinimapButton

local OBJECT_NAME = "BoostingTools"
local ICON_TEXTURE = "Interface\\Icons\\INV_Misc_Coin_02"

local ldbIcon = nil
local registered = false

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
		OnClick = function(_, button)
			if button == "RightButton" then
				if ns.Options and ns.Options.Open then
					ns.Options:Open()
				end
			elseif ns.LogWindow and ns.LogWindow.Toggle then
				ns.LogWindow:Toggle()
			end
		end,
		OnTooltipShow = function(tooltip)
			if not tooltip then
				return
			end
			tooltip:SetText(L.ADDON_NAME, 1, 0.82, 0)
			tooltip:AddLine(string.format(L.COMPARTMENT_COUNTS, ns.Store:GetMailCount(), ns.Store:GetTradeCount()), 0.85, 0.83, 0.78)
			tooltip:AddLine(" ")
			tooltip:AddLine(L.COMPARTMENT_LEFT_CLICK, 0.9, 0.9, 0.9)
			tooltip:AddLine(L.COMPARTMENT_RIGHT_CLICK, 0.9, 0.9, 0.9)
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
