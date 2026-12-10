-- EllesmereUI 3.3.5 port, PLAN step 15c: Wrath Essentials (the Forever Essentials
-- module). Every feature turned on, then the events and windows each one hooks:
-- world map, taxi map, loot and money messages, threat in a group fight, bags,
-- tooltips, quest rewards; then every option page.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/we.lua
local FEATURES = { "activeForm", "fishing", "flightTimer", "gatherSkill", "junkList",
    "lootFeed", "macroManager", "worldMapFade", "worldMapReveal", "petSummon",
    "simplifiedStats", "zoneLevels", "threatMeter", "threatFeed" }
local EXPORTS = { "_ActiveForm", "_Fishing", "_FlightTimer", "_GatherSkill", "_JunkItems",
    "_LootFeed", "_MacroManager", "_MapFade", "_MapReveal", "_PetSummon",
    "_QuestRewards", "_SimplifiedStats", "_ZoneLevels", "_ThreatMeter", "_ThreatFeed" }
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales",
               "EllesmereUIForeverEssentials" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIForeverEssentials" },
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
        H.expect(EUI._ModuleNS and EUI._ModuleNS.EllesmereUIForeverEssentials ~= nil, "the module did not load")

        H.phase = "features on"
        G.EllesmereUIDB = G.EllesmereUIDB or {}
        for _, k in ipairs(FEATURES) do
            G.EllesmereUIDB[k] = G.EllesmereUIDB[k] or {}
            G.EllesmereUIDB[k].enabled = true
        end
        for _, k in ipairs(EXPORTS) do
            local f = EUI[k]
            if f and f.Apply then
                H.phase = "apply " .. k
                H.call(f.Apply, true)
            end
        end
        H.run(1)

        local function ev(name, ...)
            H.phase = "event " .. name
            H.fireEvent(name, ...)
            H.run(0.3)
        end
        ev("PLAYER_ENTERING_WORLD")
        ev("ZONE_CHANGED_NEW_AREA")
        ev("UPDATE_SHAPESHIFT_FORM")
        ev("BAG_UPDATE", 0)
        ev("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:2589:0:0:0:0:0:0:0:80|h[Linen Cloth]|h|rx2.")
        ev("CHAT_MSG_MONEY", "You loot 1 Gold, 2 Silver")
        ev("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Orgrimmar increased by 25.")
        ev("CHAT_MSG_CURRENCY", "You receive currency: Emblem of Frost x1.")
        ev("PLAYER_TARGET_CHANGED")
        ev("PLAYER_REGEN_DISABLED")
        ev("UNIT_THREAT_LIST_UPDATE", "target")
        ev("UNIT_THREAT_SITUATION_UPDATE", "player")
        H.run(1)
        ev("PLAYER_REGEN_ENABLED")

        H.phase = "world map"
        H.call(G.ToggleFrame, G.WorldMapFrame)
        H.run(1)
        ev("WORLD_MAP_UPDATE")
        H.call(G.ToggleFrame, G.WorldMapFrame)
        H.run(0.5)

        H.phase = "taxi map"
        ev("TAXIMAP_OPENED")
        ev("TAXIMAP_CLOSED")

        -- 2026-12-10: AzerothCore sends no PLAYER_CONTROL_LOST at takeoff;
        -- the timer finds the flight by polling UnitOnTaxi after the click
        H.phase = "flight timer takeoff by polling"
        do
            local onTaxi = false
            local realOnTaxi = G.UnitOnTaxi
            G.UnitOnTaxi = function(u) return onTaxi and 1 or nil end
            H.call(G.TakeTaxiNode, 2)
            H.run(0.3)
            local FT = G.EllesmereUI._FlightTimer
            H.expect(not FT.Flight(), "flight started before takeoff")
            onTaxi = true
            H.run(0.5)
            H.out("  flight after takeoff: " .. tostring(FT.Flight() ~= nil))
            H.expect(FT.Flight() and FT.Flight().polled, "no flight timer without PLAYER_CONTROL_LOST")
            H.run(5)
            onTaxi = false
            H.run(1.5)
            H.expect(not FT.Flight(), "flight timer still running after landing")
            G.UnitOnTaxi = realOnTaxi
        end

        H.phase = "tooltip"
        G.GameTooltip:SetOwner(G.UIParent, "ANCHOR_CURSOR")
        H.call(G.GameTooltip.SetHyperlink, G.GameTooltip, "item:2589:0:0:0:0:0:0:0")
        H.run(0.3)
        G.GameTooltip:Hide()

        H.phase = "quest reward"
        ev("QUEST_COMPLETE")

        -- Options: every page
        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("ForeverEssentials") then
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
        H.expect(pages > 0, "no Wrath Essentials option pages")
        H.slash("/eui")
        H.run(1)
        H.phase = "idle"
        H.run(10)
    end,
}
