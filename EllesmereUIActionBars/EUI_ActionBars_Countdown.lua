if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_ActionBars_Countdown.lua (3.3.5a)
--
--  The 3.3.5 client draws no numbers on Cooldown frames and has no
--  OnCooldownDone script. Each button cooldown gets a text on an overlay frame
--  above the swipe; one shared 10 Hz ticker walks the running ones, writes the
--  text (profile "Show Cooldown Numbers", the retail countdownForCooldowns
--  CVar's role) and fires the done edge that repaints desaturate / on-cooldown
--  alpha. Styled by the Cooldown Numbers font settings
--  (CooldownFonts.ApplyToFrame finds cdText).
--
--  3.3.5 clears a cooldown with Hide() (CooldownFrame_SetTimer), not with a
--  zero SetCooldown, so a hidden cooldown also ends its countdown.
-------------------------------------------------------------------------------
local _, ns = ...

local EFD = ns.EFD
local EAB = ns.EAB
local I = ns._internals
local ceil, pairs, next, tonumber, tostring = math.ceil, pairs, next, tonumber, tostring

local running = {}      -- [cdFrame] = end time
local ticker
local acc = 0
local MIN_TEXT = 2      -- GCD swipes get no number, as on retail

function ns.CooldownNumbersOn()
    local p = EAB.db and EAB.db.profile
    return not (p and p.showCooldownNumbers == false)
end

local function Format(rem)
    if rem >= 86400 then return ceil(rem / 86400) .. "d" end
    if rem >= 3600 then return ceil(rem / 3600) .. "h" end
    if rem >= 60 then return ceil(rem / 60) .. "m" end
    return tostring(ceil(rem))
end

local function Finish(cd)
    running[cd] = nil
    local cfd = EFD(cd)
    cfd.cdLastText = nil
    if cfd.cdText then cfd.cdText:SetText("") end
    local b = cd:GetParent()
    if b and EAB._RefreshCooldownVisuals then EAB._RefreshCooldownVisuals(b) end
end

local function Tick(self, elapsed)
    acc = acc + elapsed
    if acc < 0.1 then return end
    acc = 0
    local now, on = GetTime(), ns.CooldownNumbersOn()
    for cd, endAt in pairs(running) do
        local rem = endAt - now
        if rem <= 0 or not cd:IsShown() then
            Finish(cd)
        else
            local cfd = EFD(cd)
            local txt = (on and cfd.cdShowText and not cd.noCooldownCount) and Format(rem) or ""
            if cfd.cdLastText ~= txt then
                cfd.cdLastText = txt
                cfd.cdText:SetText(txt)
            end
        end
    end
    if next(running) == nil then self:Hide() end
end

local function OnSetCooldown(cd, start, duration)
    start, duration = tonumber(start) or 0, tonumber(duration) or 0
    if duration <= 0 or start <= 0 then
        if running[cd] then Finish(cd) end
        return
    end
    local cfd = EFD(cd)
    running[cd] = start + duration
    cfd.cdShowText = duration >= MIN_TEXT
    cfd.cdLastText = nil
    if not ticker then
        ticker = CreateFrame("Frame")
        ticker:SetScript("OnUpdate", Tick)
    end
    acc = 1   -- paint on the next frame
    ticker:Show()
end

-- Repaint every running countdown now (the option toggle).
function EAB.RefreshCountdowns()
    for cd in pairs(running) do EFD(cd).cdLastText = nil end
    if ticker and next(running) then
        acc = 1
        ticker:Show()
    end
end

function ns.AttachCountdown(cd)
    if not cd then return end
    local cfd = EFD(cd)
    if cfd.cdText then return end
    local holder = CreateFrame("Frame", nil, cd)
    holder:SetAllPoints(cd)
    holder:SetFrameLevel(cd:GetFrameLevel() + 2)
    local fs = holder:CreateFontString(nil, "OVERLAY")
    fs:SetFont(I.FONT_PATH or STANDARD_TEXT_FONT, 12, "OUTLINE")
    fs:SetPoint("CENTER", cd, "CENTER", 0, 0)
    cfd.cdText = fs
    hooksecurefunc(cd, "SetCooldown", OnSetCooldown)
end
