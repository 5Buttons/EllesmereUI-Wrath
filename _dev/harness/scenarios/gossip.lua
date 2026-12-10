-- EllesmereUI 3.3.5 port: NPC dialog text light on the dark window (2026-12-10
-- "NPC dialog text shouldn't be black, but white"): greeting, options, quest
-- titles white, low-level ones grey.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/gossip.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUILocales", "EllesmereUIBlizzardSkin" },
    tested = { "EllesmereUI", "EllesmereUIBlizzardSkin" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        H.run(2)
        G.GetGossipText = function() return "Greetings, traveler." end
        G.GetGossipOptions = function() return "Train me.", "trainer" end
        G.GetGossipAvailableQuests = function() return "Big Quest", 80, false, false, false, "Old Quest", 5, true, false, false end
        G.GetGossipActiveQuests = function() return end
        G.GetNumGossipAvailableQuests = function() return 2 end
        G.GetNumGossipActiveQuests = function() return 0 end
        G.GetNumGossipOptions = function() return 1 end
        H.phase = "gossip"
        H.call(G.ShowUIPanel, G.GossipFrame)
        H.run(0.3)
        H.call(G.GossipFrameUpdate)
        H.run(0.3)
        local r = G.GossipGreetingText:GetTextColor()
        H.out(("  greeting r=%.2f"):format(r))
        H.expect(r > 0.8, "greeting text still dark")
        for i = 1, 4 do
            local b = G["GossipTitleButton" .. i]
            if b:IsShown() then
                local fr = b:GetFontString():GetTextColor()
                H.out(("  button %d r=%.2f text %q"):format(i, fr, b:GetText() or ""))
                H.expect(not (b:GetText() or ""):find("|cff000000", 1, true), "button " .. i .. " still has the black code")
                H.expect(fr > 0.8, "button " .. i .. " font still dark")
            end
        end
        H.expect((G.GossipTitleButton1:GetText() or ""):find("|cffebebeb", 1, true), "normal quest not white")
        H.expect((G.GossipTitleButton2:GetText() or ""):find("|cff8c8c8c", 1, true), "low-level quest not grey")
        H.call(G.HideUIPanel, G.GossipFrame)
    end,
}
