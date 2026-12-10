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

        -- Solo: no raid headers yet (PERF_AUDIT 2, built on the first group join)
        H.phase = "solo"
        local rfns = H.addonByName.ellesmereuiraidframes.ns
        local soloOn = rfns.db.profile.showWhenSolo
        if not soloOn then
            H.expect(not G.ERFGroupHeader1 and not G.ERFFlatHeader, "raid headers built while solo")
            H.expect(rfns._headersDeferredSolo == true, "header build not marked deferred")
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
        H.expect(G.ERFGroupHeader1 or G.ERFFlatHeader, "raid headers not built on group join")
        H.expect(not rfns._headersDeferredSolo, "header build still deferred in a group")
        local hdr1 = G.ERFGroupHeader1 or G.ERFFlatHeader
        H.expect(hdr1 and hdr1[1] and rfns._internals.GetFFD(hdr1[1]).styled, "late raid buttons not styled")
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

        H.phase = "party range"
        local function partyBtn(u)
            for _, w in ipairs(H.findAll(function(w)
                return w.GetAttribute and w:GetAttribute("unit") == u and (w.GetName and w:GetName() or ""):find("^ERFParty")
            end)) do return w end
        end
        H.units.party3.outOfRange = true
        H.run(0.5)
        local a3, a1 = partyBtn("party3"):GetAlpha(), partyBtn("party1"):GetAlpha()
        H.out(("range: party3 (far) alpha %.2f, party1 alpha %.2f"):format(a3, a1))
        H.expect(a3 < 0.9 and a1 > 0.99, "out-of-range party member not faded")
        H.units.party3.outOfRange = nil
        H.run(0.5)
        H.expect(partyBtn("party3"):GetAlpha() > 0.99, "party member back in range still faded")

        H.phase = "party role sort"
        H.units.party1.assignedRole = "HEALER"; H.units.party2.assignedRole = "DAMAGER"
        H.units.party3.assignedRole = "TANK";   H.units.party4.assignedRole = "DAMAGER"
        H.units.player.assignedRole = "DAMAGER"
        local rfdb = H.addonByName.ellesmereuiraidframes.ns.db.profile
        local oldSort = rfdb.partySortMode
        rfdb.partySortMode = "ROLE"
        H.fireEvent("PLAYER_ROLES_ASSIGNED")
        H.run(1)
        local order = {}
        local i = 1
        while G.ERFPartyHeader:GetAttribute("child" .. i) do
            local c = G.ERFPartyHeader:GetAttribute("child" .. i)
            if c:IsShown() then order[#order + 1] = tostring(G.UnitName(c:GetAttribute("unit") or "")) end
            i = i + 1
        end
        H.out("party role order: " .. table.concat(order, " "))
        H.expect(order[1] == "Garrosh" and order[2] == "Thrall", "role sort: tank, then healer first")
        rfdb.partySortMode = oldSort
        H.fireEvent("PLAYER_ROLES_ASSIGNED")
        H.run(0.5)

        H.phase = "party updates"
        H.units.party2.health = 1500
        H.fireEvent("UNIT_HEALTH", "party2")
        H.auras.party1 = { { name = "Frost Fever", icon = "Interface\\Icons\\Spell_DeathKnight_FrostFever",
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
        -- every raid unit exactly once (a re-entrant header update once showed
        -- group 2 in group 1's buttons: raid6-8 twice, raid2/4/5 missing)
        H.expect(units == "raid1 raid10 raid2 raid3 raid4 raid5 raid6 raid7 raid8 raid9", "raid units wrong: " .. units)

        H.phase = "raid role sort"
        H.units.raid4.assignedRole = "TANK"; H.units.raid3.assignedRole = "HEALER"
        local rfp = H.addonByName.ellesmereuiraidframes.ns.db.profile
        local oldRaidSort = rfp.sortMode
        rfp.sortMode = "ROLE"
        H.fireEvent("PLAYER_ROLES_ASSIGNED")
        H.run(1)
        local hdr = G.ERFGroupHeader1 or G.ERFFlatHeader
        local rorder = {}
        local k = 1
        while hdr and hdr:GetAttribute("child" .. k) do
            local c = hdr:GetAttribute("child" .. k)
            if c:IsShown() then rorder[#rorder + 1] = tostring(G.UnitName(c:GetAttribute("unit") or "")) end
            k = k + 1
        end
        H.out("raid role order (" .. tostring(hdr and hdr:GetName()) .. "): " .. table.concat(rorder, " "))
        H.expect(rorder[1] == "Raider4" and rorder[2] == "Raider3", "raid role sort: tank, then healer first")
        rfp.sortMode = oldRaidSort
        H.fireEvent("PLAYER_ROLES_ASSIGNED")
        H.run(0.5)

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

        -- Retail atlases -> 3.3.5 art (Compat_Widgets ATLAS table)
        H.phase = "atlas"
        local t = G.UIParent:CreateTexture()
        t:SetAtlas("UI-LFG-RoleIcon-Healer-Micro-GroupFinder")
        H.out("atlas healer -> " .. tostring(t:GetTexture()))
        H.expect(tostring(t:GetTexture()):find("PORTRAITROLES"), "role atlas not mapped")
        t:SetAtlas("RaidFrame-Icon-DebuffMagic")
        H.expect(tostring(t:GetTexture()):find("DispelMagic"), "dispel atlas not mapped")
        -- WotLK buff presets: Renew (139) follows every rank up to 48068
        local renew = G.EllesmereUI.BUFF_PRESETS.spells.coreheals[139]
        local hasTop = false
        for _, a in ipairs(renew and renew.alts or {}) do if a == 48068 then hasTop = true end end
        H.out("Renew alts: " .. #(renew and renew.alts or {}))
        H.expect(hasTop, "Renew preset lacks rank 14 (48068)")
        t:SetAtlas("No-Such-Atlas")
        H.expect(t:GetTexture() == nil, "unknown atlas left old art: " .. tostring(t:GetTexture()))
        -- Pet frames' heal prediction (upstream 10.1.1): no SetClipsChildren on
        -- 3.3.5, so the value is capped at the missing health instead
        H.phase = "pet heal prediction"
        do
            local PF = rfns._PF
            local b = G.CreateFrame("Frame", nil, G.UIParent)
            b._health = G.CreateFrame("StatusBar", nil, b)
            b._health:SetSize(80, 20)
            b._health:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
            local E = G.EUI_ENV
            local oInc, oHp, oMax = rawget(E, "UnitGetIncomingHeals"), rawget(E, "UnitHealth"), rawget(E, "UnitHealthMax")
            E.UnitGetIncomingHeals = function() return 9000 end
            E.UnitHealth = function() return 7000 end
            E.UnitHealthMax = function() return 10000 end
            local s = { healPredictionPets = true }
            H.call(PF.PaintPred, b, "player", s)
            local p = PF.pred[b]
            H.expect(p and p.bar, "no pet prediction bar built")
            if p then
                local v = p.bar:GetValue()
                H.out("pet prediction value: " .. tostring(v))
                H.expect(v == 3000, "pet prediction not capped at missing health: " .. tostring(v))
            end
            E.UnitGetIncomingHeals, E.UnitHealth, E.UnitHealthMax = oInc, oHp, oMax
        end
        H.slash("/eui")
        H.run(1)
    end,
}
