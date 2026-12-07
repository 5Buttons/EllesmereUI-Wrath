if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
if not EllesmereUI then return end
-------------------------------------------------------------------------------
--  EllesmereUIForeverEssentials_MapReveal.lua  (3.3.5a rewrite)
--  Reveal Unexplored Areas: draws the world map overlays the player has not
--  explored yet, tinted with the chosen color.
--
--  The overlays are module.MapRevealData, the generated file listed before
--  this one (_dev/gen_wrath_data.py, from the client's WorldMapOverlay.dbc),
--  keyed by the map file GetMapInfo() names. They are drawn as
--  WorldMapFrame_Update draws the explored ones (256 px tiles, the last one
--  cut from a power-of-two file), on a frame of our own over
--  WorldMapDetailFrame, after each WorldMapFrame_Update (a post-hook). Nothing
--  is built while off.
-------------------------------------------------------------------------------
local _, module = ...

-- Settings live in EllesmereUIDB.worldMapReveal; unset keys read these.
local F = module.Feature("worldMapReveal", {
    enabled = false,
    color = { r = 0.55, g = 0.55, b = 0.55, a = 1 },
})

local layer
local textures, used = {}, 0
local explored = {}

local function Clear()
    for i = 1, used do textures[i]:Hide() end
    used = 0
end

-- Size of the texture file holding a partial tile: a power of two, at least 16
local function FileSize(px)
    local s = 16
    while s < px do s = s * 2 end
    return s
end

local function Refresh()
    Clear()
    if not F.Enabled() or not layer then return end
    local mapFile = GetMapInfo()
    local overlays = mapFile and module.MapRevealData and module.MapRevealData[mapFile]
    if not overlays then return end

    -- The explored ones, by their texture's file name.
    wipe(explored)
    for i = 1, GetNumMapOverlays() do
        local path = GetMapOverlayInfo(i)
        if path and path ~= "" then explored[(path:match("([^\\/]+)$") or path):upper()] = true end
    end

    local col = F.Get("color")
    local cr, cg, cb, ca = col.r, col.g, col.b, col.a or 1
    local base = "Interface\\WorldMap\\" .. mapFile .. "\\"
    for i = 1, #overlays do
        local o = overlays[i]
        local name, w, h, x, y = o[1], o[2], o[3], o[4], o[5]
        if not explored[name:upper()] then
            local cols, rows = math.ceil(w / 256), math.ceil(h / 256)
            for r = 1, rows do
                local ph = r < rows and 256 or (h % 256 == 0 and 256 or h % 256)
                local fh = r < rows and 256 or FileSize(ph)
                for c = 1, cols do
                    local pw = c < cols and 256 or (w % 256 == 0 and 256 or w % 256)
                    local fw = c < cols and 256 or FileSize(pw)
                    used = used + 1
                    local t = textures[used]
                    if not t then
                        t = layer:CreateTexture(nil, "ARTWORK")
                        textures[used] = t
                    end
                    t:SetWidth(pw)
                    t:SetHeight(ph)
                    t:SetTexCoord(0, pw / fw, 0, ph / fh)
                    t:ClearAllPoints()
                    t:SetPoint("TOPLEFT", x + 256 * (c - 1), -(y + 256 * (r - 1)))
                    t:SetTexture(base .. name .. ((r - 1) * cols + c))
                    t:SetVertexColor(cr, cg, cb, ca)
                    t:Show()
                end
            end
        end
    end
end

local function Build()
    layer = CreateFrame("Frame", nil, WorldMapDetailFrame)
    layer:SetAllPoints()
    -- Under the map's own overlays (WorldMapDetailFrame's ARTWORK) and pins:
    -- the detail frame's own level; its textures draw in our ARTWORK too.
    layer:SetFrameLevel(WorldMapDetailFrame:GetFrameLevel())
    hooksecurefunc("WorldMapFrame_Update", Refresh)
end

local function Apply()
    if F.Enabled() then
        if not layer then Build() end
        layer:Show()
        if WorldMapFrame:IsShown() then Refresh() end
    else
        Clear()
        if layer then layer:Hide() end
    end
end

-- Options-page entry points.
EllesmereUI._MapReveal = {
    Get = F.Get,
    Cfg = F.Cfg,
    Apply = Apply,
}

F.Start(Apply)
