if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EllesmereUI_RetailAtlas.lua
--
--  The 3.3.5 client ships no texture atlases: StockAtlas clears the texture
--  and StockAtlasInfo has nothing to report. Kept as the single entry point
--  the remaining stock-art call sites use until their module steps.
-------------------------------------------------------------------------------
local EllesmereUI = _G.EllesmereUI
if not EllesmereUI then return end

function EllesmereUI.StockAtlas(tex)
    tex:SetTexture(nil)
end

function EllesmereUI.StockAtlasInfo()
    return nil
end
