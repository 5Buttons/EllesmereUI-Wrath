if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_ResourceBars_TotemRange335.lua
--
--  3.3.5a Shamans: Red When Out of Range on the Active Totem Bar
--  (totemBar.rangeTint, unset = on), in place of upstream's
--  EUI_ResourceBars_ForeverTotemRange.lua. Buffs read plain here, in combat
--  too, so a totem whose party buff the player has lost turns red; red only
--  once its buff was seen since it went down (the first pulse lands late).
--  Same interface: ns.TR_Sync from BuildTotemBar, ns.TR_Paint from LayoutTotemBar.
-------------------------------------------------------------------------------
local _, ns = ...
local _, playerClass = UnitClass("player")
if playerClass ~= "SHAMAN" then return end

-- Totems that put a party aura on the player (Spell.dbc effect 65): rank 1 of the
-- totem spell and of its aura. A totem is matched by its spell's icon (GetTotemInfo's,
-- from SMSG_TOTEM_CREATED; unique among player totems), its buff by the localized name.
local FAMILIES = {
    { 8075, 8076 },    -- Strength of Earth
    { 8071, 8072 },    -- Stoneskin
    { 8227, 52109 },   -- Flametongue
    { 30706, 57658 },  -- Totem of Wrath
    { 8181, 8182 },    -- Frost Resistance
    { 8184, 8185 },    -- Fire Resistance
    { 5675, 5677 },    -- Mana Spring
    { 8512, 8515 },    -- Windfury
    { 3738, 2895 },    -- Wrath of Air
    { 10595, 10596 },  -- Nature Resistance
}
for _, f in ipairs(FAMILIES) do
    f.icon = select(3, GetSpellInfo(f[1]))
    f.buff = GetSpellInfo(f[2])
end

local RED_R, RED_G, RED_B = 0.8, 0.1, 0.1

local slotFamily, slotStart, seen = {}, {}, {}
local buttons
local on = false
local ev

local function ReadSlot(slot)
    local have, _, start, dur, icon = GetTotemInfo(slot)
    local f
    if have and dur > 0 then
        for i = 1, #FAMILIES do
            if FAMILIES[i].icon == icon then f = FAMILIES[i] break end
        end
    end
    if f ~= slotFamily[slot] or start ~= slotStart[slot] then seen[slot] = nil end
    slotFamily[slot], slotStart[slot] = f, start
end

local function Paint()
    if not (on and buttons) then return end
    for i = 1, #buttons do
        local btn = buttons[i]
        local tex = btn.Icon and btn.Icon.Texture
        local f = tex and slotFamily[btn.slot]
        if f then
            local up = UnitBuff("player", f.buff) ~= nil
            if up then seen[btn.slot] = true end
            if not up and seen[btn.slot] then
                tex:SetVertexColor(RED_R, RED_G, RED_B)
            else
                tex:SetVertexColor(1, 1, 1)
            end
        elseif tex then
            tex:SetVertexColor(1, 1, 1)
        end
    end
end

local function OnEvent(_, event, arg1)
    if event == "UNIT_AURA" then
        if arg1 ~= "player" then return end
    elseif event == "PLAYER_TOTEM_UPDATE" then
        ReadSlot(arg1)
    else
        for slot = 1, MAX_TOTEMS do ReadSlot(slot) end
    end
    Paint()
end

local function WhiteAll()
    for i = 1, MAX_TOTEMS do
        _G["TotemFrameTotem" .. i .. "IconTexture"]:SetVertexColor(1, 1, 1)
    end
end

function ns.TR_Sync(tb, active)
    local want = (active and tb and tb.rangeTint ~= false) and true or false
    if want == on then return end
    on = want
    if want then
        if not ev then
            ev = CreateFrame("Frame")
            ev:SetScript("OnEvent", OnEvent)
        end
        ev:RegisterEvent("PLAYER_TOTEM_UPDATE")
        ev:RegisterEvent("PLAYER_ENTERING_WORLD")
        ev:RegisterEvent("UNIT_AURA")
        OnEvent(nil, "PLAYER_ENTERING_WORLD")
    else
        if ev then ev:UnregisterAllEvents() end
        wipe(slotFamily)
        wipe(slotStart)
        wipe(seen)
        WhiteAll()
    end
end

function ns.TR_Paint(list)
    buttons = list
    Paint()
end
