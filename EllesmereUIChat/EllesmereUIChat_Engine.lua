if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EllesmereUIChat_Engine.lua  (3.3.5a)
--
--  Message display on Blizzard's own chat frames. Retail mirrors every window
--  into an addon message frame to stay clear of secret values and secure-chain
--  taint; 3.3.5 has neither, so ChatFrameN renders its own text and this file
--  only adds:
--    - an AddMessage wrapper per frame (channel abbreviations, class-colored
--      names, Timestamp All Messages; session-history, tab and idle observers)
--    - fonts with the Line Spacing setting, and a wheel handler (Shift =
--      top/bottom, Ctrl = page)
--  The rest of the module calls the same ECHAT.Engine* API as on retail; the
--  calls that only served the mirrored frames are no-ops here.
-------------------------------------------------------------------------------
local _, ns = ...
local EUI = _G.EllesmereUI
if not EUI then return end

local ECHAT = ns.ECHAT
if not ECHAT then return end

local CFD = EUI._chatCFD
if not CFD then return end

-- Integrated chat frame -> its original AddMessage. Published as
-- ns._chatWins: copy chat and session history ask it whether a frame is ours.
local ORIG = {}
ns._chatWins = ORIG

local _abbrevOn = false     -- Shortened Channel Names user setting
local _stampAllOn = false   -- Timestamp All Messages user setting (resolved)
local _stampFmt = nil       -- its resolved format string
local _protActive = false   -- no protected chat content on 3.3.5

-------------------------------------------------------------------------------
--  Fonts: family/outline are our settings, per-window size stays Blizzard's
--  (right-click tab -> Font Size). 3.3.5 has no font families: one file per
--  frame, with the window's line spacing.
-------------------------------------------------------------------------------
-- The user's extra gap between lines (Font Settings cog: Line Spacing), in
-- PHYSICAL pixels: the client snaps a font's line height to whole pixels, so a
-- gap in UI units would round differently inside and between messages. The
-- pixel size is read live from the window's own effective scale.
local function PixelSize(id)
    local _, physH = EllesmereUI.GetScreenSize()
    local cf = _G["ChatFrame" .. id]
    local scale = (cf and cf.GetEffectiveScale and cf:GetEffectiveScale())
        or (UIParent and UIParent:GetEffectiveScale())
    if not physH or physH <= 0 or not scale or scale <= 0 then return nil end
    return 768 / physH / scale
end
-- Spacing in UI units for one window. Off (the default) it is the pad
-- untouched; on, the pad is rounded to whole pixels too.
local function LineSpacing(id, pad)
    pad = pad or 0
    local cfg = ECHAT.DB and ECHAT.DB()
    local px = cfg and tonumber(cfg.lineSpacing) or 0
    if px <= 0 then return pad end
    local unit = PixelSize(id)
    if not unit then return pad + px end
    return (math.floor(pad / unit + 0.5) + px) * unit
end
local appliedGap = {} -- window id -> LineSpacing(id) as of its last font pass
function ECHAT.EngineFontFamily() return nil end

function ECHAT.EngineSetFrameFont(frame, id, font, size, flags)
    appliedGap[id] = LineSpacing(id)
    frame:SetFont(font, size, flags or "")
    if frame.SetSpacing then frame:SetSpacing(appliedGap[id]) end
end

-- A UI scale, resolution or chat frame scale change moves the pixel size, so
-- the same pixel count is a different spacing in UI units. Re-font only when
-- it moved.
function ECHAT.EngineRefreshLineSpacing()
    for id, gap in pairs(appliedGap) do
        if LineSpacing(id) ~= gap then
            if ECHAT.ApplyFonts then ECHAT.ApplyFonts() end
            return
        end
    end
end
function ECHAT.EngineApplyFontTo(cf)
    local font = ECHAT.EngineFontProvider and ECHAT.EngineFontProvider()
    local size = ECHAT.EngineFontSizeProvider and ECHAT.EngineFontSizeProvider(cf:GetID())
    local flags = ECHAT.EngineOutlineProvider and ECHAT.EngineOutlineProvider()
    if font and size then
        ECHAT.EngineSetFrameFont(cf, cf:GetID(), font, size, flags)
        cf:SetShadowOffset(1, -1)
        cf:SetShadowColor(0, 0, 0, 0.8)
    end
end

function ECHAT.EngineApplyFonts()
    for cf in pairs(ORIG) do ECHAT.EngineApplyFontTo(cf) end
