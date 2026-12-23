-- Farmever - UI/MainFrame.lua
-- The compact, movable frame: header (title, session clock, reset, settings,
-- collapse), view tabs and one column per visible tracker.
-- Plain (non-secure) frames only, so nothing here is affected by combat lockdown.

local _, ns = ...

local Util = ns.Util
local UI = ns:NewModule("UI")

local HEADER_HEIGHT = 20
local TAB_HEIGHT = 16
local PADDING = 6
local COLUMN_GAP = 12
local ICON_SIZE = 14
local REFRESH_INTERVAL = 1

-- Column width at the reference font size; scaled with the font.
local BASE_FONT_SIZE = 11
local BASE_COLUMN_WIDTH = 170
local LABEL_GAP = 6

local TEXTURE_COLLAPSE = "Interface\\Buttons\\UI-MinusButton-Up"
local TEXTURE_EXPAND = "Interface\\Buttons\\UI-PlusButton-Up"
local TEXTURE_SETTINGS = "Interface\\Buttons\\UI-OptionsButton"
local TEXTURE_RESET = "Interface\\Buttons\\UI-RefreshButton"
local TEXTURE_LOOT = "Interface\\Buttons\\Button-Backpack-Up"
local TEXTURE_HIGHLIGHT = "Interface\\Buttons\\UI-Common-MouseHilight"

local BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
}

local COLOR_TITLE = { 1, 0.82, 0 }
local COLOR_MUTED = { 0.6, 0.6, 0.6 }
local COLOR_LABEL = { 0.72, 0.72, 0.72 }

UI.fontStrings = {}
UI.columns = {}
UI.tabs = {}
UI.stats = {}
UI.activeTrackers = {}
UI.shownTrackers = {}

-- ---------------------------------------------------------------------------
-- Text helpers
-- ---------------------------------------------------------------------------

function UI:ApplyFontTo(fontString)
    local path = Util.GetFontPath(ns.settings.font)
    local size = ns.settings.fontSize + (fontString.sizeOffset or 0)
    local ok = fontString:SetFont(path, size, "")
    if ok == false or not fontString:GetFont() then
        fontString:SetFont(Util.FALLBACK_FONT, size, "")
    end
end

function UI:NewText(parent, sizeOffset)
    local fontString = parent:CreateFontString(nil, "OVERLAY")
    fontString.sizeOffset = sizeOffset or 0
    self:ApplyFontTo(fontString)
    fontString:SetShadowOffset(1, -1)
    fontString:SetShadowColor(0, 0, 0, 1)
    fontString:SetWordWrap(false)
    self.fontStrings[#self.fontStrings + 1] = fontString
    return fontString
end

local function ShowTooltip(owner, title, text)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText(title, 1, 1, 1)
    if text then
        GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true)
    end
    GameTooltip:Show()
end

local function HideTooltip()
    GameTooltip:Hide()
end

local function CreateIconButton(parent, texture, title, text)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(ICON_SIZE, ICON_SIZE)
    button:SetNormalTexture(texture)
    button:SetHighlightTexture(TEXTURE_HIGHLIGHT, "ADD")
    button:SetScript("OnEnter", function(self)
        ShowTooltip(self, title, text)
    end)
    button:SetScript("OnLeave", HideTooltip)
    return button
end

-- ---------------------------------------------------------------------------
-- Creation
-- ---------------------------------------------------------------------------

function UI:OnEnable()
    self:Create()
    ns:RegisterMessage("FARMEVER_DATA_UPDATED", self, self.Refresh)
    ns:RegisterMessage("FARMEVER_TRACKERS_CHANGED", self, self.Layout)
    ns:RegisterMessage("FARMEVER_SETTINGS_CHANGED", self, self.ApplySettings)
    self:ApplySettings()
    -- A new frame starts shown without firing OnShow, so start the ticker here.
    self:UpdateTicker()
end

