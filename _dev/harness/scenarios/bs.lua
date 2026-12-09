-- EllesmereUI 3.3.5 port, PLAN step 15d: Blizzard Skins (core scope). Tooltips on a unit
-- and an item, the item ref tooltip, a dropdown menu, a static popup, chat bubbles, then
-- every option page.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/bs.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales",
               "EllesmereUIBlizzardSkin" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIBlizzardSkin" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Warrior", classFile = "WARRIOR", classId = 1,
               race = "Orc", raceFile = "Orc", level = 80 },
    units = { target = { name = "Training Dummy", level = 83, classification = "elite",
                         health = 100000, healthMax = 200000, canAttack = true, reaction = 2 } },
    run = function(H)
        local G = H.G
        local EUI = G.EllesmereUI
        H.phase = "after login"
        H.run(3)
        H.expect(not G.EUI_CLIENT_BLOCKED, "a stale-parent guard blocked every EUI addon after it")
        H.expect(EUI._ModuleNS and EUI._ModuleNS.EllesmereUIBlizzardSkin ~= nil, "the module did not load")

        H.phase = "unit tooltip"
        G.GameTooltip:SetOwner(G.UIParent, "ANCHOR_NONE")
        H.call(G.GameTooltip.SetUnit, G.GameTooltip, "target")
        H.run(0.5)
        H.out("  unit tooltip lines: " .. G.GameTooltip:NumLines())
        G.GameTooltip:Hide()

        H.phase = "inspect"
        H.call(G.NotifyInspect, "target")
        H.fireEvent("INSPECT_TALENT_READY")
        H.run(0.5)

        H.phase = "item tooltip"
        H.call(G.GameTooltip_SetDefaultAnchor, G.GameTooltip, G.UIParent)
        H.call(G.GameTooltip.SetHyperlink, G.GameTooltip, "item:2589:0:0:0:0:0:0:0")
        H.run(0.5)
        G.GameTooltip:Hide()

        H.phase = "item ref"
        H.call(G.SetItemRef, "item:2589:0:0:0:0:0:0:0", "[Linen Cloth]", "LeftButton")
        H.run(0.5)
        G.ItemRefTooltip:Hide()

        H.phase = "dropdown"
        H.call(G.ToggleDropDownMenu, 1, nil, G.PlayerFrameDropDown, "cursor")
        H.run(0.5)
        H.expect(not G.DropDownList1MenuBackdrop:GetBackdrop(), "the unit menu keeps Blizzard's backdrop")
        H.call(G.CloseDropDownMenus)

        H.phase = "static popup"
        H.call(G.StaticPopup_Show, "CONFIRM_RESET_INSTANCES")
        H.run(0.5)
        local popup = G.StaticPopup1
        H.out("  popup shown: " .. tostring(popup and popup:IsShown()))
        H.call(G.StaticPopup_Hide, "CONFIRM_RESET_INSTANCES")

        H.phase = "chat bubbles"
        local prof = EUI.GetProfile and EUI.GetProfile() or nil
        H.fireEvent("CHAT_MSG_SAY", "hello there", "Someone", "", "", "", "", 0, 0, "", 0, 1)
        H.run(1)

        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("BlizzardSkin") then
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
        H.expect(pages > 0, "no Blizzard Skins option pages")
        H.slash("/eui")
        H.run(1)
        H.phase = "idle"
        H.run(10)
    end,
}