end

-------------------------------------------------------------------------------
--  Shortened channel names (opt-in). The transform composes OUR display
--  copy; the zone-alignment write-back then lands the identical form in
--  Blizzard's stored entry, so its invisible hit-zones lay out the same
--  shortened text within lines and across wraps. (A field-replaced
--  cf.AddMessage remains the taint class this engine exists to eliminate --
--  the write-back rewrites a stored VALUE after the secure handler has
--  fully run, never the handler chain itself; rewriting the CHAT_*_GET
--  globals stays field-proven poison.) Matching is on the channel hyperlink
--  KEYWORD (|Hchannel:party|h[...]|h), locale-independent, plain substring
--  scanning. Secret lines pass through whole.
-------------------------------------------------------------------------------

local CHANNEL_ABBR_LOOKUP = {
    PARTY                = "P",
    PARTY_LEADER         = "PL",
    PARTY_GUIDE          = "PG",
    RAID                 = "R",
    GUILD                = "G",
    BATTLEGROUND         = "BG",
    INSTANCE_CHAT        = "I",
    -- Unverified keywords stay out (OFFICER, RAID_LEADER, leader variants):
    -- an unmatched keyword is a silent pass-through, never an error.
}

-- World channels use hyperlink keyword "channel:<N>": 1=General, 2=Trade,
-- 22=LocalDefense, 23=WorldDefense, 26=LookingForGroup. By default they show
-- their channel number (what "/1" types); the Use Letters cog option paints
-- these letters instead. A number with no letter stays a number either way.
local WORLD_CHANNEL_LETTERS = {
    ["1"]  = "Ge",
    ["2"]  = "T",
    ["22"] = "LD",
    ["23"] = "WD",
    ["26"] = "LFG",
}
local _abbrevLetters = false  -- Shortened Channel Names > Use Letters user setting

local function ShortChannelReplacer(hyperlinkTarget)
    local abbr = CHANNEL_ABBR_LOOKUP[hyperlinkTarget:upper()]
    if not abbr then
        local channelNum = hyperlinkTarget:match("^channel:(%d+)$")
        if channelNum then
            abbr = (_abbrevLetters and WORLD_CHANNEL_LETTERS[channelNum]) or channelNum
        end
    end
    if not abbr then return nil end
    return "|Hchannel:" .. hyperlinkTarget .. "|h[" .. abbr .. "]|h"
end

local function AbbreviateChannelText(text)
    local HDR, HDR_LEN = "|Hchannel:", 10
    local pieces, pos, n = {}, 1, 0
    local searchPos = 1
    while true do
        local hStart = text:find(HDR, searchPos, true)
        if not hStart then break end
        local keyStart = hStart + HDR_LEN
        local hEnd = text:find("|h", keyStart, true)
        if not hEnd then break end
        local bracketStart = hEnd + 2
        if text:sub(bracketStart, bracketStart) ~= "[" then
            searchPos = bracketStart
        else
            local closeBracket = text:find("]|h", bracketStart, true)
            if not closeBracket then break end
            local hyperlinkTarget = text:sub(keyStart, hEnd - 1)
            local replacement = ShortChannelReplacer(hyperlinkTarget)
            local segmentEnd = closeBracket + 2
            n = n + 1
            pieces[n] = text:sub(pos, hStart - 1)
            n = n + 1
            pieces[n] = replacement or text:sub(hStart, segmentEnd)
            pos = segmentEnd + 1
            searchPos = pos
        end
    end
    n = n + 1
    pieces[n] = text:sub(pos)
    return table.concat(pieces)
end

function ECHAT.EngineSetChannelAbbrev(on)
    _abbrevOn = on == true
end
function ECHAT.EngineSetChannelAbbrevLetters(on)
    _abbrevLetters = on == true
end

-------------------------------------------------------------------------------
--  Class-colored names in message BODIES (opt-in). Names of current group or
--  raid members found in the text of Say/Yell/Party/Raid lines get wrapped in
--  their class color -- on OUR display copy only, same lane as the channel
--  abbreviations. The roster registry is event-driven and registered ONLY
--  while the feature is on; off = one boolean per line. Matching is
--  case-insensitive on whole words, skips every escape span (color codes,
--  hyperlink target AND label, textures/atlases), and preserves the typed
--  casing -- only color codes are inserted around it.
-------------------------------------------------------------------------------
local CCN_EVENTS = {
    CHAT_MSG_SAY = true, CHAT_MSG_YELL = true,
    CHAT_MSG_PARTY = true, CHAT_MSG_PARTY_LEADER = true,
    CHAT_MSG_RAID = true, CHAT_MSG_RAID_LEADER = true,
    CHAT_MSG_RAID_WARNING = true,
}
ns._chatCCNEvents = CCN_EVENTS -- read only, for Click to Edit Anything's name parts

