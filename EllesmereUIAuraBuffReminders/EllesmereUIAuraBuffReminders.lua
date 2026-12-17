if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EllesmereUIAuraBuffReminders.lua
--  Raid Buffs, Auras, and Consumables reminders: clickable SecureActionButton icons
--  with combat-aware, Midnight non-secret-spell tracking.
-------------------------------------------------------------------------------

local ADDON_NAME = ...
if not (EllesmereUI and EllesmereUI._ModuleNS and EllesmereUI.NewInternals and EllesmereUI._Pool and EllesmereUI.RAID_PREP_IDS and EllesmereUI.CharData and EllesmereUI.CharEntry and EllesmereUI.ForeverFamilyAura and EllesmereUI.IsInDungeon and EllesmereUI.SplitTalentReminders and EllesmereUI.NewCombatQueue and EllesmereUI.ForeverSpecGroupTalents and EllesmereUI.ForgetCharField and EllesmereUI.CharGUID and EllesmereUI.GetBorderGradientPainter and EllesmereUI.RoundAuraCorners and EllesmereUI.TrackRoundedBorderColor and EllesmereUI.CropPercent and EllesmereUI.CropHeight) then EUI_CLIENT_BLOCKED = true; return end -- stale-parent guard: a partially updated install (old parent, new child) goes dormant via the line-1 failsafe instead of erroring (its per-character data is in the parent's roster: CharData, CharEntry; the WoW Forever Raid Buffs read a member's buffs through its ForeverFamilyAura; the Arcane Censer reminder shows only where IsInDungeon says; the Loadout Manager queues swaps through NewCombatQueue, names WoW Forever's spec groups through ForeverSpecGroupTalents and keeps its loadouts in the roster: ForgetCharField, CharGUID; the icon border Gradient paints through its border gradient painter, GetBorderGradientPainter; the icons' Corner Radius rounds through its RoundAuraCorners and TrackRoundedBorderColor)
EllesmereUI._ModuleNS[ADDON_NAME] = select(2, ...)  -- LOD options files read this module ns via the registry

local EABR = EllesmereUI.Lite.NewAddon("EllesmereUIAuraBuffReminders")

