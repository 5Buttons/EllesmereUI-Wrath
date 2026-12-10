-- EllesmereUI 3.3.5 port: the /reload after an import. Logs in with the
-- EllesmereUIDB that impa.lua printed (env EUI_DB = that dump, a Lua table
-- literal) and visits every module page in /eui.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/impb.lua
local ALL = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales",
    "EllesmereUIActionBars", "EllesmereUIAuraBuffReminders", "EllesmereUIBags", "EllesmereUIBlizzardSkin",
    "EllesmereUIChat", "EllesmereUIDataBars", "EllesmereUIForeverEssentials", "EllesmereUIFriends",
    "EllesmereUIMinimap", "EllesmereUINameplates", "EllesmereUIQoL", "EllesmereUIQuestTracker",
    "EllesmereUIRaidFrames", "EllesmereUIResourceBars", "EllesmereUIUnitFrames" }
local TESTED = {}
for i = 2, #ALL do TESTED[#TESTED + 1] = ALL[i] end

local function LoadDump()
    local f = assert(io.open(os.getenv("EUI_DB"), "rb"))
    local src = f:read("*a"); f:close()
    return assert(loadstring("return " .. src))()
end

return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = ALL,
    tested = TESTED,
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF", edit = function(var, G)
        if var == "EllesmereUIDB" then G.EllesmereUIDB = LoadDump() end
    end },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        H.phase = "after reload"
        H.run(3)
        H.out("  activeProfile " .. tostring(G.EllesmereUIDB.activeProfile))
        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local EUI = G.EllesmereUI
        local modules = H.addonByName.ellesmereui.ns.modules
        local keys = {}
        for k in pairs(modules) do keys[#keys + 1] = k end
        table.sort(keys)
        for _, key in ipairs(keys) do
            H.phase = "module " .. key
            H.call(EUI.SelectModule, EUI, key)
            H.run(0.2)
            for _, page in ipairs(modules[key].pages or {}) do
                H.phase = "page " .. key .. " / " .. tostring(page)
                H.call(EUI.SelectPage, EUI, page)
                H.run(0.2)
            end
        end
        H.phase = "combat"
        H.fireEvent("PLAYER_REGEN_DISABLED"); H.run(1)
        H.fireEvent("PLAYER_REGEN_ENABLED"); H.run(1)
    end,
}