function UI:Create()
    if self.frame then
        return
    end

    local frame = CreateFrame("Frame", "FarmeverMainFrame", UIParent, "BackdropTemplate")
    frame:SetFrameStrata("LOW")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(false) -- body is click-through; only header and buttons take input
    if frame.SetDontSavePosition then
        frame:SetDontSavePosition(true)
    end
    frame:SetBackdrop(BACKDROP)
    frame:SetScript("OnShow", function()
        UI:UpdateTicker()
        UI:Refresh()
    end)
    frame:SetScript("OnHide", function()
        UI:UpdateTicker()
    end)
    self.frame = frame

    -- Header ---------------------------------------------------------------
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(HEADER_HEIGHT)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if not ns.settings.locked then
            frame:StartMoving()
        end
    end)
    header:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        UI:SavePosition()
    end)
    header:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then
            ns.SettingsMenu:Open(self)
        end
    end)
    self.header = header

    local title = self:NewText(header, 0)
    title:SetPoint("LEFT", PADDING, 0)
    title:SetTextColor(unpack(COLOR_TITLE))
    title:SetText("Farmever")

    local clock = self:NewText(header, -1)
    clock:SetPoint("LEFT", title, "RIGHT", 6, 0)
    clock:SetTextColor(unpack(COLOR_MUTED))
    self.clock = clock

    local collapse = CreateIconButton(header, TEXTURE_COLLAPSE, "Collapse / expand",
        "Show only the header, or the full frame.")
    collapse:SetPoint("RIGHT", -4, 0)
    collapse:SetScript("OnClick", function()
        UI:SetCollapsed(not ns.settings.collapsed)
    end)
    self.collapseButton = collapse

    local settings = CreateIconButton(header, TEXTURE_SETTINGS, "Settings",
        "Font, visible lines, opacity and history options.")
    settings:SetPoint("RIGHT", collapse, "LEFT", -3, 0)
    settings:SetScript("OnClick", function(self)
        ns.SettingsMenu:Open(self)
    end)

    local reset = CreateIconButton(header, TEXTURE_RESET, "Reset",
        "Left-click: start a new session.\nRight-click: more reset options.")
    reset:SetPoint("RIGHT", settings, "LEFT", -3, 0)
    reset:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    reset:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            ns.SettingsMenu:OpenReset(self)
        else
            ns.Session:Reset(false)
            ns:Print("New session started.")
        end
    end)

    local loot = CreateIconButton(header, TEXTURE_LOOT, "Loot",
        "Items looted this session and what they are worth.")
    loot:SetPoint("RIGHT", reset, "LEFT", -3, 0)
    loot:SetScript("OnClick", function()
        ns.LootWindow:Toggle()
    end)

    local separator = frame:CreateTexture(nil, "ARTWORK")
    separator:SetColorTexture(1, 1, 1, 0.08)
    separator:SetHeight(1)
    separator:SetPoint("TOPLEFT", header, "BOTTOMLEFT", PADDING, 0)
    separator:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -PADDING, 0)
    self.separator = separator

    self:RestorePosition()
end

-- ---------------------------------------------------------------------------
-- Tabs and columns (created on demand, reused afterwards)
-- ---------------------------------------------------------------------------

function UI:GetTab(key)
    local tab = self.tabs[key]
    if tab then
        return tab
    end
    tab = CreateFrame("Button", nil, self.frame)
    tab.key = key
    tab:SetHeight(TAB_HEIGHT)
    tab.text = self:NewText(tab, -1)
    tab.text:SetPoint("CENTER")
    tab:SetScript("OnClick", function()
        ns.settings.view = key
        UI:Layout()
    end)
    tab:SetScript("OnEnter", function()
        tab.text:SetTextColor(1, 1, 1)
    end)
    tab:SetScript("OnLeave", function()
        UI:UpdateTabColors()
    end)
    self.tabs[key] = tab
    return tab
end

function UI:UpdateTabColors()
    for key, tab in pairs(self.tabs) do
        if key == self.currentView then
            local tracker = ns.Trackers:Get(key)
            tab.text:SetTextColor(unpack(tracker and tracker.color or COLOR_TITLE))
        else
            tab.text:SetTextColor(unpack(COLOR_MUTED))
        end
    end
end

