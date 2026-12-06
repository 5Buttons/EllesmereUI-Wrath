if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EllesmereUIQoL_AutoLogging.lua
--  Toggles combat logging on zone transitions based on instance type/difficulty.
-------------------------------------------------------------------------------

-- 3.3.5 triggers. Raid key stays logNormal and the heroic-dungeon key stays
-- log5pp so saved settings carry over.
local TRIGGER_DEFAULTS = {
    logNormal   = true,   -- raids
    log5pp      = true,   -- heroic dungeons
    logDungeon  = false,  -- normal dungeons
    logArena    = true,
    delaystop   = true,
}

local function GetTrigger(c, key)
    local v = c[key]
    if v == nil then return TRIGGER_DEFAULTS[key] end
    return v
end

local function Cfg()
    if not EllesmereUIDB then return {} end
    EllesmereUIDB.autoLogging = EllesmereUIDB.autoLogging or {}
    return EllesmereUIDB.autoLogging
end

local function ZoneShouldBeLogged()
    local c = Cfg()
    if not c.enabled then return false end

    local _, zoneType, diff = GetInstanceInfo()
    if zoneType == "raid" then return GetTrigger(c, "logNormal") end
    if zoneType == "party" then
        -- 3.3.5 dungeon difficulty: 1 = normal, 2 = heroic
        if diff == 2 then return GetTrigger(c, "log5pp") end
        return GetTrigger(c, "logDungeon")
    end
    if zoneType == "arena" then return GetTrigger(c, "logArena") end
    return false
end

local STOP_DELAY_SECONDS = 30

local wasLogging = false
local _stopTimer  = nil

local function CancelStopTimer()
    if _stopTimer then _stopTimer:Cancel(); _stopTimer = nil end
end

local function ApplyLoggingState()
    local shouldLog = ZoneShouldBeLogged()
    if shouldLog then
        CancelStopTimer()
        LoggingCombat(true)
    elseif wasLogging and LoggingCombat() then
        local c = Cfg()
        local delay = GetTrigger(c, "delaystop")
        if delay and not _stopTimer then
            _stopTimer = C_Timer.NewTimer(STOP_DELAY_SECONDS, function()
                _stopTimer = nil
                if LoggingCombat() then LoggingCombat(false) end
            end)
        elseif not delay then
            LoggingCombat(false)
        end
    end
    wasLogging = shouldLog
end

local events = {
    ZONE_CHANGED_NEW_AREA = function() C_Timer.After(2, ApplyLoggingState) end,
}

-- Zone events are registered only while the feature is enabled, so a disabled
-- feature costs nothing on zone changes. The options toggle calls
-- _EUI_AutoLogging_Check, which re-syncs registration AND applies the logging
-- state immediately (disabling mid-instance still stops an active log).
local logFrame = CreateFrame("Frame")
local _eventsRegistered = false
local function SyncEventRegistration()
    local want = Cfg().enabled and true or false
    if want == _eventsRegistered then return end
    _eventsRegistered = want
    for ev in pairs(events) do
        if want then logFrame:RegisterEvent(ev) else logFrame:UnregisterEvent(ev) end
    end
end

_G._EUI_AutoLogging_Check = function()
    SyncEventRegistration()
    ApplyLoggingState()
end

logFrame:RegisterEvent("PLAYER_LOGIN")
logFrame:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        SyncEventRegistration()
        C_Timer.After(2, ApplyLoggingState)
    elseif events[event] then
        events[event]()
    end
end)
