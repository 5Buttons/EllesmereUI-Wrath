if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_AuctionHouse335.lua
--
--  The 3.3.5 auction house in the retail look, on top of the window shell
--  Windows335 lays on AuctionFrame (key "auctionhouse"):
--    panels     dark insets behind the category list, the result lists and
--               the sell block, with a header strip under the sort buttons
--    filters    flat category rows (no FilterBg plates or tree lines), a
--               faint plate on the top-level classes
--    sort bar   column buttons without the WhoFrame column art, white labels
--    rows       browse, bid and auction rows without the name frame, a 1px
--               separator, a flat hover; the item icon squared with a border
--               in the item's rarity colour
--    controls   dropdowns as dark boxes, checkboxes, page arrows, the sell
--               slot as a house item slot
--  Which parts to cover follows ElvUI's 3.3.5 auction skin (no licence: ideas
--  only, no code); the look and the code are ours.
-------------------------------------------------------------------------------
local ADDON_NAME, ns = ...

local WSkin = ns.WSkin
if not (WSkin and WSkin.RegisterWindow) then return end
local Theme = WSkin.Theme
local GetFFD = WSkin.GetFFD

local ARROW_DOWN = "Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-arrow-down3.tga"
local PANEL = { 0, 0, 0, 0.25 }
local HEADER = { 0.02, 0.02, 0.02, 0.55 }
local LINE = { 1, 1, 1, 0.06 }

-------------------------------------------------------------------------------
--  Panels (AuctionFrame coordinates, measured on the stock 3.3.5 layout)
-------------------------------------------------------------------------------
-- { parent tab frame, left, top, right, bottom, header height }
local PANELS = {
    { "AuctionFrameBrowse", 19, 101, 183, 410 },          -- categories
    { "AuctionFrameBrowse", 186, 82, 823, 410, 19 },      -- results + sort bar
    { "AuctionFrameBid", 23, 52, 823, 411, 19 },          -- bids + sort bar
    { "AuctionFrameAuctions", 16, 51, 212, 412 },         -- sell block
    { "AuctionFrameAuctions", 215, 51, 823, 411, 19 },    -- own auctions + sort bar
}

local function Panels()
    local f = _G.AuctionFrame
    for i, p in ipairs(PANELS) do
        local parent = _G[p[1]]
        if parent and not GetFFD(parent)["ahPanel" .. i] then
            local panel = CreateFrame("Frame", nil, parent)
            panel:SetFrameLevel(parent:GetFrameLevel())
            panel:SetPoint("TOPLEFT", f, "TOPLEFT", p[2], -p[3])
            panel:SetPoint("BOTTOMRIGHT", f, "TOPLEFT", p[4], -p[5])
            local bg = WSkin.SolidTex(panel, "BACKGROUND", PANEL[1], PANEL[2], PANEL[3], PANEL[4])
            bg:SetAllPoints(panel)
            WSkin.AddBorder(panel)
            if p[6] then
                local hdr = WSkin.SolidTex(panel, "BORDER", HEADER[1], HEADER[2], HEADER[3], HEADER[4])
                hdr:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
                hdr:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
                hdr:SetHeight(p[6])
            end
            GetFFD(parent)["ahPanel" .. i] = panel
        end
    end
end

-------------------------------------------------------------------------------
--  Category list
-------------------------------------------------------------------------------
local function FilterButton(btn)
    local d = GetFFD(btn)
    if d.ah335 then return end
    d.ah335 = true
    local nt = _G[btn:GetName() .. "NormalTexture"]
    if nt then nt:SetAlpha(0) end
    local lines = _G[btn:GetName() .. "Lines"]
    if lines then lines:SetAlpha(0) end
    d.plate = WSkin.SolidTex(btn, "BACKGROUND", 1, 1, 1, 0.05)
    d.plate:SetAllPoints(btn)
    d.plate:Hide()
    WSkin.FlatRowHighlight(btn, btn:GetHighlightTexture())
end

-- Blizzard sets the plate's alpha per row type on every update: ours follows
-- the type instead (a plate on the classes, nothing under sub rows).
local function OnFilterType(btn, kind)
    local d = GetFFD(btn)
    if not d.ah335 then FilterButton(btn) end
    local nt = _G[btn:GetName() .. "NormalTexture"]
    if nt then nt:SetAlpha(0) end
    local lines = _G[btn:GetName() .. "Lines"]
    if lines then lines:SetAlpha(0) end
    if kind == "class" then d.plate:Show() else d.plate:Hide() end
end

-------------------------------------------------------------------------------
--  Sort bar
-------------------------------------------------------------------------------
local SORTS = {
    "BrowseQualitySort", "BrowseLevelSort", "BrowseDurationSort", "BrowseHighBidderSort", "BrowseCurrentBidSort",
    "BidQualitySort", "BidLevelSort", "BidDurationSort", "BidBuyoutSort", "BidStatusSort", "BidBidSort",
    "AuctionsQualitySort", "AuctionsDurationSort", "AuctionsHighBidderSort", "AuctionsBidSort",
}

