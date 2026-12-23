-- Farmever - UI/LootWindow.lua
-- The session loot list. Attached to the main frame, so it moves and hides
-- with it. Updated only when loot, prices or settings change, never on a timer.

local _, ns = ...

local Util = ns.Util
local LootWindow = ns:NewModule("LootWindow")

local MAX_ROWS = 10
local PADDING = 6
local GAP = 2 -- space between the main frame and this window
local BASE_FONT_SIZE = 11
local PRICE_UPDATE_DELAY = 1

-- Column widths at the reference font size; scaled with the font.
local COLUMNS = {
    { key = "name", title = "Item", width = 130, justify = "LEFT" },
    { key = "count", title = "Qty", width = 34, justify = "RIGHT" },
    { key = "vendor", title = "Vendor", width = 72, justify = "RIGHT" },
    { key = "auction", title = "AH (est.)", width = 72, justify = "RIGHT" },
    { key = "best", title = "Sell at", width = 48, justify = "RIGHT" },
}

local BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
}

LootWindow.rows = {}
LootWindow.offset = 0

function LootWindow:OnEnable()
    self:Create()
    ns:RegisterMessage("FARMEVER_LOOT_UPDATED", self, self.Refresh)
    ns:RegisterMessage("FARMEVER_SESSION_RESET", self, self.Refresh)
    ns:RegisterMessage("FARMEVER_SETTINGS_CHANGED", self, self.Refresh)

    -- A scan can report many updates in a row; refresh once afterwards.
    ns.Loot:OnAuctionPricesChanged(function()
        if self.priceUpdateQueued then
            return
        end
        self.priceUpdateQueued = true
        C_Timer.After(PRICE_UPDATE_DELAY, function()
            self.priceUpdateQueued = false
            self:Refresh()
        end)
    end)

    self.frame:SetShown(ns.settings.lootShown)
    self:Refresh()
end

function LootWindow:Create()
    local frame = CreateFrame("Frame", nil, ns.UI.frame, "BackdropTemplate")
    frame:SetBackdrop(BACKDROP)
    frame:SetClampedToScreen(true)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        self.offset = self.offset - delta
        self:Refresh()
    end)
    frame:SetScript("OnShow", function()
        self:Refresh()
    end)
    frame:Hide()
    self.frame = frame

    self.header = self:CreateRow()
    self.total = self:CreateRow()
    self.note = ns.UI:NewText(frame, -1)
    self.note:SetTextColor(0.6, 0.6, 0.6)
    self.note:SetJustifyH("LEFT")
end

function LootWindow:CreateRow()
    local row = CreateFrame("Frame", nil, self.frame)
    for _, column in ipairs(COLUMNS) do
        local text = ns.UI:NewText(row, 0)
        text:SetJustifyH(column.justify)
        row[column.key] = text
    end
    return row
end

local function AddAuctionLines(data)
    if data.unitPrice then
        local seen = ""
        if data.age then
            seen = data.age < 1 and " (seen today)" or string.format(" (seen %d days ago)", math.floor(data.age))
        end
        GameTooltip:AddLine("AH each: " .. Util.FormatMoney(data.unitPrice) .. seen, 0.8, 0.8, 0.8)
    elseif data.info and data.info.bound then
        GameTooltip:AddLine("Cannot be sold on the auction house.", 0.8, 0.8, 0.8)
    end
end

function LootWindow:GetItemRow(index)
    local row = self.rows[index]
    if row then
        return row
    end
    row = self:CreateRow()
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(owner)
        if not owner.data then
            return
        end
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(owner.data.itemID)
        AddAuctionLines(owner.data)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    self.rows[index] = row
    return row
end

-- Places a row and its cells; returns the y offset below it.
function LootWindow:PlaceRow(row, y, lineHeight, scale)
    local x = 0
    for _, column in ipairs(COLUMNS) do
        local width = math.floor(column.width * scale + 0.5)
        local text = row[column.key]
        text:ClearAllPoints()
        text:SetPoint("TOPLEFT", row, "TOPLEFT", x, 0)
        text:SetSize(width, lineHeight)
        x = x + width
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", self.frame, "TOPLEFT", PADDING, -y)
    row:SetSize(x, lineHeight)
    row:Show()
    self.contentWidth = x
    return y + lineHeight
