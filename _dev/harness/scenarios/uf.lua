-- EllesmereUI 3.3.5 port, PLAN step 6: UnitFrames load, build, react to units.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/uf.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },  -- repo first; the game folder for the user's other addons
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUIUnitFrames" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIUnitFrames" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    stubs = { IsResting = function() return 1 end },  -- in an inn: the rest indicator builds
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    auras = {
        player = {
            { name = "Blessing of Kings", icon = "Interface\\Icons\\Spell_Magic_GreaterBlessingofKings",
              duration = 600, remaining = 590, caster = "player", spellId = 20217 },
            { name = "Weakened Soul", icon = "Interface\\Icons\\Spell_Holy_AshesToAshes",
              duration = 15, remaining = 9, caster = "player", spellId = 6788, harmful = true, debuffType = "Magic" },
        },
    },
    run = function(H)
        local G = H.G
        H.phase = "after login"
        H.run(3)
        local function F(n) return G["EllesmereUIUnitFrames_" .. n] end
        H.expect(F("Player") and H.visible(F("Player")), "player frame not shown")
        H.out("player frame texts: " .. H.countVisibleText(F("Player")))
        -- The whole build ran (a login error there left the target unstyled and
        -- the frames off the unlock list).
        local reg = G.EllesmereUI._unlockRegisteredElements or {}
        H.expect(reg.player and reg.target, "player/target not registered with unlock mode")

        -- Target: a hostile caster
        H.phase = "target"
        H.units.target = { name = "Kobold Geomancer", level = 80, classification = "elite", reaction = 2,
            canAttack = true, health = 6000, healthMax = 12000, powerType = 0, power = 3000, powerMax = 5000 }
        H.units.targettarget = H.units.player
        H.fireEvent("PLAYER_TARGET_CHANGED")
        H.run(0.5)
        H.expect(H.visible(F("Target")), "target frame not shown")
        H.out("target frame texts: " .. H.countVisibleText(F("Target")) .. "  " ..
            table.concat((function()
                local t = {}
                for _, w in ipairs(H.findAll(function(w) return w.GetText and H.visible(w) end)) do
                    local p = w
                    while p and p ~= F("Target") do p = H.state[p].parent end
                    if p and H.textOf(w) and H.textOf(w) ~= "" then t[#t + 1] = H.textOf(w) end
                end
                return t
            end)(), " | "))

        H.phase = "target cast"
        H.units.target.cast = { name = "Fireball", duration = 3, castID = 7 }
        H.fireEvent("UNIT_SPELLCAST_START", "target", "Fireball", "", 7)
        H.run(0.5)
        local cb = F("Target").Castbar
        H.expect(cb and cb:IsShown(), "target castbar not shown during a cast")
        if cb then
            local mn, mx = cb:GetMinMaxValues()
            H.out(("target castbar: shown=%s value=%.2f/%.2f text=%s"):format(tostring(cb:IsShown()),
                cb:GetValue(), mx, tostring(cb.Text and cb.Text:GetText())))
        end
        H.run(3)
        H.units.target.cast = nil
        H.fireEvent("UNIT_SPELLCAST_STOP", "target", "Fireball", "", 7)
        H.run(2)
        H.expect(not (cb and cb:IsShown()), "target castbar still shown after the cast ended")

        H.phase = "target channel interrupted"
        H.units.target.channel = { name = "Drain Life", duration = 5 }
        H.fireEvent("UNIT_SPELLCAST_CHANNEL_START", "target", "Drain Life", "")
        H.run(1)
        H.expect(cb and cb:IsShown(), "target castbar not shown during a channel")
        H.units.target.channel = nil
        H.fireEvent("UNIT_SPELLCAST_INTERRUPTED", "target", "Drain Life", "")
        H.run(3)

        -- Player cast
        H.phase = "player cast"
        H.units.player.cast = { name = "Flash of Light", duration = 1.5, castID = 9 }
        H.fireEvent("UNIT_SPELLCAST_START", "player", "Flash of Light", "", 9)
        H.run(0.5)
        H.units.player.cast = nil
        H.fireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Flash of Light", "", 9)
        H.fireEvent("UNIT_SPELLCAST_STOP", "player", "Flash of Light", "", 9)
        H.run(1)

        -- Pet and focus
        H.phase = "pet"
        H.units.pet = { name = "Wolf", level = 80, powerType = 2, power = 80, powerMax = 100, reaction = 5 }
        H.fireEvent("UNIT_PET", "player")
        H.run(0.5)
        H.phase = "focus"
        H.units.focus = H.units.target
        H.fireEvent("PLAYER_FOCUS_CHANGED")
        H.run(0.5)

        -- Target lost (plays the lost-target sound: PlaySound must get a name or id)
        H.phase = "target cleared"
        local oldTarget, oldTT = H.units.target, H.units.targettarget
        H.units.target, H.units.targettarget = nil, nil
        H.fireEvent("PLAYER_TARGET_CHANGED")
        H.run(0.5)
        H.units.target, H.units.targettarget = oldTarget, oldTT
        H.fireEvent("PLAYER_TARGET_CHANGED")
        H.run(0.5)

        -- Boss
        H.phase = "boss"
        H.units.boss1 = { name = "Lord Marrowgar", level = -1, classification = "worldboss", reaction = 2,
            canAttack = true, health = 900000, healthMax = 1000000 }
        H.fireEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
        H.run(1)

        -- Auras change, health change
        H.phase = "updates"
        H.auras.target = { { name = "Corruption", icon = "Interface\\Icons\\Spell_Shadow_AbominationExplosion",
            duration = 18, remaining = 12, caster = "player", harmful = true, debuffType = "Magic" } }
        H.fireEvent("UNIT_AURA", "target")
        H.units.target.health = 3000
        H.fireEvent("UNIT_HEALTH", "target")
        H.fireEvent("UNIT_POWER", "target", "MANA")
        H.run(1)

        -- Target lost
        H.phase = "target lost"
        H.units.target = nil
        H.units.targettarget = nil
        H.fireEvent("PLAYER_TARGET_CHANGED")
        H.run(1)

        -- Options: every Unit Frames page
        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local EUI = G.EllesmereUI
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages, units = 0, 0
        for key, m in pairs(modules) do
            if key:find("UnitFrames") then
                H.call(EUI.SelectModule, EUI, key)
                H.run(0.3)
                for _, page in ipairs(m.pages or {}) do
                    H.phase = "page " .. key .. " / " .. tostring(page)
                    H.call(EUI.SelectPage, EUI, page)
                    H.run(0.3)
                    pages = pages + 1
                    local n = H.countVisibleText(G.EllesmereUIFrame)
                    H.out(("  %-28s %-30s %4d texts"):format(key, tostring(page), n))
                    H.expect(n >= 5, ("page %s / %s shows only %d texts"):format(key, tostring(page), n))
                    -- 2026-12-10: the Focus unit's page crashed (retail SetPassThroughButtons
                    -- on the unsupported-setting hit frames): every unit of the unit picker.
                    local env = EUI._ModuleNS.EllesmereUIUnitFrames._UFO_OptEnv
                    if env and env.optState and env.optState.selectedUnit then
                        local was = env.optState.selectedUnit
                        for _, unit in ipairs({ "player", "target", "focus" }) do
                            H.phase = "page " .. key .. " / " .. tostring(page) .. " / " .. unit
                            env.optState.selectedUnit = unit
                            H.call(EUI.RefreshPage, EUI, true)
                            H.run(0.2)
                            units = units + 1
                        end
                        env.optState.selectedUnit = was
                    end
                end
            end
        end
        H.expect(pages > 0, "no Unit Frames option pages")
        H.expect(units > 0, "no unit picker page was visited per unit")
        H.slash("/eui")
        H.run(1)
    end,
}