local function SortButton(btn)
    local d = GetFFD(btn)
    if d.ah335 then return end
    d.ah335 = true
    local name = btn:GetName()
    for _, k in ipairs({ "Left", "Middle", "Right" }) do
        local t = _G[name .. k]
        if t then t:SetAlpha(0) end
    end
    local hl = btn:GetHighlightTexture()
    if hl then
        hl:SetTexture(1, 1, 1, 0.08)
        hl:SetBlendMode("BLEND")
        hl:ClearAllPoints()
        hl:SetAllPoints(btn)
    end
    -- a hairline between two columns
    local sep = WSkin.SolidTex(btn, "BORDER", LINE[1], LINE[2], LINE[3], 0.12)
    sep:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, -3)
    sep:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 3)
    sep:SetWidth(1)
    local fs = btn.GetFontString and btn:GetFontString()
    if fs then WSkin.White(fs) end
end

-------------------------------------------------------------------------------
--  Result rows
-------------------------------------------------------------------------------
local function PaintRowQuality(row)
    local d = GetFFD(row)
    if not (d.itemBtn and d.icon) then return end
    local name = d.name
    local r, g, b = 0, 0, 0
    if name and name:IsShown() then
        r, g, b = name:GetTextColor()
        -- white / grey names (common, poor) keep the black edge
        if r and math.abs(r - g) < 0.05 and math.abs(g - b) < 0.05 then r, g, b = 0, 0, 0 end
    end
    WSkin.QualityBorder(d.itemBtn, d.icon, r or 0, g or 0, b or 0)
end

local function Row(prefix, i)
    local row = _G[prefix .. i]
    if not row then return end
    local d = GetFFD(row)
    if d.ah335 then return end
    d.ah335 = true
    local hl = _G[prefix .. i .. "Highlight"]
    for _, r in ipairs({ row:GetRegions() }) do
        if r:GetObjectType() == "Texture" and r ~= hl then r:SetAlpha(0) end
    end
    if hl then
        hl:SetTexture(1, 1, 1, 0.07)
        hl:SetBlendMode("BLEND")
        hl:ClearAllPoints()
        hl:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        hl:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 1)
    end
    local sep = WSkin.SolidTex(row, "BORDER", LINE[1], LINE[2], LINE[3], LINE[4])
    sep:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 1)
    sep:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 1)
    sep:SetHeight(1)

    local item = _G[prefix .. i .. "Item"]
    local icon = _G[prefix .. i .. "ItemIconTexture"]
    if item and icon then
        WSkin.ItemButton(item, { icon = icon })
        d.itemBtn, d.icon = item, icon
    end
    -- the name's colour is the item's rarity (Blizzard sets it per update)
    d.name = _G[prefix .. i .. "Name"]
    if d.name then
        hooksecurefunc(d.name, "SetVertexColor", function() PaintRowQuality(row) end)
        hooksecurefunc(d.name, "Hide", function() PaintRowQuality(row) end)
    end
end

local ROWS = {
    { "BrowseButton", "NUM_BROWSE_TO_DISPLAY", 8 },
    { "BidButton", "NUM_BIDS_TO_DISPLAY", 9 },
    { "AuctionsButton", "NUM_AUCTIONS_TO_DISPLAY", 9 },
}

