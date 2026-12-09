-- EllesmereUI 3.3.5 port, PLAN step 15: Resource & Cast Bars. A rogue (energy, combo
-- points): the bars load, follow power and combo point events, the cast bar shows a
-- player cast, the swing and mirror timers run, then every option page.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/rb.lua
-- Another class: RB_CLASS=DEATHKNIGHT (DRUID, SHAMAN, WARLOCK, WARRIOR, ...).
local CLASSES = {
    ROGUE = { "Rogue", 4 }, DRUID = { "Druid", 11 }, SHAMAN = { "Shaman", 7 }, DEATHKNIGHT = { "Death Knight", 6 },
    WARLOCK = { "Warlock", 9 }, WARRIOR = { "Warrior", 1 }, PALADIN = { "Paladin", 2 }, HUNTER = { "Hunter", 3 },
    MAGE = { "Mage", 8 }, PRIEST = { "Priest", 5 },
}
local CLASS = os.getenv("RB_CLASS") or "ROGUE"
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales",
               "EllesmereUIResourceBars" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIResourceBars" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = CLASSES[CLASS][1], classFile = CLASS, classId = CLASSES[CLASS][2],
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    -- Dual wield 2.6 / 1.8 s, a 2.9 s ranged weapon.
    stubs = { UnitAttackSpeed = function() return 2.6, 1.8 end,
              UnitRangedDamage = function() return 2.9, 0, 0, 0, 0, 100 end },
    units = { target = { name = "Training Dummy", level = 83, classification = "elite",
                         health = 100000, healthMax = 200000, canAttack = true, reaction = 2 } },
    run = function(H)
        local G = H.G
        local EUI = G.EllesmereUI
        H.phase = "after login"
        H.run(3)
        H.expect(G.EllesmereUIResourceBarsDB ~= nil, "the module's saved variables were not set up")

        local function ev(name, ...)
            H.phase = "event " .. name
            H.fireEvent(name, ...)
            H.run(0.3)
        end
        ev("PLAYER_TARGET_CHANGED")
        ev("PLAYER_REGEN_DISABLED")
        ev("UNIT_ENERGY", "player")
        ev("UNIT_COMBO_POINTS", "player")
        ev("UNIT_MANA", "player")
        ev("UNIT_RAGE", "player")
        ev("UNIT_RUNIC_POWER", "player")
        ev("RUNE_POWER_UPDATE", 1, true)
        ev("RUNE_TYPE_UPDATE", 1)
        ev("PLAYER_TOTEM_UPDATE", 1)
        ev("UNIT_HEALTH", "player")
        ev("UNIT_MAXHEALTH", "player")
        ev("UNIT_DISPLAYPOWER", "player")
        ev("UPDATE_SHAPESHIFT_FORM")
        ev("SPELL_UPDATE_COOLDOWN")
        ev("ACTIONBAR_UPDATE_COOLDOWN")

        -- What is shown for the class.
        local function vis(name) local f = G[name]; return f and H.visible(f) and "shown" or (f and "hidden" or "none") end
        for _, n in ipairs({ "ERB_SecondaryFrame", "ERB_CastBarFrame", "ERB_GCDBarFrame", "ERB_SwingTimerFrame",
            "ERB_MirrorBars", "ERB_TotemBarFrame", "ERB_CallTotemBarFrame" }) do
            H.out(("  %-22s %s"):format(n, vis(n)))
        end
        -- Visible status bars of the module: health, power, cast and so on.
        local function ours(w)
            local p = w
            while p do
                local n = p.GetName and p:GetName()
                if n and (n:find("^ERB_") or n:find("^EllesmereUIResourceBars")) then return true end
                p = p.GetParent and p:GetParent()
            end
        end
        local bars = H.findAll(function(w)
            return w.GetObjectType and w:GetObjectType() == "StatusBar" and H.visible(w) and ours(w)
        end)
        for _, b in ipairs(bars) do
            local _, mx = b:GetMinMaxValues()
            H.out(("  bar %-30s %s / %s"):format(tostring(b:GetName()), tostring(b:GetValue()), tostring(mx)))
        end
        -- A player cast on the cast bar.
        H.phase = "player cast"
        local me = H.unitOf("player")
        me.cast = { name = "Hearthstone", icon = "Interface\\Icons\\INV_Misc_Rune_01", duration = 3, castID = 7 }
        H.fireEvent("UNIT_SPELLCAST_START", "player", "Hearthstone", "", 7)
        H.run(0.5)
        local n = #H.findText("^Hearthstone$")
        H.out("  cast name shown: " .. n)
        H.expect(n >= 1, "the player's cast is not on the cast bar")
        H.run(1)
        local cf = G.ERB_CastBarFrame
        H.out(("  cast state: casting %s start %s end %s native %s bar %s sb %s"):format(tostring(cf._casting),
            tostring(cf._startTime), tostring(cf._endTime), tostring(cf._nativeFill), tostring(cf._bar and cf._bar:GetName()),
            tostring(cf._bar and cf._bar._sb and cf._bar._sb:GetValue())))
        local cb = G.ERB_CastBar
        local _, cmx = cb:GetMinMaxValues()
        H.out(("  cast bar mid-cast: %.2f / %.2f, frame alpha %.2f"):format(cb:GetValue(), cmx,
            G.ERB_CastBarFrame:GetEffectiveAlpha()))
        -- The fill is the cast's progress (0..1), halfway after 1.5 of 3 seconds.
        H.expect(cb:GetValue() / cmx > 0.3 and cb:GetValue() / cmx < 0.8,
            "the cast bar does not run with the cast")
        H.expect(cf._nativeFill, "the cast bar fill is not on the per-frame timer")
        H.expect(not G.CastingBarFrame:IsVisible(), "Blizzard's cast bar shows next to the EUI one")
        me.cast = nil
        H.fireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Hearthstone", "", 7)
        H.fireEvent("UNIT_SPELLCAST_STOP", "player", "Hearthstone", "", 7)
        H.run(1)
        local cf2 = G.ERB_CastBarFrame
        H.out(("  cast bar after the cast: casting %s, name '%s', frame alpha %.2f"):format(tostring(cf2._casting),
            tostring(cf2._nameText and cf2._nameText:GetText()), cf2:GetEffectiveAlpha()))
        H.expect(not cf2._casting and (cf2._nameText:GetText() or "") == "", "the cast bar is not idle after the cast")

        -- Swing timer (turned on): melee swings in the combat log, main and off hand.
        H.phase = "swing"
        local ns0 = H.addonByName.ellesmereuiresourcebars.ns
        local db0 = ns0.ERB and ns0.ERB.db
        if db0 then
            db0.profile.swingTimer.enabled = true
            db0.profile.swingTimer.visibility = "always"
            H.call(ns0.ST_Apply)
        end
        H.run(0.5)
        H.fireEvent("PLAYER_ENTER_COMBAT")
        local guid = G.UnitGUID("player")
        local function swing()
            H.fireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SWING_DAMAGE", guid, "Tester", 0x511,
                "0xF130000001000001", "Training Dummy", 0xA48, 1200, -1, 1, 0, 0, 0, nil, nil, nil)
        end
        swing()          -- main hand
        H.run(0.05)
        swing()          -- off hand, at the same moment
        H.run(1)
        local sf = G.ERB_SwingTimerFrame
        H.out("  swing frame: " .. (sf and (H.visible(sf) and "shown" or "hidden") or "none"))
        local rows = H.findAll(function(w)
            if not (w.GetObjectType and w:GetObjectType() == "StatusBar" and H.visible(w)) then return false end
            local p = w
            while p do if p == sf then return true end p = p.GetParent and p:GetParent() end
        end)
        local maxes = {}
        for _, b in ipairs(rows) do
            local _, mx = b:GetMinMaxValues()
            maxes[#maxes + 1] = mx
            H.out(("  swing row %.2f / %.2f"):format(b:GetValue(), mx))
        end
        table.sort(maxes)
        H.expect(#maxes >= 2 and math.abs(maxes[#maxes - 1] - 1.8) < 0.01 and math.abs(maxes[#maxes] - 2.6) < 0.01,
            "the swing timer does not run a 2.6 s main hand and a 1.8 s off hand")
        H.fireEvent("PLAYER_LEAVE_COMBAT")

        -- Mirror timer: breath, with the Breath bar turned on.
        H.phase = "mirror timer"
        local ns = H.addonByName.ellesmereuiresourcebars.ns
        local db = ns.ERB and ns.ERB.db
        H.expect(db ~= nil, "no ERB db on ns")
        if db then
            db.profile.mirrorTimer.breath.enabled = true
            H.call(ns.MT_Apply)
        end
        local breathAt = H.now
        G.GetMirrorTimerProgress = function() return math.max(0, 60000 - (H.now - breathAt) * 1000) end
        ev("MIRROR_TIMER_START", "BREATH", 60000, 60000, -1, 0, "Breath")
        H.run(2)
        local K1 = ns.MT_KINDS and ns.MT_KINDS[1]
        H.out(("  breath kind: built %s active %s enabled %s"):format(tostring(K1 and K1.built),
            tostring(K1 and K1.active ~= nil), tostring(db and db.profile.mirrorTimer.breath.enabled)))
        local mb = G.ERB_Mirror_breath
        H.out("  breath frame: " .. (mb and (H.visible(mb) and "shown" or "hidden") or "none"))
        local fills = H.findAll(function(w)
            if not (w.GetObjectType and w:GetObjectType() == "StatusBar" and H.visible(w)) then return false end
            local p = w
            while p do if p == mb then return true end p = p.GetParent and p:GetParent() end
        end)
        for _, b in ipairs(fills) do
            local _, mx = b:GetMinMaxValues()
            H.out(("  breath bar %.1f / %.1f"):format(b:GetValue(), mx))
        end
        H.expect(#fills == 1 and fills[1]:GetValue() > 50 and fills[1]:GetValue() < 59,
            "the Breath bar does not count down (58 of 60 s after 2 s)")
        ev("MIRROR_TIMER_STOP", "BREATH")
        ev("PLAYER_REGEN_ENABLED")

        -- Options: every Resource Bars page
        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("ResourceBars") then
                H.call(EUI.SelectModule, EUI, key)
                H.run(0.3)
                for _, page in ipairs(m.pages or {}) do
                    H.phase = "page " .. key .. " / " .. tostring(page)
                    H.call(EUI.SelectPage, EUI, page)
                    H.run(0.3)
                    pages = pages + 1
                    local c = H.countVisibleText(G.EllesmereUIFrame)
                    H.out(("  %-28s %-30s %4d texts"):format(key, tostring(page), c))
                    H.expect(c >= 5, ("page %s / %s shows only %d texts"):format(key, tostring(page), c))
                end
            end
        end
        H.expect(pages > 0, "no Resource Bars option pages")
        H.slash("/eui")
        H.run(1)
        H.phase = "idle"
        H.run(10)
    end,
}