local _ccnOn = false
local ROSTER_LOW = {} -- lowered short name -> class colorStr ("ffrrggbb")

local function RosterAdd(unit, colors)
    if not UnitExists(unit) then return end
    local name = UnitName(unit)
    if type(name) ~= "string" or name == "" then return end
    local class = (UnitClassBase and UnitClassBase(unit)) or select(2, UnitClass(unit))
    local c = class and colors[class]
    if c and c.colorStr then
        ROSTER_LOW[name:lower()] = c.colorStr
    end
end

local function RebuildRoster()
    wipe(ROSTER_LOW)
    local colors = _G.RAID_CLASS_COLORS
    if not colors then return end
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            RosterAdd("raid" .. i, colors)
        end
    else
        RosterAdd("player", colors)
        for i = 1, 4 do
            RosterAdd("party" .. i, colors)
        end
    end
end

local rosterFrame = CreateFrame("Frame")
local _rosterQueued = false
local function QueueRosterRebuild()
    if _rosterQueued then return end
    _rosterQueued = true
    C_Timer.After(0, function()
        _rosterQueued = false
        RebuildRoster()
    end)
end
rosterFrame:SetScript("OnEvent", QueueRosterRebuild)

function ECHAT.EngineSetClassColorNames(on)
    _ccnOn = on == true
    if _ccnOn then
        rosterFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
        rosterFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
        -- Synchronous: the login backfill and the option toggle's retroactive
        -- window rebuild run the transform before any deferred tick fires.
        RebuildRoster()
    else
        rosterFrame:UnregisterAllEvents()
        wipe(ROSTER_LOW)
    end
end

-- Escape spans the name scanner must never touch. Hyperlinks are protected
-- through their LABEL too: corrupting a |H target breaks the link, and
-- sender-name labels are already colored by Blizzard's own composer.
-- Scratch arrays are file-scope reuse (no per-line table churn).
local _protS, _protE = {}, {}
local _hitS, _hitE, _hitC = {}, {}, {}

local function CollectProtected(text)
    local n, pos = 0, 1
    while true do
        local p = text:find("|", pos, true)
        if not p then break end
        local c = text:sub(p + 1, p + 1)
        local e
        if c == "c" then
            if text:sub(p + 2, p + 2) == "n" then
                -- |cnCOLORNAME: variable-length named-color form
                local colon = text:find(":", p + 3, true)
                e = colon or (p + 2)
            else
                e = p + 9 -- |cAARRGGBB
            end
        elseif c == "r" then
            e = p + 1
        elseif c == "H" then
            local h1 = text:find("|h", p + 2, true)
            local h2 = h1 and text:find("|h", h1 + 2, true)
            e = (h2 and h2 + 1) or (h1 and h1 + 1) or (p + 1)
        elseif c == "T" or c == "A" then
            local close = text:find(c == "T" and "|t" or "|a", p + 2, true)
            e = (close and close + 1) or (p + 1)
        elseif c == "|" then
            e = p + 1 -- escaped pipe
        else
            pos = p + 1
        end
        if e then
            n = n + 1
            _protS[n] = p
            _protE[n] = e
            pos = e + 1
        end
    end
    return n
end

-- Word boundary on raw bytes: ASCII letters/digits and every UTF-8 byte
-- (>= 128) count as word characters, so accented names stay whole.
local function IsBoundary(text, idx)
    if idx < 1 or idx > #text then return true end
    local b = text:byte(idx)
    if b >= 128 then return false end
    if b >= 48 and b <= 57 then return false end
    if b >= 65 and b <= 90 then return false end
    if b >= 97 and b <= 122 then return false end
    return true
end

