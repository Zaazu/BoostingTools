local _, ns = ...

local CopyDialog = {}
ns.CopyDialog = CopyDialog

local dialogFrame = nil
local currentText = ""

local function CreateCopyDialog()
	if dialogFrame then
		return dialogFrame
	end

	local L = ns.L
	local f = CreateFrame("Frame", "BoostingToolsCopyDialog", UIParent, "DefaultPanelTemplate")
	f:SetSize(640, 420)
	f:SetPoint("CENTER")
	f:SetFrameStrata("DIALOG")
	f:SetMovable(true)
	f:EnableMouse(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f:Hide()

	if f.TitleContainer and f.TitleContainer.TitleText then
		f.TitleContainer.TitleText:SetText(L.UI_COPY_DIALOG_TITLE)
	end

	local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButtonDefaultAnchors")
	f.CloseButton = closeBtn

	local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	subtitle:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -32)
	subtitle:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -32)
	subtitle:SetJustifyH("LEFT")
	subtitle:SetTextColor(0.75, 0.72, 0.66)
	f.Subtitle = subtitle

	local inset = CreateFrame("Frame", nil, f, "InsetFrameTemplate")
	inset:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -52)
	inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 42)
	f.Inset = inset

	local scrollFrame = CreateFrame("ScrollFrame", nil, inset)
	scrollFrame:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -8)
	scrollFrame:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -24, 8)

	local scrollBar = CreateFrame("EventFrame", nil, inset, "MinimalScrollBar")
	scrollBar:SetPoint("TOPLEFT", scrollFrame, "TOPRIGHT", 4, 0)
	scrollBar:SetPoint("BOTTOMLEFT", scrollFrame, "BOTTOMRIGHT", 4, 0)
	ScrollUtil.InitScrollFrameWithScrollBar(scrollFrame, scrollBar)

	local editBox = CreateFrame("EditBox", nil, scrollFrame)
	editBox:SetMultiLine(true)
	editBox:SetAutoFocus(false)
	editBox:SetFontObject("ChatFontNormal")
	editBox:SetWidth(580)
	editBox:SetScript("OnEscapePressed", function()
		f:Hide()
	end)
	editBox:SetScript("OnTextChanged", function(self, userInput)
		if userInput then
			self:SetText(currentText)
			self:HighlightText()
		end
	end)
	scrollFrame:SetScrollChild(editBox)
	f.ScrollFrame = scrollFrame
	f.EditBox = editBox

	local closeAction = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	closeAction:SetSize(110, 24)
	closeAction:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 10)
	closeAction:SetText(L.UI_CLOSE)
	closeAction:SetScript("OnClick", function()
		f:Hide()
	end)

	local selectAllBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	selectAllBtn:SetSize(110, 24)
	selectAllBtn:SetPoint("RIGHT", closeAction, "LEFT", -6, 0)
	selectAllBtn:SetText(L.UI_SELECT_ALL)
	selectAllBtn:SetScript("OnClick", function()
		editBox:SetFocus()
		editBox:HighlightText()
	end)

	if type(UISpecialFrames) == "table" then
		table.insert(UISpecialFrames, "BoostingToolsCopyDialog")
	end

	dialogFrame = f
	return f
end

function CopyDialog:Show(title, subtitleText, text)
	local f = CreateCopyDialog()
	currentText = type(text) == "string" and text or ""

	if f.TitleContainer and f.TitleContainer.TitleText then
		f.TitleContainer.TitleText:SetText(title or ns.L.UI_COPY_DIALOG_TITLE)
	end
	f.Subtitle:SetText(subtitleText or ns.L.UI_COPY_HINT)
	f.EditBox:SetText(currentText)
	f.EditBox:SetCursorPosition(0)
	f:Show()
	f:Raise()
	f.EditBox:SetFocus()
	f.EditBox:HighlightText()
end

function CopyDialog:Hide()
	if dialogFrame then
		dialogFrame:Hide()
	end
end
