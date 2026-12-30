local _, ns = ...

local CharInfoOverlay = {}
ns.CharInfoOverlay = CharInfoOverlay

local Secrets = ns.Secrets

local MIN_WIDTH = 80
local MIN_HEIGHT = 32
local MAX_WIDTH = 1600
local MAX_HEIGHT = 600
local DEFAULT_WIDTH = 260
local DEFAULT_HEIGHT = 84
local DEFAULT_POINT = "TOP"
local DEFAULT_X = 0
local DEFAULT_Y = -24

local MIN_FONT_SIZE = 7
local MAX_FONT_SIZE = 120

local overlayFrame = nil
local eventFrame = nil
local baseFontPath = nil
local lastFitW = 0
local lastFitH = 0
local lastFitName = ""
local lastFitRealm = ""

local function GetSettings()
	return ns.DB:GetCharInfoSettings()
end

local function GetBaseFontPath()
	if baseFontPath then
		return baseFontPath
	end
	if GameFontNormalHuge and type(GameFontNormalHuge.GetFont) == "function" then
		local path = GameFontNormalHuge:GetFont()
		if type(path) == "string" and path ~= "" then
			baseFontPath = path
			return baseFontPath
		end
	end
	baseFontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
	return baseFontPath
end

local function GetDisplayIdentity()
	local name = type(UnitName) == "function" and Secrets.SafeString(UnitName("player"), "") or ""
	local realm = type(GetRealmName) == "function" and Secrets.SafeString(GetRealmName(), "") or ""
	if realm == "" and type(GetNormalizedRealmName) == "function" then
		realm = Secrets.SafeString(GetNormalizedRealmName(), "")
	end
	return name, realm
end

local function MeasureFontStringWidth(fs)
	if type(fs.GetUnboundedStringWidth) == "function" then
		return fs:GetUnboundedStringWidth() or 0
	end
	return fs:GetStringWidth() or 0
end

local function ApplyFontWithOutline(fs, size)
	local fontSize = math.max(MIN_FONT_SIZE, math.min(MAX_FONT_SIZE, math.floor(size + 0.5)))
	local flags = fontSize >= 14 and "THICKOUTLINE" or "OUTLINE"
	fs:SetFont(GetBaseFontPath(), fontSize, flags)
	if fontSize >= 22 then
		fs:SetShadowOffset(2, -2)
	else
		fs:SetShadowOffset(1, -1)
	end
	return fontSize
end

local function FitTextToBounds(frame, width, height, force)
	if not frame or not frame.NameText or not frame.RealmText then
		return
	end

	local w = math.floor((width or frame:GetWidth() or DEFAULT_WIDTH) + 0.5)
	local h = math.floor((height or frame:GetHeight() or DEFAULT_HEIGHT) + 0.5)
	if w <= 0 or h <= 0 then
		return
	end

	local charName, realmName = GetDisplayIdentity()
	if not force and w == lastFitW and h == lastFitH and charName == lastFitName and realmName == lastFitRealm then
		return
	end

	lastFitW = w
	lastFitH = h
	lastFitName = charName
	lastFitRealm = realmName

	local nameFS = frame.NameText
	local realmFS = frame.RealmText
	local hasRealm = realmName ~= ""

	local padX = math.max(6, math.min(20, math.floor(w * 0.06)))
	local padY = math.max(4, math.min(18, math.floor(h * 0.08)))
	local innerW = math.max(20, w - padX * 2)
	local innerH = math.max(16, h - padY * 2)

	local nameSize = hasRealm and (innerH * 0.54) or (innerH * 0.78)
	nameSize = math.max(MIN_FONT_SIZE, math.min(MAX_FONT_SIZE, nameSize))
	local realmSize = hasRealm and math.max(MIN_FONT_SIZE, nameSize * 0.54) or MIN_FONT_SIZE

	nameSize = ApplyFontWithOutline(nameFS, nameSize)
	if hasRealm then
		realmSize = ApplyFontWithOutline(realmFS, realmSize)
	end

	nameFS:SetWidth(0)
	realmFS:SetWidth(0)
	nameFS:SetText(charName)
	realmFS:SetText(realmName)
	realmFS:SetShown(hasRealm)

	-- Pass 1 & 2: fit both lines cleanly inside innerW and innerH
	for pass = 1, 2 do
		if pass > 1 then
			nameSize = ApplyFontWithOutline(nameFS, nameSize)
			if hasRealm then
				realmSize = ApplyFontWithOutline(realmFS, realmSize)
			end
		end

		local nameW = MeasureFontStringWidth(nameFS)
		local realmW = hasRealm and MeasureFontStringWidth(realmFS) or 0
		local maxW = math.max(nameW, realmW)

		local nameH = math.max(nameSize, nameFS:GetStringHeight() or nameSize)
		local realmH = hasRealm and math.max(realmSize, realmFS:GetStringHeight() or realmSize) or 0
		local gap = hasRealm and math.max(1, math.floor(nameSize * 0.08)) or 0
		local totalH = nameH + gap + realmH

		local scaleW = (maxW > innerW and maxW > 0) and (innerW / maxW) or 1
		local scaleH = (totalH > innerH and totalH > 0) and (innerH / totalH) or 1
		local scale = math.min(scaleW, scaleH)

		if scale < 0.99 then
			nameSize = math.max(MIN_FONT_SIZE, math.floor(nameSize * scale * 0.97))
			realmSize = math.max(MIN_FONT_SIZE, math.floor(realmSize * scale * 0.97))
		else
			break
		end
	end

	-- Final placement centered cleanly inside the frame
	local finalNameH = math.max(nameSize, nameFS:GetStringHeight() or nameSize)
	if hasRealm then
		local finalRealmH = math.max(realmSize, realmFS:GetStringHeight() or realmSize)
		local gap = math.max(1, math.floor(nameSize * 0.08))
		local totalH = finalNameH + gap + finalRealmH
		nameFS:ClearAllPoints()
		nameFS:SetPoint("TOP", frame, "CENTER", 0, totalH * 0.5)
		realmFS:ClearAllPoints()
		realmFS:SetPoint("TOP", nameFS, "BOTTOM", 0, -gap)
	else
		nameFS:ClearAllPoints()
		nameFS:SetPoint("CENTER", frame, "CENTER", 0, 0)
	end
