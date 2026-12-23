-- Farmever - Core/Commands.lua
-- Slash commands and the addon compartment entry. These are the only globals
-- Farmever defines besides its saved variables and its main frame.

local _, ns = ...

local Util = ns.Util

local LOG_LINES = 10

-- The menu anchors to the header when it is visible, otherwise to UIParent.
local function MenuOwner()
    local frame = ns.UI.frame
    if frame and frame:IsVisible() then
        return ns.UI.header
    end
    return UIParent
end

local function PrintHelp()
    ns:Print("Commands (/farmever or /fmv):")
    ns:Print("  (no argument) - show or hide the frame")
    ns:Print("  show | hide - show or hide the frame")
    ns:Print("  config - open the settings menu")
    ns:Print("  loot - show or hide the session loot list")
    ns:Print("  reset - start a new session")
    ns:Print("  resetall - clear session and history")
    ns:Print("  lock | unlock - lock or unlock the frame position")
    ns:Print("  resetpos - move the frame back to the default position")
    ns:Print("  log - print the last sessions")
end

local function PrintLog()
    local log = ns.History:GetLog()
    if #log == 0 then
        ns:Print("No finished sessions logged yet.")
        return
    end
    ns:Print("Last sessions (newest first):")
    for i = #log, math.max(1, #log - LOG_LINES + 1), -1 do
        local entry = log[i]
        local parts = {}
        for _, tracker in ns.Trackers:Iterate() do
            local amount = type(entry.amounts) == "table" and entry.amounts[tracker.id]
            if amount then
                parts[#parts + 1] = tracker.label .. " " .. tracker:FormatAmount(amount)
            end
        end
        ns:Print(string.format("  %s  %s  %s",
            date("%Y-%m-%d %H:%M", tonumber(entry.start) or 0),
            Util.FormatClock(entry.duration),
            #parts > 0 and table.concat(parts, ", ") or "-"))
    end
end

local commands = {
    show = function() ns.UI:SetShown(true) end,
    hide = function() ns.UI:SetShown(false) end,
    config = function() ns.SettingsMenu:Open(MenuOwner()) end,
    loot = function() ns.LootWindow:Toggle() end,
    reset = function()
        ns.Session:Reset(false)
        ns:Print("New session started.")
    end,
    resetall = function()
        ns.Session:Reset(true)
        ns:Print("Session and history cleared.")
    end,
    lock = function()
        ns.settings.locked = true
        ns:Print("Frame locked.")
    end,
    unlock = function()
        ns.settings.locked = false
        ns:Print("Frame unlocked.")
    end,
    resetpos = function()
        ns.UI:ResetPosition()
        ns:Print("Frame position reset.")
    end,
    log = PrintLog,
    help = PrintHelp,
}
commands.settings = commands.config
commands.options = commands.config

SLASH_FARMEVER1 = "/farmever"
SLASH_FARMEVER2 = "/fmv"
SlashCmdList.FARMEVER = function(input)
    if not ns.Session.data then
        ns:Print("Not ready yet.")
        return
    end
    local command = string.lower(strtrim(input or ""))
    if command == "" then
        ns.UI:Toggle()
        return
    end
    local handler = commands[command]
    if handler then
        handler()
    else
        PrintHelp()
    end
end

-- Addon compartment (the addon list button by the minimap).
-- Modern clients pass (addonName, menuInputData, menu) with the mouse button
-- in menuInputData.buttonName; older ones passed (addonName, buttonName).
function Farmever_OnAddonCompartmentClick(_, input)
    if not ns.Session.data then
        return
    end
    local mouseButton = type(input) == "table" and input.buttonName or input
    if mouseButton == "RightButton" then
        -- Open after the compartment menu has finished closing.
        C_Timer.After(0, function()
            ns.SettingsMenu:Open(MenuOwner())
        end)
    else
        ns.UI:Toggle()
    end
end
