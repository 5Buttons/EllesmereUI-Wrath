-- EllesmereUI 3.3.5 port, PLAN step 9a: every Quality of Life switch on, then the game events
-- they listen to. Finds runtime errors the options-only qol scenario never reaches.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/qol_all.lua
local ON = {
    "quickLoot", "autoGossip", "dialogKeys", "dialogKeysNumbers", "dialogKeysPopups", "autoSellJunk",
    "autoRepair", "autoRepairGuild", "autoOpenContainers", "autoFillDelete", "autoAcceptRes",
    "autoAcceptResCombat", "trainAllButton", "skipCinematics", "skipCinematicsAuto", "hideTransforms",
    "hideErrorMessages", "hideTutorials", "hideScreenshotStatus", "instanceResetAnnounce", "mapCoords",
    "mapSidebarsClear", "flyoutItemLevels", "flyoutItemStats", "flyoutItemStatsTertiary", "repairCoinIcons",
    "shifterEnabled", "pasteCommands", "levelUpToast",
}
local EXTRAS = {
    "showFPS", "showSecondaryStats", "fpsShowLocalMS", "fpsShowWorldMS", "targetDistanceEnabled",
    "combatAlertEnabled", "announceGroupDeaths", "repairWarning", "coloredPercentages",
}
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUIQoL" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIQoL" },
    savedVariables = {
        wtf = "C:/Games/Chromiefresh/WTF",
        edit = function(var, G)
            if var ~= "EllesmereUIDB" then return end
            G.EllesmereUIDB = G.EllesmereUIDB or {}
            local db = G.EllesmereUIDB
            for _, k in ipairs(ON) do db[k] = true end
            db.waypointCmd = { enabled = true }
        end,
    },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    units = { target = { name = "Kobold", level = 80, canAttack = true, reaction = 2,
                         health = 6000, healthMax = 12000 } },
    run = function(H)
        local G = H.G
        local EUI = G.EllesmereUI
        H.phase = "after login"
        H.run(3)

        H.phase = "extras on"
        for _, k in ipairs(EXTRAS) do H.call(EUI.QoLExtrasSet, k, true) end
        for k, fn in pairs(EUI) do
            if type(k) == "string" and k:find("^_apply") and type(fn) == "function" then
                H.phase = "apply " .. k
                H.call(fn)
            end
        end
        H.run(2)

        local function ev(name, ...)
            H.phase = "event " .. name
            H.fireEvent(name, ...)
            H.run(0.5)
        end
        ev("PLAYER_TARGET_CHANGED")
        ev("PLAYER_REGEN_DISABLED")
        ev("UNIT_COMBAT", "player", "WOUND", nil, 1200, 1)
        ev("PLAYER_REGEN_ENABLED")
        ev("UPDATE_INVENTORY_DURABILITY")
        ev("MERCHANT_SHOW")
        ev("MERCHANT_CLOSED")
        -- A gossip window with one quest to turn in, one new quest and an option:
        -- Dialog Keys reads GossipTitleButton1..3 after GossipFrameUpdate.
        G.GetGossipAvailableQuests = function() return "New Quest", 80, false, false, false end
        G.GetGossipActiveQuests = function() return "Done Quest", 80, false, 1 end
        G.GetGossipOptions = function() return "Tell me more", "gossip" end
        ev("GOSSIP_SHOW")
        ev("GOSSIP_CLOSED")
        ev("QUEST_DETAIL")
        ev("QUEST_FINISHED")
        ev("MAIL_SHOW")
        ev("MAIL_CLOSED")
        ev("BAG_UPDATE", 0)
        ev("LOOT_OPENED")
        ev("LOOT_CLOSED")
        ev("RESURRECT_REQUEST", "Healer")
        ev("CINEMATIC_START")
        ev("CINEMATIC_STOP")
        ev("UI_ERROR_MESSAGE", "Not enough rage")
        H.expect(not G.UIErrorsFrame:IsEventRegistered("UI_ERROR_MESSAGE"),
            "Hide Error Messages left UIErrorsFrame on UI_ERROR_MESSAGE")
        ev("CHAT_MSG_SYSTEM", "Deadmines has been reset.")
        ev("PLAYER_LEVEL_UP", 80)
        ev("ZONE_CHANGED_NEW_AREA")
        ev("PLAYER_DEAD")
        ev("PLAYER_ALIVE")
        ev("TRAINER_SHOW")
        ev("TRAINER_CLOSED")
        ev("DELETE_ITEM_CONFIRM", "Linen Cloth", 1)

        H.phase = "waypoints"
        H.call(EUI.QoLExtrasSet, "waypointArrow", { enabled = true })
        H.call(EUI._applyWaypointArrow)
        -- A small world map: the harness has no zone list (the player stands in
        -- Orgrimmar, 321, at 0.5, 0.5). IDs are WorldMapArea.dbc's (SetMapByID).
        local CONT = { { "Kalimdor", 13, { { "Durotar", 4 }, { "Orgrimmar", 321 } } },
                       { "Eastern Kingdoms", 14, { { "Elwynn Forest", 30 } } } }
        local shown = 321
        G.GetMapContinents = function() return CONT[1][1], CONT[2][1] end
        G.GetMapZones = function(c)
            local out = {}
            for i, z in ipairs(CONT[c][3]) do out[i] = z[1] end
            return unpack(out)
        end
        G.SetMapZoom = function(c, z) shown = z and CONT[c][3][z][2] or CONT[c][2] end
        G.SetMapToCurrentZone = function() shown = 321 end
        G.SetMapByID = function(id) shown = id end
        G.GetCurrentMapAreaID = function() return shown + 1 end  -- the client's: DBC ID + 1
        G.GetCurrentMapDungeonLevel = function() return 0 end
        G.GetPlayerMapPosition = function() if shown == 321 then return 0.5, 0.5 end return 0, 0 end
        local Pins = H.addonByName.ellesmereuiqol.ns.Pins
        H.call(Pins.Clear)
        H.slash("/euiway 10 10 test")
        H.run(1)
        H.expect(#Pins.List() == 1 and Pins.Tracked() == Pins.List()[1], "/euiway placed no tracked pin")
        do
            local pin = Pins.Tracked()
            local c, e, n = Pins.ReadPlayer()
            local d = pin and Pins.Vector(c, e, n, pin.cont, pin.e, pin.n)
            H.expect(d and d > 100 and d < 2000, "distance to the pin: " .. tostring(d))
            local arrow = H.findAll(function(w)
                return w.GetObjectType and w:GetObjectType() == "Texture" and H.visible(w)
                    and tostring(w:GetTexture() or ""):find("dart.tga", 1, true)
                    and w:GetWidth() >= 30  -- the arrow (40), not a pin (14/20)
            end)
            H.expect(#arrow >= 1, "the Waypoint Arrow is not shown")
        end
        H.slash("/way Elwynn 41 65 Goldshire; Durotar 50 50 Orgrimmar gate")
        H.run(1)
        H.expect(#Pins.List() == 3, ("/way placed %d pins, expected 3"):format(#Pins.List()))
        local t = Pins.Tracked()
        H.expect(t and t.title == "Goldshire", "first /way destination not tracked")
        -- Standing on a pin reaches it: the next one is tracked.
        H.slash("/way Orgrimmar 50.1 50.1 here")
        H.run(1)
        H.expect(#Pins.List() == 3, "the pin you stand on was not reached")
        H.slash("/way clear")
        H.run(0.5)
        H.expect(#Pins.List() == 0, "/way clear left pins")
        -- A ghost: the arrow points to the corpse (Orgrimmar 10, 10).
        H.phase = "corpse arrow"
        local ghost = false
        G.UnitIsGhost = function(u) return u == "player" and ghost and 1 or nil end
        G.GetCorpseMapPosition = function() if shown == 321 then return 0.1, 0.1 end return 0, 0 end
        H.fireEvent("PLAYER_DEAD")
        H.run(0.5)
        ghost = true
        H.fireEvent("PLAYER_ALIVE")
        H.run(1)
        local function arrowShown()
            return #H.findAll(function(w)
                return w.GetObjectType and w:GetObjectType() == "Texture" and H.visible(w)
                    and tostring(w:GetTexture() or ""):find("dart.tga", 1, true) and w:GetWidth() >= 30
            end) >= 1
        end
        H.expect(arrowShown(), "no arrow to the corpse while a ghost")
        ghost = false
        H.fireEvent("PLAYER_UNGHOST")
        H.run(1)
        H.expect(not arrowShown(), "the corpse arrow stayed after resurrection")
        H.slash("/qol")
        H.run(1)
        H.phase = "idle"
        H.run(10)
    end,
}