end

local function SaveGeometry(frame)
	if not frame then
		return
	end
	local s = GetSettings()
	s.width = math.floor(frame:GetWidth() + 0.5)
	s.height = math.floor(frame:GetHeight() + 0.5)
	local point, _, relPoint, x, y = frame:GetPoint(1)
	if point then
		s.point = point
		s.relPoint = relPoint or point
		s.x = math.floor((x or 0) + 0.5)
		s.y = math.floor((y or 0) + 0.5)
	end
end

local function ApplyLockVisuals(frame)
	if not frame then
		return
	end
	local s = GetSettings()
	local locked = s.locked == true

	if locked then
		frame:SetBackdropColor(0, 0, 0, 0)
		frame:SetBackdropBorderColor(0, 0, 0, 0)
		frame:EnableMouse(false)
		frame.ResizeBtn:Hide()
		if GameTooltip and GameTooltip:IsOwned(frame) then
			GameTooltip:Hide()
		end
	else
		frame:SetBackdropColor(0.06, 0.07, 0.10, 0.72)
		frame:SetBackdropBorderColor(0.65, 0.53, 0.30, 0.95)
		frame:EnableMouse(true)
		frame.ResizeBtn:Show()
	end
end

local function CreateOverlayFrame()
	if overlayFrame then
		return overlayFrame
	end

	local L = ns.L
	local s = GetSettings()

	local f = CreateFrame("Frame", "BoostingToolsCharInfoOverlay", UIParent, "BackdropTemplate")
	local initW = math.max(MIN_WIDTH, math.min(MAX_WIDTH, s.width or DEFAULT_WIDTH))
	local initH = math.max(MIN_HEIGHT, math.min(MAX_HEIGHT, s.height or DEFAULT_HEIGHT))
	f:SetSize(initW, initH)
	f:SetPoint(s.point or DEFAULT_POINT, UIParent, s.relPoint or s.point or DEFAULT_POINT, s.x or DEFAULT_X, s.y or DEFAULT_Y)
	f:SetFrameStrata("MEDIUM")
	f:SetMovable(true)
	f:SetResizable(true)
	f:SetClampedToScreen(true)
	f:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 12,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	f:RegisterForDrag("LeftButton")

	local nameText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	nameText:SetJustifyH("CENTER")
	nameText:SetJustifyV("MIDDLE")
	nameText:SetWordWrap(false)
	nameText:SetTextColor(1.0, 0.98, 0.92, 1)
	nameText:SetShadowColor(0, 0, 0, 0.95)
	f.NameText = nameText

	local realmText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	realmText:SetJustifyH("CENTER")
	realmText:SetJustifyV("MIDDLE")
	realmText:SetWordWrap(false)
	realmText:SetTextColor(0.86, 0.78, 0.56, 1)
	realmText:SetShadowColor(0, 0, 0, 0.95)
	f.RealmText = realmText

	local resizeBtn = CreateFrame("Button", nil, f, "PanelResizeButtonTemplate")
	resizeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
	resizeBtn:Init(f, MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
	resizeBtn:SetScript("OnDoubleClick", function()
		CharInfoOverlay:ResetGeometry(true)
	end)
	resizeBtn:HookScript("OnMouseUp", function()
		SaveGeometry(f)
		FitTextToBounds(f, f:GetWidth(), f:GetHeight(), true)
	end)
	f.ResizeBtn = resizeBtn

	f:SetScript("OnDragStart", function(self)
		if GetSettings().locked then
			return
		end
		if GameTooltip and GameTooltip:IsOwned(self) then
			GameTooltip:Hide()
		end
		self:StartMoving()
	end)

	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		SaveGeometry(self)
	end)

	f:SetScript("OnMouseUp", function(_, button)
		if button == "RightButton" and not GetSettings().locked then
			CharInfoOverlay:SetLocked(true, true)
		end
	end)

	f:SetScript("OnEnter", function(self)
		if GetSettings().locked or not GameTooltip then
			return
		end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UI_CHAR_INFO_TOOLTIP_TITLE, 1, 0.82, 0)
		GameTooltip:AddLine(L.UI_CHAR_INFO_TOOLTIP_DRAG, 0.9, 0.9, 0.9)
		GameTooltip:AddLine(L.UI_CHAR_INFO_TOOLTIP_RESIZE, 0.9, 0.9, 0.9)
		GameTooltip:AddLine(L.UI_CHAR_INFO_TOOLTIP_LOCK, 0.9, 0.9, 0.9)
		GameTooltip:Show()
	end)

	f:SetScript("OnLeave", function()
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)

	f:HookScript("OnSizeChanged", function(self, w, h)
		FitTextToBounds(self, w, h, false)
	end)

	f:SetScript("OnShow", function(self)
		ApplyLockVisuals(self)
		FitTextToBounds(self, self:GetWidth(), self:GetHeight(), true)
	end)

	f:Hide()
	overlayFrame = f
	return f
