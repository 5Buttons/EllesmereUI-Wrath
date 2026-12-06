if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_ActionBars_Glows.lua
--
--  The glue to the shared glow engines, the button spellID lookup,
--  the cooldown edge and countdown font hooks, and the misc and
--  checked button textures. Loads after the main file,
--  EUI_ActionBars_ButtonArt.lua and EUI_ActionBars_Range.lua and reads them
--  through ns only.
-------------------------------------------------------------------------------
local _, ns = ...

local ipairs, pairs, pcall = ipairs, pairs, pcall
local floor, min = math.floor, math.min
local wipe = wipe
local InCombatLockdown = InCombatLockdown
local hooksecurefunc = hooksecurefunc
local C_Timer_After = C_Timer.After
local PP = EllesmereUI.PP
local EFD = ns.EFD

local EAB, EAB_VTABLE, barButtons = ns.EAB, ns.EAB_VTABLE, ns.barButtons
local SHAPE_MASKS, SHAPE_BORDERS, SHAPE_BTN_EXPAND = ns.SHAPE_MASKS, ns.SHAPE_BORDERS, ns.SHAPE_BTN_EXPAND
local I = ns._internals
local BAR_CONFIG, buttonToBar, barBaseSize = I.BAR_CONFIG, I.buttonToBar, I.barBaseSize
local SHAPE_EDGE_SCALES = I.SHAPE_EDGE_SCALES
local GetButtonActionSlot, MaskFrameTextures = I.GetButtonActionSlot, I.MaskFrameTextures
-------------------------------------------------------------------------------
--  3.3.5a: no spell activation overlay (SPELL_ACTIVATION_OVERLAY_GLOW_*,
--  SpellActivationAlert) and no Assisted Combat, so the custom proc glow and
--  the assisted highlight are gone (as in the 9.3.4 port). The shared glow
--  engines stay reachable through ns.Glows.
-------------------------------------------------------------------------------
ns.Glows = EllesmereUI.Glows

-- The spellID on a button's slot. 3.3.5 GetActionInfo: "spell", book slot,
-- "spell"/"pet", spellID; "macro", macro index (GetMacroSpell gives name, rank).
-- The Swing Timer swipe (EUI_ActionBars_ForeverSwingSweep.lua) reads it.
function I.GetButtonSpellID(btn)
    local slot = GetButtonActionSlot(btn)
    if not slot or not HasAction(slot) then return nil end
    local actionType, id, _, spellID = GetActionInfo(slot)
    if actionType == "spell" then
        return spellID
    elseif actionType == "macro" and id then
        if GetMacroItem(id) then return nil end
        local name = GetMacroSpell(id)
        local link = name and GetSpellLink(name)
        return link and tonumber(link:match("spell:(%d+)"))
    end
    return nil
end


local EDGE_TEXTURE = "Interface\\AddOns\\EllesmereUIActionBars\\Media\\edge.tga"

local function GetClassColor()
    local _, class = UnitClass("player")
    local c = RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function ResolveCooldownEdgeColor(p)
    if p.cooldownEdgeUseClassColor then
        local cr, cg, cb = GetClassColor()
        local c = p.cooldownEdgeColor or { a = 1 }
        return cr, cg, cb, c.a or 1
    end
    local c = p.cooldownEdgeColor or { r = 0.973, g = 0.839, b = 0.604, a = 1 }
    return c.r, c.g, c.b, c.a
end

local function ApplySingleCooldownEdge(cdFrame, edgeSize, cr, cg, cb, ca)
    if not cdFrame then return end
    if cdFrame:IsForbidden() then return end
    if cdFrame.SetEdgeColor then cdFrame:SetEdgeColor(cr, cg, cb, ca) end
end

-- After applying edge cosmetics, enforce shape-based edge visibility. Must be called
-- after ApplySingleCooldownEdge since SetEdgeTexture may re-enable drawing.
local function EnforceShapeEdgeSingle(cd, edgeScale, useCircular)
    if not cd or cd:IsForbidden() then return end
end

