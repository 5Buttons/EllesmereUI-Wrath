-- EllesmereUI 3.3.5 port, PLAN step 9b: DataBars load, a bar with every block type,
-- the game events the blocks listen to, a hover and a click on each block, the options.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/db.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUIDataBars" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIDataBars" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        local EUI = G.EllesmereUI
        H.phase = "after login"
        H.run(3)

        local ns = H.addonByName.ellesmereuidatabars.ns
        H.phase = "every block"
        local id = ns.CreateBar("empty")
        if type(id) == "table" then id = id.id end
        H.expect(id ~= nil, "CreateBar returned nothing")
        local types = 0
        for _, t in ipairs(ns.BLOCK_TYPES) do
            H.phase = "add block " .. t.key
            local b = H.call(ns.AddBlock, id, t.key)
            types = types + 1
        end
        H.expect(types >= 15, "only " .. types .. " block types")
        H.call(ns.ApplyBar, id)
        H.run(2)

        local function ev(name, ...)
            H.phase = "event " .. name
            H.fireEvent(name, ...)
            H.run(0.3)
        end
        ev("PLAYER_MONEY")
        ev("BAG_UPDATE", 0)
        ev("UPDATE_INVENTORY_DURABILITY")
        ev("PLAYER_XP_UPDATE", "player")
        ev("UPDATE_FACTION")
        ev("ZONE_CHANGED_NEW_AREA")
        ev("ZONE_CHANGED")
        ev("PLAYER_REGEN_DISABLED")
        ev("PLAYER_REGEN_ENABLED")
        ev("UPDATE_PENDING_MAIL")
        ev("PLAYER_UPDATE_RESTING")
        ev("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
        ev("PLAYER_TALENT_UPDATE")
        ev("SKILL_LINES_CHANGED")
        ev("CURRENCY_DISPLAY_UPDATE")
        ev("SPELL_UPDATE_COOLDOWN")
        ev("BAG_UPDATE_COOLDOWN")
        ev("TIME_PLAYED_MSG", 360000, 36000)
        ev("CVAR_UPDATE", "Sound_MasterVolume", "0.5")
        H.run(2)

        -- The Micro Menu in Blizzard's icon style copies the micro buttons' art.
        H.phase = "micromenu wow icons"
        for _, bar in ipairs(ns.GetProfile().bars) do
            for _, b in ipairs(bar.blocks) do
                if b.type == "micromenu" then
                    b.settings = b.settings or {}
                    b.settings.iconStyle = "wow"
                end
            end
        end
        H.call(ns.ApplyBar, id)
        H.run(1)

        -- Hover and click every block of the bar.
        local bar = G["EllesmereUIDataBarsBar" .. tostring(id)]
        H.expect(bar ~= nil and H.visible(bar), "the bar is not shown")
        local function under(w)
            local p = w
            while p do
                if p == bar then return true end
                p = p.GetParent and p:GetParent()
            end
        end
        local hot = H.findAll(function(w)
            return w ~= bar and w.GetScript and w.HasScript and w:HasScript("OnEnter")
                and w:GetScript("OnEnter") and H.visible(w) and under(w)
        end)
        H.out(("  %d hoverable widgets on the bar"):format(#hot))
        H.expect(#hot >= 10, "only " .. #hot .. " hoverable widgets on the bar")
        for i, w in ipairs(hot) do
            H.phase = "hover " .. (w:GetName() or tostring(i))
            H.call(w:GetScript("OnEnter"), w)
            H.run(0.2)
            local up = w:HasScript("OnMouseUp") and w:GetScript("OnMouseUp")
            local click = w:HasScript("OnClick") and w:GetScript("OnClick")
            H.phase = "click " .. (w:GetName() or tostring(i))
            if up then H.call(up, w, "LeftButton") end
            if click and w:GetObjectType() ~= "CheckButton" then H.call(click, w, "LeftButton", false) end
            H.run(0.2)
            local leave = w:GetScript("OnLeave")
            if leave then H.call(leave, w) end
            H.run(0.1)
        end
        -- Close what the clicks opened.
        H.call(G.CloseAllWindows)
        H.run(1)

        -- Options: every DataBars page
        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("DataBars") then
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
        H.expect(pages > 0, "no DataBars option pages")
        H.slash("/eui")
        H.run(1)
        H.phase = "idle"
        H.run(10)
    end,
}
