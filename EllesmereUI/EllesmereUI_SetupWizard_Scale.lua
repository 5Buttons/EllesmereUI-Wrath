if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EllesmereUI_SetupWizard_Scale.lua -- 3.3.5a port: the setup wizard's UI
--  Scale step (not upstream; ElvUI's installer has the same page).
--
--  Pixel perfect is 768 / screen height: the game lays the UI out 768 units
--  tall, so that scale makes one unit one screen pixel. Four cards: 720p
--  (1.0667), 1080p (0.7111), 1440p (0.5333) and Keep Current. The card of the
--  player's screen height is preselected, Keep Current on any other height.
--  The pick is held in state.scale and written to EllesmereUIDB.ppUIScale at
--  Finish (the reload that follows applies it); Keep Current writes nothing.
-------------------------------------------------------------------------------
local EllesmereUI = _G.EllesmereUI
if not EllesmereUI then return end

local EUI_HOST_ADDON = ...
if type(EUI_HOST_ADDON) == "string" and EUI_HOST_ADDON:find("Standalone") then return end

local W = EllesmereUI._SetupWizard
if not W then return end

local CHOICES = {
    { key = "720",  title = "720p",  sub = "1280 x 720",  scale = 768 / 720 },
    { key = "1080", title = "1080p", sub = "1920 x 1080", scale = 768 / 1080 },
    { key = "1440", title = "1440p", sub = "2560 x 1440", scale = 768 / 1440 },
    { key = "keep", title = "Keep Current", sub = "Your scale now" },
}
local BY_KEY = {}
for _, c in ipairs(CHOICES) do BY_KEY[c.key] = c end

local CARD_W, CARD_H, CARD_GAP = 190, 170, 16

local function ScreenKey()
    local _, h = EllesmereUI.GetScreenSize()
    h = tonumber(h)
    if h and BY_KEY[tostring(math.floor(h + 0.5))] then return tostring(math.floor(h + 0.5)) end
    return "keep"
end

local function CurrentScale()
    local s = EllesmereUIDB and EllesmereUIDB.ppUIScale
    return s or UIParent:GetScale()
end

W.Register({
    key = "scale",
    order = 1.5,   -- after Modules, before Style
    title = "Pick your UI scale",
    subtitle = "Pixel perfect for your screen: every line and border lands on a whole pixel.",
    init = function(state)
        state.scale = ScreenKey()
    end,
    build = function(host, state, ctx)
        local PP = (ctx and ctx.PP) or EllesmereUI.PanelPP
        local font = (ctx and ctx.font) or EllesmereUI.EXPRESSWAY
        local L = EllesmereUI.L
        local EG = EllesmereUI.ELLESMERE_GREEN
        local areaW, areaH = (ctx and ctx.W) or 880, (ctx and ctx.H) or 520
        local n = #CHOICES
        local rowW = n * CARD_W + (n - 1) * CARD_GAP
        local left = math.floor((areaW - rowW) / 2)
        local top = math.floor((areaH - CARD_H) / 2) - 20
        local screenKey = ScreenKey()
        local cards = {}

        local function Paint()
            for _, c in ipairs(cards) do
                local on = state.scale == c.key
                if c.brd and c.brd.SetColor then
                    if on then c.brd:SetColor(EG.r, EG.g, EG.b, 0.9)
                    else c.brd:SetColor(1, 1, 1, c.hover and 0.25 or 0.10) end
                end
                c.title:SetTextColor(1, 1, 1, on and 1 or (c.hover and 0.85 or 0.7))
                c.value:SetTextColor(on and EG.r or 1, on and EG.g or 1, on and EG.b or 1, on and 1 or 0.55)
            end
        end

        for i, ch in ipairs(CHOICES) do
            local b = CreateFrame("Button", nil, host)
            b:SetFrameLevel(host:GetFrameLevel() + 1)
            PP.Size(b, CARD_W, CARD_H)
            PP.Point(b, "TOPLEFT", host, "TOPLEFT", left + (i - 1) * (CARD_W + CARD_GAP), -top)
            local brd = EllesmereUI.MakeRoundedCard(b, 0.10, 1, nil, 0.098, 0.090, 0.084)

            local title = b:CreateFontString(nil, "OVERLAY")
            title:SetFont(font, 20, "")
            PP.Point(title, "TOP", b, "TOP", 0, -30)
            title:SetText(L(ch.title))

            local value = b:CreateFontString(nil, "OVERLAY")
            value:SetFont(font, 26, "")
            PP.Point(value, "CENTER", b, "CENTER", 0, -4)
            value:SetText(string.format("%.2f", ch.scale or CurrentScale()))

            local sub = b:CreateFontString(nil, "OVERLAY")
            sub:SetFont(font, 12, "")
            sub:SetTextColor(1, 1, 1, 0.4)
            PP.Point(sub, "BOTTOM", b, "BOTTOM", 0, 30)
            sub:SetText(L(ch.sub))

            if ch.key == screenKey and ch.key ~= "keep" then
                local badge = b:CreateFontString(nil, "OVERLAY")
                badge:SetFont(font, 11, "")
                badge:SetTextColor(EG.r, EG.g, EG.b, 0.9)
                PP.Point(badge, "BOTTOM", b, "TOP", 0, 6)
                badge:SetText(L("YOUR SCREEN"))
            end

            local c = { key = ch.key, brd = brd, title = title, value = value, button = b }
            cards[#cards + 1] = c
            b:SetScript("OnEnter", function() c.hover = true; Paint() end)
            b:SetScript("OnLeave", function() c.hover = false; Paint() end)
            b:SetScript("OnClick", function()
                state.scale = ch.key
                Paint()
                if ctx and ctx.Changed then ctx.Changed() end
            end)
        end

        local foot = host:CreateFontString(nil, "OVERLAY")
        if W.NoteStyle then W.NoteStyle(foot, font) else foot:SetFont(font, 13, "") end
        foot:SetWidth(areaW - 80)
        foot:SetWordWrap(true)
        PP.Point(foot, "TOP", host, "TOPLEFT", areaW / 2, -(top + CARD_H + 34))
        foot:SetText(L("Applies after the reload at the end. Change it any time under Global Settings > UI Scale."))

        Paint()
        return {
            onShow = function()
                -- the Keep Current card shows the scale as it is now
                cards[n].value:SetText(string.format("%.2f", CurrentScale()))
                Paint()
            end,
            refresh = Paint,
        }
    end,
    apply = function(state)
        local ch = BY_KEY[state.scale or ""]
        if not (ch and ch.scale) then return end
        if type(EllesmereUIDB) ~= "table" then EllesmereUIDB = {} end
        EllesmereUIDB.ppUIScale = ch.scale
        EllesmereUIDB.ppUIScaleAuto = false
    end,
})
