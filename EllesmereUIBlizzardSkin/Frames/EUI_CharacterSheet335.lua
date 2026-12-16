if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
--------------------------------------------------------------------------------
--  EUI_CharacterSheet335.lua
--
--  The modern character sheet on 3.3.5a's paper doll (the retail EllesmereUI
--  sheet, 2026-12-09 screenshot): a wide window while the Character tab is
--  open, the slots in two columns around the model with quality edges and
--  item levels beside them, the weapons under the model, and a sidebar with
--  Character / Titles / Equipment tabs, the average item level and the stat
--  categories as collapsible sections.
--
--  Nothing of 3.3.5 is protected here (equipping goes through
--  PickupInventoryItem), so Blizzard's frames are moved and resized directly.
--  The stats are Blizzard's own: each category is six StatFrameTemplate rows
--  of ours handed to UpdatePaperdollStats (the code behind the two stat
--  dropdowns), so values, colours and tooltips stay the client's.
--
--  Structure after ElvUI_Enhanced (ElvUI-WotLK, the Cataclysm sidebar on
--  3.3.5) and DragonUI's character panel (MIT); code and look are ours.
--  Part of the Character Sheet card (key "charsheet"): Off keeps Blizzard's.
--------------------------------------------------------------------------------
local ADDON_NAME, ns = ...
local EllesmereUI = _G.EllesmereUI
if not EllesmereUI then return end
local WSkin = ns.WSkin
if not (WSkin and WSkin.RegisterWindow) then return end
local Theme = WSkin.Theme

local CS = {}
ns.CharSheet335 = CS

-- Geometry (CharacterFrame coordinates). The shell covers the frame minus
-- the standard 11/12/32/76 margins; the content box below is that area.
local L, T, R, B = 11, 12, 32, 76
local CW, CH = 620, 444                       -- content width / height
local WIDE_W, WIDE_H = L + CW + R, T + CH + B   -- 663 x 532
local NARROW_W, NARROW_H = 384, 512
local SLOT, PITCH = 36, 41
local TOP = 52                                  -- slots start below the header
local COL_L = 14                                -- left column x in the content
local MODEL_X, MODEL_W = 90, 220
local COL_R = MODEL_X + MODEL_W + 34            -- right column x
local SIDE_X = COL_R + SLOT + 14                -- sidebar x
local SIDE_W = CW - SIDE_X - 8

local FLAT = "Interface\\Buttons\\WHITE8X8"
local GREEN = { 0.047, 0.824, 0.616 }

local LEFT_SLOTS = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist" }
local RIGHT_SLOTS = { "Hands", "Waist", "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1" }
local WEAPONS = { "MainHand", "SecondaryHand", "Ranged" }

local function DB()
    local db = EllesmereUIDB
    if not db then return {} end
    db.charSheet335 = db.charSheet335 or {}
    return db.charSheet335
end

local function Content(x, y)  -- content point -> CharacterFrame TOPLEFT offset
    return L + x, -(T + y)
end

local function Text(parent, size, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont(Theme.fontPath, size or 11, Theme.fontFlag or "")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.8)
    return fs
end

-- A 1px edge of four textures around a region, recoloured per quality.
local function Edge(parent, region)
    local e = {}
    for i = 1, 4 do
        local t = parent:CreateTexture(nil, "OVERLAY", nil, 7)
        t:SetTexture(FLAT)
        e[i] = t
    end
    e[1]:SetPoint("TOPLEFT", region, -1, 1);     e[1]:SetPoint("TOPRIGHT", region, 1, 1);      e[1]:SetHeight(1)
    e[2]:SetPoint("BOTTOMLEFT", region, -1, -1); e[2]:SetPoint("BOTTOMRIGHT", region, 1, -1);  e[2]:SetHeight(1)
    e[3]:SetPoint("TOPLEFT", region, -1, 1);     e[3]:SetPoint("BOTTOMLEFT", region, -1, -1);  e[3]:SetWidth(1)
    e[4]:SetPoint("TOPRIGHT", region, 1, 1);     e[4]:SetPoint("BOTTOMRIGHT", region, 1, -1);  e[4]:SetWidth(1)
    function e.Color(r, g, b)
        for i = 1, 4 do e[i]:SetVertexColor(r, g, b, 1) end
    end
    e.Color(0, 0, 0)
    return e
end

--------------------------------------------------------------------------------
--  Item slots
--------------------------------------------------------------------------------
local slotData = {}   -- button -> { edge, ilvl, side }

local function ItemLevelOf(slotID)
    local link = GetInventoryItemLink("player", slotID)
    if not link then return nil end
    local _, _, quality, level = GetItemInfo(link)
    return level, quality or GetInventoryItemQuality("player", slotID)
end

