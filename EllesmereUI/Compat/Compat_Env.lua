--------------------------------------------------------------------------------
--  Compat_Env.lua  (3.3.5a backport)
--
--  Builds EUI_ENV: the private global environment every EllesmereUI file runs
--  in. Line 1 of each suite file is
--      if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV)
--  so reads fall through to the real _G, writes land in the real _G (addon
--  globals, SLASH_*, StaticPopupDialogs, frame names stay visible), but the
--  retail API shims defined here (C_Timer, C_Spell, Enum, UnitGroupRolesAssigned
--  with retail return shape, ...) are seen ONLY by EllesmereUI.
--
--  Why not plain globals: other 3.3.5 addons feature-detect the expansion
--  ("if GetSpecialization then"), and some 3.3.5 globals keep their name but
--  changed shape later (UnitGroupRolesAssigned returns three booleans here,
--  a role string on retail). Overriding those in _G would break Blizzard's own
--  FrameXML and every other addon.
--
--  Compat files themselves run in _G and write into the env with Def().
--------------------------------------------------------------------------------
if not EUI_CLIENT_335 then return end

local _G = _G
local rawset, setmetatable = rawset, setmetatable

local env = setmetatable({}, { __index = _G, __newindex = _G })
EUI_ENV = env

local compat = {}
EUI_COMPAT = compat

-- Define a name visible only inside EllesmereUI.
function compat.Def(name, value)
    rawset(env, name, value)
end

-- A client builtin (C function): string.dump cannot dump it.
local dump = string.dump
function compat.IsNative(fn)
    return type(fn) == "function" and not pcall(dump, fn)
end

-- Define only when neither the client nor an earlier shim provides it. A Lua
-- function another addon put in _G (e.g. !!!ClassicAPI's placeholders) does
-- not count as provided: ours wins inside the env.
function compat.DefMissing(name, value)
    local cur = env[name]
    if cur == nil or (type(cur) == "function" and rawget(env, name) == nil and not compat.IsNative(cur)) then
        rawset(env, name, value)
    end
end

-- Get (creating) an env-private namespace table, e.g. compat.NS("C_Spell").
-- A namespace that already exists in _G (awesome_wotlk's C_NamePlate, say)
-- is wrapped so EllesmereUI sees the client's functions plus our additions
-- without ever writing into the client table.
function compat.NS(name)
    local t = rawget(env, name)
    if t then return t end
    local real = _G[name]
    if type(real) == "table" then
        t = setmetatable({}, { __index = real })
    else
        t = {}
    end
    rawset(env, name, t)
    return t
end

compat.noop = function() end
compat.retFalse = function() return false end
compat.retTrue = function() return true end
compat.retNil = function() return nil end
compat.retZero = function() return 0 end

--------------------------------------------------------------------------------
--  Client detection. MUST run before any shim touches C_NamePlate.
--------------------------------------------------------------------------------
-- awesome_wotlk (client DLL) adds C_NamePlate.GetNamePlates /
-- GetNamePlateForUnit, nameplateN unit tokens and the NAME_PLATE_UNIT_* events.
compat.HAS_AWESOME = type(_G.C_NamePlate) == "table"
    and type(_G.C_NamePlate.GetNamePlates) == "function"
    and type(_G.C_NamePlate.GetNamePlateForUnit) == "function"

compat.IS_335 = true
