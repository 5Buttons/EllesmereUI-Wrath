-- EllesmereUI 3.3.5 port: log in, open /eui, visit every module page.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/eui.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../.." },               -- the repo root holds the addon folders
    enable = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales" },
    -- the newest account's saved variables (read only); without them EUI waits for its first-install popup
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        H.slash("/eui")
        H.run(1)
        local EUI = G.EllesmereUI
        local ns = H.addonByName.ellesmereui.ns
        local modules = ns.modules
        H.expect(type(modules) == "table" and next(modules), "no modules registered")
        local keys = {}
        for k in pairs(modules) do keys[#keys + 1] = k end
        table.sort(keys)
        local pages = 0
        for _, key in ipairs(keys) do
            H.phase = "module " .. key
            H.call(EUI.SelectModule, EUI, key)
            H.run(0.2)
            for _, page in ipairs(modules[key].pages or {}) do
                H.phase = "page " .. key .. " / " .. tostring(page)
                H.call(EUI.SelectPage, EUI, page)
                H.run(0.2)
                pages = pages + 1
                local n = H.countVisibleText(G.EllesmereUIFrame)
                if H.config.verbose then H.out(("  %-28s %-30s %4d texts"):format(key, tostring(page), n)) end
                H.expect(n >= 5, ("page %s / %s shows only %d texts"):format(key, tostring(page), n))
            end
        end
        H.out(("visited %d modules, %d pages"):format(#keys, pages))
        H.phase = "close"
        H.slash("/eui")
        H.run(1)
    end,
}
