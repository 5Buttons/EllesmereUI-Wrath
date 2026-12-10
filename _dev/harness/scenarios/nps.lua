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
    return p, hb, icons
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
        local p3, _, icons3 = NativePlate("Stormwind Guard", 80, 50000, 50000, 0, 1, 0)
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
        -- The plate keeps the target's GUID, and with it the auras last scanned.
        H.phase = "remembered GUID"
        local guid1 = "0xF130007F0000A001"
        H.expect(G.EUI_ENV.UnitGUID(p1.unit) == guid1, "the former target's plate forgot its GUID")
        H.expect(not G.EUI_ENV.UnitIsUnit(p1.unit, "target"), "the former target's plate still resolves to the target")
        local function iconShown(icon)
            return #H.findAll(function(w)
                return w.GetObjectType and w:GetObjectType() == "Texture" and H.visible(w) and w:GetTexture() == icon
            end)
        end
        H.out("  former target's debuff icons shown: " .. iconShown(H.auras.target[1].icon))
        H.expect(iconShown(H.auras.target[1].icon) >= 1, "the former target's plate lost its debuff")

        -- Combat log: an aura and a cast on the unresolved plate, by its GUID.
        local SWP_ICON = "Interface\\Icons\\Spell_Shadow_ShadowWordPain"
        local nativeSpellInfo = G.GetSpellInfo
        G.GetSpellInfo = function(id)
            if id == 48125 then return "Shadow Word: Pain", "", SWP_ICON, 0, false, 0, 0, 0, 30 end
            if id == 70123 then return "Blistering Cold", "", "Interface\\Icons\\Spell_Frost_ChillingBlast", 0, false, 0, 2000, 0, 30 end
            return nativeSpellInfo(id)
        end
        local me = G.UnitGUID("player")
        local NPC = 0x00000A48
        H.phase = "combat log aura"
        H.fireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SPELL_AURA_APPLIED", me, "Tester", 0x511,
            guid1, "Frostbrood Vanquisher", NPC, 48125, "Shadow Word: Pain", 32, "DEBUFF")
        H.run(0.5)
        H.out("  combat log debuff icons shown: " .. iconShown(SWP_ICON))
        H.expect(iconShown(SWP_ICON) >= 1, "a debuff from the combat log is not shown on the plate")
        H.fireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SPELL_AURA_REMOVED", me, "Tester", 0x511,
            guid1, "Frostbrood Vanquisher", NPC, 48125, "Shadow Word: Pain", 32, "DEBUFF")
        H.run(0.5)
        H.expect(iconShown(SWP_ICON) == 0, "a debuff removed in the combat log stays shown")
        H.phase = "combat log cast"
        H.fireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SPELL_CAST_START", guid1, "Frostbrood Vanquisher", NPC,
            "", nil, 0, 70123, "Blistering Cold", 16)
        H.run(0.5)
        H.out("  combat log cast shown: " .. ours("Blistering Cold"))
        H.expect(ours("Blistering Cold") >= 1, "a cast from the combat log is not shown on the plate")
        H.fireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SPELL_CAST_SUCCESS", guid1, "Frostbrood Vanquisher", NPC,
            "", nil, 0, 70123, "Blistering Cold", 16)
        H.run(1.5)
        H.expect(ours("Blistering Cold") == 0, "a cast ended in the combat log stays shown")
        G.GetSpellInfo = nativeSpellInfo

        -- Raid icon on the plate; the combat log's skull flag names its GUID.
        H.phase = "raid icon"
        local icon3 = icons3[2]
        icon3:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
        icon3:SetTexCoord(0.75, 1, 0.25, 0.5)
        icon3:Show()
        H.run(0.3)
        H.expect(G.EUI_ENV.GetRaidTargetIndex(p3.unit) == 8, "the plate's raid icon is not read as the skull")
        H.fireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SPELL_AURA_APPLIED", me, "Tester", 0x511,
            "0xF130000D0B000042", "Stormwind Guard", 0x08000A18, 48125, "Shadow Word: Pain", 32, "DEBUFF")
        H.run(0.3)
        H.expect(G.EUI_ENV.UnitGUID(p3.unit) == "0xF130000D0B000042", "the marked plate's GUID is not taken from the combat log")

        -- Focus: an enemy player's plate resolves to it by name.
        H.phase = "focus"
        H.units.focus = { name = "Thrall", isPlayer = true, class = "Shaman", classFile = "SHAMAN", classId = 7,
                          health = 30000, healthMax = 30000, canAttack = true, reaction = 2 }
        H.fireEvent("PLAYER_FOCUS_CHANGED")
        H.run(0.3)
        H.expect(G.EUI_ENV.UnitIsUnit(p2.unit, "focus"), "the focus's plate is not resolved")
        H.units.focus = nil
        H.fireEvent("PLAYER_FOCUS_CHANGED")
        H.run(0.3)

        -- Class cache (2026-12-10): a friendly player's plate is blue, no class in
        -- it; once the player was the mouseover its plate keeps the class.
        H.phase = "class cache"
        do
            local p5 = NativePlate("Jaina", 80, 20000, 20000, 0, 0, 1)
            H.run(0.3)
            local E = G.EUI_ENV
            H.expect(p5.unit, "the friendly player's plate has no token")
            if p5.unit then
                local _, before = E.UnitClass(p5.unit)
                H.expect(before == nil, "an unseen friendly player has a class: " .. tostring(before))
                H.units.mouseover = { name = "Jaina", isPlayer = true, class = "Mage", classFile = "MAGE", classId = 8,
                                      health = 20000, healthMax = 20000, reaction = 5 }
                H.fireEvent("UPDATE_MOUSEOVER_UNIT")
                H.units.mouseover = nil
                H.run(0.3)
                local _, after = E.UnitClass(p5.unit)
                H.out("  Jaina after mouseover: " .. tostring(after))
                H.expect(after == "MAGE", "the mouseover's class is not cached for its plate: " .. tostring(after))
                H.expect(E.UnitName(p5.unit) == "Jaina", "the plate name reads our own level-prefixed text: " .. tostring(E.UnitName(p5.unit)))
                -- name-only: the class colour rides the text as an escape, which the
                -- client's own colour writes cannot undo (2026-12-10)
                local np = G.EUI_ENV.C_NamePlate.GetNamePlateForUnit(p5.unit)
                local fs = np and np.UnitFrame and np.UnitFrame.name
                local db = G.EllesmereUI.Lite and H.addonByName.ellesmereuinameplates.ns.db
                local fp = db and db.profile
                H.out("  Jaina name text: " .. tostring(fs and fs:GetText()) .. " nameOnly " .. tostring(fp and fp.friendlyNameOnly))
                if fs and fp and fp.friendlyNameOnly ~= false and fp.showFriendlyPlayers ~= false then
                    H.expect((fs:GetText() or ""):lower():find("|cff69ccf0", 1, true),
                        "the friendly name carries no class colour escape: " .. tostring(fs:GetText()))
                end
            end
            p5:Hide()
            H.run(0.2)
        end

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
