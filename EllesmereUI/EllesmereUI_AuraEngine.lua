if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EllesmereUI_AuraEngine.lua
--  3.3.5a stand-in for the retail AuraContainer engine that AuraKit drives.
--  A container is a plain frame with the engine's method set: aura groups (a
--  flow-laid pool of buttons), aura slots (one button, placed by the caller)
--  and weapon-enchant cells. Content comes from a UnitAura scan on UNIT_AURA;
--  filter tokens, candidate filters and sort methods are evaluated in Lua.
--  Buttons carry the engine's button method set (SetIcon, SetDurationText,
--  AddDispelTypeTexture, ...) and are painted by the engine on every update.
-------------------------------------------------------------------------------

local E = {}
EllesmereUI.AuraEngine = E

local UnitAura, GetTime, UnitExists = UnitAura, GetTime, UnitExists
local floor, ceil, huge = math.floor, math.ceil, math.huge
local tsort, wipe, pairs, ipairs, type = table.sort, wipe, pairs, ipairs, type

-------------------------------------------------------------------------------
--  Enums (the retail globals the consumers used; exposed through AuraKit)
-------------------------------------------------------------------------------
E.FlowDirection = { Right = 1, Left = 2, Up = 3, Down = 4 }
E.FlowLayoutAxis = { Horizontal = 1, Vertical = 2 }
E.SortMethod = { Default = 0, BigDefensive = 1, UnitFrameDebuff = 2, ImportantOnly = 3,
    Expiration = 4, ExpirationOnly = 5, Name = 6, NameOnly = 7, AuraInstanceIDOnly = 8 }
E.SortDirection = { Normal = 0, Reverse = 1 }
E.EnchantSlot = { MainHand = 16, OffHand = 17 }   -- inventory slot IDs (no ranged imbues on 3.3.5)
E.EnchantSortMethod = { Slot = 0 }
E.EnchantPlacement = { BeforeAuraGroups = 0, AfterAuraGroups = 1 }
E.DispelTextureStyle = { PreserveAsset = 0, Border = 1, Icon = 2 }

local FD, SM = E.FlowDirection, E.SortMethod

-------------------------------------------------------------------------------
--  Spell categories the retail filter tokens name (CROWD_CONTROL, defensives).
--  Kept as one rank per spell; GetSpellInfo turns them into localized names,
--  and the scan matches on name so every rank counts.
-------------------------------------------------------------------------------
local CC_IDS = {
    118, 5782, 6770, 2094, 1776, 51514, 33786, 2637, 20066, 853, 408, 1833, 3355, 19503,
    19386, 8122, 5484, 6789, 6358, 5246, 605, 710, 9484, 339, 122, 44572, 5211, 22570,
    9005, 15487, 18469, 47476, 1330, 34490, 28730, 12809, 46968, 7922, 20253, 20549,
    47481, 31661, 64044, 10326, 30283, 1513, 33395, 49203, 6213, 20511, 5246, 12355,
    16922, 19410, 50613, 61305, 28271, 28272, 61721, 61780,
}
local BIG_DEF_IDS = { 642, 45438, 871, 61336, 22812, 48792, 48707, 5277, 31224, 19263,
    498, 12975, 47585, 55233, 30823, 1719, 20230 }
local EXTERNAL_IDS = { 33206, 47788, 1022, 6940, 64205, 50720, 3411, 10060 }

local function NameSet(ids)
    local set = {}
    for i = 1, #ids do
        local n = GetSpellInfo(ids[i])
        if n then set[n] = true end
    end
    return set
end
local CC_NAMES, BIG_DEF_NAMES, EXTERNAL_NAMES

local function EnsureNameSets()
    if CC_NAMES then return end
    CC_NAMES, BIG_DEF_NAMES, EXTERNAL_NAMES = NameSet(CC_IDS), NameSet(BIG_DEF_IDS), NameSet(EXTERNAL_IDS)
end

-------------------------------------------------------------------------------
--  Per-unit aura scan, shared by every container on that unit and rebuilt at
--  most once per UNIT_AURA burst. records[base] = array of aura records.
-------------------------------------------------------------------------------
local scans = {}      -- unit -> { stamp, HELPFUL = {...}, HARMFUL = {...} }
local scanStamp = 0

local function IsPlayerCaster(caster)
    return caster == "player" or caster == "pet" or caster == "vehicle"
end

local function AuraKey(name, caster, expiration)
    return name .. "\031" .. tostring(caster) .. "\031" .. tostring(expiration)
end

