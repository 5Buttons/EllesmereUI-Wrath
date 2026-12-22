--------------------------------------------------------------------------------
--  Compat_Events.lua  (3.3.5a backport)
--
--  Per-frame event shim, installed by the env CreateFrame on every frame
--  EllesmereUI creates (never on protected frames: secure code calling an
--  addon-owned RegisterEvent would taint its execution path). It gives those
--  frames retail event behaviour:
--
--    * RegisterUnitEvent(event, unit1, unit2): native register + arg1 filter.
--    * Retail event names mapped onto 3.3.5 ones (ALIAS), one-to-many:
--      UNIT_POWER_UPDATE -> UNIT_MANA/UNIT_RAGE/..., GROUP_ROSTER_UPDATE ->
--      PARTY_MEMBERS_CHANGED + RAID_ROSTER_UPDATE, ...
--    * Same-name events whose payload changed (TRANSFORM): UNIT_SPELLCAST_*,
--      UNIT_AURA (updateInfo), COMBAT_LOG_EVENT_UNFILTERED (no args +
--      CombatLogGetCurrentEventInfo), PLAYER_ENTERING_WORLD.
--    * Synthetic events computed centrally (SYNTH): GROUP_JOINED/LEFT,
--      BAG_UPDATE_DELAYED, PLAYER_MOUNT_DISPLAY_CHANGED,
--      PLAYER_INTERACTION_MANAGER_FRAME_SHOW/HIDE, GLOBAL_MOUSE_DOWN/UP,
--      PLAYER_STARTED/STOPPED_MOVING, and NAME_PLATE_* without awesome_wotlk
--      (fired by the nameplate backend through EUI_COMPAT.FireSynthetic).
--    * Retail-only events with no equivalent (DROP) are accepted and never fire.
--
--  The frame's OnEvent handler is stored privately; the native script is a
--  dispatcher that fans each real event out to the retail names subscribed.
--------------------------------------------------------------------------------
if not EUI_CLIENT_335 then return end
local C = EUI_COMPAT

local pairs, next, select, type, pcall, wipe = pairs, next, select, type, pcall, wipe
local setmetatable = setmetatable

--------------------------------------------------------------------------------
--  Tables
--------------------------------------------------------------------------------
local POWER_TOKEN = {
    UNIT_MANA = "MANA", UNIT_RAGE = "RAGE", UNIT_ENERGY = "ENERGY",
    UNIT_FOCUS = "FOCUS", UNIT_RUNIC_POWER = "RUNIC_POWER", UNIT_HAPPINESS = "HAPPINESS",
    UNIT_MAXMANA = "MANA", UNIT_MAXRAGE = "RAGE", UNIT_MAXENERGY = "ENERGY",
    UNIT_MAXFOCUS = "FOCUS", UNIT_MAXRUNIC_POWER = "RUNIC_POWER", UNIT_MAXHAPPINESS = "HAPPINESS",
}
local function xPower(real, unit) return unit, POWER_TOKEN[real] end
local function xNone() end
local function xPlayer() return "player" end
local function xUnitOnly(real, unit) return unit end

-- INSPECT_TALENT_READY carries no GUID: the last NotifyInspect target's stands in.
local inspectGUID
hooksecurefunc("NotifyInspect", function(unit) inspectGUID = UnitGUID(unit) end)
local function xInspect() return inspectGUID end

