-- Global environment of the 3.3.5a client for the headless harness.
-- Lua 5.1 base library as the client ships it, the client's string/table/
-- math aliases, the bit library, then every C function the client registers
-- in game (api335.json "globals"): hand-written where addons depend on the
-- result, a neutral stub (returns nothing) otherwise. Anything not registered
-- by the client stays nil, so calling it fails as in game.
local H = ...
local G = H.G
local cfg = H.config

-- Lua base, exactly as Engine/Source/lua-5.1 opens it -------------------------------
-- lbaselib (without print/dofile/loadfile/require), string, table, math, bit.
-- The host runtime is dedicated to the harness, so its library tables are
-- trimmed in place to the client's set (the string metatable shares them).
local KEEP = {
    base = { "assert", "collectgarbage", "error", "gcinfo", "getfenv", "getmetatable", "loadstring",
        "next", "pcall", "rawequal", "rawget", "rawset", "select", "setfenv", "setmetatable",
        "tonumber", "tostring", "type", "unpack", "xpcall", "ipairs", "pairs", "newproxy", "coroutine",
        "string", "table", "math" },
    string = { "byte", "char", "dump", "find", "format", "gfind", "gmatch", "gsub", "len", "lower",
        "match", "rep", "reverse", "sub", "upper" },
    table = { "concat", "foreach", "foreachi", "getn", "maxn", "insert", "remove", "removemulti",
        "setn", "sort", "wipe" },
    math = { "abs", "acos", "asin", "atan2", "atan", "ceil", "cosh", "cos", "deg", "exp", "floor",
        "fmod", "frexp", "ldexp", "log10", "log", "max", "min", "modf", "pow", "rad", "random", "sinh",
        "sin", "sqrt", "tanh", "tan", "pi", "huge", "mod" },
}
-- client-only additions (ltablib.c / lmathlib.c of the client)
table.wipe = table.wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
table.removemulti = table.removemulti or function(t, pos, n)
    n = n or 1
    for _ = 1, n do table.remove(t, pos) end
