if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EllesmereUIQoL_Waypoint.lua
--  /way [#mapID | zone] x y [description] [; ...] places a map pin per
--  destination (EllesmereUIQoL_MapPins.lua: world map, minimap, the Waypoint
--  Arrow) and tracks the first. Arrival at a pin is announced and the next
--  destination of the same /way is tracked. /euiway is always registered,
--  /way only while no other addon owns it. /way clear removes every pin.
--
--  3.3.5a: zones are the world map's own list (GetMapContinents /
--  GetMapZones), their mapAreaIDs read by showing each once (SetMapZoom) on
--  the first /way by name; the map the world map showed is put back.
-------------------------------------------------------------------------------
-- Off by default and reload-gated: while off, nothing below runs.
if not (EllesmereUIDB and EllesmereUIDB.waypointCmd and EllesmereUIDB.waypointCmd.enabled == true) then return end

local ns  = select(2, ...)
local EUI = EllesmereUI
local CC  = EUI.COLOR_CODES
local Pins = ns.Pins

local PREFIX = CC.BRAND .. "EllesmereUI:|r "
local function Say(msg)  EUI.Print(PREFIX .. msg) end
local function Hint(msg) Say(CC.DIM .. msg .. "|r") end

-------------------------------------------------------------------------------
--  The world map's own map, kept: these lookups move it, then put it back.
-------------------------------------------------------------------------------
local function WithMap(fn)
    local area, level = Pins.CurrentArea(), GetCurrentMapDungeonLevel()
    local a, b, c = fn()
    if WorldMapFrame and WorldMapFrame:IsShown() then
        SetMapByID(area)
        if level and level > 0 then SetDungeonMapLevel(level) end
    else
        SetMapToCurrentZone()
    end
    return a, b, c
end

-------------------------------------------------------------------------------
--  Zone names: every continent and zone of the world map, read once.
-------------------------------------------------------------------------------
local zoneIDs, zoneNames, zoneKeys  -- parallel: mapAreaID, name, folded name
local nameOf = {}                   -- mapAreaID -> name

local function Fold(s) return s:lower() end

