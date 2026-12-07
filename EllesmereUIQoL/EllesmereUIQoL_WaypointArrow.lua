if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EllesmereUIQoL_WaypointArrow.lua
--  Waypoint Arrow: a movable arrow, in the style you pick, turned toward the
--  tracked map pin (EllesmereUIQoL_MapPins.lua) or, while you are a ghost,
--  your corpse, with the distance under it. Up is straight ahead of your
--  character. The bearing comes from where the destination and you are in
--  world yards (the pins' map data) and from the way you face; on another
--  continent there is none and the arrow hides.
--  No event reports your facing or your position, so a frame shown only while
--  something is tracked reads them: the facing each frame, the position 20
--  times a second.
-------------------------------------------------------------------------------
local _, ns = ...

local Pins = ns.Pins
local PI, TWO_PI = math.pi, 2 * math.pi

-- The arrow's styles, all pointing up unrotated. Our own art is a 64px square,
-- white with a dark edge, so the vertex color (Paint) tints it. The options
-- list them in STYLE_ORDER.
local ARROW_DIR = "Interface\\AddOns\\EllesmereUIQoL\\Media\\Arrows\\"
local STYLES = {
    dart     = { label = "Dart",     file = "dart.tga" },
    arrow    = { label = "Arrow",    file = "arrow.tga" },
    swept    = { label = "Swept",    file = "swept.tga" },
    bold     = { label = "Bold",     file = "bold.tga" },
    slim     = { label = "Slim",     file = "slim.tga" },
}
local STYLE_ORDER = { "dart", "arrow", "swept", "bold", "slim" }

local BOX_PAD = 24           -- the box unlock mode moves is this much wider than the arrow
local TEXT_H = 14            -- and this much taller again: the distance under the arrow
local TICK = 0.05            -- seconds between position reads
local NEAR = 5               -- yards: standing on the destination
-- On course: within about 9 degrees of dead ahead, until past about 11.
local COURSE_IN, COURSE_OUT = 0.16, 0.20
local DEFAULT_POS = { point = "CENTER", relPoint = "CENTER", x = 0, y = 220 }


-- Settings follow profiles, as every element Quality of Life draws on screen:
-- the profile's own waypointArrow table (EllesmereUI.QoLExtrasGet / Set),
-- else the account-wide EllesmereUIDB.waypointArrow a build before kept; the
-- first write in a profile copies that one into the profile (so a key the
-- profile's table leaves unset reads these, never the old table). pos is where
-- unlock mode put the arrow. Read never creates the table, and nothing reads
-- it as the file loads (the profile store is not readable then).
local DEFAULTS = {
    enabled   = false,
    style     = "dart",    -- a key of STYLES
    size      = 40,        -- the arrow's longer side
    colorMode = "accent",  -- the arrow takes your accent color, or "custom": color
    color     = { r = 1, g = 1, b = 1 },
    onCourse  = false,     -- white until you face the destination, then its color
}
local NONE = {}
local function Read()
    return EllesmereUI.QoLExtrasGet("waypointArrow") or NONE
end
local function Cfg()
    local old = EllesmereUIDB and EllesmereUIDB.waypointArrow
    local c = EllesmereUI.QoLExtrasGet("waypointArrow")
    if not c or c == old then
        c = old and CopyTable(old) or {}
        EllesmereUI.QoLExtrasSet("waypointArrow", c)
    end
    return c
end
local function Get(key)
    local v = Read()[key]
    if v == nil then return DEFAULTS[key] end
    return v
end
local function Enabled()
    return Get("enabled") == true
end
-- The saved style, or the default in place of one that no longer exists.
local function Style()
    local key = Get("style")
    return STYLES[key] and key or DEFAULTS.style
end
local function SavedPos()
    local pos = Read().pos
    return pos and pos.point and pos or DEFAULT_POS
end
local function BoxSize()
    local w = Get("size") + BOX_PAD
    return w, w + TEXT_H
end

-- Inert until the feature turns on.
local eventFrame = CreateFrame("Frame")
local holder, arrow, text, driver
local rangeFormat         -- the distance with a short unit (Build)
local tracking            -- something is tracked: the driver runs
local corpseC, corpseE, corpseN  -- your corpse in world yards, read while you are a ghost
local bearing             -- to the destination, clockwise from north; nil with no position
local dist                -- yards to it; nil when unknown
local away = true         -- not there yet: the arrow may show
local sinceTick = 0       -- seconds since the last position read
local shown, hasText = false, false  -- arrow and distance visibility applied
local lastYards           -- distance written
local lastRot             -- rotation applied
local course              -- whether the last pass found you on course
local registered          -- the unlock element

local function Place()
    if not holder then return end
    local pos = SavedPos()
    holder:ClearAllPoints()
    holder:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
end

-- Everything the style and the Size setting dress: at build and on each change.
local function Layout()
    local boxW, boxH = BoxSize()
    holder:SetSize(boxW, boxH)
    local style, size = STYLES[Style()], Get("size")
    arrow:SetTexture(ARROW_DIR .. style.file)
    arrow:SetSize(size, size)
    arrow:ClearAllPoints()
    arrow:SetPoint("CENTER", holder, "TOP", 0, -boxW / 2)
end

-- The arrow's color (your accent color, or the custom one), or white while
-- Highlight When On Course waits for you to face the destination: at build,
-- on an accent or setting change, and each time you come on or go off course.
local function Paint()
    if course == false and Get("onCourse") then
        arrow:SetVertexColor(1, 1, 1)
    elseif Get("colorMode") == "custom" then
        local c = Get("color")
        arrow:SetVertexColor(c.r or 1, c.g or 1, c.b or 1)
    else
        arrow:SetVertexColor(EllesmereUI.GetAccentColor())
    end
end

local function Ghost() return UnitIsGhost("player") and true or false end

-- Your corpse: GetCorpseMapPosition reads it on the map shown, which the pins
-- keep on your zone while the world map is closed. A corpse in another zone
-- is not on that map (0, 0): with the world map closed it is read on the
-- continent map, then your zone is shown again.
local function ReadCorpse()
    local x, y = GetCorpseMapPosition()
    if x and (x > 0 or y > 0) then
        corpseC, corpseE, corpseN = Pins.ToWorld(GetCurrentMapAreaID(), GetCurrentMapDungeonLevel(), x, y)
        return
    end
    if WorldMapFrame and WorldMapFrame:IsShown() then return end
    local cont = GetCurrentMapContinent()
    if not cont or cont < 1 then return end
    SetMapZoom(cont)
    x, y = GetCorpseMapPosition()
    if x and (x > 0 or y > 0) then
        corpseC, corpseE, corpseN = Pins.ToWorld(GetCurrentMapAreaID(), 0, x, y)
    end
    SetMapToCurrentZone()
end

-- Every TICK, never per frame: you against the destination, whether you are
-- there, and the distance text.
local function Tick()
    local c, e, n = Pins.ReadPlayer()
    local tc, te, tn
    if Ghost() then
        if not corpseC then ReadCorpse() end  -- a corpse does not move
        tc, te, tn = corpseC, corpseE, corpseN
    else
        local pin = Pins.Tracked()
        if pin then tc, te, tn = pin.cont, pin.e, pin.n end
    end
    dist, bearing = Pins.Vector(c, e, n, tc, te, tn)
    away = not (dist and dist <= NEAR)

    -- Rewritten only when the rounded distance changes; the number up to 999,
    -- abbreviated above.
    if dist then
        local yards = math.floor(dist + 0.5)
        if yards ~= lastYards then
            lastYards = yards
            text:SetText(rangeFormat:format(yards < 1000 and tostring(yards) or AbbreviateNumbers(yards)))
        end
    end
end

-- Each frame while something is tracked.
local function OnUpdate(_, elapsed)
    sinceTick = sinceTick + elapsed
    if sinceTick >= TICK then
        sinceTick = 0
        Tick()
    end

    -- rot: the arrow's turn, counter-clockwise from straight up.
    local rot, on
    if away then
        local facing = bearing and GetPlayerFacing()
        if facing then
            -- The facing is 0 to the north and grows counter-clockwise; the
            -- bearing grows clockwise.
            rot = -bearing - facing
            on = math.abs((rot + PI) % TWO_PI - PI) <= (course and COURSE_OUT or COURSE_IN)
        end
    end

    local show = rot ~= nil
    if show ~= shown then
        shown = show
        arrow:SetShown(show)
    end
    local label = show and dist ~= nil
    if label ~= hasText then
        hasText = label
        text:SetShown(label)
    end
    if not show then return end
    if not lastRot or math.abs(rot - lastRot) > 0.004 then
        lastRot = rot
        arrow:SetRotation(rot)
    end
    if on ~= course then
        course = on
        if Get("onCourse") then Paint() end
    end
end

-- Built the first time the feature has something to show or to place.
local function Build()
    if holder then return end
    holder = CreateFrame("Frame", nil, UIParent)

    arrow = holder:CreateTexture(nil, "ARTWORK")
    arrow:Hide()
    Layout()
    Place()
    Paint()

    text = holder:CreateFontString(nil, "OVERLAY")
    text:SetPoint("BOTTOM", holder, "BOTTOM", 0, 0)
    text:Hide()

    -- Shown, and so running, only while something is tracked (Sync); a child
    -- of UIParent, so it stops with the UI hidden (Alt-Z), as the arrow does.
    driver = CreateFrame("Frame", nil, UIParent)
    driver:Hide()
    driver:SetScript("OnUpdate", OnUpdate)

    rangeFormat = EllesmereUI.L("%s yd")
    EllesmereUI.RegAccent({ type = "callback", fn = Paint })
end

-- The distance text's font (the Fonts page's Quality of Life face and
-- outline): written only when either changed since the last write.
local fontPath, fontFlags
local function ApplyFont()
    local path, flags = EllesmereUI.GetFontPath("extras"), EllesmereUI.GetFontOutlineFlag("extras")
    if path == fontPath and flags == fontFlags then return end
    fontPath, fontFlags = path, flags
    EllesmereUI.ApplyModuleFont(text, path, 12, "extras", flags)
end

-- Starts or stops the driver with what you track: at login, from the options,
-- and each time the target or the game's navigation frame comes or goes.
-- fresh: a new target, nothing is known about it yet.
local function Sync(fresh)
    local track = Enabled() and (Pins.Tracked() ~= nil or Ghost())
    if fresh or track ~= tracking then
        bearing, dist = nil, nil
        if not Ghost() then corpseC, corpseE, corpseN = nil, nil, nil end
        away = true
        sinceTick = TICK  -- the next frame reads the position
    end
    if track then
        Build()
        ApplyFont()
        driver:Show()
    elseif holder then
        driver:Hide()
        arrow:Hide()
        text:Hide()
        shown, hasText = false, false
    end
    tracking = track
end

-- Unlock mode moves the arrow; the Size setting sizes it. Registered on first
-- enable.
local function RegisterMover()
    if registered then return end
    registered = true
    EllesmereUI:RegisterUnlockElements({ EllesmereUI.MakeUnlockElement({
        key      = "EUI_WaypointArrow",
        label    = "Waypoint Arrow",
        group    = "Quality of Life",
        order    = 723,
        noResize = true,
        isHidden = function() return not Enabled() end,
        getFrame = function()
            if not Enabled() then return nil end
            Build()
            return holder
        end,
        getSize  = BoxSize,
        savePos  = function(_, point, relPoint, x, y)
            if not point then return end
            Cfg().pos = { point = point, relPoint = relPoint, x = x, y = y }
            if not EllesmereUI._unlockActive then Place() end
        end,
        loadPos  = SavedPos,
        clearPos = function()
            Cfg().pos = nil
            Place()
        end,
        applyPos = function()
            if Enabled() then
                Build()
                Place()
            end
        end,
    }) }, "EllesmereUIQoL")
end

-- Login and the options switch; takes effect at once. Off: no event, nothing
-- built, nothing running.
local function Apply()
    if Enabled() then
        eventFrame:RegisterEvent("PLAYER_DEAD")
        eventFrame:RegisterEvent("PLAYER_ALIVE")
        eventFrame:RegisterEvent("PLAYER_UNGHOST")
        RegisterMover()
    else
        eventFrame:UnregisterAllEvents()
    end
    Sync(true)
end

-- The style and the cog's Size; the Size also sizes the mover.
local function Restyle()
    if not holder then return end
    Layout()
    Paint()
    lastRot = nil  -- the next frame turns the new art
    if EllesmereUI._unlockActive then
        EllesmereUI.RepositionBarToMover("EUI_WaypointArrow")
    end
end

eventFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        eventFrame:UnregisterEvent("PLAYER_LOGIN")
        Apply()
    else
        -- Death and release: the corpse becomes (or stops being) the target.
        -- Once more a moment later, should the ghost state lag the event.
        Sync(true)
        C_Timer.After(0.5, function() Sync(true) end)
    end
end)
-- A pin tracked, removed or reached.
Pins.Listen(function(what)
    if what == "track" or what == "remove" then Sync(true) end
end)

-- Options-page entry points. A value equal to its default is not saved.
ns.WaypointArrow = {
    Styles = STYLES, StyleOrder = STYLE_ORDER, StyleDir = ARROW_DIR,
    Style = Style,
    Get = Get,
    Set = function(key, value)
        if value == DEFAULTS[key] then value = nil end
        Cfg()[key] = value
        if key == "enabled" then
            Apply()
        elseif key == "style" or key == "size" then
            Restyle()
        elseif holder then
            Paint()  -- the color, its mode, Highlight When On Course
        end
    end,
}

-- A profile switch (the refresher list in EllesmereUI_Profiles.lua): the new
-- profile's switch, style, size, color and spot. Builds nothing while off.
function EllesmereUI._applyWaypointArrow()
    Apply()
    Restyle()
    if holder then Place() end
end

-- The settings are read at login (the profile store is not readable as the
-- file loads); with the arrow off, that login pass registers nothing.
eventFrame:RegisterEvent("PLAYER_LOGIN")