local ALIAS = {
    INSPECT_READY = { reals = { "INSPECT_TALENT_READY" }, xform = xInspect },
    UNIT_HEALTH_FREQUENT = { reals = { "UNIT_HEALTH" } },
    UNIT_POWER_UPDATE = { reals = { "UNIT_MANA", "UNIT_RAGE", "UNIT_ENERGY", "UNIT_FOCUS", "UNIT_RUNIC_POWER", "UNIT_HAPPINESS" }, xform = xPower },
    UNIT_POWER_FREQUENT = { reals = { "UNIT_MANA", "UNIT_RAGE", "UNIT_ENERGY", "UNIT_FOCUS", "UNIT_RUNIC_POWER", "UNIT_HAPPINESS" }, xform = xPower },
    UNIT_MAXPOWER = { reals = { "UNIT_MAXMANA", "UNIT_MAXRAGE", "UNIT_MAXENERGY", "UNIT_MAXFOCUS", "UNIT_MAXRUNIC_POWER", "UNIT_MAXHAPPINESS" }, xform = xPower },
    GROUP_ROSTER_UPDATE = { reals = { "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE" }, xform = xNone },
    PLAYER_SPECIALIZATION_CHANGED = { reals = { "ACTIVE_TALENT_GROUP_CHANGED" }, xform = xPlayer },
    ACTIVE_PLAYER_SPECIALIZATION_CHANGED = { reals = { "ACTIVE_TALENT_GROUP_CHANGED" }, xform = xNone },
    ACTIVE_TALENT_GROUP_CHANGED = { reals = { "ACTIVE_TALENT_GROUP_CHANGED" } },
    TRAIT_CONFIG_UPDATED = { reals = { "PLAYER_TALENT_UPDATE" }, xform = xNone },
    TRAIT_CONFIG_LIST_UPDATED = { reals = { "PLAYER_TALENT_UPDATE" }, xform = xNone },
    -- a dual spec switch is the one combat config change 3.3.5 has
    ACTIVE_COMBAT_CONFIG_CHANGED = { reals = { "ACTIVE_TALENT_GROUP_CHANGED" }, xform = xNone },
    LEARNED_SPELL_IN_SKILL_LINE = { reals = { "LEARNED_SPELL_IN_TAB" }, xform = xNone },
    PLAYER_PVP_TALENT_UPDATE = { reals = { "PLAYER_TALENT_UPDATE" }, xform = xNone },
    CURSOR_CHANGED = { reals = { "CURSOR_UPDATE" }, xform = xNone },
    UNIT_CONNECTION = { reals = { "PARTY_MEMBER_ENABLE", "PARTY_MEMBER_DISABLE" },
        xform = function(real, unit) return unit, real == "PARTY_MEMBER_ENABLE" end },
    LOADING_SCREEN_ENABLED = { reals = { "PLAYER_LEAVING_WORLD" }, xform = xNone },
    LOADING_SCREEN_DISABLED = { reals = { "PLAYER_ENTERING_WORLD" }, xform = xNone },
    PLAYER_EQUIPMENT_CHANGED = { reals = { "PLAYER_EQUIPMENT_CHANGED" } },
    UNIT_MODEL_CHANGED = { reals = { "UNIT_MODEL_CHANGED" } },
    UNIT_CLASSIFICATION_CHANGED = { reals = { "UNIT_LEVEL" }, xform = xUnitOnly },
    PLAYER_DIFFICULTY_CHANGED = { reals = { "UPDATE_INSTANCE_INFO" }, xform = xNone },
    ZONE_CHANGED_INDOORS = { reals = { "ZONE_CHANGED_INDOORS" } },
    SPELL_UPDATE_ICON = { reals = { "SPELLS_CHANGED" }, xform = xNone },
    UPDATE_UI_WIDGET = { reals = {} },
    UI_SCALE_CHANGED = { reals = { "DISPLAY_SIZE_CHANGED" }, xform = xNone },
    -- 3.3.5's vehicle bar is bonus bar 5: entering/leaving a vehicle and the
    -- bonus bar change are the edges retail reports as this one event.
    UPDATE_VEHICLE_ACTIONBAR = { reals = { "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE", "UPDATE_BONUS_ACTIONBAR" }, xform = xNone },
    ACTION_USABLE_CHANGED = { reals = { "ACTIONBAR_UPDATE_USABLE" }, xform = xNone },
}

-- Retail payloads: UNIT_SPELLCAST_* (unit, castGUID, spellID). 3.3.5 sends
-- (unit, spellName, rank, lineID[, spellID]).
-- Retail 12.x appends the cast bar ID (4th; 5th after interruptedBy on
-- INTERRUPTED), which matches UnitCastingInfo's 10th return: the 3.3.5
-- castID is both.
local function xSpellcast(real, unit, _, _, lineID, spellID)
    return unit, lineID, spellID, lineID