local function EnforceShapeEdge(btn)
    local efd = EFD(btn)
    if not btn or not efd.shapeApplied then return end
    local shapeName = efd.shapeName
    if not shapeName then return end
    local edgeScale = SHAPE_EDGE_SCALES[shapeName] or 0.60
    local useCircular = (shapeName ~= "square" and shapeName ~= "csquare")
    EnforceShapeEdgeSingle(btn.cooldown, edgeScale, useCircular)
    EnforceShapeEdgeSingle(btn.chargeCooldown, edgeScale, useCircular)
end

local function ApplyButtonCooldownEdge(btn, edgeSize, cr, cg, cb, ca)
    -- Square/csquare use the user's edge size; other shapes force 1.0
    -- since EnforceShapeEdge will override with per-shape scale anyway.
    local efd = EFD(btn)
    local sn = efd.shapeApplied and efd.shapeName
    local sz = edgeSize
    if sn and sn ~= "square" and sn ~= "csquare" then sz = 1.0 end
    ApplySingleCooldownEdge(btn.cooldown, sz, cr, cg, cb, ca)
    ApplySingleCooldownEdge(btn.chargeCooldown, sz, cr, cg, cb, ca)
    EnforceShapeEdge(btn)
end

-- Hook to re-apply edge settings whenever Blizzard resets a cooldown.

-- Per-button hooks avoid tainting the secure execution path.
local _cdEdge = {
    pending = {},       -- reusable { [cdFrame] = btn, ... }
    pendingCount = 0,
    timerScheduled = false,
}

local function _FlushCDPatch()
    _cdEdge.timerScheduled = false
    local p = EAB.db and EAB.db.profile
    if not p then wipe(_cdEdge.pending); _cdEdge.pendingCount = 0; return end
    local cr, cg, cb, ca = ResolveCooldownEdgeColor(p)
    local baseSz = p.cooldownEdgeSize or 2.1
    for cdFrame, btn in pairs(_cdEdge.pending) do
        if cdFrame and not cdFrame:IsForbidden() then
            local sz = baseSz
            local bfd = EFD(btn)
            local sn = bfd.shapeApplied and bfd.shapeName
            if sn and sn ~= "square" and sn ~= "csquare" then sz = 1.0 end
            ApplySingleCooldownEdge(cdFrame, sz, cr, cg, cb, ca)
            if bfd.shapeMaskPath and bfd.shapeApplied then
                local mask = bfd.shapeMask
                if mask then
                end
            end
            EnforceShapeEdge(btn)
            EFD(cdFrame).edgeDone = true
        end
    end
    wipe(_cdEdge.pending)
    _cdEdge.pendingCount = 0
end

local function HookButtonCooldownEdge(btn)
    if not btn or not EFD(btn).squared then return end
    if EFD(btn).cdEdgeHooked then return end
    EFD(btn).cdEdgeHooked = true

    local function OnSetCooldown(cdFrame)
        -- Cooldown edge patch (skip if edge was already applied to this frame)
        if cdFrame and not EFD(cdFrame).edgeDone then
            if not _cdEdge.pending[cdFrame] then
                _cdEdge.pendingCount = _cdEdge.pendingCount + 1
            end
            _cdEdge.pending[cdFrame] = btn
            if not _cdEdge.timerScheduled then
                _cdEdge.timerScheduled = true
                C_Timer_After(0, _FlushCDPatch)
            end
        end
        -- Cooldown font patch (shared hook, avoids a second hooksecurefunc on
        -- SetCooldown). Skip only when BOTH cooldown frames carry the applied
        -- stamp (set by ApplyToFrame, cleared on settings change): the charge
        -- cooldown can appear after the main one is already stamped.
        local chargeCd    = btn.chargeCooldown
        local mainNeeds   = not (btn.cooldown and EFD(btn.cooldown).cdFontStamp)
        local chargeNeeds = chargeCd and not EFD(chargeCd).cdFontStamp
        if mainNeeds or chargeNeeds then
            -- A cooldown showing no countdown numbers has no FontString for
            -- ApplyToFrame to find, so it can never take the stamp; an unconditional
            -- queue would re-arm on EVERY cooldown edge for the rest of the session.
            -- Chase only frames whose numbers are on. Nothing is missed: both un-hide
            -- paths queue the patch themselves (UpdateChargeNumbersVisibility for the
            -- charge frame; for the main frame the next SetCooldown after the CVar
            -- flips lands here with numbersOn true). Deliberately AFTER the stamp test,
            -- so the steady state exits above without paying for the CVar read.
            local numbersOn = GetCVarBool("countdownForCooldowns")
            if (mainNeeds and numbersOn)
               or (chargeNeeds and EFD(chargeCd).rechargeNumbersHidden == false) then
                EAB_VTABLE.CooldownFonts.pending[btn] = true
                if not EAB_VTABLE.CooldownFonts.timerScheduled then
                    EAB_VTABLE.CooldownFonts.timerScheduled = true
                    C_Timer_After(0, EAB_VTABLE.CooldownFonts.FlushPatch)
                end
            end
        end
    end

    if btn.cooldown and btn.cooldown.SetCooldown then
        hooksecurefunc(btn.cooldown, "SetCooldown", OnSetCooldown)
    end
    if btn.chargeCooldown and btn.chargeCooldown.SetCooldown then
        hooksecurefunc(btn.chargeCooldown, "SetCooldown", OnSetCooldown)
    end