-- Enchant and gems beside each slot (the MoP fork's slot readout, EllesmereUI
-- MoP, same author and licence; its read technique on 3.3.5's tooltip):
-- the enchant is the line the item's tooltip has and the same link with its
-- enchant id cleared lacks (3.3.5 prints a permanent enchant as a bare green
-- line); gems come from the link's gem ids (fields 3..6), empty sockets from
-- the tooltip's "Red Socket" lines. One hidden tooltip, read once per link.
local SCAN = "EUICharSheetScanTooltip"
local scanTip
local readCache, readCount = {}, 0
local SOCKET_ART = "Interface\\ItemSocketingFrame\\UI-EmptySocket-"
local SOCKETS = {}   -- tooltip line -> socket art
for _, k in ipairs({ "RED", "YELLOW", "BLUE", "META", "PRISMATIC" }) do
    local s = _G["EMPTY_SOCKET_" .. k]
    if s then SOCKETS[s] = SOCKET_ART .. (k == "PRISMATIC" and "Prismatic" or k:sub(1, 1) .. k:sub(2):lower()) end
end

local function TipLines(link)
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    scanTip:SetHyperlink(link)
    local lines = {}
    for i = 1, scanTip:NumLines() do
        local fs = _G[SCAN .. "TextLeft" .. i]
        lines[i] = (fs and fs:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    end
    scanTip:Hide()
    return lines
end

-- info = { enchant = text or nil, gems = { { icon, link } ... } }, complete
local function ReadItem(link)
    local hit = readCache[link]
    if hit then return hit end
    if not scanTip then scanTip = CreateFrame("GameTooltip", SCAN, nil, "GameTooltipTemplate") end
    local with = TipLines(link)
    if not with[1] or with[1] == RETRIEVING_ITEM_INFO then return nil end
    local info = { gems = {} }
    if (tonumber(link:match("item:%d+:(%-?%d+)")) or 0) > 0 then
        local without = TipLines((link:gsub("(item:%d+:)%-?%d+", "%10", 1)))
        if without[1] == with[1] then
            local left = {}
            for i = 1, #without do left[without[i]] = (left[without[i]] or 0) + 1 end
            for i = 2, #with do
                local t = with[i]
                if (left[t] or 0) > 0 then left[t] = left[t] - 1
                elseif t:find("%S") then info.enchant = t; break end
            end
        end
    end
    -- local g = { link:match("item:%d+:%-?%d+:(%-?%d+):(%-?%d+):(%-?%d+):(%-?%d+)") }
    -- for i = 1, 4 do
    --     local id = tonumber(g[i])
    --     if id and id > 0 then
    --         info.gems[#info.gems + 1] = { icon = GetItemIcon(id), link = "item:" .. id }
    --     end
    -- end
    -- 3.3.5a: the link's gem fields are SpellItemEnchantment ids, not item ids, so the
    -- icon above was some unrelated item's. GetItemGem maps them to the gem item through
    -- the enchant's source item (GameUI_Scripts.cpp), which gives Wrath's own gem icon.
    -- A gem not in the item cache yet answers nothing: the read is then not cached.
    local g = { link:match("item:%d+:%-?%d+:(%-?%d+):(%-?%d+):(%-?%d+)") }
    local partial = false
    for i = 1, 3 do
        local id = tonumber(g[i])
        if id and id > 0 then
            local _, gemLink = GetItemGem(link, i)
            if gemLink then
                info.gems[#info.gems + 1] = { icon = GetItemIcon(gemLink), link = gemLink }
            else
                partial = true
            end
        end
    end
    for i = 2, #with do
        local art = SOCKETS[with[i]]
        if art then info.gems[#info.gems + 1] = { icon = art, socket = with[i] } end
    end
    if partial then return info end
    if readCount >= 400 then wipe(readCache); readCount = 0 end
    readCache[link] = info
    readCount = readCount + 1
    return info
end

local GEM = 12
local function GemIcon(d, i, btn)
    local t = d.gems[i]
    if t then return t end
    local h = CreateFrame("Frame", nil, btn)
    h:SetSize(GEM, GEM)
    local prev = d.gems[i - 1] and d.gems[i - 1].frame or d.ilvl
    if d.side == "right" then h:SetPoint("RIGHT", prev, "LEFT", -3, 0) else h:SetPoint("LEFT", prev, "RIGHT", 3, 0) end
    local tex = h:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints(h)
    h:SetScript("OnEnter", function(self)
        if not self.gem then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.gem.link then GameTooltip:SetHyperlink(self.gem.link) else GameTooltip:SetText(self.gem.socket, 1, 1, 1) end
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function() GameTooltip:Hide() end)
    t = { frame = h, tex = tex }
    d.gems[i] = t
    return t
end

-- Wrath Essentials > General > Character Sheet: both on unless switched off.
local function ShowEnchants() return DB().showEnchants ~= false end
local function ShowGems() return DB().showGems ~= false end

local function PaintReadout(btn, d, r, g, b)
    if not d.ench then return end
    -- local link = GetInventoryItemLink("player", btn:GetID())
    -- local info = link and ReadItem(link)
    local ench, gems = ShowEnchants(), ShowGems()
    local link = (ench or gems) and GetInventoryItemLink("player", btn:GetID())
    local info = link and ReadItem(link)
    -- d.ench:SetText(info and info.enchant or "")
    d.ench:SetText(ench and info and info.enchant or "")
    d.ench:SetTextColor(r + (1 - r) * 0.5, g + (1 - g) * 0.5, b + (1 - b) * 0.5)
    -- local n = info and #info.gems or 0
    local n = gems and info and #info.gems or 0
    for i = 1, n do
        local gi = GemIcon(d, i, btn)
        local gem = info.gems[i]
        gi.tex:SetTexture(gem.icon)
        if gem.link then gi.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) else gi.tex:SetTexCoord(0, 1, 0, 1) end
        gi.frame.gem = gem
        gi.frame:Show()
    end
    for i = n + 1, #d.gems do d.gems[i].frame:Hide(); d.gems[i].frame.gem = nil end
end

local function UpdateSlot(btn)
    local d = slotData[btn]
    if not d then return end
    local level, quality = ItemLevelOf(btn:GetID())
    if quality and quality > 1 then
        local r, g, b = GetItemQualityColor(quality)
        d.edge.Color(r, g, b)
        d.ilvl:SetTextColor(r, g, b)
    else
        d.edge.Color(0, 0, 0)
        d.ilvl:SetTextColor(0.85, 0.85, 0.85)
    end
    -- shirts and tabards carry a level that says nothing
    if level and level > 1 and not d.noLevel then d.ilvl:SetText(level) else d.ilvl:SetText("") end
    local r, g, b = 0.85, 0.85, 0.85
    if quality and quality > 1 then r, g, b = GetItemQualityColor(quality) end
    PaintReadout(btn, d, r, g, b)
end

local function SkinSlot(name, side)
    local btn = _G["Character" .. name .. "Slot"]
    if not btn or slotData[btn] then return btn end
    local d = {}
    slotData[btn] = d
    btn:SetSize(SLOT, SLOT)
    local nt = btn:GetNormalTexture()
    if nt then nt:SetAlpha(0) end
    local icon = _G[btn:GetName() .. "IconTexture"]
    if icon then
        icon:ClearAllPoints()
        icon:SetAllPoints(btn)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    local bg = btn:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetTexture(0.05, 0.05, 0.05, 0.9)
    bg:SetAllPoints(btn)
    d.edge = Edge(btn, btn)
    local hl = btn:GetHighlightTexture()
    if hl then
        hl:SetTexture(1, 1, 1, 0.15)
        hl:SetAllPoints(btn)
    end
    d.ilvl = Text(btn, 12)
    -- if side == "left" then
    --     d.ilvl:SetPoint("LEFT", btn, "RIGHT", 6, 0)
    -- elseif side == "right" then
    --     d.ilvl:SetPoint("RIGHT", btn, "LEFT", -6, 0)
    -- else
    --     d.ilvl:SetPoint("BOTTOM", btn, "TOP", 0, 3)
    -- end
    -- MoP readout: item level (and gems) along the slot's top edge, the
    -- enchant along its bottom edge, outlined (it sits over the model)
    d.side = side
    d.gems = {}
    d.ench = Text(btn, 9)
    d.ench:SetFont(Theme.fontPath, 9, "OUTLINE")
    d.ench:SetWidth(120)
    d.ench:SetWordWrap(false)
    if side == "left" then
        d.ilvl:SetPoint("TOPLEFT", btn, "TOPRIGHT", 6, -3)
        d.ench:SetPoint("BOTTOMLEFT", btn, "BOTTOMRIGHT", 6, 3)
        d.ench:SetJustifyH("LEFT")
    elseif side == "right" then
        d.ilvl:SetPoint("TOPRIGHT", btn, "TOPLEFT", -6, -3)
        d.ench:SetPoint("BOTTOMRIGHT", btn, "BOTTOMLEFT", -6, 3)
        d.ench:SetJustifyH("RIGHT")
    else
        d.ilvl:SetPoint("BOTTOM", btn, "TOP", 0, 3)
        d.ench:SetPoint("BOTTOM", d.ilvl, "TOP", 0, 2)
        d.ench:SetJustifyH("CENTER")
    end
    d.noLevel = (name == "Shirt" or name == "Tabard")
    return btn
end

local function PlaceSlots()
    for i, name in ipairs(LEFT_SLOTS) do
        local btn = SkinSlot(name, "left")
        if btn then
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", CharacterFrame, "TOPLEFT", Content(COL_L, TOP + (i - 1) * PITCH))
        end
    end
    for i, name in ipairs(RIGHT_SLOTS) do
        local btn = SkinSlot(name, "right")
        if btn then
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", CharacterFrame, "TOPLEFT", Content(COL_R, TOP + (i - 1) * PITCH))
        end
    end
    -- weapons centred under the model; item levels outside the pair's ends
    local wy = TOP + #LEFT_SLOTS * PITCH + 4
    local cx = MODEL_X + MODEL_W / 2
    local sides = { "right", "top", "left" }
    for i, name in ipairs(WEAPONS) do
        local btn = SkinSlot(name, sides[i])
        if btn then
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", CharacterFrame, "TOPLEFT",
                Content(cx - SLOT / 2 + (i - 2) * (SLOT + 10), wy))
        end
    end
    -- 3.3.5's ammo slot: under the trinkets, in the weapon row
    local ammo = _G.CharacterAmmoSlot
    if ammo then
        if not slotData[ammo] then
            slotData[ammo] = { edge = Edge(ammo, ammo), ilvl = Text(ammo, 12), noLevel = true }
            local nt = ammo:GetNormalTexture()
            if nt then nt:SetAlpha(0) end
            local icon = _G.CharacterAmmoSlotIconTexture
            if icon then
                icon:ClearAllPoints(); icon:SetAllPoints(ammo); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
            local bg = ammo:CreateTexture(nil, "BACKGROUND", nil, -8)
            bg:SetTexture(0.05, 0.05, 0.05, 0.9)
            bg:SetAllPoints(ammo)
        end
        ammo:SetSize(SLOT, SLOT)
        ammo:ClearAllPoints()
        ammo:SetPoint("TOPLEFT", CharacterFrame, "TOPLEFT", Content(COL_R, wy))
    end
end

local function UpdateSlots()
    for btn in pairs(slotData) do UpdateSlot(btn) end
end

-- Average equipped item level: 17 slots (no shirt, tabard, ammo); a
-- two-hander with an empty off hand counts twice, as the client's own does.
local AVG_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
local function AverageItemLevel()
    local sum = 0
    for _, id in ipairs(AVG_SLOTS) do
        local level = ItemLevelOf(id)
        if level then sum = sum + level end
    end
    local mh = GetInventoryItemLink("player", 16)
    if mh and not GetInventoryItemLink("player", 17) then
        local _, _, _, level, _, _, _, _, equipLoc = GetItemInfo(mh)
        if equipLoc == "INVTYPE_2HWEAPON" and level then sum = sum + level end
    end
    return sum / #AVG_SLOTS
end

--------------------------------------------------------------------------------
--  Header: name, "Level 80 Frost Mage"
--------------------------------------------------------------------------------
local header = {}

local function SpecName()
    local best, bestPoints = nil, 0
    for i = 1, GetNumTalentTabs() do
        local name, _, points = GetTalentTabInfo(i)
        if points and points > bestPoints then best, bestPoints = name, points end
    end
    return best
end

local function UpdateHeader()
    if not header.level then return end
    local _, class = UnitClass("player")
    local c = (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[class] or { r = 1, g = 1, b = 1 }
    local hex = format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255)
    local spec = SpecName()
    local className = UnitClass("player")
    header.level:SetText(format("|cffffd100%s %d|r %s%s%s|r", LEVEL, UnitLevel("player"), hex,
        spec and (spec .. " ") or "", className))
end

--------------------------------------------------------------------------------
--  Sidebar: tabs, item level headline, panes
--------------------------------------------------------------------------------
local side = {}

-- Stat categories: Blizzard's five dropdown sets. The set the right dropdown
-- shows (the client picks it per class: spells, ranged or melee) comes
-- second, after the attributes.
local CATEGORIES = {
    PLAYERSTAT_BASE_STATS   = { title = "Attributes", color = GREEN },
    PLAYERSTAT_MELEE_COMBAT = { title = "Melee", color = { 1, 0.353, 0.122 } },
    PLAYERSTAT_RANGED_COMBAT = { title = "Ranged", color = { 1, 0.62, 0.2 } },
    PLAYERSTAT_SPELL_COMBAT = { title = "Spell", color = { 0.62, 0.36, 0.95 } },
    PLAYERSTAT_DEFENSES     = { title = "Defense", color = { 0.247, 0.655, 1 } },
}
local ORDER = { "PLAYERSTAT_BASE_STATS", "PLAYERSTAT_SPELL_COMBAT", "PLAYERSTAT_MELEE_COMBAT",
    "PLAYERSTAT_RANGED_COMBAT", "PLAYERSTAT_DEFENSES" }

local function CategoryOrder()
    local first = GetCVar("playerStatRightDropdown")
    local out = { "PLAYERSTAT_BASE_STATS" }
    if CATEGORIES[first] and first ~= "PLAYERSTAT_BASE_STATS" then out[2] = first end
    for _, k in ipairs(ORDER) do
        local seen
        for _, o in ipairs(out) do if o == k then seen = true end end
        if not seen then out[#out + 1] = k end
    end
    return out
end

local ROW_H, HEAD_H = 16, 20

local function MakeCategory(key, parent)
    local cat = { key = key, rows = {} }
    local info = CATEGORIES[key]
    local r, g, b = info.color[1], info.color[2], info.color[3]
    local head = CreateFrame("Button", nil, parent)
    head:SetHeight(HEAD_H)
    cat.head = head
    local title = Text(head, 12)
    title:SetPoint("CENTER")
    title:SetText(info.title)
    title:SetTextColor(r, g, b)
    local l = head:CreateTexture(nil, "ARTWORK")
    l:SetTexture(FLAT); l:SetVertexColor(r, g, b, 0.6); l:SetHeight(1)
    l:SetPoint("LEFT", head, "LEFT", 18, 0); l:SetPoint("RIGHT", title, "LEFT", -6, 0)
    local rr = head:CreateTexture(nil, "ARTWORK")
    rr:SetTexture(FLAT); rr:SetVertexColor(r, g, b, 0.6); rr:SetHeight(1)
    rr:SetPoint("LEFT", title, "RIGHT", 6, 0); rr:SetPoint("RIGHT", head, "RIGHT", -18, 0)
    local arrow = Text(head, 11)
    arrow:SetPoint("RIGHT", head, "RIGHT", -4, 0)
    arrow:SetTextColor(r, g, b)
    cat.arrow = arrow
    head:SetScript("OnClick", function()
        local c = DB()
        c.collapsed = c.collapsed or {}
        c.collapsed[key] = not c.collapsed[key] or nil
        CS.LayoutStats()
    end)
    local prefix = "EUICharSheet335" .. key
    for i = 1, 6 do
        local row = CreateFrame("Frame", prefix .. i, parent, "StatFrameTemplate")
        row:SetHeight(ROW_H)
        local label = _G[prefix .. i .. "Label"]
        local value = _G[prefix .. i .. "StatText"]
        label:SetFont(Theme.fontPath, 11, Theme.fontFlag or "")
        label:SetTextColor(0.82, 0.82, 0.82)
        label:ClearAllPoints(); label:SetPoint("LEFT", row, "LEFT", 6, 0)
        value:SetFont(Theme.fontPath, 11, Theme.fontFlag or "")
        local holder = _G[prefix .. i .. "Stat"]
        if holder then
            holder:ClearAllPoints()
            holder:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            holder:SetSize(80, ROW_H)
        end
        if i % 2 == 0 then
            local zebra = row:CreateTexture(nil, "BACKGROUND", nil, -8)
            zebra:SetTexture(1, 1, 1, 0.03)
            zebra:SetAllPoints(row)
        end
        cat.rows[i] = { frame = row, label = label, value = value }
    end
    cat.prefix = prefix
    return cat
end

function CS.UpdateStats()
    if not side.cats then return end
    for _, cat in pairs(side.cats) do
        -- one category failing (a stat the client cannot answer) must not
        -- blank the others: reported, then on with the next
        local ok, err = pcall(UpdatePaperdollStats, cat.prefix, cat.key)
        if not ok then geterrorhandler()(cat.key .. ": " .. tostring(err)) end
        local info = CATEGORIES[cat.key]
        for _, row in ipairs(cat.rows) do
            local t = row.label:GetText()
            if t then row.label:SetText((t:gsub(":%s*$", ""))) end
            row.value:SetTextColor(info.color[1], info.color[2], info.color[3])
        end
    end
    if side.ilvl then
        side.ilvl:SetText(format("%.1f", AverageItemLevel()))
    end
    CS.LayoutStats()
end

function CS.LayoutStats()
    if not side.cats then return end
    local collapsed = DB().collapsed or {}
    local y = 0
    for _, key in ipairs(CategoryOrder()) do
        local cat = side.cats[key]
        cat.head:ClearAllPoints()
        cat.head:SetPoint("TOPLEFT", side.child, "TOPLEFT", 0, -y)
        cat.head:SetPoint("TOPRIGHT", side.child, "TOPRIGHT", 0, -y)
        y = y + HEAD_H + 2
        local open = not collapsed[key]
        cat.arrow:SetText(open and "-" or "+")
        for _, row in ipairs(cat.rows) do
            local f = row.frame
            -- rows Blizzard hides (the ranged set has five) stay out
            local used = open and f:IsShown() ~= nil and (row.value:GetText() or "") ~= ""
            if used then
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", side.child, "TOPLEFT", 0, -y)
                f:SetPoint("TOPRIGHT", side.child, "TOPRIGHT", 0, -y)
                f:SetAlpha(1)
                f:EnableMouse(true)
                y = y + ROW_H
            else
                f:SetAlpha(0)
                f:EnableMouse(false)
            end
        end
        y = y + 8
    end
    side.child:SetHeight(math.max(y, 1))
    local max = math.max(0, y - side.scroll:GetHeight())
    if side.scroll:GetVerticalScroll() > max then side.scroll:SetVerticalScroll(max) end
end

-- A list pane with the modern scroll bar (ns.ScrollBar335) inside its right
-- edge, shown only when the list overflows (scrollBarHideable). Blizzard's
-- template wires the bar to the scroll; the wheel steps 40 px.
local SB_GAP = 14 -- bar width plus its gap to the rows
local function ListScroll(parent, name)
    local pane = CreateFrame("ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
    pane.scrollBarHideable = 1
    local child = CreateFrame("Frame", nil, pane)
    child:SetWidth(SIDE_W - SB_GAP)
    child:SetHeight(1)
    pane:SetScrollChild(child)
    local bar = _G[name .. "ScrollBar"]
    bar:ClearAllPoints()
    bar:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -12)
    bar:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 12)
    if ns.ScrollBar335 then ns.ScrollBar335(bar) end
    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, child:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40)))
    end)
    return pane, child
