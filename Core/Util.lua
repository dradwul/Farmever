-- Farmever - Core/Util.lua
-- Pure helpers: formatting, safe math, defaults, fonts. No game state is changed here.

local _, ns = ...

local Util = {}
ns.Util = Util

local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local format = string.format
local issecretvalue = issecretvalue

-- Rates use at least this many seconds as divisor, so a single early gain
-- does not show an absurd per-hour value during the first minute.
Util.MIN_RATE_SECONDS = 60

-- A zone needs at least this much tracked time before it can be "best zone".
Util.BEST_ZONE_MIN_SECONDS = 300

-- ---------------------------------------------------------------------------
-- Safety
-- ---------------------------------------------------------------------------

-- True when the client hands us a restricted ("secret") value that addon
-- code must not do arithmetic or comparisons on.
function Util.IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) == true
end

function Util.Clamp(value, low, high)
    if type(value) ~= "number" or value ~= value then
        return low
    end
    return max(low, min(high, value))
end

-- Per-hour rate with division-by-zero and early-spike protection.
function Util.Rate(amount, seconds)
    if type(amount) ~= "number" or amount <= 0 then
        return 0
    end
    if type(seconds) ~= "number" then
        seconds = 0
    end
    return amount / max(seconds, Util.MIN_RATE_SECONDS) * 3600
end

-- Fills missing keys in dst from src and replaces values of the wrong type.
function Util.CopyDefaults(dst, src)
    for key, value in pairs(src) do
        if type(value) == "table" then
            if type(dst[key]) ~= "table" then
                dst[key] = {}
            end
            Util.CopyDefaults(dst[key], value)
        elseif dst[key] == nil or type(dst[key]) ~= type(value) then
            dst[key] = value
        end
    end
    return dst
end

-- ---------------------------------------------------------------------------
-- Formatting (ASCII only, so every font renders it)
-- ---------------------------------------------------------------------------

local GOLD_SUFFIX = "|cffffd100g|r"
local SILVER_SUFFIX = "|cffc7c7cfs|r"
local COPPER_SUFFIX = "|cffeda55fc|r"

function Util.FormatNumber(value)
    value = floor((tonumber(value) or 0) + 0.5)
    local sign = value < 0 and "-" or ""
    local digits = tostring(abs(value))
    local grouped = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    grouped = grouped:gsub("^,", "")
    return sign .. grouped
end

function Util.FormatShort(value)
    value = tonumber(value) or 0
    local absValue = abs(value)
    if absValue >= 1000000 then
        return format("%.2fM", value / 1000000)
    elseif absValue >= 10000 then
        return format("%.1fk", value / 1000)
    end
    return Util.FormatNumber(value)
end

-- Copper to a compact "12g 34s" / "34s 56c" / "56c" string.
function Util.FormatMoney(copper)
    copper = floor((tonumber(copper) or 0) + 0.5)
    local sign = ""
    if copper < 0 then
        sign = "-"
        copper = -copper
    end
    local gold = floor(copper / 10000)
    local silver = floor((copper % 10000) / 100)
    local rest = copper % 100
    if gold > 0 then
        return format("%s%s%s %d%s", sign, Util.FormatNumber(gold), GOLD_SUFFIX, silver, SILVER_SUFFIX)
    elseif silver > 0 then
        return format("%s%d%s %d%s", sign, silver, SILVER_SUFFIX, rest, COPPER_SUFFIX)
    end
    return format("%s%d%s", sign, rest, COPPER_SUFFIX)
end

-- Seconds to "h:mm:ss" (or "m:ss" below one hour).
function Util.FormatClock(seconds)
    seconds = max(0, floor(tonumber(seconds) or 0))
    local hours = floor(seconds / 3600)
    local minutes = floor((seconds % 3600) / 60)
    local secs = seconds % 60
    if hours > 0 then
        return format("%d:%02d:%02d", hours, minutes, secs)
    end
    return format("%d:%02d", minutes, secs)
end

-- Seconds to a rough "1h 05m" / "12m" / "<1m" estimate.
function Util.FormatDuration(seconds)
    seconds = tonumber(seconds) or 0
    if seconds ~= seconds or seconds < 0 then
        return "-"
    end
    if seconds >= 100 * 3600 then
        return ">99h"
    end
    local hours = floor(seconds / 3600)
    local minutes = floor((seconds % 3600) / 60)
    if hours > 0 then
        return format("%dh %02dm", hours, minutes)
    elseif minutes > 0 then
        return format("%dm", minutes)
    end
    return "<1m"
end

-- ---------------------------------------------------------------------------
-- Fonts: built-in client fonts, plus LibSharedMedia fonts if another addon
-- already provides that library (Farmever does not embed it).
-- ---------------------------------------------------------------------------

Util.FONTS = {
    { name = "Friz Quadrata TT", path = "Fonts\\FRIZQT__.TTF" },
    { name = "Arial Narrow", path = "Fonts\\ARIALN.TTF" },
    { name = "Skurri", path = "Fonts\\skurri.ttf" },
    { name = "Morpheus", path = "Fonts\\MORPHEUS.TTF" },
}

Util.FALLBACK_FONT = "Fonts\\FRIZQT__.TTF"

local function GetSharedMedia()
    if LibStub then
        return LibStub("LibSharedMedia-3.0", true)
    end
    return nil
end

-- Returns a list of font names. Built-ins first, then shared media extras.
function Util.GetFontNames()
    local names, seen = {}, {}
    for _, font in ipairs(Util.FONTS) do
        names[#names + 1] = font.name
        seen[font.name] = true
    end
    local media = GetSharedMedia()
    if media then
        local list = media:List("font")
        if type(list) == "table" then
            for _, name in ipairs(list) do
                if type(name) == "string" and not seen[name] then
                    names[#names + 1] = name
                    seen[name] = true
                end
            end
        end
    end
    return names
end

function Util.GetFontPath(name)
    for _, font in ipairs(Util.FONTS) do
        if font.name == name then
            return font.path
        end
    end
    local media = GetSharedMedia()
    if media then
        local path = media:Fetch("font", name, true)
        if type(path) == "string" then
            return path
        end
    end
    return STANDARD_TEXT_FONT or Util.FALLBACK_FONT
end
