local _, ns = ...

local CopyDialog = {}
ns.CopyDialog = CopyDialog

local LARGE_BYTE_THRESHOLD = 12000
local LARGE_LINE_THRESHOLD = 120
local PREVIEW_MAX_LINES = 60
local EDIT_WIDTH = 580

local dialogFrame = nil
local currentText = ""
local activeCopyBox = nil
local showGeneration = 0
local pendingClose = false

local function CountLinesAndBuildPreview(text, maxLines)
	local totalLines = 1
	local previewLines = {}
	local startPos = 1
	local textLen = #text

	while startPos <= textLen do
		local nlPos = text:find("\n", startPos, true)
		local lineEnd = nlPos and (nlPos - 1) or textLen
		if #previewLines < maxLines then
			local line = text:sub(startPos, lineEnd)
			if #line > 180 then
				line = line:sub(1, 177) .. "..."
			end
			previewLines[#previewLines + 1] = line
		end
		if not nlPos then
			break
		end
		totalLines = totalLines + 1
		startPos = nlPos + 1
	end

	return totalLines, table.concat(previewLines, "\n")
end

local function SetPreviewHighlighted(dialog, highlighted)
	if not dialog or not dialog.PreviewHolder then
		return
	end
	if highlighted and dialog.PreviewHolder:IsShown() then
		dialog.PreviewHolder.HighlightBg:Show()
		dialog.PreviewHolder.Text:SetTextColor(1, 1, 1)
	else
		dialog.PreviewHolder.HighlightBg:Hide()
		dialog.PreviewHolder.Text:SetTextColor(0.86, 0.84, 0.79)
	end
end

local function FocusAndSelectAll()
	if activeCopyBox then
		activeCopyBox:SetFocus()
		activeCopyBox:HighlightText()
		if dialogFrame and activeCopyBox == dialogFrame.HiddenCopyBox then
			SetPreviewHighlighted(dialogFrame, true)
		end
	end
end

local function ConfigureCopyBox(box, dialog)
	box:SetMultiLine(true)
	box:SetAutoFocus(false)
	box:SetMaxBytes(0)
	box:SetMaxLetters(0)
	box:SetFontObject("ChatFontNormal")
	box:SetScript("OnEscapePressed", function()
		dialog:Hide()
	end)
	box:SetScript("OnTextChanged", function(self, userInput)
		if userInput then
			self:SetText(currentText)
			self:HighlightText()
		end
	end)
	box:SetScript("OnKeyDown", function(_, key)
		if key == "C" and (IsControlKeyDown() or (type(IsMetaKeyDown) == "function" and IsMetaKeyDown())) then
			if pendingClose then
				return
			end
			pendingClose = true
			local gen = showGeneration
			if ns.UIFormat and ns.UIFormat.PlaySound then
				ns.UIFormat.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
			end
			dialog.Subtitle:SetText(ns.L.UI_COPY_COPIED)
			local function FinishAutoClose()
				if gen ~= showGeneration or not dialog:IsShown() then
					return
				end
				dialog:Hide()
				if ns.LogWindow and type(ns.LogWindow.ShowToast) == "function" then
					ns.LogWindow:ShowToast(ns.L.UI_COPY_COPIED)
				end
			end
			-- Defer one tick so WoW's native EditBox clipboard write completes before OnHide clears focus/text.
			if C_Timer and type(C_Timer.After) == "function" then
				C_Timer.After(0.05, FinishAutoClose)
			else
				FinishAutoClose()
			end
		end
	end)
end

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
	subtitle:SetWordWrap(false)
	subtitle:SetTextColor(0.85, 0.78, 0.58)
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

	local scrollContent = CreateFrame("Frame", nil, scrollFrame)
	scrollContent:SetSize(EDIT_WIDTH, 300)
	scrollFrame:SetScrollChild(scrollContent)
	f.ScrollFrame = scrollFrame
	f.ScrollContent = scrollContent

	-- Visible EditBox for small/normal exports (Copy Proof & small filtered tables)
	local editBox = CreateFrame("EditBox", nil, scrollContent)
	editBox:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 0, 0)
	editBox:SetWidth(EDIT_WIDTH)
	ConfigureCopyBox(editBox, f)
	f.EditBox = editBox

	-- Off-screen clipped carrier EditBox for large exports (keeps full Ctrl+C clipboard copy
	-- while preventing WoW's EditBox highlight quads and glyph buffer from bleeding onto screen)
	local hiddenCarrier = CreateFrame("Frame", nil, f)
	hiddenCarrier:SetSize(1, 1)
	hiddenCarrier:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", -2000, -2000)
	hiddenCarrier:SetClipsChildren(true)

	local hiddenCopyBox = CreateFrame("EditBox", nil, hiddenCarrier)
	hiddenCopyBox:SetPoint("TOPLEFT", hiddenCarrier, "TOPLEFT", 0, 0)
	hiddenCopyBox:SetSize(2000, 20)
	hiddenCopyBox:SetAlpha(0)
	hiddenCopyBox:EnableMouse(false)
	ConfigureCopyBox(hiddenCopyBox, f)
	hiddenCopyBox:SetScript("OnEditFocusGained", function()
		SetPreviewHighlighted(f, true)
	end)
	hiddenCopyBox:SetScript("OnEditFocusLost", function()
		SetPreviewHighlighted(f, false)
	end)
	hiddenCopyBox:Hide()
	f.HiddenCopyBox = hiddenCopyBox

	-- Clean read-only preview for large exports (smooth scrolling, zero glyph-buffer overflow)
	local previewHolder = CreateFrame("Button", nil, scrollContent)
	previewHolder:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 0, 0)
	previewHolder:SetWidth(EDIT_WIDTH)
	previewHolder:Hide()
	previewHolder:SetScript("OnClick", function()
		FocusAndSelectAll()
	end)

	local previewBg = previewHolder:CreateTexture(nil, "BACKGROUND")
	previewBg:SetColorTexture(0.35, 0.48, 0.68, 0.48)
	previewBg:SetPoint("TOPLEFT", previewHolder, "TOPLEFT", 0, 0)
	previewBg:SetPoint("TOPRIGHT", previewHolder, "TOPRIGHT", 0, 0)
	previewBg:SetHeight(300)
	previewBg:Hide()
	previewHolder.HighlightBg = previewBg

	local previewText = previewHolder:CreateFontString(nil, "OVERLAY", "ChatFontNormal")
	previewText:SetPoint("TOPLEFT", previewHolder, "TOPLEFT", 2, -2)
	previewText:SetWidth(EDIT_WIDTH - 4)
	previewText:SetJustifyH("LEFT")
	previewText:SetJustifyV("TOP")
	previewText:SetWordWrap(true)
	previewText:SetTextColor(0.86, 0.84, 0.79)
	previewHolder.Text = previewText
	f.PreviewHolder = previewHolder

	local closeAction = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	closeAction:SetSize(110, 24)
	closeAction:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 10)
	closeAction:SetText(L.UI_CLOSE)
	closeAction:SetScript("OnClick", function()
		if ns.UIFormat and ns.UIFormat.PlaySound then
			ns.UIFormat.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_OFF")
		end
		f:Hide()
	end)

	local selectAllBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	selectAllBtn:SetSize(110, 24)
	selectAllBtn:SetPoint("RIGHT", closeAction, "LEFT", -6, 0)
	selectAllBtn:SetText(L.UI_SELECT_ALL)
	selectAllBtn:SetScript("OnClick", function()
		if ns.UIFormat and ns.UIFormat.PlaySound then
			ns.UIFormat.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		end
		FocusAndSelectAll()
	end)

	f:SetScript("OnHide", function()
		pendingClose = false
		SetPreviewHighlighted(f, false)
		f.EditBox:ClearFocus()
		f.HiddenCopyBox:ClearFocus()
		f.HiddenCopyBox:SetText("")
		f.HiddenCopyBox:Hide()
		activeCopyBox = nil
	end)

	if type(UISpecialFrames) == "table" then
		table.insert(UISpecialFrames, "BoostingToolsCopyDialog")
	end

	dialogFrame = f
	return f
