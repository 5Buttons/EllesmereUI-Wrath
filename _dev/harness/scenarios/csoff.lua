-- EllesmereUI 3.3.5 port: the Character Sheet card at Blizz Default (style
-- "blizzard") must leave the character window stock (2026-12-10: the port's
-- rebuilt sheet only stopped on "off"). The mail card stays on as a control.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/csoff.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUILocales", "EllesmereUIBlizzardSkin" },
    tested = { "EllesmereUI", "EllesmereUIBlizzardSkin" },
    savedVariables = {
        wtf = "C:/Games/Chromiefresh/WTF",
        edit = function(var, G)
            if var ~= "EllesmereUIDB" then return end
            local db = G.EllesmereUIDB
            db.blizzWindowSkinStyles = db.blizzWindowSkinStyles or {}
            db.blizzWindowSkinStyles.charsheet = "blizzard"
            db.themedCharacterSheet = true
            db.reskinMail = true
        end,
    },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        H.phase = "after login"
        H.run(2)
        H.phase = "character window"
        H.call(G.ToggleCharacter, "PaperDollFrame")
        H.run(0.5)
        H.out("  character frame width " .. G.CharacterFrame:GetWidth())
        H.expect(G.CharacterFrame:GetWidth() == 384, "Blizz Default still widened the character frame")
        H.expect(G.EUICharSheet335PLAYERSTAT_BASE_STATS1Label == nil, "Blizz Default still built the sheet's stat rows")
        H.call(G.ToggleCharacter, "PaperDollFrame")
        H.run(0.3)
        H.phase = "mail (control)"
        H.call(G.ShowUIPanel, G.MailFrame)
        H.run(0.5)
        local ws = H.addonByName.ellesmereuiblizzardskin.ns.WSkin
        H.expect(ws.GetStyle("mail") ~= "off", "mail card should stay on")
        H.call(G.HideUIPanel, G.MailFrame)
    end,
}
