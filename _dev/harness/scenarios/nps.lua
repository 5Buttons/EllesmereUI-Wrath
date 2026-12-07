-- EllesmereUI 3.3.5 port, PLAN step 12: Nameplates WITHOUT awesome_wotlk (the WorldFrame
-- scan backend, EllesmereUI\Compat\Compat_NamePlates.lua). The scenario builds 3.3.5 plates
-- as the client does: unnamed WorldFrame children, two StatusBars and eleven regions, the
-- first the threat flash; no unit tokens, no NAME_PLATE_* events. The backend finds them,
-- reads name, level, health and reaction from them, and resolves the target's plate.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/nps.lua
local G             -- the harness globals, set in run

-- A 3.3.5 nameplate: healthBar, castBar; threat (the flash), border, cast border, cast
-- shield, cast icon, highlight, name, level, boss icon, raid icon, elite icon.
local function NativePlate(name, level, hp, hpMax, r, g, b, elite)
    local p = G.CreateFrame("Frame", nil, G.WorldFrame)
    p:SetWidth(110); p:SetHeight(40)
    p:SetPoint("CENTER", G.WorldFrame, "CENTER", math.random(-300, 300), math.random(-200, 200))
    p:EnableMouse(true)
    local hb = G.CreateFrame("StatusBar", nil, p)
    hb:SetPoint("BOTTOM", p, "BOTTOM", 0, 5); hb:SetWidth(100); hb:SetHeight(8)
    hb:SetStatusBarTexture("Interface\\TargetingFrame\\UI-TargetingFrame-BarFill")
    hb:SetMinMaxValues(0, hpMax); hb:SetValue(hp)
    hb:SetStatusBarColor(r, g, b)
    local cb = G.CreateFrame("StatusBar", nil, p)
    cb:SetPoint("TOP", hb, "BOTTOM", 0, -2); cb:SetWidth(100); cb:SetHeight(8)
    cb:Hide()
    local tex = {}
    for i, path in ipairs({ "Interface\\TargetingFrame\\UI-TargetingFrame-Flash", "Interface\\Tooltips\\Nameplate-Border",
        "Interface\\Tooltips\\Nameplate-CastBar", "Interface\\Tooltips\\Nameplate-CastBar-Shield", "",
        "Interface\\Tooltips\\Nameplate-Glow" }) do
        local t = p:CreateTexture(nil, "ARTWORK")
        t:SetTexture(path)
        t:SetAllPoints(p)
        tex[i] = t
    end
    tex[1]:Hide()   -- threat flash
    tex[6]:Hide()   -- highlight
    local fs = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("BOTTOM", hb, "TOP", 0, 2)
    fs:SetText(name)
    local lv = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    lv:SetPoint("LEFT", hb, "RIGHT", 2, 0)
    lv:SetText(tostring(level))
    local icons = {}
    for i = 1, 3 do
        local t = p:CreateTexture(nil, "ARTWORK")
        t:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
        t:SetPoint("LEFT", hb, "LEFT", -16, 0)
        t:SetWidth(14); t:SetHeight(14)
        t:Hide()
        icons[i] = t
    end
    if elite then icons[3]:Show() end
    return p, hb
end

