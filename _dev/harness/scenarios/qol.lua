-- EllesmereUI 3.3.5 port, PLAN step 9a: Quality of Life loads, builds its options, reacts.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/qol.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUIQoL" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIQoL" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        H.phase = "after login"
        H.run(3)

        -- Options: every QoL page
        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local EUI = G.EllesmereUI
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("QoL") then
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
        H.expect(pages > 0, "no QoL option pages")
        H.slash("/eui")
        H.run(1)
    end,
}
