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
        ev("CHAT_MSG_SYSTEM", "Deadmines has been reset.")
        ev("PLAYER_LEVEL_UP", 80)
        ev("ZONE_CHANGED_NEW_AREA")
        ev("PLAYER_DEAD")
        ev("PLAYER_ALIVE")
        ev("TRAINER_SHOW")
        ev("TRAINER_CLOSED")
        ev("DELETE_ITEM_CONFIRM", "Linen Cloth", 1)

        H.phase = "slash"
        H.slash("/euiway 50 50 test")
        H.run(1)
        H.slash("/way 40.5 60.2")
        H.run(1)
        H.slash("/qol")
        H.run(1)
        H.phase = "idle"
        H.run(10)
    end,
}
