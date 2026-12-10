-- EllesmereUI 3.3.5 port: a paladin's auras are shapeshift forms; the stance
-- bar must show them (2026-12-10: user saw no stance bar as paladin).
-- FORMS_LATE=1 in the environment: the forms appear only after login.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/stance.lua
local late = os.getenv("FORMS_LATE") == "1"
local nForms, active = late and 0 or 7, 1
local function Stub(G)
    G.GetNumShapeshiftForms = function() return nForms end
    G.GetShapeshiftForm = function() return nForms > 0 and active or 0 end
    G.GetShapeshiftFormInfo = function(i)
        if i < 1 or i > nForms then return nil end
        return "Interface\\Icons\\Spell_Holy_DevotionAura", "Aura " .. i, i == active, true
    end
    G.GetShapeshiftFormCooldown = function() return 0, 0, 1 end
end
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUILocales", "EllesmereUIActionBars" },
    tested = { "EllesmereUI", "EllesmereUIActionBars" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF", edit = function(var, G)
        if var == "EllesmereUIDB" then Stub(G) end
    end },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        H.run(3)
        if late then
            H.phase = "forms arrive"
            nForms = 7
            H.fireEvent("UPDATE_SHAPESHIFT_FORMS")
            H.run(1)
        end
        H.phase = "check"
        local I = H.addonByName.ellesmereuiactionbars.ns._internals
        local bar = I.barFrames.StanceBar
        local shown = 0
        for i = 1, 10 do
            local b = G["ShapeshiftButton" .. i]
            if b and b:IsVisible() then shown = shown + 1 end
        end
        H.out(("  stance bar %s visible=%s alpha=%.2f size %.0fx%.0f, buttons visible %d")
            :format(tostring(bar and bar:GetName()), tostring(bar and bar:IsVisible()), bar and bar:GetEffectiveAlpha() or -1,
                bar and bar:GetWidth() or 0, bar and bar:GetHeight() or 0, shown))
        local sd = G.RegisterStateDriver and bar and bar:GetAttribute("state-visibility")
        H.out("  state-visibility " .. tostring(sd) .. " / statedriver " .. tostring(bar and bar:GetAttribute("_onstate-visibility") ~= nil))
        H.expect(bar and bar:IsVisible(), "stance bar hidden with 7 forms")
        H.expect(shown == 7, "expected 7 visible stance buttons, got " .. shown)
        -- 2026-12-10: bar showed but the buttons had no icons.
        for i = 1, 7 do
            local ic = G["ShapeshiftButton" .. i .. "Icon"]
            local tex = ic and ic:GetTexture()
            H.expect(tex and tex:lower():find("devotionaura"), "stance button " .. i .. " icon " .. tostring(tex))
        end
    end,
}