end

-- Titles: the known ones, "No Title" first; a click wears it.
local function BuildTitles(parent)
    --[==[ 2026-12-10: wheel-only pane; now ListScroll with the modern bar (owner request)
    local pane = CreateFrame("ScrollFrame", nil, parent)
    local child = CreateFrame("Frame", nil, pane)
    child:SetWidth(SIDE_W)
    pane:SetScrollChild(child)
    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, child:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40)))
    end)
    ]==]
    local pane, child = ListScroll(parent, "EUICharacterTitlesScroll")
    pane.buttons = {}
    -- pending: the title just asked for (GetCurrentTitle changes only when the server answers)
    function pane.Update(pending)
        local list = { { id = -1, name = PLAYER_TITLE_NONE or NONE } }
        for i = 1, GetNumTitles() do
            if IsTitleKnown(i) == 1 or IsTitleKnown(i) == true then
                local name = GetTitleName(i)
                if name and name ~= "" then
                    list[#list + 1] = { id = i, name = (name:gsub("^%s+", ""):gsub("%s+$", "")) }
                end
            end
        end
        table.sort(list, function(a, b)
            if a.id == -1 then return true elseif b.id == -1 then return false end
            return a.name < b.name
        end)
        -- local current = GetCurrentTitle()
        local current = type(pending) == "number" and pending or GetCurrentTitle()
        for i, entry in ipairs(list) do
            local b = pane.buttons[i]
            if not b then
                b = CreateFrame("Button", nil, child)
                b:SetHeight(20)
                b.text = Text(b, 11)
                b.text:SetPoint("LEFT", 8, 0)
                local hl = b:CreateTexture(nil, "HIGHLIGHT")
                hl:SetTexture(1, 1, 1, 0.08); hl:SetAllPoints()
                b.sel = b:CreateTexture(nil, "BACKGROUND")
                b.sel:SetTexture(GREEN[1], GREEN[2], GREEN[3], 0.2); b.sel:SetAllPoints()
                b:SetScript("OnClick", function(self)
                    PlaySound("igMainMenuOptionCheckBoxOn")
                    SetCurrentTitle(self.titleID)
                end)
                pane.buttons[i] = b
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -(i - 1) * 21)
            b:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -(i - 1) * 21)
            b.titleID = entry.id
            b.text:SetText(entry.name)
            local sel = (entry.id == current) or (entry.id == -1 and (current or 0) <= 0)
            b.sel:SetShown(sel)
            b.text:SetTextColor(sel and GREEN[1] or 0.9, sel and GREEN[2] or 0.9, sel and GREEN[3] or 0.9)
            b:Show()
        end
        for i = #list + 1, #pane.buttons do pane.buttons[i]:Hide() end
        child:SetHeight(#list * 21)
    end
    pane:SetScript("OnShow", pane.Update)
    return pane
end

--[==[ 2026-12-10: a click equipped at once (not Blizzard's behaviour); replaced below
-- Equipment: the saved sets; a click equips, the button below opens
-- Blizzard's own save dialog (name and icon).
local function BuildEquipment(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane.buttons = {}
    local save = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
    save:SetHeight(22)
    save:SetPoint("BOTTOMLEFT", 4, 0)
    save:SetPoint("BOTTOMRIGHT", -4, 0)
    save:SetText(EQUIPMENT_MANAGER or "Equipment Manager")
    save:SetScript("OnClick", function()
        if GearManagerDialog then
            if GearManagerDialog:IsShown() then GearManagerDialog:Hide() else GearManagerDialog:Show() end
        end
    end)
    if WSkin.Button then WSkin.Button(save) end
    -- The sets scroll above the save button (2026-12-10; they were placed
    -- on the pane itself and ran under the button past ~10 sets).
    local scroll, list = ListScroll(pane, "EUICharacterEquipmentScroll")
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", save, "TOPRIGHT", 4, 6)
    pane.scroll = scroll
    function pane.Update()
        local n = GetNumEquipmentSets()
        for i = 1, n do
            local name, icon = GetEquipmentSetInfo(i)
            local b = pane.buttons[i]
            if not b then
                -- b = CreateFrame("Button", nil, pane)
                b = CreateFrame("Button", nil, list)
                b:SetHeight(30)
                b.icon = b:CreateTexture(nil, "ARTWORK")
                b.icon:SetSize(26, 26)
                b.icon:SetPoint("LEFT", 2, 0)
                b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                b.text = Text(b, 12)
                b.text:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
                local hl = b:CreateTexture(nil, "HIGHLIGHT")
                hl:SetTexture(1, 1, 1, 0.08); hl:SetAllPoints()
                b:SetScript("OnClick", function(self)
                    PlaySound("igCharacterInfoTab")
                    UseEquipmentSet(self.setName)
                end)
                pane.buttons[i] = b
            end
            b:ClearAllPoints()
            -- b:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -(i - 1) * 32)
            -- b:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -(i - 1) * 32)
            b:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(i - 1) * 32)
            b:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, -(i - 1) * 32)
            b.setName = name
            b.icon:SetTexture(icon)
            b.text:SetText(name)
            b:Show()
        end
        for i = n + 1, #pane.buttons do pane.buttons[i]:Hide() end
        list:SetHeight(math.max(1, n * 32))
    end
    pane:SetScript("OnShow", pane.Update)
    return pane
end
]==]

