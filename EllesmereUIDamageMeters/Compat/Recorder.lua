if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  Recorder.lua (3.3.5a)
--  The meter's own combat log evaluation: fights, Overall, damage, healing with
--  absorbs, interrupts, dispels and deaths. Compat\SkadaAdapter.lua serves it as
--  C_DamageMeter, which 3.3.5 does not have. Absorb table: ids after Skada's
--  Absorbs.lua (MIT), schools and amounts from the client's Spell.dbc.
--
--  set   = { id, name, boss, starttime, time, actors = {[name]}, enemies = {[name]} }
--  actor = { id, name, class, damage, heal, absorb, damaged, interrupt, dispel,
--            targets, <x>spells = {[key] = amount}, deaths }
--  key   = spell id, negative for DoT/HoT; "id..pet name" for a pet's spell;
--          the environment's word (FALLING) for its damage
-------------------------------------------------------------------------------
local _, ns = ...
local C = EUI_COMPAT
local band, max, min = bit.band, math.max, math.min
local GetTime = GetTime

local GROUP, PLAYER, FRIENDLY, MINE = 0x7, 0x400, 0x10, 0x1   -- combat log unit flags
local MAX_SETS = 20   -- as many as the segment menu lists
local LOG_LEN = 15    -- hits and heals in a death recap

local Rec = {}
ns.Recorder = Rec

local function NewSet() return { starttime = time(), time = 0, actors = {}, enemies = {} } end
-- Saved per character: { nextID, sets (oldest first), total, current }
local data = { nextID = 100, sets = {}, total = NewSet() }   -- IDs stay clear of the session types 0 and 1
local cur, t0, lastAct, graceEnd   -- the running fight, its GetTime start, last damage, earliest end
local logs = {}                    -- [player guid] = ring of the latest hits and heals

-------------------------------------------------------------------------------
--  Group and pet owners
-------------------------------------------------------------------------------
local PET_OF = { player = "pet" }
local PARTY, RAID = { "player" }, {}
for i = 1, 4 do PARTY[i + 1] = "party" .. i; PET_OF["party" .. i] = "partypet" .. i end
for i = 1, 40 do RAID[i] = "raid" .. i; PET_OF["raid" .. i] = "raidpet" .. i end

local function Group()
    local n = GetNumRaidMembers()
    if n > 0 then return RAID, n end
    return PARTY, GetNumPartyMembers() + 1
end

local ownerGUID, ownerName = {}, {}   -- by pet guid
local summoner = {}                   -- by pet name: guid of the latest summoner, for guardians without a summon event
local nameOf = {}                     -- by owner guid

local function SetOwner(pet, guid, name)
    ownerGUID[pet], ownerName[pet], nameOf[guid] = guid, name, name
end

local function LinkPet(unit)
    local pet = PET_OF[unit]
    local guid = pet and UnitGUID(pet)
    if not guid then return end
    local name, realm = UnitName(unit)
    if realm and realm ~= "" then name = name .. "-" .. realm end
    SetOwner(guid, UnitGUID(unit), name)
end

local function LinkPets()
    local units, n = Group()
    for i = 1, n do LinkPet(units[i]) end
end

-- Whose deed it is: guid, name and, for a pet, the pet's name.
-- shortcut: a stranger's guardian summoned out of sight stays its own row, read its tooltip's owner line if that shows up in raids
local function Resolve(guid, name, flags)
    if band(flags, PLAYER) ~= 0 then return guid, name end
    if not ownerGUID[guid] then
        if band(flags, MINE) ~= 0 then
            SetOwner(guid, UnitGUID("player"), (UnitName("player")))
        elseif summoner[name] then
            SetOwner(guid, summoner[name], nameOf[summoner[name]])
        else
            return guid, name
        end
    end
    return ownerGUID[guid], ownerName[guid], name
end

local petKeys = {}   -- [pet name][spell key] = "id..pet name"
local function PetKey(key, pet)
    if not pet then return key end
    local keys = petKeys[pet]
    if not keys then keys = {}; petKeys[pet] = keys end
    if not keys[key] then keys[key] = key .. ".." .. pet end
    return keys[key]
end

local function GroupInCombat()
    local units, n = Group()
    for i = 1, n do
        if UnitAffectingCombat(units[i]) or UnitAffectingCombat(PET_OF[units[i]]) then return true end
    end
end

-------------------------------------------------------------------------------
--  Fights
-------------------------------------------------------------------------------
local ScanShields
local ticker = _G.CreateFrame("Frame")
ticker:Hide()