end
local function xInterrupted(real, unit, _, _, lineID, spellID)
    return unit, lineID, spellID, nil, lineID
end
local function xSpellcastSent(real, unit, _, _, target, lineID)
    return unit, target, lineID, nil
end
local FULL_UPDATE = setmetatable({ isFullUpdate = true }, { __newindex = function() end })
local function xAura(real, unit) return unit, FULL_UPDATE end

-- COMBAT_LOG_EVENT_UNFILTERED: retail handlers take no args and read
-- CombatLogGetCurrentEventInfo() (timestamp, subevent, hideCaster,
-- srcGUID, srcName, srcFlags, srcRaidFlags, dstGUID, dstName, dstFlags,
-- dstRaidFlags, ...). 3.3.5 passes (timestamp, subevent, srcGUID, srcName,
-- srcFlags, dstGUID, dstName, dstFlags, ...).
local cleu, cleuN = {}, 0
local function xCLEU(real, ...)
    local n = select("#", ...)
    local ts, sub, sG, sN, sF, dG, dN, dF = ...
    cleu[1], cleu[2], cleu[3] = ts, sub, false
    cleu[4], cleu[5], cleu[6], cleu[7] = sG, sN, sF, 0
    cleu[8], cleu[9], cleu[10], cleu[11] = dG, dN, dF, 0
    for i = 9, n do cleu[i + 3] = (select(i, ...)) end
    for i = n + 4, cleuN do cleu[i] = nil end
    cleuN = n + 3
end
C.Def("CombatLogGetCurrentEventInfo", function() return unpack(cleu, 1, cleuN) end)

-- isInitialLogin is true for every frame during the first PEW dispatch; it
-- flips on the next frame. 3.3.5 cannot tell a /reload apart (isReloadingUi
-- stays false).
local firstPEW, pewFlipQueued = true, false
local function xPEW()
    if firstPEW and not pewFlipQueued then
        pewFlipQueued = true
        C.AddPoller("pewFlip", function() C.RemovePoller("pewFlip"); firstPEW = false end)
    end
    return firstPEW, false
end

local TRANSFORM = {
    UNIT_SPELLCAST_START = xSpellcast,
    UNIT_SPELLCAST_STOP = xSpellcast,
    UNIT_SPELLCAST_FAILED = xSpellcast,
    UNIT_SPELLCAST_FAILED_QUIET = xSpellcast,
    UNIT_SPELLCAST_INTERRUPTED = xInterrupted,
    UNIT_SPELLCAST_DELAYED = xSpellcast,
    UNIT_SPELLCAST_SUCCEEDED = xSpellcast,
    UNIT_SPELLCAST_CHANNEL_START = xSpellcast,
    UNIT_SPELLCAST_CHANNEL_UPDATE = xSpellcast,
    UNIT_SPELLCAST_CHANNEL_STOP = xSpellcast,
    UNIT_SPELLCAST_SENT = xSpellcastSent,
    UNIT_AURA = xAura,
    COMBAT_LOG_EVENT_UNFILTERED = xCLEU,
    PLAYER_ENTERING_WORLD = xPEW,
}

local SYNTH = {
    GROUP_JOINED = true, GROUP_LEFT = true, GROUP_FORMED = true,
    BAG_UPDATE_DELAYED = true,
    PLAYER_MOUNT_DISPLAY_CHANGED = true,
    PLAYER_INTERACTION_MANAGER_FRAME_SHOW = true,
    PLAYER_INTERACTION_MANAGER_FRAME_HIDE = true,
    GLOBAL_MOUSE_DOWN = true, GLOBAL_MOUSE_UP = true,
    PLAYER_STARTED_MOVING = true, PLAYER_STOPPED_MOVING = true,
    INVENTORY_SEARCH_UPDATE = true,   -- C_Container.SetItemSearch (Compat_API)
    PLAYER_SWING = true, PLAYER_SWING_RANGE_UPDATE = true,   -- Compat_Swing
    ENCOUNTER_START = true, ENCOUNTER_END = true,   -- LibEncounter-1.0 (below)
    DAMAGE_METER_CURRENT_SESSION_UPDATED = true, DAMAGE_METER_COMBAT_SESSION_UPDATED = true,
    DAMAGE_METER_RESET = true,   -- Skada adapter (EllesmereUIDamageMeters\Compat)
}
if not C.HAS_AWESOME then
    SYNTH.NAME_PLATE_CREATED = true
    SYNTH.NAME_PLATE_UNIT_ADDED = true
    SYNTH.NAME_PLATE_UNIT_REMOVED = true
