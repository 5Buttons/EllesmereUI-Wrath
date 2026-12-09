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
        { "GossipFrame", { 11, 12, 32, 62 }, title = { "GossipFrameNpcNameText" } } } },
    { key = "quest", frames = {
        { "QuestFrame", { 11, 12, 32, 62 }, title = { "QuestFrameNpcNameText" } },
        { "QuestLogFrame", { 11, 12, 1, 11 }, title = { "QuestLogTitleText" } } } },
    { key = "itemtext", frames = {
        { "ItemTextFrame", STD, title = { "ItemTextTitleText" } } } },
    { key = "dressup", frames = {
        { "DressUpFrame", STD, title = { "DressUpFrameTitleText" } } } },
    { key = "stable", frames = {
        { "PetStableFrame", STD, title = { "PetStableTitleLabel" } } } },
    { key = "playerspells", frames = {
        { "SpellBookFrame", STD, tabs = "SpellBookFrameTabButton", title = { "SpellBookTitleText" } } } },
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
    { key = "auctionhouse", addon = "Blizzard_AuctionUI", frames = {
        { "AuctionFrame", { 11, 0, 0, 23 }, tabs = "AuctionFrameTab" } } },
    { key = "achievements", addon = "Blizzard_AchievementUI", frames = {
        { "AchievementFrame", { 4, -34, 4, 4 }, tabs = "AchievementFrameTab",
          title = { "AchievementFrameHeaderTitle", "AchievementFrameHeaderPoints" },
          art = ACHIEVEMENT_ART, backdrops = true, icons = true } } },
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
    if not frame:GetBackdrop() then return end
    frame:SetBackdrop(nil)
    if depth == 0 then return end
    local d = GetFFD(frame)
    if d.plate then return end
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
local function ScrollBar(sb)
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
            if p and p:find("scrollbar", 1, true) then ScrollBar(c); walk = false end
        elseif kind == "EditBox" and IsInputBox(c) then
            WSkin.EditBox(c)
        end
        if walk and kind then Sweep(c, depth + 1, spec) end
    end
end

-- 3.3.5 tabs are disabled while selected (PanelTemplates_SelectTab and the
-- spell book's own tabs alike).
local function TabState(tab)
    WSkin.SetTabSelection(tab, not tab:IsEnabled())
end
local function Tabs(prefix)
    for i = 1, 8 do
        local tab = _G[prefix .. i]
        if not tab then break end
        local d = GetFFD(tab)
        WSkin.Tab(tab)
        if not d.done then
            d.done = true
            local label = tab.GetFontString and tab:GetFontString()
            if label then label:SetAlpha(0) end
            tab:HookScript("OnEnable", TabState)
            tab:HookScript("OnDisable", TabState)
        end
        TabState(tab)
    end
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
    WSkin.RegisterWindow({
        key = key,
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
end  -- 3.3.5 window packs
