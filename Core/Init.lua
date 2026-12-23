-- Farmever - Core/Init.lua
-- Namespace, event and message dispatch, saved variables and module lifecycle.

local addonName, ns = ...

ns.name = addonName
ns.modules = {}

local GetAddOnMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.version = (GetAddOnMetadata and GetAddOnMetadata(addonName, "Version")) or "dev"

local DB_VERSION = 1

-- ---------------------------------------------------------------------------
-- Modules
-- ---------------------------------------------------------------------------
-- A module may implement:
--   :OnInitialize()        after saved variables are loaded (ADDON_LOADED)
--   :OnEnable(isReload)    on the first PLAYER_ENTERING_WORLD
-- Modules run in the order their files are listed in the TOC.

function ns:NewModule(name)
    local module = { moduleName = name }
    self[name] = module
    self.modules[#self.modules + 1] = module
    return module
end

-- ---------------------------------------------------------------------------
-- Event dispatch: one hidden frame, events registered only while needed.
-- ---------------------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local eventHandlers = {}

local function IsEventValid(event)
    if C_EventUtils and C_EventUtils.IsEventValid then
        return C_EventUtils.IsEventValid(event)
    end
    return true
end

-- Registers func(owner, event, ...) for event. Returns false if the client
-- does not know the event, so optional events never raise errors.
function ns:RegisterEvent(event, owner, func)
    if not IsEventValid(event) then
        return false
    end
    local handlers = eventHandlers[event]
    if not handlers then
        handlers = {}
        eventHandlers[event] = handlers
        eventFrame:RegisterEvent(event)
    end
    handlers[owner] = func
    return true
end

function ns:UnregisterEvent(event, owner)
    local handlers = eventHandlers[event]
    if not handlers then
        return
    end
    handlers[owner] = nil
    if next(handlers) == nil then
        eventHandlers[event] = nil
        eventFrame:UnregisterEvent(event)
    end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local handlers = eventHandlers[event]
    if not handlers then
        return
    end
    for owner, func in pairs(handlers) do
        func(owner, event, ...)
    end
end)

-- ---------------------------------------------------------------------------
-- Internal messages between modules (no game events involved).
--   FARMEVER_DATA_UPDATED      tracked values changed
--   FARMEVER_TRACKERS_CHANGED  a tracker became active or inactive
--   FARMEVER_SETTINGS_CHANGED  a visual setting changed
--   FARMEVER_LOOT_UPDATED      loot counts or item info changed
--   FARMEVER_SESSION_RESET     a new session replaced the old one by hand
-- ---------------------------------------------------------------------------

local messageHandlers = {}

function ns:RegisterMessage(message, owner, func)
    local handlers = messageHandlers[message]
    if not handlers then
        handlers = {}
        messageHandlers[message] = handlers
    end
    handlers[owner] = func
end

function ns:SendMessage(message, ...)
    local handlers = messageHandlers[message]
    if not handlers then
        return
    end
    for owner, func in pairs(handlers) do
        func(owner, message, ...)
    end
end

-- ---------------------------------------------------------------------------
-- Output (local chat frame only; nothing is ever sent to other players).
-- ---------------------------------------------------------------------------

function ns:Print(text)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Farmever|r: " .. tostring(text))
    end
end

-- ---------------------------------------------------------------------------
-- Saved variables
-- ---------------------------------------------------------------------------

ns.defaults = {
    global = {
        dbVersion = DB_VERSION,
        settings = {
            shown = true,
            collapsed = false,
            locked = false,
            lootShown = false,
            view = "all",               -- tracker id or "all"
            font = "Friz Quadrata TT",
            fontSize = 11,
            bgAlpha = 0.6,
            resetHistoryEachSession = true,
            lines = {},                 -- filled from tracker definitions
            -- position = { x = <left>, y = <top> } (set when the frame is moved)
        },
    },
    char = {
        dbVersion = DB_VERSION,
        history = {
            trackers = {},
            log = {},
        },
        -- session = { ... } (managed by Core/Session.lua)
    },
}

local function SanitizeSettings(settings)
    local defaults = ns.defaults.global.settings
    settings.fontSize = ns.Util.Clamp(math.floor(settings.fontSize + 0.5), 8, 16)
    settings.bgAlpha = ns.Util.Clamp(settings.bgAlpha, 0, 1)
    if settings.view ~= "all" and not ns.Trackers:Get(settings.view) then
        settings.view = defaults.view
    end
    if settings.position ~= nil then
        local p = settings.position
        if type(p) ~= "table" or type(p.x) ~= "number" or type(p.y) ~= "number" then
            settings.position = nil
        end
    end
end

local function OnAddonLoaded(_, _, loadedName)
    if loadedName ~= addonName then
        return
    end
    ns:UnregisterEvent("ADDON_LOADED", ns)

    if type(FarmeverDB) ~= "table" then
        FarmeverDB = {}
    end
    if type(FarmeverCharDB) ~= "table" then
        FarmeverCharDB = {}
    end

    ns.Util.CopyDefaults(FarmeverDB, ns.defaults.global)
    ns.Util.CopyDefaults(FarmeverCharDB, ns.defaults.char)
    FarmeverDB.dbVersion = DB_VERSION
    FarmeverCharDB.dbVersion = DB_VERSION

    ns.db = FarmeverDB
    ns.char = FarmeverCharDB
    ns.settings = FarmeverDB.settings

    ns.Trackers:ApplyLineDefaults(ns.settings.lines)
    SanitizeSettings(ns.settings)

    for _, module in ipairs(ns.modules) do
        if module.OnInitialize then
            module:OnInitialize()
        end
    end
end

local enabled = false

local function OnEnteringWorld(_, _, isInitialLogin, isReloadingUi)
    if enabled or not ns.db then
        return
    end
    enabled = true
    ns:UnregisterEvent("PLAYER_ENTERING_WORLD", ns)

    local isReload = (isReloadingUi == true) and (isInitialLogin ~= true)
    for _, module in ipairs(ns.modules) do
        if module.OnEnable then
            module:OnEnable(isReload)
        end
    end
end

ns:RegisterEvent("ADDON_LOADED", ns, OnAddonLoaded)
ns:RegisterEvent("PLAYER_ENTERING_WORLD", ns, OnEnteringWorld)