-- Equipment (wish 2026-12-10, Blizzard's behaviour): a click SELECTS a set, a
-- double click equips it, right click deletes (Blizzard's confirm). Equip and
-- Save act on the selected set; "New Set" (last row) opens Blizzard's own
-- name / icon popup, which lives in GearManagerDialog (that dialog also turns
-- on the slots' ignore flyout entries, as in stock).
local NEW_SET_ICON = "Interface\\Icons\\Spell_ChargePositive"

-- SaveEquipmentSet(name, iconIndex) also rewrites the icon (decomp:
-- SaveSetByName(name, icon)), so Save looks the set's icon up again: macro
-- icon i is index i, an equipped item's icon is -slot (as GearManagerDialog).
local function SetIconIndex(path)
    path = type(path) == "string" and path:lower() or ""
    for i = 1, GetNumMacroIcons() do
        local t = GetMacroIconInfo(i)
        if t and t:lower() == path then return i end
    end
    for slot = INVSLOT_FIRST_EQUIPPED or 1, INVSLOT_LAST_EQUIPPED or 19 do
        local t = GetInventoryItemTexture("player", slot)
        if t and t:lower() == path then return -slot end
    end
    return 1   -- the question mark
end

local function BuildEquipment(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane.buttons = {}
    local function Btn(label)
        local b = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
        b:SetHeight(22)
        b:SetText(label)
        if WSkin.Button then WSkin.Button(b) end
        return b
    end
    local equip = Btn(EQUIPSET_EQUIP or "Equip")
    local save = Btn(SAVE or "Save")
    -- equip:SetPoint("BOTTOMLEFT", 4, 0)
    -- equip:SetPoint("BOTTOMRIGHT", pane, "BOTTOM", -2, 0)
    -- save:SetPoint("BOTTOMLEFT", pane, "BOTTOM", 2, 0)
    -- save:SetPoint("BOTTOMRIGHT", -4, 0)
    -- on top, as retail's equipment pane (2026-12-10)
    equip:SetPoint("TOPLEFT", 0, 0)
    equip:SetPoint("TOPRIGHT", pane, "TOP", -1, 0)
    save:SetPoint("TOPLEFT", pane, "TOP", 1, 0)
    save:SetPoint("TOPRIGHT", 0, 0)
    pane.equip, pane.save = equip, save
    equip:SetScript("OnClick", function()
        if pane.selected then
            PlaySound("igCharacterInfoTab")
            EquipmentManager_EquipSet(pane.selected)
        end
    end)
    save:SetScript("OnClick", function()
        local name = pane.selected
        if not name then return end
        local icon
        for i = 1, GetNumEquipmentSets() do
            local n, t = GetEquipmentSetInfo(i)
            if n == name then icon = t end
        end
        local dialog = StaticPopup_Show("CONFIRM_OVERWRITE_EQUIPMENT_SET", name)
        if dialog then
            dialog.data = name
            dialog.selectedIcon = SetIconIndex(icon)
        end
    end)

    local scroll, list = ListScroll(pane, "EUICharacterEquipmentScroll")
    -- scroll:SetPoint("TOPLEFT")
    -- scroll:SetPoint("BOTTOMRIGHT", save, "TOPRIGHT", 4, 6)
    scroll:SetPoint("TOPLEFT", equip, "BOTTOMLEFT", 0, -6)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    pane.scroll = scroll

    local function NewSet()
        PlaySound("igMainMenuOptionCheckBoxOn")
        local d = GearManagerDialog
        if not d then return end
        d.selectedSetName = nil
        d:Show()
        GearManagerDialog_Update()
        GearManagerDialogSaveSet_OnClick(GearManagerDialogSaveSet)
    end

    local function Row(i)
        local b = pane.buttons[i]
        if b then return b end
        b = CreateFrame("Button", nil, list)
        b:SetHeight(30)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b.sel = b:CreateTexture(nil, "BACKGROUND")
        b.sel:SetTexture(GREEN[1], GREEN[2], GREEN[3], 0.2); b.sel:SetAllPoints()
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(26, 26)
        b.icon:SetPoint("LEFT", 2, 0)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.text = Text(b, 12)
        b.text:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetTexture(1, 1, 1, 0.08); hl:SetAllPoints()
        b:SetScript("OnClick", function(self, button)
            if self.isNew then NewSet(); return end
            if button == "RightButton" then
                local dialog = StaticPopup_Show("CONFIRM_DELETE_EQUIPMENT_SET", self.setName)
                if dialog then dialog.data = self.setName end
                return
            end
            PlaySound("igMainMenuOptionCheckBoxOn")
            pane.selected = self.setName
            pane.Update()
        end)
        b:SetScript("OnDoubleClick", function(self)
            if self.isNew or not self.setName then return end
            PlaySound("igCharacterInfoTab")
            EquipmentManager_EquipSet(self.setName)
        end)
        b:SetScript("OnEnter", function(self)
            if self.isNew or not self.setName then return end
            GameTooltip_SetDefaultAnchor(GameTooltip, self)
            GameTooltip:SetEquipmentSet(self.setName)
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        pane.buttons[i] = b
        return b
    end

    function pane.Update()
        local n = GetNumEquipmentSets()
        local found
        for i = 1, n do
            local name, icon = GetEquipmentSetInfo(i)
            local b = Row(i)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(i - 1) * 32)
            b:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, -(i - 1) * 32)
            b.isNew, b.setName = nil, name
            b.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            b.text:SetText(name)
            local sel = name == pane.selected
            if sel then found = true end
            if sel then b.sel:Show() else b.sel:Hide() end
            b.text:SetTextColor(sel and GREEN[1] or 0.9, sel and GREEN[2] or 0.9, sel and GREEN[3] or 0.9)
            b:Show()
        end
        if not found then pane.selected = nil end
        local rows = n
        if n < (MAX_EQUIPMENT_SETS_PER_PLAYER or 10) then
            rows = n + 1
            local b = Row(rows)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(rows - 1) * 32)
            b:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, -(rows - 1) * 32)
            b.isNew, b.setName = true, nil
            b.icon:SetTexture(NEW_SET_ICON)
            b.text:SetText("New Set")
            b.text:SetTextColor(0.9, 0.9, 0.9)
            b.sel:Hide()
            b:Show()
        end
        for i = rows + 1, #pane.buttons do pane.buttons[i]:Hide() end
        list:SetHeight(math.max(1, rows * 32))
        if pane.selected then equip:Enable(); save:Enable() else equip:Disable(); save:Disable() end
    end
    pane:SetScript("OnShow", pane.Update)
    return pane
end

local PANES = { "Character", "Titles", "Equipment" }

local function SelectPane(index)
    side.pane = index
    DB().pane = index
    for i, tab in ipairs(side.tabs) do
        local on = i == index
        tab.text:SetTextColor(on and GREEN[1] or 0.75, on and GREEN[2] or 0.75, on and GREEN[3] or 0.75)
        tab.line:SetShown(on)
    end
    side.stats:SetShown(index == 1)
    side.titles:SetShown(index == 2)
    side.equipment:SetShown(index == 3)
end

local function BuildSidebar()
    if side.root then return end
    local root = CreateFrame("Frame", nil, PaperDollFrame)
    root:SetPoint("TOPLEFT", CharacterFrame, "TOPLEFT", Content(SIDE_X, 40))
    root:SetSize(SIDE_W, CH - 48)
    root:SetFrameLevel(PaperDollFrame:GetFrameLevel() + 5)
    side.root = root

    side.tabs = {}
    local tw = SIDE_W / #PANES
    for i, label in ipairs(PANES) do
        local tab = CreateFrame("Button", nil, root)
        tab:SetSize(tw, 20)
        tab:SetPoint("TOPLEFT", root, "TOPLEFT", (i - 1) * tw, 0)
        tab.text = Text(tab, 12)
        tab.text:SetPoint("CENTER")
        tab.text:SetText(label)
        tab.line = tab:CreateTexture(nil, "ARTWORK")
        tab.line:SetTexture(GREEN[1], GREEN[2], GREEN[3], 1)
        tab.line:SetHeight(1)
        tab.line:SetPoint("BOTTOMLEFT", 12, 0)
        tab.line:SetPoint("BOTTOMRIGHT", -12, 0)
        tab:SetScript("OnClick", function()
            PlaySound("igCharacterInfoTab")
            SelectPane(i)
        end)
        side.tabs[i] = tab
    end

    -- Character pane: item level headline and the stats
    local stats = CreateFrame("Frame", nil, root)
    stats:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -26)
    stats:SetPoint("BOTTOMRIGHT")
    side.stats = stats
    side.ilvl = Text(stats, 22)
    side.ilvl:SetPoint("TOP", stats, "TOP", 0, -4)
    side.ilvl:SetTextColor(0.64, 0.21, 0.93)
    --[==[ 2026-12-10: wheel-only, no bar; now ListScroll like titles/equipment
    -- (wish: retail shows a slim bar right of the stats)
    local scroll = CreateFrame("ScrollFrame", nil, stats)
    scroll:SetPoint("TOPLEFT", stats, "TOPLEFT", 0, -36)
    scroll:SetPoint("BOTTOMRIGHT", stats, "BOTTOMRIGHT", 0, 0)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetWidth(SIDE_W)
    child:SetHeight(1)
    scroll:SetScrollChild(child)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, child:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40)))
    end)
    ]==]
    local scroll, child = ListScroll(stats, "EUICharacterStatsScroll")
    scroll:SetPoint("TOPLEFT", stats, "TOPLEFT", 0, -36)
    scroll:SetPoint("BOTTOMRIGHT", stats, "BOTTOMRIGHT", 0, 0)
    side.scroll, side.child = scroll, child
    side.cats = {}
    for key in pairs(CATEGORIES) do side.cats[key] = MakeCategory(key, child) end

    side.titles = BuildTitles(root)
    side.titles:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -26)
    side.titles:SetPoint("BOTTOMRIGHT")
    side.equipment = BuildEquipment(root)
    side.equipment:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -26)
    side.equipment:SetPoint("BOTTOMRIGHT")
    SelectPane(DB().pane or 1)