function UI:GetColumn(tracker)
    local column = self.columns[tracker.id]
    if column then
        return column
    end
    column = CreateFrame("Frame", nil, self.frame)
    column.title = self:NewText(column, 0)
    column.title:SetPoint("TOPLEFT")
    column.title:SetTextColor(unpack(tracker.color or COLOR_TITLE))
    column.title:SetText(tracker.label)
    column.rows = {}
    column.numRows = 0
    self.columns[tracker.id] = column
    return column
end

function UI:GetRow(column, index)
    local row = column.rows[index]
    if row then
        return row
    end
    row = {}
    row.label = self:NewText(column, 0)
    row.label:SetJustifyH("LEFT")
    row.label:SetTextColor(unpack(COLOR_LABEL))
    row.value = self:NewText(column, 0)
    row.value:SetJustifyH("RIGHT")
    column.rows[index] = row
    return row
end

-- ---------------------------------------------------------------------------
-- Layout: decides what is visible and sizes the frame. Runs on setting or
-- tracker changes only; the per-second refresh just updates text.
-- ---------------------------------------------------------------------------

function UI:Layout()
    local frame = self.frame
    if not frame then
        return
    end
    local settings = ns.settings
    local lineHeight = settings.fontSize + 4
    local scale = math.max(1, settings.fontSize / BASE_FONT_SIZE)
    local columnWidth = math.floor(BASE_COLUMN_WIDTH * scale + 0.5)

    local active = self.activeTrackers
    wipe(active)
    for _, tracker in ns.Trackers:Iterate() do
        if tracker:IsActive() then
            active[#active + 1] = tracker
        end
    end

    -- Resolve the view without overwriting the saved preference, so XP comes
    -- back in the chosen view after it was hidden.
    local view = settings.view
    local viewTracker = ns.Trackers:Get(view)
    if view ~= "all" and not (viewTracker and viewTracker:IsActive()) then
        view = "all"
    end
    if #active <= 1 then
        view = "all"
    end
    self.currentView = view

    local shown = self.shownTrackers
    wipe(shown)
    if view == "all" then
        for i = 1, #active do
            shown[i] = active[i]
        end
    else
        shown[1] = viewTracker
    end

    local collapsed = settings.collapsed
    local showTabs = not collapsed and #active > 1

    -- Tabs
    for _, tab in pairs(self.tabs) do
        tab:Hide()
    end
    local top = HEADER_HEIGHT + 2
    if showTabs then
        local x = PADDING
        for _, tracker in ipairs(active) do
            local tab = self:GetTab(tracker.id)
            tab.text:SetText(tracker.label)
            tab:SetWidth(tab.text:GetStringWidth() + 12)
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -top)
            tab:Show()
            x = x + tab:GetWidth() + 2
        end
        local allTab = self:GetTab("all")
        allTab.text:SetText(#active == 2 and "Both" or "All")
        allTab:SetWidth(allTab.text:GetStringWidth() + 12)
        allTab:ClearAllPoints()
        allTab:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -top)
        allTab:Show()
        top = top + TAB_HEIGHT + 2
        self:UpdateTabColors()
    end

    -- Columns
    for _, column in pairs(self.columns) do
        column:Hide()
    end
    local showTitles = #shown > 1
    local tallest = 0
    for index, tracker in ipairs(shown) do
        local column = self:GetColumn(tracker)
        column:ClearAllPoints()
        column:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING + (index - 1) * (columnWidth + COLUMN_GAP), -top)
        column:SetWidth(columnWidth)

        local y = 0
        column.title:SetShown(showTitles)
        if showTitles then
            y = lineHeight
        end

        local count = 0
        for _, line in ipairs(tracker.lines) do
            if settings.lines[ns.Trackers:LineKey(tracker.id, line.key)] then
                count = count + 1
                local row = self:GetRow(column, count)
                row.key = line.key
                -- Label takes only the width it needs; the value (e.g. a
                -- long zone name) gets the rest of the column.
                row.label:SetText(line.label)
                local labelWidth = math.ceil(row.label:GetUnboundedStringWidth()) + 1
                row.label:SetSize(labelWidth, lineHeight)
                row.value:SetSize(math.max(1, columnWidth - labelWidth - LABEL_GAP), lineHeight)
                row.label:ClearAllPoints()
                row.label:SetPoint("TOPLEFT", column, "TOPLEFT", 0, -y)
                row.value:ClearAllPoints()
                row.value:SetPoint("TOPRIGHT", column, "TOPRIGHT", 0, -y)
                row.label:Show()
                row.value:Show()
                y = y + lineHeight
            end
        end
        for i = count + 1, #column.rows do
            column.rows[i].label:Hide()
            column.rows[i].value:Hide()
        end
        column.numRows = count
        column:SetHeight(math.max(y, 1))
        column:SetShown(not collapsed)
        tallest = math.max(tallest, y)
    end

    local columns = math.max(#shown, 1)
    local width = PADDING * 2 + columns * columnWidth + (columns - 1) * COLUMN_GAP
    local height = collapsed and HEADER_HEIGHT or (top + tallest + PADDING)
    frame:SetSize(width, height)
    self.separator:SetShown(not collapsed)
    self.collapseButton:SetNormalTexture(collapsed and TEXTURE_EXPAND or TEXTURE_COLLAPSE)

    self:Refresh()
end

-- ---------------------------------------------------------------------------
-- Refresh: text only, cached tracker values, no extra game API calls.
-- ---------------------------------------------------------------------------

function UI:Refresh()
    local frame = self.frame
    if not frame or not frame:IsVisible() then
        return
    end
    ns.Session:Flush()
    self.clock:SetText(Util.FormatClock(ns.Session:GetElapsed()))
    if ns.settings.collapsed then
        return
    end
    for _, tracker in ipairs(self.shownTrackers) do
        local column = self.columns[tracker.id]
        if column then
            local stats = self.stats[tracker.id]
            if not stats then
                stats = {}
                self.stats[tracker.id] = stats
            end
            ns.Session:GetStats(tracker.id, stats)
            for i = 1, column.numRows do
                local row = column.rows[i]
                row.value:SetText(tracker:GetLineValue(row.key, stats))
            end
        end
    end
end

-- One ticker, only while the frame is actually visible.
function UI:UpdateTicker()
    local visible = self.frame and self.frame:IsVisible()
    if visible and not self.ticker then
        self.ticker = C_Timer.NewTicker(REFRESH_INTERVAL, function()
            UI:Refresh()
        end)
    elseif not visible and self.ticker then
        self.ticker:Cancel()
        self.ticker = nil
    end
end

-- ---------------------------------------------------------------------------
-- Settings, visibility and position
-- ---------------------------------------------------------------------------

function UI:ApplySettings()
    local frame = self.frame
    if not frame then
        return
    end
    local settings = ns.settings
    for _, fontString in ipairs(self.fontStrings) do
        self:ApplyFontTo(fontString)
    end
    frame:SetBackdropColor(0, 0, 0, settings.bgAlpha)
    frame:SetBackdropBorderColor(0.3, 0.3, 0.3, settings.bgAlpha)
    frame:SetShown(settings.shown)
    self:Layout()
end

function UI:SetShown(shown)
    ns.settings.shown = shown and true or false
    if self.frame then
        self.frame:SetShown(ns.settings.shown)
    end
end

function UI:Toggle()
    self:SetShown(not ns.settings.shown)
end

function UI:SetCollapsed(collapsed)
    ns.settings.collapsed = collapsed and true or false
    self:Layout()
end

function UI:SavePosition()
    local frame = self.frame
    local left, top = frame:GetLeft(), frame:GetTop()
    if left and top then
        ns.settings.position = { x = left, y = top }
    end
    self:RestorePosition()
    ns.LootWindow:Anchor()
end

-- Anchored by the top-left corner so collapsing and switching views keep
-- the header where the player put it.
function UI:RestorePosition()
    local frame = self.frame
    local position = ns.settings.position
    frame:ClearAllPoints()
    if position then
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", position.x, position.y)
    else
        -- Anchored by the top edge so collapsing keeps the header in place.
        frame:SetPoint("TOP", UIParent, "CENTER", 0, 250)
    end
end

function UI:ResetPosition()
    ns.settings.position = nil
    if self.frame then
        self:RestorePosition()
    end
end