end

-- Retail-only events: registering them is harmless, they never fire.
local DROP = {
    UNIT_HEAL_PREDICTION = true, UNIT_ABSORB_AMOUNT_CHANGED = true,
    UNIT_HEAL_ABSORB_AMOUNT_CHANGED = true, UNIT_MAX_HEALTH_MODIFIERS_CHANGED = true,
    UNIT_SPELLCAST_EMPOWER_START = true, UNIT_SPELLCAST_EMPOWER_UPDATE = true,
    UNIT_SPELLCAST_EMPOWER_STOP = true, UNIT_SPELLCAST_RETICLE_TARGET = true,
    UNIT_SPELLCAST_RETICLE_CLEAR = true, UNIT_SPELLCAST_START_ALT = true,
    UNIT_PHASE = true, UNIT_OTHER_PARTY_CHANGED = true, UNIT_FLAGS_CHANGED = true,
    UNIT_POWER_POINT_CHARGE = true, UNIT_TARGETABLE_CHANGED = true,
    UNIT_IN_RANGE_UPDATE = true, UNIT_DISTANCE_CHECK_UPDATE = true,
    INCOMING_RESURRECT_CHANGED = true, INCOMING_SUMMON_CHANGED = true,
    PLAYER_SOFT_INTERACT_CHANGED = true, PLAYER_SOFT_ENEMY_CHANGED = true,
    PLAYER_SOFT_FRIEND_CHANGED = true, SPELL_UPDATE_CHARGES = true,
    SPELL_ACTIVATION_OVERLAY_GLOW_SHOW = true, SPELL_ACTIVATION_OVERLAY_GLOW_HIDE = true,
    SPELL_ACTIVATION_OVERLAY_SHOW = true, SPELL_ACTIVATION_OVERLAY_HIDE = true,
    UPDATE_OVERRIDE_ACTIONBAR = true,
    -- ENCOUNTER_START = true, ENCOUNTER_END = true,
    -- (now SYNTH, from LibEncounter-1.0)
    CHALLENGE_MODE_START = true, CHALLENGE_MODE_COMPLETED = true, CHALLENGE_MODE_RESET = true,
    CHALLENGE_MODE_DEATH_COUNT_UPDATED = true, CHALLENGE_MODE_KEYSTONE_SLOTTED = true,
    SCENARIO_CRITERIA_UPDATE = true, SCENARIO_UPDATE = true, SCENARIO_COMPLETED = true,
    PET_BATTLE_OPENING_START = true, PET_BATTLE_CLOSE = true,
    EDIT_MODE_LAYOUTS_UPDATED = true, COOLDOWN_VIEWER_DATA_LOADED = true,
    COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED = true, COOLDOWN_VIEWER_TABLE_HOTFIXED = true,
    BAG_NEW_ITEMS_UPDATED = true, BAG_CONTAINER_UPDATE = true, BANK_TABS_CHANGED = true,
    BANK_TAB_SETTINGS_UPDATED = true, PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED = true,
    ACCOUNT_MONEY = true, PLAYERREAGENTBANKSLOTS_CHANGED = true,
    FIRST_FRAME_RENDERED = true,
    PLAYER_LEVEL_CHANGED = true, PLAYER_GAINS_VEHICLE_DATA = true, PLAYER_LOSES_VEHICLE_DATA = true,
    CHAT_MSG_BN_WHISPER = true, CHAT_MSG_BN_WHISPER_INFORM = true, BN_FRIEND_INFO_CHANGED = true,
    CLUB_MESSAGE_ADDED = true, CHAT_MSG_COMMUNITIES_CHANNEL = true,
    HOUSE_EDITOR_MODE_CHANGED = true, PLAYER_HOUSE_LIST_UPDATED = true,
    WEEKLY_REWARDS_UPDATE = true, MAJOR_FACTION_RENOWN_LEVEL_CHANGED = true,
    DAMAGE_METER_COMBAT_SESSION_UPDATED = true, ADDON_RESTRICTION_STATE_CHANGED = true,
    PLAYER_IN_COMBAT_CHANGED = true, SETTINGS_LOADED = true,
    UPDATE_EXTRA_ACTIONBAR = true, LOSS_OF_CONTROL_ADDED = true, LOSS_OF_CONTROL_UPDATE = true,
    PLAYER_CAN_GLIDE_CHANGED = true, PLAYER_IS_GLIDING_CHANGED = true,
    INPUT_DEVICE_INTERFACE_TRANSITION = true,
    -- talent loadouts and UI widgets are retail-only (AuraBuff Reminders, HUD skin)
    TRAIT_CONFIG_CREATED = true, TRAIT_CONFIG_DELETED = true, SELECTED_LOADOUT_CHANGED = true,
    UPDATE_ALL_UI_WIDGETS = true,
}
C.EVENT_ALIAS, C.EVENT_TRANSFORM, C.EVENT_SYNTH, C.EVENT_DROP = ALIAS, TRANSFORM, SYNTH, DROP

