-- Farmever - UI/SettingsMenu.lua
-- Compact settings dropdown built with Blizzard's MenuUtil (no options window).

local _, ns = ...

local Util = ns.Util

local SettingsMenu = {}
ns.SettingsMenu = SettingsMenu

local FONT_SIZES = { 9, 10, 11, 12, 13, 14 }
local OPACITY_STEPS = { 0, 0.2, 0.4, 0.6, 0.8, 1 }
local FONT_MENU_MAX_HEIGHT = 300

local function SettingsChanged()
    ns:SendMessage("FARMEVER_SETTINGS_CHANGED")
end

-- Keeps the menu open after a click, so several options can be changed.
local function KeepOpen()
    return MenuResponse and MenuResponse.Refresh or nil
end

local function SetTooltip(description, title, text)
    if description and description.SetTooltip then
        description:SetTooltip(function(tooltip)
            tooltip:SetText(title, 1, 1, 1)
            tooltip:AddLine(text, 0.8, 0.8, 0.8, true)
        end)
    end
end

local function IsMenuAvailable()
    if MenuUtil and MenuUtil.CreateContextMenu then
        return true
    end
    ns:Print("The settings menu is not available on this client. Type /farmever help for commands.")
    return false
end

local function AddLineOptions(root, settings)
    local linesMenu = root:CreateButton("Visible lines")
    for _, tracker in ns.Trackers:Iterate() do
        local trackerMenu = linesMenu:CreateButton(tracker.label)
        for _, line in ipairs(tracker.lines) do
            local key = ns.Trackers:LineKey(tracker.id, line.key)
            trackerMenu:CreateCheckbox(line.label,
                function() return settings.lines[key] == true end,
                function()
                    settings.lines[key] = not settings.lines[key]
                    SettingsChanged()
                    return KeepOpen()
                end)
        end
    end
end

local function AddFontOptions(root, settings)
    local fontMenu = root:CreateButton("Font")
    for _, name in ipairs(Util.GetFontNames()) do
        fontMenu:CreateRadio(name,
            function() return settings.font == name end,
            function()
                settings.font = name
                SettingsChanged()
                return KeepOpen()
            end)
    end
    if fontMenu.SetScrollMode then
        fontMenu:SetScrollMode(FONT_MENU_MAX_HEIGHT)
    end

    local sizeMenu = root:CreateButton("Font size")
    for _, size in ipairs(FONT_SIZES) do
        sizeMenu:CreateRadio(tostring(size),
            function() return settings.fontSize == size end,
            function()
                settings.fontSize = size
                SettingsChanged()
                return KeepOpen()
            end)
    end
end

local function AddOpacityOptions(root, settings)
    local opacityMenu = root:CreateButton("Background opacity")
    for _, alpha in ipairs(OPACITY_STEPS) do
        opacityMenu:CreateRadio(string.format("%d%%", math.floor(alpha * 100 + 0.5)),
            function() return math.abs(settings.bgAlpha - alpha) < 0.01 end,
            function()
                settings.bgAlpha = alpha
                SettingsChanged()
                return KeepOpen()
            end)
    end
end

local function AddResetButtons(root)
    root:CreateButton("Reset session", function()
        ns.Session:Reset(false)
        ns:Print("New session started.")
    end)
    local resetAll = root:CreateButton("Reset session and history", function()
        ns.Session:Reset(true)
        ns:Print("Session and history cleared.")
    end)
    SetTooltip(resetAll, "Reset session and history",
        "Clears the running session, over-time totals, best zones and the session log for this character.")
end

function SettingsMenu:Build(root)
    local settings = ns.settings

    root:CreateTitle("Farmever")
    AddLineOptions(root, settings)
    AddFontOptions(root, settings)
    AddOpacityOptions(root, settings)

    root:CreateDivider()
    local resetEach = root:CreateCheckbox("Reset history each session",
        function() return settings.resetHistoryEachSession == true end,
        function()
            settings.resetHistoryEachSession = not settings.resetHistoryEachSession
            return KeepOpen()
        end)
    SetTooltip(resetEach, "Reset history each session",
        "On: totals, averages and best zones start over at every login.\n"
            .. "Off: they keep adding up across logins.\nTakes effect at the next login.")

    root:CreateCheckbox("Lock position",
        function() return settings.locked == true end,
        function()
            settings.locked = not settings.locked
            return KeepOpen()
        end)

    root:CreateDivider()
    AddResetButtons(root)
    root:CreateButton("Hide frame", function()
        ns.UI:SetShown(false)
        ns:Print("Frame hidden. Type /farmever to show it again.")
    end)

    root:CreateDivider()
    root:CreateTitle("|cff808080Farmever v" .. ns.version .. "|r")
end

function SettingsMenu:Open(owner)
    if not IsMenuAvailable() then
        return
    end
    MenuUtil.CreateContextMenu(owner or UIParent, function(_, root)
        SettingsMenu:Build(root)
    end)
end

function SettingsMenu:OpenReset(owner)
    if not IsMenuAvailable() then
        return
    end
    MenuUtil.CreateContextMenu(owner or UIParent, function(_, root)
        root:CreateTitle("Reset")
        AddResetButtons(root)
    end)
end