end

--------------------------------------------------------------------------------
--  Wide (Character tab) and narrow (every other tab) window
--------------------------------------------------------------------------------
local saved = {}
local wide

-- 3.3.5's own paper doll furniture the sidebar replaces: kept, but out of
-- sight and out of the mouse's way, and hidden again when Blizzard shows it.
local REPLACED = { "CharacterAttributesFrame", "CharacterResistanceFrame", "PlayerTitleFrame",
    "GearManagerToggleButton", "CharacterGuildText", "CharacterLevelText" }

local function Bury(name)
    local f = _G[name]
    if not f then return end
    f:SetAlpha(0)
    if f.EnableMouse then f:EnableMouse(false) end
    if f.GetChildren then
        for _, c in ipairs({ f:GetChildren() }) do
            c:SetAlpha(0)
            if c.EnableMouse then c:EnableMouse(false) end
        end
    end
end

local function Unbury(name)
    local f = _G[name]
    if not f then return end
    f:SetAlpha(1)
    if f.GetChildren then
        for _, c in ipairs({ f:GetChildren() }) do c:SetAlpha(1) end
    end
end

local function SetWide(on)
    if wide == on then return end
    wide = on
    local cf = CharacterFrame
    local nameFrame = _G.CharacterNameFrame
    if on then
        cf:SetSize(WIDE_W, WIDE_H)
        if nameFrame and not saved.name then
            saved.name = { nameFrame:GetPoint(1) }
        end
        if nameFrame then
            nameFrame:ClearAllPoints()
            nameFrame:SetPoint("TOP", cf, "TOPLEFT", L + CW / 2, -(T + 6))
        end
    else
        cf:SetSize(NARROW_W, NARROW_H)
        if nameFrame and saved.name then
            nameFrame:ClearAllPoints()
            nameFrame:SetPoint(unpack(saved.name))
        end
    end
    if header.level then header.level:SetShown(on) end
    if UpdateUIPanelPositions and cf:IsShown() then UpdateUIPanelPositions(cf) end
