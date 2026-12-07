if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
if not EllesmereUI then return end
-------------------------------------------------------------------------------
--  EllesmereUIForeverEssentials_ZoneLevels.lua  (3.3.5a rewrite)
--  Show Zone Levels: on a continent map, the level range of the hovered zone
--  under its name, colored by difficulty.
--  Show Fishing Skill: under it, the fishing skill the zone needs.
--
--  3.3.5's map writes the hovered zone's name into WorldMapFrameAreaLabel
--  every frame (WorldMapButton_OnUpdate); a hooksecurefunc on that SetText
--  reads it, and on a change of name asks UpdateMapHighlight (the call the map
--  itself made) for the zone's map file, the key of the tables below. The
--  lines go in texts of our own under the label. Nothing of Blizzard's is
--  written.
--  Fishing skills: the original game's zone values (fish no longer getting
--  away 95 points above them); Outland and Northrend are left out until their
--  values are checked.
-------------------------------------------------------------------------------
local _, module = ...

-- Settings live in EllesmereUIDB.zoneLevels; unset keys read these.
--   enabled   Show Zone Levels
--   fishing   Show Fishing Skill
local F = module.Feature("zoneLevels", { enabled = false, fishing = false })

-- map file = { min, max }
local LEVELS = {
    -- Eastern Kingdoms
    DunMorogh = { 1, 10 }, Elwynn = { 1, 10 }, Tirisfal = { 1, 10 }, EversongWoods = { 1, 10 },
    LochModan = { 10, 20 }, Westfall = { 10, 20 }, Silverpine = { 10, 20 }, Ghostlands = { 10, 20 },
    Redridge = { 15, 25 }, Duskwood = { 18, 30 }, Wetlands = { 20, 30 }, Hilsbrad = { 20, 30 },
    Alterac = { 30, 40 }, Arathi = { 30, 40 }, Stranglethorn = { 30, 45 }, Badlands = { 35, 45 },
    SwampOfSorrows = { 35, 45 }, Hinterlands = { 40, 50 }, SearingGorge = { 43, 50 },
    BlastedLands = { 45, 55 }, BurningSteppes = { 50, 58 }, WesternPlaguelands = { 51, 58 },
    EasternPlaguelands = { 53, 60 }, DeadwindPass = { 55, 60 }, Sunwell = { 70, 70 },
    -- Kalimdor
    Durotar = { 1, 10 }, Mulgore = { 1, 10 }, Teldrassil = { 1, 10 }, AzuremystIsle = { 1, 10 },
    BloodmystIsle = { 10, 20 }, Darkshore = { 10, 20 }, Barrens = { 10, 25 },
    StonetalonMountains = { 15, 27 }, Ashenvale = { 18, 30 }, ThousandNeedles = { 25, 35 },
    Desolace = { 30, 40 }, Dustwallow = { 35, 45 }, Feralas = { 40, 50 }, Tanaris = { 40, 50 },
    Aszhara = { 45, 55 }, Felwood = { 48, 55 }, UngoroCrater = { 48, 55 }, Silithus = { 55, 60 },
    Winterspring = { 55, 60 },
    -- Outland
    Hellfire = { 58, 63 }, Zangarmarsh = { 60, 64 }, TerokkarForest = { 62, 65 }, Nagrand = { 64, 67 },
    BladesEdgeMountains = { 65, 68 }, Netherstorm = { 67, 70 }, ShadowmoonValley = { 67, 70 },
    -- Northrend
    BoreanTundra = { 68, 72 }, HowlingFjord = { 68, 72 }, Dragonblight = { 71, 75 },
    GrizzlyHills = { 73, 75 }, ZulDrak = { 74, 77 }, SholazarBasin = { 76, 78 },
    CrystalsongForest = { 77, 80 }, TheStormPeaks = { 77, 80 }, IcecrownGlacier = { 77, 80 },
    LakeWintergrasp = { 77, 80 }, HrothgarsLanding = { 77, 80 },
}

-- map file = the zone's base fishing skill: fish bite from it (at least 1) and
-- stop getting away 95 points above.
local FISHING = {
    -- Eastern Kingdoms
    DunMorogh = -70, Elwynn = -70, Tirisfal = -70,
    LochModan = -20, Westfall = -20, Silverpine = -20,
    Redridge = 55, Duskwood = 55, Wetlands = 55, Hilsbrad = 55,
    Alterac = 130, Arathi = 130, Stranglethorn = 130, SwampOfSorrows = 130,
    Hinterlands = 205, WesternPlaguelands = 205,
    EasternPlaguelands = 330, BurningSteppes = 330, DeadwindPass = 330,
    Stormwind = -20, Ironforge = -20, Undercity = -20,
    -- Kalimdor
    Durotar = -70, Mulgore = -70, Teldrassil = -70,
    Darkshore = -20, Barrens = -20,
    StonetalonMountains = 55, Ashenvale = 55,
    ThousandNeedles = 130, Desolace = 130, Dustwallow = 130,
    Feralas = 205, Tanaris = 205, Aszhara = 205, Felwood = 205, UngoroCrater = 205, Moonglade = 205,
    Silithus = 330, Winterspring = 330,
    Ogrimmar = -20, ThunderBluff = -20, Darnassis = -20,
}
local NO_GETAWAY = 95
local FISHING_SPELL = 7620

