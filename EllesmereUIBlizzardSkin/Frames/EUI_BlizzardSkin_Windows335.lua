if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
--------------------------------------------------------------------------------
--  EUI_BlizzardSkin_Windows335.lua
--
--  3.3.5a window packs. The retail packs (Frames\Unmigrated\..._WindowPacks)
--  target frames this client does not have; the 3.3.5 UIPanel windows are the
--  old quadrant-art windows (TopLeft/TopRight/BotLeft/BotRight textures, a
--  portrait, UIPanelButtonTemplate buttons, Slider scroll bars, bottom tabs
--  that are disabled while selected). One generic skin covers them:
--
--   - WSkin.Shell on the window, laid on its visible panel (opts.area: the art
--     has transparent margins, 11/12/32/76 px on the standard windows; values
--     from ElvUI-WotLK's backdrop insets).
--   - A sweep of the window's tree: quadrant and scroll bar art faded by file
--     path, panel buttons, close buttons, scroll bars and input boxes in the
--     house style. Icons and item slots stay.
--   - Bottom tabs: WSkin.Tab, selection read from the tab's enabled state.
--
--  Applied at the window's addon load (or login) and again, debounced, on each
--  show (buttons Blizzard creates later get skinned then). Visual only, per the
--  engine's rules: alpha on Blizzard textures, no Hide/SetParent/SetScript.
--------------------------------------------------------------------------------
local ADDON_NAME, ns = ...
local EllesmereUI = _G.EllesmereUI
if not EllesmereUI then return end
local WSkin = ns.WSkin
if not (WSkin and WSkin.RegisterWindow and WSkin.Shell) then return end

do
local _, GetFFD = EllesmereUI.NewFrameData()

local STD = { 11, 12, 32, 76 }   -- left, top, right, bottom of the standard 384x512 window

-- key: the Window Skins card. frames: { name, area, tabs (global prefix of
-- Tab1..TabN), title (font strings to restyle), art (more chrome file words for
-- this window), backdrops (frames under it with a SetBackdrop border become
-- house plates), icons (spell/item icons squared with a 1px edge) }.
-- addon: load-on-demand owner.

-- Achievements: the header with the title and points sits above the frame
-- (its bottom 39 px under the frame's top), so the shell reaches 34 px above.
local ACHIEVEMENT_ART = {
    "ui-achievement-header", "metalborder", "woodborder", "watermark", "tsunami",
    "ui-achievement-title", "parchment", "reward-background", "statsbackground",
    "achievementbackground", "recentheader", "stat-buttons", "iconframe",
    "progressbar-border", "rightddlinset", "category-background",
}
-- The achievement window's own parts (the retail pack's look on 3.3.5's
-- frames): category buttons as bordered dark rows, the summary and criteria
-- bars as flat accent bars, white headings, and no black text (3.3.5 writes
-- descriptions and criteria black for the parchment the skin removes).
local AchievementExtras
do
    local Theme = WSkin.Theme
    local FLAT = "Interface\\Buttons\\WHITE8X8"

    -- Black text (r, g and b under 0.15) becomes light grey, now and on every
    -- later SetTextColor (Saturate, the criteria display).
    local function NoBlackHook(fs, r, g, b, a)
        local d = WSkin.GetFFD(fs)
        if d.inNoBlack or not (r and r < 0.15 and g < 0.15 and b < 0.15) then return end
        d.inNoBlack = true
        -- white, as the retail pack's descriptions (was 0.82 grey)
        fs:SetTextColor(1, 1, 1, a or 1)
        d.inNoBlack = false
    end
    local function NoBlack(fs)
        local d = WSkin.GetFFD(fs)
        if not d.noBlack then
            d.noBlack = true
            hooksecurefunc(fs, "SetTextColor", NoBlackHook)
        end
        NoBlackHook(fs, fs:GetTextColor())
    end
    local function NoBlackIn(frame, depth)
        depth = depth or 0
        if not frame or depth > 8 then return end
        for _, r in ipairs({ frame:GetRegions() }) do
            if r:GetObjectType() == "FontString" then NoBlack(r) end
        end
        for _, c in ipairs({ frame:GetChildren() }) do NoBlackIn(c, depth + 1) end
    end

    -- White house-font text that stays white when Blizzard swaps the font
    -- object (the category labels switch GameFontNormal / GameFontHighlight).
    local function WhiteLock(fs)
        if not fs then return end
        WSkin.Font(fs); WSkin.White(fs)
        local d = WSkin.GetFFD(fs)
        if d.whiteLock then return end
        d.whiteLock = true
        hooksecurefunc(fs, "SetFontObject", function(self)
            if d.inLock then return end
            d.inLock = true
            WSkin.Font(self); WSkin.White(self)
            d.inLock = false
        end)
    end

    local function AccentBar(bar)
        if not bar then return end
        local d = WSkin.GetFFD(bar)
        bar:SetStatusBarTexture(FLAT)
        bar:SetStatusBarColor(Theme.accR, Theme.accG, Theme.accB, 0.85)
        if not d.trough then
            local bg = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
            bg:SetTexture(0.12, 0.12, 0.12, 0.85)
            bg:SetAllPoints(bar)
            d.trough = bg
            WSkin.AddBorder(bar)
        end
        local n = bar:GetName()
        for _, k in ipairs({ "Label", "Text", "Title" }) do
            local fs = n and _G[n .. k]
            if fs then WhiteLock(fs) end
        end
    end

    local function CategoryButton(btn)
        local d = WSkin.GetFFD(btn)
        if not d.catRow then
            d.catRow = true
            local bg = btn:CreateTexture(nil, "BACKGROUND", nil, -7)
            bg:SetTexture(Theme.bgR + 0.015, Theme.bgG + 0.015, Theme.bgB + 0.015, Theme.bgA)
            bg:SetPoint("TOPLEFT", 1, -1)
            bg:SetPoint("BOTTOMRIGHT", -1, 1)
            WSkin.AddBorder(btn)
            -- hover and the selected category (LockHighlight): a flat wash
            local hl = btn:GetHighlightTexture()
            if hl then
                hl:SetTexture(1, 1, 1, 0.1)
                hl:SetTexCoord(0, 1, 0, 1)
                hl:SetBlendMode("BLEND")
                hl:ClearAllPoints()
                hl:SetAllPoints(bg)
            end
        end
        WhiteLock(btn.label or _G[btn:GetName() .. "Label"])
    end

    -- Achievement rows: a grey card a step above the window (the retail pack's
    -- rows), not the black 0.3 plate the sweep gives backdrop frames.
    -- The row icon as on retail: no bronze frame or shine (they wash the
    -- icon out), a square crop; earned ones in full colour, the rest grey
    -- (3.3.5 only dims them: its Desaturate hook adds the grey).
    local function IconState(icon, grey)
        if icon.texture then
            icon.texture:SetDesaturated(grey and true or false)
            icon.texture:SetVertexColor(1, 1, 1, grey and 0.75 or 1)
        end
    end
    local function RowIcon(icon)
        if not (icon and icon.texture) then return end
        local d = WSkin.GetFFD(icon)
        if icon.frame then icon.frame:SetAlpha(0) end
        if icon.bling then icon.bling:SetAlpha(0) end
        if d.square then return end
        d.square = true
        local t = icon.texture
        t:ClearAllPoints()
        t:SetPoint("CENTER", icon, "CENTER", 0, 0)
        -- t:SetSize(40, 40)
        t:SetSize(48, 48)   -- retail's icons are larger (2026-12-09)
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        WSkin.BorderRegion(icon, t)
        hooksecurefunc(icon, "Desaturate", function(self) IconState(self, true) end)
        hooksecurefunc(icon, "Saturate", function(self) IconState(self, false) end)
        IconState(icon, false)   -- each display saturates or desaturates it again
    end

    local function RowText(row)
        local earned = row.saturated
        -- the house font a size up (Blizzard's thin small fonts read dimmed
        -- next to retail's); colours below
        if row.label then WSkin.Font(row.label, nil, nil, nil, 14) end
        if row.description then WSkin.Font(row.description, nil, nil, nil, 11) end
        if row.label then
            row.label:SetVertexColor(1, 1, 1)
            if earned then row.label:SetTextColor(1, 0.82, 0) else row.label:SetTextColor(0.62, 0.62, 0.62) end
        end
        if row.description then
            local c = earned and 1 or 0.62
            row.description:SetTextColor(c, c, c, 1)
        end
        if row.reward then row.reward:SetVertexColor(1, 0.82, 0) end
        -- earned rows brighter (wish 2026-12-10: "still dimmed"): a lighter
        -- card, retail's warm gold title, full white description with a
        -- shadow, bright date and points; unearned stay grey on the dark card
        local d = WSkin.GetFFD(row)
        if d.plate then
            if earned then d.plate:SetTexture(0.2, 0.2, 0.2, 0.95) else d.plate:SetTexture(0.12, 0.12, 0.12, 0.9) end
        end
        if row.label and earned then row.label:SetTextColor(1, 0.85, 0.35) end
        -- MoP fork (2026-12-10): unearned titles a dim gold, not grey, and
        -- every description white
        if row.label and not earned then row.label:SetTextColor(0.64, 0.56, 0.3) end
        if row.description then row.description:SetTextColor(1, 1, 1, 1) end
        if row.description then
            row.description:SetShadowOffset(1, -1)
            row.description:SetShadowColor(0, 0, 0, 1)
        end
        if row.dateCompleted then
            if earned then row.dateCompleted:SetTextColor(1, 0.9, 0.55) else row.dateCompleted:SetTextColor(0.6, 0.6, 0.6) end
        end
        if row.shield and row.shield.points then
            local c = earned and 1 or 0.65
            row.shield.points:SetVertexColor(c, c, c)
        end
    end

    local function Row(row)
        if not row then return end
        local d = WSkin.GetFFD(row)
        if row:GetBackdrop() then row:SetBackdrop(nil) end
        if not d.plate then
            d.plate = row:CreateTexture(nil, "BACKGROUND", nil, -8)
            d.plate:SetAllPoints(row)
            WSkin.AddBorder(row)
        end
        -- d.plate:SetTexture(0.15, 0.15, 0.15, 0.9)   -- per state in RowText now
        RowIcon(row.icon)
        -- earned rows as on retail: gold title, white text; the rest grey
        if row.Saturate and not d.textHooked then
            d.textHooked = true
            hooksecurefunc(row, "Saturate", RowText)
            hooksecurefunc(row, "Desaturate", RowText)
            RowText(row)
        end
    end
    local function Rows()
        for _, n in ipairs({ "AchievementFrameAchievementsContainer" }) do
            local c = _G[n]
            for _, b in ipairs(c and c.buttons or {}) do Row(b) end
        end
        for i = 1, 20 do
            local b = _G["AchievementFrameSummaryAchievement" .. i]
            if not b then break end
            Row(b)
        end
    end

    -- Statistics rows (StatTemplate / ComparisonStatTemplate), after the
    -- MoP fork's SkinStatRow (EllesmereUI MoP, same author and licence):
    -- Blizzard's yellow stripes and header art gone, a faint white stripe
    -- on every other row and a plate under the headers instead, a hover
    -- wash. Blizzard re-shows and re-alphas its art on every Set*, so this
    -- runs from those hooks each time.
    local STAT_ART = { "background", "left", "middle", "right", "left2", "middle2", "right2" }
    local function StatRow(btn, isHeader)
        if not btn then return end
        local d = WSkin.GetFFD(btn)
        if not d.statPlate then
            d.statPlate = WSkin.SolidTex(btn, "BACKGROUND", 1, 1, 1, 0.05)
            d.statPlate:SetAllPoints(btn)
            local hl = btn.GetHighlightTexture and btn:GetHighlightTexture()
            if hl then hl:SetAlpha(0) end
            local hov = WSkin.SolidTex(btn, "HIGHLIGHT", 1, 1, 1, 0.06)
            hov:SetAllPoints(btn)
        end
        -- odd rows: Blizzard's BLEND stripe (SetStat sets it before we run)
        local odd = btn.background and btn.background:GetBlendMode() == "BLEND"
        for _, k in ipairs(STAT_ART) do
            if btn[k] then btn[k]:SetAlpha(0) end
        end
        -- if isHeader then
        --     d.statPlate:SetTexture(1, 1, 1, 0.08)
        --     d.statPlate:Show()
        -- elseif odd then
        --     d.statPlate:SetTexture(1, 1, 1, 0.035)
        --     d.statPlate:Show()
        -- else
        --     d.statPlate:Hide()
        -- end
        -- as the MoP screenshot (2026-12-10): plain rows, a plate only
        -- behind the headers
        local _ = odd
        d.statPlate:SetTexture(1, 1, 1, 0.08)
        if isHeader then d.statPlate:Show() else d.statPlate:Hide() end
    end

    -- Comparison cards (ComparisonPlayerTemplate / ComparisonFriendTemplate):
    -- parchment, title bar and glow gone (Blizzard only re-textures them,
    -- never re-alphas), the achievement row's plate, icon and text colours.
    local function CompText(card, earned)
        local d = WSkin.GetFFD(card)
        if d.plate then
            if earned then d.plate:SetTexture(0.2, 0.2, 0.2, 0.95) else d.plate:SetTexture(0.12, 0.12, 0.12, 0.9) end
        end
        if card.label then
            WSkin.Font(card.label, nil, nil, nil, 14)
            card.label:SetVertexColor(1, 1, 1)
            if earned then card.label:SetTextColor(1, 0.85, 0.35) else card.label:SetTextColor(0.64, 0.56, 0.3) end
        end
        if card.description then
            card.description:SetTextColor(1, 1, 1, 1)
            card.description:SetShadowOffset(1, -1)
            card.description:SetShadowColor(0, 0, 0, 1)
        end
        if card.dateCompleted then
            if earned then card.dateCompleted:SetTextColor(1, 0.9, 0.55) else card.dateCompleted:SetTextColor(0.6, 0.6, 0.6) end
        end
        if card.status then
            if earned then card.status:SetVertexColor(1, 0.85, 0.35) else card.status:SetVertexColor(0.62, 0.62, 0.62) end
        end
    end
    local function CompCard(card)
        if not card then return end
        local d = WSkin.GetFFD(card)
        if d.compCard then return end
        d.compCard = true
        local n = card:GetName()
        for _, k in ipairs({ "Background", "TitleBackground", "Glow" }) do
            local t = n and _G[n .. k]
            if t then t:SetAlpha(0) end
        end
        if card:GetBackdrop() then card:SetBackdrop(nil) end
        d.plate = card:CreateTexture(nil, "BACKGROUND", nil, -8)
        d.plate:SetAllPoints(card)
        WSkin.AddBorder(card)
        RowIcon(card.icon)
        hooksecurefunc(card, "Saturate", function(self) CompText(self, true) end)
        hooksecurefunc(card, "Desaturate", function(self) CompText(self, false) end)
        CompText(card, false)
    end
    local function Comparison()
        local c = _G.AchievementFrameComparisonContainer
        for _, b in ipairs(c and c.buttons or {}) do
            CompCard(b.player)
            CompCard(b.friend)
        end
        for _, side in ipairs({ "AchievementFrameComparisonSummaryPlayer",
                                "AchievementFrameComparisonSummaryFriend" }) do
            local s = _G[side]
            if s then
                if s:GetBackdrop() then s:SetBackdrop(nil) end
                AccentBar(_G[side .. "StatusBar"])
            end
        end
        for _, tn in ipairs({ "AchievementFrameComparisonHeaderBG",
                              "AchievementFrameComparisonHeaderPortraitBg" }) do
            if _G[tn] then _G[tn]:SetAlpha(0) end
        end
        for _, tn in ipairs({ "AchievementFrameComparisonHeaderName",
                              "AchievementFrameComparisonHeaderPoints" }) do
            if _G[tn] then WSkin.Font(_G[tn]); WSkin.White(_G[tn]) end
        end
    end

    -- Criteria, meta criteria and progress bars Blizzard makes as a row opens.
    local function Dynamic()
        Rows()
        for i = 1, 200 do
            local c = _G["AchievementFrameCriteria" .. i]
            if not c then break end
            NoBlackIn(c)
        end
        for i = 1, 200 do
            local m = _G["AchievementFrameMeta" .. i]
            if not m then break end
            NoBlackIn(m)
        end
        for i = 1, 200 do
            local b = _G["AchievementFrameProgressBar" .. i]
            if not b then break end
            AccentBar(b)
        end
    end

    -- Retail shows the points as a plain number ("24,910"): 3.3.5's tiny
    -- shield beside it goes, the number gets thousands separators.
    local function Thousands(n)
        local s = tostring(n)
        local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
        return (out:gsub("^,", ""))
    end
    local function HeaderPoints()
        -- if _G.AchievementFrameHeaderShield then _G.AchievementFrameHeaderShield:SetAlpha(0) end
        -- the small shield stays beside the points (MoP fork's header)
        local fs = _G.AchievementFrameHeaderPoints
        if not fs or WSkin.GetFFD(fs).thousands then return end
        WSkin.GetFFD(fs).thousands = true
        local busy
        hooksecurefunc(fs, "SetText", function(self, t)
            if busy or not tonumber(t) then return end
            busy = true
            self:SetText(Thousands(t))
            busy = false
        end)
        local t = fs:GetText()
        if tonumber(t) then fs:SetText(t) end
    end

    -- Header as in the MoP fork (SkinAchHeader, EllesmereUI MoP, same author
    -- and licence): the banner lifted above the shell (Blizzard never
    -- re-anchors it), title and points on a black bordered plate that follows
    -- the text. 3.3.5 hangs the header 39 px into the frame; +44 puts the
    -- plate's bottom just over the shell's top edge.
    local function HeaderPlate()
        local host = _G.AchievementFrameHeader
        local title, points = _G.AchievementFrameHeaderTitle, _G.AchievementFrameHeaderPoints
        if not (host and title and points) then return end
        local hd = WSkin.GetFFD(host)
        if hd.plate then return hd.plate end
        -- host:ClearAllPoints()
        -- host:SetPoint("BOTTOMLEFT", _G.AchievementFrame, "TOPLEFT", 26, -39 + 44)
        -- local plate = CreateFrame("Frame", nil, host)
        -- plate:SetFrameLevel(math.max(0, host:GetFrameLevel() - 1))
        -- plate:SetPoint("TOP", title, "TOP", 0, 9)
        -- plate:SetPoint("BOTTOM", points, "BOTTOM", 0, -9)
        -- plate:SetPoint("LEFT", title, "LEFT", -28, 0)
        -- plate:SetPoint("RIGHT", title, "RIGHT", 28, 0)
        -- That floated ~20 px over the shell (2026-12-10 screenshot). Now a
        -- fixed plate standing on the shell's top edge (shell top = frame top
        -- + 8, 1 px overlap so the borders meet), title and points re-anchored
        -- into it; the header frame itself stays where Blizzard put it.
        local f = _G.AchievementFrame
        local plate = CreateFrame("Frame", nil, f)
        plate:SetFrameLevel(math.max(0, host:GetFrameLevel() - 1))
        plate:SetSize(256, 50)
        plate:SetPoint("BOTTOM", f, "TOP", 0, 7)
        title:ClearAllPoints()
        title:SetPoint("TOP", plate, "TOP", 0, -9)
        points:ClearAllPoints()
        points:SetPoint("TOP", title, "BOTTOM", -8, -6)
        local fill = plate:CreateTexture(nil, "BACKGROUND")
        fill:SetTexture(0.0275, 0.0235, 0.0157, 1)
        fill:SetAllPoints(plate)
        WSkin.AddBorder(plate)
        hd.plate = plate
        return plate
    end

    -- Hybrid scroll bars as the MoP fork's ClassicScrollBar: track and arrow
    -- art faded (the arrows stay clickable), the thumb a slim 4 px strip.
    local function SlimScrollBar(sb)
        if not sb then return end
        local d = WSkin.GetFFD(sb)
        if d.slim then return end
        d.slim = true
        local thumb = sb:GetThumbTexture()
        WSkin.FadeRegions(sb, thumb and { [thumb] = true } or nil)
        local n = sb:GetName() or ""
        for _, k in ipairs({ "ScrollUpButton", "ScrollDownButton" }) do
            local b = _G[n .. k]
            if b then
                for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
                    local t = b[g](b)
                    if t then t:SetAlpha(0) end
                end
            end
        end
        if thumb then
            thumb:SetTexture(FLAT)
            thumb:SetVertexColor(1, 1, 1, 0.3)
            thumb:SetWidth(4)
        end
        -- the dark trough Blizzard draws beside the hybrid lists
        local bg = _G[n .. "BG"]
        if bg then bg:SetAlpha(0) end
    end
    local ACH_SCROLLBARS = { "AchievementFrameCategoriesContainerScrollBar",
                             "AchievementFrameAchievementsContainerScrollBar",
                             "AchievementFrameStatsContainerScrollBar",
                             "AchievementFrameComparisonContainerScrollBar",
                             "AchievementFrameComparisonStatsContainerScrollBar" }

    -- Search (3.3.5 has no achievement search API): every achievement
    -- category is walked once per search (GetCategoryList: achievements
    -- only, statistics have their own list), names matched plainly, the
    -- first eight shown under the box; a click (or Enter for the first)
    -- opens it through Blizzard's own AchievementFrame_SelectAchievement.
    local MAX_RESULTS = 8
    local function Search(text)
        local found = {}
        text = text:lower()
        for _, cat in ipairs(GetCategoryList() or {}) do
            for i = 1, (GetCategoryNumAchievements(cat)) or 0 do
                local id, name, _, completed, _, _, _, _, _, icon = GetAchievementInfo(cat, i)
                if id and name and name:lower():find(text, 1, true) then
                    found[#found + 1] = { id = id, name = name, icon = icon, completed = completed }
                    if #found >= MAX_RESULTS then return found end
                end
            end
        end
        return found
    end

    local function AchievementSearch(f)
        if _G.EUIAchievementSearchBox then return end
        local eb = CreateFrame("EditBox", "EUIAchievementSearchBox", f)
        eb:SetSize(140, 20)
        -- eb:SetPoint("TOPRIGHT", f, "TOPRIGHT", -216, 4)
        -- right of the filter (wish 2026-12-09): the box at the right edge,
        -- Blizzard's filter dropdown moved left of it
        -- eb:SetPoint("TOPRIGHT", f, "TOPRIGHT", -36, 4)
        local filter = _G.AchievementFrameFilterDropDown
        -- if filter then
        --     filter:ClearAllPoints()
        --     filter:SetPoint("TOPRIGHT", f, "TOPRIGHT", -36 - 140 - 14, 10)
        -- end
        -- beside the header plate as in the MoP fork (2026-12-10): the
        -- filter to its right, the search box to its left
        -- local plate = HeaderPlate()
        -- if plate then
        --     eb:SetPoint("RIGHT", plate, "LEFT", -16, 0)
        -- else
        --     eb:SetPoint("TOPRIGHT", f, "TOPRIGHT", -36, 4)
        -- end
        -- if filter and plate then
        --     filter:ClearAllPoints()
        --     -- UIDropDownMenu frames carry ~16 px of empty art on the left
        --     filter:SetPoint("LEFT", plate, "RIGHT", -4, -2)
        -- end
        -- floating beside the plate looked loose (2026-12-10): back inside
        -- the shell's top strip, left of the close X
        eb:SetPoint("TOPRIGHT", f, "TOPRIGHT", -36, 4)
        if filter then
            filter:ClearAllPoints()
            filter:SetPoint("TOPRIGHT", f, "TOPRIGHT", -36 - 140 - 14, 10)
        end
        -- AchievementFrameHeader (726x106, enableMouse) covers the box's spot
        -- and took every click (2026-12-10 "search bar doesn't work"): above it
        local hdr = _G.AchievementFrameHeader
        eb:SetFrameLevel(math.max(f:GetFrameLevel(), hdr and hdr:GetFrameLevel() or 0) + 10)
        if filter then filter:SetFrameLevel(eb:GetFrameLevel()) end
        eb:SetAutoFocus(false)
        eb:SetFontObject(ChatFontNormal)
        eb:SetTextInsets(6, 18, 0, 0)
        WSkin.EditBox(eb)
        WSkin.Font(eb, 1, 1, 1, 12)
        local hint = eb:CreateFontString(nil, "OVERLAY")
        WSkin.Font(hint, 0.5, 0.5, 0.5, 12)
        hint:SetPoint("LEFT", eb, "LEFT", 6, 0)
        hint:SetText(SEARCH or "Search")
        local clear = CreateFrame("Button", nil, eb)
        clear:SetSize(14, 14)
        clear:SetPoint("RIGHT", eb, "RIGHT", -3, 0)
        local x = clear:CreateFontString(nil, "OVERLAY")
        WSkin.Font(x, 0.7, 0.7, 0.7, 12)
        x:SetPoint("CENTER")
        x:SetText("x")
        clear:Hide()

        local list = CreateFrame("Frame", nil, eb)
        list:SetPoint("TOPRIGHT", eb, "BOTTOMRIGHT", 0, -2)
        list:SetWidth(260)
        list:SetFrameStrata("DIALOG")
        local bg = list:CreateTexture(nil, "BACKGROUND")
        bg:SetTexture(0.05, 0.05, 0.05, 0.97)
        bg:SetAllPoints(list)
        WSkin.AddBorder(list)
        list:Hide()
        local rows = {}
        for i = 1, MAX_RESULTS do
            local r = CreateFrame("Button", nil, list)
            r:SetHeight(24)
            r:SetPoint("TOPLEFT", list, "TOPLEFT", 2, -2 - (i - 1) * 24)
            r:SetPoint("RIGHT", list, "RIGHT", -2, 0)
            local hl = r:CreateTexture(nil, "HIGHLIGHT")
            hl:SetTexture(1, 1, 1, 0.08)
            hl:SetAllPoints(r)
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetSize(20, 20)
            r.icon:SetPoint("LEFT", r, "LEFT", 2, 0)
            r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            r.text = r:CreateFontString(nil, "OVERLAY")
            WSkin.Font(r.text, 1, 1, 1, 11)
            r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
            r.text:SetPoint("RIGHT", r, "RIGHT", -4, 0)
            r.text:SetJustifyH("LEFT")
            r:SetScript("OnClick", function(self)
                list:Hide()
                eb:ClearFocus()
                if self.id then AchievementFrame_SelectAchievement(self.id) end
            end)
            rows[i] = r
        end
        local none = list:CreateFontString(nil, "OVERLAY")
        WSkin.Font(none, 0.6, 0.6, 0.6, 11)
        none:SetPoint("TOPLEFT", list, "TOPLEFT", 8, -8)
        none:SetText(SEARCH_NO_RESULTS or "No results")   -- may be nil on 3.3.5

        local function Refresh()
            local text = eb:GetText() or ""
            hint:SetShown(text == "" and not eb:HasFocus())
            clear:SetShown(text ~= "")
            if #text < 2 then list:Hide(); return end
            local found = Search(text)
            for i, r in ipairs(rows) do
                local e = found[i]
                if e then
                    r.id = e.id
                    r.icon:SetTexture(e.icon)
                    r.icon:SetDesaturated(not e.completed)
                    r.text:SetText(e.name)
                    if e.completed then r.text:SetTextColor(1, 0.82, 0) else r.text:SetTextColor(0.75, 0.75, 0.75) end
                    r:Show()
                else
                    r.id = nil
                    r:Hide()
                end
            end
            none:SetShown(#found == 0)
            list:SetHeight(math.max(#found, 1) * 24 + 4)
            list:Show()
        end
        eb.Refresh = Refresh
        eb:SetScript("OnTextChanged", Refresh)
        eb:SetScript("OnEditFocusGained", Refresh)
        eb:SetScript("OnEditFocusLost", function() hint:SetShown((eb:GetText() or "") == "") end)
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); list:Hide() end)
        eb:SetScript("OnEnterPressed", function(self)
            if rows[1]:IsShown() and rows[1].id then rows[1]:Click() else self:ClearFocus() end
        end)
        clear:SetScript("OnClick", function()
            eb:SetText("")
            eb:ClearFocus()
            list:Hide()
            hint:Show()
        end)
        f:HookScript("OnHide", function() list:Hide() end)
    end

    local hooked
    AchievementExtras = function(f)
        HeaderPoints()
        HeaderPlate()
        AchievementSearch(f)
        for _, n in ipairs(ACH_SCROLLBARS) do SlimScrollBar(_G[n]) end
        local cats = _G.AchievementFrameCategoriesContainer
        for _, btn in ipairs(cats and cats.buttons or {}) do CategoryButton(btn) end
        AccentBar(_G.AchievementFrameSummaryCategoriesStatusBar)
        for i = 1, 12 do AccentBar(_G["AchievementFrameSummaryCategoriesCategory" .. i]) end
        for _, n in ipairs({ "AchievementFrameSummaryAchievementsHeaderTitle",
                             "AchievementFrameSummaryCategoriesHeaderTitle" }) do
            if _G[n] then WSkin.Font(_G[n]); WSkin.White(_G[n]) end
        end
        NoBlackIn(f)
        Dynamic()
        Comparison()
        -- the close X to the shell's top right (the shell reaches 34 above
        -- the frame, 4 in from its sides; Blizzard pins it to the frame's)
        -- the bottom tabs hung 4 px under the shell (its bottom inset is 4):
        -- flush with it
        local tab1 = _G.AchievementFrameTab1
        if tab1 then
            tab1:ClearAllPoints()
            tab1:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 11, -26)
        end
        local cb = _G.AchievementFrameCloseButton
        if cb then
            cb:SetSize(24, 24)
            cb:ClearAllPoints()
            -- cb:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, 32)
            cb:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, 6)   -- shell top is 8 above now
        end
        if not hooked then
            hooked = true
            local again = WSkin.Debounce(function()
                NoBlackIn(_G.AchievementFrame)
                Dynamic()
            end)
            hooksecurefunc("AchievementObjectives_DisplayCriteria", again)
            hooksecurefunc("AchievementFrameSummary_UpdateAchievements", again)
            -- every row Blizzard fills, whenever it makes it: the list's
            -- later buttons missed the one-time pass (3.3.5 icon frame,
            -- gold-only title, dimmed text on the rows further down)
            hooksecurefunc("AchievementButton_DisplayAchievement", function(button)
                Row(button)
                RowText(button)
            end)
            -- Statistics (wish 2026-12-10 "not bright enough"): white house
            -- font for name and value, a shadow, a size up; the yellow
            -- stripes softer so the text stands out; headers gold
            hooksecurefunc("AchievementFrameStats_SetStat", function(button)
                local fs = button.text or _G[button:GetName() .. "Text"]
                if fs then
                    WSkin.Font(fs, 1, 1, 1, 12)
                    fs:SetShadowColor(0, 0, 0, 1); fs:SetShadowOffset(1, -1)
                end
                if button.value then
                    WSkin.Font(button.value, nil, nil, nil, 12)
                    button.value:SetVertexColor(1, 1, 1)
                    button.value:SetShadowColor(0, 0, 0, 1); button.value:SetShadowOffset(1, -1)
                end
                -- if button.background and button.background:GetBlendMode() == "BLEND" then
                --     button.background:SetAlpha(0.45)
                -- end
                StatRow(button, false)   -- MoP-style faint stripes instead
            end)
            hooksecurefunc("AchievementFrameStats_SetHeader", function(button)
                if button.title then
                    -- WSkin.Font(button.title, 1, 0.82, 0, 14)
                    WSkin.Font(button.title, 1, 1, 1, 15)   -- white as the MoP header
                    button.title:SetShadowColor(0, 0, 0, 1); button.title:SetShadowOffset(1, -1)
                end
                StatRow(button, true)
            end)
            -- comparison (inspect) statistics: same rows, a second value column
            hooksecurefunc("AchievementFrameComparisonStats_SetStat", function(button)
                for _, k in ipairs({ "text", "value", "friendValue" }) do
                    local fs = button[k]
                    if fs then
                        WSkin.Font(fs, nil, nil, nil, 12)
                        fs:SetTextColor(1, 1, 1); fs:SetVertexColor(1, 1, 1)
                        fs:SetShadowColor(0, 0, 0, 1); fs:SetShadowOffset(1, -1)
                    end
                end
                StatRow(button, false)
            end)
            hooksecurefunc("AchievementFrameComparisonStats_SetHeader", function(button)
                if button.title then
                    -- WSkin.Font(button.title, 1, 0.82, 0, 14)
                    WSkin.Font(button.title, 1, 1, 1, 15)   -- white as the MoP header
                    button.title:SetShadowColor(0, 0, 0, 1); button.title:SetShadowOffset(1, -1)
                end
                StatRow(button, true)
            end)
            hooksecurefunc("AchievementFrameComparison_DisplayAchievement", function(button)
                CompCard(button.player)
                CompCard(button.friend)
            end)
        end
    end
end

-- The game menu at retail's size (2026-12-09 screenshot): 3.3.5 buttons are
-- 144x21 under each other 1 px apart in a 195 px dialog. They become 210x30,
-- 4 px apart (Blizzard's group gaps of 16 stay), the frame wraps them with
-- 24 px sides. Runs on every show after Blizzard's and EUI's own re-anchoring
-- (the EllesmereUI rows, Logout below them).
local GameMenuBig
do
    local BW, BH, GAP, SIDE, TOP, FOOT = 210, 30, 4, 24, 40, 22
    local function Layout(f)
        -- the AddOns button joins the chain first (EUI_AddonManager335.lua)
        if ns.AddonManager335 then ns.AddonManager335.Insert() end
        -- height: the first row's drop plus every shown row and the step above it
        local h = FOOT
        for _, c in ipairs({ f:GetChildren() }) do
            if c:GetObjectType() == "Button" and c:IsShown() and c:GetNumPoints() > 0 then
                c:SetSize(BW, BH)
                local p, r, rp, x, y = c:GetPoint(1)
                if r == f then
                    c:SetPoint(p, r, rp, 0, -TOP)
                    h = h + TOP + BH
                elseif p == "TOP" and rp == "BOTTOM" then
                    -- the -1 between rows widens, group gaps stay
                    if y and y > -10 then y = -GAP; c:SetPoint(p, r, rp, x, y) end
                    h = h + BH - (y or 0)
                end
            end
        end
        f:SetWidth(BW + 2 * SIDE)
        f:SetHeight(h)
    end
    local hooked
    GameMenuBig = function(f)
        Layout(f)
        if hooked then return end
        hooked = true
        local again = function() Layout(f) end
        f:HookScript("OnShow", again)
        if _G.GameMenuButtonLogout then _G.GameMenuButtonLogout:HookScript("OnShow", again) end
    end
end

-- Quest text on the dark plate (wish 2026-12-10 "the quest text is hard to
-- read"): 3.3.5 writes it in parchment colours (dark brown headings, black
-- text, objectives 0/0.2 grey). Post-hooks on every function that paints it
-- (QuestInfo for the log and the NPC window, QuestFrame_Set*TextColor for the
-- greeting and progress pages): gold headings, light text, done objectives
-- grey, all with a shadow.
local QuestText
do
    local HEAD = { 1, 0.82, 0 }
    local TEXT = { 0.92, 0.92, 0.92 }
    local DONE = { 0.55, 0.55, 0.55 }
    local function Paint(fs, c)
        if not fs then return end
        fs:SetTextColor(c[1], c[2], c[3])
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(1, -1)
    end
    local HEADS = { "QuestInfoTitleHeader", "QuestInfoDescriptionHeader", "QuestInfoObjectivesHeader",
        "QuestInfoRewardsHeader", "QuestProgressTitleText", "QuestTitleText" }
    local TEXTS = { "QuestInfoDescriptionText", "QuestInfoObjectivesText", "QuestInfoGroupSize",
        "QuestInfoRewardText", "QuestInfoItemChooseText", "QuestInfoItemReceiveText",
        "QuestInfoSpellLearnText", "QuestInfoHonorFrameReceiveText", "QuestInfoArenaPointsFrameReceiveText",
        "QuestInfoTalentFrameReceiveText", "QuestInfoXPFrameReceiveText", "QuestInfoTimerText",
        "QuestInfoReputationText", "QuestInfoPlayerTitleText", "QuestProgressText",
        "QuestProgressRequiredItemsText", "GreetingText", "CurrentQuestsText", "AvailableQuestsText",
        "QuestDetailObjectiveTitleText" }
    local function All()
        for _, n in ipairs(HEADS) do Paint(_G[n], HEAD) end
        for _, n in ipairs(TEXTS) do Paint(_G[n], TEXT) end
    end
    local function Objectives()
        for i = 1, (MAX_OBJECTIVES or 10) do
            local o = _G["QuestInfoObjective" .. i]
            if not o then break end
            -- Blizzard: 0.2 grey for done, black for open
            local r = o:GetTextColor()
            Paint(o, (r and r > 0.1) and DONE or TEXT)
        end
    end
    local function Money(fs)
        if not fs then return end
        local r = fs:GetTextColor()
        Paint(fs, (r and r > 0.1) and DONE or TEXT)
    end
    local hooked
    QuestText = function()
        All()
        if hooked then return end
        hooked = true
        hooksecurefunc("QuestInfo_Display", function() All(); Objectives() end)
        hooksecurefunc("QuestInfo_ShowObjectives", Objectives)
        hooksecurefunc("QuestInfo_ShowRequiredMoney", function() Money(_G.QuestInfoRequiredMoneyText) end)
        hooksecurefunc("QuestFrameProgressItems_Update", function() Money(_G.QuestProgressRequiredMoneyText) end)
        hooksecurefunc("QuestFrame_SetTitleTextColor", function(fs) Paint(fs, HEAD) end)
        hooksecurefunc("QuestFrame_SetTextColor", function(fs) Paint(fs, TEXT) end)
    end
end

-- NPC dialog (wish 2026-12-10 "NPC dialog text shouldn't be black, but
-- white"): the gossip greeting is QuestFont (black), the options use the
-- black QuestFontLeft, and quest titles carry an inline black code
-- (NORMAL_QUEST_DISPLAY / TRIVIAL_QUEST_DISPLAY = "|cff000000%s...|r") that
-- beats any text color. Post-hooks repaint after Blizzard's own updates: the
-- greeting and options light, quest titles white, low-level ones grey (told
-- apart by Blizzard's trivial format). The globals stay untouched.
local GossipText
do
    local TEXT, TRIVIAL = "|cffebebeb", "|cff8c8c8c"
    local function Pattern(fmt)
        return "^" .. fmt:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%s", "(.-)") .. "$"
    end
    local function Paint(btn)
        if not (btn and btn:IsShown()) then return end
        local fs = btn:GetFontString()
        if fs then fs:SetTextColor(0.92, 0.92, 0.92); fs:SetShadowColor(0, 0, 0, 1); fs:SetShadowOffset(1, -1) end
        local text = btn:GetText()
        if not (text and text:find("|cff000000", 1, true)) then return end
        local trivial = text:match(Pattern(TRIVIAL_QUEST_DISPLAY))
        btn:SetText((text:gsub("|cff000000", trivial and TRIVIAL or TEXT)))
    end
    local function Greeting(fs)
        if not fs then return end
        fs:SetTextColor(0.92, 0.92, 0.92)
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(1, -1)
    end
    local function Gossip()
        Greeting(_G.GossipGreetingText)
        for i = 1, (NUMGOSSIPBUTTONS or 32) do Paint(_G["GossipTitleButton" .. i]) end
    end
    local function QuestGreeting()
        Greeting(_G.GreetingText)
        for i = 1, (MAX_NUM_QUESTS or 32) do Paint(_G["QuestTitleButton" .. i]) end
    end
    local hooked
    GossipText = function()
        if hooked then return end
        hooked = true
        hooksecurefunc("GossipFrameUpdate", Gossip)
        hooksecurefunc("QuestFrameGreetingPanel_OnShow", QuestGreeting)
    end
    EllesmereUI._GossipTextPattern = Pattern  -- harness
end

-- Spell book (2026-12-16, after EllesmereUI-wotlk's Skins\Spellbook.lua): flat rows on
-- Blizzard's layout. The spell buttons are secure (SecureFrameTemplate): they keep their
-- places and sizes, only art and text change. A row: Blizzard's slot background made a
-- faint plate under icon and text, the icon cropped with a black edge, the name white
-- (passive grey), the rank grey, a flat hover; the selected spell's row tinted with an
-- accent edge. Blizzard re-sets the hover art per update, so that runs in post-hooks.
-- A lone book tab only repeats the title: hidden (alpha, Blizzard shows and hides it).
local SpellbookLook
do
    local function Line(btn, a, b, ax, ay, bx, by)
        local t = btn:CreateTexture(nil, "OVERLAY")
        t:SetTexture(0, 0, 0, 1)
        t:SetPoint(a[1], a[2], a[3], ax, ay)
        t:SetPoint(b[1], b[2], b[3], bx, by)
        return t
    end
    local function Setup(btn)
        local d = GetFFD(btn)
        if d.plate then return d end
        local name = btn:GetName()
        local icon = _G[name .. "IconTexture"]
        d.icon = icon
        d.plate = _G[name .. "Background"]
        d.plate:SetTexture(1, 1, 1, 0.03)
        d.plate:ClearAllPoints()
        d.plate:SetPoint("TOPLEFT", btn, "TOPLEFT", -4, 4)
        d.plate:SetSize(154, 45) -- icon 37 + text 4 + 103 (+ 5 px air), 3 px short of the 157 column
        btn:GetNormalTexture():SetAlpha(0)
        btn:GetPushedTexture():SetAlpha(0)
        btn:GetCheckedTexture():SetAlpha(0)
        d.edges = {
            Line(btn, { "TOPLEFT", icon, "TOPLEFT" }, { "BOTTOMLEFT", icon, "BOTTOMLEFT" }, -1, 1, -1, -1),
            Line(btn, { "TOPRIGHT", icon, "TOPRIGHT" }, { "BOTTOMRIGHT", icon, "BOTTOMRIGHT" }, 1, 1, 1, -1),
            Line(btn, { "TOPLEFT", icon, "TOPLEFT" }, { "TOPRIGHT", icon, "TOPRIGHT" }, -1, 1, 1, 1),
            Line(btn, { "BOTTOMLEFT", icon, "BOTTOMLEFT" }, { "BOTTOMRIGHT", icon, "BOTTOMRIGHT" }, -1, -1, 1, -1),
        }
        for i = 1, 2 do d.edges[i]:SetWidth(1) end
        for i = 3, 4 do d.edges[i]:SetHeight(1) end
        d.accent = btn:CreateTexture(nil, "OVERLAY")
        d.accent:SetWidth(1)
        d.accent:SetPoint("TOPLEFT", d.plate, "TOPLEFT")
        d.accent:SetPoint("BOTTOMLEFT", d.plate, "BOTTOMLEFT")
        WSkin.Font(_G[name .. "SpellName"], nil, nil, nil, 11)
        WSkin.Font(_G[name .. "SubSpellName"], 0.7, 0.7, 0.7, 10)
        return d
    end
    local function Select(btn)
        local d = Setup(btn)
        local on = d.icon:IsShown() and btn:GetChecked()
        local EG = EllesmereUI.ELLESMERE_GREEN
        if on then d.plate:SetTexture(EG.r, EG.g, EG.b, 0.10) else d.plate:SetTexture(1, 1, 1, 0.03) end
        d.accent:SetTexture(EG.r, EG.g, EG.b, 0.6)
        d.accent:SetAlpha(on and 1 or 0)
    end
    local function Update(btn)
        local d = Setup(btn)
        local shown = d.icon:IsShown() and 1 or 0
        d.plate:SetAlpha(shown)
        for i = 1, 4 do d.edges[i]:SetAlpha(shown) end
        d.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local hl = btn:GetHighlightTexture()
        hl:SetTexture(1, 1, 1, 0.06)
        hl:SetBlendMode("BLEND")
        hl:ClearAllPoints()
        hl:SetAllPoints(d.plate)
        local id = SpellBook_GetSpellID(btn:GetID())
        local passive = id and IsPassiveSpell(id, SpellBookFrame.bookType)
        local c = passive and 0.6 or 0.92
        _G[btn:GetName() .. "SpellName"]:SetTextColor(c, c, c)
        Select(btn)
    end
    local function BookTabs()
        -- the skill line tabs' icons, set again by SpellBookFrame_Update: cropped, black edge
        for i = 1, (MAX_SKILLLINE_TABS or 8) do
            local tab = _G["SpellBookSkillLineTab" .. i]
            local n = tab and tab:GetNormalTexture()
            if n then
                n:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                WSkin.BorderRegion(tab, n)
            end
        end
        local shown = 0
        for i = 1, 3 do
            local t = _G["SpellBookFrameTabButton" .. i]
            if t and t:IsShown() then shown = shown + 1 end
        end
        for i = 1, 3 do
            local t = _G["SpellBookFrameTabButton" .. i]
            if t then
                t:SetAlpha(shown == 1 and 0 or 1)
                t:EnableMouse(shown ~= 1)
            end
        end
    end
    local hooked
    SpellbookLook = function()
        for i = 1, (SPELLS_PER_PAGE or 12) do Update(_G["SpellButton" .. i]) end
        BookTabs()
        if hooked then return end
        hooked = true
        hooksecurefunc("SpellButton_UpdateButton", Update)
        hooksecurefunc("SpellButton_UpdateSelection", Select)
        hooksecurefunc("SpellBookFrame_Update", BookTabs)
        for _, n in ipairs({ "SpellBookPrevPageButton", "SpellBookNextPageButton" }) do
            local b = _G[n]
            WSkin.PageButton(b, n == "SpellBookPrevPageButton" and "<" or ">", 10)
            b:SetSize(22, 22)
            for _, r in ipairs({ b:GetRegions() }) do
                if r:GetObjectType() == "FontString" then WSkin.Font(r, 0.85, 0.85, 0.85, 11) end
            end
        end
        WSkin.Checkbox(ShowAllSpellRanksCheckBox)
        WSkin.Font(ShowAllSpellRanksCheckBoxText, 0.85, 0.85, 0.85, 11)
        WSkin.Font(SpellBookPageText, 0.85, 0.85, 0.85, 11)
    end
end

-- PvP window (wish 2026-12-10 "better skinning for pvp tab"): the 3.3.5 sheet
-- (UI-Character-PVP: crossed swords, header bars, team frames) goes through
-- the art list; here dark cards in its place: the honor and arena headers, the
-- kills/honor table, the three arena teams. The portrait goes, labels white.
local PvPExtras
do
    local Theme = WSkin.Theme
    local function Card(parent, x1, y1, x2, y2, rel)
        local c = CreateFrame("Frame", nil, parent)
        c:SetFrameLevel(parent:GetFrameLevel())
        c:SetPoint("TOPLEFT", rel or parent, "TOPLEFT", x1, y1)
        c:SetPoint("BOTTOMRIGHT", rel or parent, "TOPLEFT", x2, y2)
        local bg = WSkin.SolidTex(c, "BACKGROUND", Theme.bgR + 0.04, Theme.bgG + 0.04, Theme.bgB + 0.04, 0.9, -7)
        bg:SetAllPoints(c)
        WSkin.AddBorder(c)
        return c
    end
    local done
    PvPExtras = function(f)
        if _G.PVPFramePortrait then _G.PVPFramePortrait:SetAlpha(0) end
        if done then return end
        done = true
        local pvp = _G.PVPFrame
        if not pvp then return end
        -- the 384-wide sheet's content runs 22..342; header rows from its art
        Card(pvp, 22, -36, 342, -58)    -- HONOR: n
        Card(pvp, 22, -62, 342, -126)   -- today / yesterday / lifetime
        Card(pvp, 22, -129, 342, -151)  -- ARENA: n
        for i = 1, 3 do
            local team = _G["PVPTeam" .. i]
            if team then
                local c = CreateFrame("Frame", nil, team)
                c:SetFrameLevel(team:GetFrameLevel())
                -- c:SetPoint("TOPLEFT", team, "TOPLEFT", -34, 0)
                -- c:SetPoint("BOTTOMRIGHT", team, "BOTTOMRIGHT", 0, 0)
                -- the team frame runs past the sheet's 22..342 column (over the
                -- shell's right edge, 2026-12-10): height from the team, width
                -- from the column the cards above use
                c:SetPoint("TOP", team, "TOP", 0, 0)
                c:SetPoint("BOTTOM", team, "BOTTOM", 0, 0)
                c:SetPoint("LEFT", pvp, "LEFT", 22, 0)
                c:SetPoint("RIGHT", pvp, "LEFT", 342, 0)
                GetFFD(team).pvpCard = c
                local bg = WSkin.SolidTex(c, "BACKGROUND", Theme.bgR + 0.04, Theme.bgG + 0.04, Theme.bgB + 0.04, 0.9, -7)
                bg:SetAllPoints(c)
                WSkin.AddBorder(c)
                local hl = WSkin.SolidTex(team, "HIGHLIGHT", 1, 1, 1, 0.06)
                hl:SetAllPoints(c)
                local tt = _G["PVPTeam" .. i .. "TeamType"]
                if tt then WSkin.Font(tt, 0.5, 0.5, 0.5, 16) end
            end
        end
        for _, n in ipairs({ "PVPFrameHonorLabel", "PVPFrameArenaLabel", "PVPHonorTodayLabel",
            "PVPHonorYesterdayLabel", "PVPHonorLifetimeLabel" }) do
            local fs = _G[n]
            if fs then WSkin.Font(fs); WSkin.White(fs) end
        end
        for _, n in ipairs({ "PVPHonorKillsLabel", "PVPHonorHonorLabel" }) do
            if _G[n] then WSkin.Font(_G[n], 0.7, 0.7, 0.7) end
        end
    end
end

-- Dungeon finder (wish 2026-12-10): UI-LFG-FRAME (the eye portrait ring, the
-- role strip and the bottom bar art) and the paper are 3.3.5 chrome.
local LFD_ART = { "ui-lfg-frame", "ui-lfg-background-questpaper", "ui-lfg-separator", "ui-lfg-filigree" }
local PVP_ART = { "ui-character-pvp" }   -- the sheet and its -elements atlas

local CALENDAR_ART = {
    "calendarframe_", "calendarshadows", "dialogbox-header", "dialogbox-divider",
}
local WINDOWS = {
    { key = "merchant", frames = {
        { "MerchantFrame", STD, tabs = "MerchantFrameTab", title = { "MerchantNameText" } } } },
    { key = "mail", frames = {
        { "MailFrame", STD, tabs = "MailFrameTab", title = { "InboxTitleText", "SendMailTitleText" } },
        { "OpenMailFrame", STD, title = { "OpenMailTitleText" } } } },
    { key = "trade", frames = {
        { "TradeFrame", { 11, 12, 21, 49 }, title = { "TradeFramePlayerNameText", "TradeFrameRecipientNameText" } } } },
    { key = "gossip", frames = {
        -- { "GossipFrame", { 11, 12, 32, 62 }, title = { "GossipFrameNpcNameText" } } } },
        { "GossipFrame", { 11, 12, 32, 62 }, title = { "GossipFrameNpcNameText" },
          after = function() return GossipText() end } } },
    { key = "quest", frames = {
        { "QuestFrame", { 11, 12, 32, 62 }, title = { "QuestFrameNpcNameText" },
          -- after = function() return QuestText() end },
          after = function() GossipText(); return QuestText() end },
        { "QuestLogFrame", { 11, 12, 1, 11 }, title = { "QuestLogTitleText" },
          after = function() return QuestText() end } } },
    { key = "itemtext", frames = {
        { "ItemTextFrame", STD, title = { "ItemTextTitleText" } } } },
    { key = "dressup", frames = {
        { "DressUpFrame", STD, title = { "DressUpFrameTitleText" } } } },
    { key = "stable", frames = {
        { "PetStableFrame", STD, title = { "PetStableTitleLabel" } } } },
    { key = "playerspells", frames = {
        -- { "SpellBookFrame", STD, tabs = "SpellBookFrameTabButton", title = { "SpellBookTitleText" } } } },
        { "SpellBookFrame", STD, tabs = "SpellBookFrameTabButton", title = { "SpellBookTitleText" },
          art = { "spellbook-skilllinetab" },
          after = function() return SpellbookLook() end } } },
    -- DragonUI's talent window (Frames\Talents), built at login by its shim's engine entry.
    { key = "playerspells", frames = {
        { "EUI_TalentFrame", { 0, 0, 0, 0 }, tabs = "EUI_TalentFrameTab", title = { "EUI_TalentFrameTitleText" } },
        -- and its spell book (Frames\Spellbook); Blizzard's SpellBookFrame below stays for combat
        { "EUI_SpellbookFrame", { 0, 0, 0, 0 }, tabs = "EUI_SpellbookFrameTab", title = { "EUI_SpellbookFrameTitleText" } } } },
    { key = "playerspells", addon = "Blizzard_TalentUI", frames = {
        { "PlayerTalentFrame", STD, tabs = "PlayerTalentFrameTab", title = { "PlayerTalentFrameTitleText" } } } },
    { key = "trainer", addon = "Blizzard_TrainerUI", frames = {
        { "ClassTrainerFrame", STD, title = { "ClassTrainerNameText" } } } },
    { key = "macros", addon = "Blizzard_MacroUI", frames = {
        { "MacroFrame", STD, tabs = "MacroFrameTab", title = { "MacroFrameTitle" } } } },
    { key = "professions", addon = "Blizzard_TradeSkillUI", frames = {
        { "TradeSkillFrame", STD, title = { "TradeSkillFrameTitleText" } } } },
    { key = "socket", addon = "Blizzard_ItemSocketingUI", frames = {
        { "ItemSocketingFrame", { 11, 12, 2, 31 }, title = { "ItemSocketingFrameTitleText" } } } },
    -- { key = "auctionhouse", addon = "Blizzard_AuctionUI", frames = {
    --     { "AuctionFrame", { 11, 0, 0, 23 }, tabs = "AuctionFrameTab" } } },
    -- the retail look (2026-12-10): lists, sort bar and controls in
    -- EUI_AuctionHouse335.lua; here the shell plus the two side windows
    { key = "auctionhouse", addon = "Blizzard_AuctionUI", frames = {
        -- { "AuctionFrame", { 11, 0, 0, 23 }, tabs = "AuctionFrameTab",
        -- the shell down to 8 above the frame: Blizzard's bid / buyout / close
        -- row (bottom 14 up) and the money line (20 up) sat across its edge;
        -- the tabs are pinned flush under it (EUI_AuctionHouse335.lua)
        { "AuctionFrame", { 11, 0, 0, 8 }, tabs = "AuctionFrameTab",
          title = { "BrowseTitle", "BidTitle", "AuctionsTitle" } },
        { "AuctionDressUpFrame", nil, art = { "auctionhousedressupframe" } },
        { "AuctionProgressFrame", nil, art = { "ui-auctionpost" } } } },
    { key = "achievements", addon = "Blizzard_AchievementUI", frames = {
        -- { "AchievementFrame", { 4, -34, 4, 4 }, tabs = "AchievementFrameTab",
        -- the MoP fork's layout (2026-12-10): the shell starts at the frame,
        -- the header rides above it on its own plate (HeaderPlate)
        { "AchievementFrame", { 4, -8, 4, 4 }, tabs = "AchievementFrameTab",
          title = { "AchievementFrameHeaderTitle", "AchievementFrameHeaderPoints" },
          art = ACHIEVEMENT_ART, backdrops = true, icons = true,
          after = function(f) return AchievementExtras(f) end } } },
    { key = "calendar", addon = "Blizzard_Calendar", frames = {
        { "CalendarFrame", { 3, 7, 2, -4 }, title = { "CalendarMonthName", "CalendarYearName" },
          art = CALENDAR_ART, backdrops = true },
        { "CalendarCreateEventFrame", nil, art = CALENDAR_ART, backdrops = true, icons = true },
        { "CalendarViewEventFrame", nil, art = CALENDAR_ART, backdrops = true, icons = true },
        { "CalendarViewHolidayFrame", nil, art = CALENDAR_ART, backdrops = true, icons = true },
        { "CalendarViewRaidFrame", nil, art = CALENDAR_ART, backdrops = true },
        { "CalendarMassInviteFrame", nil, art = CALENDAR_ART, backdrops = true },
        { "CalendarEventPickerFrame", nil, art = CALENDAR_ART, backdrops = true },
        { "CalendarTexturePickerFrame", nil, art = CALENDAR_ART, backdrops = true } } },
    -- Side windows of the character, social and PvP windows: areas from
    -- ElvUI-WotLK's backdrops (nil: the whole frame, a SetBackdrop dialog).
    { key = "charsheet", frames = {
        { "CharacterFrame", STD, tabs = "CharacterFrameTab", title = { "CharacterNameText" }, icons = true },
        { "GearManagerDialog", { 5, 2, 3, 4 }, backdrops = true, icons = true },
        -- { "GearManagerDialogPopup", { 5, 10, 39, 8 }, backdrops = true, icons = true },
        -- Cancel sits 11 from the frame's right, the shell ends 39 in: inside
        -- it (Okay hangs off Cancel), 2026-12-10
        { "GearManagerDialogPopup", { 5, 10, 39, 8 }, backdrops = true, icons = true,
          after = function(f)
              local c = _G.GearManagerDialogPopupCancel
              if c then
                  c:ClearAllPoints()
                  c:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -45, 14)
              end
          end },
        { "ReputationDetailFrame", nil, backdrops = true },
        { "TokenFramePopup", nil, backdrops = true },
        -- Mounts & Pets (EUI_Collections335.lua builds it at load)
        { "EUICollectionsFrame", { 0, 0, 0, 0 }, tabs = "EUICollectionsFrameTab",
          title = { "EUICollectionsFrameTitleText" } } } },
    { key = "socialui", frames = {
        { "FriendsFrame", STD, tabs = { "FriendsFrameTab", "FriendsTabHeaderTab" },
          title = { "FriendsFrameTitleText" }, backdrops = true },
        { "AddFriendFrame", nil, backdrops = true },
        { "FriendsFriendsFrame", nil, backdrops = true },
        { "RaidInfoFrame", nil, backdrops = true },
        { "ChannelFrameDaughterFrame", nil, backdrops = true },
        { "GuildMemberDetailFrame", nil, backdrops = true },
        { "GuildInfoFrame", { 4, 6, 2, 0 }, backdrops = true },
        { "GuildEventLogFrame", { 4, 6, 1, 5 }, backdrops = true },
        { "GuildControlPopupFrame", { 4, 6, 27, 27 }, backdrops = true } } },
    -- Retail's group finder holds the PvP window too: the LFG card covers both.
    { key = "lfg", frames = {
        -- { "PVPParentFrame", STD, tabs = "PVPParentFrameTab", backdrops = true },
        { "PVPParentFrame", STD, tabs = "PVPParentFrameTab", backdrops = true, art = PVP_ART,
          after = function(f) return PvPExtras(f) end },
        -- { "PVPTeamDetails", nil, backdrops = true },
        { "PVPTeamDetails", nil, backdrops = true, art = PVP_ART },
        { "BattlefieldFrame", STD, backdrops = true },
        -- { "LFDParentFrame", { 11, 12, 3, 4 }, backdrops = true, icons = true },
        { "LFDParentFrame", { 11, 12, 3, 4 }, backdrops = true, icons = true, art = LFD_ART },
        -- { "LFRParentFrame", { 11, 12, 3, 4 }, tabs = "LFRParentFrameTab", backdrops = true } } },
        { "LFRParentFrame", { 11, 12, 3, 4 }, tabs = "LFRParentFrameTab", backdrops = true,
          art = { "ui-lfr-frame" } } } },
    { key = "gamemenu", frames = {
        { "GameMenuFrame", nil, art = { "dialogbox-header" }, backdrops = true,
          -- after = function(f) return GameMenuBig(f) end },
          after = function(f) if EllesmereUI.ModernWindows() then return GameMenuBig(f) end end }, -- 3.3.5a: Modern's
        -- the AddOn list (EUI_AddonManager335.lua builds it at load)
        { "EUIAddonListFrame", { 0, 0, 0, 0 }, title = { "EUIAddonListFrameTitleText" } } } },
}