end

local function FillItemRow(row, data)
    row.data = data
    local info = data.info
    local color = info and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
    row.name:SetText(info and info.name or "...")
    if color then
        row.name:SetTextColor(color.r, color.g, color.b)
    else
        row.name:SetTextColor(1, 1, 1)
    end
    row.count:SetText(Util.FormatNumber(data.count))
    row.vendor:SetText(data.vendor > 0 and Util.FormatMoney(data.vendor) or "-")
    row.auction:SetText(data.auction and Util.FormatMoney(data.auction) or "-")
    if data.sellOnAuction then
        row.best:SetText("AH")
        row.best:SetTextColor(1, 0.82, 0)
    else
        row.best:SetText(data.vendor > 0 and "Vendor" or "-")
        row.best:SetTextColor(0.72, 0.72, 0.72)
    end
end

function LootWindow:Refresh()
    local frame = self.frame
    if not frame or not frame:IsVisible() then
        return
    end
    local settings = ns.settings
    local lineHeight = settings.fontSize + 4
    local scale = math.max(1, settings.fontSize / BASE_FONT_SIZE)
    frame:SetBackdropColor(0, 0, 0, settings.bgAlpha)
    frame:SetBackdropBorderColor(0.3, 0.3, 0.3, settings.bgAlpha)

    local list, totals = ns.Loot:BuildReport()
    self.offset = Util.Clamp(self.offset, 0, math.max(0, #list - MAX_ROWS))

    for _, column in ipairs(COLUMNS) do
        self.header[column.key]:SetText(column.title)
        self.header[column.key]:SetTextColor(1, 0.82, 0)
    end
    local y = self:PlaceRow(self.header, PADDING, lineHeight, scale)

    local visible = math.min(MAX_ROWS, #list)
    for i = 1, visible do
        local row = self:GetItemRow(i)
        FillItemRow(row, list[i + self.offset])
        y = self:PlaceRow(row, y, lineHeight, scale)
    end
    for i = visible + 1, #self.rows do
        self.rows[i].data = nil
        self.rows[i]:Hide()
    end

    local hasAuctionPrices = ns.Loot:HasAuctionPrices()
    if #list > 0 then
        self.total.name:SetText("Total")
        self.total.count:SetText(Util.FormatNumber(totals.count))
        self.total.vendor:SetText(Util.FormatMoney(totals.vendor))
        self.total.auction:SetText(hasAuctionPrices and Util.FormatMoney(totals.auction) or "-")
        self.total.best:SetText("")
        y = self:PlaceRow(self.total, y + 3, lineHeight, scale)
    else
        self.total:Hide()
    end

    local note
    if #list == 0 then
        note = "Nothing looted yet this session."
    elseif not hasAuctionPrices then
        note = "Install Auctionator to see AH prices."
    else
        note = "Sold the best way: " .. Util.FormatMoney(totals.best)
        if #list > MAX_ROWS then
            note = note .. "  (scroll for more)"
        end
    end
    self.note:SetText(note)
    self.note:ClearAllPoints()
    self.note:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING, -(y + 2))
    self.note:SetSize(self.contentWidth, lineHeight)
    y = y + 2 + lineHeight

    frame:SetSize(self.contentWidth + PADDING * 2, y + PADDING)
    self:Anchor()
end

-- Below the main frame, or above it when there is no room below.
function LootWindow:Anchor()
    local frame, parent = self.frame, ns.UI.frame
    local bottom = parent:GetBottom()
    frame:ClearAllPoints()
    if bottom and bottom < frame:GetHeight() + GAP then
        frame:SetPoint("BOTTOMLEFT", parent, "TOPLEFT", 0, GAP)
    else
        frame:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", 0, -GAP)
    end
end

-- Opening the list also shows the main frame it is attached to.
function LootWindow:Toggle()
    local show = not self.frame:IsVisible()
    ns.settings.lootShown = show
    if show then
        ns.UI:SetShown(true)
    end
    self.frame:SetShown(show)
end
