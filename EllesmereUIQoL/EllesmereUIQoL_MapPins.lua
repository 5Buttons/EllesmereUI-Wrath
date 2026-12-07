if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EllesmereUIQoL_MapPins.lua
--  Map pins of our own (3.3.5a has no user waypoint or super tracking): /way
--  places them (EllesmereUIQoL_Waypoint.lua), the Waypoint Arrow points to the
--  tracked one (EllesmereUIQoL_WaypointArrow.lua). Each pin shows on the world
--  map and on the minimap; on the world map a left click tracks it, a right
--  click removes it.
--
--  Positions: a map position (mapAreaID, dungeon level, x, y in 0..1) turns
--  into world yards through the map rectangles of the client's own data
--  (EllesmereUIQoL_MapData.lua). Two positions on one continent give a
--  distance and a bearing; on different continents, neither.
--
--  The player's position is GetPlayerMapPosition on the map the world map
--  shows. While the world map is closed that is kept on the player's zone
--  (SetMapToCurrentZone after a zone change, after the world map closes and
--  when the position reads 0, 0); while it is open the map the player looks at
--  is never changed, and the last position stands when the player is not on
--  it.
--
--  Nothing is built and nothing runs while there is no pin.
-------------------------------------------------------------------------------
local _, ns = ...

local AREAS, FLOORS = ns.MapAreas or {}, ns.MapFloors or {}
local PIN_TEX = "Interface\\AddOns\\EllesmereUIQoL\\Media\\Arrows\\dart.tga"
local TICK = 0.1            -- seconds between position reads while pins exist
local ARRIVE = 10           -- yards: a pin within this is reached
-- The minimap's width in yards at each zoom level (0..5), indoors and out.
local MINIMAP_YARDS = {
    indoor  = { [0] = 300, 240, 180, 120, 80, 50 },
    outdoor = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 },
}

local Pins = {}
ns.Pins = Pins

local list = {}            -- pins, oldest first: { area, level, x, y, title, cont, e, n }
local tracked              -- the pin the arrow points to
local listeners = {}       -- fn(event, pin): "add", "remove", "track", "arrive"

local function Notify(what, pin)
    for i = 1, #listeners do listeners[i](what, pin) end