end

EAB_VTABLE.CooldownFonts.pending = {}
EAB_VTABLE.CooldownFonts.timerScheduled = false

function EAB_VTABLE.CooldownFonts.FlushPatch()
    EAB_VTABLE.CooldownFonts.timerScheduled = false

    for btn in pairs(EAB_VTABLE.CooldownFonts.pending) do
        local info = buttonToBar[btn]
        local barKey = info and info.barKey
        local s = barKey and EAB.db and EAB.db.profile and EAB.db.profile.bars and EAB.db.profile.bars[barKey]
        if s then
            local fontPath, cdSize, cdOX, cdOY, cdColor, cdFit = EAB_VTABLE.CooldownFonts.GetSettings(s)
            EAB_VTABLE.CooldownFonts.ApplyToButton(btn, fontPath, cdSize, cdOX, cdOY, cdColor, cdFit)
        end
        EAB_VTABLE.CooldownFonts.pending[btn] = nil
    end
end

function EAB_VTABLE.CooldownFonts.HookButton(btn)
    if not btn or EFD(btn).cdFontsHooked then return end
    EFD(btn).cdFontsHooked = true
    -- Piggybacks on HookButtonCooldownEdge rather than a second hooksecurefunc
    -- on the same SetCooldown: that hook already fires on every SetCooldown and
    -- queues the font patch. If it has not run yet, it picks fonts up when it does.
end

-- Every squared button is hooked here, once each (HookButtonCooldownEdge keeps
-- a mark per button), so a button built or squared after an earlier pass is
-- hooked by the next one.
function EAB:ApplyCooldownEdge()
    if not self.db.profile.squareIcons then return end
    local p = self.db.profile
    local cr, cg, cb, ca = ResolveCooldownEdgeColor(p)
    local sz = p.cooldownEdgeSize or 2.1
    for _, info in ipairs(BAR_CONFIG) do
        local buttons = barButtons[info.key]
        if buttons then
            for i = 1, #buttons do
                local btn = buttons[i]
                if btn and EFD(btn).squared then
                    HookButtonCooldownEdge(btn)
                    -- Clear edge cache so the hook re-applies on next cooldown
                    if btn.cooldown then EFD(btn.cooldown).edgeDone = nil end
                    if btn.chargeCooldown then EFD(btn.chargeCooldown).edgeDone = nil end
                    ApplyButtonCooldownEdge(btn, sz, cr, cg, cb, ca)
                end
            end
        end
    end
end

function EAB_VTABLE.CooldownFonts.HookAll()
    for _, info in ipairs(BAR_CONFIG) do
        local buttons = barButtons[info.key]
        if buttons then
            for i = 1, #buttons do
                local btn = buttons[i]
                if btn then
                    EAB_VTABLE.CooldownFonts.HookButton(btn)
                end
            end
        end
    end
end