--------------------------------------------------------------------------------
--  Synthetic event fan-out
--------------------------------------------------------------------------------
local synthSubs = {}   -- [event] = { [frame] = true }
local synthWatch       -- forward

local function FireSynthetic(event, ...)
    local subs = synthSubs[event]
    if not subs then return end
    for frame in pairs(subs) do
        local st = frame.__euiEv
        local h = st and st.handler
        local sub = st and st.synth[event]
        if h and sub then
            local units = sub.units
            if not units or units[(...)] then h(frame, event, ...) end
        end
    end
end
C.FireSynthetic = FireSynthetic

-- Boss encounters: LibEncounter-1.0 detects pulls, kills and wipes the way DBM
-- does and calls back with retail's arguments (plus a DBM mod key, left out).
-- ENCOUNTER_END's success is retail's 1 / 0.
-- Silent lookup: the lib is a new TOC file, so after a plain /reload (no client
-- restart) it is absent and the events simply never fire.
local LE = LibStub("LibEncounter-1.0", true)
if LE then
    local owner = {}
    LE.RegisterCallback(owner, "ENCOUNTER_START", function(_, id, name, difficultyID, groupSize)
        FireSynthetic("ENCOUNTER_START", id, name, difficultyID, groupSize)
    end)
    LE.RegisterCallback(owner, "ENCOUNTER_END", function(_, id, name, difficultyID, groupSize, success)
        FireSynthetic("ENCOUNTER_END", id, name, difficultyID, groupSize, (success and success ~= 0) and 1 or 0)
    end)
end

local function HasSubs(event)
    local s = synthSubs[event]
    return s ~= nil and next(s) ~= nil
end
C.HasSyntheticSubs = HasSubs

--------------------------------------------------------------------------------
--  Per-frame shim
--------------------------------------------------------------------------------
local function Dispatch(self, real, ...)
    local st = self.__euiEv
    local h = st.handler
    if not h then return end
    local subsR = st.subs[real]
    if not subsR then
        -- Registered natively before the shim (template OnLoad): pass through.
        return h(self, real, ...)
    end
    for name, sub in pairs(subsR) do
        local units = sub.units
        if not units or units[(...)] then
            local x = sub.xform
            if x then h(self, name, x(real, ...)) else h(self, name, ...) end
        end
    end
end

local function UnitFilter(u1, u2, ...)
    if not u1 then return nil end
    local t = { [u1] = true }
    if u2 then t[u2] = true end
    for i = 1, select("#", ...) do t[(select(i, ...))] = true end
    return t