-- EUI perf: the scan reuses one record per unit, list and index instead of new
-- tables each refresh. A button keeps its record (_aura) until it is repainted;
-- a record is refilled only when its unit is rescanned, which dirties every
-- container of that unit (DirtyUnit), so the old record content is never shown.
--[==[
-- Set of AuraKeys matching "<base>|<token>" through the client's own filter.
local function NativeSubset(unit, base, token)
    local set, i = {}, 1
    local filter = base .. "|" .. token
    while true do
        local name, _, _, _, _, _, expiration, caster = UnitAura(unit, i, filter)
        if not name then break end
        set[AuraKey(name, caster, expiration)] = true
        i = i + 1
    end
    return set
end

local function ScanBase(unit, base)
    local list, i = {}, 1
    while true do
        local name, rank, icon, count, dispelType, duration, expiration, caster,
              stealable, _, spellId = UnitAura(unit, i, base)
        if not name then break end
        list[#list + 1] = {
            unit = unit, index = i, filter = base, name = name, rank = rank, icon = icon,
            count = count or 0, dispelType = dispelType, duration = duration or 0,
            expiration = expiration or 0, caster = caster, stealable = stealable,
            spellId = spellId, fromPlayer = IsPlayerCaster(caster),
            harmful = base == "HARMFUL",
        }
        i = i + 1
    end
    return list
end

-- Membership in a client-side filter ("RAID", "CANCELABLE"), resolved on first
-- use per scan and matched back onto the records by aura key.
local function Member(r, token)
    local field = r.harmful and "HARMFUL" or "HELPFUL"
    local scan = r.scan
    local key = field .. token
    local set = scan[key]
    if not set then
        set = NativeSubset(r.unit, field, token)
        scan[key] = set
    end
    return set[AuraKey(r.name, r.caster, r.expiration)] or false
end

local function GetScan(unit)
    local s = scans[unit]
    if not s or s.stamp ~= scanStamp then
        s = { stamp = scanStamp }
        if UnitExists(unit) then
            s.HELPFUL = ScanBase(unit, "HELPFUL")
            s.HARMFUL = ScanBase(unit, "HARMFUL")
        else
            s.HELPFUL, s.HARMFUL = {}, {}
        end
        for _, list in pairs({ s.HELPFUL, s.HARMFUL }) do
            for j = 1, #list do list[j].scan = s end
        end
        scans[unit] = s
    end
    return s
end

]==]

-- Fills set with the AuraKeys matching "<base>|<token>" through the client's own filter.
local function NativeSubset(unit, base, token, set)
    local i = 1
    local filter = base .. "|" .. token
    while true do
        local name, _, _, _, _, _, expiration, caster = UnitAura(unit, i, filter)
        if not name then break end
        set[AuraKey(name, caster, expiration)] = true
        i = i + 1
    end
    return set
end

local function ScanBase(s, unit, base)
    local list, pool, i = s[base], s.pool[base], 1
    while true do
        local name, rank, icon, count, dispelType, duration, expiration, caster,
              stealable, _, spellId = UnitAura(unit, i, base)
        if not name then break end
        local r = pool[i]
        if not r then r = { scan = s }; pool[i] = r end
        r.unit, r.index, r.filter, r.name, r.rank, r.icon = unit, i, base, name, rank, icon
        r.count, r.dispelType, r.duration = count or 0, dispelType, duration or 0
        r.expiration, r.caster, r.stealable = expiration or 0, caster, stealable
        r.spellId, r.fromPlayer, r.harmful = spellId, IsPlayerCaster(caster), base == "HARMFUL"
        list[i] = r
        i = i + 1
    end
    for j = #list, i, -1 do list[j] = nil end
end

-- Membership in a client-side filter ("RAID", "CANCELABLE"), resolved on first
-- use per scan and matched back onto the records by aura key.
local function Member(r, token)
    local field = r.harmful and "HARMFUL" or "HELPFUL"
    local scan = r.scan
    local key = field .. token
    local set = scan.sets[key]
    if not set then
        set = {}
        scan.sets[key] = set
    end
    if scan.resolved[key] ~= scan.stamp then
        scan.resolved[key] = scan.stamp
        NativeSubset(r.unit, field, token, wipe(set))
    end
    return set[AuraKey(r.name, r.caster, r.expiration)] or false
end

local function GetScan(unit)
    local s = scans[unit]
    if not s then
        s = { HELPFUL = {}, HARMFUL = {}, pool = { HELPFUL = {}, HARMFUL = {} }, sets = {}, resolved = {} }
        scans[unit] = s
    end
    if s.stamp ~= scanStamp then
        s.stamp = scanStamp
        if UnitExists(unit) then
            ScanBase(s, unit, "HELPFUL")
            ScanBase(s, unit, "HARMFUL")
        else
            wipe(s.HELPFUL); wipe(s.HARMFUL)
        end
    end
    return s
end

