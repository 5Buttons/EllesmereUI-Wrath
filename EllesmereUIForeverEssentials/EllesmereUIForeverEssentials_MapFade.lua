if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
if not EllesmereUI then return end
-------------------------------------------------------------------------------
--  EllesmereUIForeverEssentials_MapFade.lua  (3.3.5a rewrite)
--  Fade Map While Moving: 3.3.5 has no mapFade CVar, so the map fades here:
--  while it shows and the player moves, its alpha eases down to FADED, and
--  back up on stopping (one OnUpdate, run only while the map shows).
--  Show the Game Behind the Map: the black behind the full-screen map
--  (BlackoutWorld) goes to the chosen opacity. The map keeps the mouse
--  (3.3.5's map frame is the whole screen), so there is no click-through.
-------------------------------------------------------------------------------
local _, module = ...

-- Settings live in EllesmereUIDB.worldMapFade; unset keys read these.
-- dimOpacity: 0-100, the black behind the full-screen map while dim is on.
local F = module.Feature("worldMapFade", {
    enabled = false,
    dim = false,
    dimOpacity = 20,
})

local FADED, SPEED = 0.35, 3   -- alpha while moving; alpha per second
local driver, alpha

local function OnUpdate(self, elapsed)
    local want = (GetUnitSpeed("player") or 0) > 0 and FADED or 1
    if alpha == want then return end
    if alpha < want then
        alpha = math.min(want, alpha + elapsed * SPEED)
    else
        alpha = math.max(want, alpha - elapsed * SPEED)
    end
    WorldMapFrame:SetAlpha(alpha)
end

local function ApplyBackground()
    local b = _G.BlackoutWorld
    if not b then return end
    b:SetAlpha(F.Get("dim") == true and (tonumber(F.Get("dimOpacity")) or 20) / 100 or 1)
end

local function Apply()
    ApplyBackground()
    if F.Enabled() then
        if not driver then
            driver = CreateFrame("Frame", nil, WorldMapFrame)
            driver:SetScript("OnShow", function() alpha = 1 end)
            alpha = 1
        end
        driver:SetScript("OnUpdate", OnUpdate)
    elseif driver then
        driver:SetScript("OnUpdate", nil)
        alpha = 1
        WorldMapFrame:SetAlpha(1)
    end
end

-- Options-page entry points.
EllesmereUI._MapFade = {
    Get = F.Get,
    Cfg = F.Cfg,
    Apply = Apply,
}

F.Start(Apply)
