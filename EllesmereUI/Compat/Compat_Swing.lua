--------------------------------------------------------------------------------
--  Compat_Swing.lua  (3.3.5a backport)
--
--  WoW Forever's swing API for the Resource Bars swing timer: the
--  PLAYER_SWING(swingDuration, swingType) event, C_SwingTimer and
--  Enum.PlayerSwingType. 3.3.5 has none of it; the swings come from the
--  combat log as classic swing timers read them:
--    melee   the player's SWING_DAMAGE / SWING_MISSED, and the abilities that
--            take the place of the next main-hand swing (Heroic Strike,
--            Cleave, Maul, Raptor Strike); with two weapons the swing goes to
--            the hand whose swing is due sooner, an overdue one counting as due
--            now (Quartz's rule)
--    ranged  Auto Shot and Shoot (wands) succeeding (UNIT_SPELLCAST_SUCCEEDED)
--  swingDuration is the hand's current speed (UnitAttackSpeed /
--  UnitRangedDamage). There is no swing range check here: EnableRangeCheck
--  does nothing, IsTargetWithinSwingRange answers nil (no check possible) and
--  PLAYER_SWING_RANGE_UPDATE never fires.
--------------------------------------------------------------------------------
local C = EUI_COMPAT
if not C then return end
local env = EUI_ENV

local MAIN, OFF, RANGED = 0, 1, 2
env.Enum.PlayerSwingType = { MainHand = MAIN, OffHand = OFF, Ranged = RANGED }

local ST = C.NS("C_SwingTimer")
ST.EnableRangeCheck = function() end
ST.IsTargetWithinSwingRange = function() return nil end

-- Spell names (any rank) that replace the next main-hand swing, and the
-- ranged auto attacks.
local NEXT_SWING, AUTO_RANGED = {}, {}
local function Names(set, ids)
    for i = 1, #ids do
        local n = GetSpellInfo(ids[i])
        if n then set[n] = true end
    end
end

local nextMain, nextOff = 0, 0
local function Fire(duration, kind)
    if duration and duration > 0 then C.FireSynthetic("PLAYER_SWING", duration, kind) end
end

local function MeleeSwing(forceMain)
    local main, off = UnitAttackSpeed("player")
    local now = GetTime()
    -- Time until each hand's swing is due; an overdue one is due now.
    local dMain, dOff = nextMain - now, nextOff - now
    if dMain < 0 then dMain = 0 end
    if dOff < 0 then dOff = 0 end
    if not forceMain and off and off > 0 and dOff < dMain then
        nextOff = now + off
        Fire(off, OFF)
    else
        nextMain = now + (main or 0)
        Fire(main, MAIN)
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
f:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
f:RegisterEvent("PLAYER_LEAVE_COMBAT")
local me
f:SetScript("OnEvent", function(_, event, a1, a2, a3, ...)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        -- a1 timestamp, a2 subevent, a3 source GUID
        if not me then me = UnitGUID("player") end
        if a3 ~= me then return end
        if a2 == "SWING_DAMAGE" or a2 == "SWING_MISSED" then
            MeleeSwing(false)
        elseif a2 == "SPELL_DAMAGE" or a2 == "SPELL_MISSED" then
            local spellName = select(7, ...)   -- srcName srcFlags dst dstName dstFlags spellId spellName
            if spellName and NEXT_SWING[spellName] then MeleeSwing(true) end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- a1 unit, a2 spell name
        if a1 == "player" and a2 and AUTO_RANGED[a2] then
            Fire((UnitRangedDamage("player")), RANGED)
        end
    elseif event == "PLAYER_LEAVE_COMBAT" then
        nextMain, nextOff = 0, 0
    elseif event == "PLAYER_LOGIN" then
        me = UnitGUID("player")
        -- Heroic Strike, Cleave, Maul, Raptor Strike; Auto Shot, Shoot.
        Names(NEXT_SWING, { 78, 845, 6807, 2973 })
        Names(AUTO_RANGED, { 75, 5019 })
    end
end)
