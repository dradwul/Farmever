-- Farmever - Core/History.lua
-- Over-time totals, per-zone totals and a short log of past sessions.
-- Lives in FarmeverCharDB.history (per character).

local _, ns = ...

local Util = ns.Util
local History = ns:NewModule("History")

local MAX_LOG_ENTRIES = 50
local MIN_LOG_SECONDS = 60

local function IsValidBucket(bucket)
    return type(bucket) == "table" and type(bucket.amount) == "number" and type(bucket.seconds) == "number"
end

local function SanitizeZones(zones)
    for name, bucket in pairs(zones) do
        if type(name) ~= "string" or not IsValidBucket(bucket) then
            zones[name] = nil
        end
    end
end

function History:OnInitialize()
    local data = ns.char.history
    if type(data.trackers) ~= "table" then
        data.trackers = {}
    end
    if type(data.log) ~= "table" then
        data.log = {}
    end
    for id, tracker in pairs(data.trackers) do
        if not IsValidBucket(tracker) then
            data.trackers[id] = nil
        else
            if type(tracker.zones) ~= "table" then
                tracker.zones = {}
            end
            SanitizeZones(tracker.zones)
        end
    end
    -- Keep only well-formed log entries (rebuilt in order, no holes).
    local log = {}
    for _, entry in ipairs(data.log) do
        if type(entry) == "table" and type(entry.start) == "number"
            and type(entry.duration) == "number" and type(entry.amounts) == "table" then
            log[#log + 1] = entry
        end
    end
    data.log = log
    self.data = data
end

-- Returns the history bucket for a tracker, optionally creating it.
function History:GetTracker(id, create)
    local tracker = self.data.trackers[id]
    if not tracker and create then
        tracker = { amount = 0, seconds = 0, zones = {} }
        self.data.trackers[id] = tracker
    end
    return tracker
end

function History:GetLog()
    return self.data.log
end

-- Clears totals, averages and best zones; the session log is kept.
function History:ClearTotals()
    wipe(self.data.trackers)
end

-- Clears everything, including the session log.
function History:ClearAll()
    wipe(self.data.trackers)
    wipe(self.data.log)
end

-- Appends a finished session to the session log (kept at MAX_LOG_ENTRIES).
function History:LogSession(session)
    if type(session) ~= "table" or type(session.trackers) ~= "table" then
        return
    end

    local start = tonumber(session.start) or 0
    local finish = tonumber(session.lastFlush) or start
    local entry = { start = start, duration = math.max(0, finish - start), amounts = {} }
    local gainedAnything = false

    for id, data in pairs(session.trackers) do
        if type(id) == "string" and IsValidBucket(data) and data.amount > 0 then
            entry.amounts[id] = data.amount
            gainedAnything = true
        end
    end

    if gainedAnything or entry.duration >= MIN_LOG_SECONDS then
        local log = self.data.log
        log[#log + 1] = entry
        while #log > MAX_LOG_ENTRIES do
            table.remove(log, 1)
        end
    end
end

-- Adds a finished session's amounts, time and zones to the totals.
function History:AddTotals(session)
    if type(session) ~= "table" or type(session.trackers) ~= "table" then
        return
    end

    for id, data in pairs(session.trackers) do
        if type(id) == "string" and IsValidBucket(data) then
            local tracker = self:GetTracker(id, true)
            tracker.amount = tracker.amount + data.amount
            tracker.seconds = tracker.seconds + data.seconds

            if type(data.zones) == "table" then
                for name, bucket in pairs(data.zones) do
                    if type(name) == "string" and IsValidBucket(bucket) then
                        local target = tracker.zones[name]
                        if not target then
                            target = { amount = 0, seconds = 0 }
                            tracker.zones[name] = target
                        end
                        target.amount = target.amount + bucket.amount
                        target.seconds = target.seconds + bucket.seconds
                    end
                end
            end
        end
    end
end

local function ConsiderZone(name, amount, seconds, bestName, bestRate)
    if seconds >= Util.BEST_ZONE_MIN_SECONDS and amount > 0 then
        local rate = Util.Rate(amount, seconds)
        if rate > bestRate then
            return name, rate
        end
    end
    return bestName, bestRate
end

-- Best zone by rate across history plus the running session.
-- Iterates without creating tables, so it is cheap to call every refresh.
function History:GetBestZone(id, sessionData)
    local historyTracker = self.data.trackers[id]
    local historyZones = historyTracker and historyTracker.zones
    local sessionZones = sessionData and sessionData.zones
    local bestName, bestRate = nil, 0

    if historyZones then
        for name, bucket in pairs(historyZones) do
            local amount, seconds = bucket.amount, bucket.seconds
            local live = sessionZones and sessionZones[name]
            if live then
                amount = amount + live.amount
                seconds = seconds + live.seconds
            end
            bestName, bestRate = ConsiderZone(name, amount, seconds, bestName, bestRate)
        end
    end

    if sessionZones then
        for name, live in pairs(sessionZones) do
            if not (historyZones and historyZones[name]) then
                bestName, bestRate = ConsiderZone(name, live.amount, live.seconds, bestName, bestRate)
            end
        end
    end

    return bestName, bestRate
end