local text, fishText, lastName
module.ZL_Texts = function() return text, fishText end -- read only: Click to Edit Anything's parts

-- The map's own format: the range colored like a quest of the nearest level.
local function LevelsText(lv)
    local lo, hi = lv[1], lv[2]
    local level = UnitLevel("player")
    local c
    if level < lo then
        c = GetQuestDifficultyColor(lo)
    elseif level > hi then
        c = GetQuestDifficultyColor(hi - 2)  -- a zone below the player is never yellow
    else
        c = QuestDifficultyColors["difficult"]
    end
    return EllesmereUI.HexColor(c.r, c.g, c.b) .. ("(%d-%d)|r"):format(lo, hi)
end

-- The player's fishing skill (lures and gear included), nil without Fishing.
local function FishingSkill()
    local name = GetSpellInfo(FISHING_SPELL)
    for i = 1, GetNumSkillLines() do
        local skill, isHeader, _, rank, _, modifier = GetSkillLineInfo(i)
        if not isHeader and skill == name then return rank + (modifier or 0) end
    end
end

-- "Fishing 330": the skill the zone needs, colored by the player's skill:
-- red below it, yellow while fish still get away, green once none do; white
-- without Fishing.
local function FishingText(base)
    local low, high = math.max(base, 1), base + NO_GETAWAY
    local r, g, b = 1, 1, 1
    local skill = FishingSkill()
    if skill then
        if skill < low then
            r, g, b = 1, 0.25, 0.25
        elseif skill < high then
            r, g, b = 1, 0.82, 0
        else
            r, g, b = 0.25, 1, 0.25
        end
    end
    return EllesmereUI.HexColor(r, g, b) .. ("%s %d|r"):format(GetSpellInfo(FISHING_SPELL) or "", low)
end

-- The zone under the cursor on a continent map: its map file (the call
-- WorldMapButton_OnUpdate makes for the highlight).
local function HoveredZone()
    if GetCurrentMapZone() ~= 0 or GetCurrentMapContinent() < 1 then return nil end
    local b = WorldMapButton
    local x, y = GetCursorPosition()
    local s = b:GetEffectiveScale()
    local cx, cy = b:GetCenter()
    local w, h = b:GetWidth(), b:GetHeight()
    if not (cx and w and w > 0 and h > 0) then return nil end
    local _, file = UpdateMapHighlight((x / s - (cx - w / 2)) / w, (cy + h / 2 - y / s) / h)
    return file
end

local function OnLabelName(_, name)
    if name == lastName then return end
    lastName = name
    local levels, fishing = F.Enabled(), F.Get("fishing")
    local zone = (levels or fishing) and name and name ~= "" and HoveredZone()
    local lv = levels and zone and LEVELS[zone]
    local base = fishing and zone and FISHING[zone]
    if not (lv or base) then
        text:Hide()
        fishText:Hide()
        return
    end
    text:SetShown(lv and true or false)
    if lv then text:SetText(LevelsText(lv)) end
    fishText:SetShown(base and true or false)
    if base then
        fishText:SetText(FishingText(base))
        fishText:ClearAllPoints()
        if lv then
            fishText:SetPoint("TOP", text, "BOTTOM", 0, -2)
        else
            fishText:SetPoint("TOP", WorldMapFrameAreaLabel, "BOTTOM", 0, -6)
        end
    end
end

local function Build()
    local label = WorldMapFrameAreaLabel
    local holder = CreateFrame("Frame", nil, WorldMapButton)
    holder:SetAllPoints()
    holder:SetFrameLevel(WorldMapButton:GetFrameLevel() + 10)
    text = holder:CreateFontString(nil, "OVERLAY", "SubZoneTextFont")
    fishText = holder:CreateFontString(nil, "OVERLAY", "SubZoneTextFont")
    -- Smaller than the zone name they sit under, the fishing skill much smaller.
    local font, size, flags = label:GetFont()
    if font and size then
        text:SetFont(font, math.floor(size * 0.7 + 0.5), flags)
        fishText:SetFont(font, math.max(9, math.floor(size * 0.4 + 0.5)), flags)
    end
    text:SetPoint("TOP", label, "BOTTOM", 0, -6)
    text:Hide()
    fishText:Hide()
    hooksecurefunc(label, "SetText", OnLabelName)
end

-- Nothing exists until a setting is first on; both off, the text hides and
-- the hook returns at once.
local function Apply()
    local any = F.Enabled() or F.Get("fishing")
    if not text then
        if any then Build() end
        return
    end
    lastName = nil
    if not any then
        text:Hide()
        fishText:Hide()
    end
end

-- Options-page entry points.
EllesmereUI._ZoneLevels = {
    Get = F.Get,
    Cfg = F.Cfg,
    Apply = Apply,
}

F.Start(Apply)
