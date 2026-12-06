-- EllesmereUI 3.3.5 port, PLAN step 8: ActionBars load, build, page, react.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/ab.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUIActionBars" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIActionBars" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        H.phase = "after login"
        H.run(3)
        -- The module's stale-parent guard (line 11) needs every one of these.
        for _, n in ipairs({ "_ModuleNS", "NewInternals", "NewCombatQueue", "SetFramePoint", "HideFrame", "_Pool",
            "PadGamepadUI", "PadModeOn", "RequestTimePlayed", "FormatDuration", "CharData", "ForeverNextSwingOf",
            "ForeverNextSwingNames", "GetActiveProfileData", "ForeverClassSpec", "EditModeOpen", "BuildPopupShell",
            "MakeActionButton", "Motion", "HoldCountText", "WriteCountText", "ReleaseCountText", "Gradient",
            "GetBorderGradientPainter", "CropFactor", "CropTexCoords", "RoundedStyleOK", "RoundAuraCorners",
            "MaskRoundedIconLayer", "ApplyRoundedIconSwipe", "TrackRoundedBorderColor", "RoundedBorderColor",
            "RoundCorners", "GradientEndColor" }) do
            H.expect(G.EllesmereUI[n] ~= nil, "parent lacks EllesmereUI." .. n)
        end

        -- Options: every Action Bars page
        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local EUI = G.EllesmereUI
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("ActionBars") then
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
        H.expect(pages > 0, "no Action Bars option pages")
        H.slash("/eui")
        H.run(1)
    end,
}