-- Windows with a shell of their own: a sweep from an outer window stops there
-- (the calendar's event panels are children of the calendar).
local SHELLED = {}
for _, entry in ipairs(WINDOWS) do
    for _, spec in ipairs(entry.frames) do SHELLED[spec[1]] = true end
end

-- Window chrome by file: the quadrant art, bars and scroll tracks. Lower case,
-- matched on both slash styles. Icons never match (WSkin.TexIsIcon first).
local CHROME = {
    "topleft", "topright", "botleft", "botright", "bottomleft", "bottomright",
    "scrollbar", "horizontalbar", "horizontal-bar", "ui-panel-button",
    "-background", "parchment",
}
local function IsChrome(path, art)
    if WSkin.TexIsIcon(path) then return false end
    -- our own art (the minimal scroll bar, DragonUI's talent and spell book
    -- sheets) is never chrome: "spellbook-background" matched "-background"
    -- and blanked the spell book's pages (2026-12-10)
    if path:find("retail335", 1, true) then return false end
    for i = 1, #CHROME do
        if path:find(CHROME[i], 1, true) then return true end
    end
    if art then
        for i = 1, #art do
            if path:find(art[i], 1, true) then return true end
        end
    end
    return false
end

local function TexPath(tex)
    local p = tex:GetTexture()
    return type(p) == "string" and p:lower() or nil
end

-- A spell/item icon: cropped square with a 1px black edge (once per texture;
-- the crop stays when Blizzard sets another icon file).
local function SquareIcon(tex)
    local d = GetFFD(tex)
    if d.icon then return end
    d.icon = true
    WSkin.SetIconCrop(tex, 0.08)
    WSkin.BorderRegion(tex:GetParent(), tex)
end

local function FadeChrome(frame, spec)
    local art, icons = spec and spec.art, spec and spec.icons
    local regions = { frame:GetRegions() }
    for i = 1, #regions do
        local r = regions[i]
        if r:GetObjectType() == "Texture" then
            local p = TexPath(r)
            if p then
                if IsChrome(p, art) then
                    r:SetAlpha(0)
                elseif icons and WSkin.TexIsIcon(p) then
                    SquareIcon(r)
                end
            end
        end
    end
end

-- A 3.3.5 SetBackdrop border (tooltip, dialog or wood edge) under a window:
-- dropped for a dark plate with the house border. Blizzard's later
-- SetBackdropBorderColor calls (achievement rows) do nothing on a frame
-- without a backdrop. The window itself (depth 0) only loses its backdrop.
local function Backdrop(frame, depth)
    -- if not frame:GetBackdrop() then return end
    local bd = frame:GetBackdrop()
    if not bd then return end
    frame:SetBackdrop(nil)
    if depth == 0 then return end
    local d = GetFFD(frame)
    if d.plate then return end
    -- A border-only backdrop (no bgFile) has no fill, and some lie OVER the
    -- content: the achievement and statistics panes' setAllPoints border
    -- frame is raised above its list (AchievementFrameAchievementsBackdrop_
    -- OnLoad), and its black 0.3 plate dimmed every row to 70% (2026-12-10
    -- "completed achievements still dimmed"). Such a frame keeps the house
    -- border only.
    -- if not bd.bgFile then
    -- 3.3.5 GetBackdrop gives bgFile = "" when there is none, never nil
    -- (CSimpleFrame_Scripts.cpp Script_GetBackdrop)
    if not bd.bgFile or bd.bgFile == "" then
        d.plate = false
        WSkin.AddBorder(frame)
        return
    end
    local plate = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    plate:SetTexture(0, 0, 0, 0.3)
    plate:SetAllPoints(frame)
    d.plate = plate
    WSkin.AddBorder(frame)
end

local function ButtonTexPath(btn)
    local t = btn.GetNormalTexture and btn:GetNormalTexture()
    return t and TexPath(t) or nil
end

-- Up/down arrows of a 3.3.5 scroll bar: the house page block with its arrow
-- turned (the arrow art points right).
local UP = { 1, 0, 0, 0, 1, 1, 0, 1 }
local DOWN = { 0, 1, 1, 1, 0, 0, 1, 0 }
local function ArrowButton(btn, coords)
    if not btn or WSkin.GetFFD(btn).block then return end
    WSkin.PageButton(btn, ">", 10)
    local arrow = WSkin.GetFFD(btn).arrow
    if arrow and arrow.SetTexCoord then arrow:SetTexCoord(unpack(coords)) end
end

-- Slider scroll bar (UIPanelScrollBarTemplate): the knob kept as the drag
-- handle (alpha 0) under a slim bar of ours, arrows as page blocks.
-- (2026-12-10: retail's minimal bar below; this flat one again for Window Look EllesmereUI)
local function ScrollBarFlat(sb)
    local d = GetFFD(sb)
    if d.done then return end
    d.done = true
    local thumb = sb:GetThumbTexture()
    if thumb then
        thumb:SetAlpha(0)
        local bar = sb:CreateTexture(nil, "OVERLAY")
        bar:SetTexture(1, 1, 1, 0.3)
        bar:SetPoint("TOP", thumb, "TOP", 0, -2)
        bar:SetPoint("BOTTOM", thumb, "BOTTOM", 0, 2)
        bar:SetWidth(4)
    end
    FadeChrome(sb, nil)
    local name = sb:GetName()
    if name then
        ArrowButton(_G[name .. "ScrollUpButton"], UP)
        ArrowButton(_G[name .. "ScrollDownButton"], DOWN)
    end
end

-- Retail's minimal scroll bar (wish 2026-12-10) on the 3.3.5 slider: an 8 px
-- track with round caps, a thumb sized to the visible share, the small
-- arrows at both ends (where Blizzard's sit). Art: DragonUI's scrollbar /
-- scrollbarmiddle sheets (MIT, EllesmereUI\media\retail335\LICENSE-DragonUI.txt),
-- coordinates from its utils\atlas.lua. The slider's own thumb stays the
-- drag handle (blank), resized so the client maps the drag on it.
local SB_SHEET = "Interface\\AddOns\\EllesmereUI\\media\\retail335\\scrollbar"
local SB_MID = "Interface\\AddOns\\EllesmereUI\\media\\retail335\\scrollbarmiddle"
local SB = {
    trackTop = { SB_SHEET, 0.625, 0.75, 0.84375, 0.96875 },
    trackBottom = { SB_SHEET, 0.625, 0.75, 0.6875, 0.8125 },
    trackMid = { SB_MID, 0.015625, 0.140625, 0, 0.000977 },
    thumbTop = { SB_SHEET, 0.3125, 0.4375, 0.84375, 0.96875 },
    thumbBottom = { SB_SHEET, 0.609375, 0.734375, 0.484375, 0.609375 },
    thumbMid = { SB_MID, 0.484375, 0.609375, 0.000977, 0.699219 },
    arrowUp = { SB_SHEET, 0.015625, 0.28125, 0.484375, 0.65625 },
    arrowDown = { SB_SHEET, 0.015625, 0.28125, 0.28125, 0.453125 },
}
local SB_W, SB_MIN_THUMB, SB_MIN_TRAVEL = 8, 20, 12

local function SBTex(parent, layer, art, w, h)
    local t = parent:CreateTexture(nil, layer)
    t:SetTexture(art[1])
    t:SetTexCoord(art[2], art[3], art[4], art[5])
    if w then t:SetWidth(w) end
    if h then t:SetHeight(h) end
    return t
end

local function SBArrow(btn, art, point, sb)
    if not btn or GetFFD(btn).minimal then return end
    GetFFD(btn).minimal = true
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
        local t = btn[get] and btn[get](btn)
        if t then t:SetAlpha(0) end
    end
    btn:SetSize(17, 11)
    -- its own textures: the template re-asserts its faces on every state
    local face = SBTex(btn, "ARTWORK", art, 17, 11)
    face:SetPoint("CENTER")
    local hl = SBTex(btn, "HIGHLIGHT", art, 17, 11)
    hl:SetPoint("CENTER")
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.4)
    local function State() face:SetAlpha(EUI_COMPAT.Enabled(btn) and 1 or 0.35) end
    btn:HookScript("OnEnable", State)
    btn:HookScript("OnDisable", State)
    State()
end

local function ScrollBar(sb)
    local d = GetFFD(sb)
    if d.done then return end
    d.done = true
    FadeChrome(sb, nil)
    -- the template's 16 px groove art, whatever its paths
    for _, r in ipairs({ sb:GetRegions() }) do
        if r:GetObjectType() == "Texture" and r ~= sb:GetThumbTexture() then r:SetAlpha(0) end
    end
    sb:SetWidth(SB_W)

    local tTop = SBTex(sb, "BACKGROUND", SB.trackTop, SB_W, 8)
    tTop:SetPoint("TOP", sb, "TOP")
    local tBot = SBTex(sb, "BACKGROUND", SB.trackBottom, SB_W, 8)
    tBot:SetPoint("BOTTOM", sb, "BOTTOM")
    local tMid = SBTex(sb, "BACKGROUND", SB.trackMid)
    tMid:SetPoint("TOPLEFT", tTop, "BOTTOMLEFT")
    tMid:SetPoint("BOTTOMRIGHT", tBot, "TOPRIGHT")

    local thumb = sb:GetThumbTexture()
    if thumb then
        thumb:SetTexture(1, 1, 1, 0)
        thumb:SetWidth(SB_W)
        local top = SBTex(sb, "ARTWORK", SB.thumbTop, SB_W, 8)
        top:SetPoint("TOP", thumb, "TOP")
        local bot = SBTex(sb, "ARTWORK", SB.thumbBottom, SB_W, 8)
        bot:SetPoint("BOTTOM", thumb, "BOTTOM")
        local mid = SBTex(sb, "ARTWORK", SB.thumbMid, SB_W)
        -- a pixel into each cap: butted edges round apart off UI scale 1
        mid:SetPoint("TOP", top, "BOTTOM", 0, 1)
        mid:SetPoint("BOTTOM", bot, "TOP", 0, -1)
        local art = { top, mid, bot }
        -- the thumb sized to the visible share of the list (Blizzard's is a
        -- fixed 24); gone when there is nothing to scroll
        local function Sync()
            local minV, maxV = sb:GetMinMaxValues()
            local range = (maxV or 0) - (minV or 0)
            local track = sb:GetHeight() or 0
            local view = sb:GetParent() and sb:GetParent():GetHeight() or 0
            local on = range > 0 and track > 0
            for _, t in ipairs(art) do if on then t:Show() else t:Hide() end end
            if not on or view <= 0 then return end
            local h = track * view / (view + range)
            h = math.max(math.min(SB_MIN_THUMB, track - SB_MIN_TRAVEL), math.min(h, track - SB_MIN_TRAVEL))
            thumb:SetHeight(math.floor(h + 0.5))
        end
        sb:HookScript("OnMinMaxChanged", Sync)
        sb:HookScript("OnShow", Sync)
        sb:HookScript("OnSizeChanged", Sync)
        Sync()
    end
    local name = sb:GetName()
    if name then
        SBArrow(_G[name .. "ScrollUpButton"], SB.arrowUp, "BOTTOM", sb)
        SBArrow(_G[name .. "ScrollDownButton"], SB.arrowDown, "TOP", sb)
    end
end
-- for windows of ours the sweep does not walk (named addon frames count as
-- foreign there): EUI_Collections335 / EUI_AddonManager335
if not EllesmereUI.ModernWindows() then ScrollBar = ScrollBarFlat end -- 3.3.5a: retail's bar is Modern's
ns.ScrollBar335 = ScrollBar

local function IsInputBox(eb)
    local regions = { eb:GetRegions() }
    for i = 1, #regions do
        local r = regions[i]
        if r:GetObjectType() == "Texture" then
            local p = TexPath(r)
            if p and p:find("common-input-border", 1, true) then return true end
        end
    end
    return false
end

-- One pass over a window's tree. Skinned controls are not walked into.
local function Sweep(frame, depth, spec)
    if depth > 8 or frame:IsForbidden() then return end
    if depth > 0 and WSkin.IsForeignFrame(frame) then return end
    FadeChrome(frame, spec)
    if spec and spec.backdrops then Backdrop(frame, depth) end
    local kids = { frame:GetChildren() }
    for i = 1, #kids do
        local c = kids[i]
        local kind = c:GetObjectType()
        local cname = c:GetName()
        if cname and SHELLED[cname] then kind = nil end
        local walk = true
        if kind == "Button" or kind == "CheckButton" then
            local p = ButtonTexPath(c)
            if p and p:find("ui-panel-minimizebutton", 1, true) then
                WSkin.CloseButton(c); walk = false
            elseif p and p:find("ui-panel-button", 1, true) then
                WSkin.Button(c); walk = false
            elseif kind == "Button" and c:GetName() and _G[c:GetName() .. "Middle"]
                and (TexPath(_G[c:GetName() .. "Middle"]) or ""):find("ui-panel-button", 1, true) then
                WSkin.Button(c); walk = false   -- UIPanelButtonTemplate2
            end
        elseif kind == "Slider" then
            local t = c:GetThumbTexture()
            local p = t and TexPath(t)
            -- a bar ScrollBar() already did has a blank thumb (no "scrollbar"
            -- path): it is never walked, or FadeChrome blanks its new art
            -- (the sheet is named scrollbar) on the next pass
            if GetFFD(c).done then
                walk = false
            elseif p and p:find("scrollbar", 1, true) then ScrollBar(c); walk = false end
        elseif kind == "EditBox" and IsInputBox(c) then
            WSkin.EditBox(c)
        end
        if walk and kind then Sweep(c, depth + 1, spec) end
    end
end

-- 3.3.5 tabs are disabled while selected (PanelTemplates_SelectTab and the
-- spell book's own tabs alike).
local function TabState(tab)
    -- 3.3.5a: IsEnabled() is 1 / 0 (0 is true), see EUI_COMPAT.Enabled
    -- WSkin.SetTabSelection(tab, not tab:IsEnabled())
    WSkin.SetTabSelection(tab, not EUI_COMPAT.Enabled(tab))
end
-- Blizzard's own select / deselect (they disable / enable the tab): the
-- tab's state is read there too, not only from its OnEnable / OnDisable.
local tabHooks
local function HookTabTemplates()
    if tabHooks then return end
    tabHooks = true
    local function After(tab)
        if tab and WSkin.GetFFD(tab).bg then TabState(tab) end
    end
    hooksecurefunc("PanelTemplates_SelectTab", After)
    hooksecurefunc("PanelTemplates_DeselectTab", After)
end

-- 3.3.5 tab templates overlap their neighbours (FriendsFrameTab2 sits 15 px
-- into Tab1, CharacterFrame's 16), so the flat blocks covered each other and
-- the selected, lighter one reached into the next tab. Each block gives up its
-- half of every overlap with the shown tab beside it, and its wash, underline,
-- label and hit rect follow: the blocks meet in the middle of the overlap.
-- Read from the laid-out positions (a hidden pet tab re-anchors its
-- neighbours), again whenever a tab of the set moves, resizes, shows or hides.
local function TrimTab(tab, l, r)
    local d = WSkin.GetFFD(tab)
    if not d.bg then return end
    for _, t in ipairs({ d.bg, d.activeHL }) do
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", tab, "TOPLEFT", l, 0)
        t:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -r, 0)
    end
    if d.underline then
        d.underline:ClearAllPoints()
        d.underline:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", l, 0)
        d.underline:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -r, 0)
    end
    if d.label then
        d.label:ClearAllPoints()
        d.label:SetPoint("CENTER", tab, "CENTER", (l - r) / 2, 0)
    end
    tab:SetHitRectInsets(l, r, 0, 0)
end
local function TrimSet(set)
    local shown, trimL, trimR = {}, {}, {}
    for _, t in ipairs(set) do
        trimL[t], trimR[t] = 0, 0
        if t:IsVisible() and t:GetLeft() then shown[#shown + 1] = t end
    end
    table.sort(shown, function(a, b) return a:GetLeft() < b:GetLeft() end)
    for i = 1, #shown - 1 do
        local a, b = shown[i], shown[i + 1]
        local o = a:GetRight() - b:GetLeft()
        if o > 0 and o < a:GetWidth() and math.abs(a:GetBottom() - b:GetBottom()) < 2 then
            local half = math.floor(o / 2)
            trimR[a], trimL[b] = half, o - half
        end
    end
    for _, t in ipairs(set) do TrimTab(t, trimL[t], trimR[t]) end
end

local function Tabs(prefix)
    HookTabTemplates()
    if type(prefix) == "table" then
        for _, p in ipairs(prefix) do Tabs(p) end
        return
    end
    local set = {}  -- 3.3.5a: this prefix's tabs, trimmed together (TrimSet)
    for i = 1, 8 do
        local tab = _G[prefix .. i]
        if not tab then break end
        set[#set + 1] = tab
        local d = GetFFD(tab)
        -- The active tab gets a lighter block (the retail pack's look; the
        -- house underline alone hardly shows on these short tabs).
        -- (the tab's block lives in the engine's frame data, not this file's)
        d.paintSel = d.paintSel or function(sel)
            local wd = WSkin.GetFFD(tab)
            wd.painted = sel and true or false
            if wd.bg then
                if sel then wd.bg:SetTexture(0.16, 0.16, 0.16, 1)
                else wd.bg:SetTexture(0.068, 0.056, 0.052, 1) end
            end
        end
        WSkin.Tab(tab, { paintSelection = d.paintSel })
        if not d.done then
            d.done = true
            local label = tab.GetFontString and tab:GetFontString()
            if label then label:SetAlpha(0) end
            tab:HookScript("OnEnable", TabState)
            tab:HookScript("OnDisable", TabState)
            -- 3.3.5a: re-trim the set after a layout change, once a frame
            -- later (positions settle with the layout pass)
            local retrim = WSkin.Debounce(function() TrimSet(set) end)
            tab:HookScript("OnShow", retrim)
            tab:HookScript("OnHide", retrim)
            tab:HookScript("OnSizeChanged", retrim)
            hooksecurefunc(tab, "SetPoint", retrim)
        end
        TabState(tab)
    end
    TrimSet(set) -- 3.3.5a
end

local function SkinFrame(key, spec)
    local f = _G[spec[1]]
    if not f then return end
    local d = GetFFD(f)
    if not d.shell then
        d.shell = true
        WSkin.Shell(key, f, { area = spec[2] })
    end
    Sweep(f, 0, spec)
    if spec.tabs then Tabs(spec.tabs) end
    if spec.after then spec.after(f) end
    if spec.title then
        for _, n in ipairs(spec.title) do
            local fs = _G[n]
            if fs then WSkin.Font(fs); WSkin.White(fs) end
        end
    end
end

for _, entry in ipairs(WINDOWS) do
    local key = entry.key
    local apply = WSkin.WindowCallback(key, function()
        for _, spec in ipairs(entry.frames) do SkinFrame(key, spec) end
    end)
    -- skinned on first show (perf), except load-on-demand ones (their addon
    -- loading is the trigger already) and the spell book (secure)
    local names
    if not entry.addon and key ~= "playerspells" then
        names = {}
        for _, spec in ipairs(entry.frames) do names[#names + 1] = spec[1] end
    end
    WSkin.RegisterWindow({
        key = key,
        frames = names,
        addons = entry.addon and { [entry.addon] = true } or nil,
        apply = function()
            apply()
            local again = WSkin.Debounce(apply)
            for _, spec in ipairs(entry.frames) do
                local f = _G[spec[1]]
                if f then WSkin.HookShow(f, again) end
            end
        end,
    })
end

-------------------------------------------------------------------------------
--  Micro menu and bag bar (the retail packs' flat look, on the 3.3.5 buttons
--  EllesmereUIActionBars docks in EABMicroBar / EABBagBar). Sizes and places
--  stay Blizzard's; plain buttons on this client (no secure template).
--
--  Micro buttons are 28x58 with the art in the lower 40 px (their hit rect
--  skips the top 18): a flat box frames x 3..25, y 26..55, 3 px apart with
--  Blizzard's -3 overlap; the glyph is the art's lower half (ElvUI-WotLK's
--  crop). The character and PvP buttons draw a portrait and a faction icon
--  over a bevel ring: the ring goes, both stay where Blizzard puts them.
-------------------------------------------------------------------------------
-- 2026-12-09: replaced by the retail art below (the user: retail and WoW
-- Forever show Blizzard's modern micro menu and bag bar even with the classic
-- look). The flat boxes, again for Window Look EllesmereUI (the retail art is Modern's):
local Theme = WSkin.Theme
local MICRO = { "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton",
    "AchievementMicroButton", "QuestLogMicroButton", "SocialsMicroButton",
    "PVPMicroButton", "LFDMicroButton", "MainMenuMicroButton", "HelpMicroButton" }
local RINGED = { CharacterMicroButton = true, PVPMicroButton = true }
local GLYPH = { 0.17, 0.87, 0.5, 0.908 }

-- A flat box under the button's art: dark fill and the house border.
local function Box(btn, l, t, r, b)
    local d = WSkin.GetFFD(btn)
    if d.box then return d.box end
    local box = CreateFrame("Frame", nil, btn)
    box:SetPoint("TOPLEFT", btn, "TOPLEFT", l, -t)
    box:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -r, b)
    box:SetFrameLevel(btn:GetFrameLevel())
    local bg = btn:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetTexture(Theme.bgR, Theme.bgG, Theme.bgB, 0.75)
    bg:SetAllPoints(box)
    WSkin.AddBorder(box)
    d.box = box
    -- the hover glow: a flat white wash over the box
    local hl = btn:GetHighlightTexture()
    if hl then
        hl:SetTexture(1, 1, 1, 0.1)
        hl:SetTexCoord(0, 1, 0, 1)
        hl:ClearAllPoints()
        hl:SetAllPoints(box)
    end
    return box
end

local function Glyph(tex, box)
    if not tex then return end
    tex:SetTexCoord(GLYPH[1], GLYPH[2], GLYPH[3], GLYPH[4])
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", box, "TOPLEFT", 2, -2)
    tex:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -2, 2)
end

local function SkinMicroFlat()
    for _, name in ipairs(MICRO) do
        local btn = _G[name]
        if btn then
            local box = Box(btn, 3, 26, 3, 3)
            if RINGED[name] then
                local n, p = btn:GetNormalTexture(), btn:GetPushedTexture()
                if n then n:SetAlpha(0) end
                if p then p:SetAlpha(0) end
            else
                Glyph(btn:GetNormalTexture(), box)
                Glyph(btn:GetPushedTexture(), box)
                Glyph(btn:GetDisabledTexture(), box)
            end
        end
    end
end

-- Bag slots: item buttons whose slot ring (the normal texture) goes; the icon
-- is squared with a 1px edge on a dark fill. The keyring's key glyph is its
-- normal texture: it gets a box like a micro button.
local BAGS = { "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot",
    "CharacterBag2Slot", "CharacterBag3Slot" }
local function SkinBagsFlat()
    for _, name in ipairs(BAGS) do
        local btn = _G[name]
        local icon = _G[name .. "IconTexture"]
        if btn and icon then
            local n = btn:GetNormalTexture()
            if n then n:SetAlpha(0) end
            local d = WSkin.GetFFD(btn)
            if not d.fill then
                local fill = btn:CreateTexture(nil, "BACKGROUND", nil, -8)
                fill:SetTexture(Theme.bgR, Theme.bgG, Theme.bgB, 0.75)
                fill:SetAllPoints(icon)
                d.fill = fill
            end
            SquareIcon(icon)
        end
    end
    local key = _G.KeyRingButton
    if key then
        local box = Box(key, 0, 0, 0, 0)
        for _, t in ipairs({ key:GetNormalTexture(), key:GetPushedTexture() }) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
            t:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
        end
    end
end


-------------------------------------------------------------------------------
--  Retail art (DragonUI's 3.3.5 exports of retail's UIMicroMenu2x and
--  BagSlots2x sheets, MIT: EllesmereUI\media\retail335\LICENSE-DragonUI.txt;
--  coordinates from DragonUI's micromenu.lua / utils\atlas.lua).
--
--  Micro buttons become 32x40 (retail's size) with the whole rect hit; the
--  -3 chaining stays Blizzard's, so they sit 29 apart. Each draws the sheet's
--  dark slot under its icon in four states. The character button keeps
--  Blizzard's portrait, the PvP button gets the retail faction crest (its
--  3.3.5 crest is hidden). Bags: the round retail backpack (50), four 28 px
--  slots in rings, the keyring as a ringed key. The docks of
--  EllesmereUIActionBars grow to fit.
-------------------------------------------------------------------------------
local R335 = "Interface\\AddOns\\EllesmereUI\\media\\retail335\\"
local MICRO_SHEET = R335 .. "uimicromenu2x"
-- local MICRO = { "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton",
--     "AchievementMicroButton", "QuestLogMicroButton", "SocialsMicroButton",
--     "PVPMicroButton", "LFDMicroButton", "MainMenuMicroButton", "HelpMicroButton" }
-- retail's Collections button (EUI_Collections335.lua) after the dungeon finder
local MICRO = { "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton",
    "AchievementMicroButton", "QuestLogMicroButton", "SocialsMicroButton",
    "PVPMicroButton", "LFDMicroButton", "EUICollectionsMicroButton", "MainMenuMicroButton",
    "HelpMicroButton" }
-- Up, Down, Mouseover, Disabled cells (left, right, top, bottom of 1024x512).
local MICRO_ART = {
    SpellbookMicroButton = {
        { 0.516602, 0.579102, 0.00195312, 0.162109 }, { 0.452148, 0.514648, 0.658203, 0.818359 },
        { 0.452148, 0.514648, 0.822266, 0.982422 }, { 0.452148, 0.514648, 0.494141, 0.654297 } },
    TalentMicroButton = {
        { 0.452148, 0.514648, 0.330078, 0.490234 }, { 0.452148, 0.514648, 0.00195312, 0.162109 },
        { 0.452148, 0.514648, 0.166016, 0.326172 }, { 0.387695, 0.450195, 0.822266, 0.982422 } },
    AchievementMicroButton = {
        { 0.000976562, 0.0634766, 0.494141, 0.654297 }, { 0.000976562, 0.0634766, 0.166016, 0.326172 },
        { 0.000976562, 0.0634766, 0.330078, 0.490234 }, { 0.000976562, 0.0634766, 0.00195312, 0.162109 } },
    QuestLogMicroButton = {
        { 0.387695, 0.450195, 0.00195312, 0.162109 }, { 0.323242, 0.385742, 0.658203, 0.818359 },
        { 0.323242, 0.385742, 0.822266, 0.982422 }, { 0.323242, 0.385742, 0.494141, 0.654297 } },
    SocialsMicroButton = {
        { 0.258789, 0.321289, 0.822266, 0.982422 }, { 0.194336, 0.256836, 0.822266, 0.982422 },
        { 0.258789, 0.321289, 0.658203, 0.818359 }, { 0.194336, 0.256836, 0.658203, 0.818359 } },
    LFDMicroButton = {
        { 0.194336, 0.256836, 0.494141, 0.654297 }, { 0.194336, 0.256836, 0.166016, 0.326172 },
        { 0.194336, 0.256836, 0.330078, 0.490234 }, { 0.194336, 0.256836, 0.00195312, 0.162109 } },
    -- the game menu wears retail's "W" (its Shop cell), help the red "?"
    -- (its GameMenu cell), as DragonUI maps them
    MainMenuMicroButton = {
        { 0.387695, 0.450195, 0.658203, 0.818359 }, { 0.387695, 0.450195, 0.494141, 0.654297 },
        { 0.387695, 0.450195, 0.330078, 0.490234 }, { 0.387695, 0.450195, 0.166016, 0.326172 } },
    EUICollectionsMicroButton = {
        { 0.129883, 0.192383, 0.166016, 0.326172 }, { 0.0654297, 0.12793, 0.822266, 0.982422 },
        { 0.129883, 0.192383, 0.00195312, 0.162109 }, { 0.0654297, 0.12793, 0.658203, 0.818359 } },
    HelpMicroButton = {
        { 0.129883, 0.192383, 0.822266, 0.982422 }, { 0.129883, 0.192383, 0.494141, 0.654297 },
        { 0.129883, 0.192383, 0.658203, 0.818359 }, { 0.129883, 0.192383, 0.330078, 0.490234 } },
}
local MICRO_SLOT = { 0.0654297, 0.12793, 0.330078, 0.490234 }
local MICRO_W, MICRO_H, MICRO_PITCH = 32, 40, 29

local function Cell(tex, path, c)
    if not tex then return end
    tex:SetTexture(path)
    tex:SetTexCoord(c[1], c[2], c[3], c[4])
    tex:ClearAllPoints()
    tex:SetAllPoints()
    tex:SetAlpha(1)
end

-- The dark slot under every button and a flat hover wash for the two that
-- draw no icon of the sheet.
local function MicroSlot(btn)
    local d = WSkin.GetFFD(btn)
    if not d.slot then
        local slot = btn:CreateTexture(nil, "BACKGROUND", nil, -8)
        slot:SetTexture(MICRO_SHEET)
        slot:SetTexCoord(MICRO_SLOT[1], MICRO_SLOT[2], MICRO_SLOT[3], MICRO_SLOT[4])
        slot:SetPoint("CENTER", btn, "CENTER", -1, 1)
        slot:SetSize(MICRO_W, MICRO_H + 1)
        d.slot = slot
    end
    return d
end

local function PlainFaces(btn)
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }) do
        local t = btn[get](btn)
        if t then t:SetAlpha(0) end
    end
    local hl = btn:GetHighlightTexture()
    if hl then
        hl:SetTexture(1, 1, 1, 0.12)
        hl:SetTexCoord(0, 1, 0, 1)
        hl:ClearAllPoints()
        hl:SetPoint("TOPLEFT", 4, -4)
        hl:SetPoint("BOTTOMRIGHT", -4, 4)
    end
end

local pvpHooked
local function SkinMicro()
    for _, name in ipairs(MICRO) do
        local btn = _G[name]
        if btn then
            btn:SetSize(MICRO_W, MICRO_H)
            btn:SetHitRectInsets(0, 0, 0, 0)
            local d = MicroSlot(btn)
            local art = MICRO_ART[name]
            if art then
                Cell(btn:GetNormalTexture(), MICRO_SHEET, art[1])
                Cell(btn:GetPushedTexture(), MICRO_SHEET, art[2])
                Cell(btn:GetHighlightTexture(), MICRO_SHEET, art[3])
                Cell(btn:GetDisabledTexture(), MICRO_SHEET, art[4])
                local hl = btn:GetHighlightTexture()
                if hl then hl:SetBlendMode("BLEND") end
            elseif name == "CharacterMicroButton" then
                PlainFaces(btn)
                local p = _G.MicroButtonPortrait
                if p then
                    p:ClearAllPoints()
                    p:SetPoint("CENTER", btn, "CENTER", 0, -0.5)
                    p:SetSize(18, 24)
                end
            elseif name == "PVPMicroButton" then
                PlainFaces(btn)
                if not d.crest then
                    local crest = btn:CreateTexture(nil, "ARTWORK")
                    crest:SetTexture(R335 .. "micropvp")
                    crest:SetAllPoints()
                    d.crest = crest
                end
                if UnitFactionGroup("player") == "Alliance" then
                    d.crest:SetTexCoord(0, 118 / 256, 0, 151 / 256)
                else
                    d.crest:SetTexCoord(118 / 256, 236 / 256, 0, 151 / 256)
                end
                local t = _G.PVPMicroButtonTexture
                if t then t:SetAlpha(0) end
                if not pvpHooked then
                    pvpHooked = true
                    -- Blizzard brings its crest back to 0.5 / 1 on push and
                    -- release: ours dims instead.
                    local function Crest(alpha)
                        return function()
                            if _G.PVPMicroButtonTexture then _G.PVPMicroButtonTexture:SetAlpha(0) end
                            if d.crest then d.crest:SetAlpha(alpha) end
                        end
                    end
                    if type(PVPMicroButton_SetPushed) == "function" then
                        hooksecurefunc("PVPMicroButton_SetPushed", Crest(0.6))
                        hooksecurefunc("PVPMicroButton_SetNormal", Crest(1))
                    end
                end
            end
        end
    end
    -- the latency bar rides the game menu button's top in Blizzard's layout:
    -- at its foot here, as on retail
    local perf = _G.MainMenuBarPerformanceBar
    if perf and _G.MainMenuMicroButton then
        local function Foot()
            perf:ClearAllPoints()
            perf:SetPoint("BOTTOM", _G.MainMenuMicroButton, "BOTTOM", 0, 2)
        end
        Foot()
        local d = WSkin.GetFFD(perf)
        if not d.foot then
            d.foot = true
            if type(MainMenuMicroButton_SetPushed) == "function" then
                hooksecurefunc("MainMenuMicroButton_SetPushed", Foot)
                hooksecurefunc("MainMenuMicroButton_SetNormal", Foot)
            end
        end
    end
    local dock = _G.EABMicroBar
    if dock then dock:SetSize(MICRO_W + (#MICRO - 1) * MICRO_PITCH, MICRO_H) end
end

-- Bags (bagslots2x is 512x128, bagslots2key 128x128).
local BAG_SHEET, KEY_SHEET = R335 .. "bagslots2x", R335 .. "bagslots2key"
local BAG_MAIN      = { 1 / 512, 97 / 512, 1 / 128, 97 / 128 }
local BAG_MAIN_HL   = { 99 / 512, 195 / 512, 1 / 128, 97 / 128 }
local BAG_RING      = { 295 / 512, 356 / 512, 1 / 128, 62 / 128 }
local BAG_EMPTY     = { 295 / 512, 356 / 512, 64 / 128, 125 / 128 }
local BAG_RING_HL   = { 358 / 512, 419 / 512, 1 / 128, 62 / 128 }
local KEY_FACE      = { 3 / 128, 63 / 128, 64 / 128, 125 / 128 }
local SLOTS = { "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot", "CharacterBag3Slot" }

local function Glow(btn, getter, path, c, size)
    local t = btn[getter] and btn[getter](btn)
    if not t then return end
    t:SetTexture(path)
    t:SetTexCoord(c[1], c[2], c[3], c[4])
    t:SetBlendMode("ADD")
    t:ClearAllPoints()
    if size then
        t:SetPoint("CENTER")
        t:SetSize(size, size)
    else
        t:SetAllPoints()
    end
end

-- The checked state (Blizzard sets it while a bag's container is open, and
-- EllesmereUIBags opens them all) drew the gold ring for good: hover only.
local function NoChecked(btn)
    local t = btn.GetCheckedTexture and btn:GetCheckedTexture()
    if t then t:SetAlpha(0) end
end

local function SkinBags()
    local pack = _G.MainMenuBarBackpackButton
    if pack then
        pack:SetSize(50, 50)
        local n = pack:GetNormalTexture()
        if n then n:SetAlpha(0) end
        local icon = _G.MainMenuBarBackpackButtonIconTexture
        if icon then
            Cell(icon, BAG_SHEET, BAG_MAIN)
        end
        Glow(pack, "GetHighlightTexture", BAG_SHEET, BAG_MAIN_HL)
        -- Glow(pack, "GetCheckedTexture", BAG_SHEET, BAG_MAIN_HL)
        NoChecked(pack)
        local count = _G.MainMenuBarBackpackButtonCount
        if count then
            count:ClearAllPoints()
            count:SetPoint("CENTER", pack, "BOTTOM", 0, 14)
        end
    end
    for i, name in ipairs(SLOTS) do
        local slot = _G[name]
        if slot then
            slot:SetSize(28, 28)
            local n = slot:GetNormalTexture()
            if n then n:SetAlpha(0) end
            local d = WSkin.GetFFD(slot)
            if not d.ring then
                d.well = slot:CreateTexture(nil, "BACKGROUND", nil, -8)
                d.well:SetTexture(BAG_SHEET)
                d.well:SetTexCoord(BAG_EMPTY[1], BAG_EMPTY[2], BAG_EMPTY[3], BAG_EMPTY[4])
                d.well:SetPoint("CENTER")
                d.well:SetSize(34, 34)
                d.ring = slot:CreateTexture(nil, "OVERLAY")
                d.ring:SetTexture(BAG_SHEET)
                d.ring:SetTexCoord(BAG_RING[1], BAG_RING[2], BAG_RING[3], BAG_RING[4])
                d.ring:SetPoint("CENTER")
                d.ring:SetSize(34, 34)
            end
            local icon = _G[name .. "IconTexture"]
            if icon then
                icon:ClearAllPoints()
                icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 2, -2)
                icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -2, 2)
                icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
            Glow(slot, "GetHighlightTexture", BAG_SHEET, BAG_RING_HL, 40)
            -- Glow(slot, "GetCheckedTexture", BAG_SHEET, BAG_RING_HL, 40)
            NoChecked(slot)
            slot:ClearAllPoints()
            if i == 1 then
                slot:SetPoint("RIGHT", pack, "LEFT", -14, -2)
            else
                slot:SetPoint("RIGHT", _G[SLOTS[i - 1]], "LEFT", -6, 0)
            end
        end
    end
    local key = _G.KeyRingButton
    if key then
        key:SetSize(34, 34)
        Cell(key:GetNormalTexture(), KEY_SHEET, KEY_FACE)
        Cell(key:GetPushedTexture(), KEY_SHEET, KEY_FACE)
        Glow(key, "GetHighlightTexture", BAG_SHEET, BAG_RING_HL, 40)
        -- Glow(key, "GetCheckedTexture", BAG_SHEET, BAG_RING_HL, 40)
        NoChecked(key)
        key:ClearAllPoints()
        key:SetPoint("RIGHT", _G.CharacterBag3Slot, "LEFT", -4, 0)
    end
    -- Retail's fold arrow in the gap left of the backpack: folds the four
    -- slots and the keyring away (alpha and mouse only: Blizzard shows the
    -- keyring itself). Points left while folded, right while open (the same
    -- cell mirrored); the state survives reloads.
    if pack then
        local pd = WSkin.GetFFD(pack)
        local fold = pd.fold
        if not fold then
            fold = CreateFrame("Button", nil, pack)
            fold:SetSize(12, 18)
            fold:SetPoint("RIGHT", pack, "LEFT", 0, -2)
            local tex = fold:CreateTexture(nil, "ARTWORK")
            tex:SetTexture(BAG_SHEET)
            tex:SetAllPoints()
            local hl = fold:CreateTexture(nil, "HIGHLIGHT")
            hl:SetTexture(BAG_SHEET)
            hl:SetAllPoints()
            hl:SetBlendMode("ADD")
            hl:SetAlpha(0.5)
            function fold.Paint()
                local folded = EllesmereUIDB and EllesmereUIDB.bagsFolded335
                local l, r = 484 / 512, 504 / 512
                if not folded then l, r = r, l end
                tex:SetTexCoord(l, r, 1 / 128, 33 / 128)
                hl:SetTexCoord(l, r, 1 / 128, 33 / 128)
                for _, n in ipairs({ "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot",
                                     "CharacterBag3Slot", "KeyRingButton" }) do
                    local b = _G[n]
                    if b then
                        b:SetAlpha(folded and 0 or 1)
                        b:EnableMouse(not folded)
                    end
                end
            end
            fold:SetScript("OnClick", function()
                if EllesmereUIDB then EllesmereUIDB.bagsFolded335 = not EllesmereUIDB.bagsFolded335 or nil end
                fold.Paint()
            end)
            pd.fold = fold
        end
        fold.Paint()
    end
    -- backpack 50 + 14 + four 28 slots 6 apart
    local dock = _G.EABBagBar
    if dock then dock:SetSize(50 + 14 + 4 * 28 + 3 * 6, 50) end
end

-- WSkin.RegisterWindow({ key = "micromenu", apply = WSkin.WindowCallback("micromenu", SkinMicro) })
-- WSkin.RegisterWindow({ key = "bagbar", apply = WSkin.WindowCallback("bagbar", SkinBags) })
local modern = EllesmereUI.ModernWindows()
WSkin.RegisterWindow({ key = "micromenu", apply = WSkin.WindowCallback("micromenu", modern and SkinMicro or SkinMicroFlat) })
WSkin.RegisterWindow({ key = "bagbar", apply = WSkin.WindowCallback("bagbar", modern and SkinBags or SkinBagsFlat) })
end  -- 3.3.5 window packs
