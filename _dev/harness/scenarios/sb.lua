-- EllesmereUI 3.3.5 port: the DragonUI spell book (BlizzardSkin) together with EUI's own action bars.
-- Hovering a spell in the book pulses the EUI bar buttons (EABButton<n>) that hold it.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/sb.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales",
               "EllesmereUIActionBars", "EllesmereUIBlizzardSkin" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIActionBars", "EllesmereUIBlizzardSkin" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Mage", classFile = "MAGE", classId = 8, race = "Human", raceFile = "Human", level = 80 },
    -- Frostbolt (book slot 4, Rank 16) on action slot 1, nothing else on the bars
    stubs = {
        GetActionInfo = function(a) if a == 1 then return "spell", 4, "spell" end end,
        HasAction = function(a) return a == 1 and 1 or nil end,
        GetActionTexture = function(a) if a == 1 then return "Interface\\Icons\\Spell_Frost_FrostBolt02" end end,
    },
    run = function(H)
        local G = H.G
        H.phase = "after login"
        H.run(3)
        local ns = H.addonByName.ellesmereuiblizzardskin.ns
        local Book = ns.DUI and ns.DUI.SpellbookModule
        H.expect(Book ~= nil, "spell book module missing")
        if not Book then return end

        H.phase = "find EUI button on action 1"
        local target
        for i = 1, 180 do
            local b = G["EABButton" .. i]
            if b and b:IsVisible() and tonumber(b:GetAttribute("action") or b.action) == 1 then target = b; break end
        end
        H.expect(target ~= nil, "no visible EUI bar button on action slot 1")
        if not target then return end
        H.out("  action 1 on " .. target:GetName())

        local function pulses(b)
            local n = 0
            for _, r in ipairs({ b:GetRegions() }) do
                if r:GetObjectType() == "Texture" and r:IsShown() and r:GetBlendMode() == "ADD"
                    and r ~= b:GetCheckedTexture() and r ~= b:GetHighlightTexture() then
                    n = n + 1
                end
            end
            return n
        end
        local before = pulses(target)

        H.phase = "hover Frostbolt in the book"
        H.call(G.ToggleSpellBook, "spell")
        H.run(0.3)
        H.expect(Book.IsOpen(), "EUI spell book did not open")
        H.call(Book.ScanActionBars)
        H.expect(Book.IsBound("Frostbolt"), "Frostbolt on the bar not seen by the book")
        H.call(Book.MarkBars, { name = "Frostbolt", sub = "Rank 16", index = 4, book = "spell" }, nil)
        H.run(0.1)
        local after = pulses(target)
        H.out(("  ADD textures on %s: %d before, %d hovered"):format(target:GetName(), before, after))
        H.expect(after > before, "hovering Frostbolt does not pulse the EUI bar button")

        H.phase = "leave"
        H.call(Book.MarkBars, nil, nil)
        H.run(0.1)
        H.expect(pulses(target) == before, "pulse stays after leaving the spell")
        H.call(G.ToggleSpellBook, "spell")
        H.run(0.2)
    end,
}