function Rec.Current() return cur or data.sets[#data.sets] end
function Rec.Total() return data.total end
function Rec.Sets() return data.sets end
function Rec.Get(id)
    for _, set in ipairs(data.sets) do
        if set.id == id then return set end
    end
end
function Rec.Duration(set)
    if not set then return 0 end
    local live = cur and GetTime() - t0 or 0
    if set == cur then return live end
    return set.time + (set == data.total and live or 0)
end

local function Start()
    if cur then return end
    data.nextID = data.nextID + 1
    t0 = GetTime()
    lastAct, graceEnd = t0, t0 + 2
    cur = NewSet()
    cur.id, data.current = data.nextID, cur
    wipe(logs)
    LinkPets()
    ScanShields()
    ticker:Show()
    C.FireSynthetic("DAMAGE_METER_CURRENT_SESSION_UPDATED")
end

local function End()
    local set = cur
    if not set then return end
    set.time = max(1, lastAct - t0)
    cur, data.current = nil, nil
    ticker:Hide()
    data.total.time = data.total.time + set.time
    -- Nobody entered combat (a critter, a stray hit) or nothing happened: the last fight stays Current.
    if set.fought and next(set.actors) then
        if not set.boss then
            local most = 0
            for name, e in pairs(set.enemies) do
                if e.damaged > most then set.name, most = name, e.damaged end
            end
        end
        local sets = data.sets
        sets[#sets + 1] = set
        if #sets > MAX_SETS then
            -- the oldest trash goes before any boss
            local drop = 1
            for i = 1, #sets - 1 do
                if not sets[i].boss then drop = i; break end
            end
            table.remove(sets, drop)
        end
    end
    C.FireSynthetic("DAMAGE_METER_COMBAT_SESSION_UPDATED")
end

local wait = 0
ticker:SetScript("OnUpdate", function(_, dt)
    wait = wait - dt
    if wait > 0 then return end
    wait = 0.5
    if GroupInCombat() then
        cur.fought = true
    elseif GetTime() > graceEnd then
        End()
    end
end)

function Rec.Reset()
    data.sets, data.total = {}, NewSet()
    cur, data.current = nil, nil
    ticker:Hide()
    if GroupInCombat() then Start() end
end

-------------------------------------------------------------------------------
--  Recording (each amount goes to the running fight and to Overall)
-------------------------------------------------------------------------------
local function Actor(set, guid, name)
    local a = set.actors[name]
    if not a then
        a = { id = guid, name = name, class = select(2, GetPlayerInfoByGUID(guid)) }
        set.actors[name] = a
    end
    return a
end

local function Add(guid, name, total, list, key, amount)
    for i = 1, 2 do
        local a = Actor(i == 1 and cur or data.total, guid, name)
        a[total] = (a[total] or 0) + amount
        local l = a[list]
        if not l then l = {}; a[list] = l end
        l[key] = (l[key] or 0) + amount
    end
end

local function AddTarget(guid, name, enemyGUID, enemyName, amount)
    for i = 1, 2 do
        local set = i == 1 and cur or data.total
        local a = Actor(set, guid, name)
        local t = a.targets
        if not t then t = {}; a.targets = t end
        t[enemyName] = (t[enemyName] or 0) + amount
        local e = set.enemies[enemyName]
        if not e then
            e = { id = enemyGUID, name = enemyName, damaged = 0, sources = {},
                  class = select(2, GetPlayerInfoByGUID(enemyGUID)) }
            set.enemies[enemyName] = e
        end
        e.damaged = e.damaged + amount
        e.sources[name] = (e.sources[name] or 0) + amount
    end
end

local function Log(guid, name, key, amount, overkill)
    local log = logs[guid]
    if not log then log = { n = 0 }; logs[guid] = log end
    local slot = log.n % LOG_LEN + 1
    log.n = log.n + 1
    local e = log[slot]
    if not e then e = {}; log[slot] = e end
    e.id, e.amt, e.ovk, e.hp, e.time = key, amount, overkill, UnitHealth(name), GetTime()
end

local Absorb
-- key: a positive spell id may open a fight; a DoT tick or the environment may not
local function Damage(sG, sN, sF, dG, dN, dF, key, school, amount, overkill, absorbed)
    local src, dst = band(sF, GROUP) ~= 0, band(dF, GROUP) ~= 0
    if not (src or dst) or not dN then return end
    if not cur then
        if src == dst or type(key) ~= "number" or key < 0 or band(src and dF or sF, FRIENDLY) ~= 0 then return end
        Start()
    end
    if not cur.name then cur.name = src and not dst and dN or not src and sN or nil end
    amount = amount or 0
    if amount > 0 then
        lastAct = GetTime()
        if src and not dst then
            local guid, name, pet = Resolve(sG, sN, sF)
            Add(guid, name, "damage", "damagespells", PetKey(key, pet), amount)
            AddTarget(guid, name, dG, dN, amount)
        elseif dst and band(dF, PLAYER) ~= 0 then
            Add(dG, dN, "damaged", "damagedspells", key, amount)
            Log(dG, dN, key, -amount, overkill)
        end
    end
    if dst and absorbed and absorbed > 0 then Absorb(dG, school or 1, absorbed, amount > 0) end
end

local lastHeal = {}   -- [target guid][healer guid] = amount, for shields sized by the heal behind them
local function Heal(sG, sN, sF, dG, dN, dF, key, amount, over)
    if band(sF, GROUP) ~= 0 then
        local h = lastHeal[dG]
        if not h then h = {}; lastHeal[dG] = h end
        h[sG] = amount
    end
    amount = amount - (over or 0)
    if not cur or amount <= 0 then return end
    if band(sF, GROUP) ~= 0 then
        local guid, name, pet = Resolve(sG, sN, sF)
        Add(guid, name, "heal", "healspells", PetKey(key, pet), amount)
    end
    if band(dF, GROUP) ~= 0 and band(dF, PLAYER) ~= 0 then Log(dG, dN, key, amount) end
end

local function Count(total, list, sG, sN, sF, id)
    if not cur or band(sF, GROUP) == 0 then return end
    local guid, name, pet = Resolve(sG, sN, sF)
    Add(guid, name, total, list, PetKey(id, pet), 1)
end

local function Died(_, _, _, dG, dN, dF)
    if not cur or band(dF, GROUP) == 0 or band(dF, PLAYER) == 0 or UnitIsFeignDeath(dN) then return end
    local at = GetTime() - t0
    local death = { time = at, otime = data.total.time + at, hpm = UnitHealthMax(dN), log = {} }
    local log = logs[dG]
    if log then
        -- newest first
        for i = log.n, max(1, log.n - LOG_LEN + 1), -1 do death.log[#death.log + 1] = log[(i - 1) % LOG_LEN + 1] end
        logs[dG] = nil
    end
    for i = 1, 2 do
        local a = Actor(i == 1 and cur or data.total, dG, dN)
        if not a.deaths then a.deaths = {} end
        a.deaths[#a.deaths + 1] = death
    end
end

-------------------------------------------------------------------------------
--  Absorbs
--  The 3.3.5 combat log says how much was absorbed, not by which shield. So the
--  shields on each group member are followed (who cast them, what is left) and
--  used up in the server's order (AbsorbAuraOrderPred): wards, Sacred Shield, Fel
--  Blossom, Divine Aegis, Ice Barrier, Sacrifice, then the oldest, Mana Shield last.
--  shortcut: absorbs from talents without an aura (Ardent Defender, Will of the Necropolis, Cheat Death) count for no one, needs the group's talents
-------------------------------------------------------------------------------
local SHIELDS = {}   -- [spell id] = { rank, mask, dur, amount, id }
local function Shields(rank, mask, dur, spells)
    for id, amount in pairs(spells) do SHIELDS[id] = { rank = rank, mask = mask, dur = dur, amount = amount } end
end
local ALL, MAGIC, OTHER = 0x7F, 0x7E, 8
-- Twin Val'kyr essences: the encounter's own absorb, credited to nobody
Shields(0, 0x04, 86400, { [65686] = 1e6, [67222] = 1e6, [67223] = 1e6, [67224] = 1e6 })
Shields(0, 0x20, 86400, { [65684] = 1e6, [67176] = 1e6, [67177] = 1e6, [67178] = 1e6 })
-- Frost, Fire and Shadow Ward
Shields(1, 0x10, 30, { [6143] = 165, [8461] = 290, [8462] = 470, [10177] = 675, [28609] = 875, [32796] = 1125, [43012] = 5200 })
Shields(1, 0x04, 30, { [543] = 165, [8457] = 290, [8458] = 470, [10223] = 675, [10225] = 875, [27128] = 1125, [43010] = 5200 })
Shields(1, 0x20, 30, { [6229] = 290, [11739] = 470, [11740] = 675, [28610] = 875, [47890] = 2750, [47891] = 3300 })
Shields(2, ALL, 6, { [58597] = 4400 })    -- Sacred Shield
Shields(3, ALL, 15, { [28527] = 1000 })   -- Fel Blossom
Shields(4, ALL, 12, { [47753] = 10000 })  -- Divine Aegis
-- Ice Barrier, Sacrifice
Shields(5, ALL, 60, { [11426] = 438, [13031] = 549, [13032] = 678, [13033] = 818, [27134] = 925, [33405] = 1075, [43038] = 2800, [43039] = 6500 })
Shields(6, ALL, 30, { [7812] = 305, [19438] = 510, [19440] = 770, [19441] = 1095, [19442] = 1470, [19443] = 1905, [27273] = 2855, [47985] = 6750, [47986] = 8350 })
-- Power Word: Shield
Shields(OTHER, ALL, 30, { [17] = 44, [592] = 88, [600] = 158, [3747] = 234, [6065] = 301, [6066] = 381, [10898] = 721, [10899] = 898,
    [10900] = 1543, [10901] = 3643, [25217] = 5436, [25218] = 7175, [48065] = 9596, [48066] = 10000 })
Shields(9, ALL, 60, { [1463] = 120, [8494] = 210, [8495] = 300, [10191] = 390, [10192] = 480, [10193] = 570, [27131] = 715, [43019] = 1080, [43020] = 4500 })  -- Mana Shield
Shields(OTHER, MAGIC, 5, { [48707] = 10000 })    -- Anti-Magic Shell
Shields(OTHER, MAGIC, 30, { [50461] = 10000 })   -- Anti-Magic Zone
Shields(OTHER, 0x01, 10, { [62606] = 1600 })     -- Savage Defense
Shields(OTHER, ALL, 10, { [47788] = 10000, [71586] = 6400, [60218] = 4000 })   -- Guardian Spirit, Corroded Skeleton Key, Essence of Gossamer
Shields(OTHER, ALL, 15, { [64413] = 20000, [55277] = 1800, [10368] = 200, [37515] = 200, [55019] = 1100, [57350] = 1500 })   -- Val'anyr, Stoneclaw Totem, items
Shields(OTHER, ALL, 30, { [23506] = 1000, [27779] = 350, [28810] = 500, [29506] = 900, [31771] = 440, [39228] = 1150 })
Shields(OTHER, 0x01, 20, { [11657] = 70, [21956] = 500, [23991] = 550, [25746] = 435, [25747] = 344, [25750] = 151 })
Shields(OTHER, ALL, 86400, { [29674] = 1000, [29719] = 4000, [29701] = 4000, [17252] = 500 })
-- Protection potions, frozen runes, the null rune pendants
Shields(OTHER, 0x02, 300, { [7245] = 300, [17545] = 2600, [28538] = 3400 })
Shields(OTHER, 0x04, 3600, { [7233] = 1300, [17543] = 2600, [28511] = 3400, [53911] = 5100, [29432] = 2000, [30997] = 1800, [12561] = 400, [4057] = 500 })
Shields(OTHER, 0x08, 300, { [7254] = 1800, [17546] = 2600, [28513] = 3400, [53914] = 5100, [30999] = 1800 })
Shields(OTHER, 0x10, 300, { [7239] = 1800, [17544] = 2600, [28512] = 3400, [53913] = 5100, [30994] = 1800, [4077] = 600 })
Shields(OTHER, 0x20, 300, { [7242] = 900, [17548] = 2600, [28537] = 3400, [53915] = 5100, [31000] = 1800 })
Shields(OTHER, 0x40, 300, { [17549] = 2600, [28536] = 3400, [53910] = 5100, [31002] = 1800 })

-- Sized when they land, so what one absorbed says nothing about the next.
local SIZED = { [47753] = true, [64413] = true, [48707] = true, [50461] = true }
local active = {}    -- [target guid] = shields in the order they are used up
local learned = {}   -- [spell id][caster guid] = what that caster's shield took before it broke

local function Alive(s, now) return now < s.ends and (not s.gone or now - s.gone < 0.2) end
local function Before(a, b)
    if a.def.rank ~= b.def.rank then return a.def.rank < b.def.rank end
    return a.at < b.at
end

local function AddShield(id, sG, sN, sF, dG, dN)
    local def, now = SHIELDS[id], GetTime()
    local list = active[dG]
    if not list then list = {}; active[dG] = list end
    local s, left
    for i = #list, 1, -1 do
        local o = list[i]
        if not Alive(o, now) then
            table.remove(list, i)
        elseif o.id == id and o.guid == sG then
            s, left = o, o.left
        end
    end
    if not s then s = {}; list[#list + 1] = s end
    s.id, s.def, s.guid, s.name, s.flags = id, def, sG, sN, sF
    s.at, s.ends, s.gone, s.used = now, now + def.dur, nil, 0
    local heal = lastHeal[dG] and lastHeal[dG][sG]
    if id == 47753 and heal then       -- Divine Aegis: 30% of the crit, on top of what is left
        s.left = min(10000, (left or 0) + heal * 0.3)
    elseif id == 64413 and heal then   -- Val'anyr: 15% of the heal, likewise
        s.left = min(20000, (left or 0) + heal * 0.15)
    elseif id == 48707 then            -- Anti-Magic Shell: half of the health
        s.left = UnitHealthMax(dN) * 0.5
    else
        s.left = learned[id] and learned[id][sG] or def.amount
    end
    table.sort(list, Before)
end

local function Aura(sG, sN, sF, dG, dN, dF, id)
    if not SHIELDS[id] or not sN or band(dF, GROUP) == 0 then return end
    AddShield(id, sG, sN, sF, dG, dN)
end

local function AuraGone(sG, _, _, dG, _, _, id)
    local list = SHIELDS[id] and active[dG]
    if not list then return end
    for _, s in ipairs(list) do
        -- the log can put it before the hit that broke the shield: Alive keeps it for a moment
        if s.id == id and s.guid == sG and not s.gone then s.gone = GetTime() end
    end
end

-- Shields cast before a reload or out of the log's range.
function ScanShields()
    local units, n = Group()
    for i = 1, n do
        local unit, b = units[i], 1
        local guid = UnitGUID(unit)
        while guid do
            local name, _, _, _, _, _, _, caster, _, _, id = UnitBuff(unit, b)
            if not name then break end
            b = b + 1
            local by = SHIELDS[id] and caster and UnitGUID(caster)
            if by then
                local known
                for _, s in ipairs(active[guid] or {}) do known = known or s.id == id and s.guid == by end
                if not known then
                    AddShield(id, by, (UnitName(caster)), UnitIsPlayer(caster) and GROUP + PLAYER or GROUP, guid, UnitName(unit))
                end
            end
        end
    end
end

local usable = {}
function Absorb(dG, school, amount, leaked)
    local list = active[dG]
    if not list then return end
    local now, n = GetTime(), 0
    for _, s in ipairs(list) do
        if Alive(s, now) and band(s.def.mask, school) ~= 0 then n = n + 1; usable[n] = s end
    end
    for i = 1, n do
        local s = usable[i]
        local take = i == n and amount or min(s.left, amount)   -- the last one takes what the estimates missed
        if take > 0 then
            s.left, s.used, amount = max(0, s.left - take), s.used + take, amount - take
            if s.def.rank > 0 and band(s.flags, GROUP) ~= 0 then
                local guid, name = Resolve(s.guid, s.name, s.flags)
                Add(guid, name, "absorb", "absorbspells", s.id, take)
            end
        end
    end
    -- Damage came through a single shield: that was all it had.
    local s = usable[1]
    if n == 1 and leaked and not SIZED[s.id] then
        learned[s.id] = learned[s.id] or {}
        learned[s.id][s.guid] = s.used
    end
end

-------------------------------------------------------------------------------
--  Combat log
-------------------------------------------------------------------------------
local function SpellDamage(sG, sN, sF, dG, dN, dF, id, _, school, amount, overkill, _, _, _, absorbed)
    Damage(sG, sN, sF, dG, dN, dF, id, school, amount, overkill, absorbed)
end
local function SpellMissed(sG, sN, sF, dG, dN, dF, id, _, school, kind, amount)
    if kind == "ABSORB" then Damage(sG, sN, sF, dG, dN, dF, id, school, 0, 0, amount) end
end
local function Dispel(sG, sN, sF, _, _, _, id) Count("dispel", "dispelspells", sG, sN, sF, id) end

local ON = {
    SWING_DAMAGE = function(sG, sN, sF, dG, dN, dF, amount, overkill, school, _, _, absorbed)
        Damage(sG, sN, sF, dG, dN, dF, 6603, school, amount, overkill, absorbed)
    end,
    RANGE_DAMAGE = SpellDamage, SPELL_DAMAGE = SpellDamage, SPELL_BUILDING_DAMAGE = SpellDamage,
    DAMAGE_SHIELD = SpellDamage, DAMAGE_SPLIT = SpellDamage,
    SPELL_PERIODIC_DAMAGE = function(sG, sN, sF, dG, dN, dF, id, ...)
        SpellDamage(sG, sN, sF, dG, dN, dF, -id, ...)
    end,
    ENVIRONMENTAL_DAMAGE = function(sG, sN, sF, dG, dN, dF, kind, amount, overkill, school, _, _, absorbed)
        Damage(sG, sN, sF, dG, dN, dF, kind, school, amount, overkill, absorbed)
    end,
    SWING_MISSED = function(sG, sN, sF, dG, dN, dF, kind, amount)
        if kind == "ABSORB" then Damage(sG, sN, sF, dG, dN, dF, 6603, 1, 0, 0, amount) end
    end,
    RANGE_MISSED = SpellMissed, SPELL_MISSED = SpellMissed, DAMAGE_SHIELD_MISSED = SpellMissed,
    SPELL_PERIODIC_MISSED = function(sG, sN, sF, dG, dN, dF, id, ...)
        SpellMissed(sG, sN, sF, dG, dN, dF, -id, ...)
    end,
    SPELL_HEAL = function(sG, sN, sF, dG, dN, dF, id, _, _, amount, over)
        Heal(sG, sN, sF, dG, dN, dF, id, amount, over)
    end,
    SPELL_PERIODIC_HEAL = function(sG, sN, sF, dG, dN, dF, id, _, _, amount, over)
        Heal(sG, sN, sF, dG, dN, dF, -id, amount, over)
    end,
    SPELL_AURA_APPLIED = Aura, SPELL_AURA_REFRESH = Aura, SPELL_AURA_REMOVED = AuraGone,
    SPELL_INTERRUPT = function(sG, sN, sF, _, _, _, id) Count("interrupt", "interruptspells", sG, sN, sF, id) end,
    SPELL_DISPEL = Dispel, SPELL_STOLEN = Dispel,
    SPELL_SUMMON = function(sG, sN, sF, dG, dN)
        if band(sF, GROUP) == 0 or not sN or not dN then return end
        local guid, name = Resolve(sG, sN, sF)   -- a totem's elemental belongs to the shaman
        SetOwner(dG, guid, name)
        summoner[dN] = guid
    end,
    UNIT_DIED = Died,
}

-- The client's own CreateFrame: the raw event arguments, without the retail-shaped copy per event.
local f = _G.CreateFrame("Frame")
f:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
f:RegisterEvent("PLAYER_REGEN_DISABLED")
f:RegisterEvent("UNIT_PET")
f:RegisterEvent("UNIT_ENTERED_VEHICLE")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("PARTY_MEMBERS_CHANGED")
f:RegisterEvent("RAID_ROSTER_UPDATE")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGOUT")
f:SetScript("OnEvent", function(_, event, a1, sub, ...)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        local on = ON[sub]
        if on then on(...) end
    elseif event == "PLAYER_REGEN_DISABLED" then
        Start()
        cur.fought = true
    elseif event == "UNIT_PET" or event == "UNIT_ENTERED_VEHICLE" then
        LinkPet(a1)
    elseif event == "ADDON_LOADED" then
        if a1 ~= "EllesmereUIDamageMeters" then return end
        f:UnregisterEvent("ADDON_LOADED")
        local sv = EllesmereUIDamageMetersData
        if type(sv) == "table" and sv.sets and sv.total then data = sv end
        EllesmereUIDamageMetersData = data
        cur = data.current
        if cur then   -- a reload during the fight: go on; it ends by itself if the fight is over
            t0 = GetTime() - cur.time
            lastAct, graceEnd = GetTime(), GetTime() + 5
            ticker:Show()
        end
    elseif event == "PLAYER_LOGOUT" then
        if cur then cur.time = GetTime() - t0 end
    else
        LinkPets()
    end
end)

-- A pull out of trash gets its own segment.
local boss = CreateFrame("Frame")
boss:RegisterEvent("ENCOUNTER_START")
boss:SetScript("OnEvent", function(_, _, _, name)
    if cur and GetTime() - t0 > 5 then End() end
    Start()
    cur.name, cur.boss = name, true
end)
