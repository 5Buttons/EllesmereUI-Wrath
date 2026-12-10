-- EllesmereUI 3.3.5 port: AuraBuff Reminders (the Forever path). Login, the
-- events the reminders follow (auras, bags, rest, group, ready check, combat),
-- then every option page.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/abr.lua
-- (player class: set ABR_CLASS=MAGE etc. in the environment; default WARRIOR)
local CLASSES = {
    WARRIOR = { "Warrior", 1 }, PALADIN = { "Paladin", 2 }, HUNTER = { "Hunter", 3 },
    ROGUE = { "Rogue", 4 }, PRIEST = { "Priest", 5 }, DEATHKNIGHT = { "Death Knight", 6 },
    SHAMAN = { "Shaman", 7 }, MAGE = { "Mage", 8 }, WARLOCK = { "Warlock", 9 }, DRUID = { "Druid", 11 },
}
local cls = (os and os.getenv and os.getenv("ABR_CLASS")) or "WARRIOR"
local c = CLASSES[cls] or CLASSES.WARRIOR
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales",
               "EllesmereUIAuraBuffReminders" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIAuraBuffReminders" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = c[1], classFile = cls, classId = c[2],
               race = "Orc", raceFile = "Orc", level = 80 },
    run = function(H)
        local G = H.G
        local EUI = G.EllesmereUI
        H.phase = "after login"
        H.run(3)
        H.expect(EUI._ModuleNS and EUI._ModuleNS.EllesmereUIAuraBuffReminders ~= nil, "the module did not load")

        local function ev(name, ...)
            H.phase = "event " .. name
            H.fireEvent(name, ...)
            H.run(0.3)
        end
        ev("PLAYER_ENTERING_WORLD")
        ev("ZONE_CHANGED_NEW_AREA")
        ev("UNIT_AURA", "player")
        ev("BAG_UPDATE", 0)
        ev("UNIT_INVENTORY_CHANGED", "player")
        ev("PLAYER_UPDATE_RESTING")
        ev("SPELLS_CHANGED")
        ev("LEARNED_SPELL_IN_TAB", 1)
        ev("PARTY_MEMBERS_CHANGED")
        ev("RAID_ROSTER_UPDATE")
        ev("READY_CHECK", "Someone", 30)
        H.run(1)
        ev("READY_CHECK_FINISHED")
        ev("PLAYER_REGEN_DISABLED")
        H.run(1)
        ev("PLAYER_REGEN_ENABLED")
        ev("UNIT_PET", "player")
        ev("ACTIVE_TALENT_GROUP_CHANGED")
        H.run(2)

        -- WotLK buff families (EllesmereUI_BuffPresets): top ranks, Dalaran
        -- Intellect, and Blessing of Might covering Battle Shout (no stacking).
        H.phase = "buff families"
        local F = EUI.FOREVER_BUFF_FAMILIES
        local function last(t) return t[#t] end
        H.expect(last(F.fort.single) == 48161 and last(F.fort.group) == 48162, "Fortitude: top ranks missing")
        H.expect(last(F.mark.single) == 48469 and last(F.mark.group) == 48470, "Mark of the Wild: top ranks missing")
        H.expect(last(F.ai.single) == 42995 and last(F.ai.group) == 43002, "Arcane Intellect: top ranks missing")
        H.expect(last(F.bshout.single) == 47436, "Battle Shout: top rank missing")
        local dal = false
        for _, id in ipairs(F.ai.names) do if id == 61316 then dal = true end end
        H.expect(dal, "Dalaran Brilliance not in the Arcane Intellect names")
        local known = G.IsSpellKnown
        G.IsSpellKnown = function(id) return id == 47436 end
        H.auras.player = { { name = "Spell 48932", spellId = 48932, duration = 600, remaining = 600, caster = "party1" } }
        local aura = EUI.ForeverFamilyAura("player", F.bshout)
        H.expect(aura and aura.spellId == 48932, "Blessing of Might (550 AP) should count as Battle Shout (548 AP)")
        H.auras.player = { { name = "Spell 48931", spellId = 48931, duration = 600, remaining = 600, caster = "party1" } }
        H.expect(EUI.ForeverFamilyAura("player", F.bshout) == false, "Might rank 9 (410 AP) is weaker than Battle Shout 548")
        H.auras.player = {}

        -- 2026-12-10: the first reminder icon crashed on creation (retail
        -- SetPassThroughButtons). Every spell known, no buffs: the class's
        -- first raid buff takes the provider button, a second one (PRIEST:
        -- Shadow Protection after Fortitude) its own EABR_IconN.
        H.phase = "reminder icon"
        G.IsSpellKnown = function() return true end
        -- The saved profile hides Raid Buffs in the open world: show them here.
        local E = H.addonByName.ellesmereuiaurabuffreminders.ns._abrInternals.EABR
        local sectionShows = E.SectionShows
        E.SectionShows = function() return true end
        ev("SPELLS_CHANGED")
        ev("UNIT_AURA", "player")
        H.call(G._EABR_RequestRefresh)
        H.run(2)
        local RAID_BUFF_CLASS = { DRUID = true, WARRIOR = true, PRIEST = true, MAGE = true }
        if RAID_BUFF_CLASS[cls] then H.expect(G.EABR_ProviderCast ~= nil, "no provider reminder button was created") end
        if cls == "PRIEST" then H.expect(G.EABR_Icon1 ~= nil, "no reminder icon for the second priest buff") end
        H.out("  EABR_Icon1 " .. tostring(G.EABR_Icon1 and G.EABR_Icon1:IsShown()) .. " provider " .. tostring(G.EABR_ProviderCast and G.EABR_ProviderCast:IsShown()))
        G.IsSpellKnown = known

        -- 3.3.5a Flask or Elixirs: a Flask of the Frost Wyrm in the bags, no flask
        -- up -> an icon that uses it; with the flask's aura up -> none.
        H.phase = "flask"
        local cInfo, cLink = G.GetContainerItemInfo, G.GetContainerItemLink
        local FLASK = "|cffffffff|Hitem:46376:0:0:0:0:0:0:0:80|h[Flask of the Frost Wyrm]|h|r"
        G.GetContainerItemInfo = function(bag, slot)
            if bag == 0 and slot == 1 then return "Interface\\Icons\\INV_Alchemy_EndlessFlask_04", 2, nil, 1, nil, nil, FLASK end
            return cInfo(bag, slot)
        end
        G.GetContainerItemLink = function(bag, slot)
            if bag == 0 and slot == 1 then return FLASK end
            return cLink(bag, slot)
        end
        local function FlaskIcon()
            for i = 1, 20 do
                local b = G["EABR_Icon" .. i]
                if b and b:IsShown() and tostring(b:GetAttribute("item1") or b:GetAttribute("macrotext1") or ""):find("46376") then return b end
            end
        end
        ev("BAG_UPDATE", 0)
        ev("BAG_UPDATE_DELAYED")
        H.run(2)
        H.expect(FlaskIcon() ~= nil, "no Flask reminder with a Flask of the Frost Wyrm in the bags")
        H.auras.player = { { name = "Flask of the Frost Wyrm", spellId = 53755, duration = 3600, remaining = 3600, caster = "player" } }
        ev("UNIT_AURA", "player")
        H.call(G._EABR_RequestRefresh)
        H.run(2)
        H.expect(FlaskIcon() == nil, "Flask reminder still shown with the flask up")
        H.auras.player = {}
        G.GetContainerItemInfo, G.GetContainerItemLink = cInfo, cLink
        E.SectionShows = sectionShows

        -- WotLK class buffs, weapon buffs and scrolls (2026-12-10)
        H.phase = "class and weapon buffs"
        do
            local E2 = H.addonByName.ellesmereuiaurabuffreminders.ns._abrInternals.EABR
            local CB = E2.FvClassBuffs()
            local function find(class, key)
                for _, b in ipairs(CB[class] or {}) do if b.key == key then return b end end
            end
            local function hasLineEnding(b, id)
                for _, line in ipairs(b and b.lines or {}) do if line[#line] == id then return true end end
            end
            H.expect(hasLineEnding(find("PALADIN", "paladinaura"), 48942), "Devotion Aura: top rank 48942 missing")
            H.expect(hasLineEnding(find("PALADIN", "paladinaura"), 32223), "Crusader Aura missing")
            H.expect(hasLineEnding(find("PALADIN", "blessing"), 48932), "Blessing of Might: top rank missing")
            H.expect(hasLineEnding(find("PALADIN", "blessing"), 20911), "Blessing of Sanctuary missing")
            H.expect(hasLineEnding(find("HUNTER", "aspect"), 27044), "Aspect of the Hawk: top rank missing")
            H.expect(hasLineEnding(find("HUNTER", "aspect"), 61847), "Aspect of the Dragonhawk missing")
            H.expect(hasLineEnding(find("WARLOCK", "demonarmor"), 47893), "Fel Armor missing")
            H.expect(hasLineEnding(find("PRIEST", "innerfire"), 48168), "Inner Fire: top rank missing")
            local W = {}
            for _, b in ipairs(E2.FV_WEAPON_BUFFS) do W[b.key] = b end
            H.expect(W.instant.items[#W.instant.items] == 43231, "Instant Poison IX missing")
            H.expect(W.flametongue.spells[#W.flametongue.spells] == 58790, "Flametongue rank 10 missing")
            H.expect(W.firestone.items[#W.firestone.items] == 41174 and #W.firestone.items == #W.firestone.create,
                "Grand Firestone / create ranks out of step")
        end

        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("AuraBuff") then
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
                end
            end
        end
        H.expect(pages > 0, "no AuraBuff Reminders option pages")
        H.slash("/eui")
        H.run(1)
        H.phase = "idle"
        H.run(10)
    end,
}