local function ColorRosterNames(text)
    if next(ROSTER_LOW) == nil then return text end
    local lower = text:lower()
    local nProt = CollectProtected(text)
    local nHits = 0
    for nameLow, colorStr in pairs(ROSTER_LOW) do
        local nameLen = #nameLow
        local from = 1
        while true do
            local s = lower:find(nameLow, from, true)
            if not s then break end
            local e = s + nameLen - 1
            from = e + 1
            if IsBoundary(text, s - 1) and IsBoundary(text, e + 1) then
                local blocked = false
                for i = 1, nProt do
                    if s <= _protE[i] and e >= _protS[i] then
                        blocked = true
                        break
                    end
                end
                if not blocked then
                    nHits = nHits + 1
                    _hitS[nHits] = s
                    _hitE[nHits] = e
                    _hitC[nHits] = colorStr
                end
            end
        end
    end
    if nHits == 0 then return text end
    -- Insertion sort by start position (hit counts are tiny).
    for i = 2, nHits do
        local s, e, c = _hitS[i], _hitE[i], _hitC[i]
        local j = i - 1
        while j >= 1 and _hitS[j] > s do
            _hitS[j + 1], _hitE[j + 1], _hitC[j + 1] = _hitS[j], _hitE[j], _hitC[j]
            j = j - 1
        end
        _hitS[j + 1], _hitE[j + 1], _hitC[j + 1] = s, e, c
    end
    local pieces, np, pos = {}, 0, 1
    for i = 1, nHits do
        local s, e = _hitS[i], _hitE[i]
        if s >= pos then
            np = np + 1; pieces[np] = text:sub(pos, s - 1)
            np = np + 1; pieces[np] = "|c"
            np = np + 1; pieces[np] = _hitC[i]
            np = np + 1; pieces[np] = text:sub(s, e)
            np = np + 1; pieces[np] = "|r"
            pos = e + 1
        end
    end
    np = np + 1
    pieces[np] = text:sub(pos)
    return table.concat(pieces)
end

-- Shared by the live tail and the rebuild path, so rebuilt windows keep
-- their transforms. Secret check FIRST (doctrine), then cheap pre-checks so
-- untouched lines cost one plain find / one set lookup. Backfilled session
-- history passes no event, so name coloring never runs there (stored lines
-- were captured in display form already).
local function DisplayText(msg, event)
    if not _abbrevOn and not _ccnOn then return msg end
    if type(msg) ~= "string" then return msg end
    if _abbrevOn and not _protActive and msg:find("|Hchannel:", 1, true) then
        msg = AbbreviateChannelText(msg)
    end
    if _ccnOn and event ~= nil
        and CCN_EVENTS[event] then
        msg = ColorRosterNames(msg)
    end
    return msg
end

-------------------------------------------------------------------------------
--  Timestamp All Messages (opt-in). Blizzard's formatter stamps ONLY ordinary
--  player chat and pings (verified against its MessageEventHandler source);
--  system/loot/achievement/BG/BN-toast branches and direct AddMessage calls
--  (addon prints) are never stamped. This transform stamps OUR display copy
--  of any line that arrives without one -- same lane as the channel
--  abbreviations; the zone-alignment write-back then lands the identical
--  form in Blizzard's stored entry.
--  Secret lines pass through whole (concat on secrets errors; those are
--  player messages, which Blizzard already stamps). Session history composes
--  cleanly: its capture stripper removes ANY leading stamp (ours or baked)
--  and replay re-derives the prefix from the stored serverTime.
-------------------------------------------------------------------------------
function ECHAT.EngineSetStampAll(on, fmt)
    if on == true and type(fmt) == "string" and fmt ~= "" then
        _stampAllOn, _stampFmt = true, fmt
    else
        _stampAllOn, _stampFmt = false, nil
    end
end

-- Same prefix patterns as the session-history stripper (keep in sync): any
-- line already starting with a rendered stamp is left alone, so Blizzard's
-- baked stamps never double up.
local function HasTimestampPrefix(msg)
    return msg:find("^%d%d?:%d%d:%d%d%s*[AP]M%s") ~= nil
        or msg:find("^%d%d?:%d%d:%d%d%s") ~= nil
        or msg:find("^%d%d?:%d%d%s*[AP]M%s") ~= nil
        or msg:find("^%d%d?:%d%d%s") ~= nil
end

-- when: server time for the stamp; nil = now. date() (not BetterDate) to
-- match the session-history replay prefix exactly.
local function StampDisplay(msg, when)
    -- Dormant in protected content, same as the abbreviations: secret lines
    -- can never be rewritten into the buffer, so the transforms stand down
    -- whole and both surfaces stay raw-aligned.
    if not _stampAllOn or _protActive then return msg end
    if type(msg) ~= "string" then return msg end
    if msg == "" then return msg end
    if HasTimestampPrefix(msg) then return msg end
    local ok, ts = pcall(date, _stampFmt, when and math.floor(when) or nil)
    if ok and type(ts) == "string" and ts ~= "" then
        return ts .. msg
    end
    return msg