-------------------------------------------------------------------------------
--  Filter strings ("HARMFUL|PLAYER|!CROWD_CONTROL") -> { base, tests }
-------------------------------------------------------------------------------
local TOKEN_TEST = {
    PLAYER = function(r) return r.fromPlayer end,
    RAID = function(r) return Member(r, "RAID") end,
    RAID_PLAYER_DISPELLABLE = function(r) return r.harmful and Member(r, "RAID") end,
    RAID_IN_COMBAT = function(r)
        if r.harmful then return true end
        return r.fromPlayer and r.duration > 0
    end,
    CANCELABLE = function(r) return not r.harmful and Member(r, "CANCELABLE") end,
    NOT_CANCELABLE = function(r) return r.harmful or not Member(r, "CANCELABLE") end,
    CROWD_CONTROL = function(r) EnsureNameSets(); return CC_NAMES[r.name] or false end,
    BIG_DEFENSIVE = function(r) EnsureNameSets(); return BIG_DEF_NAMES[r.name] or false end,
    EXTERNAL_DEFENSIVE = function(r) EnsureNameSets(); return EXTERNAL_NAMES[r.name] or false end,
}

local parsedFilters = {}
local function ParseFilter(str)
    local p = parsedFilters[str]
    if p then return p end
    p = { base = "HELPFUL", tests = {} }
    for token in (str or ""):gmatch("[^|%s]+") do
        if token == "HELPFUL" or token == "HARMFUL" then
            p.base = token
        else
            local neg = token:sub(1, 1) == "!"
            local fn = TOKEN_TEST[neg and token:sub(2) or token]
            if fn then p.tests[#p.tests + 1] = { fn = fn, neg = neg } end
        end
    end
    parsedFilters[str] = p
    return p
end

local function PassesFilter(r, p)
    local tests = p.tests
    for i = 1, #tests do
        local t = tests[i]
        local v = t.fn(r) and true or false
        if v == t.neg then return false end
    end
    return true
end

local function IsBossCaster(caster)
    if not caster then return false end
    local c = UnitClassification(caster)
    return c == "worldboss" or UnitLevel(caster) == -1
end

-- Candidate filters are copied when set (as the retail engine does) and their
-- spell id maps gain a name set: every rank of a spell is its own id on 3.3.5,
-- so any curated rank matches the aura whatever rank was cast.
local function NameSetOf(ids)
    if not ids then return nil end
    local names = {}
    for id, on in pairs(ids) do
        if on then
            local name = GetSpellInfo(id)
            if name then names[name] = true end
        end
    end
    return names
end
local function Cand(cf)
    if not cf then return nil end
    local c = {}
    for k, v in pairs(cf) do c[k] = v end
    c.includeNames = NameSetOf(cf.includeSpellIDs)
    c.excludeNames = NameSetOf(cf.excludeSpellIDs)
    return c
end

local function PassesCandidates(r, cf)
    if not cf then return true end
    local id, name = r.spellId, r.name
    if cf.includeSpellIDs and not ((id and cf.includeSpellIDs[id]) or cf.includeNames[name]) then return false end
    if cf.excludeSpellIDs and ((id and cf.excludeSpellIDs[id]) or cf.excludeNames[name]) then return false end
    local dt = r.dispelType
    if cf.includeDispelTypes and not (dt and cf.includeDispelTypes[dt]) then return false end
    if cf.excludeDispelTypes and dt and cf.excludeDispelTypes[dt] then return false end
    if cf.isFromPlayerOrPlayerPet ~= nil and cf.isFromPlayerOrPlayerPet ~= r.fromPlayer then return false end
    if cf.maxDuration and (r.duration == 0 or r.duration > cf.maxDuration) then return false end
    if cf.isBossAura ~= nil and cf.isBossAura ~= IsBossCaster(r.caster) then return false end
    if cf.canApplyAura ~= nil then
        local known = GetSpellInfo(r.name) ~= nil
        if cf.canApplyAura ~= known then return false end
    end
    if cf.isPriorityAura == true or cf.isRoleAura == true then return false end
    return true
end

-------------------------------------------------------------------------------
--  Sorting
-------------------------------------------------------------------------------
local function Remaining(r)
    if r.duration <= 0 or r.expiration <= 0 then return huge end
    return r.expiration - GetTime()
end

local SORTERS = {
    [SM.Expiration] = function(a, b)
        local ra, rb = Remaining(a), Remaining(b)
        if ra ~= rb then return ra < rb end
        return a.index < b.index
    end,
    [SM.Name] = function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.index < b.index
    end,
    [SM.AuraInstanceIDOnly] = function(a, b) return a.index < b.index end,
}
SORTERS[SM.ExpirationOnly] = SORTERS[SM.Expiration]
SORTERS[SM.NameOnly] = SORTERS[SM.Name]
-- Default and the retail-only priorities: player-cast first, then scan order.
local function DefaultSort(a, b)
    if a.fromPlayer ~= b.fromPlayer then return a.fromPlayer end
    return a.index < b.index
end

local reversedSorters = {}  -- EUI perf: one reversed comparator per sorter, not per call
local function SortList(list, method, direction)
    local fn = SORTERS[method] or DefaultSort
    if direction == E.SortDirection.Reverse then
        -- tsort(list, function(a, b) return fn(b, a) end)
        local rev = reversedSorters[fn]
        if not rev then
            rev = function(a, b) return fn(b, a) end
            reversedSorters[fn] = rev
        end
        tsort(list, rev)
    else
        tsort(list, fn)
    end
end

-------------------------------------------------------------------------------
--  Duration text
-------------------------------------------------------------------------------
local function DefaultFormat(rem)
    if rem < 60 then return tostring(ceil(rem)) end
    if rem < 3600 then return floor(rem / 60) .. "m" end
    if rem < 86400 then return floor(rem / 3600) .. "h" end
    return floor(rem / 86400) .. "d"
end

local function FormatDuration(binding, rem)
    local f = binding.formatter
    if type(f) == "function" then return f(rem) end
    return DefaultFormat(rem)
end

-------------------------------------------------------------------------------
--  Buttons
-------------------------------------------------------------------------------
local DISPEL_COLORS = {
    Magic = { 0.20, 0.60, 1.00 }, Curse = { 0.60, 0.00, 1.00 },
    Disease = { 0.60, 0.40, 0.00 }, Poison = { 0.00, 0.60, 0.00 },
    none = { 0.80, 0.00, 0.00 },
}

local Button = {}

function Button:SetIcon(tex) self._icon = tex end
function Button:SetDurationCooldown(cd) self._cd = cd end
function Button:SetApplicationCount(fs) self._count = fs end
function Button:SetDurationText(fs, opts)
    opts = opts or {}
    self._durText = fs
    self._durBinding = {
        formatter = opts.textFormatter or (opts.binding and opts.binding.formatter),
        color = opts.textColor,
        interval = (opts.binding and opts.binding.interval) or opts.updateInterval,
    }
end
function Button:SetDurationBar(bar) self._durBar = bar end
function Button:AddDispelTypeTexture(tex, opts)
    self._dispelTex = self._dispelTex or {}
    self._dispelTex[#self._dispelTex + 1] = { tex = tex, opts = opts or {} }
    tex:Hide()
end
function Button:ClearDispelTypeTextures()
    if self._dispelTex then
        for i = 1, #self._dispelTex do self._dispelTex[i].tex:Hide() end
    end
    self._dispelTex = nil
end
Button.SetAuraBorder = Button.AddDispelTypeTexture
Button.ClearAuraBorder = Button.ClearDispelTypeTextures
function Button:SetHideTooltipInCombat(on) self._tipHideCombat = on and true or false end
function Button:SetTooltipAnchorPoint(anchor) self._tipAnchor = anchor end
function Button:SetCancelAuraButtons(buttons)
    self._cancel = buttons
    if buttons then self:RegisterForClicks(buttons) end
    self:UpdateMouse()
end
function Button:SetMouseClickEnabled(on) self._clickOff = not on; self:UpdateMouse() end
function Button:SetMouseMotionEnabled(on) self._motionOff = not on; self:UpdateMouse() end
function Button:UpdateMouse()
    self:EnableMouse(not (self._clickOff and self._motionOff))
end

local function PaintDispel(self, r)
    local list = self._dispelTex
    if not list then return end
    for i = 1, #list do
        local e = list[i]
        local o, tex = e.opts, e.tex
        local typed = r and r.dispelType and r.dispelType ~= ""
        local show = r and ((r.harmful and o.showWhenHarmful) or (not r.harmful and o.showWhenHelpful))
        if show and not typed and not o.showWithoutDispelType then show = false end
        if show then
            local key = typed and r.dispelType or "none"
            local c = o.customDispelColorMap and o.customDispelColorMap[key]
            if c then
                tex:SetVertexColor(c.r or c[1] or 1, c.g or c[2] or 1, c.b or c[3] or 1, 1)
            else
                local d = DISPEL_COLORS[key] or DISPEL_COLORS.none
                tex:SetVertexColor(d[1], d[2], d[3], 1)
            end
            if o.style == E.DispelTextureStyle.Border then
                tex:SetTexture("Interface\\Buttons\\UI-Debuff-Overlays")
                tex:SetTexCoord(0.296875, 0.5703125, 0, 0.515625)
                tex:SetAllPoints(self)
            elseif o.style == E.DispelTextureStyle.Icon then
                tex:SetTexture(1, 1, 1, 1)
            end
            tex:Show()
        else
            tex:Hide()
        end
    end
end

local function PaintTime(self, now)
    local r = self._aura
    if not r then return end
    local rem = (r.duration > 0 and r.expiration > 0) and (r.expiration - now) or nil
    local fs = self._durText
    if fs then
        if rem and rem > 0 then
            fs:SetText(FormatDuration(self._durBinding, rem))
            local tc = self._durBinding.color
            if tc and tc.curve and tc.curve.Evaluate then
                local c = tc.curve:Evaluate(rem)
                if type(c) == "table" then fs:SetTextColor(c.r or 1, c.g or 1, c.b or 1, c.a or 1) end
            end
        else
            fs:SetText("")
        end
    end
    local bar = self._durBar
    if bar then
        if rem and rem > 0 then
            bar:SetMinMaxValues(0, r.duration)
            bar:SetValue(rem)
        else
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(1)
        end
    end
end

local timed = {}   -- shown buttons with a running duration
local ticker = CreateFrame("Frame")
ticker:Hide()
local tickElapsed = 0
ticker:SetScript("OnUpdate", function(self, elapsed)
    tickElapsed = tickElapsed + elapsed
    if tickElapsed < 0.1 then return end
    tickElapsed = 0
    local now = GetTime()
    for b in pairs(timed) do PaintTime(b, now) end
    if not next(timed) then self:Hide() end
end)

local function PaintButton(self, r)
    self._aura = r
    if not r then
        timed[self] = nil
        if self:IsShown() then self:Hide() end
        return
    end
    if self._icon then self._icon:SetTexture(r.icon) end
    if self._count then
        self._count:SetText((r.count and r.count > 1) and r.count or "")
    end
    local cd = self._cd
    if cd then
        if r.duration > 0 and r.expiration > 0 then
            cd:SetCooldown(r.expiration - r.duration, r.duration)
            cd:Show()
        else
            cd:Hide()
        end
    end
    PaintDispel(self, r)
    if r.duration > 0 and r.expiration > 0 and (self._durText or self._durBar) then
        timed[self] = true
        ticker:Show()
    else
        timed[self] = nil
    end
    PaintTime(self, GetTime())
    if not self:IsShown() then self:Show() end
end

local function OnEnter(self)
    local r = self._aura
    if not r then return end
    if self._tipHideCombat and InCombatLockdown() then return end
    GameTooltip:SetOwner(self, self._tipAnchor or "ANCHOR_BOTTOMLEFT")
    if r.enchantSlot then
        GameTooltip:SetInventoryItem("player", r.enchantSlot)
    else
        GameTooltip:SetUnitAura(r.unit, r.index, r.filter)
    end
    GameTooltip:Show()
end
local function OnLeave() GameTooltip:Hide() end
local function OnClick(self)
    local r = self._aura
    if not (r and self._cancel) or InCombatLockdown() then return end
    if r.enchantSlot then
        CancelItemTempEnchantment(r.enchantSlot == 16 and 1 or 2)
    elseif r.unit == "player" and not r.harmful then
        CancelUnitBuff("player", r.index, r.filter)
    end
end

local function NewButton(parent, initializeFrame)
    local b = CreateFrame("Button", nil, parent)
    for k, v in pairs(Button) do b[k] = v end
    b:SetSize(1, 1)
    b:SetScript("OnEnter", OnEnter)
    b:SetScript("OnLeave", OnLeave)
    b:SetScript("OnClick", OnClick)
    b:Hide()
    if initializeFrame then initializeFrame(b) end
    return b
end

-------------------------------------------------------------------------------
--  Flow layout
-------------------------------------------------------------------------------
local CENTER_H = { TOP = true, BOTTOM = true, CENTER = true }
local CENTER_V = { LEFT = true, RIGHT = true, CENTER = true }

-- EUI perf: the layout scratch lives here and is reused each call (Layout never
-- re-enters itself); item and line records come from pools.
--[==[
local function Layout(c)
    local axisV = c._axis == E.FlowLayoutAxis.Vertical
    local maxLine = c._maxLine or huge
    local items, lines = {}, {}
    local line = { len = 0, cross = 0, gap = 0 }
    lines[1] = line
    local prevGroup

    local function place(b, gl)
        local w, h = gl.elementWidth or 20, gl.elementHeight or gl.elementWidth or 20
        local along, cross = axisV and h or w, axisV and w or h
        local gap = 0
        if line.len > 0 then
            gap = (prevGroup == gl) and (gl.elementSpacing or 0) or (gl.groupSpacing or gl.elementSpacing or 0)
        end
        if line.len > 0 and (line.len + gap + along > maxLine
            or (prevGroup ~= gl and gl.forceNewLine)) then
            local lg = (prevGroup == gl) and (gl.lineSpacing or 0) or (gl.groupLineSpacing or gl.lineSpacing or 0)
            line = { len = 0, cross = 0, gap = lg }
            lines[#lines + 1] = line
            gap = 0
        end
        b:SetSize(w, h)
        items[#items + 1] = { b = b, line = line, pos = line.len + gap, along = along, crossSize = cross }
        line.len = line.len + gap + along
        if cross > line.cross then line.cross = cross end
        prevGroup = gl
    end

    for i = 1, #c._order do
        local g = c._order[i]
        local gl = g.layout or {}
        for j = 1, g.shown do place(g.buttons[j], gl) end
    end
]==]
local items, lines, itemPool, linePool = {}, {}, {}, {}
local axisV, maxLine, line, prevGroup
local NO_LAYOUT = {}

local function NewLine(gap)
    local ln = linePool[#lines + 1]
    if not ln then ln = {}; linePool[#lines + 1] = ln end
    ln.len, ln.cross, ln.gap, ln.offset = 0, 0, gap, nil
    lines[#lines + 1] = ln
    return ln
end

local function place(b, gl)
    local w, h = gl.elementWidth or 20, gl.elementHeight or gl.elementWidth or 20
    local along, cross = axisV and h or w, axisV and w or h
    local gap = 0
    if line.len > 0 then
        gap = (prevGroup == gl) and (gl.elementSpacing or 0) or (gl.groupSpacing or gl.elementSpacing or 0)
    end
    if line.len > 0 and (line.len + gap + along > maxLine
        or (prevGroup ~= gl and gl.forceNewLine)) then
        local lg = (prevGroup == gl) and (gl.lineSpacing or 0) or (gl.groupLineSpacing or gl.lineSpacing or 0)
        line = NewLine(lg)
        gap = 0
    end
    b:SetSize(w, h)
    local it = itemPool[#items + 1]
    if not it then it = {}; itemPool[#items + 1] = it end
    it.b, it.line, it.pos, it.along, it.crossSize = b, line, line.len + gap, along, cross
    items[#items + 1] = it
    line.len = line.len + gap + along
    if cross > line.cross then line.cross = cross end
    prevGroup = gl
end

local function Layout(c)
    axisV = c._axis == E.FlowLayoutAxis.Vertical
    maxLine = c._maxLine or huge
    wipe(items); wipe(lines)
    line = NewLine(0)
    prevGroup = nil

    for i = 1, #c._order do
        local g = c._order[i]
        local gl = g.layout or NO_LAYOUT
        for j = 1, g.shown do place(g.buttons[j], gl) end
    end

    -- line offsets along the cross axis
    local crossTotal, longest = 0, 0
    for i = 1, #lines do
        local ln = lines[i]
        if ln.len > 0 then
            if i > 1 then crossTotal = crossTotal + ln.gap end
            ln.offset = crossTotal
            crossTotal = crossTotal + ln.cross
            if ln.len > longest then longest = ln.len end
        end
    end

    local p = c._padding
    local contentW = axisV and crossTotal or longest
    local contentH = axisV and longest or crossTotal
    local W = contentW + p[1] + p[2]
    local H = contentH + p[3] + p[4]
    c:SetSize(W > 0 and W or 1, H > 0 and H or 1)

    local gh, gv = c._growH or FD.Right, c._growV or FD.Down
    local ap = c._anchorPoint or "TOPLEFT"
    for i = 1, #items do
        local it = items[i]
        local b, ln = it.b, it.line
        local w, h = b:GetWidth(), b:GetHeight()
        local x, y   -- top-left of the element inside the box, y downward
        if axisV then
            local col = ln.offset
            x = (gh == FD.Left) and (contentW - col - w) or col
            local start = (CENTER_V[ap] and (contentH - ln.len) / 2) or 0
            y = (gv == FD.Up) and (contentH - start - it.pos - h) or (start + it.pos)
        else
            local row = ln.offset
            y = (gv == FD.Up) and (contentH - row - h) or row
            local start = (CENTER_H[ap] and (contentW - ln.len) / 2) or 0
            x = (gh == FD.Left) and (contentW - start - it.pos - w) or (start + it.pos)
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", c, "TOPLEFT", p[1] + x, -(p[3] + y))
    end
end

-------------------------------------------------------------------------------
--  Containers
-------------------------------------------------------------------------------
local byUnit = {}           -- unit -> { [container] = true }
local Container = {}

local function SortOrder(c)
    local o = c._order
    tsort(o, function(a, b)
        local la = (a.layout and a.layout.layoutIndex) or a.seq
        local lb = (b.layout and b.layout.layoutIndex) or b.seq
        if la ~= lb then return la < lb end
        return a.seq < b.seq
    end)
end

local function NextSeq(c) c._seq = c._seq + 1; return c._seq end

function Container:AddAuraGroup(key, filter, opts)
    opts = opts or {}
    local g = {
        key = key, filter = filter, max = opts.maxFrameCount or 0,
        sortMethod = opts.sortMethod, sortDirection = opts.sortDirection,
        cand = Cand(opts.candidateFilters), init = opts.initializeFrame,
        layout = opts.layout or {}, buttons = {}, shown = 0, seq = NextSeq(self),
    }
    self._groups[key] = g
    self._order[#self._order + 1] = g
    SortOrder(self)
    self:_Dirty()
    return g
end

function Container:HasAuraGroup(key) return self._groups[key] ~= nil end

function Container:AddAuraSlot(key, filter, opts)
    opts = opts or {}
    local s = {
        key = key, filter = filter, sortMethod = opts.sortMethod, sortDirection = opts.sortDirection,
        cand = Cand(opts.candidateFilters),
    }
    s.button = NewButton(self, opts.initializeFrame)
    self._slots[key] = s
    self._slotOrder[#self._slotOrder + 1] = s
    self:_Dirty()
    return s.button
end

function Container:AddItemEnchantment(slot, opts)
    opts = opts or {}
    local g = self._enchant
    if not g then
        g = { key = "\001enchant", enchant = true, max = 0, slots = {}, buttons = {}, shown = 0,
              layout = {}, seq = -1 }
        self._enchant = g
        self._order[#self._order + 1] = g
        SortOrder(self)
        E.WatchEnchants(self)
    end
    g.slots[#g.slots + 1] = { slot = slot, hidePermanent = opts.hidePermanent }
    local b = NewButton(self, opts.initializeFrame)
    g.buttons[#g.buttons + 1] = b
    g.max = #g.buttons
    self:_Dirty()
    return b
end

function Container:SetItemEnchantmentLayout(layout)
    local g = self._enchant
    if not g then return end
    g.layout = layout or {}
    if layout and layout.layoutIndex == nil then
        g.seq = (layout.placement == E.EnchantPlacement.AfterAuraGroups) and 1e9 or -1
    end
    SortOrder(self)
    self:_Dirty()
end

function Container:SetItemEnchantmentSortMethod(_, direction)
    if self._enchant then self._enchant.sortDirection = direction; self:_Dirty() end
end

local function Group(c, key) return c._groups[key] end
function Container:SetAuraGroupMaxFrameCount(key, n)
    local g = Group(self, key); if g then g.max = n or 0; self:_Dirty() end
end
function Container:SetAuraGroupLayout(key, layout)
    local g = Group(self, key); if g then g.layout = layout or {}; SortOrder(self); self:_Dirty() end
end
function Container:SetAuraGroupCandidateFilters(key, cf)
    local g = Group(self, key); if g then g.cand = Cand(cf); self:_Dirty() end
end
function Container:SetAuraGroupSortMethod(key, m, dir)
    local g = Group(self, key); if g then g.sortMethod, g.sortDirection = m, dir; self:_Dirty() end
end
function Container:SetAuraGroupFilterString(key, f)
    local g = Group(self, key); if g then g.filter = f; self:_Dirty() end
end
function Container:SetAuraSlotFilterString(key, f)
    local s = self._slots[key]; if s then s.filter = f; self:_Dirty() end
end
function Container:SetAuraSlotCandidateFilters(key, cf)
    local s = self._slots[key]; if s then s.cand = Cand(cf); self:_Dirty() end
end
function Container:SetAuraProcessingPolicy() end

function Container:SetFlowLayoutAnchorPoint(p) self._anchorPoint = p; self:_Dirty() end
function Container:SetFlowLayoutGrowthDirection(h, v) self._growH, self._growV = h, v; self:_Dirty() end
function Container:SetFlowLayoutPadding(l, r, t, b) self._padding = { l or 0, r or 0, t or 0, b or 0 }; self:_Dirty() end
function Container:SetFlowLayoutMaximumLineSize(n) self._maxLine = n; self:_Dirty() end
function Container:SetFlowLayoutAxis(a) self._axis = a; self:_Dirty() end

function Container:SetUnit(unit)
    local old = self._unit
    if old == unit then return end
    if old and byUnit[old] then byUnit[old][self] = nil end
    self._unit = unit
    if unit then
        byUnit[unit] = byUnit[unit] or setmetatable({}, { __mode = "k" })
        if self._enabled then byUnit[unit][self] = true end
    end
    self:_Dirty()
end
function Container:GetUnit() return self._unit end
-- Disabled (pooled/parked) containers leave their unit's refresh set and hide.
function Container:SetEnabled(on)
    on = on and true or false
    if self._enabled == on then return end
    self._enabled = on
    local unit = self._unit
    if unit and byUnit[unit] then byUnit[unit][self] = on or nil end
    if on then self:Show(); self:_Dirty() else self:Hide() end
end
function Container:IsEnabled() return self._enabled end
function Container:UpdateAllAuras() self:_Dirty() end

local dirty = {}
local pump = CreateFrame("Frame")
pump:Hide()

function Container:_Dirty()
    dirty[self] = true
    pump:Show()
end

local function Collect(unit, filter, cand, method, direction, out)
    local p = ParseFilter(filter)
    local src = GetScan(unit)[p.base]
    wipe(out)
    for i = 1, #src do
        local r = src[i]
        if PassesFilter(r, p) and PassesCandidates(r, cand) then out[#out + 1] = r end
    end
    SortList(out, method, direction)
    return out
end

local scratch = {}
local enchantRecs = {}

local function EnchantRecords(g)
    local out = {}
    local hasMH, mhExp, mhCharges, hasOH, ohExp, ohCharges = GetWeaponEnchantInfo()
    local now = GetTime()
    for i = 1, #g.slots do
        local s = g.slots[i]
        local has, exp, charges
        if s.slot == E.EnchantSlot.MainHand then has, exp, charges = hasMH, mhExp, mhCharges
        elseif s.slot == E.EnchantSlot.OffHand then has, exp, charges = hasOH, ohExp, ohCharges end
        if has then
            local rem = (exp or 0) / 1000
            local rec = enchantRecs[s.slot] or {}
            enchantRecs[s.slot] = rec
            rec.enchantSlot = s.slot
            rec.icon = GetInventoryItemTexture("player", s.slot)
            rec.count = charges or 0
            rec.duration = rem > 0 and math.max(rec.duration or 0, rem) or 0
            rec.expiration = rem > 0 and (now + rem) or 0
            rec.harmful, rec.fromPlayer, rec.unit = false, true, "player"
            out[#out + 1] = rec
        end
    end
    if g.sortDirection == E.SortDirection.Reverse then
        for i = 1, floor(#out / 2) do out[i], out[#out + 1 - i] = out[#out + 1 - i], out[i] end
    end
    return out
end

local function Refresh(c)
    local unit = c._unit
    local live = unit and UnitExists(unit)
    -- slots: the best match each
    for i = 1, #c._slotOrder do
        local s = c._slotOrder[i]
        local r = live and Collect(unit, s.filter, s.cand, s.sortMethod, s.sortDirection, scratch)[1] or nil
        PaintButton(s.button, r)
    end
    -- groups
    for i = 1, #c._order do
        local g = c._order[i]
        local list
        if g.enchant then
            list = (unit == "player") and EnchantRecords(g) or wipe(scratch)
        else
            list = live and Collect(unit, g.filter, g.cand, g.sortMethod, g.sortDirection, scratch) or wipe(scratch)
        end
        local n = math.min(#list, g.max or 0)
        for j = 1, n do
            local b = g.buttons[j]
            if not b then
                b = NewButton(c, g.init)
                g.buttons[j] = b
            end
            PaintButton(b, list[j])
        end
        for j = n + 1, #g.buttons do PaintButton(g.buttons[j], nil) end
        g.shown = n
    end
    Layout(c)
end

-- Refresh every dirty container now (normally the next frame does it).
function E.Flush()
    pump:Hide()
    scanStamp = scanStamp + 1
    for c in pairs(dirty) do
        dirty[c] = nil
        Refresh(c)
    end
end
pump:SetScript("OnUpdate", E.Flush)

local function DirtyUnit(unit)
    local set = byUnit[unit]
    if not set then return end
    for c in pairs(set) do c:_Dirty() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("UNIT_AURA")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("PLAYER_FOCUS_CHANGED")
events:RegisterEvent("UNIT_PET")
events:RegisterEvent("PARTY_MEMBERS_CHANGED")
events:RegisterEvent("RAID_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("UNIT_INVENTORY_CHANGED")
local enchantWatchers = setmetatable({}, { __mode = "k" })
events:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_AURA" then
        DirtyUnit(unit)
    elseif event == "PLAYER_TARGET_CHANGED" then
        DirtyUnit("target"); DirtyUnit("targettarget")
    elseif event == "PLAYER_FOCUS_CHANGED" then
        DirtyUnit("focus")
    elseif event == "UNIT_PET" then
        DirtyUnit(unit == "player" and "pet" or (unit and unit .. "pet"))
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if unit == "player" then for c in pairs(enchantWatchers) do c:_Dirty() end end
    else
        for u in pairs(byUnit) do DirtyUnit(u) end
    end
end)

-- Weapon enchants fire no event when they tick down or run out: poll the few
-- containers that show them.
local enchantPoll = CreateFrame("Frame")
local pollElapsed = 0
enchantPoll:SetScript("OnUpdate", function(_, elapsed)
    pollElapsed = pollElapsed + elapsed
    if pollElapsed < 1 then return end
    pollElapsed = 0
    for c in pairs(enchantWatchers) do
        if c:IsVisible() then c:_Dirty() end
    end
end)
function E.WatchEnchants(c) enchantWatchers[c] = true end

-- Units without UNIT_AURA coverage (targettarget, focustarget, ...) refresh on a slow poll.
local POLLED = { targettarget = true, focustarget = true, pettarget = true }
local slowElapsed = 0
enchantPoll:HookScript("OnUpdate", function(_, elapsed)
    slowElapsed = slowElapsed + elapsed
    if slowElapsed < 0.5 then return end
    slowElapsed = 0
    for u in pairs(POLLED) do DirtyUnit(u) end
end)

function E.NewContainer(parent)
    local c = CreateFrame("Frame", nil, parent)
    for k, v in pairs(Container) do c[k] = v end
    c._groups, c._order, c._slots, c._slotOrder = {}, {}, {}, {}
    c._padding = { 0, 0, 0, 0 }
    c._seq = 0
    c._enabled = true
    c:SetSize(1, 1)
    return c
end