end

local function Model()
    local m = _G.CharacterModelFrame
    if not m then return end
    m:ClearAllPoints()
    m:SetPoint("TOPLEFT", CharacterFrame, "TOPLEFT", Content(MODEL_X, TOP))
    m:SetSize(MODEL_W, #LEFT_SLOTS * PITCH - 5)
    -- retail turns the model by dragging: the two rotate buttons go (alpha
    -- and mouse), a drag turns it through the same rotation field they use
    for _, n in ipairs({ "CharacterModelFrameRotateLeftButton", "CharacterModelFrameRotateRightButton" }) do
        local b = _G[n]
        if b then b:SetAlpha(0); b:EnableMouse(false) end
    end
    local d = WSkin.GetFFD(m)
    if d.drag then return end
    d.drag = CreateFrame("Frame", nil, m)
    d.drag:Hide()
    d.drag:SetScript("OnUpdate", function()
        local x = GetCursorPosition()
        local dx = x - (d.lastX or x)
        d.lastX = x
        if dx ~= 0 then
            m.rotation = (m.rotation or 0) + dx * 0.012
            m:SetRotation(m.rotation)
        end
    end)
    m:EnableMouse(true)
    m:HookScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then d.lastX = GetCursorPosition(); d.drag:Show() end
    end)
    m:HookScript("OnMouseUp", function() d.drag:Hide() end)
    m:HookScript("OnHide", function() d.drag:Hide() end)