end

local EngineTailObserver -- optional (session history)
local EngineTabObserver  -- optional (tab strip flash/unread)
local EngineIdleObserver -- optional (idle fade wake)

function ECHAT.EngineSetTailObserver(fn) EngineTailObserver = fn end
function ECHAT.EngineSetTabObserver(fn) EngineTabObserver = fn end
function ECHAT.EngineSetIdleObserver(fn) EngineIdleObserver = fn end

-------------------------------------------------------------------------------
--  AddMessage wrapper. 3.3.5 sets the global `event` while a chat event
--  handler runs, which is what the name coloring and the tab flash read.
-------------------------------------------------------------------------------
local function Wrapped(cf, msg, r, g, b, id, ...)
    local ev = _G.event
    if type(ev) ~= "string" or ev:sub(1, 9) ~= "CHAT_MSG_" then ev = nil end
    local display = StampDisplay(DisplayText(msg, ev))
    ORIG[cf](cf, display, r, g, b, id, ...)
    if EngineTailObserver then EngineTailObserver(cf, display, r, g, b, id, ev) end
    if EngineTabObserver then EngineTabObserver(cf, ev) end
    if EngineIdleObserver then EngineIdleObserver(cf, ev, id) end
    local fs = ECHAT.SB_FlashSync
    if fs then fs() end
end

local function ChatFrameWheel(cf, delta)
    local up = delta > 0
    if IsShiftKeyDown() then
        if up then cf:ScrollToTop() else cf:ScrollToBottom() end
    elseif IsControlKeyDown() then
        if up then cf:PageUp() else cf:PageDown() end
    else
        for _ = 1, 3 do
            if up then cf:ScrollUp() else cf:ScrollDown() end
        end
    end
    local fs = ECHAT.SB_FlashSync
    if fs then fs() end
end

local function IntegrateChatFrame(cf)
    if ORIG[cf] then return end
    ORIG[cf] = cf.AddMessage
    cf.AddMessage = Wrapped
    cf:SetScript("OnMouseWheel", ChatFrameWheel)
    cf:EnableMouseWheel(true)
    ECHAT.EngineApplyFontTo(cf)
end

function ECHAT.EngineIntegrateAll()
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local cf = _G["ChatFrame" .. i]
        if cf and CFD(cf).bg then IntegrateChatFrame(cf) end
    end
end

-------------------------------------------------------------------------------
--  Public helpers for the rest of the module
-------------------------------------------------------------------------------
function ECHAT.EngineIsScrolled(cf)
    return (cf and cf.AtBottom and not cf:AtBottom()) and true or false
end

function ECHAT.EngineScrollToBottom(cf)
    cf = cf or _G.ChatFrame1
    if cf then cf:ScrollToBottom() end
end

-- Battle.net links carry a session-scoped presence id: a replayed one would
-- resolve against the new session's table.
local function StripBNetLinks(text)
    if type(text) ~= "string" then return text end
    return (text:gsub("|HBNplayer:.-|h(.-)|h", "%1"))
end
-- Session history replay through the original AddMessage, so it is not
-- observed again (3.3.5: AddMessage's 6th argument back-fills at the top).
function ECHAT.EngineBackfillLine(cf, text, r, g, b, id)
    local add = ORIG[cf]
    if not add then return false end
    add(cf, StripBNetLinks(DisplayText(text)), r, g, b, id, true)
    return true
end

-- Copy chat: Blizzard's buffer (GetMessageInfo returns the text first).
function ECHAT.EngineGetMessageLines(cf, out)
    local n = cf:GetNumMessages()
    for i = 1, n do out[#out + 1] = (cf:GetMessageInfo(i)) end
    return n
end

-- Full-hide passthrough: Blizzard's text is the display, so it hides by alpha.
function ECHAT.EngineSetPassthrough(on)
    for cf in pairs(ORIG) do cf:SetAlpha(on and 0 or 1) end
end

-- Mirrored-frame plumbing with nothing to do on 3.3.5.
local noop = function() end
ECHAT.EngineLayoutWindows = noop
ECHAT.EngineLayoutWindow = noop
ECHAT.EngineLevelWindow = noop
ECHAT.EngineUpdateCombatLogHost = noop
ECHAT.EngineQueueRebuildAll = noop
ECHAT.EngineRebuildWindow = noop
