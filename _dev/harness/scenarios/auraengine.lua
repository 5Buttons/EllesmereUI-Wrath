-- EllesmereUI 3.3.5 port: the aura engine reuses its scan records and layout scratch
-- (PERF_AUDIT item 5). Auras come and go; the icons must follow.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/auraengine.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUILocales" },
    tested = { "EllesmereUI" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    auras = { player = {} },
    run = function(H)
        local G = H.G
        H.run(2)
        local E = G.EllesmereUI.AuraEngine
        local c = E.NewContainer(G.UIParent)
        c:SetUnit("player")
        c:AddAuraGroup("buffs", "HELPFUL", { maxFrameCount = 8, sortDirection = E.SortDirection.Reverse,
            layout = { elementWidth = 20, elementSpacing = 2 } })
        c:AddAuraGroup("debuffs", "HARMFUL", { maxFrameCount = 8, layout = { elementWidth = 30, forceNewLine = true } })

        local function aura(name, harmful)
            return { name = name, icon = "Interface\\Icons\\INV_Misc_QuestionMark", duration = 60,
                     remaining = 50, caster = "player", harmful = harmful }
        end
        local function shown(key)
            local g, names = c._groups[key], {}
            for j = 1, #g.buttons do
                local b = g.buttons[j]
                if b:IsShown() then names[#names + 1] = b._aura and b._aura.name or "?" end
            end
            return table.concat(names, ",")
        end
        local function set(list)
            local live = H.auras.player
            for i = #live, 1, -1 do live[i] = nil end
            for i, a in ipairs(list) do live[i] = a end
            G.EllesmereUI.AuraEngine.Flush()   -- the stamp moves; every scan is fresh
            c:UpdateAllAuras(); E.Flush()
        end

        H.phase = "three buffs, one debuff"
        set({ aura("A"), aura("B"), aura("C"), aura("X", true) })
        H.expect(shown("buffs") ~= "" and #shown("buffs"):gsub("[^,]", "") == 2, "buffs shown: " .. shown("buffs"))
        H.expect(shown("debuffs") == "X", "debuffs shown: " .. shown("debuffs"))
        local h1 = c:GetHeight()

        H.phase = "one buff left"
        set({ aura("B") })
        H.expect(shown("buffs") == "B", "buffs after shrink: " .. shown("buffs"))
        H.expect(shown("debuffs") == "", "debuffs after shrink: " .. shown("debuffs"))
        H.expect(c:GetHeight() < h1, "container did not shrink: " .. c:GetHeight() .. " vs " .. h1)

        H.phase = "regrow"
        set({ aura("D"), aura("E"), aura("Y", true), aura("Z", true) })
        H.expect(#shown("buffs"):gsub("[^,]", "") == 1 and shown("buffs"):find("D") and shown("buffs"):find("E"),
            "buffs after regrow: " .. shown("buffs"))
        H.expect(shown("debuffs") == "Y,Z" or shown("debuffs") == "Z,Y", "debuffs after regrow: " .. shown("debuffs"))
        H.expect(c:GetHeight() == h1, "height after regrow: " .. c:GetHeight() .. " vs " .. h1)

        H.phase = "RAID filter"
        local r = E.NewContainer(G.UIParent)
        r:SetUnit("player")
        r:AddAuraGroup("raid", "HARMFUL|RAID", { maxFrameCount = 4 })
        E.Flush(); E.Flush()   -- twice: the cached membership set must be refreshed, not reused stale
        local g = r._groups.raid
        H.expect(g.shown <= 2, "RAID group shows " .. g.shown)
    end,
}