end

-- 3.3.5's paper doll art (the four CharacterTab quadrants: title strip, slot
-- outlines, the dark box behind the model) and the portrait disc: the
-- window skin keeps them for the narrow tabs' look only, here they go.
local function FadeDollArt()
    for _, r in ipairs({ PaperDollFrame:GetRegions() }) do
        if r:GetObjectType() == "Texture" then r:SetAlpha(0) end
    end
    if _G.CharacterFramePortrait then _G.CharacterFramePortrait:SetAlpha(0) end
end

local built
local function Build()
    if built then return end
    built = true
    PlaceSlots()
    Model()
    FadeDollArt()
    for _, n in ipairs(REPLACED) do Bury(n) end
    local level = Text(CharacterFrame, 13)
    level:SetPoint("TOP", CharacterFrame, "TOPLEFT", L + CW / 2, -(T + 24))
    header.level = level
    BuildSidebar()

    PaperDollFrame:HookScript("OnShow", function()
        SetWide(true)
        for _, n in ipairs(REPLACED) do Bury(n) end
        UpdateHeader(); UpdateSlots(); CS.UpdateStats()
    end)
    PaperDollFrame:HookScript("OnHide", function() SetWide(false) end)
    hooksecurefunc("PaperDollFrame_UpdateStats", function()
        if PaperDollFrame:IsVisible() then CS.UpdateStats() end
    end)
    if type(PaperDollItemSlotButton_Update) == "function" then
        hooksecurefunc("PaperDollItemSlotButton_Update", function(btn)
            if slotData[btn] then UpdateSlot(btn) end
        end)
    end
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LEVEL_UP")
    ev:RegisterEvent("CHARACTER_POINTS_CHANGED")
    ev:RegisterEvent("PLAYER_TALENT_UPDATE")
    ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    ev:RegisterEvent("KNOWN_TITLES_UPDATE")
    ev:RegisterEvent("EQUIPMENT_SETS_CHANGED")
    ev:RegisterEvent("UNIT_NAME_UPDATE") -- the server took the title (PaperDollFrame_OnEvent)
    -- ev:SetScript("OnEvent", function(_, event)
    ev:SetScript("OnEvent", function(_, event, unit)
        if not PaperDollFrame:IsVisible() then return end
        if event == "PLAYER_EQUIPMENT_CHANGED" then
            UpdateSlots(); CS.UpdateStats()
        elseif event == "UNIT_NAME_UPDATE" then
            if unit == "player" and side.titles:IsShown() then side.titles.Update() end
        elseif event == "KNOWN_TITLES_UPDATE" then
            if side.titles:IsShown() then side.titles.Update() end
        elseif event == "EQUIPMENT_SETS_CHANGED" then
            if side.equipment:IsShown() then side.equipment.Update() end
        else
            UpdateHeader()
        end
    end)
    -- the title worn changes the name line: refresh the list's mark
    -- hooksecurefunc("SetCurrentTitle", function()
    hooksecurefunc("SetCurrentTitle", function(id)
        if side.titles and side.titles:IsShown() then side.titles.Update(id) end
    end)

    if PaperDollFrame:IsVisible() then
        SetWide(true)
        UpdateHeader(); UpdateSlots(); CS.UpdateStats()
    end
end

CS.Build = Build
CS.IsWide = function() return wide end
CS.Side = function() return side end   -- harness

-- The options page's handle (Wrath Essentials > General > Character Sheet).
EllesmereUI._CharSheetReadout = {
    Get = function(key) return DB()[key] ~= false end,
    Set = function(key, v)
        if v == false then DB()[key] = false else DB()[key] = nil end
        UpdateSlots()
    end,
}

WSkin.RegisterWindow({
    key = "charsheet",
    frames = { "CharacterFrame" },   -- built on first open (perf)
    apply = WSkin.WindowCallback("charsheet", Build),
})