end

-- Shimmed frames by the client event they listen to, for C.FireUnitEvent.
local realFrames = {}   -- [real event] = { [frame] = true } (weak keys)

local function AddSub(self, st, real, name, xform, units)
    local subsR = st.subs[real]
    if not subsR then
        subsR = {}
        local set = realFrames[real]
        if not set then set = setmetatable({}, { __mode = "k" }); realFrames[real] = set end
        set[self] = true
        -- Natively registered already (XML OnLoad etc.): keep that delivery.
        if st.nIsRegistered and st.nIsRegistered(self, real) then subsR[real] = { xform = TRANSFORM[real] } end
        st.subs[real] = subsR
        pcall(st.nRegister, self, real)
    end
    subsR[name] = { xform = xform, units = units }
end

local function RemoveSub(self, st, real, name)
    local subsR = st.subs[real]
    if not subsR then
        if name == real then st.nUnregister(self, real) end
        return
    end
    subsR[name] = nil
    if next(subsR) == nil then
        st.subs[real] = nil
        if realFrames[real] then realFrames[real][self] = nil end
        st.nUnregister(self, real)
    end
end

local function DoRegister(self, event, units)
    local st = self.__euiEv
    local alias = ALIAS[event]
    if alias then
        local reals = alias.reals
        for i = 1, #reals do AddSub(self, st, reals[i], event, alias.xform or TRANSFORM[reals[i]], units) end
    elseif SYNTH[event] then
        st.synth[event] = { units = units }
        local subs = synthSubs[event]
        if not subs then subs = setmetatable({}, { __mode = "k" }); synthSubs[event] = subs end
        subs[self] = true
        if synthWatch then synthWatch(event) end
    elseif DROP[event] then
        st.dropped[event] = true
    else
        AddSub(self, st, event, event, TRANSFORM[event], units)
    end
end

