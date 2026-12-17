--------------------------------------------------------------------------------
--  Compat_Lua.lua  (3.3.5a backport)
--  Lua-level and SharedXML helpers that retail ships and 3.3.5a lacks.
--------------------------------------------------------------------------------
if not EUI_CLIENT_335 then return end
local C = EUI_COMPAT
local Def, DefMissing = C.Def, C.DefMissing

local type, select, unpack, pairs, ipairs, next = type, select, unpack, pairs, ipairs, next
local floor, ceil, min, max, abs = math.floor, math.ceil, math.min, math.max, math.abs
local format, tostring, tonumber = string.format, tostring, tonumber
local function Round(v) if v < 0 then return ceil(v - 0.5) end return floor(v + 0.5) end

--------------------------------------------------------------------------------
--  xpcall with arguments (retail's WoW Lua accepts them; stock 5.1 does not)
--------------------------------------------------------------------------------
local _xpcall = xpcall
Def("xpcall", function(f, handler, ...)
    local n = select("#", ...)
    if n == 0 then return _xpcall(f, handler) end
    local args = { ... }
    return _xpcall(function() return f(unpack(args, 1, n)) end, handler)
end)

DefMissing("securecallfunction", function(f, ...) return securecall(f, ...) end)
DefMissing("secureexecuterange", function(t, f, ...)
    for k, v in pairs(t) do securecall(f, k, v, ...) end
end)

-- Retail's high-resolution clock; GetTime() is millisecond-accurate here.
DefMissing("GetTimePreciseSec", function() return debugprofilestop() / 1000 end)

--------------------------------------------------------------------------------
--  Secret values (12.0): nothing is ever secret on 3.3.5
--------------------------------------------------------------------------------
Def("issecretvalue", C.retFalse)
Def("issecrettable", C.retFalse)
Def("canaccessvalue", C.retTrue)
Def("canaccesstable", C.retTrue)
Def("canaccessallvalues", C.retTrue)
Def("hasanysecretvalues", C.retFalse)

--------------------------------------------------------------------------------
--  Math / table helpers (SharedXML/MathUtil.lua, TableUtil.lua)
--------------------------------------------------------------------------------
DefMissing("Clamp", function(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end)
DefMissing("Saturate", function(v) if v < 0 then return 0 elseif v > 1 then return 1 end return v end)
DefMissing("Lerp", function(a, b, t) return a + (b - a) * t end)
DefMissing("Round", Round)
DefMissing("PercentageBetween", function(v, lo, hi) if lo == hi then return 0 end return (v - lo) / (hi - lo) end)
DefMissing("ClampedPercentageBetween", function(v, lo, hi)
    if lo == hi then return 0 end
    local p = (v - lo) / (hi - lo)
    if p < 0 then return 0 elseif p > 1 then return 1 end
    return p
end)
DefMissing("ApproximatelyEqual", function(a, b, eps) return abs(a - b) < (eps or 1e-6) end)

DefMissing("CopyTable", function(src, shallow)
    local function copy(t)
        local out = {}
        for k, v in pairs(t) do
            if type(v) == "table" and not shallow then out[k] = copy(v) else out[k] = v end
        end
        return out
    end
    return copy(src)
end)
-- shortcut: strlower folds ASCII only, so accented names sort by byte; fine for name lists
Def("strcmputf8i", function(a, b)
    a, b = strlower(a or ""), strlower(b or "")
    if a < b then return -1 elseif a > b then return 1 end
    return 0
end)
DefMissing("tInvert", function(t) local o = {} for k, v in pairs(t) do o[v] = k end return o end)
DefMissing("tIndexOf", function(t, item) for i = 1, #t do if t[i] == item then return i end end end)
DefMissing("tContains", function(t, item) for i = 1, #t do if t[i] == item then return true end end return false end)
DefMissing("tFilter", function(t, pred, isIndexed)
    local out = {}
    if isIndexed then
        for i = 1, #t do if pred(t[i]) then out[#out + 1] = t[i] end end
    else
        for k, v in pairs(t) do if pred(v) then out[k] = v end end
    end
    return out
end)
DefMissing("tAppendAll", function(t, add) for i = 1, #add do t[#t + 1] = add[i] end end)
DefMissing("GetKeysArray", function(t) local o = {} for k in pairs(t) do o[#o + 1] = k end return o end)
DefMissing("GetValuesArray", function(t) local o = {} for _, v in pairs(t) do o[#o + 1] = v end return o end)
DefMissing("TableIsEmpty", function(t) return next(t) == nil end)
DefMissing("TableHasAnyEntries", function(t) return next(t) ~= nil end)
DefMissing("CountTable", function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end)
DefMissing("SafePack", function(...) return { n = select("#", ...), ... } end)
DefMissing("SafeUnpack", function(t) return unpack(t, 1, t.n) end)
DefMissing("GetValueOrCallFunction", function(t, key, ...)
    local v = t[key]
    if type(v) == "function" then return v(...) end
    return v
end)

DefMissing("strsplittable", function(delim, str, pieces)
    return { strsplit(delim, str, pieces) }
end)

--------------------------------------------------------------------------------
--  Mixins (SharedXML/Mixin.lua)
--------------------------------------------------------------------------------
local function Mixin(object, ...)
    for i = 1, select("#", ...) do
        local mixin = select(i, ...)
        for k, v in pairs(mixin) do object[k] = v end
    end
    return object
end
DefMissing("Mixin", Mixin)
DefMissing("CreateFromMixins", function(...) return Mixin({}, ...) end)
DefMissing("CreateAndInitFromMixin", function(mixin, ...)
    local o = Mixin({}, mixin)
    o:Init(...)
    return o
end)

--------------------------------------------------------------------------------
--  Frame pools (SharedXML/Pools.lua), retail signature incl. frameInitFunc
--------------------------------------------------------------------------------
local Pool = {}
Pool.__index = Pool
function Pool:Acquire()
    local obj = table.remove(self.inactive)
    local new = not obj
    if new then obj = self.create(self) end
    self.active[obj] = true
    self.numActive = self.numActive + 1
    return obj, new
end
function Pool:Release(obj)
    if not self.active[obj] then return false end
    if self.reset then self.reset(self, obj) end
    self.active[obj] = nil
    self.numActive = self.numActive - 1
    self.inactive[#self.inactive + 1] = obj
    return true
end
function Pool:ReleaseAll()
    for obj in pairs(self.active) do self:Release(obj) end
end
function Pool:EnumerateActive() return pairs(self.active) end
function Pool:EnumerateInactive() return ipairs(self.inactive) end
function Pool:GetNumActive() return self.numActive end
function Pool:IsActive(obj) return self.active[obj] ~= nil end

local function CreateObjectPool(create, reset)
    return setmetatable({ create = create, reset = reset, active = {}, inactive = {}, numActive = 0 }, Pool)
end
local function HideAndClearAnchors(_, f) f:Hide(); f:ClearAllPoints() end
DefMissing("CreateObjectPool", CreateObjectPool)
DefMissing("FramePool_Hide", function(_, f) f:Hide() end)
DefMissing("FramePool_HideAndClearAnchors", HideAndClearAnchors)
DefMissing("CreateFramePool", function(frameType, parent, template, reset, _, init)
    local p = CreateObjectPool(function()
        local f = CreateFrame(frameType, nil, parent, template)
        if init then init(f) end
        return f
    end, reset or HideAndClearAnchors)
    p.frameType, p.parent, p.frameTemplate = frameType, parent, template
    return p
end)
DefMissing("CreateTexturePool", function(parent, layer, subLayer, template, reset)
    return CreateObjectPool(function()
        return parent:CreateTexture(nil, layer, template, subLayer)
    end, reset or HideAndClearAnchors)
end)

--------------------------------------------------------------------------------
--  Colors (SharedXML/Color.lua)
--------------------------------------------------------------------------------
local ColorMixin = {}
function ColorMixin:OnLoad(r, g, b, a) self:SetRGBA(r, g, b, a) end
function ColorMixin:IsRGBEqualTo(o) return self.r == o.r and self.g == o.g and self.b == o.b end
function ColorMixin:IsEqualTo(o) return self:IsRGBEqualTo(o) and self.a == o.a end
function ColorMixin:GetRGB() return self.r, self.g, self.b end
function ColorMixin:GetRGBAsBytes() return Round(self.r * 255), Round(self.g * 255), Round(self.b * 255) end
function ColorMixin:GetRGBA() return self.r, self.g, self.b, self.a end
function ColorMixin:GetRGBAAsBytes() return Round(self.r * 255), Round(self.g * 255), Round(self.b * 255), Round((self.a or 1) * 255) end
function ColorMixin:SetRGBA(r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a end
function ColorMixin:SetRGB(r, g, b) self:SetRGBA(r, g, b, nil) end
function ColorMixin:GenerateHexColor() return format("ff%.2x%.2x%.2x", self:GetRGBAsBytes()) end
function ColorMixin:GenerateHexColorNoAlpha() return format("%.2x%.2x%.2x", self:GetRGBAsBytes()) end
function ColorMixin:GenerateHexColorMarkup() return "|c" .. self:GenerateHexColor() end
function ColorMixin:WrapTextInColorCode(text) return "|c" .. self:GenerateHexColor() .. tostring(text) .. "|r" end
DefMissing("ColorMixin", ColorMixin)

local function CreateColor(r, g, b, a)
    local c = Mixin({}, ColorMixin)
    c:OnLoad(r, g, b, a)
    return c
end
DefMissing("CreateColor", CreateColor)
DefMissing("CreateColorFromBytes", function(r, g, b, a) return CreateColor(r / 255, g / 255, b / 255, (a or 255) / 255) end)
DefMissing("CreateColorFromHexString", function(hex)
    if #hex ~= 8 then return nil end
    local a, r, g, b = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16), tonumber(hex:sub(7, 8), 16)
    return CreateColor(r / 255, g / 255, b / 255, a / 255)
end)
DefMissing("CreateColorFromRGBHexString", function(hex)
    if #hex ~= 6 then return nil end
    return CreateColor(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, 1)
end)
DefMissing("WrapTextInColorCode", function(text, colorHexString) return "|c" .. colorHexString .. tostring(text) .. "|r" end)
DefMissing("WrapTextInColor", function(text, color) return color:WrapTextInColorCode(text) end)

-- Retail colour globals the suite reads as ColorMixin objects.
local function DefColor(name, r, g, b, a)
    local real = _G[name]
    if type(real) == "table" and real.GetRGB then return end
    if type(real) == "table" and real.r then
        Def(name, CreateColor(real.r, real.g, real.b, real.a or 1))
    else
        Def(name, CreateColor(r, g, b, a or 1))
    end
end
DefColor("NORMAL_FONT_COLOR", 1, 0.82, 0)
DefColor("HIGHLIGHT_FONT_COLOR", 1, 1, 1)
DefColor("RED_FONT_COLOR", 1, 0.1, 0.1)
DefColor("GREEN_FONT_COLOR", 0.1, 1, 0.1)
DefColor("GRAY_FONT_COLOR", 0.5, 0.5, 0.5)
DefColor("DISABLED_FONT_COLOR", 0.5, 0.5, 0.5)
DefColor("YELLOW_FONT_COLOR", 1, 1, 0)
DefColor("ORANGE_FONT_COLOR", 1, 0.5, 0.25)
DefColor("WHITE_FONT_COLOR", 1, 1, 1)
DefColor("LIGHTBLUE_FONT_COLOR", 0.53, 0.67, 1)
DefColor("BLACK_FONT_COLOR", 0, 0, 0)
DefColor("PASSIVE_SPELL_FONT_COLOR", 0.77, 0.64, 0)
DefColor("ERROR_COLOR", 1, 0.1, 0.1)

-- RAID_CLASS_COLORS entries are plain {r,g,b} on 3.3.5; retail code calls
-- :GetRGB(), :WrapTextInColorCode() and reads .colorStr. Private copies, so
-- other addons keep seeing the stock table.
do
    local src = _G.RAID_CLASS_COLORS or {}
    local out = {}
    for class, c in pairs(src) do
        local col = CreateColor(c.r, c.g, c.b, 1)
        col.colorStr = col:GenerateHexColor()
        out[class] = col
    end
    -- Classes that do not exist in 3.3.5 (MONK, DEMONHUNTER, EVOKER) stay nil.
    Def("RAID_CLASS_COLORS", out)
end

--------------------------------------------------------------------------------
--  Number formatting
--------------------------------------------------------------------------------
local function BreakUpLargeNumbers(value)
    local str = tostring(floor(value or 0))
    local neg = str:sub(1, 1) == "-"
    if neg then str = str:sub(2) end
    local out = str:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1, 1) == "," then out = out:sub(2) end
    return (neg and "-" or "") .. out
end
DefMissing("BreakUpLargeNumbers", BreakUpLargeNumbers)
DefMissing("FormatLargeNumber", BreakUpLargeNumbers)

-- Retail (11.x) AbbreviateNumbers(value [, options]): options.config (from
-- CreateAbbreviateConfig) or options.breakpointData is a list of tiers
-- { breakpoint, abbreviation, significandDivisor, fractionDivisor,
-- abbreviationIsGlobal }, largest first. The first tier at or below |value|
-- shows floor(|value| / significandDivisor) / fractionDivisor, trailing zeros
-- dropped. Without options: K/M/B with one decimal.
local DEFAULT_TIERS = {
    { breakpoint = 1e9, abbreviation = "B", significandDivisor = 1e8, fractionDivisor = 10 },
    { breakpoint = 1e6, abbreviation = "M", significandDivisor = 1e5, fractionDivisor = 10 },
    { breakpoint = 1e3, abbreviation = "K", significandDivisor = 100, fractionDivisor = 10 },
    { breakpoint = 1,   abbreviation = "",  significandDivisor = 1,   fractionDivisor = 1 },
}
local function AbbreviateNumbers(value, options)
    value = tonumber(value) or 0
    local tiers = options and (options.config and options.config.tiers or options.breakpointData) or DEFAULT_TIERS
    local a = abs(value)
    for i = 1, #tiers do
        local t = tiers[i]
        if a >= (t.breakpoint or 0) then
            local fd = t.fractionDivisor or 1
            local n = floor(a / (t.significandDivisor or 1)) / fd
            local digits = fd > 1 and floor(math.log10(fd) + 0.5) or 0
            local s = format("%." .. digits .. "f", n)
            if digits > 0 then s = s:gsub("0+$", ""):gsub("%.$", "") end
            local abbr = t.abbreviation or ""
            if t.abbreviationIsGlobal then abbr = _G[abbr] or abbr end
            return (value < 0 and "-" or "") .. s .. abbr
        end
    end
    return tostring(floor(value))
end
DefMissing("CreateAbbreviateConfig", function(tiers)
    local copy = {}
    for i = 1, #tiers do copy[i] = tiers[i] end
    table.sort(copy, function(x, y) return (x.breakpoint or 0) > (y.breakpoint or 0) end)
    return { tiers = copy }
end)
DefMissing("AbbreviateNumbers", AbbreviateNumbers)
DefMissing("AbbreviateLargeNumbers", AbbreviateNumbers)

--------------------------------------------------------------------------------
--  Markup helpers
--------------------------------------------------------------------------------
DefMissing("CreateTextureMarkup", function(file, fileW, fileH, w, h, l, r, t, b, x, y)
    return format("|T%s:%d:%d:%d:%d:%d:%d:%d:%d:%d:%d|t", file, h or 0, w or 0, x or 0, y or 0,
        fileW, fileH, (l or 0) * fileW, (r or 1) * fileW, (t or 0) * fileH, (b or 1) * fileH)
end)
DefMissing("CreateSimpleTextureMarkup", function(file, w, h) return format("|T%s:%d:%d|t", file, h or w or 0, w or 0) end)
-- Atlases do not exist on this client.
DefMissing("CreateAtlasMarkup", function() return "" end)

--------------------------------------------------------------------------------
--  Misc globals that are plain additions on later clients
--------------------------------------------------------------------------------
DefMissing("Ambiguate", function(name) return name end)
-- By-name GetSpellInfo only resolves spells the player knows.
DefMissing("IsPlayerSpell", function(spellID)
    if IsSpellKnown(spellID) then return true end
    local name = GetSpellInfo(spellID)
    return name ~= nil and GetSpellInfo(name) ~= nil
end)
-- DefMissing("GetFileIDFromPath", C.retNil)
-- 3.3.5a: files are named by path: the path itself when the client loads it (SetTexture returns nil for a missing file).
local fileProbe = CreateFrame("Frame"):CreateTexture()
DefMissing("GetFileIDFromPath", function(path) return type(path) == "string" and fileProbe:SetTexture(path) and path or nil end)
DefMissing("GetMouseFoci", function() local f = GetMouseFocus(); return { f } end)
DefMissing("MuteSoundFile", C.noop)
DefMissing("UnmuteSoundFile", C.noop)
DefMissing("IsUsingGamepad", C.retFalse)
DefMissing("CanAutoSetGamePadCursorControl", C.retFalse)
DefMissing("SetGamePadCursorControl", C.noop)
-- DefMissing("IsEncounterInProgress", C.retFalse)
DefMissing("IsEncounterInProgress", function()
    local LE = LibStub("LibEncounter-1.0", true)  -- silent: absent until a client restart loads the new lib
    return LE and LE:IsEncounterInProgress() and true or false
end)
DefMissing("CanCancelScene", C.retFalse)
DefMissing("CancelScene", C.noop)
DefMissing("IsKeyPressIgnoredForBinding", C.retFalse)
DefMissing("GetConvertedKeyOrButton", function(key) return key end)
DefMissing("CreateKeyChordStringUsingMetaKeyState", function(key)
    local s = ""
    if IsAltKeyDown() then s = s .. "ALT-" end
    if IsControlKeyDown() then s = s .. "CTRL-" end
    if IsShiftKeyDown() then s = s .. "SHIFT-" end
    return s .. (key or "")
end)