end
function Pins.Listen(fn) listeners[#listeners + 1] = fn end

-------------------------------------------------------------------------------
--  Map rectangles
-------------------------------------------------------------------------------
local function Rect(area, level)
    local floors = level and level > 0 and FLOORS[area]
    local r = (floors and floors[level]) or AREAS[area]
    if r then return r[1], r[2], r[3], r[4], r[5] end
end

-- A map position as continent, yards east, yards north; nil on a map with no
-- known rectangle.
function Pins.ToWorld(area, level, x, y)
    local c, l, r, t, b = Rect(area, level)
    if not c then return end
    return c, -(l + x * (r - l)), t + y * (b - t)
end

-- A world position on a map: x, y (any value; 0..1 is on the map), or nil off
-- its continent.
function Pins.FromWorld(area, level, cont, e, n)
    local c, l, r, t, b = Rect(area, level)
    if c ~= cont then return end
    return (-e - l) / (r - l), (n - t) / (b - t)
end

function Pins.HasRect(area, level) return Rect(area, level) ~= nil end

-- The map shown as its WorldMapArea.dbc ID: the key of the map data and what
-- SetMapByID takes. GetCurrentMapAreaID answers that ID + 1 (Blizzard's own
-- WorldMapFrame.lua calls SetMapByID(GetCurrentMapAreaID() - 1)).
function Pins.CurrentArea() return GetCurrentMapAreaID() - 1 end

-- yards and bearing (clockwise from north) from one world position to another.
function Pins.Vector(c1, e1, n1, c2, e2, n2)
    if not (c1 and c2) or c1 ~= c2 then return end
    local de, dn = e2 - e1, n2 - n1
    return math.sqrt(de * de + dn * dn), math.atan2(de, dn), de, dn
end

-------------------------------------------------------------------------------
--  The player
-------------------------------------------------------------------------------
local mapDirty = true
local pc, pe, pn            -- the last position read

local function MapShown() return WorldMapFrame and WorldMapFrame:IsShown() end

local function ReadPlayer()
    if not MapShown() and mapDirty then
        mapDirty = false
        SetMapToCurrentZone()
    end
    local x, y = GetPlayerMapPosition("player")
    if (not x or (x == 0 and y == 0)) and not MapShown() then
        SetMapToCurrentZone()
        x, y = GetPlayerMapPosition("player")
    end
    if x and (x > 0 or y > 0) then
        local c, e, n = Pins.ToWorld(Pins.CurrentArea(), GetCurrentMapDungeonLevel(), x, y)
        if c then pc, pe, pn = c, e, n end
    elseif not MapShown() then
        pc, pe, pn = nil, nil, nil  -- an instance, or a map without data
    end
    return pc, pe, pn
end
function Pins.Player() return pc, pe, pn end
Pins.ReadPlayer = ReadPlayer  -- the Waypoint Arrow reads it at its own rate

-------------------------------------------------------------------------------
--  Pins
-------------------------------------------------------------------------------
local driver, worldPins, miniPins = nil, {}, {}
local Refresh  -- forward

local function Saved()
    EllesmereUIDB = EllesmereUIDB or {}
    EllesmereUIDB.mapPins = EllesmereUIDB.mapPins or {}
    return EllesmereUIDB.mapPins
end
local function Save()
    local out = Saved()
    wipe(out)
    for i, p in ipairs(list) do
        out[i] = { area = p.area, level = p.level, x = p.x, y = p.y, title = p.title,
            tracked = (p == tracked) or nil }
    end
end

function Pins.List() return list end
function Pins.Tracked() return tracked end

-- area, level (0 for none), x, y in 0..1; title is shown on hover. Returns the
-- pin, or nil on a map without a known rectangle.
function Pins.Add(area, level, x, y, title, noTrack)
    level = level or 0
    local c, e, n = Pins.ToWorld(area, level, x, y)
    if not c then return end
    local pin = { area = area, level = level, x = x, y = y, title = title, cont = c, e = e, n = n }
    list[#list + 1] = pin
    if not noTrack or not tracked then tracked = pin end
    Save()
    Refresh()
    Notify("add", pin)
    if tracked == pin then Notify("track", pin) end
    return pin
end

function Pins.Remove(pin)
    for i = #list, 1, -1 do
        if list[i] == pin then table.remove(list, i) end
    end
    if tracked == pin then
        tracked = list[1]
        Notify("track", tracked)
    end
    Save()
    Refresh()
    Notify("remove", pin)
end

function Pins.Clear()
    wipe(list)
    tracked = nil
    Save()
    Refresh()
    Notify("track", nil)
end

function Pins.Track(pin)
    tracked = pin
    Save()
    Refresh()
    Notify("track", pin)
end

-------------------------------------------------------------------------------
--  Drawing
-------------------------------------------------------------------------------
local function Tint(tex, pin)
    if pin == tracked then
        tex:SetVertexColor(EllesmereUI.GetAccentColor())
    else
        tex:SetVertexColor(1, 1, 1)
    end
end

local function PinEnter(self)
    local pin = self.pin
    if not pin then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(pin.title or EllesmereUI.L("Map Pin"), 1, 1, 1)
    GameTooltip:AddLine(("%.1f, %.1f"):format(pin.x * 100, pin.y * 100), 0.7, 0.7, 0.7)
    local d = Pins.Vector(pc, pe, pn, pin.cont, pin.e, pin.n)
    if d then GameTooltip:AddLine(EllesmereUI.Lf("%1$s yd", math.floor(d + 0.5)), 0.7, 0.7, 0.7) end
    if self.onMap then
        GameTooltip:AddLine(EllesmereUI.L("Left-click: track. Right-click: remove."), 0.5, 0.8, 1)
    end
    GameTooltip:Show()
end
local function PinLeave() GameTooltip:Hide() end
local function PinClick(self, button)
    if not self.pin then return end
    if button == "RightButton" then Pins.Remove(self.pin) else Pins.Track(self.pin) end
end

local function NewPinFrame(parent, size, onMap)
    local f = CreateFrame("Button", nil, parent)
    f:SetSize(size, size)
    f.tex = f:CreateTexture(nil, "OVERLAY")
    f.tex:SetAllPoints()
    f.tex:SetTexture(PIN_TEX)
    f.tex:SetRotation(math.pi)  -- the dart points down: a pin
    f.onMap = onMap
    f:SetScript("OnEnter", PinEnter)
    f:SetScript("OnLeave", PinLeave)
    if onMap then
        f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        f:SetScript("OnClick", PinClick)
    else
        f:EnableMouse(true)
    end
    return f
end

-- The world map: every pin on the map it shows (a zone, a continent, a floor).
local function DrawWorld()
    local parent = WorldMapButton
    if not parent then return end
    local area, level = Pins.CurrentArea(), GetCurrentMapDungeonLevel()
    local w, h = parent:GetWidth(), parent:GetHeight()
    local n = 0
    if MapShown() then
        for _, pin in ipairs(list) do
            local x, y = Pins.FromWorld(area, level, pin.cont, pin.e, pin.n)
            if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
                n = n + 1
                local f = worldPins[n] or NewPinFrame(parent, 20, true)
                worldPins[n] = f
                f.pin = pin
                f:SetFrameLevel(parent:GetFrameLevel() + 5)
                f:ClearAllPoints()
                f:SetPoint("BOTTOM", parent, "TOPLEFT", x * w, -y * h)
                Tint(f.tex, pin)
                f:Show()
            end
        end
    end
    for i = n + 1, #worldPins do worldPins[i]:Hide(); worldPins[i].pin = nil end
end

-- Indoors the minimap keeps its own zoom (minimapInsideZoom). Which one is in
-- use shows when the zoom is nudged: the outdoor CVar follows the minimap only
-- outdoors (Astrolabe's test, on MINIMAP_UPDATE_ZOOM). Until then, IsIndoors.
local outdoor
local function TestOutdoor()
    local cur = Minimap:GetZoom()
    if GetCVar("minimapZoom") == GetCVar("minimapInsideZoom") then
        Minimap:SetZoom(cur < 2 and cur + 1 or cur - 1)
    end
    outdoor = tonumber(GetCVar("minimapZoom")) == Minimap:GetZoom()
    Minimap:SetZoom(cur)
end

local function MinimapYards()
    local zoom = Minimap:GetZoom() or 0
    local out = outdoor
    if out == nil then out = not IsIndoors() end
    local t = out and MINIMAP_YARDS.outdoor or MINIMAP_YARDS.indoor
    return t[zoom] or t[0]
end

-- The minimap: each pin on the player's continent, at the rim when past it.
local function DrawMinimap()
    local n = 0
    if pc and Minimap:IsVisible() then
        local half = Minimap:GetWidth() / 2
        local perYard = half / (MinimapYards() / 2)
        local rotate = GetCVar("rotateMinimap") == "1"
        -- Rotating: the view turns with you, so the world turns back by your facing.
        local facing = rotate and -GetPlayerFacing() or 0
        local square = GetMinimapShape and GetMinimapShape() == "SQUARE"
        for _, pin in ipairs(list) do
            local d, _, de, dn = Pins.Vector(pc, pe, pn, pin.cont, pin.e, pin.n)
            if d then
                local x, y = de * perYard, dn * perYard
                if rotate then
                    local cs, sn = math.cos(facing), math.sin(facing)
                    x, y = x * cs - y * sn, x * sn + y * cs
                end
                local edge
                if square then
                    local m = math.max(math.abs(x), math.abs(y))
                    if m > half then x, y, edge = x * half / m, y * half / m, true end
                else
                    local r = math.sqrt(x * x + y * y)
                    if r > half then x, y, edge = x * half / r, y * half / r, true end
                end
                n = n + 1
                local f = miniPins[n] or NewPinFrame(Minimap, 14, false)
                miniPins[n] = f
                f.pin = pin
                f:SetFrameLevel(Minimap:GetFrameLevel() + 5)
                f:ClearAllPoints()
                f:SetPoint("CENTER", Minimap, "CENTER", x, y)
                f:SetAlpha(edge and 0.6 or 1)
                Tint(f.tex, pin)
                f:Show()
            end
        end
    end
    for i = n + 1, #miniPins do miniPins[i]:Hide(); miniPins[i].pin = nil end
end

-- Arrival: the nearest reached pin goes, once per pass.
local function CheckArrival()
    for _, pin in ipairs(list) do
        local d = Pins.Vector(pc, pe, pn, pin.cont, pin.e, pin.n)
        if d and d <= ARRIVE then
            Notify("arrive", pin)
            Pins.Remove(pin)
            return
        end
    end
end

local since = 0
local function OnUpdate(_, elapsed)
    since = since + elapsed
    if since < TICK then return end
    since = 0
    ReadPlayer()
    DrawMinimap()
    CheckArrival()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if event == "WORLD_MAP_UPDATE" then
        DrawWorld()
    elseif event == "MINIMAP_UPDATE_ZOOM" then
        TestOutdoor()
    else
        mapDirty = true  -- a zone change
    end
end)

Refresh = function()
    if #list > 0 then
        if not driver then
            driver = CreateFrame("Frame", nil, UIParent)
            driver:SetScript("OnUpdate", OnUpdate)
            if WorldMapFrame then
                WorldMapFrame:HookScript("OnShow", DrawWorld)
                WorldMapFrame:HookScript("OnHide", function()
                    mapDirty = true
                    DrawWorld()
                end)
            end
        end
        driver:Show()
        events:RegisterEvent("WORLD_MAP_UPDATE")
        events:RegisterEvent("ZONE_CHANGED")
        events:RegisterEvent("ZONE_CHANGED_INDOORS")
        events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        events:RegisterEvent("MINIMAP_UPDATE_ZOOM")
        since = TICK
    else
        if driver then driver:Hide() end
        events:UnregisterAllEvents()
    end
    DrawWorld()
    DrawMinimap()
end

-- The pins of the last session, at login.
local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    local saved = EllesmereUIDB and EllesmereUIDB.mapPins
    if type(saved) ~= "table" then return end
    local track
    for _, s in ipairs(saved) do
        local c, e, n = Pins.ToWorld(s.area, s.level or 0, s.x, s.y)
        if c then
            local pin = { area = s.area, level = s.level or 0, x = s.x, y = s.y, title = s.title,
                cont = c, e = e, n = n }
            list[#list + 1] = pin
            if s.tracked then track = pin end
        end
    end
    tracked = track or list[1]
    Refresh()
    if tracked then Notify("track", tracked) end
end)