local function BuildZones()
    zoneIDs, zoneNames, zoneKeys = {}, {}, {}
    local function add(id, name)
        if id and id > 0 and name and not nameOf[id] then
            nameOf[id] = name
            zoneIDs[#zoneIDs + 1] = id
            zoneNames[#zoneIDs] = name
            zoneKeys[#zoneIDs] = Fold(name)
        end
    end
    WithMap(function()
        local continents = { GetMapContinents() }
        for c = 1, #continents do
            SetMapZoom(c)
            add(Pins.CurrentArea(), continents[c])
            local zones = { GetMapZones(c) }
            for z = 1, #zones do
                SetMapZoom(c, z)
                add(Pins.CurrentArea(), zones[z])
            end
        end
    end)
end

local function MapLabel(id)
    if not zoneIDs then BuildZones() end
    return nameOf[id] or ("#" .. id)
end

-- The maps a typed name means: that exact name, else every name holding it.
local function FindZones(query)
    if not zoneIDs then BuildZones() end
    local q = Fold(query)
    local exact, part = {}, {}
    for i, key in ipairs(zoneKeys) do
        if key == q then
            exact[#exact + 1] = i
        elseif key:find(q, 1, true) then
            part[#part + 1] = i
        end
    end
    local hits = #exact > 0 and exact or part
    local ids, names = {}, {}
    for _, i in ipairs(hits) do
        ids[#ids + 1] = zoneIDs[i]
        names[#names + 1] = zoneNames[i]
    end
    return ids, names
end

-------------------------------------------------------------------------------
--  Resolving a destination: { area, level } or nil after printing why.
-------------------------------------------------------------------------------
-- A map that has floors only (Dalaran) takes its first floor.
local function Placeable(area, level)
    level = level or 0
    if Pins.HasRect(area, level) then return { area = area, level = level } end
    if level == 0 and Pins.HasRect(area, 1) then return { area = area, level = 1 } end
end

local function Candidate(spec)
    if not spec.zone then
        local area, level = WithMap(function()
            SetMapToCurrentZone()
            return Pins.CurrentArea(), GetCurrentMapDungeonLevel()
        end)
        local m = area and Placeable(area, level)
        if m then return m end
        EUI.PrintError(IsInInstance() and EllesmereUI.L("Map pins cannot be placed inside instances.")
            or EllesmereUI.L("Cannot determine your current zone."))
        return
    end
    local id = spec.zone:match("^#?(%d+)$")
    if id then
        -- A typed ID is GetCurrentMapAreaID's (what other addons show), the
        -- map data's ID + 1.
        local m = Placeable(tonumber(id) - 1)
        if m then return m end
        EUI.PrintError(EllesmereUI.Lf("Unknown map ID: %1$s", id))
        return
    end
    local ids, names = FindZones(spec.zone)
    if #ids == 0 then
        EUI.PrintError(EllesmereUI.Lf("Unknown zone: %1$s", spec.zone))
    elseif #ids > 1 then
        table.sort(names)
        Say(EllesmereUI.Lf("Several zones match %1$s:", spec.zone) .. " "
            .. table.concat(names, ", ", 1, math.min(#names, 8)) .. (#names > 8 and ", ..." or ""))
    else
        local m = Placeable(ids[1])
        if m then return m end
        EUI.PrintError(EllesmereUI.Lf("Map pins cannot be placed on %1$s.", names[1]))
    end
end

local function Coords(x, y) return CC.DIM .. ("%.1f, %.1f"):format(x, y) .. "|r" end

local function Line(dest, n)
    local line = CC.WHITE .. MapLabel(dest.area) .. "|r " .. Coords(dest.x, dest.y)
    if dest.desc then line = line .. "  " .. dest.desc end
    return n and (CC.BRAND .. n .. ".|r " .. line) or line
end

-------------------------------------------------------------------------------
--  Arrival (the pins report it): announced, then the next destination of the
--  same /way is tracked. A message that lands in combat waits for the end of
--  combat: an addon line printed in combat taints chat history.
-------------------------------------------------------------------------------
local listed     -- destinations of the last /way, until all are reached
local held = {}  -- arrival lines waiting for the end of combat
local hinted

local function FlushHeld()
    for i = 1, #held do Say(held[i]) end
    wipe(held)
end

local function Announce(msg)
    held[#held + 1] = msg
    if InCombatLockdown() then
        ns.CombatQueue.Defer("waypointArrival", FlushHeld)
    else
        FlushHeld()
    end
end

Pins.Listen(function(what, pin)
    if what ~= "arrive" then return end
    local i
    for n, dest in ipairs(listed or {}) do
        if dest.pin == pin then i = n break end
    end
    if not i then
        Announce(EllesmereUI.L("You have arrived:") .. " " .. CC.WHITE .. (pin.title or MapLabel(pin.area))
            .. "|r " .. Coords(pin.x * 100, pin.y * 100))
        return
    end
    local dest = listed[i]
    dest.reached = true
    Announce(EllesmereUI.L("You have arrived:") .. " " .. CC.WHITE
        .. (#listed > 1 and (i .. ". ") or "") .. (dest.desc or MapLabel(dest.area)) .. "|r")
    for k = 1, #listed - 1 do
        local j = (i + k - 1) % #listed + 1
        local nextDest = listed[j]
        if not nextDest.reached then
            Announce(EllesmereUI.L("Next:") .. " " .. Line(nextDest, j))
            -- Tracked once the arrived pin is gone (it is removed after this).
            C_Timer.After(0, function()
                if nextDest.pin then Pins.Track(nextDest.pin) end
            end)
            return
        end
    end
    listed = nil
end)

-------------------------------------------------------------------------------
--  Parsing: [#mapID | mapID | zone] x y [description], x and y in 0..100. A
--  pair reads "45.3 67.8", "45,3 67,8", "45.3, 67.8" or "45.3,67.8"; the
--  first pair splits the zone from the description.
-------------------------------------------------------------------------------
local COORD = "^(%d+[%.,]?%d*),?$"        -- one coordinate (a trailing comma separates)
local PAIR  = "^(%d+%.?%d*),(%d+%.?%d*)$" -- both in one token, comma-joined

local function Coord(s)
    local n = s and tonumber((s:gsub(",", ".")))
    if n and n >= 0 and n <= 100 then return n end
end

-- One destination -> { x, y, zone = text or nil (current zone), desc }, or nil.
local function ParseOne(part)
    local t = {}
    for w in part:gmatch("%S+") do t[#t + 1] = w end
    for i = 1, #t do
        local x, y, used = Coord(t[i]:match(COORD)), Coord(t[i + 1] and t[i + 1]:match(COORD)), 2
        if not (x and y) then
            local a, b = t[i]:match(PAIR)
            x, y, used = Coord(a), Coord(b), 1
        end
        if x and y then
            return {
                x = x, y = y,
                zone = i > 1 and table.concat(t, " ", 1, i - 1) or nil,
                desc = i + used <= #t and table.concat(t, " ", i + used) or nil,
            }
        end
    end
end

local slashName = "/euiway"  -- "/way" once registered under it

-- Several destinations in one line: separated by ";" or pasted back to back
-- ("/way A /way B").
local function HandleWay(msg)
    msg = strtrim(msg or "")
    local word = msg:lower()
    if word == "clear" or word == "reset" or word == "remove" then
        listed = nil
        Pins.Clear()
        Hint(EllesmereUI.L("Map pins removed."))
        return
    end
    msg = msg:gsub("/[Ee][Uu][Ii][Ww][Aa][Yy]%f[%s%z]", ";"):gsub("/[Ww][Aa][Yy]%f[%s%z]", ";")
    local specs = {}
    for part in msg:gmatch("[^;]+") do
        specs[#specs + 1] = ParseOne(part)
    end
    if #specs == 0 then
        Say(EllesmereUI.L("Usage:") .. " " .. slashName .. " [#mapID | zone] x y [description] [; ...]"
            .. "  |  " .. slashName .. " clear")
        return
    end
    local dests = {}
    for _, spec in ipairs(specs) do
        local m = Candidate(spec)
        if m then
            dests[#dests + 1] = { area = m.area, level = m.level, x = spec.x, y = spec.y, desc = spec.desc }
        end
    end
    if #dests == 0 then return end
    listed = dests
    for i, dest in ipairs(dests) do
        dest.pin = Pins.Add(dest.area, dest.level, dest.x / 100, dest.y / 100,
            dest.desc or MapLabel(dest.area), i > 1)
        Say(Line(dest, #dests > 1 and i))
    end
    if dests[1].pin then Pins.Track(dests[1].pin) end
    if not hinted then
        hinted = true
        Hint(EllesmereUI.L("On the world map: left-click a pin to track it, right-click to remove it."))
    end
end
ns.WaypointHandle = HandleWay  -- the paste window hands it a whole list in one call

-------------------------------------------------------------------------------
--  Slash commands, one frame after the loading screen, so a /way another
--  addon registers at load or on its login events is seen: one already
--  imported by the chat code sits in hash_SlashCmdList, one still pending in
--  SlashCmdList.
-------------------------------------------------------------------------------
local function SlashTaken(cmd)
    if hash_SlashCmdList[cmd:upper()] then return true end
    for key in pairs(SlashCmdList) do
        local i, s = 1, _G["SLASH_" .. key .. "1"]
        while type(s) == "string" do
            if s:lower() == cmd then return true end
            i = i + 1
            s = _G["SLASH_" .. key .. i]
        end
    end
    return false
end

C_Timer.After(0, function()
    SLASH_EUIWAY1 = "/euiway"
    if not SlashTaken("/way") then
        SLASH_EUIWAY2 = "/way"
        slashName = "/way"
    end
    SlashCmdList.EUIWAY = HandleWay
end)
