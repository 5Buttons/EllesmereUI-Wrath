-- EllesmereUI 3.3.5 port: import a profile string (env EUI_IMPORT = file with the
-- !EUI_ string) through the real ImportProfile, then print the resulting
-- EllesmereUIDB between markers so impb.lua can log in with it (the /reload).
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/impa.lua > out.txt
local ALL = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales",
    "EllesmereUIActionBars", "EllesmereUIAuraBuffReminders", "EllesmereUIBags", "EllesmereUIBlizzardSkin",
    "EllesmereUIChat", "EllesmereUIDataBars", "EllesmereUIForeverEssentials", "EllesmereUIFriends",
    "EllesmereUIMinimap", "EllesmereUINameplates", "EllesmereUIQoL", "EllesmereUIQuestTracker",
    "EllesmereUIRaidFrames", "EllesmereUIResourceBars", "EllesmereUIUnitFrames" }
local TESTED = {}
for i = 2, #ALL do TESTED[#TESTED + 1] = ALL[i] end

local function Ser(v, out, seen)
    local t = type(v)
    if t == "string" then out[#out + 1] = string.format("%q", v)
    elseif t == "number" or t == "boolean" then out[#out + 1] = tostring(v)
    elseif t == "table" then
        if seen[v] then out[#out + 1] = "nil"; return end
        seen[v] = true
        out[#out + 1] = "{"
        for k, val in pairs(v) do
            local kt, vt = type(k), type(val)
            if (kt == "string" or kt == "number" or kt == "boolean")
                and (vt == "string" or vt == "number" or vt == "boolean" or vt == "table") then
                out[#out + 1] = "["; Ser(k, out, seen); out[#out + 1] = "]="; Ser(val, out, seen); out[#out + 1] = ","
            end
        end
        out[#out + 1] = "}"
        seen[v] = nil
    else out[#out + 1] = "nil" end
end

return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = ALL,
    tested = TESTED,
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        H.phase = "after login"
        H.run(2)
        H.phase = "import"
        local str = H.readFile(H.G.os and H.G.os.getenv and H.G.os.getenv("EUI_IMPORT") or "C:/Users/timdi/Downloads/importstring.txt")
        str = str and str:gsub("%s+", "")
        H.expect(str and #str > 100, "no import string")
        local payload, err = G.EllesmereUI.DecodeImportString(str)
        H.expect(payload, "decode: " .. tostring(err))
        if not payload then return end
        H.out("  payload version " .. tostring(payload.version) .. " client " .. tostring(payload.client)
            .. " other client " .. tostring(G.EllesmereUI.PayloadFromOtherClient(payload)))
        local ok, ierr, extra = H.call(G.EllesmereUI.ImportProfile, str, "Imported")
        H.out("  ImportProfile -> " .. tostring(ok) .. " " .. tostring(ierr) .. " " .. tostring(extra))
        H.run(1)
        local db = G.EllesmereUIDB
        H.out("  activeProfile " .. tostring(db.activeProfile) .. " ppUIScale " .. tostring(db.ppUIScale))
        local out = {}
        Ser(db, out, {})
        H.out("<<<EUIDB")
        H.out(table.concat(out))
        H.out("EUIDB>>>")
    end,
}
