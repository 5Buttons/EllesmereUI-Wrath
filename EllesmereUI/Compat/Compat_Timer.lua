--------------------------------------------------------------------------------
--  Compat_Timer.lua  (3.3.5a backport)
--  C_Timer.After / NewTimer / NewTicker on one shared OnUpdate driver.
--
--  Retail semantics kept:
--    * After(0, f) runs on the next frame, never synchronously.
--    * A timer created inside a callback first runs on a LATER frame.
--    * One failing callback reports through geterrorhandler() and does not
--      stop the other timers.
--    * NewTicker(sec, f, n): f(ticker) n times (forever when n is nil);
--      handle:Cancel() / handle:IsCancelled() on both handle kinds.
--------------------------------------------------------------------------------
if not EUI_CLIENT_335 then return end
local C = EUI_COMPAT

local GetTime, xpcall, geterrorhandler = GetTime, xpcall, geterrorhandler
local type, error = type, error

local active = {}   -- timers being driven this frame
local nActive = 0
local pending = {}  -- created since the last frame
local nPending = 0

local driver = CreateFrame("Frame")
driver:Hide()

local function errh(err) return geterrorhandler()(err) end

local Handle = {}
Handle.__index = Handle
function Handle:Cancel() self._cancelled = true end
function Handle:IsCancelled() return self._cancelled == true end

local function Schedule(t)
    nPending = nPending + 1
    pending[nPending] = t
    driver:Show()
end

local function Run(t)
    local cb = t._cb
    if t._isHandle then
        -- return xpcall(function() cb(t) end, errh)
        local run = t._run   -- one closure per handle, not one per fire
        if not run then
            run = function() return cb(t) end
            t._run = run
        end
        return xpcall(run, errh)
    end
    return xpcall(cb, errh)
end

driver:SetScript("OnUpdate", function(self)
    -- Adopt timers created since the last frame.
    for i = 1, nPending do
        nActive = nActive + 1
        active[nActive] = pending[i]
        pending[i] = nil
    end
    nPending = 0

    local now = GetTime()
    local i = 1
    while i <= nActive do
        local t = active[i]
        local done = t._cancelled
        if not done and now >= t._at then
            Run(t)
            if t._iterations then
                t._iterations = t._iterations - 1
                if t._iterations <= 0 then done = true end
            end
            if not done and t._interval and not t._cancelled then
                t._at = now + t._interval
            else
                done = true
            end
        end
        if done or t._cancelled then
            active[i] = active[nActive]
            active[nActive] = nil
            nActive = nActive - 1
        else
            i = i + 1
        end
    end

    if nActive == 0 and nPending == 0 then self:Hide() end
end)

local C_Timer = C.NS("C_Timer")

function C_Timer.After(seconds, callback)
    if type(callback) ~= "function" then error("C_Timer.After: callback must be a function", 2) end
    Schedule({ _at = GetTime() + (seconds or 0), _cb = callback })
end

function C_Timer.NewTimer(seconds, callback)
    if type(callback) ~= "function" then error("C_Timer.NewTimer: callback must be a function", 2) end
    local t = setmetatable({ _at = GetTime() + (seconds or 0), _cb = callback, _isHandle = true }, Handle)
    Schedule(t)
    return t
end

function C_Timer.NewTicker(seconds, callback, iterations)
    if type(callback) ~= "function" then error("C_Timer.NewTicker: callback must be a function", 2) end
    seconds = seconds or 0
    local t = setmetatable({
        _at = GetTime() + seconds, _cb = callback, _isHandle = true,
        _interval = seconds, _iterations = iterations,
    }, Handle)
    Schedule(t)
    return t
end
