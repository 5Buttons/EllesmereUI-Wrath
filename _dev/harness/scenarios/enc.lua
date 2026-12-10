-- EllesmereUI 3.3.5 port: ENCOUNTER_START / ENCOUNTER_END reach an EUI frame
-- through the event shim (LibEncounter-1.0's Simulate), and IsEncounterInProgress follows.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/enc.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUILocales" },
    tested = { "EllesmereUI" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        H.run(1)
        local env = G.EUI_ENV
        local got = {}
        local f = env.CreateFrame("Frame")
        f:RegisterEvent("ENCOUNTER_START"); f:RegisterEvent("ENCOUNTER_END")
        f:SetScript("OnEvent", function(_, e, ...) got[#got + 1] = { e, ... } end)
        local LE = G.LibStub("LibEncounter-1.0")
        H.call(LE.Simulate, LE, 856)
        H.run(0.2)
        H.expect(env.IsEncounterInProgress() == true, "IsEncounterInProgress should be true during the encounter")
        H.call(LE.Simulate, LE, 856, true)
        H.run(0.2)
        H.expect(env.IsEncounterInProgress() == false, "IsEncounterInProgress should be false after it")
        for _, g in ipairs(got) do H.out("  " .. table.concat((function() local t = {} for i = 1, 6 do t[i] = tostring(g[i]) end return t end)(), " ")) end
        H.expect(got[1] and got[1][1] == "ENCOUNTER_START" and got[1][2] == 856, "no ENCOUNTER_START 856")
        H.expect(got[2] and got[2][1] == "ENCOUNTER_END" and got[2][2] == 856 and got[2][6] == 1, "no ENCOUNTER_END 856 success 1")
    end,
}
