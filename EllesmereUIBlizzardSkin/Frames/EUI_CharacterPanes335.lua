if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_CharacterPanes335.lua
--
--  The character window's narrow tabs in the modern sheet's look: Reputation,
--  Skills and Currency (Blizzard_TokenUI). Blizzard's own lists are kept (their
--  scrolling, clicks, detail frames and tooltips stay the client's); what goes
--  is 3.3.5's art: the parchment quadrants, the tree lines, the bar end caps,
--  the bar borders and the +/- buttons. Rows become flat plates with the house
--  font, bars flat fills in their standing / cost colour over a dark track
--  with a 1px edge, headers white with a +/- of text.
--
--  Blizzard repaints these rows on every update (font objects, textures,
--  colours), so the look is laid on again in post-hooks of the update
--  functions; the one-time work (fades, plates, edges) is guarded per row.
--  Part of the Character Sheet card (key "charsheet"): Off keeps Blizzard's.
-------------------------------------------------------------------------------
local ADDON_NAME, ns = ...

local WSkin = ns.WSkin
if not (WSkin and WSkin.RegisterWindow) then return end
local Theme = WSkin.Theme

local FLAT = "Interface\\Buttons\\WHITE8X8"
local PLATE = { 0.15, 0.15, 0.15, 0.55 }
local TRACK = { 0.04, 0.04, 0.04, 0.85 }