end

function CopyDialog:Show(title, subtitleText, text)
	local f = CreateCopyDialog()
	local L = ns.L
	showGeneration = showGeneration + 1
	pendingClose = false
	currentText = type(text) == "string" and text or ""

	if f.TitleContainer and f.TitleContainer.TitleText then
		f.TitleContainer.TitleText:SetText(title or L.UI_COPY_DIALOG_TITLE)
	end

	local totalLines, previewStr = CountLinesAndBuildPreview(currentText, PREVIEW_MAX_LINES)
	local isLarge = (#currentText > LARGE_BYTE_THRESHOLD) or (totalLines > LARGE_LINE_THRESHOLD)

	f:Show()
	f:Raise()

	if isLarge then
		local kb = #currentText / 1024
		f.Subtitle:SetText(string.format(L.UI_COPY_LARGE_SUMMARY, totalLines, kb, math.min(totalLines, PREVIEW_MAX_LINES)))

		f.EditBox:ClearFocus()
		f.EditBox:SetText("")
		f.EditBox:Hide()

		f.HiddenCopyBox:Show()
		f.HiddenCopyBox:SetText(currentText)
		activeCopyBox = f.HiddenCopyBox

		f.PreviewHolder.Text:SetText(previewStr)
		local textH = math.ceil(f.PreviewHolder.Text:GetStringHeight())
		local previewH = math.max(300, textH + 16)
		f.PreviewHolder.HighlightBg:SetHeight(math.max(16, textH + 4))
		f.PreviewHolder:SetHeight(previewH)
		f.ScrollContent:SetHeight(previewH)
		f.PreviewHolder:Show()
	else
		f.Subtitle:SetText(subtitleText or L.UI_COPY_HINT)
		SetPreviewHighlighted(f, false)
		f.PreviewHolder:Hide()

		f.HiddenCopyBox:ClearFocus()
		f.HiddenCopyBox:SetText("")
		f.HiddenCopyBox:Hide()

		f.EditBox:Show()
		f.EditBox:SetHeight(1)
		f.EditBox:SetText(currentText)
		activeCopyBox = f.EditBox

		local editH = math.max(300, math.ceil(f.EditBox:GetHeight()) + 16)
		f.ScrollContent:SetHeight(editH)
	end

	f.ScrollFrame:SetVerticalScroll(0)
	if type(f.ScrollFrame.UpdateScrollChildRect) == "function" then
		f.ScrollFrame:UpdateScrollChildRect()
	end

	FocusAndSelectAll()
end

function CopyDialog:Hide()
	if dialogFrame then
		dialogFrame:Hide()
	end
end
