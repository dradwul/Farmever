-- Farmever - Trackers/Gold.lua
-- Tracks gold earned (positive money changes) and net change.
-- One event (PLAYER_MONEY), one API call per event (GetMoney).

local _, ns = ...

local Util = ns.Util
local GetMoney = GetMoney

local Gold = ns.Trackers:NewTracker({
    id = "gold",
    label = "Gold",
    order = 10,
    lines = {
        { key = "session", label = "Session", default = true },
        { key = "net", label = "Net", default = false },
        { key = "rate", label = "Per hour", default = true },
        { key = "total", label = "Total", default = true },
        { key = "avg", label = "Avg / hour", default = true },
        { key = "bestZone", label = "Best zone", default = true },
        { key = "bestRate", label = "Best / hour", default = true },
    },
})

local function ReadMoney()
    local money = GetMoney()
    if Util.IsSecret(money) or type(money) ~= "number" then
        return nil
    end
    return money
end

function Gold:Enable()
    self.lastMoney = ReadMoney()
    self.active = true
    ns:RegisterEvent("PLAYER_MONEY", self, self.OnMoneyChanged)
end

function Gold:OnSessionData(data)
    if type(data.net) ~= "number" then
        data.net = 0
    end
    self.data = data
end

function Gold:OnMoneyChanged()
    local money = ReadMoney()
    if not money then
        -- Keep the old baseline; the next readable value includes this change.
        return
    end
    local last = self.lastMoney
    self.lastMoney = money
    if not last then
        return
    end

    local delta = money - last
    if delta == 0 then
        return
    end
    if self.data then
        self.data.net = self.data.net + delta
    end
    if delta > 0 then
        ns.Session:AddGain(self.id, delta)
    else
        ns:SendMessage("FARMEVER_DATA_UPDATED")
    end
end

function Gold:FormatAmount(value)
    return Util.FormatMoney(value)
end

function Gold:GetCustomLineValue(key, stats)
    if key == "net" then
        return Util.FormatMoney(stats.data and stats.data.net or 0)
    end
    return nil
end