end

function CharInfoOverlay:Refresh()
	local s = GetSettings()
	if not s.enabled then
		if overlayFrame then
			overlayFrame:Hide()
		end
		return
	end

	local f = CreateOverlayFrame()
	ApplyLockVisuals(f)
	f:Show()
	FitTextToBounds(f, f:GetWidth(), f:GetHeight(), true)
end

function CharInfoOverlay:SetEnabled(enabled, announce)
	local s = GetSettings()
	s.enabled = enabled == true
	self:Refresh()
	ns.Events:Trigger("SETTINGS_CHANGED", "charInfo.enabled", s.enabled)
	if announce then
		ns.Print(s.enabled and ns.L.UI_CHAR_INFO_SHOWN_MSG or ns.L.UI_CHAR_INFO_HIDDEN_MSG)
	end
end

function CharInfoOverlay:Toggle(announce)
	local s = GetSettings()
	self:SetEnabled(not s.enabled, announce)
end

function CharInfoOverlay:SetLocked(locked, announce)
	local s = GetSettings()
	s.locked = locked == true
	if overlayFrame then
		ApplyLockVisuals(overlayFrame)
	end
	ns.Events:Trigger("SETTINGS_CHANGED", "charInfo.locked", s.locked)
	if announce then
		ns.Print(s.locked and ns.L.UI_CHAR_INFO_LOCKED_MSG or ns.L.UI_CHAR_INFO_UNLOCKED_MSG)
	end
end

function CharInfoOverlay:ToggleLocked(announce)
	local s = GetSettings()
	self:SetLocked(not s.locked, announce)
end

function CharInfoOverlay:ResetGeometry(announce)
	local s = GetSettings()
	s.width = DEFAULT_WIDTH
	s.height = DEFAULT_HEIGHT
	s.point = DEFAULT_POINT
	s.relPoint = DEFAULT_POINT
	s.x = DEFAULT_X
	s.y = DEFAULT_Y

	if overlayFrame then
		overlayFrame:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)
		overlayFrame:ClearAllPoints()
		overlayFrame:SetPoint(DEFAULT_POINT, UIParent, DEFAULT_POINT, DEFAULT_X, DEFAULT_Y)
		FitTextToBounds(overlayFrame, DEFAULT_WIDTH, DEFAULT_HEIGHT, true)
	end

	if announce then
		ns.Print(ns.L.UI_CHAR_INFO_RESET_MSG)
	end
end

function CharInfoOverlay:Initialize()
	if eventFrame then
		return
	end

	eventFrame = CreateFrame("Frame")
	eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
	eventFrame:SetScript("OnEvent", function()
		if GetSettings().enabled then
			CharInfoOverlay:Refresh()
		end
	end)

	if GetSettings().enabled then
		self:Refresh()
	end
end