end
math.mod = math.mod or math.fmod
-- lstrlib.c str_format of the client: positional "%2$s" and "%F" items.
do
    local format = string.format
    local NUM = { c = true, d = true, i = true, o = true, u = true, x = true, X = true, e = true, E = true, f = true, g = true, G = true, F = true }
    local function clientFormat(fmt, ...)
        if type(fmt) == "string" and not fmt:find("%d%$") and not fmt:find("F", 1, true) then
            return format(fmt, ...)
        end
        if type(fmt) == "number" then fmt = tostring(fmt) end
        if type(fmt) ~= "string" then error("bad argument #1 to 'format' (string expected, got " .. type(fmt) .. ")", 2) end
        local n, args = select("#", ...), { ... }
        local out, i, len, arg = {}, 1, #fmt, 1
        while i <= len do
            local j = fmt:find("%", i, true)
            if not j then out[#out + 1] = fmt:sub(i); break end
            out[#out + 1] = fmt:sub(i, j - 1)
            if fmt:sub(j + 1, j + 1) == "%" then
                out[#out + 1] = "%"; i = j + 2
            else
                local p = j + 1
                local d1, d2, d3 = fmt:sub(p, p), fmt:sub(p + 1, p + 1), fmt:sub(p + 2, p + 2)
                if d1:match("%d") then
                    if d2 == "$" then arg = tonumber(d1); p = p + 2
                    elseif d2:match("%d") and d3 == "$" then arg = tonumber(d1 .. d2); p = p + 3 end
                end
                arg = arg + 1
                local spec = fmt:match("^[-+ #0]*%d*%.?%d*", p)
                local opt = fmt:sub(p + #spec, p + #spec)
                local v, vt = args[arg - 1], (arg - 1 > n) and "no value" or type(args[arg - 1])
                if NUM[opt] then
                    if tonumber(v) == nil then error(("bad argument #%d to 'format' (number expected, got %s)"):format(arg, vt), 2) end
                    out[#out + 1] = format("%" .. spec .. (opt == "F" and "f" or opt), tonumber(v))
                elseif opt == "s" then
                    if type(v) ~= "string" and type(v) ~= "number" then error(("bad argument #%d to 'format' (string expected, got %s)"):format(arg, vt), 2) end
                    out[#out + 1] = format("%" .. spec .. "s", v)
                elseif opt == "q" then
                    out[#out + 1] = format("%q", v)
                else
                    error("invalid option in `format'", 2)
                end
                i = p + #spec + 1
            end
        end
        return table.concat(out)
    end
    string.format = clientFormat
end
local function trim(lib, names)
    local keep = {}
    for _, n in ipairs(names) do keep[n] = true end
    for k in pairs(lib) do if not keep[k] then lib[k] = nil end end
end
H.hostlib = { os = os, debug = debug, io = io, print = print }  -- for the engine only
trim(string, KEEP.string); trim(table, KEEP.table); trim(math, KEEP.math)
for _, k in ipairs(KEEP.base) do G[k] = _G[k] end
G._G = G
G._VERSION = _VERSION

-- bit (lbitlib.c: bnot band bor bxor lshift rshift arshift mod)
local function tobit(x) x = math.floor(tonumber(x) or 0) % 4294967296; if x >= 2147483648 then x = x - 4294967296 end return x end
local function u(x) return math.floor(tonumber(x) or 0) % 4294967296 end
local function bitop(a, b, f)
    a, b = u(a), u(b)
    local r, p = 0, 1
    for _ = 1, 32 do
        local ra, rb = a % 2, b % 2
        if f(ra, rb) then r = r + p end
        a, b, p = (a - ra) / 2, (b - rb) / 2, p * 2
    end
    return tobit(r)
end
G.bit = {}
local function variadic(f)
    return function(a, ...)
        local r = tobit(a)
        for i = 1, select("#", ...) do r = bitop(r, (select(i, ...)), f) end
        return r
    end
end
G.bit.band = variadic(function(x, y) return x == 1 and y == 1 end)
G.bit.bor = variadic(function(x, y) return x == 1 or y == 1 end)
G.bit.bxor = variadic(function(x, y) return x ~= y end)
G.bit.bnot = function(a) return tobit(4294967295 - u(a)) end
G.bit.lshift = function(a, n) return tobit(u(a) * 2 ^ (n % 32)) end
G.bit.rshift = function(a, n) return tobit(math.floor(u(a) / 2 ^ (n % 32))) end
G.bit.arshift = function(a, n) return tobit(math.floor(tobit(a) / 2 ^ (n % 32))) end
G.bit.mod = function(a, b) return tobit(math.fmod(tobit(a), tobit(b))) end

-- s_extraFuncs (FrameScript.cpp) and other C functions the Lua layer needs --------
local os_ = H.hostlib.os
function G.strtrim(str, chars)
    chars = chars and ("[" .. chars:gsub("[%]%^%-%%]", "%%%0") .. "]") or "[ \t\r\n]"
    return (str:gsub("^" .. chars .. "+", ""):gsub(chars .. "+$", ""))
end
function G.strsplit(sep, str, limit)
    if type(sep) ~= "string" or type(str) ~= "string" then error("Usage: strsplit(\"separator\", \"string\")", 2) end
    local set = "[" .. sep:gsub("[%]%^%-%%]", "%%%0") .. "]"
    local out, pos = {}, 1
    while true do
        if limit and #out + 1 >= limit then out[#out + 1] = str:sub(pos); break end
        local a = str:find(set, pos)
        if not a then out[#out + 1] = str:sub(pos); break end
        out[#out + 1] = str:sub(pos, a - 1)
        pos = a + 1
    end
    return unpack(out)
end
function G.strjoin(sep, ...) return table.concat({ ... }, sep) end
function G.strconcat(...) return table.concat({ ... }) end
function G.strreplace(s, a, b) return (s:gsub(a:gsub("%p", "%%%0"), (b:gsub("%%", "%%%%")))) end
function G.strlenutf8(s) local _, n = s:gsub("[^\128-\191]", ""); return n end
function G.getglobal(k) return G[k] end
function G.setglobal(k, v) G[k] = v end
-- No taint model: execution counts as secure (FrameXML gates frame handles and
-- restricted environments on it; out of combat they work for addons in game).
function G.issecure() return 1 end
-- Only frames: a global or parent key holding a frame Blizzard's code made reads
-- secure (WSkin.IsForeignFrame tells Blizzard's frames from addons' by it).
function G.issecurevariable(t, k)
    if k == nil then t, k = G, t end
    local v = type(t) == "table" and rawget(t, k)
    local st = v and H.state[v]
    if st and st.blizzard then return 1 end
    return nil, "harness"
end
function G.forceinsecure() end
function G.scrub(...) return ... end
function G.securecall(fn, ...) if type(fn) == "string" then fn = G[fn] end return H.call(fn, ...) end
-- FrameScript_Scripts.cpp Script_hooksecurefunc
function G.hooksecurefunc(tbl, name, fn)
    if type(tbl) ~= "table" then tbl, name, fn = G, tbl, name end
    if (type(name) ~= "string" and type(name) ~= "number") or type(fn) ~= "function" then
        error("Usage: hooksecurefunc([table,] \"function\", hookfunc)", 2)
    end
    local orig = tbl[name]
    if type(orig) ~= "function" then error("hooksecurefunc(): " .. tostring(name) .. " is not a function", 2) end
    rawset(tbl, name, function(...)
        local r = { n = select("#", ...), orig(...) }
        fn(...)
        return unpack(r, 1, r.n)
    end)
end
-- debugstack: client format "Interface\AddOns\X\f.lua:12: in function `name'"
function G.debugstack(start, top, bottom)
    local tb = H.hostlib.debug.traceback("", (start or 1) + 1)
    local lines = {}
    for line in tb:gmatch("[^\n]+") do
        if not line:match("^stack traceback") then lines[#lines + 1] = (line:gsub("^%s+", "")) end
    end
    local n = (top or 12) + (bottom or 10)
    local out = {}
    for i = 1, math.min(#lines, n) do out[i] = lines[i] end
    return table.concat(out, "\n") .. "\n"
end
function G.debuglocals() return "" end
function G.geterrorhandler() return H.errorHandler end   -- the recording dispatcher (sim.lua)
function G.seterrorhandler(fn)
    if type(fn) ~= "function" then error("Usage: seterrorhandler(errfunc)", 2) end
    H.userErrorHandler = fn
end
function G.debugprofilestop() return os_.clock() * 1000 end
function G.debugprofilestart() end
function G.date(...) return os_.date(...) end
function G.time(...) return os_.time(...) end
function G.difftime(...) return os_.difftime(...) end
function G.GetTime() return H.now end
function G.GetFramerate() return 60 end

-- compat.lua, verbatim from FrameScript.cpp (aliases tinsert, strfind, sin ...)
do
    local f = assert(loadstring(H.api.compatLua, "=compat.lua"))
    setfenv(f, G)
    f()
end

-- getfenv(0) / getfenv(level) must see the game globals, not the host's.
do
    local getfenv_, setfenv_, hostG = getfenv, setfenv, _G
    G.getfenv = function(f)
        if f == nil then f = 1 end
        if f == 0 then return G end
        local e = getfenv_(type(f) == "number" and f + 1 or f)
        if e == hostG then return G end
        return e
    end
    G.setfenv = function(f, t)
        if f == 0 then return end
        return setfenv_(type(f) == "number" and f + 1 or f, t)
    end
end

-- Everything above is the client's Lua layer; remember it before the C API.
local BASE = {}
for k in pairs(G) do BASE[k] = true end

-- A stub returns what the client returns for "nothing there": 0 for counts,
-- nil otherwise. Override any stub in H.config.stubs = { Name = function ... }.
function H.stubFor(name)
    if name:match("^GetNum") or name:match("Count$") or name:match("^GetMax") then
        return function() return 0 end
    end
    return function() end
end

-- C functions: neutral stubs for every registered name -------------------------------
local STUBBED = {}
for _, name in ipairs(H.api.globals) do
    if G[name] == nil then
        G[name] = H.stubFor(name)
        STUBBED[name] = true
    end
end
H.stubbed = STUBBED

-- Hand-written C functions ------------------------------------------------------------
local P = cfg.player or {}
local player = {
    name = P.name or "Tester", class = P.class or "Warrior", classFile = P.classFile or "WARRIOR",
    classId = P.classId or 1, race = P.race or "Orc", raceFile = P.raceFile or "Orc",
    level = P.level or 80, realm = P.realm or "TestRealm", faction = P.faction or "Horde",
    guid = "0x0000000000000001",
}
H.player = player
-- Units: H.units[token] = { name=, class=, classFile=, level=, health=, healthMax=,
-- power=, powerMax=, powerType=, isPlayer=, reaction=, canAttack=, dead=,
-- classification=, cast=, channel= } (scenario: cfg.units, or set H.units.target
-- at run time and fire PLAYER_TARGET_CHANGED). cast/channel = { name=, icon=,
-- duration=, elapsed=, castID=, notInterruptible=, tradeskill= } (seconds,
-- relative to the moment it is set). "player" is built from cfg.player.
H.units = cfg.units or {}
local playerUnit = H.units.player or {}
H.units.player = playerUnit
for k, v in pairs({ name = player.name, realm = player.realm, class = player.class, classFile = player.classFile,
    classId = player.classId, race = player.race, raceFile = player.raceFile, level = player.level,
    guid = player.guid, faction = player.faction, isPlayer = true, reaction = 5 }) do
    if playerUnit[k] == nil then playerUnit[k] = v end
end
local function unitOf(u)
    if type(u) ~= "string" then return nil end
    local t = u:lower()
    if t == "playertarget" then t = "target" end
    local x = H.units[t]
    if x then return x end
    for _, v in pairs(H.units) do if v.name == u then return v end end
end
local function isPlayer(u) return unitOf(u) == playerUnit end
local function unitExists(u) return unitOf(u) ~= nil end
H.unitOf = unitOf
function G.CreateFrame(t, name, parent, template)
    if type(t) ~= "string" then error("Usage: CreateFrame(\"frameType\" [, \"name\"] [, parent] [, \"template\"])", 2) end
    local canon
    for k in pairs(H.FRAME_TYPES) do if k:lower() == t:lower() then canon = k end end
    if not canon then error("CreateFrame: Unknown frame type '" .. t .. "'", 2) end
    H.checkTemplates("CreateFrame", template)
    local f = H.newWidget(canon, name, parent)
    if template then H.applyTemplate(f, template) end
    H.fire(f, "OnLoad")
    return f
end
function G.CreateFont(name)
    local f = H.newWidget("Font", name)
    return f
end
function G.GetBuildInfo() return "3.3.5", "12340", "Jun 24 2010", 30300 end
function G.GetLocale() return cfg.locale or "enUS" end
function G.GetRealmName() return player.realm end
local POWER_TOKENS = { [0] = "MANA", "RAGE", "FOCUS", "ENERGY", "HAPPINESS", "RUNES", "RUNIC_POWER" }
local function uf(u, k, dflt)
    local x = unitOf(u)
    if not x then return nil end
    local v = x[k]
    if v == nil then return dflt end
    return v
end
function G.UnitName(u) local x = unitOf(u); if x then return x.name or "Unknown", x.server end end
function G.UnitClass(u) local x = unitOf(u); if x then return x.class or "Warrior", x.classFile or "WARRIOR", x.classId or 1 end end
function G.UnitClassBase(u) local x = unitOf(u); if x then return x.classFile or "WARRIOR", x.classId or 1 end end
function G.UnitRace(u) local x = unitOf(u); if x and x.isPlayer then return x.race or "Orc", x.raceFile or "Orc" end end
function G.UnitLevel(u) return uf(u, "level", 80) or 0 end
function G.UnitGUID(u)
    local x = unitOf(u)
    if not x then return nil end
    if not x.guid then
        H._guidSeq = (H._guidSeq or 1) + 1
        x.guid = ("0x%016X"):format(x.isPlayer and H._guidSeq or (0xF130000000000000 + H._guidSeq))
    end
    return x.guid
end
function G.UnitExists(u) return unitExists(u) and 1 or nil end
function G.UnitIsUnit(a, b) local x = unitOf(a); return (x and x == unitOf(b)) and 1 or nil end
function G.UnitFactionGroup(u) local f = uf(u, "faction", player.faction); if f then return f, f end end
function G.UnitHealth(u) if uf(u, "dead") then return 0 end return uf(u, "health", 10000) or 0 end
function G.UnitHealthMax(u) return uf(u, "healthMax", 10000) or 0 end
function G.UnitPowerType(u)
    if not unitExists(u) then return 0, "MANA" end
    local t = uf(u, "powerType", 1)
    return t, POWER_TOKENS[t] or "MANA"
end
function G.UnitPower(u, t)
    if t and t ~= uf(u, "powerType", 1) then return 0 end
    return uf(u, "power", 100) or 0
end
function G.UnitPowerMax(u, t)
    if t and t ~= uf(u, "powerType", 1) then return 0 end
    return uf(u, "powerMax", 100) or 0
end
function G.UnitMana(u) return G.UnitPower(u) end
function G.UnitManaMax(u) return G.UnitPowerMax(u) end
function G.UnitIsDeadOrGhost(u) return uf(u, "dead") and 1 or nil end
function G.UnitIsDead(u) return uf(u, "dead") and 1 or nil end
function G.UnitIsGhost(u) return nil end
function G.UnitIsConnected(u) return unitExists(u) and 1 or nil end
function G.UnitIsVisible(u) return unitExists(u) and 1 or nil end
function G.UnitAffectingCombat(u) return uf(u, "combat") and 1 or nil end
function G.UnitSex(u) return uf(u, "sex", 2) end
function G.UnitIsPlayer(u) return uf(u, "isPlayer") and 1 or nil end
function G.UnitPlayerControlled(u) return (uf(u, "isPlayer") or uf(u, "controlled")) and 1 or nil end
function G.UnitReaction(a, b)
    local x = isPlayer(a) and unitOf(b) or unitOf(a)
    return x and (x.reaction or 5) or nil
end
function G.UnitCanAttack(a, b)
    local x = isPlayer(a) and unitOf(b) or unitOf(a)
    return (x and x.canAttack) and 1 or nil
end
function G.UnitCanAssist(a, b)
    local x = isPlayer(a) and unitOf(b) or unitOf(a)
    return (x and not x.canAttack) and 1 or nil
end
function G.UnitIsEnemy(a, b) return G.UnitCanAttack(a, b) end
function G.UnitIsFriend(a, b) return G.UnitCanAssist(a, b) end
function G.UnitClassification(u) return uf(u, "classification", "normal") end
function G.UnitCreatureType(u) return uf(u, "creatureType", uf(u, "isPlayer") and "Humanoid" or "Beast") end
function G.UnitIsTapped(u) return nil end
function G.UnitIsTappedByPlayer(u) return nil end
-- Casts: name, rank, text, icon, startMS, endMS, isTradeSkill, castID, notInterruptible
-- (channel: no castID). The clock starts when the scenario sets the cast.
local function castTimes(c)
    if not c._start then c._start = H.now - (c.elapsed or 0) end
    local d = c.duration or 2
    if H.now > c._start + d then return nil end
    return c._start * 1000, (c._start + d) * 1000
end
function G.UnitCastingInfo(u)
    local c = uf(u, "cast")
    if not c then return nil end
    local s0, e0 = castTimes(c)
    if not s0 then return nil end
    return c.name, c.rank or "", c.text or c.name, c.icon or "Interface\\Icons\\Spell_Shadow_ShadowBolt",
        s0, e0, c.tradeskill and 1 or nil, c.castID or 1, c.notInterruptible and 1 or nil
end
function G.UnitChannelInfo(u)
    local c = uf(u, "channel")
    if not c then return nil end
    local s0, e0 = castTimes(c)
    if not s0 then return nil end
    return c.name, c.rank or "", c.text or "Channeling", c.icon or "Interface\\Icons\\Spell_Shadow_DrainLife",
        s0, e0, c.tradeskill and 1 or nil, c.notInterruptible and 1 or nil
end
-- Auras: H.auras[unit] = { { name=, icon=, count=, debuffType=, duration=, remaining=,
-- caster=, spellId=, harmful=, stealable=, rank= }, ... } (scenario: cfg.auras).
-- Returns as ScriptEvents_Scripts.cpp PushUnitAura: name, rank, icon, count,
-- debuffType, duration, expirationTime, unitCaster, isStealable, shouldConsolidate, spellId.
H.auras = cfg.auras or {}
local auraEpoch = H.now
local function auraUsage(fn) error("Usage: " .. fn .. "(\"unit\", [index] or [\"name\", \"rank\"][, \"filter\"])", 3) end
local function findAura(fn, unit, a, b, c, forceHarmful)
    if type(unit) ~= "string" then auraUsage(fn) end
    local byName = type(a) == "string"
    if not byName and tonumber(a) == nil then auraUsage(fn) end
    local filter = (byName and c or b) or ""
    if type(filter) ~= "string" then filter = "" end
    filter = filter:upper()
    local harmful = forceHarmful
    if harmful == nil then harmful = filter:find("HARMFUL") ~= nil end
    local mine = filter:find("PLAYER") ~= nil
    local n = 0
    for _, x in ipairs(H.auras[unit] or {}) do
        if (x.harmful and true or false) == harmful and (not mine or x.caster == "player") then
            n = n + 1
            if (byName and x.name == a and (b == nil or b == (x.rank or ""))) or (not byName and n == tonumber(a)) then
                local exp = (x.duration or 0) > 0 and (auraEpoch + (x.remaining or x.duration)) or 0
                return x.name, x.rank or "", x.icon or "Interface\\Icons\\INV_Misc_QuestionMark", x.count or 0,
                    x.debuffType, x.duration or 0, exp, x.caster, x.stealable and 1 or nil, nil, x.spellId
            end
        end
    end
end
function G.UnitAura(u, a, b, c) return findAura("UnitAura", u, a, b, c) end
function G.UnitBuff(u, a, b, c) return findAura("UnitBuff", u, a, b, c, false) end
function G.UnitDebuff(u, a, b, c) return findAura("UnitDebuff", u, a, b, c, true) end
function G.InCombatLockdown() return nil end
function G.IsLoggedIn() return H.loggedIn and 1 or nil end
-- Groups: H.units.party1..N form a party, H.units.raid1..N a raid (numbered
-- without gaps, the player among the raid entries). Member fields: leader,
-- rank (0/1/2), subgroup, role ("MAINTANK"/"MAINASSIST"), assignedRole, readyCheck
-- ("ready"/"notready"/"waiting"), outOfRange. Change them at run time, then
-- fire PARTY_MEMBERS_CHANGED / RAID_ROSTER_UPDATE.
local function countSeq(prefix, max)
    local n = 0
    while n < max and H.units[prefix .. (n + 1)] do n = n + 1 end
    return n
end
local function raidIndexOf(u)
    local x = unitOf(u)
    if not x then return nil end
    for i = 1, countSeq("raid", 40) do if H.units["raid" .. i] == x then return i end end
end
local function partyHas(u)
    local x = unitOf(u)
    if not x then return false end
    local n = countSeq("party", 4)
    if x == playerUnit then return n > 0 end
    for i = 1, n do if H.units["party" .. i] == x then return true end end
    return false
end
function G.GetNumRaidMembers() return countSeq("raid", 40) end
function G.GetNumPartyMembers() return countSeq("party", 4) end
function G.GetRealNumRaidMembers() return G.GetNumRaidMembers() end
function G.GetRealNumPartyMembers() return G.GetNumPartyMembers() end
function G.GetRaidRosterInfo(i)
    local x = H.units["raid" .. tostring(i)]
    if not x then return nil end
    return x.name or "Unknown", x.rank or 0, x.subgroup or math.ceil(i / 5), x.level or 80,
        x.class or "Warrior", x.classFile or "WARRIOR", "Orgrimmar", (not x.offline) and 1 or nil,
        x.dead and 1 or nil, x.role, x.masterLooter and 1 or nil
end
function G.UnitInRaid(u) local i = raidIndexOf(u); return i and (i - 1) or nil end
function G.UnitInParty(u) return partyHas(u) and 1 or nil end
function G.UnitPlayerOrPetInRaid(u) return G.UnitInRaid(u) and 1 or nil end
function G.UnitPlayerOrPetInParty(u) return G.UnitInParty(u) end
function G.GetPartyLeaderIndex()
    for i = 1, countSeq("party", 4) do if H.units["party" .. i].leader then return i end end
    return 0
end
function G.IsPartyLeader() return (playerUnit.leader and G.GetNumPartyMembers() > 0) and 1 or nil end
function G.UnitIsPartyLeader(u) return uf(u, "leader") and 1 or nil end
function G.IsRaidLeader() return ((playerUnit.rank or 0) == 2 and G.GetNumRaidMembers() > 0) and 1 or nil end
function G.IsRaidOfficer() return ((playerUnit.rank or 0) >= 1 and G.GetNumRaidMembers() > 0) and 1 or nil end
function G.UnitIsRaidOfficer(u) return (uf(u, "rank", 0) or 0) >= 1 and 1 or nil end
function G.GetReadyCheckStatus(u) return uf(u, "readyCheck") end
-- Dungeon finder role (unit field assignedRole = "TANK"/"HEALER"/"DAMAGER"):
-- three booleans on 3.3.5.
function G.UnitGroupRolesAssigned(u)
    local r = uf(u, "assignedRole")
    return r == "TANK", r == "HEALER", r == "DAMAGER"
end
function G.GetLootMethod() return "group", nil, nil end
function G.GetLootThreshold() return 2 end
function G.GetSummonFriendCooldown() return 0, 0 end
-- One return (decomp): 1 within 40 yd for a raid/party member or pet, else nil.
function G.UnitInRange(u)
    if not (G.UnitPlayerOrPetInRaid(u) or G.UnitPlayerOrPetInParty(u)) then return nil end
    return (not uf(u, "outOfRange")) and 1 or nil
end
function G.IsInInstance() return nil, "none" end
function G.GetInstanceInfo() return "Durotar", "none", 0, "", 5, 0, false, 1 end
function G.GetZoneText() return "Orgrimmar" end
function G.GetRealZoneText() return "Orgrimmar" end
function G.GetSubZoneText() return "" end
function G.GetMinimapZoneText() return "Orgrimmar" end
function G.GetZonePVPInfo() return "sanctuary" end
function G.GetPlayerMapPosition() return 0.5, 0.5 end
function G.GetCurrentMapAreaID() return 321 end
-- Radians, 0 = north, counter-clockwise (client: always a number); a scenario may set H.facing
function G.GetPlayerFacing() return H.facing or 0 end
function G.GetMoney() return 123456 end
-- No copper on the cursor or in a trade window (client: always a number).
function G.GetCursorMoney() return 0 end
function G.GetPlayerTradeMoney() return 0 end
function G.GetGameTime() return 12, 0 end
-- No currencies (token list) and the daily reset an hour away.
-- function G.GetCurrencyListSize() return 0 end
-- A short token list: one header, two currencies (name, isHeader, isExpanded,
-- isUnused, isWatched, count, extraCurrencyType, icon, itemID).
local CURRENCIES = {
    { "Dungeon and Raid", true, true, false, false, 0, 0, nil, nil },
    { "Emblem of Frost", false, false, false, false, 42, 0, "Interface\Icons\INV_Misc_Frostemblem_01", 49426 },
    { "Emblem of Triumph", false, false, false, true, 7, 0, "Interface\Icons\spell_holy_summonchampion", 47241 },
}
function G.GetCurrencyListSize() return #CURRENCIES end
function G.GetCurrencyListInfo(i)
    local c = CURRENCIES[i]
    if not c then return nil end
    return unpack(c, 1, 9)
end
function G.ExpandCurrencyList() end
function G.SetCurrencyUnused() end
function G.SetCurrencyBackpack() end
-- A reputation list: header, sub-header with rep, child, plain faction
-- (name, description, standingID, barMin, barMax, barValue, atWarWith,
-- canToggleAtWar, isHeader, isCollapsed, hasRep, isWatched, isChild).
local FACTIONS = {
    { "Wrath of the Lich King", "", 4, 0, 3000, 0, nil, nil, 1, nil, nil, nil, nil },
    { "Alliance Vanguard", "", 6, 9000, 21000, 15000, nil, nil, 1, nil, 1, nil, 1 },
    { "Valiance Expedition", "", 5, 3000, 9000, 4500, nil, nil, nil, nil, nil, nil, 1 },
    { "Argent Crusade", "", 8, 42000, 42999, 42999, nil, nil, nil, nil, nil, nil, nil },
}
function G.GetNumFactions() return #FACTIONS end
function G.GetFactionInfo(i)
    local f = FACTIONS[i]
    if not f then return nil end
    return unpack(f, 1, 13)
end
function G.GetSelectedFaction() return 0 end
function G.SetSelectedFaction() end
function G.IsFactionInactive() return nil end
function G.ExpandFactionHeader() end
function G.CollapseFactionHeader() end
-- Skills: header, profession, header, weapon skill (name, header, isExpanded,
-- skillRank, numTempPoints, skillModifier, skillMaxRank, isAbandonable,
-- stepCost, rankCost, minLevel, skillCostType, skillDescription).
local SKILLS = {
    { "Professions", 1, 1, 0, 0, 0, 0, nil, nil, nil, 0, 0, "" },
    { "Tailoring", nil, nil, 420, 0, 0, 450, 1, nil, nil, 0, 0, "Sew cloth." },
    { "Weapon Skills", 1, 1, 0, 0, 0, 0, nil, nil, nil, 0, 0, "" },
    { "Staves", nil, nil, 400, 0, 0, 400, nil, nil, nil, 0, 0, "Staves." },
}
function G.GetNumSkillLines() return #SKILLS end
function G.GetSkillLineInfo(i)
    local s = SKILLS[i]
    if not s then return "", nil end
    return unpack(s, 1, 13)
end
function G.GetSelectedSkill() return 0 end
-- Companions: two mounts (the second one active), one pet (creatureID,
-- name, spellID, icon, active per GetCompanionInfo).
local COMPANIONS = {
    MOUNT = { { 28302, "Swift Frostwolf", 23250, "Interface\Icons\Ability_Mount_WhiteDireWolf", nil },
              { 32158, "Red Proto-Drake", 59961, "Interface\Icons\Ability_Mount_Drake_Proto", 1 } },
    CRITTER = { { 7383, "Black Tabby Cat", 10675, "Interface\Icons\INV_Box_PetCarrier_01", nil } },
}
H.companionCalls = {}
function G.GetNumCompanions(kind) return #(COMPANIONS[kind] or {}) end
function G.GetCompanionInfo(kind, i)
    local c = COMPANIONS[kind] and COMPANIONS[kind][i]
    if not c then return nil end
    return c[1], c[2], c[3], c[4], c[5]
end
function G.CallCompanion(kind, i) H.companionCalls[#H.companionCalls + 1] = kind .. ":" .. i end
function G.DismissCompanion(kind) H.companionCalls[#H.companionCalls + 1] = kind .. ":dismiss" end
function G.PickupCompanion() end
function G.SetSelectedSkill() end
function G.ExpandSkillHeader() end
function G.CollapseSkillHeader() end
function G.GetQuestResetTime() return 3600 end
-- No Real ID login: total and online friend counts are 0 (client: always two numbers).
function G.BNGetNumFriends() return 0, 0 end
-- Two friends: Aertz online (Warlock, busy), Kartanos offline. Offline the
-- client answers level 0 and class "Unknown" (FriendsInfo GetFriendInfo).
H.friends = {
    { "Aertz", 80, "Warlock", "Dalaran", 1, "<Busy>" },
    { "Kartanos", 0, "Unknown", "Unknown", nil, "" },
}
-- Constants.lua fills LOCALIZED_CLASS_NAMES_MALE/FEMALE with this at load:
-- class file -> localized name (enUS: the same for both genders).
local CLASS_NAMES = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue",
    PRIEST = "Priest", DEATHKNIGHT = "Death Knight", SHAMAN = "Shaman", MAGE = "Mage",
    WARLOCK = "Warlock", DRUID = "Druid" }
function G.FillLocalizedClassList(t)
    for k, v in pairs(CLASS_NAMES) do t[k] = v end
    return t
end
function G.GetNumFriends()
    local on = 0
    for _, f in ipairs(H.friends) do if f[5] then on = on + 1 end end
    return #H.friends, on
end
function G.GetFriendInfo(i)
    local f = H.friends[i]
    if not f then return nil, 0, "Unknown", "Unknown", nil, "", nil, nil end
    return f[1], f[2], f[3], f[4], f[5], f[6], nil, nil
end
function G.BNGetNumFriendInvites() return 0 end
-- weekday (1 = Sunday), month, day, year of the server's game time.
function G.CalendarGetDate()
    local t = os.date("*t")
    return t.wday, t.month, t.day, t.year
end
function G.GetActiveTalentGroup() return 1 end
function G.GetNumTalentGroups() return 2 end
function G.GetNumTalentTabs() return 3 end
function G.GetTalentTabInfo(i) return ({ "Arms", "Fury", "Protection" })[i] or "Tab", "Interface\\Icons\\INV_Misc_QuestionMark", i == 1 and 51 or 0, "Tab" .. tostring(i) end
function G.GetSpellInfo(id)
    if id == nil then return nil end
    return "Spell " .. tostring(id), "", "Interface\\Icons\\INV_Misc_QuestionMark", 0, false, 0, 0, 0, 0
end
function G.GetItemInfo() return nil end
-- shortcut: fixed green range (the client's depends on the player's level), a scenario needing it per level stubs it
function G.GetQuestGreenRange() return 8 end
-- CGTooltip's quality tables (UIUtil/Tooltip.cpp): eight qualities, any other
-- reads as 1 (common); r, g, b from the 0-255 bytes, then the "|cff" string.
local QUALITY_COLORS = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "e6cc80" }
function G.GetItemQualityColor(q)
    if type(q) ~= "number" then error("Usage: GetItemQualityColor(index)", 2) end
    q = math.floor(q)
    local hex = QUALITY_COLORS[q] or QUALITY_COLORS[1]
    local function byte(i) return tonumber(hex:sub(i, i + 1), 16) * 0.00392156862745098 end
    return byte(1), byte(3), byte(5), "|cff" .. hex
end
-- The auction house's item classes (enUS client order) and their subclasses.
local AUCTION_CLASSES = { "Weapon", "Armor", "Container", "Consumable", "Glyph", "Trade Goods",
    "Projectile", "Quiver", "Recipe", "Gem", "Miscellaneous", "Quest" }
local AUCTION_SUBCLASSES = {
    { "One-Handed Axes", "Two-Handed Axes", "Bows", "Guns", "One-Handed Maces", "Two-Handed Maces",
      "Polearms", "One-Handed Swords", "Two-Handed Swords", "Staves", "Fist Weapons", "Miscellaneous",
      "Daggers", "Thrown", "Crossbows", "Wands", "Fishing Poles" },
    { "Miscellaneous", "Cloth", "Leather", "Mail", "Plate", "Shields", "Librams", "Idols", "Totems", "Sigils" },
    { "Bag", "Soul Bag", "Herb Bag", "Enchanting Bag", "Engineering Bag", "Gem Bag", "Mining Bag",
      "Leatherworking Bag", "Inscription Bag" },
    { "Food & Drink", "Potion", "Elixir", "Flask", "Bandage", "Item Enhancement", "Scroll", "Other" },
}
function G.GetAuctionItemClasses() return unpack(AUCTION_CLASSES) end
function G.GetAuctionItemSubClasses(i)
    if type(i) ~= "number" then error("Usage: GetAuctionItemSubClasses(index)", 2) end
    return unpack(AUCTION_SUBCLASSES[i] or {})
end
function G.GetScreenWidth() return 1920 * 768 / 1080 end
function G.GetScreenHeight() return 768 end
function G.GetScreenResolutions() return "1920x1080" end
function G.GetCurrentResolution() return 1 end
function G.GetCursorPosition() return 0, 0 end
function G.GetMouseFocus() return nil end
function G.IsShiftKeyDown() return nil end
function G.IsControlKeyDown() return nil end
function G.IsAltKeyDown() return nil end
function G.IsModifierKeyDown() return nil end
function G.GetNetStats() return 0, 0, 20 end
-- Bags: a 16-slot backpack, no other bags, all empty (client: always a number; bank -1 = 28,
-- keyring -2 = 32)
function G.GetContainerNumSlots(bag)
    if type(bag) ~= "number" then error("Usage: GetContainerNumSlots(index)", 2) end
    if bag == 0 then return 16 elseif bag == -1 then return 28 elseif bag == -2 then return 32 end
    return 0
end
function G.GetContainerNumFreeSlots(bag) return G.GetContainerNumSlots(bag), 0 end
function G.GetAddOnMemoryUsage() return 1024 end
function G.GetAddOnCPUUsage() return 0 end
function G.GetNumShapeshiftForms() return 0 end
-- Key bindings: the saved set plus override bindings per owner frame (a later
-- owner wins, like the client's override stack). Click bindings are stored as
-- "CLICK name:button", the command the client reports for them.
H.bindings = {}               -- key -> command
H.overrides = {}              -- list of { owner, key -> command }
function G.SetBinding(key, cmd)
    if type(key) ~= "string" then error('Usage: SetBinding("KEY" [, "COMMAND"])', 2) end
    H.bindings[key] = cmd
    return 1
end
function G.GetBindingKey(cmd)
    local keys = {}
    for k, c in pairs(H.bindings) do if c == cmd then keys[#keys + 1] = k end end
    table.sort(keys)
    return unpack(keys)
end
local function overrideOf(owner)
    for _, o in ipairs(H.overrides) do if o.owner == owner then return o end end
    local o = { owner = owner, map = {} }
    H.overrides[#H.overrides + 1] = o
    return o
end
function G.SetOverrideBinding(owner, _, key, cmd)
    if type(owner) ~= "table" or type(key) ~= "string" then
        error('Usage: SetOverrideBinding(owner, isPriority, "KEY" [, "COMMAND"])', 2)
    end
    overrideOf(owner).map[key] = cmd
end
function G.SetOverrideBindingClick(owner, _, key, name, button)
    if type(owner) ~= "table" or type(key) ~= "string" or type(name) ~= "string" then
        error('Usage: SetOverrideBindingClick(owner, isPriority, "KEY", "buttonName" [, "mouseButton"])', 2)
    end
    overrideOf(owner).map[key] = "CLICK " .. name .. ":" .. (button or "LeftButton")
end
function G.ClearOverrideBindings(owner)
    for i = #H.overrides, 1, -1 do if H.overrides[i].owner == owner then table.remove(H.overrides, i) end end
end
function G.GetBindingAction(key, checkOverride)
    if checkOverride then
        for i = #H.overrides, 1, -1 do
            local c = H.overrides[i].map[key]
            if c then return c end
        end
    end
    return H.bindings[key] or ""
end
function G.GetNumMacros() return 0, 0 end
-- Decomp (SoundInterface2_Scripts.cpp): a number or a string, else Usage:.
function G.PlaySound(s)
    if type(s) ~= "number" and type(s) ~= "string" then error('Usage: PlaySound("sound")', 2) end
end
function G.PlaySoundFile(s)
    if type(s) ~= "number" and type(s) ~= "string" then error('Usage: PlaySoundFile("soundfile")', 2) end
    return 1
end
function G.RequestTimePlayed() end

-- CVars
H.cvars = {
    uiScale = "1", useUiScale = "0", gxResolution = "1920x1080", gxWindow = "1", gxMaximize = "0",
    scriptErrors = "1", Sound_EnableAllSound = "1", nameplateShowEnemies = "1", autoLootDefault = "0",
    cameraDistanceMax = "15", chatStyle = "im", showTargetOfTarget = "1", lockActionBars = "1",
    alwaysShowActionBars = "0", rotateMinimap = "0", showTimestamps = "none", ShowClassColorInNameplate = "1",
}
for k, v in pairs(cfg.cvars or {}) do H.cvars[k] = v end
-- The client registers every CVar FrameXML reads; unknown ones answer "0".
function G.GetCVar(k) local v = H.cvars[k]; if v == nil then H.unknownCVars[k] = true; v = "0" end return v end
H.unknownCVars = {}
function G.GetCVarBool(k) local v = G.GetCVar(k); return (v and v ~= "0") and 1 or nil end
function G.GetCVarDefault(k) return G.GetCVar(k) end
function G.SetCVar(k, v) H.cvars[k] = v ~= nil and tostring(v) or nil end
function G.RegisterCVar(k, v) if H.cvars[k] == nil then H.cvars[k] = v ~= nil and tostring(v) or "" end end

-- AddOns (the harness registry)
local function addonIndex(n)
    if type(n) == "number" then return H.addons[n] end
    for _, a in ipairs(H.addons) do if a.name:lower() == tostring(n):lower() then return a end end
end
function G.GetNumAddOns() return #H.addons end
function G.GetAddOnInfo(n)
    local a = addonIndex(n)
    if not a then return nil end
    return a.name, a.meta.Title or a.name, a.meta.Notes, a.enabled and 1 or nil, a.loadable and 1 or nil, (not a.loadable) and "DEMAND_LOADED" or nil, nil
end
function G.GetAddOnMetadata(n, key)
    local a = addonIndex(n)
    return a and a.meta[key]
end
function G.IsAddOnLoaded(n) local a = addonIndex(n); return (a and a.loaded) and 1 or nil end
function G.IsAddOnLoadOnDemand(n) local a = addonIndex(n); return (a and a.lod) and 1 or nil end
function G.EnableAddOn(n) local a = addonIndex(n); if a then a.enabled = true end end
function G.DisableAddOn(n) local a = addonIndex(n); if a then a.enabled = false end end
function G.EnableAllAddOns() for _, a in ipairs(H.addons) do a.enabled = true end end
function G.DisableAllAddOns() for _, a in ipairs(H.addons) do a.enabled = false end end
function G.LoadAddOn(n)
    local a = addonIndex(n)
    if not a then return nil, "MISSING" end
    if not a.enabled then return nil, "DISABLED" end
    if a.loaded then return 1 end
    H.loadAddon(a)
    return 1
end
function G.GetAddOnDependencies(n) local a = addonIndex(n); if a then return unpack(a.deps) end end
function G.UpdateAddOnMemoryUsage() end
function G.UpdateAddOnCPUUsage() end

-- Chat / slash
function G.SendChatMessage() end
function G.SendAddonMessage() end

-- Player stats: plausible level-80 numbers (base, plus, minus where the client returns three)
function G.UnitAttackPower(u) if unitExists(u) then return 3000, 500, 0 end return 0, 0, 0 end
function G.UnitRangedAttackPower(u) if unitExists(u) then return 300, 0, 0 end return 0, 0, 0 end
function G.UnitStat(u, i) if unitExists(u) then return 200, 250, 50, 0 end return 0, 0, 0, 0 end
function G.UnitArmor(u) if unitExists(u) then return 10000, 12000, 12000, 2000, 0 end return 0, 0, 0, 0, 0 end
function G.UnitDefense(u) if unitExists(u) then return 400, 0 end return 0, 0 end
function G.UnitAttackSpeed(u) return 2.0, nil end
function G.UnitDamage(u) return 1000, 1500, 0, 0, 0, 0, 1 end
function G.UnitResistance(u) return 0, 0, 0, 0 end
function G.GetSpellBonusHealing() return 1500 end
function G.GetSpellBonusDamage() return 1200 end
function G.GetCritChance() return 10 end
function G.GetRangedCritChance() return 5 end
function G.GetSpellCritChance() return 12 end
function G.GetHaste() return 0 end
function G.GetCombatRating() return 0 end
function G.GetCombatRatingBonus() return 0 end
function G.GetExpertise() return 0, 0 end
function G.GetExpertisePercent() return 0, 0 end
function G.GetShieldBlock() return 0 end
function G.GetArmorPenetration() return 0 end
function G.GetSpellPenetration() return 0 end
function G.GetAttackPowerForStat() return 0 end
function G.GetUnitMaxHealthModifier() return 1 end
function G.GetCritChanceFromAgility() return 0 end
function G.GetSpellCritChanceFromIntellect() return 0 end
function G.GetUnitHealthRegenRateFromSpirit() return 0 end
function G.GetUnitManaRegenRateFromSpirit() return 0 end
function G.GetDodgeChance() return 5 end
function G.GetParryChance() return 5 end
function G.GetBlockChance() return 5 end
function G.GetManaRegen() return 10, 50 end
-- Talents: 3 tabs x 25 talents, none learned (name, icon, tier, column, rank, maxRank, isExceptional, meetsPrereq)
function G.GetNumTalents(tab) return 25 end
function G.GetTalentInfo(tab, i)
    if tab and i and tab >= 1 and tab <= 3 and i >= 1 and i <= 25 then
        return "Talent " .. tab .. "-" .. i, "Interface\\Icons\\INV_Misc_QuestionMark", math.floor((i - 1) / 4) + 1, (i - 1) % 4 + 1, 0, 5, nil, 1
    end
end
function G.GetActionBarPage() return 1 end
function G.GetBonusBarOffset() return 0 end
function G.UnitXP() return 0 end
function G.UnitXPMax() return 1 end
function G.GetCurrentResolution() return 1 end

-- Spell book: two tabs, seven spells (General 1-3, Frost 4-7); no pet spells.
-- Blizzard's SpellBookFrame_OnShow does arithmetic on the tab's numSpells.
local BOOK = {
    { "Attack", "Ability_MeleeDamage", "" }, { "Auto Shot", "Ability_Whirlwind", "" },
    { "Hearthstone", "INV_Misc_Rune_01", "" },
    { "Frostbolt", "Spell_Frost_FrostBolt02", "Rank 16" }, { "Frostbolt", "Spell_Frost_FrostBolt02", "Rank 15" },
    { "Frost Nova", "Spell_Frost_FrostNova", "Rank 6" }, { "Ice Block", "Spell_Frost_Frost", "" },
}
local function Icon(n) return "Interface\\Icons\\" .. n end
function G.GetNumSpellTabs() return 2 end
-- 3.3.5 returns six: name, texture, offset, numSpells, then the same pair for
-- the highest-rank-only list (SpellBookFrame_Scripts.cpp returns 6)
function G.GetSpellTabInfo(tab)
    if tab == 1 then return "General", Icon("INV_Misc_Book_09"), 0, 3, 0, 3 end
    if tab == 2 then return "Frost", Icon("Spell_Frost_FrostBolt02"), 3, 4, 3, 3 end
end
-- top-rank list slot -> book slot (Frostbolt rank 15 at 5 is a lower rank)
local TOP_SLOT = { 1, 2, 3, 4, 6, 7 }
function G.GetKnownSlotFromHighestRankSlot(slot) return TOP_SLOT[slot] or 0 end
function G.GetSpellName(i, book)
    if book == "pet" then return nil end
    local s = BOOK[i]
    if s then return s[1], s[3] end
end
function G.GetSpellTexture(i, book)
    if book == "pet" then return nil end
    local s = type(i) == "number" and BOOK[i]
    if s then return Icon(s[2]) end
end
function G.IsPassiveSpell() return nil end
function G.HasPetSpells() return nil end

-- Mailbox: three letters (gold, two items, a C.O.D. package). Taking money or
-- items changes the box; an emptied non-text letter is deleted as on the server.
-- Shapes from MailInfo_Scripts.cpp: GetInboxHeaderInfo 14 values, empty
-- GetSendMailItem nil, nil, 0, 0.
H.mailbox = {
    { sender = "Auctionhouse", subject = "Auction successful: Frostweave Cloth", money = 250000,
      cod = 0, items = {} },
    { sender = "Thrall", subject = "Gifts", money = 0, cod = 0,
      items = { { "Hearthstone", "INV_Misc_Rune_01", 1 }, { "Frostweave Cloth", "INV_Fabric_Frostweave", 20 } } },
    { sender = "Gnomebank", subject = "Pay me", money = 0, cod = 500,
      items = { { "Runecloth", "INV_Fabric_Runecloth", 5 } } },
}
local function Mail(i) return H.mailbox[i] end
local function Settle(i)
    local m = Mail(i)
    if m and m.money == 0 and #m.items == 0 then table.remove(H.mailbox, i) end
end
function G.GetInboxNumItems() return #H.mailbox, #H.mailbox end
function G.GetInboxHeaderInfo(i)
    local m = Mail(i)
    if not m then return nil, nil, nil, nil, 0, 0, 0, nil, nil, nil, nil, nil, nil, nil end
    local first = m.items[1]
    return first and Icon(first[2]) or nil, "Interface\\Icons\\INV_Letter_15", m.sender, m.subject,
        m.money, m.cod, 12.5, #m.items > 0 and #m.items or nil, m.read, nil, nil, 1, nil,
        first and first[3] or nil
end
function G.GetInboxItem(i, j)
    local it = Mail(i) and Mail(i).items[j]
    if it then return it[1], Icon(it[2]), it[3], 1, 1 end
end
function G.GetInboxItemLink() return nil end
function G.TakeInboxMoney(i)
    local m = Mail(i); if not m then return end
    H.mailTaken = (H.mailTaken or 0) + m.money
    m.money = 0; Settle(i)
end
function G.TakeInboxItem(i, j)
    local m = Mail(i); if not (m and m.items[j]) then return end
    if m.cod > 0 then return end
    table.remove(m.items, j); H.itemsTaken = (H.itemsTaken or 0) + 1
    Settle(i)
end
function G.InboxItemCanDelete() return 1 end
function G.GetSendMailItem() return nil, nil, 0, 0 end
function G.GetSendMailPrice() return 30 end
function G.GetSendMailMoney() return 0 end
function G.GetSendMailCOD() return 0 end

-- Scenario overrides: H.config.stubs = { GetMoney = function() return 5 end }
for k, fn in pairs(cfg.stubs or {}) do G[k] = fn end

-- Only names the client really registers survive: a hand-written function the
-- 12340 client lacks would hide exactly the bugs this harness is for.
do
    local known = {}
    for _, n in ipairs(H.api.globals) do known[n] = true end
    for k in pairs(H.extraGlobals or {}) do known[k] = true end
    local dropped = {}
    for k, v in pairs(G) do
        if type(v) == "function" and not BASE[k] and not known[k] and k ~= "CreateFrame" then
            G[k] = nil
            dropped[#dropped + 1] = k
        end
    end
    table.sort(dropped)
    H.droppedHandWritten = dropped
end

-- Frames the C side or FrameXML normally provides; made here only when
-- FrameXML was not loaded (or failed to make them).
function H.ensureCoreFrames()
    if not G.WorldFrame then G.CreateFrame("Frame", "WorldFrame") end
    if not G.UIParent then
        local u = G.CreateFrame("Frame", "UIParent")
        H.state[u].isUIParent = true
    end
    for _, n in ipairs({ "WorldFrame", "UIParent" }) do
        local st = H.state[G[n]]
        st.isUIParent = true
        st.w, st.h = G.GetScreenWidth(), G.GetScreenHeight()
    end
    if not G.ChatFrame1 then G.CreateFrame("ScrollingMessageFrame", "ChatFrame1", G.UIParent) end
    G.DEFAULT_CHAT_FRAME = G.DEFAULT_CHAT_FRAME or G.ChatFrame1
    if not G.SlashCmdList then G.SlashCmdList = {} end
end
