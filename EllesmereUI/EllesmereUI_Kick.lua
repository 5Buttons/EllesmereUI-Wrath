if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
--------------------------------------------------------------------------------
--  EllesmereUI_Kick.lua
--  Interrupt spell lookup + cast-bar tint for nameplates and unit frames, and
--  the right-click unit menu for secure unit buttons.
--------------------------------------------------------------------------------

-- WotLK interrupts per class; pet spells are checked against the pet book.
local kickSpellsByClass = {
    DEATHKNIGHT = { 47528 },        -- Mind Freeze
    WARRIOR     = { 6552, 72 },     -- Pummel, Shield Bash
    ROGUE       = { 1766 },         -- Kick
    MAGE        = { 2139 },         -- Counterspell
    SHAMAN      = { 57994 },        -- Wind Shear
    PRIEST      = { 15487 },        -- Silence
    HUNTER      = { 34490 },        -- Silencing Shot
    DRUID       = { 16979 },        -- Feral Charge - Bear
    WARLOCK     = { 19647, pet = true }, -- Spell Lock (Felhunter)
}

local activeKickSpell, activeKickName

local function RefreshKickAbility()
    local kicks = kickSpellsByClass[select(2, UnitClass("player"))]
    activeKickSpell, activeKickName = nil, nil
    if not kicks then return end
    for i = 1, #kicks do
        if IsSpellKnown(kicks[i], kicks.pet) then
            activeKickSpell = kicks[i]
            activeKickName = GetSpellInfo(kicks[i])
            return
        end
    end
end

-- readyTint when the interrupt is off cooldown, baseTint otherwise.
local function ComputeCastBarTint(readyTint, baseTint)
    if activeKickName then
        local start, duration = GetSpellCooldown(activeKickName)
        if start and (start == 0 or start + duration <= GetTime()) then
            return readyTint.r, readyTint.g, readyTint.b
        end
    end
    return baseTint.r, baseTint.g, baseTint.b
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

EllesmereUI.GetActiveKickSpell = function() return activeKickSpell end
EllesmereUI.KickCooldownRemaining = KickCooldownRemaining
EllesmereUI.RefreshKickAbility = RefreshKickAbility
EllesmereUI.ComputeCastBarTint = ComputeCastBarTint

local kickFrame = CreateFrame("Frame")
kickFrame:RegisterEvent("PLAYER_LOGIN")
kickFrame:RegisterEvent("SPELLS_CHANGED")
kickFrame:RegisterEvent("UNIT_PET")   -- demon swaps change the warlock interrupt
kickFrame:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_PET" and unit ~= "player" then return end
    RefreshKickAbility()
end)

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
