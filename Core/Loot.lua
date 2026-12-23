-- Farmever - Core/Loot.lua
-- Counts the items you loot this session and estimates what they are worth.
-- Vendor prices come from the client. Auction prices come from Auctionator's
-- public API when that addon is installed; Farmever never scans by itself.
--
-- Stored in the running session as session.loot[itemID] = { count = n }, so it
-- survives /reload and starts over with every new session.

local _, ns = ...

local Util = ns.Util
local Loot = ns:NewModule("Loot")

-- Assumed auction house cut on a sale. Deposits are not included.
Loot.AUCTION_CUT = 0.05

-- Enum.ItemBind values that can never be sold on the auction house:
-- pickup, quest, and the account-bound kinds.
local UNSELLABLE_BINDS = { [1] = true, [4] = true, [7] = true, [8] = true, [9] = true }

local GetItemInfo = C_Item and C_Item.GetItemInfo

Loot.info = {}    -- [itemID] = { name, quality, vendor, bound }, not saved
Loot.pending = {} -- [itemID] = true while the client is still loading the item

-- ---------------------------------------------------------------------------
-- Loot messages
-- ---------------------------------------------------------------------------

-- Turns a localized format such as "You receive loot: %sx%d." into a pattern.
local function ToPattern(text)
    if type(text) ~= "string" then
        return nil
    end
    text = text:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
    text = text:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    text = text:gsub("\1", "(.+)"):gsub("\2", "(%%d+)")
    return "^" .. text .. "$"
end

-- Own loot only. "You receive item" (quest rewards, mail, purchases) is a
-- different message and is left out on purpose.
local PATTERN_MULTIPLE = ToPattern(LOOT_ITEM_SELF_MULTIPLE)
local PATTERN_SINGLE = ToPattern(LOOT_ITEM_SELF)

local function ParseLoot(text)
    local link, count
    if PATTERN_MULTIPLE then
        link, count = text:match(PATTERN_MULTIPLE)
    end
    if not link and PATTERN_SINGLE then
        link = text:match(PATTERN_SINGLE)
    end
    if not link then
        return nil
    end
    local itemID = tonumber(link:match("|Hitem:(%d+)"))
    return itemID, tonumber(count) or 1
end

-- ---------------------------------------------------------------------------
-- Session data
-- ---------------------------------------------------------------------------

function Loot:GetItems()
    local session = ns.Session.data
    if not session then
        return nil
    end
    if type(session.loot) ~= "table" then
        session.loot = {}
    end
    return session.loot
end

function Loot:OnEnable()
    local items = self:GetItems()
    for itemID, entry in pairs(items) do
        if type(itemID) ~= "number" or type(entry) ~= "table" or type(entry.count) ~= "number" then
            items[itemID] = nil
        end
    end
    ns:RegisterEvent("CHAT_MSG_LOOT", self, self.OnLootMessage)
end

function Loot:OnLootMessage(_, text)
    -- The client may hide chat text from addons in instances.
    if Util.IsSecret(text) or type(text) ~= "string" then
        return
    end
    local itemID, count = ParseLoot(text)
    local items = self:GetItems()
    if not itemID or not items then
        return
    end
    local entry = items[itemID]
    if not entry then
        entry = { count = 0 }
        items[itemID] = entry
    end
    entry.count = entry.count + count
    ns:SendMessage("FARMEVER_LOOT_UPDATED")
end

-- ---------------------------------------------------------------------------
-- Item info and prices
-- ---------------------------------------------------------------------------

-- Returns cached item info, or nil while the client loads it. The event is
-- registered only while something is loading.
function Loot:GetInfo(itemID)
    local info = self.info[itemID]
    if info or not GetItemInfo then
        return info
    end
    local name, _, quality, _, _, _, _, _, _, _, vendor, _, _, bindType = GetItemInfo(itemID)
    if not name then
        if next(self.pending) == nil then
            ns:RegisterEvent("GET_ITEM_INFO_RECEIVED", self, self.OnItemInfo)
        end
        self.pending[itemID] = true
        return nil
    end
    info = { name = name, quality = quality, vendor = vendor or 0, bound = UNSELLABLE_BINDS[bindType] == true }
    self.info[itemID] = info
    return info
end

function Loot:OnItemInfo(_, itemID)
    if not self.pending[itemID] then
        return
    end
    self.pending[itemID] = nil
    if next(self.pending) == nil then
        ns:UnregisterEvent("GET_ITEM_INFO_RECEIVED", self)
    end
    ns:SendMessage("FARMEVER_LOOT_UPDATED")
end

local function GetAuctionator()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if api and api.GetAuctionPriceByItemID then
        return api
    end
    return nil
end

function Loot:HasAuctionPrices()
    return GetAuctionator() ~= nil
end

-- Last auction price for one item in copper, and its age in days (either may
-- be nil). pcall keeps an error in the other addon from breaking Farmever.
function Loot:GetAuctionPrice(itemID)
    local api = GetAuctionator()
    if not api then
        return nil, nil
    end
    local ok, price = pcall(api.GetAuctionPriceByItemID, ns.name, itemID)
    if not ok or type(price) ~= "number" or price <= 0 then
        return nil, nil
    end
    local age
    if api.GetAuctionAgeByItemID then
        local ageOk, value = pcall(api.GetAuctionAgeByItemID, ns.name, itemID)
        if ageOk and type(value) == "number" then
            age = value
        end
    end
    return price, age
end

-- Calls func when Auctionator has new prices.
function Loot:OnAuctionPricesChanged(func)
    local api = GetAuctionator()
    if api and api.RegisterForDBUpdate then
        pcall(api.RegisterForDBUpdate, ns.name, func)
    end
end

local function SortByValue(a, b)
    if a.best ~= b.best then
        return a.best > b.best
    end
    return a.itemID < b.itemID
end

-- Returns a list sorted by value, and the totals. All values are for the whole
-- looted amount in copper, and auction values are after the cut.
function Loot:BuildReport()
    local list = {}
    local totals = { count = 0, vendor = 0, auction = 0, best = 0 }
    for itemID, entry in pairs(self:GetItems() or {}) do
        local info = self:GetInfo(itemID)
        local row = { itemID = itemID, count = entry.count, info = info, vendor = 0, best = 0 }
        if info then
            row.vendor = info.vendor * entry.count
            row.best = row.vendor
            if not info.bound then
                row.unitPrice, row.age = self:GetAuctionPrice(itemID)
            end
            if row.unitPrice then
                row.auction = math.floor(row.unitPrice * entry.count * (1 - self.AUCTION_CUT))
                if row.auction > row.vendor then
                    row.best = row.auction
                    row.sellOnAuction = true
                end
            end
        end
        totals.count = totals.count + row.count
        totals.vendor = totals.vendor + row.vendor
        totals.auction = totals.auction + (row.auction or 0)
        totals.best = totals.best + row.best
        list[#list + 1] = row
    end
    table.sort(list, SortByValue)
    return list, totals
end