return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUINameplates" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUINameplates" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        G = H.G
        H.phase = "after login"
        H.run(3)
        H.expect(G.C_NamePlate == nil, "the harness has a C_NamePlate: this scenario is the no-awesome path")

        -- Text shown by the suite (not the native plate's own name, which sits under its
        -- UnitFrame container at alpha 0).
        local natives = {}
        local function ours(pattern)
            local n = 0
            for _, w in ipairs(H.findText(pattern)) do
                local parent = w:GetParent()
                local native = false
                for plate in pairs(natives) do
                    if parent == plate or parent == plate.UnitFrame then native = true end
                end
                if not native then n = n + 1 end
            end
            return n
        end

        H.phase = "plates appear"
        local p1, hb1 = NativePlate("Frostbrood Vanquisher", 82, 80000, 100000, 1, 0, 0, true)
        local p2 = NativePlate("Thrall", 80, 30000, 30000, 0, 0.44, 0.87)   -- shaman class color
        local p3 = NativePlate("Stormwind Guard", 80, 50000, 50000, 0, 1, 0)
        natives[p1], natives[p2], natives[p3] = true, true, true
        H.run(1)
        H.out(("  tokens: %s %s %s"):format(tostring(p1.unit), tostring(p2.unit), tostring(p3.unit)))
        H.expect(p1.unit and p2.unit and p3.unit, "the scan gave the plates no tokens")
        local n1 = ours("Frostbrood")
        H.out(("  'Frostbrood' shown by the suite: %d"):format(n1))
        H.expect(n1 >= 1, "the hostile NPC's plate is not drawn")
        local uf = p1.UnitFrame
        H.expect(uf and uf:GetAlpha() == 0, "the native parts of an enemy plate are not hidden")

        -- Health from the native bar
        H.phase = "health"
        hb1:SetValue(40000)
        H.run(0.5)
        local hp
        for _, w in ipairs(H.findAll(function(w)
            return w.GetObjectType and w:GetObjectType() == "StatusBar" and H.visible(w) and not natives[w:GetParent()]
        end)) do
            local _, mx = w:GetMinMaxValues()
            if mx == 100000 then hp = w:GetValue() end
        end
        H.out("  suite health bar after the native bar moved: " .. tostring(hp))
        H.expect(hp == 40000, "the plate's health bar does not follow the native bar")

        -- Target: resolved by name, then the target's auras and cast reach the plate
        H.phase = "target"
        H.units.target = { name = "Frostbrood Vanquisher", level = 82, classification = "elite",
                           health = 40000, healthMax = 100000, canAttack = true, reaction = 2,
                           guid = "0xF130007F0000A001" }
        H.fireEvent("PLAYER_TARGET_CHANGED")
        H.run(0.5)
        H.expect(G.EUI_ENV.UnitIsUnit(p1.unit, "target"), "the target's plate is not resolved")
        H.auras.target = {
            { name = "Judgement of Light", icon = "Interface\\Icons\\Spell_Holy_RighteousFury", count = 1,
              duration = 20, remaining = 15, caster = "player", spellId = 20271, harmful = true },
        }
        H.fireEvent("UNIT_AURA", "target")
        H.run(1)
        local deb = #H.findAll(function(w)
            return w.GetObjectType and w:GetObjectType() == "Texture" and H.visible(w)
                and w:GetTexture() == H.auras.target[1].icon
        end)
        H.out("  target debuff icons shown: " .. deb)
        H.expect(deb >= 1, "the target's debuff is not shown on its plate")
        H.units.target.cast = { name = "Frost Breath", icon = "Interface\\Icons\\Spell_Frost_FrostBreath",
                                duration = 2, castID = 1 }
        H.fireEvent("UNIT_SPELLCAST_START", "target", "Frost Breath", "", 1)
        H.run(0.5)
        H.expect(ours("Frost Breath") >= 1, "the target's cast is not shown on its plate")
        H.units.target.cast = nil
        H.fireEvent("UNIT_SPELLCAST_STOP", "target", "Frost Breath", "", 1)
        H.run(0.5)

        -- Target cleared, plates leave and come back
        H.phase = "clear target"
        H.units.target = nil
        H.fireEvent("PLAYER_TARGET_CHANGED")
        H.run(0.5)
        H.phase = "plates leave"
        p2:Hide(); p3:Hide()
        H.run(0.5)
        H.expect(ours("Thrall") == 0, "a hidden plate's name stays shown")
        p2:Show()
        H.run(0.5)
        H.expect(ours("Thrall") >= 1, "a plate shown again is not drawn")
        p1:Hide(); p2:Hide()
        H.run(1)
        H.phase = "idle"
        H.run(3)
    end,
}