-- Delivers a client event the client itself never sends with these arguments
-- (the nameplate fallback's UNIT_* for nameplateN tokens) to every shimmed
-- frame listening to it, through the same filters and transforms.
function C.FireUnitEvent(real, ...)
    local set = realFrames[real]
    if not set then return end
    for frame in pairs(set) do
        if frame.__euiEv and frame.__euiEv.subs[real] then Dispatch(frame, real, ...) end
    end
end

local function Shim_RegisterEvent(self, event)
    DoRegister(self, event, nil)
end

local function Shim_RegisterUnitEvent(self, event, ...)
    DoRegister(self, event, UnitFilter(...))
end

local function Shim_UnregisterEvent(self, event)
    local st = self.__euiEv
    local alias = ALIAS[event]
    if alias then
        local reals = alias.reals
        for i = 1, #reals do RemoveSub(self, st, reals[i], event) end
    elseif SYNTH[event] then
        st.synth[event] = nil
        local subs = synthSubs[event]
        if subs then subs[self] = nil end
    elseif DROP[event] then
        st.dropped[event] = nil
    else
        RemoveSub(self, st, event, event)
    end
end

local function Shim_UnregisterAllEvents(self)
    local st = self.__euiEv
    for real in pairs(st.subs) do
        if realFrames[real] then realFrames[real][self] = nil end
    end
    wipe(st.subs)
    for event in pairs(st.synth) do
        local subs = synthSubs[event]
        if subs then subs[self] = nil end
    end
    wipe(st.synth)
    wipe(st.dropped)
    st.nUnregisterAll(self)
end

local function Shim_IsEventRegistered(self, event)
    local st = self.__euiEv
    if st.synth[event] or st.dropped[event] then return true end
    local alias = ALIAS[event]
    local real = alias and alias.reals[1] or event
    local subsR = real and st.subs[real]
    if subsR and subsR[event] then return true end
    return st.nIsRegistered and st.nIsRegistered(self, event) and true or false
end

local function Shim_SetScript(self, script, fn)
    local st = self.__euiEv
    if script == "OnEvent" then
        st.handler = fn
        return st.nSetScript(self, "OnEvent", fn and Dispatch or nil)
    end
    return st.nSetScript(self, script, fn)
end

local function Shim_GetScript(self, script)
    local st = self.__euiEv
    if script == "OnEvent" then return st.handler end
    return st.nGetScript(self, script)
end

function C.InstallEventShim(f)
    if f.__euiEv or not f.RegisterEvent then return end
    -- Never on protected frames (see header).
    if f.IsProtected and f:IsProtected() then return end
    local st = {
        subs = {}, synth = {}, dropped = {},
        nRegister = f.RegisterEvent, nUnregister = f.UnregisterEvent,
        nUnregisterAll = f.UnregisterAllEvents, nIsRegistered = f.IsEventRegistered,
        nSetScript = f.SetScript, nGetScript = f.GetScript,
    }
    -- Adopt an OnEvent script set before the shim (template OnLoad).
    st.handler = st.nGetScript(f, "OnEvent")
    f.__euiEv = st
    if st.handler then st.nSetScript(f, "OnEvent", Dispatch) end

    f.RegisterEvent = Shim_RegisterEvent
    f.RegisterUnitEvent = Shim_RegisterUnitEvent
    f.UnregisterEvent = Shim_UnregisterEvent
    f.UnregisterAllEvents = Shim_UnregisterAllEvents
    f.IsEventRegistered = Shim_IsEventRegistered
    f.SetScript = Shim_SetScript
    f.GetScript = Shim_GetScript
end

-- Protected frames that reach the metatable RegisterUnitEvent fallback get a
-- plain, unfiltered native registration (handlers check their unit anyway).
do
    local base = C.frameMTByType and C.frameMTByType.Frame
    local fallback = base and base.RegisterUnitEvent
    if fallback then
        local function ProtectedSafe(self, event, ...)
            if self.IsProtected and self:IsProtected() then
                local alias = ALIAS[event]
                if alias then
                    for i = 1, #alias.reals do self:RegisterEvent(alias.reals[i]) end
                elseif not DROP[event] and not SYNTH[event] then
                    self:RegisterEvent(event)
                end
                return
            end
            C.InstallEventShim(self)
            return self:RegisterUnitEvent(event, ...)
        end
        for i = 1, #C.frameMTs do
            if C.frameMTs[i].RegisterUnitEvent == fallback then C.frameMTs[i].RegisterUnitEvent = ProtectedSafe end
        end
    end
end

--------------------------------------------------------------------------------
--  Synthetic event sources (lazily armed on first subscription)
--------------------------------------------------------------------------------
local watcher = CreateFrame("Frame")
local armed = {}
local pollers = {}   -- OnUpdate pollers keyed by name

local function RunPollers(self, elapsed)
    local any = false
    for _, fn in pairs(pollers) do any = true; fn(elapsed) end
    if not any then self:SetScript("OnUpdate", nil) end
end
local function AddPoller(key, fn)
    pollers[key] = fn
    watcher:SetScript("OnUpdate", RunPollers)
end
local function RemovePoller(key) pollers[key] = nil end
C.AddPoller, C.RemovePoller = AddPoller, RemovePoller

local handlers = {}  -- [realEvent] = { fn, ... }
local function On(real, fn)
    local list = handlers[real]
    if not list then list = {}; handlers[real] = list; watcher:RegisterEvent(real) end
    list[#list + 1] = fn
end
watcher:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if list then for i = 1, #list do list[i](event, ...) end end
end)

local function InGroup() return GetNumRaidMembers() > 0 or GetNumPartyMembers() > 0 end

-- Interaction types, matching the Enum shim (Compat_API.lua).
local INTERACTION = {
    { "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "Banker" },
    { "MERCHANT_SHOW", "MERCHANT_CLOSED", "Merchant" },
    { "MAIL_SHOW", "MAIL_CLOSED", "MailInfo" },
    { "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED", "GuildBanker" },
    { "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "Auctioneer" },
    { "TRAINER_SHOW", "TRAINER_CLOSED", "Trainer" },
    { "GOSSIP_SHOW", "GOSSIP_CLOSED", "Gossip" },
    { "TAXIMAP_OPENED", "TAXIMAP_CLOSED", "TaxiNode" },
    { "TRADE_SHOW", "TRADE_CLOSED", "TradePartner" },
}
local interacting = {}
C.interacting = interacting

local SOURCES = {}
SOURCES.GROUP_JOINED = function()
    local was = InGroup()
    local function check()
        local now = InGroup()
        if now ~= was then
            was = now
            if now then FireSynthetic("GROUP_JOINED"); FireSynthetic("GROUP_FORMED") else FireSynthetic("GROUP_LEFT") end
        end
    end
    On("PARTY_MEMBERS_CHANGED", check)
    On("RAID_ROSTER_UPDATE", check)
end
SOURCES.GROUP_LEFT = SOURCES.GROUP_JOINED
SOURCES.GROUP_FORMED = SOURCES.GROUP_JOINED

SOURCES.BAG_UPDATE_DELAYED = function()
    local dirty = false
    On("BAG_UPDATE", function()
        if dirty then return end
        dirty = true
        AddPoller("bagDelayed", function()
            RemovePoller("bagDelayed")
            dirty = false
            FireSynthetic("BAG_UPDATE_DELAYED")
        end)
    end)
end

SOURCES.PLAYER_MOUNT_DISPLAY_CHANGED = function()
    local was = IsMounted()
    local function check()
        local now = IsMounted()
        if now ~= was then was = now; FireSynthetic("PLAYER_MOUNT_DISPLAY_CHANGED") end
    end
    On("UNIT_AURA", function(_, unit) if unit == "player" then check() end end)
    On("COMPANION_UPDATE", check)
end

SOURCES.PLAYER_INTERACTION_MANAGER_FRAME_SHOW = function()
    for i = 1, #INTERACTION do
        local open, close, key = INTERACTION[i][1], INTERACTION[i][2], INTERACTION[i][3]
        On(open, function()
            local t = EUI_ENV.Enum.PlayerInteractionType[key]
            interacting[t] = true
            FireSynthetic("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", t)
        end)
        On(close, function()
            local t = EUI_ENV.Enum.PlayerInteractionType[key]
            if not interacting[t] then return end
            interacting[t] = nil
            FireSynthetic("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", t)
        end)
    end
end
SOURCES.PLAYER_INTERACTION_MANAGER_FRAME_HIDE = SOURCES.PLAYER_INTERACTION_MANAGER_FRAME_SHOW

SOURCES.GLOBAL_MOUSE_DOWN = function()
    local down = {}
    local BUTTONS = { "LeftButton", "RightButton", "MiddleButton", "Button4", "Button5" }
    AddPoller("globalMouse", function()
        if not (HasSubs("GLOBAL_MOUSE_DOWN") or HasSubs("GLOBAL_MOUSE_UP")) then return end
        for i = 1, #BUTTONS do
            local b = BUTTONS[i]
            local now = IsMouseButtonDown(b) and true or false
            if now ~= (down[b] or false) then
                down[b] = now
                FireSynthetic(now and "GLOBAL_MOUSE_DOWN" or "GLOBAL_MOUSE_UP", b)
            end
        end
    end)
end
SOURCES.GLOBAL_MOUSE_UP = SOURCES.GLOBAL_MOUSE_DOWN

SOURCES.PLAYER_STARTED_MOVING = function()
    local moving = false
    AddPoller("moving", function()
        local now = GetUnitSpeed("player") > 0
        if now ~= moving then
            moving = now
            FireSynthetic(now and "PLAYER_STARTED_MOVING" or "PLAYER_STOPPED_MOVING")
        end
    end)
end
SOURCES.PLAYER_STOPPED_MOVING = SOURCES.PLAYER_STARTED_MOVING

synthWatch = function(event)
    local src = SOURCES[event]
    if src and not armed[src] then
        armed[src] = true
        src()
    end
end


-- C_PlayerInteractionManager queries need the tracker without a subscriber.
C.ArmInteractionTracker = function() synthWatch("PLAYER_INTERACTION_MANAGER_FRAME_SHOW") end