-- Font objects: a button swaps its label's font on every state change, a
-- SetFont on the string would not last; a font object of ours does.
local fonts = {}
local function Font(size, r, g, b)
    local key = size .. ":" .. (r or 1) .. (g or 1) .. (b or 1)
    if fonts[key] then return fonts[key] end
    local f = CreateFont("EUICharPanes335Font" .. (#fonts + 1))
    f:SetFont(Theme.fontPath, size, Theme.fontFlag or "")
    f:SetShadowOffset(1, -1)
    f:SetShadowColor(0, 0, 0, 0.8)
    f:SetTextColor(r or 1, g or 1, b or 1)
    fonts[key] = f
    fonts[#fonts + 1] = f
    return f
end

local function Fade(t)
    if t then t:SetAlpha(0) end
end

local function Plate(parent, layer, sub, c)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or -7)
    t:SetTexture(FLAT)
    c = c or PLATE
    t:SetVertexColor(c[1], c[2], c[3], c[4])
    return t
end

-- The mouse-over of a row: a HIGHLIGHT layer texture shows by itself, and
-- LockHighlight (the selected faction / skill / token) keeps it on.
local function Hover(btn, region)
    local h = btn:CreateTexture(nil, "HIGHLIGHT")
    h:SetTexture(FLAT)
    h:SetVertexColor(1, 1, 1, 0.07)
    h:SetAllPoints(region or btn)
    return h
end

-- A drawn +/- (retail's thin dash) in place of 3.3.5's square buttons. Kept
-- with a SetText("-" / "+" / "") face so the callers read as before.
-- local function Sign(parent, anchor, x)
--     local fs = parent:CreateFontString(nil, "OVERLAY")
--     fs:SetFontObject(Font(13))
--     fs:SetPoint("LEFT", anchor or parent, "LEFT", x or 4, 0)
--     return fs
-- end
local function Sign(parent, anchor, x)
    local h = parent:CreateTexture(nil, "OVERLAY")
    h:SetTexture(FLAT)
    h:SetVertexColor(0.8, 0.8, 0.8, 1)
    h:SetSize(9, 2)
    h:SetPoint("LEFT", anchor or parent, "LEFT", x or 4, 0)
    local v = parent:CreateTexture(nil, "OVERLAY")
    v:SetTexture(FLAT)
    v:SetVertexColor(0.8, 0.8, 0.8, 1)
    v:SetSize(2, 9)
    v:SetPoint("CENTER", h, "CENTER")
    local sign = {}
    function sign:SetText(t)
        h:SetShown(t == "-" or t == "+")
        v:SetShown(t == "+")
    end
    sign:SetText("")
    return sign
end

-- A flat status bar: the fill flat, the track dark, a 1px black edge.
-- 3.3.5 has no texture sublevels (CreateTexture's 4th argument is ignored):
-- a track in the bar's own layer drew over the fill on some rows. It lives
-- on a frame of its own one level below the bar (a child, so it hides with it).
local function FlatBar(bar)
    bar:SetStatusBarTexture(FLAT)
    -- local track = Plate(bar, "BACKGROUND", -8, TRACK)
    local under = CreateFrame("Frame", nil, bar)
    under:SetAllPoints(bar)
    under:SetFrameLevel(math.max(bar:GetFrameLevel() - 1, 0))
    local track = Plate(under, "BACKGROUND", nil, TRACK)
    track:SetAllPoints(bar)
    WSkin.BorderRegion(bar, bar)
    return track
end

-- A 1px black edge around a region that can be hidden again (an empty icon).
local function IconEdge(parent, region)
    local e = {}
    for i = 1, 4 do
        local t = parent:CreateTexture(nil, "OVERLAY")
        t:SetTexture(0, 0, 0, 1)
        e[i] = t
    end
    e[1]:SetPoint("TOPLEFT", region, -1, 1);     e[1]:SetPoint("TOPRIGHT", region, 1, 1);     e[1]:SetHeight(1)
    e[2]:SetPoint("BOTTOMLEFT", region, -1, -1); e[2]:SetPoint("BOTTOMRIGHT", region, 1, -1); e[2]:SetHeight(1)
    e[3]:SetPoint("TOPLEFT", region, -1, 1);     e[3]:SetPoint("BOTTOMLEFT", region, -1, -1); e[3]:SetWidth(1)
    e[4]:SetPoint("TOPRIGHT", region, 1, 1);     e[4]:SetPoint("BOTTOMRIGHT", region, 1, -1); e[4]:SetWidth(1)
    function e.Show(on)
        for i = 1, 4 do e[i]:SetShown(on) end
    end
    return e
end

local function FadeArt(frame)
    if frame then WSkin.FadeRegions(frame) end
end

local ns335 = ns.CharPanes335 or {}
ns.CharPanes335 = ns335

--------------------------------------------------------------------------------
--  Reputation
--------------------------------------------------------------------------------
local repRows = {}

local function RepRow(i)
    local name = "ReputationBar" .. i
    local row = _G[name]
    if not row then return end
    if repRows[row] then return repRows[row] end
    local d = {}
    repRows[row] = d
    for _, n in ipairs({ "Background", "LeftLine", "BottomLine", "ReputationBarLeftTexture",
            "ReputationBarRightTexture", "ReputationBarHighlight1", "ReputationBarHighlight2",
            "ReputationBarAtWarHighlight1", "ReputationBarAtWarHighlight2" }) do
        Fade(_G[name .. n])
    end
    d.bar = _G[name .. "ReputationBar"]
    d.title = _G[name .. "FactionName"]
    d.standing = _G[name .. "ReputationBarFactionStanding"]
    d.button = _G[name .. "ExpandOrCollapseButton"]
    d.plate = Plate(row)
    d.plate:SetAllPoints(row)
    Hover(row)
    FlatBar(d.bar)
    -- at war: a red edge on the plate instead of 3.3.5's red bar glow
    d.war = Plate(row, "BACKGROUND", -6, { 0.8, 0.1, 0.1, 0.35 })
    d.war:SetAllPoints(row)
    d.war:Hide()
    if d.button then
        local nt = d.button:GetNormalTexture()
        if nt then nt:SetAlpha(0) end
        local ht = d.button:GetHighlightTexture()
        if ht then ht:SetAlpha(0) end
        Fade(_G[d.button:GetName() .. "Highlight"])
        d.sign = Sign(d.button, d.button, 2)
    end
    return d
end

function ns335.UpdateReputation()
    local offset = FauxScrollFrame_GetOffset(ReputationListScrollFrame)
    local numFactions = GetNumFactions()
    for i = 1, NUM_FACTIONS_DISPLAYED do
        local d = RepRow(i)
        local index = offset + i
        if d and index <= numFactions then
            local _, _, _, _, _, _, atWar, _, isHeader, isCollapsed, hasRep, _, isChild = GetFactionInfo(index)
            local plain = not isHeader or hasRep
            -- d.plate:SetShown(plain and true or false)
            d.plate:Hide()
            d.war:SetShown(atWar and true or false)
            if isHeader and not isChild then
                d.title:SetFontObject(Font(13))
            elseif isHeader then
                d.title:SetFontObject(Font(12))
            else
                -- d.title:SetFontObject(Font(11, 0.86, 0.86, 0.86))
                d.title:SetFontObject(Font(12))
            end
            d.standing:SetFontObject(Font(10))
            if d.sign then
                local nt = d.button:GetNormalTexture()
                if nt then nt:SetAlpha(0) end
                d.sign:SetText(isCollapsed and "+" or "-")
            end
        end
    end
    Fade(ReputationFrameTopTreeTexture)
    Fade(ReputationFrameTopTreeTexture2)
end

local repDone, skillDone, tokenDone
local function SkinReputation()
    local f = _G.ReputationFrame
    if not f or repDone then return end
    repDone = true
    FadeArt(f)
    for _, n in ipairs({ "ReputationFrameFactionLabel", "ReputationFrameStandingLabel" }) do
        local fs = _G[n]
        if fs then fs:SetFontObject(Font(11, 0.7, 0.7, 0.7)) end
    end
    FadeArt(_G.ReputationListScrollFrame)
    for i = 1, NUM_FACTIONS_DISPLAYED do RepRow(i) end
    hooksecurefunc("ReputationFrame_Update", ns335.UpdateReputation)
    if f:IsVisible() then ns335.UpdateReputation() end
end

--------------------------------------------------------------------------------
--  Skills
--------------------------------------------------------------------------------
local skillRows, skillHeads = {}, {}

local function SkillHead(btn)
    if not btn then return end
    if skillHeads[btn] then return skillHeads[btn] end
    local d = {}
    skillHeads[btn] = d
    local head = Font(12)
    btn:SetNormalFontObject(head)
    btn:SetHighlightFontObject(head)
    if btn.SetDisabledFontObject then btn:SetDisabledFontObject(Font(12, 0.5, 0.5, 0.5)) end
    for _, get in ipairs({ "GetNormalTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
        local t = btn[get] and btn[get](btn)
        if t then t:SetAlpha(0) end
    end
    d.sign = Sign(btn, btn, 6)
    Hover(btn)
    return d
end

local function SkillHeadSign(btn, expanded)
    local d = SkillHead(btn)
    if not d then return end
    local nt = btn:GetNormalTexture()
    if nt then nt:SetAlpha(0) end
    d.sign:SetText(expanded and "-" or "+")
end

local function SkillBar(bar)
    if not bar then return end
    if skillRows[bar] then return skillRows[bar] end
    local name = bar:GetName()
    local d = {}
    skillRows[bar] = d
    d.track = FlatBar(bar)
    d.name = _G[name .. "SkillName"]
    d.rank = _G[name .. "SkillRank"]
    d.bg = _G[name .. "Background"]
    Fade(_G[name .. "FillBar"])
    -- the list bars' Border is a button (click, highlight), the detail
    -- bar's a plain texture
    local border = _G[name .. "Border"]
    if border and border:GetObjectType() ~= "Button" then
        Fade(border)
    elseif border then
        local nt = border:GetNormalTexture()
        if nt then nt:SetAlpha(0) end
        local ht = border:GetHighlightTexture()
        if ht then
            -- 3.3.5's highlight is the 281x32 border art; ours is the bar
            ht:SetTexture(FLAT)
            ht:SetVertexColor(1, 1, 1, 0.12)
            ht:ClearAllPoints()
            ht:SetAllPoints(bar)
        end
    end
    if d.name then d.name:SetFontObject(Font(11)) end
    if d.rank then d.rank:SetFontObject(Font(11, 0.82, 0.82, 0.82)) end
    return d
end

-- Blizzard paints each bar in its cost colour at half alpha over a half-alpha
-- background: the fill is kept in its hue, made solid, the background dark.
-- Its plain blue (the template's 0.25/0.25/0.75) is too loud on the dark
-- plate: a softer steel blue in its place (wish 2026-12-09).
local SOFT_BLUE = { 0.26, 0.40, 0.62 }
local function PaintSkillBar(bar)
    local d = SkillBar(bar)
    if not d then return end
    local r, g, b = bar:GetStatusBarColor()
    if b > r + 0.2 and b > g + 0.2 then r, g, b = SOFT_BLUE[1], SOFT_BLUE[2], SOFT_BLUE[3] end
    bar:SetStatusBarColor(r, g, b, 0.85)
    if d.bg then d.bg:SetVertexColor(0, 0, 0, 0) end
    if d.name then d.name:SetTextColor(1, 1, 1) end
end

function ns335.UpdateSkillRow(statusBarID)
    local label = _G["SkillTypeLabel" .. statusBarID]
    if label and label:IsShown() then SkillHeadSign(label, label.isExpanded) end
    local bar = _G["SkillRankFrame" .. statusBarID]
    if bar and bar:IsShown() then PaintSkillBar(bar) end
end

local function SkinSkills()
    local f = _G.SkillFrame
    if not f or skillDone then return end
    skillDone = true
    FadeArt(f)
    FadeArt(_G.SkillFrameExpandButtonFrame)
    FadeArt(_G.SkillListScrollFrame)
    FadeArt(_G.SkillDetailScrollFrame)
    -- a hairline where 3.3.5's divider bar ran between list and detail
    local bar = _G.SkillFrameHorizontalBarLeft
    if bar then
        local line = Plate(f, "ARTWORK", 0, { 1, 1, 1, 0.12 })
        line:SetHeight(1)
        line:SetPoint("LEFT", bar, "LEFT", 14, 0)
        line:SetPoint("RIGHT", f, "RIGHT", -44, 0)
        line:SetPoint("TOP", bar, "TOP", 0, -8)
    end
    for i = 1, SKILLS_TO_DISPLAY or 12 do
        SkillHead(_G["SkillTypeLabel" .. i])
        SkillBar(_G["SkillRankFrame" .. i])
    end
    SkillHead(_G.SkillFrameCollapseAllButton)
    local detail = _G.SkillDetailStatusBar
    if detail then
        SkillBar(detail)
        local dt = _G.SkillDetailStatusBarFillBar
        Fade(dt)
    end
    for _, n in ipairs({ "SkillDetailDescriptionText", "SkillDetailCostText" }) do
        local fs = _G[n]
        if fs then WSkin.Font(fs) end
    end
    hooksecurefunc("SkillFrame_SetStatusBar", ns335.UpdateSkillRow)
    hooksecurefunc("SkillFrame_UpdateSkills", function()
        local all = _G.SkillFrameCollapseAllButton
        if all then SkillHeadSign(all, all.isExpanded) end
    end)
    if detail then
        hooksecurefunc("SkillDetailFrame_SetStatusBar", function() PaintSkillBar(detail) end)
    end
    if f:IsVisible() then SkillFrame_UpdateSkills() end
end

--------------------------------------------------------------------------------
--  Currency (Blizzard_TokenUI, load on demand)
--------------------------------------------------------------------------------
local tokenRows = {}

local function TokenRow(btn)
    if tokenRows[btn] then return tokenRows[btn] end
    local d = {}
    tokenRows[btn] = d
    Fade(btn.categoryLeft)
    Fade(btn.categoryRight)
    Fade(btn.expandIcon)
    -- retail's list has no stripes
    -- if btn.stripe then
    --     btn.stripe:SetTexture(FLAT)
    --     btn.stripe:SetVertexColor(1, 1, 1, 0.03)
    -- end
    if btn.stripe then btn.stripe:SetAlpha(0) end
    d.plate = Plate(btn)
    d.plate:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    d.plate:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 1)
    if btn.icon then
        WSkin.SetIconCrop(btn.icon, 0.08)
        -- WSkin.BorderRegion(btn, btn.icon)
        d.edge = IconEdge(btn, btn.icon)
    end
    local head = Font(12)
    btn:SetNormalFontObject(head)
    btn:SetHighlightFontObject(head)
    d.sign = Sign(btn, btn, 6)
    -- headers read left, after the sign (3.3.5 centres the button text)
    local label = btn:GetFontString()
    if label then
        label:ClearAllPoints()
        label:SetPoint("LEFT", btn, "LEFT", 22, 0)
        label:SetJustifyH("LEFT")
    end
    return d
end

function ns335.UpdateTokens()
    local container = _G.TokenFrameContainer
    if not (container and container.buttons) then return end
    for _, btn in ipairs(container.buttons) do
        local d = TokenRow(btn)
        if btn:IsShown() then
            local header = btn.isHeader
            -- d.plate:SetShown(not header)
            d.plate:Hide()
            d.sign:SetText(header and (btn.isExpanded and "-" or "+") or "")
            -- headers have no icon: no empty framed box at the right
            if d.edge then d.edge.Show(not header) end
            -- Blizzard re-sets the highlight art per row type on each update
            if btn.highlight then
                btn.highlight:SetTexture(FLAT)
                btn.highlight:SetVertexColor(1, 1, 1, 0.07)
                btn.highlight:ClearAllPoints()
                btn.highlight:SetAllPoints(btn)
            end
            if not header then
                -- the icon's crop is reset with each SetTexture
                if btn.extraCurrencyType ~= 2 and btn.icon then WSkin.SetIconCrop(btn.icon, 0.08) end
                local zero = btn.count and btn.count:GetText() == "0"
                local c = zero and 0.5 or 1
                btn.name:SetFontObject(Font(11, c, c, c))
                btn.count:SetFontObject(Font(11, c, c, c))
            end
        end
    end
end

local function SkinTokens()
    local f = _G.TokenFrame
    if not f or tokenDone then return end
    tokenDone = true
    FadeArt(f)
    local container = _G.TokenFrameContainer
    if not container then return end
    FadeArt(container)
    if container.buttons then
        for _, btn in ipairs(container.buttons) do TokenRow(btn) end
    end
    hooksecurefunc("TokenFrame_Update", ns335.UpdateTokens)
    -- the scroll frame keeps its own reference to the update function
    if type(container.update) == "function" then
        hooksecurefunc(container, "update", ns335.UpdateTokens)
    end
    if f:IsVisible() then ns335.UpdateTokens() end
end

ns335.SkinReputation = SkinReputation
ns335.SkinSkills = SkinSkills
ns335.SkinTokens = SkinTokens

WSkin.RegisterWindow({
    key = "charsheet",
    frames = { "CharacterFrame" },   -- built on first open (perf)
    apply = WSkin.WindowCallback("charsheet", function()
        SkinReputation()
        SkinSkills()
    end),
})

WSkin.RegisterWindow({
    key = "charsheet",
    addons = { Blizzard_TokenUI = true },
    apply = WSkin.WindowCallback("charsheet", SkinTokens),
})
