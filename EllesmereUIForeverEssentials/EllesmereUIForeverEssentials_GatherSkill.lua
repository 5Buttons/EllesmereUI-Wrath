if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
if not EllesmereUI then return end
-------------------------------------------------------------------------------
--  EllesmereUIForeverEssentials_GatherSkill.lua  (3.3.5a port)
--  Gathering Skill in Tooltips: on a herb or ore node's tooltip, the game's
--  "Requires Herbalism" / "Requires Mining" line gains the skill the node
--  needs ("Requires Mining (75)") and, when you can gather it, the color of
--  your chance to raise your skill there, as recipes show it: orange, yellow,
--  green, grey. The game's red stays when you cannot.
--  Skinning (off by default, in the toggle's cog): a skinnable corpse's
--  "Skinnable" line gains the skill it needs, in the same colors, red when
--  you cannot skin it yet. The need is worked out from the creature's level
--  (Classic's rule), not read from game data.
--
--  World object tooltips carry no object ID, so a node is known by its name,
--  in the client's language whatever the options language: the English names
--  below, and the client language's from the game names (EllesmereUI.GameName:
--  game data, never reworded). Required skills: the game's, Classic through
--  Northrend.
--
--  3.3.5a: no TooltipDataProcessor. A world object's tooltip is the game's
--  own lines shown with no unit, item or spell: read on GameTooltip's OnShow.
--  Corpses: OnTooltipSetUnit. Herb names are the node names, not read from the
--  herb items (3.3.5 cannot ask the server for an uncached item).
-------------------------------------------------------------------------------
local _, module = ...

-- Settings live in EllesmereUIDB.gatherSkill; unset keys read these.
local F = module.Feature("gatherSkill", { enabled = false, skinning = false })

local HERBALISM, MINING, SKINNING = 182, 186, 393  -- skill lines
local HERBALISM_SPELL, MINING_SPELL = 2366, 2575

-- Herb node name (English) = the skill it needs.
local HERBS = {
    ["Peacebloom"] = 1, ["Silverleaf"] = 1, ["Earthroot"] = 15, ["Mageroyal"] = 50, ["Briarthorn"] = 70,
    ["Stranglekelp"] = 85, ["Bruiseweed"] = 100, ["Wild Steelbloom"] = 115, ["Grave Moss"] = 120,
    ["Kingsblood"] = 125, ["Liferoot"] = 150, ["Fadeleaf"] = 160, ["Goldthorn"] = 170,
    ["Khadgar's Whisker"] = 185, ["Wintersbite"] = 195, ["Firebloom"] = 205, ["Purple Lotus"] = 210,
    ["Arthas' Tears"] = 220, ["Sungrass"] = 230, ["Blindweed"] = 235, ["Ghost Mushroom"] = 245,
    ["Gromsblood"] = 250, ["Golden Sansam"] = 260, ["Dreamfoil"] = 270, ["Mountain Silversage"] = 280,
    ["Plaguebloom"] = 285, ["Icecap"] = 290, ["Black Lotus"] = 300,
    -- Outland
    ["Felweed"] = 300, ["Dreaming Glory"] = 315, ["Ragveil"] = 325, ["Terocone"] = 325,
    ["Flame Cap"] = 335, ["Ancient Lichen"] = 340, ["Netherbloom"] = 350, ["Nightmare Vine"] = 365,
    ["Mana Thistle"] = 375, ["Netherdust Bush"] = 350,
    -- Northrend
    ["Goldclover"] = 350, ["Firethorn"] = 360, ["Tiger Lily"] = 375, ["Talandra's Rose"] = 385,
    ["Adder's Tongue"] = 400, ["Frozen Herb"] = 400, ["Lichbloom"] = 425, ["Icethorn"] = 435,
    ["Frost Lotus"] = 450,
}

-- Ore node name (English; EllesmereUILocales/<code>_GameNames.lua hold the others) = the skill it needs.
local ORES = {
    ["Copper Vein"] = 1, ["Tin Vein"] = 65, ["Incendicite Mineral Vein"] = 65,
    ["Silver Vein"] = 75, ["Ooze Covered Silver Vein"] = 75, ["Lesser Bloodstone Deposit"] = 75,
    ["Iron Deposit"] = 125, ["Indurium Mineral Vein"] = 150, ["Gold Vein"] = 155,
    ["Ooze Covered Gold Vein"] = 155, ["Mithril Deposit"] = 175, ["Ooze Covered Mithril Deposit"] = 175,
    ["Truesilver Deposit"] = 230, ["Ooze Covered Truesilver Deposit"] = 230, ["Dark Iron Deposit"] = 230,
    ["Small Thorium Vein"] = 245, ["Ooze Covered Thorium Vein"] = 245, ["Rich Thorium Vein"] = 275,
    ["Ooze Covered Rich Thorium Vein"] = 275, ["Hakkari Thorium Vein"] = 275,
    -- Outland
    ["Fel Iron Deposit"] = 300, ["Nethercite Deposit"] = 275, ["Adamantite Deposit"] = 325,
    ["Rich Adamantite Deposit"] = 350, ["Khorium Vein"] = 375,
    -- Northrend
    ["Cobalt Deposit"] = 350, ["Rich Cobalt Deposit"] = 375, ["Saronite Deposit"] = 400,
    ["Rich Saronite Deposit"] = 425, ["Pure Saronite Deposit"] = 450, ["Titanium Vein"] = 450,
}

-- Localized node name, as Key writes it = { skill line, required skill };
-- built on first use.
local nodes, hooked, unitHooked

-- A node name as the lookup keys it: the client writes some apostrophes
-- typographic (U+2019) and some straight, and the case of a word can differ.
local function Key(name)
    return (name:gsub("\226\128\153", "'"):lower())
end

local function Build()
    nodes = {}
    for list, line in pairs({ [ORES] = MINING, [HERBS] = HERBALISM }) do
        for name, lvl in pairs(list) do
            nodes[Key(EllesmereUI.GameName(name))] = { line, lvl }
            nodes[Key(name)] = { line, lvl }
        end
    end
end

-- The player's skill in a gathering skill line, nil without it.
local function Skill(line)
    for _, index in ipairs({ GetProfessions() }) do
        if index then
            local _, _, rank, _, _, _, id = GetProfessionInfo(index)
            if id == line then return rank end
        end
    end
end

-- Recipe colors: orange until 25 over the need, yellow until 50, green until
-- 100, then grey.
local function OddsColor(skill, need)
    local over = skill - need
    if over < 25 then return 1, 0.5, 0.25 end
    if over < 50 then return 1, 1, 0 end
    if over < 100 then return 0.25, 0.75, 0.25 end
    return 0.5, 0.5, 0.5
end

local function OnObjectTooltip(tooltip)
    if not F.Enabled() or tooltip:GetUnit() or tooltip:GetItem() or tooltip:GetSpell() then return end
    local first = GameTooltipTextLeft1
    local title = first and first:GetText()
    if not title then return end
    if not nodes then Build() end
    local node = nodes[Key(title)]
    if not node then return end
    local skillName = C_Spell.GetSpellName(node[1] == MINING and MINING_SPELL or HERBALISM_SPELL)
    if not skillName then return end
    for i = 2, tooltip:NumLines() do
        local fs = _G["GameTooltipTextLeft" .. i]
        local text = fs and fs:GetText()
        if text and text:find(skillName, 1, true) then
            if text:find("%(%d+%)$") then return end  -- shown again: already done
            fs:SetText(("%s (%d)"):format(text, node[2]))
            local skill = Skill(node[1])
            if skill and skill >= node[2] then fs:SetTextColor(OddsColor(skill, node[2])) end
            tooltip:Show()  -- fit the longer line (no second OnShow on a shown frame)
            return
        end
    end
end

-- The skill a skinnable creature of that level needs.
local function SkinningNeed(level)
    if level <= 10 then return 1 end
    if level <= 20 then return (level - 10) * 10 end
    return level * 5
end

local function OnUnitTooltip(tooltip)
    if not (F.Enabled() and F.Get("skinning")) then return end
    local _, unit = tooltip:GetUnit()
    if not unit then return end
    -- Only a corpse carries the line: a live unit stops here.
    if not UnitIsDead(unit) then return end
    local level = UnitLevel(unit)
    if level < 1 then return end
    for i = 2, tooltip:NumLines() do
        local fs = _G["GameTooltipTextLeft" .. i]
        local text = fs and fs:GetText()
        if text and text == UNIT_SKINNABLE_LEATHER then
            local need = SkinningNeed(level)
            fs:SetText(("%s (%d)"):format(text, need))
            local skill = Skill(SKINNING)
            if skill and skill >= need then
                fs:SetTextColor(OddsColor(skill, need))
            else
                fs:SetTextColor(RED_FONT_COLOR:GetRGB())
            end
            return
        end
    end
end

-- The object tooltip hook goes in the first time the setting is on, the unit
-- one the first time Skinning is on with it; off, each returns at once and no
-- event is registered.
local function Apply()
    if not F.Enabled() then return end
    if F.Get("skinning") and not unitHooked then
        unitHooked = true
        GameTooltip:HookScript("OnTooltipSetUnit", OnUnitTooltip)
    end
    if hooked then return end
    hooked = true
    -- Nothing to load where the names came in with the module's TOC.
    EllesmereUI.LoadGameNames()
    GameTooltip:HookScript("OnShow", OnObjectTooltip)
end

-- Options-page entry points.
EllesmereUI._GatherSkill = {
    Get = F.Get,
    Cfg = F.Cfg,
    Apply = Apply,
}

F.Start(Apply)
