if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
--------------------------------------------------------------------------------
--  EllesmereUI_Kick.lua
--  Interrupt spell lookup and cast-bar tint helpers for nameplates and unit
--  frames, and the right-click unit menu for secure unit buttons (3.3.5).
--------------------------------------------------------------------------------

-- WotLK interrupts per class. A group may need a stance (warrior stance
-- index: 1 Battle, 2 Defensive, 3 Berserker) or a form (GetShapeshiftFormID:
-- 5 Bear, 8 Dire Bear). Pet spells are looked up in the pet spellbook.
-- Groups are tried in order; the first known, usable one wins.
local kickSpellsByClass = {
    DEATHKNIGHT = { { 47528 } },                          -- Mind Freeze
    WARRIOR     = {
        { 6552, stances = { 3 } },                        -- Pummel
        { 72, stances = { 1, 2 } },                       -- Shield Bash
    },
    ROGUE       = { { 1766 } },                           -- Kick
    MAGE        = { { 2139 } },                           -- Counterspell
    SHAMAN      = { { 57994 } },                          -- Wind Shear
    PRIEST      = { { 15487 } },                          -- Silence
    HUNTER      = { { 34490 } },                          -- Silencing Shot
    DRUID       = { { 16979, formIds = { 5, 8 } } },      -- Feral Charge - Bear
    WARLOCK     = { { 19647, pet = true } },              -- Spell Lock (Felhunter)
}

local function InList(list, value)
    for i = 1, #list do
        if list[i] == value then return true end
    end
    return false
end

local function GroupUsable(group)
    if group.stances then return InList(group.stances, GetShapeshiftForm()) end
    if group.formIds then return InList(group.formIds, GetShapeshiftFormID()) end
    return true
end

local activeKickSpell, activeKickName

local function RefreshKickAbility()
    local groups = kickSpellsByClass[select(2, UnitClass("player"))]
    activeKickSpell, activeKickName = nil, nil
    if not groups then return end
    for i = 1, #groups do
        local g = groups[i]
        if GroupUsable(g) then
            for j = 1, #g do
                if IsSpellKnown(g[j], g.pet) then
                    activeKickSpell = g[j]
                    activeKickName = GetSpellInfo(g[j])
                    return
                end
            end
        end
    end
end

-- Seconds until the interrupt is usable (0 = ready; the global cooldown
-- does not count), or nil without an interrupt.
local function KickCooldownRemaining()
    if not activeKickName then return nil end
    local start, duration = GetSpellCooldown(activeKickName)
    if not start or start == 0 or duration <= 1.5 then return 0 end
    local r = start + duration - GetTime()
    return r > 0 and r or 0
end

-- readyTint when the interrupt is off cooldown, baseTint otherwise.
local function ComputeCastBarTint(readyTint, baseTint)
    if KickCooldownRemaining() == 0 then
        return readyTint.r, readyTint.g, readyTint.b
    end
    return baseTint.r, baseTint.g, baseTint.b
end

EllesmereUI.GetActiveKickSpell = function() return activeKickSpell end
EllesmereUI.KickCooldownRemaining = KickCooldownRemaining
EllesmereUI.RefreshKickAbility = RefreshKickAbility
EllesmereUI.ComputeCastBarTint = ComputeCastBarTint

--------------------------------------------------------------------------------
--  Unit menu: the 3.3.5 secure "menu" click type calls rawget(frame, "menu").
--  The popup type is chosen like TargetFrameDropDown_Initialize does.
--------------------------------------------------------------------------------
local unitMenu
local function InitUnitMenu(self)
    local unit = self.unit
    if not unit then return end
    local menu, name, id
    if UnitIsUnit(unit, "player") then
        menu = "SELF"
    elseif UnitIsUnit(unit, "vehicle") then
        menu = "VEHICLE"
    elseif UnitIsUnit(unit, "pet") then
        menu = "PET"
    elseif UnitIsPlayer(unit) then
        id = UnitInRaid(unit)
        if id then
            menu, name = "RAID_PLAYER", GetRaidRosterInfo(id + 1)
        elseif UnitInParty(unit) then
            menu = "PARTY"
        else
            menu = "PLAYER"
        end
    else
        menu, name = "TARGET", RAID_TARGET_ICON
    end
    UnitPopup_ShowMenu(self, menu, unit, name, id)
end

local function ShowUnitMenu(frame, unit)
    unit = unit or SecureButton_GetUnit(frame)
    if not unit then return end
    if not unitMenu then
        unitMenu = CreateFrame("Frame", "EllesmereUIUnitMenu", UIParent, "UIDropDownMenuTemplate")
        UIDropDownMenu_Initialize(unitMenu, InitUnitMenu, "MENU")
    end
    unitMenu.unit = unit
    ToggleDropDownMenu(1, nil, unitMenu, "cursor")
end
EllesmereUI.ShowUnitMenu = ShowUnitMenu

-- Right-click on a secure unit button opens the unit menu.
function EllesmereUI.AttachSecureUnitMenu(frame)
    if not frame then return end
    frame.menu = ShowUnitMenu
    frame:SetAttribute("type2", nil)
    frame:SetAttribute("*type2", "menu")
end

-- Left click targets, with or without a modifier.
function EllesmereUI.SetLeftClickTarget(frame)
    frame:SetAttribute("type1", "target")
    frame:SetAttribute("*type1", "target")
end

local kickFrame = CreateFrame("Frame")
kickFrame:RegisterEvent("PLAYER_LOGIN")
kickFrame:RegisterEvent("SPELLS_CHANGED")
kickFrame:RegisterEvent("UNIT_PET")   -- demon swaps change the warlock interrupt
do
    -- Stance or form gated kicks (warrior Pummel / Shield Bash, druid Feral Charge).
    local _, playerClass = UnitClass("player")
    if playerClass == "WARRIOR" or playerClass == "DRUID" then
        kickFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    end
end
kickFrame:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_PET" and unit ~= "player" then return end
    RefreshKickAbility()
end)

if UnitGUID("player") then
    RefreshKickAbility()
end
