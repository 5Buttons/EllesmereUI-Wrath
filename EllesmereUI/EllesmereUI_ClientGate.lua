-- EllesmereUI_ClientGate.lua
-- 3.3.5a backport client gate. MUST stay the FIRST file in the parent TOC.
--
-- This build targets the Wrath of the Lich King 3.3.5a client (build 12340,
-- interface 30300) exclusively, with or without the awesome_wotlk client
-- extension. On any other client the suite must not run: the DB layer and the
-- 3.3.5 compat shims would seed and transform tables in shapes that the
-- retail addon cannot read. Every suite file's line 1 returns immediately
-- when EUI_CLIENT_BLOCKED is set, so the SavedVariables round-trip losslessly.
--
-- On 3.3.5a this file sets EUI_CLIENT_335. The compat environment
-- (Compat\Compat_Env.lua, loaded right after the libraries) is built only
-- when that flag is set.
--
-- It also sets EUI_CLIENT_FOREVER: the port runs on the suite's WoW Forever
-- branches (vanilla-era content: no specs, classic class resources, spell
-- ranks, no M+/vault/housing), the closest match to WotLK
-- (EllesmereUI.IS_FOREVER, EllesmereUI_Lite.lua).

local iface = select(4, GetBuildInfo())
iface = tonumber(iface)

if iface and iface >= 30300 and iface < 30400 then
    EUI_CLIENT_335 = true
    EUI_CLIENT_FOREVER = true
    return
end

EUI_CLIENT_BLOCKED = true

-- Works on every client generation: SetColorTexture (7.0+) or the legacy
-- SetTexture(r, g, b, a) form.
local function Paint(t, r, g, b, a)
    if t.SetColorTexture then t:SetColorTexture(r, g, b, a) else t:SetTexture(r, g, b, a) end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()

    local p = CreateFrame("Frame", "EUIClientGatePopup", UIParent)
    p:SetWidth(480)
    p:SetHeight(170)
    p:SetPoint("CENTER", 0, 140)
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:EnableMouse(true)

    local bg = p:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    Paint(bg, 0.055, 0.06, 0.07, 0.97)

    local function Edge(point1, point2, w, h)
        local t = p:CreateTexture(nil, "BORDER")
        Paint(t, 0.05, 0.82, 0.62, 0.9)
        t:SetPoint(point1)
        t:SetPoint(point2)
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
        return t
    end
    Edge("TOPLEFT", "TOPRIGHT", nil, 1)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
    Edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
    Edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)

    local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -16)
    title:SetText("EllesmereUI (3.3.5a)")
    title:SetTextColor(0.05, 0.82, 0.62)

    local body = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    body:SetPoint("TOP", title, "BOTTOM", 0, -12)
    body:SetWidth(430)
    body:SetJustifyH("CENTER")
    body:SetText("This version of EllesmereUI is a backport for the WotLK 3.3.5a client and has been disabled on this game version.|n|nYour saved settings are safe and untouched. Please install the regular EllesmereUI release for this client.")

    local btn = CreateFrame("Button", nil, p)
    btn:SetWidth(110)
    btn:SetHeight(26)
    btn:SetPoint("BOTTOM", 0, 14)
    local bbg = btn:CreateTexture(nil, "BACKGROUND")
    bbg:SetAllPoints()
    Paint(bbg, 0.05, 0.82, 0.62, 0.85)
    local bl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bl:SetPoint("CENTER")
    bl:SetText("Okay")
    bl:SetTextColor(0, 0, 0)
    btn:SetScript("OnEnter", function() Paint(bbg, 0.05, 0.82, 0.62, 1) end)
    btn:SetScript("OnLeave", function() Paint(bbg, 0.05, 0.82, 0.62, 0.85) end)
    btn:SetScript("OnClick", function() p:Hide() end)

    tinsert(UISpecialFrames, "EUIClientGatePopup")
end)
