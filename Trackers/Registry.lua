-- Farmever - Trackers/Registry.lua
-- Tracker registry and the shared tracker behaviour.
--
-- A tracker is a table created with ns.Trackers:NewTracker(definition):
--   id       unique string, also the key in saved data ("gold", "xp", ...)
--   label    column / tab title
--   order    sort order (lower first)
--   color    optional { r, g, b } for the column title and tab (default gold)
--   lines    ordered list of { key = "...", label = "...", default = true|false }
--
-- and may override:
--   :Enable()                         register its events, set baselines
--   :IsActive()                       whether it is tracking right now
--   :OnSessionData(data)              receives its table in the running session
--   :FormatAmount(value)              format a total
--   :FormatRate(value)                format a per-hour value
--   :GetCustomLineValue(key, stats)   value for tracker-specific lines
--
-- Gains are reported with ns.Session:AddGain(tracker.id, amount). Session,
-- history, best zone and UI then work for the new tracker without changes.

local _, ns = ...

local Util = ns.Util

local Trackers = { list = {}, byId = {} }
ns.Trackers = Trackers

local TrackerMixin = {}

function TrackerMixin:Enable()
    self.active = true
end

function TrackerMixin:IsActive()
    return self.active == true
end

function TrackerMixin:OnSessionData(data)
    self.data = data
end

function TrackerMixin:FormatAmount(value)
    return Util.FormatNumber(value)
end

function TrackerMixin:FormatRate(value)
    return self:FormatAmount(value)
end

function TrackerMixin:GetCustomLineValue()
    return nil
end

-- Common lines every tracker gets for free.
function TrackerMixin:GetLineValue(key, stats)
    if key == "session" then
        return self:FormatAmount(stats.sessionAmount)
    elseif key == "rate" then
        return self:FormatRate(stats.sessionRate)
    elseif key == "total" then
        return self:FormatAmount(stats.totalAmount)
    elseif key == "avg" then
        return self:FormatRate(stats.avgRate)
    elseif key == "bestZone" then
        return stats.bestZone or "-"
    elseif key == "bestRate" then
        return stats.bestZone and self:FormatRate(stats.bestRate) or "-"
    end
    return self:GetCustomLineValue(key, stats) or "-"
end

local function SortByOrder(a, b)
    return (a.order or 100) < (b.order or 100)
end

function Trackers:NewTracker(definition)
    assert(type(definition) == "table" and type(definition.id) == "string", "Farmever: tracker needs an id")
    assert(not self.byId[definition.id], "Farmever: duplicate tracker id " .. definition.id)

    for name, func in pairs(TrackerMixin) do
        if definition[name] == nil then
            definition[name] = func
        end
    end
    definition.lines = definition.lines or {}
    definition.label = definition.label or definition.id

    self.byId[definition.id] = definition
    self.list[#self.list + 1] = definition
    table.sort(self.list, SortByOrder)
    return definition
end

function Trackers:Iterate()
    return ipairs(self.list)
end

function Trackers:Get(id)
    return self.byId[id]
end

function Trackers:Count()
    return #self.list
end

function Trackers:LineKey(trackerId, lineKey)
    return trackerId .. "." .. lineKey
end

-- Adds default visibility for lines that have no saved setting yet.
function Trackers:ApplyLineDefaults(lineSettings)
    for _, tracker in ipairs(self.list) do
        for _, line in ipairs(tracker.lines) do
            local key = self:LineKey(tracker.id, line.key)
            if type(lineSettings[key]) ~= "boolean" then
                lineSettings[key] = line.default ~= false
            end
        end
    end
end
