if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
if not EllesmereUI then return end
-------------------------------------------------------------------------------
--  EllesmereUIForeverEssentials_PetSummon.lua  (3.3.5a rewrite)
--  Auto Summon Pet: once the game takes the companion pet away (death,
--  loading screen, taxi, vehicle...), summons one again a moment later: the
--  last one this character had out, or a random one when none is known. A pet
--  the player dismisses stays dismissed until they summon one again. Never in
--  combat, dungeons, raids, PvP, stealth or while mounted.
--
--  3.3.5 has no Pet Journal: the pets are the Companions tab's critters
--  (GetCompanionInfo("CRITTER", i)), so there are no favorites to pick from.
--  The last pet is kept per character by its spell ID (indexes shift as pets
--  are learned). The player's dismissals are DismissCompanion("CRITTER"),
--  read from hooksecurefunc; one from an action bar runs in the client, so
--  that pet comes back at the next of the events below. Events and hooks only
--  exist once the feature has been on.
-------------------------------------------------------------------------------
local _, module = ...
local DELAY = 2  -- seconds after a trigger: lets a load, landing or resurrection settle
local CRITTER = "CRITTER"

-- Settings live in EllesmereUIDB.petSummon; unset keys read these.
--   enabled                 Auto Summon Pet
-- Per character, in the roster (EllesmereUI.CharData "petSummon"):
--   last = the spell ID of the pet last out,
--   dismissed = the player put the pet away (until they summon one)
local F = module.Feature("petSummon", { enabled = false })
local IsEnabled = F.Enabled

-- This character's settings; nil until written, unless create.
local function CharCfg(create)
    return EllesmereUI.CharData("petSummon", create)
end

-- The critter out: its index and spell ID, nil when none is.
local function Summoned()
    for i = 1, GetNumCompanions(CRITTER) do
        local _, _, spellID, _, out = GetCompanionInfo(CRITTER, i)
        if out then return i, spellID end
    end
end

local function IndexOf(spellID)
    if not spellID then return end
    for i = 1, GetNumCompanions(CRITTER) do
        if select(3, GetCompanionInfo(CRITTER, i)) == spellID then return i end
    end
end

local ev = CreateFrame("Frame")
local timer
local hooked = false
local userDismissed = false  -- the player put the pet away themselves (also kept per character)

-- The dismissal outlives a reload or a relog: written only when it changes.
local function SetDismissed(on)
    if userDismissed == on then return end
    userDismissed = on
    local c = CharCfg(on)
    if c then c.dismissed = on or nil end
end

local function CanSummonNow()
    if UnitIsDeadOrGhost("player") or UnitOnTaxi("player")
       or UnitInVehicle("player") or IsMounted() or IsStealthed() then
        return false
    end
    local _, kind = IsInInstance()
    return kind ~= "party" and kind ~= "raid" and kind ~= "pvp" and kind ~= "arena"
end

local Queue

-- Each blocker above has an event that queues again once it lifts; combat
-- waits for its end on the combat queue.
local function Summon()
    timer = nil
    if not IsEnabled() or userDismissed or Summoned() then return end
    local n = GetNumCompanions(CRITTER)
    if n == 0 then return end
    if InCombatLockdown() then
        EllesmereUI.CombatQueue.Defer("PetSummon", Queue)
        return
    end
    if not CanSummonNow() then return end
    -- A cast or a channel (a fishing line): again once it stops.
    if UnitCastingInfo("player") or UnitChannelInfo("player") then
        ev:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
        ev:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
        return
    end
    local c = CharCfg()
    CallCompanion(CRITTER, IndexOf(c and c.last) or math.random(n))
end

Queue = function()
    if timer then timer:Cancel() end
    timer = C_Timer.NewTimer(DELAY, Summon)
end

-- After which a missing pet may come back (COMPANION_UPDATE: a pet or mount
-- changed, also other players' pets).
local EVENTS = {
    "COMPANION_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_ALIVE",
    "PLAYER_UNGHOST", "PLAYER_CONTROL_GAINED", "UNIT_EXITED_VEHICLE",
    "UPDATE_STEALTH",
}

ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "COMPANION_UPDATE" then
        local _, spellID = Summoned()
        if spellID then
            SetDismissed(false)
            local c = CharCfg(true)
            if c then c.last = spellID end
            return
        end
    elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        ev:UnregisterEvent("UNIT_SPELLCAST_STOP")
        ev:UnregisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
    elseif event == "UNIT_EXITED_VEHICLE" and arg1 ~= "player" then
        return
    end
    if not userDismissed then Queue() end
end)

-- The player's own dismissal (the Companions tab's button, a macro).
local function OnDismiss(kind)
    if kind == CRITTER then SetDismissed(true) end
end

-------------------------------------------------------------------------------
--  Apply
-------------------------------------------------------------------------------
-- Login and the options toggle; takes effect immediately in both directions.
-- fresh: the player just turned it on, which also ends an earlier dismissal.
local function ApplyPetSummon(fresh)
    local on = IsEnabled()
    for i = 1, #EVENTS do
        if on then ev:RegisterEvent(EVENTS[i]) else ev:UnregisterEvent(EVENTS[i]) end
    end
    if not on then
        ev:UnregisterEvent("UNIT_SPELLCAST_STOP")
        ev:UnregisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
        if timer then timer:Cancel(); timer = nil end
        return
    end
    if not hooked then
        hooked = true
        hooksecurefunc("DismissCompanion", OnDismiss)
    end
    -- A dismissal from an earlier session holds until a pet is out again.
    local c = CharCfg()
    if c and c.dismissed and (Summoned() or fresh) then c.dismissed = nil end
    userDismissed = (c and c.dismissed) and true or false
    Queue()
end

-- Options-page entry points.
EllesmereUI._PetSummon = {
    Get = F.Get,
    Cfg = F.Cfg,
    Apply = ApplyPetSummon,
}

F.Start(ApplyPetSummon)
