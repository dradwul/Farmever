-- Farmever - Trackers/XP.lua
-- Tracks experience while the character can still gain it.
-- Inactive (and its events unregistered) at max level or with XP disabled.

local _, ns = ...

local Util = ns.Util
local UnitXP, UnitXPMax = UnitXP, UnitXPMax

local LEVEL_UP_RECHECK_DELAY = 1

local XP = ns.Trackers:NewTracker({
    id = "xp",
    label = "XP",
    order = 20,
    color = { 0.2, 0.8, 0.87 }, -- turquoise
    lines = {
        { key = "session", label = "Session", default = true },
        { key = "rate", label = "Per hour", default = true },
        { key = "ttl", label = "Time to level", default = true },
        { key = "total", label = "Total", default = true },
        { key = "avg", label = "Avg / hour", default = true },
        { key = "bestZone", label = "Best zone", default = true },
        { key = "bestRate", label = "Best / hour", default = true },
    },
})

local function IsAtMaxLevel()
    if IsPlayerAtEffectiveMaxLevel then
        return IsPlayerAtEffectiveMaxLevel() == true
    end
    if GetMaxPlayerLevel then
        local maxLevel = GetMaxPlayerLevel()
        local level = UnitLevel("player")
        if type(maxLevel) == "number" and type(level) == "number" then
            return level >= maxLevel
        end
    end
    return false
end

local function IsXPDisabled()
    return IsXPUserDisabled ~= nil and IsXPUserDisabled() == true
end

local function ReadXP()
    local current, maximum = UnitXP("player"), UnitXPMax("player")
    if Util.IsSecret(current) or Util.IsSecret(maximum)
        or type(current) ~= "number" or type(maximum) ~= "number" then
        return nil, nil
    end
    return current, maximum
end

function XP:Enable()
    ns:RegisterEvent("PLAYER_LEVEL_UP", self, self.OnLevelUp)
    -- Optional events; skipped silently if the client does not have them.
    ns:RegisterEvent("ENABLE_XP_GAIN", self, self.UpdateAvailability)
    ns:RegisterEvent("DISABLE_XP_GAIN", self, self.UpdateAvailability)
    self:UpdateAvailability()
end

function XP:UpdateAvailability()
    local active = not IsAtMaxLevel() and not IsXPDisabled()
    if active == self.active then
        return
    end
    -- Close the time slice with the old state before switching.
    ns.Session:Flush()
    self.active = active
    if active then
        self.lastXP, self.lastMax = ReadXP()
        ns:RegisterEvent("PLAYER_XP_UPDATE", self, self.OnXPUpdate)
    else
        ns:UnregisterEvent("PLAYER_XP_UPDATE", self)
    end
    ns:SendMessage("FARMEVER_TRACKERS_CHANGED")
end

function XP:OnLevelUp()
    -- Level data is not final while PLAYER_LEVEL_UP fires; check again shortly.
    C_Timer.After(LEVEL_UP_RECHECK_DELAY, function()
        XP:UpdateAvailability()
    end)
end

function XP:OnXPUpdate(_, unit)
    if unit ~= nil and unit ~= "player" then
        return
    end
    local current, maximum = ReadXP()
    if not current then
        return
    end
    local lastXP, lastMax = self.lastXP, self.lastMax
    self.lastXP, self.lastMax = current, maximum
    if not lastXP or not lastMax then
        return
    end

    local gained
    if current >= lastXP then
        gained = current - lastXP
    else
        -- Level up: rest of the old level plus progress into the new one.
        gained = (lastMax - lastXP) + current
    end
    if gained > 0 then
        ns.Session:AddGain(self.id, gained)
    end
end

function XP:FormatAmount(value)
    return Util.FormatShort(value)
end

function XP:GetCustomLineValue(key, stats)
    if key == "ttl" then
        local remaining = (self.lastMax or 0) - (self.lastXP or 0)
        if remaining <= 0 or stats.sessionRate <= 0 then
            return "-"
        end
        return Util.FormatDuration(remaining / stats.sessionRate * 3600)
    end
    return nil
end
