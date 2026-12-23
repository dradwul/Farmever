-- Farmever - Core/Session.lua
-- The running session: per-tracker amounts, active time and per-zone buckets.
-- Stored in FarmeverCharDB.session so it survives /reload, and replaced by a
-- fresh session on every real login.

local _, ns = ...

local Util = ns.Util
local Session = ns:NewModule("Session")

local time = time

local function NewSessionData()
    local now = time()
    return { start = now, lastFlush = now, zone = nil, trackers = {} }
end

local function IsValidSession(data)
    return type(data) == "table"
        and type(data.start) == "number"
        and type(data.lastFlush) == "number"
        and type(data.trackers) == "table"
end

local function SanitizeTrackerData(data)
    if type(data.amount) ~= "number" then
        data.amount = 0
    end
    if type(data.seconds) ~= "number" then
        data.seconds = 0
    end
    if type(data.zones) ~= "table" then
        data.zones = {}
    end
    for name, bucket in pairs(data.zones) do
        if type(name) ~= "string" or type(bucket) ~= "table"
            or type(bucket.amount) ~= "number" or type(bucket.seconds) ~= "number" then
            data.zones[name] = nil
        end
    end
end

local function GetZoneBucket(trackerData, zone)
    local bucket = trackerData.zones[zone]
    if not bucket then
        bucket = { amount = 0, seconds = 0 }
        trackerData.zones[zone] = bucket
    end
    return bucket
end

local function GetCurrentZoneName()
    local name = GetRealZoneText()
    if type(name) ~= "string" or name == "" then
        name = GetZoneText()
    end
    if type(name) ~= "string" or name == "" then
        return nil
    end
    return name
end

function Session:OnInitialize()
    ns:RegisterEvent("ZONE_CHANGED_NEW_AREA", self, self.UpdateZone)
    ns:RegisterEvent("PLAYER_ENTERING_WORLD", self, self.UpdateZone)
    ns:RegisterEvent("PLAYER_LOGOUT", self, self.Flush)
end

function Session:OnEnable(isReload)
    local previous = ns.char.session

    if isReload and IsValidSession(previous) then
        -- /reload: keep the running session, but do not count the loading
        -- screen as active time.
        previous.lastFlush = time()
        self.data = previous
    else
        if not isReload then
            -- Real login: close the previous session. It is always logged;
            -- its totals are kept only when history persists.
            if IsValidSession(previous) then
                ns.History:LogSession(previous)
            end
            if ns.settings.resetHistoryEachSession then
                ns.History:ClearTotals()
            elseif IsValidSession(previous) then
                ns.History:AddTotals(previous)
            end
        end
        self.data = NewSessionData()
        ns.char.session = self.data
    end

    self:EnsureTrackerData()
    self:UpdateZone()

    for _, tracker in ns.Trackers:Iterate() do
        tracker:Enable()
    end
end

-- Makes sure every registered tracker has a valid data table in the session
-- and hands it to the tracker.
function Session:EnsureTrackerData()
    local trackers = self.data.trackers
    for _, tracker in ns.Trackers:Iterate() do
        local data = trackers[tracker.id]
        if type(data) ~= "table" then
            data = {}
            trackers[tracker.id] = data
        end
        SanitizeTrackerData(data)
        tracker:OnSessionData(data)
    end
end

-- Adds the time since the last flush to every active tracker and to its
-- current zone bucket. Called before anything reads or changes timing.
-- The zone can be unknown right after login if the client had no zone text
-- yet. Retry only while it is unknown, so no extra calls happen normally.
local function EnsureZone(data)
    if not data.zone then
        data.zone = GetCurrentZoneName()
    end
end

function Session:Flush()
    local data = self.data
    if not data then
        return
    end
    EnsureZone(data)
    local now = time()
    local elapsed = now - data.lastFlush
    data.lastFlush = now
    if elapsed <= 0 then
        return
    end
    local zone = data.zone
    for _, tracker in ns.Trackers:Iterate() do
        if tracker:IsActive() then
            local trackerData = data.trackers[tracker.id]
            if trackerData then
                trackerData.seconds = trackerData.seconds + elapsed
                if zone then
                    local bucket = GetZoneBucket(trackerData, zone)
                    bucket.seconds = bucket.seconds + elapsed
                end
            end
        end
    end
end

function Session:UpdateZone()
    local data = self.data
    if not data then
        return
    end
    local zone = GetCurrentZoneName()
    if not zone or zone == data.zone then
        return
    end
    self:Flush()
    data.zone = zone
    ns:SendMessage("FARMEVER_DATA_UPDATED")
end

function Session:GetZone()
    return self.data and self.data.zone
end

-- Called by trackers with a positive gain.
function Session:AddGain(id, amount)
    local data = self.data
    if not data or type(amount) ~= "number" or amount <= 0 then
        return
    end
    local trackerData = data.trackers[id]
    if not trackerData then
        return
    end
    EnsureZone(data)
    trackerData.amount = trackerData.amount + amount
    if data.zone then
        local bucket = GetZoneBucket(trackerData, data.zone)
        bucket.amount = bucket.amount + amount
    end
    ns:SendMessage("FARMEVER_DATA_UPDATED")
end

-- Starts a new session. The old one is added to history, or the history is
-- cleared together with it when clearHistory is true.
function Session:Reset(clearHistory)
    if not self.data then
        return
    end
    self:Flush()
    if clearHistory then
        ns.History:ClearAll()
    else
        ns.History:LogSession(self.data)
        ns.History:AddTotals(self.data)
    end
    local zone = self.data.zone
    self.data = NewSessionData()
    self.data.zone = zone
    ns.char.session = self.data
    self:EnsureTrackerData()
    ns:SendMessage("FARMEVER_SESSION_RESET")
    ns:SendMessage("FARMEVER_DATA_UPDATED")
end

function Session:GetElapsed()
    if not self.data then
        return 0
    end
    return math.max(0, time() - self.data.start)
end

-- Fills `out` with session, over-time and best-zone values for a tracker.
-- Reuses the caller's table to avoid garbage on every refresh.
function Session:GetStats(id, out)
    local trackerData = self.data and self.data.trackers[id]
    local historyData = ns.History:GetTracker(id, false)

    out.data = trackerData
    out.sessionAmount = trackerData and trackerData.amount or 0
    out.sessionSeconds = trackerData and trackerData.seconds or 0
    out.sessionRate = Util.Rate(out.sessionAmount, out.sessionSeconds)

    out.totalAmount = out.sessionAmount + (historyData and historyData.amount or 0)
    out.totalSeconds = out.sessionSeconds + (historyData and historyData.seconds or 0)
    out.avgRate = Util.Rate(out.totalAmount, out.totalSeconds)

    out.bestZone, out.bestRate = ns.History:GetBestZone(id, trackerData)
    return out
end