-- WoW Forever runs a reduced module: the Raid Buffs section over that client's
-- own buffs (EABR.CollectForeverRaidBuffs) and two Forever-only sections, Self
-- Buffs (Mage Armors, class buffs, weapon imbues, gathering tracking, Find
-- Treasure, hunter Target Tracking, custom spell IDs and spell groups) and
-- Consumables (the Camp Benefits campfire buff,
-- the Sleeping Bag's Well-Rested buff, the Arcane Censer's Magical Awareness,
-- Well Fed, scrolls and elixirs, weapon stones and oils), both collected by
-- EABR.CollectForever, with every other retail collector, its events and its
-- options sections off. Both values live on EABR, where every split file reads
-- them; retail reads FOREVER as false at each gate and nothing else changes
-- there.
EABR.FOREVER = true
EABR.CAMP_BENEFITS = 1229741
EABR.SLEEPING_BAG_BUFF = 429959
EABR.SLEEPING_BAG_TRACKING = 1331671
EABR.SLEEPING_BAG_ITEM = 211527
EABR.SLEEPING_BAG_STACKS = 3
-- The Arcane Censer (not used up) gives Magical Awareness for 2 hours, which
-- lets certain casters and powerful enemies drop Motes of Unstable Magic.
-- The Horde's Elemental Attractor gives the same buff.
EABR.ARCANE_CENSER_ITEM = 275730
EABR.ELEMENTAL_ATTRACTOR_ITEM = 281371
EABR.ARCANE_CENSER_BUFF = 1297774
-- WoW Forever gathering trackers, in cast preference order: Find Herbs, Find
-- Minerals. Both are self-buffs there and share one slot with the class
-- trackers. Find Treasure (Dwarf) is no aura and stacks with any of them.
EABR.GATHER_TRACKING = { 2383, 2580 }
EABR.FIND_TREASURE = 2481
EABR.WELL_FED = 19705
-- Food buffs not named Well Fed (Grilled Squid, Nightfin Soup, Runn Tum Tuber Surprise,
-- Dirge's Chops, Blessed Sunfruit and its juice): counted by ID, since their names are
-- shared with other buffs (Mana Regeneration is also Mageblood Potion's).
EABR.FOOD_BUFFS = { 18192, 18194, 22730, 25661, 18125, 18141 }
-- 3.3.5a: Flask or Elixirs (WotLK stacking): a flask, or one battle plus one
-- guardian elixir. Aura sets from AzerothCore spell_group 1 (battle elixirs and
-- flasks) and 2 (guardian elixirs and flasks), flasks = both; items from its
-- item_template (consumables of subclass elixir/flask whose spell is in a set),
-- { itemID, kind F/B/G, required level }, highest item level first.
EABR.FLASK_AURAS = {
    17626, 17627, 17628, 17629, 28518, 28519, 28520, 28521, 28540, 40567, 40568, 40572, 40573, 40575, 40576,
    41608, 41609, 41610, 41611, 42735, 46837, 46839, 53752, 53755, 53758, 53760, 54212, 62380, 65252, 65253,
    65254, 65255, 67016, 67017, 67018, 67019,
}
EABR.BATTLE_ELIXIR_AURAS = {
    2367, 2374, 3160, 3164, 7844, 8212, 10667, 10669, 11328, 11334, 11390, 11405, 11406, 11474, 16322, 16323,
    16329, 17038, 17537, 17538, 17539, 21920, 26276, 28490, 28491, 28493, 28497, 28501, 28503, 33053, 33720,
    33721, 33726, 38954, 45373, 53746, 53748, 53749, 54452, 54494, 60340, 60341, 60344, 60345, 60346, 63729,
}
EABR.GUARDIAN_ELIXIR_AURAS = {
    673, 2378, 2380, 3166, 3219, 3220, 3222, 3223, 3593, 10668, 10692, 10693, 11319, 11348, 11349, 11371,
    11396, 15231, 15233, 16321, 16325, 16326, 16327, 17535, 24361, 24363, 24382, 24383, 24417, 27652, 27653,
    28502, 28509, 28514, 29348, 39625, 39626, 39627, 39628, 53747, 53751, 53763, 53764, 60343, 60347,
}
EABR.FLASK_ELIXIR_ITEMS = {
    { 40082, "F", 0 },  -- Mixture of the Frost Wyrm (ilvl 85)
    { 40083, "F", 0 },  -- Mixture of Stoneblood (ilvl 85)
    { 40084, "F", 0 },  -- Mixture of Endless Rage (ilvl 85)
    { 40404, "F", 0 },  -- Mixture of Pure Mojo (ilvl 85)
    { 45006, "F", 75 },  -- Jillian's Tonic of Endless Rage (ilvl 85)
    { 45007, "F", 75 },  -- Jillian's Tonic of Pure Mojo (ilvl 85)
    { 45008, "F", 75 },  -- Jillian's Tonic of Stoneblood (ilvl 85)
    { 45009, "F", 75 },  -- Jillian's Tonic of the Frost Wyrm (ilvl 85)
    { 46376, "F", 75 },  -- Flask of the Frost Wyrm (ilvl 85)
    { 46377, "F", 75 },  -- Flask of Endless Rage (ilvl 85)
    { 46378, "F", 75 },  -- Flask of Pure Mojo (ilvl 85)
    { 46379, "F", 75 },  -- Flask of Stoneblood (ilvl 85)
    { 39666, "B", 70 },  -- Elixir of Mighty Agility (ilvl 80)
    { 40068, "B", 70 },  -- Wrath Elixir (ilvl 80)
    { 40070, "B", 70 },  -- Spellpower Elixir (ilvl 80)
    { 40072, "G", 70 },  -- Elixir of Spirit (ilvl 80)
    { 40073, "B", 70 },  -- Elixir of Mighty Strength (ilvl 80)
    { 40076, "B", 70 },  -- Guru's Elixir (ilvl 80)
    { 40078, "G", 70 },  -- Elixir of Mighty Fortitude (ilvl 80)
    { 40079, "F", 70 },  -- Lesser Flask of Toughness (ilvl 80)
    { 40097, "G", 70 },  -- Elixir of Protection (ilvl 80)
    { 40109, "G", 70 },  -- Elixir of Mighty Mageblood (ilvl 80)
    { 44325, "B", 70 },  -- Elixir of Accuracy (ilvl 80)
    { 44327, "B", 70 },  -- Elixir of Deadly Strikes (ilvl 80)
    { 44328, "G", 70 },  -- Elixir of Mighty Defense (ilvl 80)
    { 44329, "B", 70 },  -- Elixir of Expertise (ilvl 80)
    { 44330, "B", 70 },  -- Elixir of Armor Piercing (ilvl 80)
    { 44331, "B", 70 },  -- Elixir of Lightning Speed (ilvl 80)
    { 44332, "G", 70 },  -- Elixir of Mighty Thoughts (ilvl 80)
    { 44939, "F", 70 },  -- Lesser Flask of Resistance (ilvl 80)
    { 47499, "F", 0 },  -- Flask of the North (ilvl 80)
    { 32764, "F", 65 },  -- Flaskataur's Celestial Brew (ilvl 75)
    { 32765, "F", 65 },  -- Flaskataur's Tears (ilvl 75)
    { 32766, "F", 65 },  -- Flaskataur's Flask of Flaskocity (ilvl 75)
    { 22835, "B", 60 },  -- Elixir of Major Shadow Power (ilvl 70)
    { 22840, "G", 60 },  -- Elixir of Major Mageblood (ilvl 70)
    { 22848, "G", 60 },  -- Elixir of Empowerment (ilvl 70)
    { 22851, "F", 65 },  -- Flask of Fortification (ilvl 70)
    { 22853, "F", 65 },  -- Flask of Mighty Restoration (ilvl 70)
    { 22854, "F", 65 },  -- Flask of Relentless Assault (ilvl 70)
    { 22861, "F", 65 },  -- Flask of Blinding Light (ilvl 70)
    { 22866, "F", 65 },  -- Flask of Pure Death (ilvl 70)
    { 32596, "F", 65 },  -- Unstable Flask of the Elder (ilvl 70)
    { 32597, "F", 65 },  -- Unstable Flask of the Soldier (ilvl 70)
    { 32598, "F", 65 },  -- Unstable Flask of the Beast (ilvl 70)
    { 32599, "F", 65 },  -- Unstable Flask of the Bandit (ilvl 70)
    { 32600, "F", 65 },  -- Unstable Flask of the Physician (ilvl 70)
    { 32601, "F", 65 },  -- Unstable Flask of the Sorcerer (ilvl 70)
    { 32898, "F", 70 },  -- Shattrath Flask of Fortification (ilvl 70)
    { 32899, "F", 70 },  -- Shattrath Flask of Mighty Restoration (ilvl 70)
    { 32900, "F", 70 },  -- Shattrath Flask of Supreme Power (ilvl 70)
    { 32901, "F", 70 },  -- Shattrath Flask of Relentless Assault (ilvl 70)
    { 33208, "F", 65 },  -- Flask of Chromatic Wonder (ilvl 70)
    { 34537, "B", 70 },  -- Bloodberry Elixir (ilvl 70)
    { 35716, "F", 70 },  -- Shattrath Flask of Pure Death (ilvl 70)
    { 35717, "F", 70 },  -- Shattrath Flask of Blinding Light (ilvl 70)
    { 22834, "G", 55 },  -- Elixir of Major Defense (ilvl 69)
    { 31679, "B", 60 },  -- Fel Strength Elixir (ilvl 67)
    { 22831, "B", 55 },  -- Elixir of Major Agility (ilvl 66)
    { 32068, "G", 55 },  -- Elixir of Ironskin (ilvl 66)
    { 22827, "B", 50 },  -- Elixir of Major Frost Power (ilvl 64)
    { 22833, "B", 50 },  -- Elixir of Major Firepower (ilvl 64)
    { 32067, "G", 50 },  -- Elixir of Draenic Wisdom (ilvl 64)
    { 28104, "B", 50 },  -- Elixir of Mastery (ilvl 63)
    { 32063, "G", 50 },  -- Earthen Elixir (ilvl 63)
    { 22824, "B", 50 },  -- Elixir of Major Strength (ilvl 61)
    { 22825, "B", 50 },  -- Elixir of Healing Power (ilvl 61)
    { 32062, "G", 50 },  -- Elixir of Major Fortitude (ilvl 61)
    { 13510, "F", 50 },  -- Flask of the Titans (ilvl 60)
    { 13511, "F", 50 },  -- Flask of Distilled Wisdom (ilvl 60)
    { 13512, "F", 50 },  -- Flask of Supreme Power (ilvl 60)
    { 13513, "F", 50 },  -- Flask of Chromatic Resistance (ilvl 60)
    { 28102, "B", 50 },  -- Onslaught Elixir (ilvl 60)
    { 28103, "B", 50 },  -- Adept's Elixir (ilvl 60)
    { 32767, "F", 50 },  -- Flaskataur's Flask of Pretty Good Power (ilvl 60)
    { 20004, "G", 53 },  -- Mighty Troll's Blood Elixir (ilvl 58)
    { 13454, "B", 47 },  -- Greater Arcane Elixir (ilvl 57)
    { 13452, "B", 46 },  -- Elixir of the Mongoose (ilvl 56)
    { 13453, "B", 45 },  -- Elixir of Brute Force (ilvl 55)
    { 13447, "G", 44 },  -- Elixir of the Sages (ilvl 54)
    { 13445, "G", 43 },  -- Elixir of Superior Defense (ilvl 53)
    { 8827, "G", 35 },  -- Elixir of Water Walking (ilvl 50)
    { 9224, "B", 40 },  -- Elixir of Demonslaying (ilvl 50)
    { 9264, "B", 40 },  -- Elixir of Shadow Power (ilvl 50)
    { 12820, "B", 45 },  -- Winterfall Firewater (ilvl 50)
    { 20007, "G", 40 },  -- Mageblood Elixir (ilvl 50)
    { 21546, "B", 40 },  -- Elixir of Greater Firepower (ilvl 50)
    { 9088, "G", 38 },  -- Gift of Arthas (ilvl 48)
    { 9187, "B", 38 },  -- Elixir of Greater Agility (ilvl 48)
    { 9206, "B", 38 },  -- Elixir of Giants (ilvl 48)
    { 9155, "B", 37 },  -- Arcane Elixir (ilvl 47)
    { 9179, "G", 37 },  -- Elixir of Greater Intellect (ilvl 47)
    { 8951, "G", 29 },  -- Elixir of Greater Defense (ilvl 39)
    { 17708, "B", 28 },  -- Elixir of Frost Power (ilvl 38)
    { 8949, "B", 27 },  -- Elixir of Agility (ilvl 37)
    { 3826, "G", 26 },  -- Major Troll's Blood Elixir (ilvl 36)
    { 3825, "G", 25 },  -- Elixir of Fortitude (ilvl 35)
    { 3391, "B", 20 },  -- Elixir of Ogre's Strength (ilvl 30)
    { 3390, "B", 18 },  -- Elixir of Lesser Agility (ilvl 28)
    { 6373, "B", 18 },  -- Elixir of Firepower (ilvl 28)
    { 3389, "G", 16 },  -- Elixir of Defense (ilvl 26)
    { 3388, "G", 15 },  -- Strong Troll's Blood Elixir (ilvl 25)
    { 3383, "G", 10 },  -- Elixir of Wisdom (ilvl 20)
    { 45621, "B", 15 },  -- Elixir of Minor Accuracy (ilvl 20)
    { 6662, "B", 8 },  -- Elixir of Giant Growth (ilvl 18)
    { 2457, "B", 2 },  -- Elixir of Minor Agility (ilvl 12)
    { 2458, "G", 2 },  -- Elixir of Minor Fortitude (ilvl 12)
    { 23444, "G", 0 },  -- Goldenmist Special Brew (ilvl 10)
    { 3382, "G", 1 },  -- Weak Troll's Blood Elixir (ilvl 8)
    { 2454, "B", 1 },  -- Elixir of Lion's Strength (ilvl 5)
    { 5997, "G", 1 },  -- Elixir of Minor Defense (ilvl 5)
    { 34641, "F", 0 },  -- NPC Equip 34641 (ilvl 0)
    { 46336, "F", 0 },  -- NPC Equip 46336 (ilvl 0)
}
-- WoW Forever Mage armors: the three lines, ranks weakest first, the lines
-- ordered weakest to strongest. Only one can be up and any of them satisfies
-- the reminder; the icon and the click follow the line last seen up (its
-- strongest rank this character knows), else the strongest line known.
EABR.MAGE_ARMORS = {
    { 168, 7300, 7301 },            -- Frost Armor 1-3
    { 7302, 7320, 10219, 10220 },   -- Ice Armor 1-4
    { 6117, 22782, 22783 },         -- Mage Armor 1-3
}
if EABR.FOREVER then
    -- Forever pairs each sacrificed demon with a different buff than vanilla did.
    EABR.DEMONIC_SACRIFICE = 18788
    EABR.SACRIFICE_DEMONS = {
        { key = "imp",        summon = 688, buff = 18789, family = 23 },
        { key = "voidwalker", summon = 697, buff = 18792, family = 16 },
        { key = "succubus",   summon = 712, buff = 18791, family = 17 },
        { key = "felhunter",  summon = 691, buff = 18790, family = 15 },
    }
    -- Aura lists for PlayerHasAuraByID: every sacrifice buff, and each demon's own.
    EABR.SACRIFICE_BUFFS = { all = {} }
    for _, d in ipairs(EABR.SACRIFICE_DEMONS) do
        EABR.SACRIFICE_BUFFS.all[#EABR.SACRIFICE_BUFFS.all + 1] = d.buff
        EABR.SACRIFICE_BUFFS[d.key] = { d.buff }
    end
    -- EABR.FV_WEAPON_BUFFS = {
        -- { key = "instant", name = "Instant Poison", imbue = true, class = "ROGUE", items = { 6947, 6949, 6950, 8926, 8927, 8928 } },
        -- { key = "deadly", name = "Deadly Poison", imbue = true, class = "ROGUE", items = { 2892, 2893, 8984, 8985, 20844 } },
        -- { key = "crippling", name = "Crippling Poison", imbue = true, class = "ROGUE", items = { 3775, 3776 } },
        -- { key = "mindnumbing", name = "Mind-numbing Poison", imbue = true, class = "ROGUE", items = { 5237, 6951, 9186 } },
        -- { key = "wound", name = "Wound Poison", imbue = true, class = "ROGUE", items = { 10918, 10920, 10921, 10922 } },
        -- { key = "windfury", imbue = true, class = "SHAMAN", spells = { 8232, 8235, 10486, 16362 } },
        -- { key = "flametongue", imbue = true, class = "SHAMAN", spells = { 8024, 8027, 8030, 16339, 16341, 16342 } },
        -- { key = "frostbrand", imbue = true, class = "SHAMAN", spells = { 8033, 8038, 10456, 16355, 16356 } },
        -- { key = "rockbiter", imbue = true, class = "SHAMAN", spells = { 8017, 8018, 8019, 10399, 16314, 16315, 16316 } },
        -- { key = "firestone", name = "Firestone", imbue = true, class = "WARLOCK", items = { 1254, 13699, 13700, 13701 }, create = { 6366, 17951, 17952, 17953 } },
        -- { key = "spellstone", name = "Spellstone", imbue = true, class = "WARLOCK", items = { 5522, 13602, 13603 }, create = { 2362, 17727, 17728 } },
        -- { key = "sharpening", name = "Sharpening Stone", weapon = "BLADED", items = { 2862, 287978, 2863, 2871, 7964, 12404 } },
        -- { key = "weightstone", name = "Weightstone", weapon = "BLUNT", items = { 3239, 3240, 3241, 7965, 12643 } },
        -- { key = "elemental", name = "Elemental Sharpening Stone", items = { 18262, 287980 } },
        -- { key = "wizardoil", name = "Wizard Oil", items = { 20744, 20746, 287979, 20750, 20749 } },
        -- { key = "manaoil", name = "Mana Oil", items = { 20745, 20747, 20748 } },
        -- { key = "shadowoil", name = "Shadow Oil", items = { 3824 } },
        -- { key = "frostoil", name = "Frost Oil", items = { 3829 } },
        -- { key = "blessedoil", name = "Blessed Wizard Oil", items = { 23123 } },
        -- { key = "consecrated", name = "Consecrated Sharpening Stone", items = { 23122 } },
    -- }
    -- 3.3.5a: the WotLK ranks and items (AzerothCore item_template; imbue and create
    -- ranks from Spell.dbc). Items lowest rank first; the warlock stones are the
    -- 3.0 items, one per Create rank (Lesser .. Grand).
    EABR.FV_WEAPON_BUFFS = {
        { key = "instant", name = "Instant Poison", imbue = true, class = "ROGUE", items = { 6947, 6949, 6950, 8926, 8927, 8928, 21927, 43230, 43231 } },
        { key = "deadly", name = "Deadly Poison", imbue = true, class = "ROGUE", items = { 2892, 2893, 8984, 8985, 20844, 22053, 22054, 43232, 43233 } },
        { key = "crippling", name = "Crippling Poison", imbue = true, class = "ROGUE", items = { 3775 } },
        { key = "mindnumbing", name = "Mind-numbing Poison", imbue = true, class = "ROGUE", items = { 5237 } },
        { key = "wound", name = "Wound Poison", imbue = true, class = "ROGUE", items = { 10918, 10920, 10921, 10922, 22055, 43234, 43235 } },
        { key = "anesthetic", name = "Anesthetic Poison", imbue = true, class = "ROGUE", items = { 21835, 43237 } },
        { key = "windfury", imbue = true, class = "SHAMAN", spells = { 8232, 8235, 10486, 16362, 25505, 58801, 58803, 58804 } },
        { key = "flametongue", imbue = true, class = "SHAMAN", spells = { 8024, 8027, 8030, 16339, 16341, 16342, 25489, 58785, 58789, 58790 } },
        { key = "frostbrand", imbue = true, class = "SHAMAN", spells = { 8033, 8038, 10456, 16355, 16356, 25500, 58794, 58795, 58796 } },
        { key = "earthliving", imbue = true, class = "SHAMAN", spells = { 51730, 51988, 51991, 51992, 51993, 51994 } },
        { key = "rockbiter", imbue = true, class = "SHAMAN", spells = { 8017, 8018, 8019, 10399 } },
        { key = "firestone", name = "Firestone", imbue = true, class = "WARLOCK", items = { 41170, 41169, 41171, 41172, 40773, 41173, 41174 }, create = { 6366, 17951, 17952, 17953, 27250, 60219, 60220 } },
        { key = "spellstone", name = "Spellstone", imbue = true, class = "WARLOCK", items = { 41191, 41192, 41193, 41194, 41195, 41196 }, create = { 2362, 17727, 17728, 28172, 47886, 47888 } },
        { key = "sharpening", name = "Sharpening Stone", weapon = "BLADED", items = { 2862, 2863, 2871, 7964, 12404, 23528, 23529 } },
        { key = "weightstone", name = "Weightstone", weapon = "BLUNT", items = { 3239, 3240, 3241, 7965, 12643, 28420, 28421 } },
        { key = "elemental", name = "Elemental Sharpening Stone", items = { 18262 } },
        { key = "wizardoil", name = "Wizard Oil", items = { 20744, 20746, 20750, 20749, 22522, 36900 } },
        { key = "manaoil", name = "Mana Oil", items = { 20745, 20747, 20748, 22521, 36899 } },
        { key = "shadowoil", name = "Shadow Oil", items = { 3824 } },
        { key = "frostoil", name = "Frost Oil", items = { 3829 } },
        { key = "blessedoil", name = "Blessed Wizard Oil", items = { 23123 } },
        { key = "consecrated", name = "Consecrated Sharpening Stone", items = { 23122 } },
    }
    -- Built on first use; the labels are translated here, as literals the
    -- locale key list can see. `on` marks a buff ticked until the user picks
    -- (each class's always-on buffs); Thorns, Righteous Fury and Shadowform
    -- start unticked. `menu` names a buff in the options list where its
    -- reminder's label would read wrong there.
    function EABR.FvClassBuffs()
        local t = EABR._fvClassBuffs
        if t then return t end
        t = {
            DRUID = {
                { key = "thorns", lines = { { 467, 782, 1075, 8914, 9756, 9910 } } },
            },
            HUNTER = {
                { key = "aspect", label = EllesmereUI.L("Aspect"), on = true, own = true, lines = {
                    { 34074, 415423 }, { 469145 },
                    { 13159 }, { 5118 }, { 13163 },
                    { 13161, 1299445, 1299446, 1299447 },
                    { 20043, 20190 },
                    { 13165, 14318, 14319, 14320, 14321, 14322, 25296 },
                } },
                { key = "trueshot", on = true, lines = { { 1299346, 1299348, 19506, 20905, 20906 } } },
            },
            PALADIN = {
                { key = "blessing", label = EllesmereUI.L("Blessing"), menu = EllesmereUI.L("Blessings"), on = true, ownMemory = true, lines = {
                    { 19742, 19850, 19852, 19853, 19854, 25290 },
                    { 20217 },
                    { 19740, 19834, 19835, 19836, 19837, 19838, 25291 },
                }, also = { { 25894, 25918 }, { 25898 }, { 25782, 25916 } } },
                { key = "paladinaura", label = EllesmereUI.L("Aura"), menu = EllesmereUI.L("Important Auras"), on = true, own = true, lines = {
                    { 19891, 19899, 19900 },
                    { 19888, 19897, 19898 },
                    { 19876, 19895, 19896 },
                    { 19746 },
                    { 7294, 10298, 10299, 10300, 10301 },
                    { 465, 10290, 643, 10291, 1032, 10292, 10293 },
                } },
                { key = "rfury", lines = { { 25780 } } },
            },
            PRIEST = {
                { key = "innerfire", on = true, lines = { { 588, 7128, 602, 1006, 10951, 10952 } } },
                { key = "shadowform", lines = { { 15473 } } },
            },
            SHAMAN = {
                { key = "shield", label = EllesmereUI.L("Shield"), on = true, lines = {
                    { 324, 325, 905, 945, 8134, 10431, 10432 },
                    { 408510 },
                } },
            },
            WARLOCK = {
                { key = "demonarmor", label = EllesmereUI.L("Armor"), on = true, lines = { { 687, 696, 706, 1086, 11733, 11734, 11735 } } },
            },
        }
        -- 3.3.5a: every line grown to the client's rank chain (Compat_SpellRanks,
        -- lowest rank first, so the strongest known stays last), and the WotLK
        -- buffs Classic lacks: Crusader Aura, Aspect of the Dragonhawk, Blessing
        -- of Sanctuary, Water Shield and Fel Armor.
        do
            local B = {}
            for _, list in pairs(t) do for _, b in ipairs(list) do B[b.key] = b end end
            local function add(key, line, also)
                local b = B[key]; if not b then return end
                b.lines[#b.lines + 1] = line
                if also then b.also = b.also or {}; b.also[#b.lines] = also end
            end
            add("paladinaura", { 32223 })               -- Crusader Aura
            add("aspect", { 61846, 61847 })             -- Aspect of the Dragonhawk
            add("blessing", { 20911 }, { 25899 })       -- Blessing / Greater Blessing of Sanctuary
            add("shield", { 52127 })                    -- Water Shield
            add("demonarmor", { 28176 })                -- Fel Armor
            local Ranks = EUI_COMPAT.SpellRanks
            local function Grow(line)
                local out, seen = {}, {}
                for _, id in ipairs(line) do
                    for _, r in ipairs(Ranks(id) or { id }) do
                        if not seen[r] then seen[r] = true; out[#out + 1] = r end
                    end
                end
                return out
            end
            for _, b in pairs(B) do
                for i, line in ipairs(b.lines) do b.lines[i] = Grow(line) end
                if b.also then for i, line in pairs(b.also) do b.also[i] = Grow(line) end end
            end
        end
        EABR._fvClassBuffs = t
        return t
    end
end

local _B = {}  -- beacon state table, populated later
-- The two spellbook checks Blizzard's IsPlayerSpell / IsSpellKnown wrap, called
-- directly: those globals exist only while the loadDeprecationFallbacks CVar is on.
local Known = function(id)
    return id and (C_SpellBook.IsSpellKnown(id)
        or C_SpellBook.IsSpellInSpellBook(id, Enum.SpellBookSpellBank.Player, false))
end
local _eabrInCombat = false
local InCombat = function() return _eabrInCombat or (InCombatLockdown and InCombatLockdown()) end
-- Whether important buffs ride the cursor right now: Attach Important Buffs to
-- Cursor, and with its Only on Cursor in Combat option only while in combat.
-- p = the profile's display table. Every combat edge refreshes the reminders,
-- so their placement follows the moment combat starts or ends.
local CursorAttachActive = function(p)
    if not (p and p.cursorAttach) then return false end
    return not p.cursorAttachCombatOnly or InCombat()
end
-- local isSecret = true
local isSecret = issecretvalue  -- 3.3.5a: Compat_Lua defines it as retFalse (no secret values)
local AURA_SCAN_LIMIT = 255  -- Midnight supports more than the legacy 40 buff limit
local DEFAULT_GLOW_COLOR = {r=1, g=0.776, b=0.376}
local DEFAULT_TEXT_COLOR = {r=1, g=1, b=1}

-- Per-profile fixups; runs at the read path since profile swaps skip OnInitialize. (1) Scale outside
-- [0.5, 3.0] (the Icon Size slider's 20 to 120 px) is corruption -> reset to 1.0, every call. (2) glowColorMode: one-time migration
-- per profile, never alters the stored color.
local function EnsureGlowModeMigrated(p)
    if not p then return end
    local s = p.scale
    if type(s) == "number" and (s < 0.5 or s > 3.0) then
        p.scale = 1.0
    end
    if p.glowColorMode then return end
    local c = p.glowColor
    if c and not (c.r == 1 and c.g == 0.776 and c.b == 0.376) then
        p.glowColorMode = "custom"
    else
        p.glowColorMode = "default"
    end
end

local function ResolveGlowTint(p)
    if not p then return nil end
    EnsureGlowModeMigrated(p)
    if p.glowColorMode == "class" then
        local cc = EllesmereUI.GetClassColor(EllesmereUI._playerClass)
        return cc.r, cc.g, cc.b
    end
    if p.glowColorMode ~= "custom" then return nil end
    local c = p.glowColor
    if not c then return nil end
    return c.r or 1, c.g or 0.776, c.b or 0.376
end

local TEXT_ANCHOR_POINTS = {
    BOTTOM = { "TOP",    "BOTTOM" },
    TOP    = { "BOTTOM", "TOP"    },
    CENTER = { "CENTER", "CENTER" },
    LEFT   = { "RIGHT",  "LEFT"   },
    RIGHT  = { "LEFT",   "RIGHT"  },
}
-- Shared read-only with the options preview via _G._EABR_* (main loads first).
_G._EABR_TEXT_ANCHORS = TEXT_ANCHOR_POINTS
local function GetTextAnchorPoints(p)
    local m = TEXT_ANCHOR_POINTS[(p and p.textAnchor) or "BOTTOM"] or TEXT_ANCHOR_POINTS.BOTTOM
    return m[1], m[2]
end


local db  -- set in EABR:OnInitialize()
-- Flask state snapshotted before PvP restriction activates (aura API locked in PvP).


local texCache = {}
local function Tex(id)
    local c = texCache[id]; if c then return c end
    local t = C_Spell.GetSpellTexture(id)
    if t then texCache[id] = t end; return t
end

local spellNameCache = {}
local function SpellName(id)
    local c = spellNameCache[id]; if c then return c end
    local n = C_Spell.GetSpellName(id)
    if n then spellNameCache[id] = n end; return n
end

local _cachedPlayerClass
local function GetPlayerClass()
    if not _cachedPlayerClass then
        local _, cls = UnitClass("player")
        _cachedPlayerClass = cls
    end
    return _cachedPlayerClass
end

local function GetSpecID()
    if not GetSpecialization then return nil end  -- legacy global, not registered on WoW Forever
    local s = GetSpecialization(); if not s then return nil end
    return GetSpecializationInfo(s)
end

-------------------------------------------------------------------------------
--  Font resolution (uses global font system)
-------------------------------------------------------------------------------
local function ResolveFontPath(fontName)
    if fontName and fontName ~= "__global" and EllesmereUI and EllesmereUI.ResolveFontName then
        local path = EllesmereUI.ResolveFontName(fontName)
        if path and path ~= "" then return path end
    end
    if EllesmereUI and EllesmereUI.GetFontPath then
        return EllesmereUI.GetFontPath("auraBuff")
    end
    return "Interface\\AddOns\\EllesmereUI\\media\\fonts\\EUI Highway.ttf"
end
local _cachedOutline
local function SetABRFont(fs, font, size)
    if not (fs and fs.SetFont) then return end
    if not _cachedOutline then _cachedOutline = EllesmereUI.GetFontOutlineFlag("auraBuff") end
    EllesmereUI.PrimeFontShadow(fs, _cachedOutline == "" and EllesmereUI.GetFontUseShadow("auraBuff"))
    fs:SetFont(font, size, _cachedOutline)
end

-------------------------------------------------------------------------------
--  ShortLabel shorten buff/aura names for icon text display
-------------------------------------------------------------------------------
local LABEL_OVERRIDES = {
    ["Battle Stance"]           = "Stance",
    ["Defensive Stance"]        = "Stance",
    ["Berserker Stance"]        = "Stance",
    ["Devotion Aura"]           = "Aura",
    ["Power Word: Fortitude"]   = "Fortitude",
    ["Arcane Intellect"]        = "Intellect",
    ["Divine Spirit"]           = "Spirit",
    ["Battle Shout"]            = "Shout",
    ["Hunter's Mark"]           = "Mark",
    ["Earth Shield (Ally)"]     = "Ally",
}
local LABEL_CLASS_OVERRIDES = {
    ROGUE  = "Poison",
    SHAMAN_IMBUE  = "Weapon",
    SHAMAN_SHIELD = "Shield",
}
local function ShortLabel(name, classOverride)
    if classOverride and LABEL_CLASS_OVERRIDES[classOverride] then
        return EllesmereUI.L(LABEL_CLASS_OVERRIDES[classOverride])
    end
    if LABEL_OVERRIDES[name] then return LABEL_OVERRIDES[name] end
    return name:match("^(%S+)") or name
end

-------------------------------------------------------------------------------
--  Instance / Difficulty helpers: cached per-frame, call CacheInstanceInfo() at the start of Refresh().
-------------------------------------------------------------------------------
local _cachedIType, _cachedDiffID, _cachedInstanceID

-- "Pre-pull" state for the elevated Mythic-0 / keystone-lobby threshold
-- (EABR.GetShowUnderMinutes' showUnderMPlus). True from the moment you zone
-- into a dungeon until you first engage combat there; false for the rest of
-- that dungeon visit so the wide top-up window doesn't keep re-triggering
-- between pulls (it would otherwise use the pre-key threshold, up to 40 min
-- by default, for the entire run instead of just the lobby). Reset whenever
-- the instance changes (new dungeon / left the instance; a floor change
-- inside one dungeon keeps it). Covers both real Mythic 0 (diff 23) and the
-- pre-key Mythic Keystone lobby (diff 8, before the timer starts) -- see
-- InPreKeyDungeon() below.
local _dungeonPrePull = true

local function CacheInstanceInfo()
    -- The eighth return is the instance's ID, the eleventh flags World Tier
    -- scaled content (Lairs, every tier).
    local _, iType, diffID, _, _, _, _, instanceID, _, _, hasWorldTier = GetInstanceInfo()
    _cachedIType = iType
    _cachedDiffID = tonumber(diffID) or 0
    EABR._cachedDiffID = _cachedDiffID
    EABR._cachedWorldTier = hasWorldTier == true
    if EABR.FOREVER then return end  -- the instance check only serves the pre-key threshold window
    -- The instance ID, never a map lookup: this runs on every refresh, and the
    -- game client itself crashes inside C_Map.GetBestMapForUnit in places
    -- (Murder Row on 12.1.5, whatever addon or Blizzard frame asks).
    if instanceID ~= _cachedInstanceID then
        _dungeonPrePull = true
    end
    _cachedInstanceID = instanceID
end

-- Called from PLAYER_REGEN_DISABLED: once you've actually pulled, the
-- pre-key top-up window is over for the rest of this dungeon visit.
local function MarkDungeonPullStarted()
    _dungeonPrePull = false
end

local function InRealInstancedContent()
    if C_Garrison and C_Garrison.IsOnGarrisonMap and C_Garrison.IsOnGarrisonMap() then
        return false
    end
    -- Housing plots report as "scenario"; they belong to the open world.
    if _cachedIType == "scenario" and C_Housing and C_Housing.IsInsideHouseOrPlot
        and C_Housing.IsInsideHouseOrPlot() then
        return false
    end

    if _cachedIType == "party"
    or _cachedIType == "raid"
    or _cachedIType == "scenario"
    or _cachedIType == "arena"
    or _cachedIType == "pvp"
    then
        return true
    end

    return false
end

local function InMythicPlusKey()
    if EABR.FOREVER then return false end  -- no keystones on WoW Forever
    return C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive and C_ChallengeMode.IsChallengeModeActive()
end

-- Mythic raid diff IDs: 16 fixed-20p (PrimaryRaidMythic), 233 flex (RaidMythicFlexible). Add future IDs here so every gate below stays correct.
local function IsMythicRaidDiff(d)
    return d == 16 or d == 233
end

-- Mythic 0 dungeon (difficulty 23). A keyed M+ run is not M0.
-- Hung on EABR.
function EABR.InMythicZeroDungeon()
    if InMythicPlusKey() then return false end
    return _cachedIType == "party" and _cachedDiffID == 23
end

-- True in a Mythic Keystone party (difficulty 8) before the key timer has
-- started -- the keystone lobby. Once InMythicPlusKey() flips true (key
-- inserted and started) this goes false; that run is governed by
-- ShowUnderThresholdApplies() instead (thresholds ignored, buff-gone only).
local function InPreKeyDungeon()
    if InMythicPlusKey() then return false end
    return _cachedIType == "party" and _cachedDiffID == 8
end

local function InPvPInstance()
    return _cachedIType == "pvp" or _cachedIType == "arena"
end

-------------------------------------------------------------------------------
--  Per-section "Where to Show" visibility model. The stored table keeps only
--  unchecked buckets (value false); an absent/empty table shows everywhere.
--  All helpers hang on EABR.
-------------------------------------------------------------------------------
-- Fine-grained instanced difficulty category, or nil outside mapped content.
function EABR.CurrentDifficultyCat()
    if InMythicPlusKey() then return "d_mplus" end
    local it, d = _cachedIType, _cachedDiffID
    if it == "party" then
        if d == 23 or d == 8 then return "d_mythic" end
        if d == 2 then return "d_heroic" end
        if d == 1 then return "d_normal" end
        if d == 24 then return "d_timewalking" end
        if d == 205 then return "d_follower" end
    elseif it == "raid" then
        if IsMythicRaidDiff(d) then return "r_mythic" end
        if d == 15 or d == 5 or d == 6 then return "r_heroic" end
        if d == 14 or d == 3 or d == 4 then return "r_normal" end
        if d == 17 or d == 7 then return "r_lfr" end
        if d == 33 then return "d_timewalking" end
        -- WoW Forever raids report the legacy 40- and 20-player ids; they feed
        -- the Forever section's "Raids" bucket. Retail leaves them unmapped.
        -- if EABR.FOREVER and (d == 9 or d == 148) then return "r_normal" end
        if EABR.FOREVER and (d == 9 or d == 148 or d == 1 or d == 2) then return "r_normal" end -- 3.3.5a: 10/25 normal are 1/2
    elseif it == "scenario" then
        if d == 208 then return "s_delve" end
    end
    return nil
end

-- Coarse buckets matching the options multi-select: open_world, raid_mythic,
-- raid_heroic, raid_normal_lfr, dungeon_mythic (Mythic + M+), dungeon_nonmythic
-- (Heroic / Normal / Follower), timewalking, delve, lair, scenario (any non-delve
-- scenario). Returns nil for unmapped instanced content (e.g. PvP) so reminders
-- never silently vanish there.
function EABR.CurrentWhereBucket(inInstance)
    -- Lairs carry the World Tier flag instead of a difficulty id the allowlist
    -- knows; the instance gate keeps the flag from ever reclassifying the
    -- open world, whatever else it may be set on.
    if inInstance and EABR._cachedWorldTier then return "lair" end
    local cat = EABR.CurrentDifficultyCat()
    if cat == "d_mplus" or cat == "d_mythic" then return "dungeon_mythic" end
    if cat == "d_heroic" or cat == "d_normal" or cat == "d_follower" then return "dungeon_nonmythic" end
    if cat == "d_timewalking" then return "timewalking" end
    if cat == "r_mythic" then return "raid_mythic" end
    if cat == "r_heroic" then return "raid_heroic" end
    if cat == "r_normal" or cat == "r_lfr" then return "raid_normal_lfr" end
    if cat == "s_delve" then return "delve" end
    if not inInstance then return "open_world" end
    if _cachedIType == "scenario" then return "scenario" end
    return nil
end

-- Per-section gate. "In Combat" is an orthogonal state gate layered on top of
-- the location buckets; ignoreCombat skips it for sections that do not offer it.
function EABR.SectionShows(whereToShow, inInstance, ignoreCombat)
    if not ignoreCombat and whereToShow and whereToShow.in_combat == false and InCombat() then return false end
    local bucket = EABR.CurrentWhereBucket(inInstance)
    if not bucket then return true end
    if not whereToShow then return true end
    return whereToShow[bucket] ~= false
end

-- True when a custom entry filters on solo / party / raid and needs
-- GROUP_ROSTER_UPDATE refreshes.
function EABR.FvCustomConditionNeedsRoster(cond)
    return cond ~= nil and (cond.solo == false or cond.party == false or cond.raid == false)
end

-- Per-item gate layered on top of a Forever section's "Where to Show".
-- Absent fields remain enabled so existing entries keep identical behavior.
function EABR.FvCustomConditionMet(cond, inInstance)
    if not cond then return true end
    local inst = cond.instance
    if inst then
        if not inInstance then return false end
        if inst == "dungeon" and _cachedIType ~= "party" then return false end
        if inst == "raid" and _cachedIType ~= "raid" then return false end
    end
    if cond.solo == false or cond.party == false or cond.raid == false then
        if IsInRaid() then
            if cond.raid == false then return false end
        elseif IsInGroup() then
            if cond.party == false then return false end
        else
            if cond.solo == false then return false end
        end
    end
    return true
end

-- Rogue, Paladin, Shaman and Pets each keep their own "Where to Show" (and,
-- for the classes, reminder sound) in these consumables fields. A field that
-- is not set yet reads the old shared specials value, so a profile from
-- before the split behaves as it did until the section is edited.
EABR.SPECIALS = {
    ROGUE   = { where = "rogueWhereToShow",   sound = "rogueSound" },
    PALADIN = { where = "paladinWhereToShow", sound = "paladinSound" },
    SHAMAN  = { where = "shamanWhereToShow",  sound = "shamanSound" },
    PET     = { where = "petWhereToShow" },
}
function EABR.SpecialsWhere(co, field)
    local t = field and co[field]
    if type(t) == "table" then return t end
    return co.specialsWhereToShow
end
-- A section set to no sound stores "none" (not nil), so it never reads
-- through to the shared value; HandleAppearSounds skips "none".
function EABR.SpecialsSound(co, field)
    local snd = field and co[field]
    if snd == nil then snd = co.specialsSound end
    return snd
end

-- Bag/equip consumable call sites share the consumables section set; the key
-- arg is retained for call-site clarity.
function EABR.ConsumableShows(co, key, inInstance)
    return EABR.SectionShows(co.whereToShow, inInstance)
end

-- Global Display thresholds. "Show Below Pre-Key" is the Mythic 0 / keystone
-- lobby value so flasks and food are topped up before the key starts.
function EABR.GetShowUnderMinutes()
    if not (db and db.profile) then return 0 end
    local disp = db.profile.display or {}
    if (EABR.InMythicZeroDungeon() or InPreKeyDungeon()) and _dungeonPrePull then
        return disp.showUnderMPlus or 40
    end
    return disp.showUnder or 5
end

-- Thresholds apply everywhere except combat and active Mythic+ keys (there a
-- reminder means the buff is fully gone).
function EABR.ShowUnderThresholdApplies()
    if InCombat() or InMythicPlusKey() then return false end
    return true
end

function EABR.IsUnderDuration(duration, expirationTime, sectionKey)
    if not (db and db.profile and duration and expirationTime and sectionKey) then return false end
    if not EABR.ShowUnderThresholdApplies() then return false end
    local thresholdSeconds = EABR.GetShowUnderMinutes() * 60
    if thresholdSeconds > 0 and duration >= thresholdSeconds then
        local now = GetTime()
        if expirationTime - now < thresholdSeconds then
            return true
        end
        local refreshAt = expirationTime - thresholdSeconds
        if refreshAt > now and (not EABR._nextDurationRefreshTime or refreshAt < EABR._nextDurationRefreshTime) then
            EABR._nextDurationRefreshTime = refreshAt
        end
    end
    return false
end

-- Talent reminder zone data and query helpers live in EllesmereUIABR_TalentReminders.lua.

-------------------------------------------------------------------------------
--  Aura query helpers (secret-value safe, Midnight 12.0). NON_SECRET_SPELL_IDS: whitelisted IDs readable via GetPlayerAuraBySpellID even during combat lockdown.
-------------------------------------------------------------------------------
local NON_SECRET_SPELL_IDS = {
    -- Preservation Evoker
    [355941]=true, [363502]=true, [364343]=true, [366155]=true,
    [367364]=true, [373267]=true, [376788]=true,
    -- Augmentation Evoker. Blistering Scales (360827) is still secret under
    -- keystone restrictions (ShouldSpellAuraBeSecret), so a miss there is not
    -- authoritative; check EABR.IsRuntimeNonSecret before trusting one.
    [360827]=true, [395152]=true, [410089]=true, [410263]=true,
    [410686]=true, [413984]=true,
    -- Resto Druid
    [774]=true, [8936]=true, [33763]=true, [48438]=true, [155777]=true,
    -- Disc Priest
    [17]=true, [194384]=true, [1253593]=true,
    -- Holy Priest
    [139]=true, [41635]=true, [77489]=true,
    -- Mistweaver Monk
    [115175]=true, [119611]=true, [124682]=true, [450769]=true,
    -- Restoration Shaman
    [974]=true, [383648]=true, [61295]=true,
    -- Holy Paladin
    [53563]=true, [156322]=true, [156910]=true, [1244893]=true,
    -- Long-term Raid Buffs
    [1126]=true, [1459]=true, [6673]=true, [21562]=true, [369459]=true,
    [462854]=true, [474754]=true,
    -- Alternate buff IDs (talent variants that provide the same effect)
    [432661]=true, [432778]=true,
    -- Devotion Aura (465) is ContextuallySecret in Midnight 12.0; not whitelisted.
    -- Blessing of the Bronze Auras
    [381732]=true, [381741]=true, [381746]=true, [381748]=true,
    [381749]=true, [381750]=true, [381751]=true, [381752]=true,
    [381753]=true, [381754]=true, [381756]=true, [381757]=true,
    [381758]=true,
    -- Long-term Self Buffs (Paladin Rites)
    [433568]=true, [433583]=true,
    -- Rogue Poisons
    [2823]=true, [8679]=true, [3408]=true, [5761]=true,
    [315584]=true, [381637]=true, [381664]=true,
    -- Shaman Imbuements
    [319773]=true, [319778]=true, [382021]=true, [382022]=true,
    [457496]=true, [457481]=true, [462757]=true, [462742]=true,
    -- Resource-like Auras
    [205473]=true, [260286]=true,
    -- Cooldowns
    [8690]=true, [20608]=true,
    -- Midnight Flasks (PvE and PvP variants; non-secret in 12.0)
    [1235110]=true, [1235108]=true, [1235111]=true, [1235057]=true, [1239355]=true,
    [1235113]=true, [1235114]=true, [1235115]=true, [1235116]=true,
    -- Partnered Trinket (Emerald Coach's Whistle)
    [383798]=true, [389581]=true,
}

-- Main-chunk locals the EUI_AuraBuffReminders_*.lua files re-import by name.
-- dbSetters and the lists beside it: every file that reads one of these
-- keeps its own copy and adds a setter here; each place that assigns it
-- writes through the Set<Name> function built below, which runs them all.
-- broken: true while an EUI_AuraBuffReminders_*.lua file loads; a file that
-- fails leaves it set, and the files behind it return at their first lines.
local ns = select(2, ...)
EllesmereUI.NewInternals(ns, "_abrInternals", {
    _B = _B, AURA_SCAN_LIMIT = AURA_SCAN_LIMIT, CacheInstanceInfo = CacheInstanceInfo,
    CursorAttachActive = CursorAttachActive, DEFAULT_TEXT_COLOR = DEFAULT_TEXT_COLOR, EABR = EABR,
    EnsureGlowModeMigrated = EnsureGlowModeMigrated, GetPlayerClass = GetPlayerClass,
    GetSpecID = GetSpecID, GetTextAnchorPoints = GetTextAnchorPoints, InCombat = InCombat,
    InMythicPlusKey = InMythicPlusKey, InPvPInstance = InPvPInstance,
    InRealInstancedContent = InRealInstancedContent, isSecret = isSecret, Known = Known,
    MarkDungeonPullStarted = MarkDungeonPullStarted,
    NON_SECRET_SPELL_IDS = NON_SECRET_SPELL_IDS, ResolveFontPath = ResolveFontPath,
    ResolveGlowTint = ResolveGlowTint, SetABRFont = SetABRFont, ShortLabel = ShortLabel,
    SpellName = SpellName, Tex = Tex, texCache = texCache,
    dbSetters = { function(v) db = v end },
    inCombatSetters = { function(v) _eabrInCombat = v end },
    outlineSetters = { function(v) _cachedOutline = v end },
    huntersMarkSetters = {},
    panelOpenSetters = {},
    iconAnchorSetters = {},
    combatAnchorSetters = {},
    cursorAnchorSetters = {},
}, {
    SetDB = "dbSetters", SetInCombat = "inCombatSetters", SetCachedOutline = "outlineSetters",
    SetHuntersMarkNeeded = "huntersMarkSetters", SetPanelOpen = "panelOpenSetters",
    SetIconAnchor = "iconAnchorSetters", SetCombatAnchor = "combatAnchorSetters",
    SetCursorAnchor = "cursorAnchorSetters",
})
