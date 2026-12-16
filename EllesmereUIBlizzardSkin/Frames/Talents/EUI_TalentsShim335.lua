if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_TalentsShim335.lua
--  The DragonUI talent window (modules/talents, MIT, NeticSoul) runs here on
--  a small stand-in for DragonUI's addon table: each ported file reads
--  `select(2, ...).DUI` where it read `select(2, ...)`. Licence:
--  EllesmereUI\media\retail335\LICENSE-DragonUI.txt.
--
--  What the stand-in maps:
--    enabled        the Talents & Spellbook card (key "playerspells")
--    db             EllesmereUIDB.talents335 (profile / global / per character)
--    L              EllesmereUI's translator (English keys)
--    SafeExecute    the BlizzardSkin combat queue
--    SkinRedButton  WSkin.Button; CharacterPanel.ModernizeCloseButton WSkin.CloseButton
--    SetAtlas       DragonUI's SetAtlasTexture as a function (no widget method
--                   added); atlasinfo holds only the talent window's entries.
--  Art: EllesmereUI\media\retail335\dui\ (DragonUI's Textures layout).
-------------------------------------------------------------------------------
local _, ns = ...
local WSkin = ns.WSkin
if not WSkin then return end

local DUI = {}
ns.DUI = DUI

local D = "Interface\\AddOns\\EllesmereUI\\media\\retail335\\dui\\"
DUI._dir = D

DUI.L = setmetatable({}, { __index = function(t, k)
    local v = EllesmereUI.L and EllesmereUI.L(k) or k
    return v
end })

-- Atlas subset: generated from DragonUI utils/atlas.lua (every talents-*,
-- pvptalents-*, common-dropdown-*, questlog-icon-setting, glyph-*, spellbook-*,
-- redbutton-* entry and the action bar icon frame / flyout rows the book uses);
-- { file, width, height, left, right, top, bottom, horizTile, vertTile }.
local rui_Dropdown = D .. 'UI\\dropdownbutton'
local rui_MapQuestLog = D .. 'WorldMap\\questlog'
local rui_RedButton = D .. 'UI\\redbutton2x'
local rui_SpellbookBg = D .. 'Spellbook\\spellbook-background'
local rui_SpellbookElements = D .. 'Spellbook\\spellbookelements'
local rui_SpellbookRibbon = D .. 'Spellbook\\spellbook-ribbon'
local rui_TalentsBgDeathKnight = D .. 'Talents\\talents-bg-deathknight'
local rui_TalentsBgDeathKnightUnholy = D .. 'Talents\\talents-bg-deathknight-unholy'
local rui_TalentsBgDruid = D .. 'Talents\\talents-bg-druid'
local rui_TalentsBgDruidRestoration = D .. 'Talents\\talents-bg-druid-restoration'
local rui_TalentsBgHunter = D .. 'Talents\\talents-bg-hunter'
local rui_TalentsBgHunterSurvival = D .. 'Talents\\talents-bg-hunter-survival'
local rui_TalentsBgMage = D .. 'Talents\\talents-bg-mage'
local rui_TalentsBgMageFrost = D .. 'Talents\\talents-bg-mage-frost'
local rui_TalentsBgPaladin = D .. 'Talents\\talents-bg-paladin'
local rui_TalentsBgPaladinRetribution = D .. 'Talents\\talents-bg-paladin-retribution'
local rui_TalentsBgPriest = D .. 'Talents\\talents-bg-priest'
local rui_TalentsBgPriestShadow = D .. 'Talents\\talents-bg-priest-shadow'
local rui_TalentsBgRogue = D .. 'Talents\\talents-bg-rogue'
local rui_TalentsBgRogueSubtlety = D .. 'Talents\\talents-bg-rogue-subtlety'
local rui_TalentsBgShaman = D .. 'Talents\\talents-bg-shaman'
local rui_TalentsBgShamanRestoration = D .. 'Talents\\talents-bg-shaman-restoration'
local rui_TalentsBgWarlock = D .. 'Talents\\talents-bg-warlock'
local rui_TalentsBgWarlockDestruction = D .. 'Talents\\talents-bg-warlock-destruction'
local rui_TalentsBgWarrior = D .. 'Talents\\talents-bg-warrior'
local rui_TalentsBgWarriorProtection = D .. 'Talents\\talents-bg-warrior-protection'
local rui_TalentsClouds = D .. 'Talents\\talents-animations-clouds'
local rui_TalentsPack = D .. 'Talents\\talents-sheet'
local rui_TalentsParticles = D .. 'Talents\\talents-animations-particles'
local rui_TalentsWarmodeAtlas = D .. 'Talents\\talentframeatlas'
local uiactionbar2x_new = D .. 'ActionBars\\uiactionbar2x_new'

local ATLAS = {
    ['common-dropdown-b-button'] = { rui_Dropdown, 97, 26, 0/128, 97/128, 0/256, 26/256 },
    ['common-dropdown-b-button-hover'] = { rui_Dropdown, 97, 26, 0/128, 97/128, 26/256, 52/256 },
    ['common-dropdown-b-button-pressed'] = { rui_Dropdown, 97, 26, 0/128, 97/128, 52/256, 78/256 },
    ['common-dropdown-b-button-pressedhover'] = { rui_Dropdown, 97, 26, 0/128, 97/128, 78/256, 104/256 },
    ['common-dropdown-b-button-open'] = { rui_Dropdown, 97, 26, 0/128, 97/128, 104/256, 130/256 },
    ['common-dropdown-b-button-disabled'] = { rui_Dropdown, 97, 26, 0/128, 97/128, 130/256, 156/256 },
    ['common-dropdown-textholder'] = { rui_Dropdown, 54, 41, 0/128, 54/128, 160/256, 201/256 },
    ['common-dropdown-textholder-left'] = { rui_Dropdown, 18, 41, 0/128, 18/128, 160/256, 201/256 },
    ['common-dropdown-textholder-center'] = { rui_Dropdown, 18, 41, 18/128, 36/128, 160/256, 201/256 },
    ['common-dropdown-textholder-right'] = { rui_Dropdown, 18, 41, 36/128, 54/128, 160/256, 201/256 },
    ['common-dropdown-a-button'] = { rui_Dropdown, 27, 27, 0/128, 27/128, 202/256, 229/256 },
    ['common-dropdown-a-button-hover'] = { rui_Dropdown, 27, 27, 28/128, 55/128, 202/256, 229/256 },
    ['common-dropdown-a-button-pressed'] = { rui_Dropdown, 27, 27, 56/128, 83/128, 202/256, 229/256 },
    ['common-dropdown-a-button-pressedhover'] = { rui_Dropdown, 27, 27, 84/128, 111/128, 202/256, 229/256 },
    ['common-dropdown-a-button-open'] = { rui_Dropdown, 27, 27, 0/128, 27/128, 229/256, 256/256 },
    ['common-dropdown-a-button-disabled'] = { rui_Dropdown, 27, 27, 28/128, 55/128, 229/256, 256/256 },
    ['redbutton-expand'] = { rui_RedButton, 36, 38, 77/256, 113/256, 1/128, 39/128 },
    ['redbutton-expand-pressed'] = { rui_RedButton, 36, 38, 77/256, 113/256, 81/128, 119/128 },
    ['redbutton-expand-disabled'] = { rui_RedButton, 36, 38, 77/256, 113/256, 41/128, 79/128 },
    ['redbutton-condense'] = { rui_RedButton, 36, 38, 1/256, 37/256, 1/128, 39/128 },
    ['redbutton-condense-pressed'] = { rui_RedButton, 36, 38, 1/256, 37/256, 81/128, 119/128 },
    ['redbutton-condense-disabled'] = { rui_RedButton, 36, 38, 1/256, 37/256, 41/128, 79/128 },
    ['redbutton-highlight'] = { rui_RedButton, 36, 38, 115/256, 151/256, 1/128, 39/128 },
    ['questlog-icon-setting'] = { rui_MapQuestLog, 15, 16, 0.138672, 0.167969, 0.035156, 0.066406 },
    ['talents-background-bottombar-left'] = { rui_TalentsPack, 806, 82, 3/1024, 809/1024, 209/512, 291/512 },
    ['talents-background-bottombar-right'] = { rui_TalentsPack, 806, 82, 6/1024, 812/1024, 297/512, 379/512 },
    ['talents-button-reset'] = { rui_TalentsPack, 20, 20, 357/1024, 397/1024, 385/512, 425/512 },
    ['talents-button-undo'] = { rui_TalentsPack, 21, 20, 309/1024, 351/1024, 385/512, 425/512 },
    ['talents-node-apex-large-glow'] = { rui_TalentsPack, 148, 148, 565/1024, 713/1024, 3/512, 151/512 },
    ['talents-node-apex-large-gray'] = { rui_TalentsPack, 84, 84, 822/1024, 906/1024, 3/512, 87/512 },
    ['talents-node-apex-large-green'] = { rui_TalentsPack, 84, 84, 912/1024, 996/1024, 3/512, 87/512 },
    ['talents-node-apex-large-locked'] = { rui_TalentsPack, 84, 84, 912/1024, 996/1024, 93/512, 177/512 },
    ['talents-node-apex-large-yellow'] = { rui_TalentsPack, 84, 84, 822/1024, 906/1024, 93/512, 177/512 },
    ['talents-node-circle-gray'] = { rui_TalentsPack, 40, 40, 85/1024, 135/1024, 385/512, 435/512 },
    ['talents-node-circle-green'] = { rui_TalentsPack, 40, 40, 141/1024, 191/1024, 385/512, 435/512 },
    ['talents-node-circle-greenglow'] = { rui_TalentsPack, 82, 82, 818/1024, 900/1024, 183/512, 265/512 },
    ['talents-node-circle-locked'] = { rui_TalentsPack, 40, 40, 253/1024, 303/1024, 385/512, 435/512 },
    ['talents-node-circle-shadow'] = { rui_TalentsPack, 76, 76, 3/1024, 79/1024, 385/512, 461/512 },
    ['talents-node-circle-yellow'] = { rui_TalentsPack, 40, 40, 197/1024, 247/1024, 385/512, 435/512 },
    ['talents-node-square-gray'] = { rui_TalentsPack, 40, 40, 906/1024, 986/1024, 183/512, 263/512 },
    ['talents-node-square-green'] = { rui_TalentsPack, 40, 40, 906/1024, 986/1024, 269/512, 349/512 },
    ['talents-node-square-greenglow'] = { rui_TalentsPack, 84, 84, 391/1024, 559/1024, 3/512, 171/512 },
    ['talents-node-square-locked'] = { rui_TalentsPack, 40, 40, 904/1024, 984/1024, 355/512, 435/512 },
    ['talents-node-square-shadow'] = { rui_TalentsPack, 78, 78, 818/1024, 896/1024, 357/512, 435/512 },
    ['talents-node-square-yellow'] = { rui_TalentsPack, 40, 40, 818/1024, 898/1024, 271/512, 351/512 },
    ['talents-warmode-indent'] = { rui_TalentsPack, 97, 87, 719/1024, 816/1024, 3/512, 90/512 },
    ['talents-warmode-ring'] = { rui_TalentsPack, 94, 100, 3/1024, 191/1024, 3/512, 203/512 },
    ['talents-warmode-ring-disabled'] = { rui_TalentsPack, 94, 100, 197/1024, 385/1024, 3/512, 203/512 },
    ['pvptalents-warmode-glow'] = { rui_TalentsWarmodeAtlas, 105, 110, 0.523438, 0.933594, 0.693359, 0.800781 },
    ['pvptalents-warmode-orb'] = { rui_TalentsWarmodeAtlas, 80, 84, 0.324219, 0.636719, 0.371094, 0.453125 },
    ['pvptalents-warmode-swords'] = { rui_TalentsWarmodeAtlas, 46, 43, 0.753906, 0.933594, 0.101563, 0.143555 },
    ['pvptalents-warmode-swords-disabled'] = { rui_TalentsWarmodeAtlas, 46, 43, 0.792969, 0.972656, 0.302734, 0.344727 },
    ['talents-animations-clouds'] = { rui_TalentsClouds, 1612, 774, 0.000488, 0.787598, 0.000488, 0.378418 },
    ['talents-animations-particles'] = { rui_TalentsParticles, 1308, 774, 0.000488, 0.639160, 0.379395, 0.757324 },
    ['talents-background-warrior-arms'] = { rui_TalentsBgWarrior, 1612, 774, 0.000488, 0.787598, 0.000488, 0.378418 },
    ['talents-background-warrior-fury'] = { rui_TalentsBgWarrior, 1612, 774, 0.000488, 0.787598, 0.379395, 0.757324 },
    ['talents-background-warrior-protection'] = { rui_TalentsBgWarriorProtection, 1612, 774, 0.000488, 0.787598, 0.000977, 0.756836 },
    ['talents-background-paladin-holy'] = { rui_TalentsBgPaladin, 1612, 774, 0.000488, 0.787598, 0.000488, 0.378418 },
    ['talents-background-paladin-protection'] = { rui_TalentsBgPaladin, 1612, 774, 0.000488, 0.787598, 0.379395, 0.757324 },
    ['talents-background-paladin-retribution'] = { rui_TalentsBgPaladinRetribution, 1612, 774, 0.000488, 0.787598, 0.000977, 0.756836 },
    ['talents-background-hunter-beastmastery'] = { rui_TalentsBgHunter, 1612, 774, 0.000488, 0.787598, 0.000488, 0.378418 },
    ['talents-background-hunter-marksmanship'] = { rui_TalentsBgHunter, 1612, 774, 0.000488, 0.787598, 0.379395, 0.757324 },
    ['talents-background-hunter-survival'] = { rui_TalentsBgHunterSurvival, 1612, 774, 0.000488, 0.787598, 0.000977, 0.756836 },
    ['talents-background-rogue-assassination'] = { rui_TalentsBgRogue, 1612, 774, 0.000488, 0.787598, 0.000488, 0.378418 },
    ['talents-background-rogue-outlaw'] = { rui_TalentsBgRogue, 1612, 774, 0.000488, 0.787598, 0.379395, 0.757324 },
    ['talents-background-rogue-subtlety'] = { rui_TalentsBgRogueSubtlety, 1612, 774, 0.000488, 0.787598, 0.000977, 0.756836 },
    ['talents-background-priest-discipline'] = { rui_TalentsBgPriest, 1612, 774, 0.000488, 0.787598, 0.000488, 0.378418 },
    ['talents-background-priest-holy'] = { rui_TalentsBgPriest, 1612, 774, 0.000488, 0.787598, 0.379395, 0.757324 },
    ['talents-background-priest-shadow'] = { rui_TalentsBgPriestShadow, 1612, 774, 0.000488, 0.787598, 0.000977, 0.756836 },
    ['talents-background-shaman-elemental'] = { rui_TalentsBgShaman, 1612, 774, 0.000488, 0.787598, 0.000488, 0.378418 },
    ['talents-background-shaman-enhancement'] = { rui_TalentsBgShaman, 1612, 774, 0.000488, 0.787598, 0.379395, 0.757324 },
    ['talents-background-shaman-restoration'] = { rui_TalentsBgShamanRestoration, 1612, 774, 0.000488, 0.787598, 0.000977, 0.756836 },
    ['talents-background-mage-arcane'] = { rui_TalentsBgMage, 1612, 774, 0.000488, 0.787598, 0.000488, 0.378418 },
    ['talents-background-mage-fire'] = { rui_TalentsBgMage, 1612, 774, 0.000488, 0.787598, 0.379395, 0.757324 },
    ['talents-background-mage-frost'] = { rui_TalentsBgMageFrost, 1612, 774, 0.000488, 0.787598, 0.000977, 0.756836 },
    ['talents-background-warlock-affliction'] = { rui_TalentsBgWarlock, 1612, 774, 0.000488, 0.787598, 0.000488, 0.378418 },
    ['talents-background-warlock-demonology'] = { rui_TalentsBgWarlock, 1612, 774, 0.000488, 0.787598, 0.379395, 0.757324 },
    ['talents-background-warlock-destruction'] = { rui_TalentsBgWarlockDestruction, 1612, 774, 0.000488, 0.787598, 0.000977, 0.756836 },
    ['talents-background-druid-balance'] = { rui_TalentsBgDruid, 1612, 774, 0.000488, 0.787598, 0.000488, 0.378418 },
    ['talents-background-druid-feral'] = { rui_TalentsBgDruid, 1612, 774, 0.000488, 0.787598, 0.379395, 0.757324 },
    ['talents-background-druid-restoration'] = { rui_TalentsBgDruidRestoration, 1612, 774, 0.000488, 0.787598, 0.379395, 0.757324 },
    ['talents-background-deathknight-blood'] = { rui_TalentsBgDeathKnight, 1612, 774, 0.000488, 0.787598, 0.000488, 0.378418 },
    ['talents-background-deathknight-frost'] = { rui_TalentsBgDeathKnight, 1612, 774, 0.000488, 0.787598, 0.379395, 0.757324 },
    ['talents-background-deathknight-unholy'] = { rui_TalentsBgDeathKnightUnholy, 1612, 774, 0.000488, 0.787598, 0.000977, 0.756836 },
    ['spellbook-background-evergreen-header'] = { rui_SpellbookBg, 1614, 58, 4/2048, 1618/2048, 4/1024, 62/1024 },
    ['spellbook-header-left-half'] = { rui_SpellbookBg, 807, 58, 4/2048, 811/2048, 4/1024, 62/1024 },
    ['spellbook-background-evergreen-right'] = { rui_SpellbookBg, 807, 805, 4/2048, 811/2048, 68/1024, 873/1024 },
    ['spellbook-background-evergreen-ribbon'] = { rui_SpellbookRibbon, 102, 557, 0/128, 102/128, 0/1024, 557/1024 },
    ['spellbook-background-evergreen-left'] = { rui_SpellbookBg, 806, 805, 924/2048, 1730/2048, 68/1024, 873/1024 },
    ['spellbook-divider'] = { rui_SpellbookBg, 657, 11, 8/2048, 665/2048, 880/1024, 891/1024 },
    ['spellbook-list-backplate'] = { rui_SpellbookBg, 316, 106, 672/2048, 988/2048, 880/1024, 986/1024 },
    ['spellbook-item-backplate'] = { rui_SpellbookBg, 256, 64, 992/2048, 1248/2048, 880/1024, 944/1024 },
    ['spellbook-corner-flipbook-evergreen'] = { rui_SpellbookElements, 600, 310, 4/1024, 604/1024, 4/512, 314/512 },
    ['spellbook-item-needtrainer-shadow'] = { rui_SpellbookElements, 270, 270, 608/1024, 878/1024, 4/512, 274/512 },
    ['spellbook-item-iconframe'] = { rui_SpellbookElements, 138, 131, 884/1024, 1022/1024, 4/512, 135/512 },
    ['spellbook-item-needtrainer-iconframe-backplate'] = { rui_SpellbookElements, 137, 131, 4/1024, 141/1024, 320/512, 451/512 },
    ['spellbook-item-iconframe-inactive'] = { rui_SpellbookElements, 136, 127, 148/1024, 284/1024, 320/512, 447/512 },
    ['spellbook-item-iconframe-hover'] = { rui_SpellbookElements, 132, 125, 288/1024, 420/1024, 320/512, 445/512 },
    ['spellbook-item-unassigned-glow'] = { rui_SpellbookElements, 127, 127, 424/1024, 551/1024, 320/512, 447/512 },
    ['spellbook-item-needtrainer-passive-backplate'] = { rui_SpellbookElements, 113, 115, 556/1024, 669/1024, 320/512, 435/512 },
    ['spellbook-item-iconframe-passive-hover'] = { rui_SpellbookElements, 108, 108, 792/1024, 900/1024, 320/512, 428/512 },
    ['spellbook-item-petautocast-corners'] = { rui_SpellbookElements, 90, 90, 904/1024, 994/1024, 320/512, 410/512 },
    -- retail HUD rows (DragonUI retailHudSheets, pixels on the 512 x 2048 sheet)
    ['ui-hud-actionbar-iconframe'] = { uiactionbar2x_new, 64, 64, 359/512, 451/512, 649/2048, 739/2048 },
    ['_ui-hud-actionbar-iconborder-highlight'] = { uiactionbar2x_new, 64, 64, 359/512, 451/512, 1065/2048, 1155/2048 },
    ['ui-hud-actionbar-flyout-2x'] = { uiactionbar2x_new, 18, 7, 453/512, 489/512, 899/2048, 913/2048 },
    ['ui-hud-actionbar-flyout-mouseover-2x'] = { uiactionbar2x_new, 18, 7, 453/512, 489/512, 915/2048, 929/2048 },
    ['ui-hud-actionbar-flyout-down-2x'] = { uiactionbar2x_new, 19, 8, 453/512, 491/512, 881/2048, 897/2048 },
    ['ui-hud-actionbar-iconframe-flyoutbutton-2x'] = { uiactionbar2x_new, 47, 29, 359/512, 453/512, 1157/2048, 1215/2048 },
    ['ui-hud-actionbar-iconframe-flyoutbottom-2x'] = { uiactionbar2x_new, 47, 5, 359/512, 453/512, 1217/2048, 1227/2048 },
    ['_ui-hud-actionbar-iconframe-flyoutmidleft-2x'] = { uiactionbar2x_new, 32, 47, 0/512, 64/512, 1/2048, 95/2048 },
}

DUI.atlasinfo = ATLAS

-- DragonUI's SetAtlasTexture (utils/core.lua): texture, coords and tiling;
-- the atlas size when useAtlasSize, else a size already set is kept.
function DUI.SetAtlas(texture, name, useAtlasSize)
    if not name then
        texture:SetTexture(nil)
        return
    end
    local entry = ATLAS[name]
    if not entry then error(("EUI talents: unknown atlas %s"):format(tostring(name)), 2) end
    local oldW, oldH = texture:GetWidth(), texture:GetHeight()
    texture:SetTexture(entry[1])
    texture:SetTexCoord(entry[4], entry[5], entry[6], entry[7])
    texture:SetHorizTile(entry[8] or false)
    texture:SetVertTile(entry[9] or false)
    if useAtlasSize then
        texture:SetWidth(entry[2])
        texture:SetHeight(entry[3])
    elseif (oldW or 0) > 0 and (oldH or 0) > 0 then
        texture:SetWidth(oldW)
        texture:SetHeight(oldH)
    end
end

-- Saved data -----------------------------------------------------------------
local function Store()
    EllesmereUIDB = EllesmereUIDB or {}
    local s = EllesmereUIDB.talents335
    if not s then
        s = { profile = {}, global = {}, char = {} }
        EllesmereUIDB.talents335 = s
    end
    return s
end

local function CharKey()
    return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

-- Read lazily: the files touch db only after login, when the saved table is in.
DUI.db = setmetatable({}, { __index = function(_, k)
    local s = Store()
    if k == "char" then
        local key = CharKey()
        s.char[key] = s.char[key] or {}
        return s.char[key]
    end
    return s[k]
end })

-- Module plumbing --------------------------------------------------------------
function DUI:RegisterModule() end

function DUI:IsModuleEnabled(id)
    -- return WSkin.GetStyle("playerspells") ~= "off"
    return WSkin.GetStyle("playerspells") ~= "off" and EllesmereUI.ModernWindows() -- 3.3.5a: Modern windows only
end

function DUI:After(delay, fn)
    if type(fn) ~= "function" then return end
    C_Timer.After(math.max(0, tonumber(delay) or 0), fn)
end

function DUI:SafeExecute(moduleId, op, fn, ...)
    if InCombatLockdown() then
        local args = { n = select("#", ...), ... }
        ns.CombatQueue.Defer(moduleId .. "_" .. op, function() fn(unpack(args, 1, args.n)) end)
        return
    end
    return fn(...)
end

DUI._noop = function() end

-- DragonUI's combat queue (core/api.lua CQ:Add(id, fn)): the BlizzardSkin one.
DUI.CombatQueue = {
    Add = function(_, id, fn)
        ns.CombatQueue.Defer(id, fn)
    end,
}

-- Module settings with DragonUI's defaults (database.lua), saved per profile.
local MODULE_DEFAULTS = {
    spellbook = {
        scale = 0.8, minimized = false, forceWide = false, hidePassives = false,
        hideUnlearned = false, rankSelector = "flyout", rankSelectorShown = true,
        highlightUnbound = false,
    },
}
function DUI:GetModuleConfig(id)
    local profile = DUI.db.profile
    profile.modules = profile.modules or {}
    local c = profile.modules[id]
    if not c then
        c = {}
        profile.modules[id] = c
    end
    for k, v in pairs(MODULE_DEFAULTS[id] or {}) do
        if c[k] == nil then c[k] = v end
    end
    return c
end

-- EUI look -----------------------------------------------------------------------
function DUI.SkinRedButton(btn)
    WSkin.Button(btn)
end

DUI.CharacterPanel = {
    ModernizeCloseButton = function(close)
        WSkin.CloseButton(close)
    end,
}

-- The window engine skins windows at PLAYER_LOGIN, ahead of the talent files'
-- own login handler: this entry (registered before Windows335's) builds the
-- window first, so the "playerspells" spec finds EUI_TalentFrame. The
-- talent files' login handler then finds it applied and does nothing.
-- EUI look on top of the shell: no class portrait (EUI windows carry none),
-- the title centred over the whole width.
local function EUILook()
    local TN = DUI.TalentModule and DUI.TalentModule.ns
    if not (TN and TN.win) or TN.euiLook then return end
    TN.euiLook = true
    local function NoPortrait() TN.portrait:Hide() end
    hooksecurefunc(TN, "SetPortraitClass", NoPortrait)
    hooksecurefunc(TN, "SetPortraitUnit", NoPortrait)
    NoPortrait()
    TN.title:ClearAllPoints()
    TN.title:SetPoint("TOPLEFT", TN.win, "TOPLEFT", 24, -6)
    TN.title:SetPoint("TOPRIGHT", TN.win, "TOPRIGHT", -24, -6)
end

WSkin.RegisterWindow({
    key = "playerspells",
    apply = WSkin.WindowCallback("playerspells", function()
        if DUI.ApplyTalentSystem then DUI.ApplyTalentSystem() end
        EUILook()
        -- the spell book (Frames\Spellbook) the same way; it waits out combat itself
        if DUI.ApplySpellbookSystem then DUI.ApplySpellbookSystem() end
    end),
})