-------------------------------------------------------------------------------
--  Controls
-------------------------------------------------------------------------------
-- A UIDropDownMenu as one dark box (the friends status box's build): the
-- label-frame art and the chat-scroll arrow gone, clicks stay Blizzard's.
local function Dropdown(dd)
    if not dd or GetFFD(dd).ah335 then return end
    GetFFD(dd).ah335 = true
    local name = dd:GetName()
    local btn = _G[name .. "Button"]
    for _, suffix in ipairs({ "Left", "Middle", "Right" }) do
        local r = _G[name .. suffix]
        if r then r:SetAlpha(0) end
    end
    if btn then
        for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
            local t = btn[g](btn)
            if t then t:SetAlpha(0) end
        end
    end
    -- local box = CreateFrame("Frame", nil, dd)
    -- The box clicks too (2026-12-10: only the arrow button at its right end
    -- answered, the rest of the box was dead): it forwards to the button, so
    -- Blizzard's toggle, sound and anchor stay as they are.
    local box = CreateFrame("Button", nil, dd)
    GetFFD(dd).box = box
    if btn then
        box:EnableMouse(true)
        box:SetScript("OnClick", function() btn:Click() end)
        local boxHover = WSkin.SolidTex(box, "HIGHLIGHT", 1, 1, 1, 0.08)
        boxHover:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
        boxHover:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
    end
    box:SetFrameLevel(math.max(dd:GetFrameLevel() - 1, 0))
    -- the template's 32 px frame carries ~17 px of empty art on the left
    box:SetPoint("LEFT", dd, "LEFT", 17, 2)
    box:SetPoint("RIGHT", btn or dd, "RIGHT", btn and -3 or -15, btn and 0 or 2)
    box:SetHeight(22)
    local bg = WSkin.SolidTex(box, "BACKGROUND", Theme.bgR, Theme.bgG, Theme.bgB, Theme.bgA)
    bg:SetAllPoints(box)
    WSkin.AddBorder(box)
    if btn then
        local arrow = btn:CreateTexture(nil, "OVERLAY")
        arrow:SetTexture(ARROW_DOWN)
        arrow:SetSize(10, 10)
        arrow:SetPoint("CENTER", btn, "CENTER", -2, 0)
        arrow:SetAlpha(0.9)
        local hover = WSkin.SolidTex(btn, "HIGHLIGHT", 1, 1, 1, 0.08)
        hover:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
        hover:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
    end
    local text = _G[name .. "Text"]
    if text then WSkin.White(text) end
end

-- The sell slot draws the item as its normal texture (set on NEW_AUCTION_UPDATE).
local function SellSlot()
    local b = _G.AuctionsItemButton
    if not b or GetFFD(b).ah335 then return end
    GetFFD(b).ah335 = true
    for _, r in ipairs({ b:GetRegions() }) do
        if r:GetObjectType() == "Texture" then
            local p = r:GetTexture()
            if type(p) == "string" and p:lower():find("itemslot", 1, true) then r:SetAlpha(0) end
        end
    end
    local bg = WSkin.SolidTex(b, "BACKGROUND", Theme.insetR, Theme.insetG, Theme.insetB, Theme.insetA)
    bg:SetAllPoints(b)
    local hl = b:GetHighlightTexture()
    if hl then hl:SetTexture(1, 1, 1, 0.12) end
    local edge = CreateFrame("Frame", nil, b)
    edge:SetAllPoints(b)
    local function Paint()
        local nt = b:GetNormalTexture()
        if nt then
            nt:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            nt:ClearAllPoints()
            nt:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
            nt:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
        end
        local _, _, _, quality = GetAuctionSellItemInfo()
        local r, g, bb = 0.25, 0.25, 0.25
        if nt and quality and quality > 1 then r, g, bb = GetItemQualityColor(quality) end
        WSkin.QualityBorder(edge, b, r, g, bb)
    end
    b:HookScript("OnEvent", Paint)
    Paint()
end

local function Controls()
    for _, n in ipairs({ "BrowseDropDown", "PriceDropDown", "DurationDropDown" }) do Dropdown(_G[n]) end
    for _, n in ipairs({ "IsUsableCheckButton", "ShowOnPlayerCheckButton" }) do
        local cb = _G[n]
        if cb then WSkin.Checkbox(cb, { borderInset = 4, hover = 0.06 }) end
    end
    if _G.BrowsePrevPageButton then
        _G.BrowsePrevPageButton:SetSize(22, 22)
        WSkin.PageButton(_G.BrowsePrevPageButton, "<", 12)
    end
    if _G.BrowseNextPageButton then
        _G.BrowseNextPageButton:SetSize(22, 22)
        WSkin.PageButton(_G.BrowseNextPageButton, ">", 12)
    end
    SellSlot()
    -- the tabs flush under the shell (it ends 8 above the frame, see
    -- Windows335); Blizzard hangs them 11 up, 12 px below the old shell
    local tab1 = _G.AuctionFrameTab1
    if tab1 then
        tab1:ClearAllPoints()
        tab1:SetPoint("TOPLEFT", _G.AuctionFrame, "BOTTOMLEFT", 15, 8)
    end
end

-------------------------------------------------------------------------------
--  Apply
-------------------------------------------------------------------------------
local hooked
local function Apply()
    if not _G.AuctionFrame then return end
    Panels()
    for i = 1, (NUM_FILTERS_TO_DISPLAY or 15) do
        local b = _G["AuctionFilterButton" .. i]
        if b then FilterButton(b) end
    end
    for _, n in ipairs(SORTS) do
        if _G[n] then SortButton(_G[n]) end
    end
    for _, r in ipairs(ROWS) do
        for i = 1, (_G[r[2]] or r[3]) do Row(r[1], i) end
    end
    Controls()
    if not hooked then
        hooked = true
        hooksecurefunc("FilterButton_SetType", OnFilterType)
    end
end

ns.AuctionHouse335 = Apply   -- harness
-- shared with EUI_GroupFinder335.lua (LFR browse headers, LFD / LFR dropdowns)
ns.Dropdown335 = Dropdown
ns.SortButton335 = SortButton

WSkin.RegisterWindow({
    key = "auctionhouse",
    addons = { Blizzard_AuctionUI = true },
    apply = WSkin.WindowCallback("auctionhouse", Apply),
})