function EAB:ApplyMiscTextures()
    local p = self.db.profile

    -- Color the "other" button textures (CheckedTexture, NewActionTexture,
    -- Border) using the pushed texture color settings.  These are the
    -- hard-coded textures the user can't individually customize.
    local useCC = p.pushedUseClassColor
    local customC = p.pushedCustomColor or { r = 0.973, g = 0.839, b = 0.604, a = 1 }
    local cr, cg, cb, ca = customC.r, customC.g, customC.b, customC.a or 1
    if useCC then
        local _, ct = UnitClass("player")
        if ct then local cc = RAID_CLASS_COLORS[ct]; if cc then cr, cg, cb = cc.r, cc.g, cc.b end end
    end
    for _, info in ipairs(BAR_CONFIG) do
        local buttons = barButtons[info.key]
        if buttons then
            for i = 1, #buttons do
                local btn = buttons[i]
                if btn and EFD(btn).squared then
                    -- Do NOT color CheckedTexture or Border Blizzard uses
                    -- these for item rarity borders (green/blue/purple) on
                    -- active trinkets / equipped items.
                    if btn.NewActionTexture then btn.NewActionTexture:SetDesaturated(true); btn.NewActionTexture:SetVertexColor(cr, cg, cb, ca) end
                end
            end
        end
    end

    -- ActionBarActionEventsFrame is killed at file-load time
    -- (EUI_ActionBars_Disposal.lua's ns.QuietBroadcasters).
    -- Spellcast events are no longer re-registered here -- our central
    -- dispatcher + ACTIONBAR_UPDATE_COOLDOWN handles cooldown/GCD swipes.
end

-- "Show Highlight on Spell Cast": CheckedTexture is the highlight shown while a
-- spell is the current/active action. Option off drives its alpha to 0 (the same
-- hide-via-alpha pattern the "none" pushed/highlight types use). Single source
-- of truth, so every site setting CheckedTexture alpha stays consistent.
-- barKey: "Show as Border" (Spell Cast Highlight cog) holds the fill at 0 on
-- the bars where the button's border copy stands in for it (ns._ixElig, kept
-- current by every pass that can change it while the option is on).
function EAB:GetCheckedAlpha(barKey)
    local p = self.db.profile
    if p.showCastHighlight == false then return 0 end
    if barKey and p.castHighlightBorder and ns._ixElig[barKey] then return 0 end
    return 1
end

function EAB:ApplyCheckedTextures()
    local p = self.db.profile
    local _, _, ixOn = ns._ixRolesOn(p)
    local ixEver = ns._ixEver
    for _, info in ipairs(BAR_CONFIG) do
        local buttons = barButtons[info.key]
        if buttons then
            local s = p.bars[info.key]
            -- Eligibility first: GetCheckedAlpha reads it.
            local ixBar = ixOn and ns._ixBarEligible(info.key)
            local a = self:GetCheckedAlpha(info.key)
            for i = 1, #buttons do
                local btn = buttons[i]
                if btn and btn.CheckedTexture then
                    btn.CheckedTexture:SetAlpha(a)
                end
                if btn then
                    if ixBar then
                        ns._ixRole(btn, s, "ixCast", true)
                    elseif ixEver then
                        ns._ixRole(btn, s, "ixCast", false)
                    end
                end
            end
        end
    end
end

-- Re-apply charge-spell recharge-number visibility across all buttons. Same
-- logic the dispatcher's per-tick + CVAR_UPDATE paths use; called when the
-- "Cooldown Numbers" cog toggle flips so the change is immediate (a DB
-- toggle does not fire CVAR_UPDATE). Cached per chargeCd, so it is near-free.
function EAB:RefreshChargeRechargeNumbers()
    for _, info in ipairs(BAR_CONFIG) do
        if not info.isStance and not info.isPetBar then
            local buttons = barButtons[info.key]
            if buttons then
                for _, btn in ipairs(buttons) do
                    local chargeCd = btn.chargeCooldown
                    if chargeCd then
                        local action = btn:GetAttribute("action")
                        local ok = action and HasAction(action)
                        ns.UpdateChargeNumbersVisibility(btn, chargeCd,
                            ok and C_ActionBar.GetActionCooldown(action) or nil,
                            ok and C_ActionBar.GetActionCharges(action) or nil)
                    end
                end
            end
        end
    end
end

