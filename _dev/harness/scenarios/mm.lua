-- EllesmereUI 3.3.5 port, PLAN step 9c: Minimap load, its shapes and text elements,
-- the game events it listens to, a hover and a click on each of its widgets, the options.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/mm.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUIMinimap" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIMinimap" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        local EUI = G.EllesmereUI
        H.phase = "after login"
        H.run(3)
        H.expect(G.Minimap and H.visible(G.Minimap), "the minimap is not shown")

        local function ev(name, ...)
            H.phase = "event " .. name
            H.fireEvent(name, ...)
            H.run(0.3)
        end
        ev("ZONE_CHANGED_NEW_AREA")
        ev("ZONE_CHANGED")
        ev("PLAYER_DIFFICULTY_CHANGED")
        ev("UPDATE_PENDING_MAIL")
        ev("CALENDAR_UPDATE_PENDING_INVITES")
        ev("MINIMAP_UPDATE_TRACKING")
        ev("MINIMAP_UPDATE_ZOOM")
        ev("FRIENDLIST_UPDATE")
        ev("GUILD_ROSTER_UPDATE")
        ev("PLAYER_REGEN_DISABLED")
        ev("PLAYER_REGEN_ENABLED")
        ev("CVAR_UPDATE", "ROTATE_MINIMAP", "1")

        -- Every shape and text element, applied as the options do.
        local db = H.addonByName.ellesmereuiminimap
        local function apply(phase)
            H.phase = phase
            H.call(G._EMM_ApplyMinimap)
            H.run(0.5)
        end
        local p = G.EllesmereUIDB and G.EllesmereUIDB.profiles
        local mm
        for _, prof in pairs(p or {}) do
            local addons = prof.addons and prof.addons.EllesmereUIMinimap
            if addons and addons.minimap then mm = addons.minimap end
        end
        if mm then
            for _, shape in ipairs({ "circle", "square" }) do
                mm.shape = shape
                mm.showCoords, mm.showFPS, mm.diffTextEnabled = true, true, true
                mm.locationMode, mm.coordsMode = "edge", "always"
                mm.rotateMinimap = shape == "circle"
                apply("shape " .. shape)
            end
            mm.rotateMinimap = false
            mm.locationMode = "inside"
            apply("shape reset")
        else
            H.out("  minimap profile not found: shapes skipped")
        end

        -- Hover and click every widget on the minimap.
        local function under(w)
            local q = w
            while q do
                if q == G.Minimap or q == G.MinimapCluster then return true end
                q = q.GetParent and q:GetParent()
            end
        end
        local hot = H.findAll(function(w)
            return w.GetScript and w.HasScript and w:HasScript("OnEnter")
                and w:GetScript("OnEnter") and H.visible(w) and under(w)
        end)
        H.out(("  %d hoverable widgets on the minimap"):format(#hot))
        for i, w in ipairs(hot) do
            local n = w:GetName() or tostring(i)
            H.phase = "hover " .. n
            H.call(w:GetScript("OnEnter"), w)
            H.run(0.2)
            local up = w:HasScript("OnMouseUp") and w:GetScript("OnMouseUp")
            local click = w:HasScript("OnClick") and w:GetScript("OnClick")
            H.phase = "click " .. n
            if up then H.call(up, w, "LeftButton") end
            if click and w:GetObjectType() ~= "CheckButton" then H.call(click, w, "LeftButton", false) end
            H.run(0.2)
            local leave = w:GetScript("OnLeave")
            if leave then H.call(leave, w) end
            H.run(0.1)
        end
        H.call(G.CloseAllWindows)
        H.run(1)
        H.phase = "wheel"
        local wheel = G.Minimap:GetScript("OnMouseWheel")
        if wheel then H.call(wheel, G.Minimap, 1); H.call(wheel, G.Minimap, -1) end
        H.run(0.5)

        -- Options: every Minimap page
        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("Minimap") then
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
        H.expect(pages > 0, "no Minimap option pages")
        H.slash("/eui")
        H.run(1)
        H.phase = "idle"
        H.run(10)
    end,
}
