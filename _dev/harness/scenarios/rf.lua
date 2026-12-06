-- EllesmereUI 3.3.5 port, PLAN step 7: RaidFrames load, build, react to the group.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/rf.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },  -- repo first; the game folder for the user's other addons
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUIRaidFrames" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIRaidFrames" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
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
        local function shownButtons(prefix)
            local n, units = 0, {}
            for _, w in ipairs(H.findAll(function(w)
                return w.GetAttribute and w:GetAttribute("unit") and w.GetName and (w:GetName() or ""):find("^" .. prefix)
            end)) do
                if H.visible(w) then n = n + 1; units[#units + 1] = w:GetAttribute("unit") end
            end
            table.sort(units)
            return n, table.concat(units, " ")
        end

        -- Party of five
        H.phase = "party"
        local roster = {
            { name = "Thrall", class = "Shaman", classFile = "SHAMAN", classId = 7, powerType = 0 },
            { name = "Jaina", class = "Mage", classFile = "MAGE", classId = 8, powerType = 0, health = 4000 },
            { name = "Garrosh", class = "Warrior", classFile = "WARRIOR", classId = 1, powerType = 1 },
            { name = "Valeera", class = "Rogue", classFile = "ROGUE", classId = 4, powerType = 3, dead = true },
        }
        for i, m in ipairs(roster) do
            m.isPlayer, m.level, m.reaction = true, 80, 5
            H.units["party" .. i] = m
        end
        H.units.player.leader = true
        H.fireEvent("PARTY_MEMBERS_CHANGED")
        H.fireEvent("GROUP_ROSTER_UPDATE")
        H.run(2)
        local n, units = shownButtons("ERFParty")
        H.out("party buttons shown: " .. n .. "  " .. units)
        H.expect(n == 5, "expected 5 party buttons, got " .. n)
        for _, w in ipairs(H.findAll(function(w)
            return w.GetAttribute and w:GetAttribute("unit") and (w.GetName and w:GetName() or ""):find("^ERFParty") and H.visible(w)
        end)) do
            local texts = {}
            for _, t in ipairs(H.findAll(function(t) return t.GetText and H.visible(t) end)) do
                local p = t
                while p and p ~= w do p = H.state[p].parent end
                if p and H.textOf(t) and H.textOf(t) ~= "" then texts[#texts + 1] = H.textOf(t) end
            end
            local x, y = w:GetCenter()
            H.out(("  %-7s %3dx%-3d at %s,%s  %s"):format(w:GetAttribute("unit"), w:GetWidth(), w:GetHeight(),
                tostring(x and math.floor(x)), tostring(y and math.floor(y)), table.concat(texts, " | ")))
            H.expect(#texts > 0, w:GetAttribute("unit") .. " button shows no text")
        end

        H.phase = "party right click"
        local p1btn
        for _, w in ipairs(H.findAll(function(w)
            return w.GetAttribute and w:GetAttribute("unit") == "party1" and (w.GetName and w:GetName() or ""):find("^ERFParty")
        end)) do p1btn = w end
        H.click(p1btn, "RightButton")
        H.run(0.2)
        local menu = G.EllesmereUIUnitMenu
        H.expect(menu and menu.unit == "party1" and G.DropDownList1:IsShown(), "right click opened no unit menu for party1")
        H.out("right click menu: " .. tostring(menu and menu.unit) .. " shown=" .. tostring(G.DropDownList1:IsShown()))
        G.CloseDropDownMenus()

        H.phase = "party updates"
        H.units.party2.health = 1500
        H.fireEvent("UNIT_HEALTH", "party2")
        H.auras.party1 = { { name = "Frost Fever", icon = "Interface\Icons\Spell_DeathKnight_FrostFever",
            duration = 15, remaining = 10, caster = "target", harmful = true, debuffType = "Disease" } }
        H.fireEvent("UNIT_AURA", "party1")
        H.fireEvent("READY_CHECK", "Thrall", 30)
        H.units.party1.readyCheck = "ready"; H.units.party2.readyCheck = "waiting"
        H.fireEvent("READY_CHECK_CONFIRM", "party1", 1)
        H.run(1)
        H.fireEvent("READY_CHECK_FINISHED")
        H.run(1)

        -- Raid of ten
        H.phase = "raid"
        local classes = { {"Priest","PRIEST",5}, {"Druid","DRUID",11}, {"Paladin","PALADIN",2},
            {"Hunter","HUNTER",3}, {"Warlock","WARLOCK",9}, {"Death Knight","DEATHKNIGHT",6} }
        for i = 1, 4 do H.units["party" .. i] = nil end
        H.units.raid1 = H.units.player
        H.units.player.rank, H.units.player.subgroup = 2, 1
        for i = 2, 10 do
            local c = classes[(i % #classes) + 1]
            H.units["raid" .. i] = { name = "Raider" .. i, class = c[1], classFile = c[2], classId = c[3],
                isPlayer = true, level = 80, reaction = 5, subgroup = i <= 5 and 1 or 2 }
        end
        for i = 2, 5 do H.units["party" .. (i - 1)] = H.units["raid" .. i] end
        H.fireEvent("RAID_ROSTER_UPDATE")
        H.fireEvent("PARTY_MEMBERS_CHANGED")
        H.run(2)
        n, units = shownButtons("ERF")
        H.out("raid buttons shown: " .. n .. "  " .. units)
        H.expect(n >= 10, "expected 10 raid buttons, got " .. n)

        -- Leave the group
        H.phase = "solo"
        for i = 1, 40 do H.units["raid" .. i] = nil end
        H.units.raid1 = nil
        for i = 1, 4 do H.units["party" .. i] = nil end
        H.fireEvent("RAID_ROSTER_UPDATE")
        H.fireEvent("PARTY_MEMBERS_CHANGED")
        H.run(2)
        n = shownButtons("ERF")
        H.out("buttons shown solo: " .. n)

        -- Options: every Raid Frames page
        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local EUI = G.EllesmereUI
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("RaidFrames") then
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
                    if page == "Frames" then
                        local pv = H.addonByName.ellesmereuiraidframes.ns._previewInternals.previewFrames
                        local shown = 0
                        for _, f in ipairs(pv) do if H.visible(f) then shown = shown + 1 end end
                        H.out("  raid preview frames shown: " .. shown)
                        H.expect(shown == 25, "raid preview shows " .. shown .. " frames, expected 25")
                    end
                end
            end
        end
        H.expect(pages > 0, "no Raid Frames option pages")
        H.slash("/eui")
        H.run(1)
    end,
}
