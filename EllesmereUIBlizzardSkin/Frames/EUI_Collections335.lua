if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_Collections335.lua
--
--  Mounts & Pets: retail's collections journal on 3.3.5a's Companions API
--  (wish 2026-12-09). Its own window instead of the companion and mount
--  pages of the character window's Pets tab:
--    * list on the left: search, favourites first, the active one marked;
--      click selects, double-click summons, right-click (un)favours, drag
--      puts it on an action bar, shift-click links it;
--    * preview on the right: the creature, turned by dragging; Summon /
--      Dismiss under it; Random Favourite (all of them when none is a
--      favourite);
--    * Mounts / Pets tabs at the bottom.
--  Opened by a Collections micro button (retail's, after the dungeon finder),
--  a key binding and /mounts, /pets.
--
--  The Pets tab of the character window goes; a class with a combat pet
--  keeps it (as "Pet") with the pet's page only.
--
--  3.3.5: CallCompanion / DismissCompanion / PickupCompanion are plain calls
--  (decomp: CallCompanion casts the spell, nothing protected), the API index
--  renumbers on learn / unlearn, so entries carry the index they were read
--  with and the list is read again on COMPANION_LEARNED / _UNLEARNED.
--  Structure after DragonUI's modules/collections (MIT); code and look ours.
--  Part of the Character Sheet card (key "charsheet").
-------------------------------------------------------------------------------
local ADDON_NAME, ns = ...

local WSkin = ns.WSkin
if not (WSkin and WSkin.RegisterWindow) then return end
if not EllesmereUI.ModernWindows() then return end -- Window Look EllesmereUI: Blizzard's 3.3.5 window, flat skin
local Theme = WSkin.Theme

local CO = {}
ns.Collections335 = CO

local FLAT = "Interface\\Buttons\\WHITE8X8"
local R335 = "Interface\\AddOns\\EllesmereUI\\media\\retail335\\"
local W, H = 700, 480
local LIST_W, ROW_H, ROWS = 286, 40, 9
local TOP = 44

local KINDS = { "MOUNT", "CRITTER" }
local TITLES = { MOUNT = MOUNTS or "Mounts", CRITTER = PETS or "Pets" }

-- The frame is built at load (the window list skins it at login), before
-- the theme's font is known: strings start on a client font and take the
-- house font on the window's first show (Style below).
local texts = {}
local function Text(parent, size, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(GameFontHighlight)
    texts[fs] = size or 12
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.8)
    fs:SetTextColor(r or 1, g or 1, b or 1)
    return fs
end

local function Tex(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetTexture(FLAT)
    t:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
    return t
end

--------------------------------------------------------------------------------
--  Data
--------------------------------------------------------------------------------
local function CharKey()
    return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

-- favourites per character (EllesmereUIDB is the account's)
local function Favs(kind)
    local db = EllesmereUIDB
    if not db then return {} end
    db.collections335 = db.collections335 or {}
    local c = db.collections335[CharKey()] or {}
    db.collections335[CharKey()] = c
    c[kind] = c[kind] or {}
    return c[kind]
end

function CO.IsFavorite(kind, creatureID)
    return creatureID and Favs(kind)[creatureID] and true or false
end

function CO.ToggleFavorite(kind, creatureID)
    if not creatureID then return end
    local f = Favs(kind)
    f[creatureID] = (not f[creatureID]) or nil
end

local lists = { MOUNT = {}, CRITTER = {} }

-- Read fresh on each refresh: the index renumbers, "active" changes.
function CO.List(kind)
    local list = lists[kind]
    wipe(list)
    for i = 1, GetNumCompanions(kind) or 0 do
        local creatureID, name, spellID, icon, active = GetCompanionInfo(kind, i)
        if creatureID then
            list[#list + 1] = { index = i, creatureID = creatureID, name = name or UNKNOWN,
                spellID = spellID, icon = icon, active = active and true or false,
                fav = CO.IsFavorite(kind, creatureID) }
        end
    end
    table.sort(list, function(a, b)
        if a.fav ~= b.fav then return a.fav end
        return a.name < b.name
    end)
    return list
end

function CO.Summon(kind, e)
    if not (e and e.index) then return end
    if e.active then DismissCompanion(kind) else CallCompanion(kind, e.index) end
end

function CO.SummonRandom(kind)
    local all, favs = CO.List(kind), {}
    for _, e in ipairs(all) do if e.fav then favs[#favs + 1] = e end end
    local pool = #favs > 0 and favs or all
    if #pool == 0 then return end
    local e = pool[math.random(#pool)]
    CallCompanion(kind, e.index)
end

--------------------------------------------------------------------------------
--  Window
--------------------------------------------------------------------------------
local f = CreateFrame("Frame", "EUICollectionsFrame", UIParent)
f:SetSize(W, H)
f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
f:SetToplevel(true)
f:EnableMouse(true)
f:SetMovable(true)
f:SetClampedToScreen(true)
f:Hide()
UIPanelWindows["EUICollectionsFrame"] = { area = "left", pushable = 1, whileDead = 1 }

local title = Text(f, 13)
title:SetPoint("TOP", f, "TOP", 0, -10)
f.title = title
_G.EUICollectionsFrameTitleText = title

local close = CreateFrame("Button", "EUICollectionsFrameCloseButton", f, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 2, 2)

-- drag the window by its title strip
local grip = CreateFrame("Frame", nil, f)
grip:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
grip:SetPoint("TOPRIGHT", f, "TOPRIGHT", -30, 0)
grip:SetHeight(30)
grip:EnableMouse(true)
grip:RegisterForDrag("LeftButton")
grip:SetScript("OnDragStart", function() f:StartMoving() end)
grip:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)

-- local state = { kind = "MOUNT", selected = {}, filter = "" }
-- move: "ALL", "GROUND", "FLYING" (mounts only; EUI_MountSpeeds335.lua)
local state = { kind = "MOUNT", selected = {}, filter = "", move = "ALL" }

-- Ground: runs but cannot fly; Flying: has a flying speed. Scaling mounts
-- (Invincible, the Headless Horseman's) are not in the table and fit both.
local function MoveFits(e)
    if state.kind ~= "MOUNT" or state.move == "ALL" then return true end
    local sp = ns.MountSpeeds and e.spellID and ns.MountSpeeds[e.spellID]
    if not sp then return true end
    if state.move == "FLYING" then return sp[2] > 0 end
    return sp[2] == 0
end
local Refresh

-- Left: search, count, list ---------------------------------------------------
local search = CreateFrame("EditBox", "EUICollectionsFrameSearch", f)
-- search:SetSize(LIST_W - 70, 22)
search:SetSize(LIST_W - 70 - 62, 22)   -- room for the move filter
search:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -TOP + 6)
search:SetAutoFocus(false)
search:SetFontObject(ChatFontNormal)
search:SetTextInsets(6, 6, 0, 0)
WSkin.EditBox(search)
local hint = Text(search, 12, 0.5, 0.5, 0.5)
hint:SetPoint("LEFT", search, "LEFT", 6, 0)
hint:SetText(SEARCH or "Search")
search:SetScript("OnTextChanged", function(self)
    state.filter = (self:GetText() or ""):lower()
    hint:SetShown(state.filter == "" and not self:HasFocus())
    FauxScrollFrame_SetOffset(EUICollectionsFrameScroll, 0)
    EUICollectionsFrameScrollScrollBar:SetValue(0)
    Refresh()
end)
search:SetScript("OnEditFocusGained", function() hint:Hide() end)
search:SetScript("OnEditFocusLost", function(self) hint:SetShown((self:GetText() or "") == "") end)
search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

-- Move filter: one button cycling All -> Ground -> Flying (mounts tab only)
local MOVES = { "ALL", "GROUND", "FLYING" }
local MOVE_TEXT = { ALL = ALL or "All", GROUND = "Ground", FLYING = "Flying" }
local moveBtn = CreateFrame("Button", "EUICollectionsFrameMoveFilter", f, "UIPanelButtonTemplate")
moveBtn:SetSize(56, 22)
moveBtn:SetPoint("LEFT", search, "RIGHT", 6, 0)
moveBtn:SetText(MOVE_TEXT.ALL)
moveBtn:SetScript("OnClick", function(self)
    local nxt = 1
    for i, m in ipairs(MOVES) do if m == state.move then nxt = i % #MOVES + 1 end end
    state.move = MOVES[nxt]
    self:SetText(MOVE_TEXT[state.move])
    FauxScrollFrame_SetOffset(EUICollectionsFrameScroll, 0)
    EUICollectionsFrameScrollScrollBar:SetValue(0)
    Refresh()
end)

local count = Text(f, 11, 0.7, 0.7, 0.7)
-- count:SetPoint("LEFT", search, "RIGHT", 8, 0)
count:SetPoint("LEFT", moveBtn, "RIGHT", 8, 0)
count:SetPoint("RIGHT", f, "LEFT", 14 + LIST_W, 0)
count:SetJustifyH("RIGHT")

local listBox = CreateFrame("Frame", nil, f)
listBox:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -TOP - 22)
listBox:SetSize(LIST_W, ROWS * ROW_H + 4)
local listBg = Tex(listBox, "BACKGROUND", 0, 0, 0, 0.35)
listBg:SetAllPoints(listBox)

local scroll = CreateFrame("ScrollFrame", "EUICollectionsFrameScroll", f, "FauxScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", listBox, "TOPLEFT", 0, -2)
scroll:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -2, 2)
scroll:SetScript("OnVerticalScroll", function(self, offset)
    FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H, Refresh)
end)

local rows = {}
local shown = {}   -- the filtered list the rows show

local function RowTooltip(self)
    if not self.entry then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.entry.spellID then
        GameTooltip:SetHyperlink("spell:" .. self.entry.spellID)
    else
        GameTooltip:SetText(self.entry.name)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Double-click: " .. (self.entry.active and "dismiss" or "summon"), 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Right-click: favourite", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

for i = 1, ROWS do
    local r = CreateFrame("Button", "EUICollectionsFrameRow" .. i, listBox)
    r:SetHeight(ROW_H - 2)
    r:SetPoint("TOPLEFT", listBox, "TOPLEFT", 4, -2 - (i - 1) * ROW_H)
    r:SetPoint("RIGHT", listBox, "RIGHT", -24, 0)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:RegisterForDrag("LeftButton")
    r.plate = Tex(r, "BACKGROUND", 0.13, 0.13, 0.13, 0.9)
    r.plate:SetAllPoints(r)
    r.sel = Tex(r, "BORDER", 1, 1, 1, 0.10)
    r.sel:SetAllPoints(r)
    r.sel:Hide()
    r.activeBar = Tex(r, "ARTWORK", 0.047, 0.824, 0.616, 1)
    r.activeBar:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
    r.activeBar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
    r.activeBar:SetWidth(3)
    local hl = Tex(r, "HIGHLIGHT", 1, 1, 1, 0.06)
    hl:SetAllPoints(r)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(30, 30)
    r.icon:SetPoint("LEFT", r, "LEFT", 8, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    WSkin.BorderRegion(r, r.icon)
    r.name = Text(r, 12)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
    r.name:SetPoint("RIGHT", r, "RIGHT", -24, 0)
    r.name:SetJustifyH("LEFT")
    r.star = Text(r, 14, 1, 0.82, 0)
    r.star:SetPoint("RIGHT", r, "RIGHT", -6, 0)
    r:SetScript("OnClick", function(self, button)
        local e = self.entry
        if not e then return end
        if button == "RightButton" then
            CO.ToggleFavorite(state.kind, e.creatureID)
            Refresh()
            return
        end
        if IsModifiedClick("CHATLINK") and e.spellID then
            local link = GetSpellLink(e.spellID)
            if link then ChatEdit_InsertLink(link) end
            return
        end
        state.selected[state.kind] = e.creatureID
        Refresh()
    end)
    r:SetScript("OnDoubleClick", function(self)
        CO.Summon(state.kind, self.entry)
    end)
    r:SetScript("OnDragStart", function(self)
        if self.entry then PickupCompanion(state.kind, self.entry.index) end
    end)
    r:SetScript("OnEnter", RowTooltip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = r
end

-- Right: preview -------------------------------------------------------------
local view = CreateFrame("Frame", nil, f)
view:SetPoint("TOPLEFT", listBox, "TOPRIGHT", 12, TOP - 6 - 22 + 22)
view:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 12)
local viewBg = Tex(view, "BACKGROUND", 0, 0, 0, 0.35)
viewBg:SetAllPoints(view)

local name = Text(view, 18)
name:SetPoint("TOP", view, "TOP", 0, -12)

local model = CreateFrame("PlayerModel", "EUICollectionsFrameModel", view)
model:SetPoint("TOPLEFT", view, "TOPLEFT", 10, -40)
model:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -10, 50)
model.rotation = 0.6
local drag = CreateFrame("Frame", nil, model)
drag:Hide()
drag:SetScript("OnUpdate", function()
    local x = GetCursorPosition()
    local dx = x - (drag.lastX or x)
    drag.lastX = x
    if dx ~= 0 then
        model.rotation = model.rotation + dx * 0.012
        model:SetRotation(model.rotation)
    end
end)
model:EnableMouse(true)
model:SetScript("OnMouseDown", function(_, b)
    if b == "LeftButton" then drag.lastX = GetCursorPosition(); drag:Show() end
end)
model:SetScript("OnMouseUp", function() drag:Hide() end)
model:SetScript("OnHide", function() drag:Hide() end)
model:EnableMouseWheel(true)
model:SetScript("OnMouseWheel", function(self, delta)
    self.zoom = math.max(0, math.min(1.5, (self.zoom or 0) + delta * 0.1))
    self:SetPosition(self.zoom, 0, 0)
end)

local summon = CreateFrame("Button", "EUICollectionsFrameSummon", view, "UIPanelButtonTemplate")
summon:SetSize(140, 24)
summon:SetPoint("BOTTOM", view, "BOTTOM", 0, 14)
summon:SetScript("OnClick", function()
    CO.Summon(state.kind, CO.Selected())
end)

local random = CreateFrame("Button", "EUICollectionsFrameRandom", f, "UIPanelButtonTemplate")
random:SetSize(LIST_W, 24)
random:SetPoint("TOPLEFT", listBox, "BOTTOMLEFT", 0, -8)
random:SetScript("OnClick", function() CO.SummonRandom(state.kind) end)

-- Tabs ---------------------------------------------------------------------
for i, kind in ipairs(KINDS) do
    local tab = CreateFrame("Button", "EUICollectionsFrameTab" .. i, f, "CharacterFrameTabButtonTemplate")
    tab:SetID(i)
    tab:SetText(TITLES[kind])
    if i == 1 then
        tab:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 10, 2)
    else
        tab:SetPoint("LEFT", _G["EUICollectionsFrameTab" .. (i - 1)], "RIGHT", -15, 0)
    end
    tab:SetScript("OnClick", function(self)
        PanelTemplates_SetTab(f, self:GetID())
        state.kind = KINDS[self:GetID()]
        PlaySound("igCharacterInfoTab")
        search:SetText("")
        Refresh()
    end)
end
PanelTemplates_SetNumTabs(f, #KINDS)
PanelTemplates_SetTab(f, 1)

-- Update -------------------------------------------------------------------
function CO.Selected()
    local id = state.selected[state.kind]
    for _, e in ipairs(lists[state.kind]) do
        if e.creatureID == id then return e end
    end
end

local lastCreature
Refresh = function()
    if not f:IsShown() then return end
    local kind = state.kind
    local all = CO.List(kind)
    title:SetText(TITLES[kind])
    moveBtn:SetShown(kind == "MOUNT")
    wipe(shown)
    for _, e in ipairs(all) do
        -- if state.filter == "" or e.name:lower():find(state.filter, 1, true) then shown[#shown + 1] = e end
        if (state.filter == "" or e.name:lower():find(state.filter, 1, true)) and MoveFits(e) then
            shown[#shown + 1] = e
        end
    end
    count:SetText(#all .. " " .. TITLES[kind])

    -- the selection: kept while it exists, else the active one, else the first
    local sel = CO.Selected()
    if not sel then
        for _, e in ipairs(all) do if e.active then sel = e break end end
        sel = sel or all[1]
        state.selected[kind] = sel and sel.creatureID
    end

    FauxScrollFrame_Update(scroll, #shown, ROWS, ROW_H)
    local offset = FauxScrollFrame_GetOffset(scroll)
    for i, r in ipairs(rows) do
        local e = shown[offset + i]
        r.entry = e
        if e then
            r.icon:SetTexture(e.icon)
            r.name:SetText(e.name)
            r.star:SetText(e.fav and "*" or "")
            r.sel:SetShown(sel and e.creatureID == sel.creatureID)
            r.activeBar:SetShown(e.active)
            if e.active then r.name:SetTextColor(0.047, 0.824, 0.616) else r.name:SetTextColor(1, 1, 1) end
            r:Show()
        else
            r:Hide()
        end
    end

    if sel then
        name:SetText(sel.name)
        -- SetCreature restarts the idle animation: only on a change (or when
        -- the model came back from hidden, where it drops its content)
        if lastCreature ~= sel.creatureID then
            lastCreature = sel.creatureID
            model:SetCreature(sel.creatureID)
            model:SetRotation(model.rotation)
        end
        model:Show()
        summon:Enable()
        summon:SetText(sel.active and (kind == "MOUNT" and BINDING_NAME_DISMOUNT or "Dismiss")
            or (kind == "MOUNT" and MOUNT or SUMMON))
    else
        name:SetText(#all == 0 and ("No " .. TITLES[kind]:lower() .. " yet") or "")
        model:Hide()
        summon:Disable()
        summon:SetText(SUMMON)
    end
    random:SetText(kind == "MOUNT" and "Random Favourite Mount" or "Random Favourite Pet")
    random:SetEnabled(#all > 0)
end
CO.Refresh = Refresh

local styled
local function Style()
    if styled or not Theme.fontPath then return end
    styled = true
    for fs, size in pairs(texts) do fs:SetFont(Theme.fontPath, size, Theme.fontFlag or "") end
    WSkin.Font(search, 1, 1, 1, 12)
    -- the window sweep skips named addon frames: the controls by hand
    if ns.ScrollBar335 then ns.ScrollBar335(EUICollectionsFrameScrollScrollBar) end
    WSkin.Button(summon)
    WSkin.Button(random)
    WSkin.Button(moveBtn)
    WSkin.CloseButton(close)
end

f:SetScript("OnShow", function()
    Style()
    lastCreature = nil
    PlaySound("igCharacterInfoOpen")
    Refresh()
end)
f:SetScript("OnHide", function() PlaySound("igCharacterInfoClose") end)
f:RegisterEvent("COMPANION_UPDATE")
f:RegisterEvent("COMPANION_LEARNED")
f:RegisterEvent("COMPANION_UNLEARNED")
f:SetScript("OnEvent", function() Refresh() end)

function CO.Toggle(kind)
    if kind then
        local i = kind == "CRITTER" and 2 or 1
        if f:IsShown() and state.kind == kind then HideUIPanel(f) return end
        PanelTemplates_SetTab(f, i)
        state.kind = kind
        if f:IsShown() then Refresh() return end
        ShowUIPanel(f)
        return
    end
    if f:IsShown() then HideUIPanel(f) else ShowUIPanel(f) end
end

_G.EUI_ToggleCollections = CO.Toggle
_G.BINDING_HEADER_EUICOLLECTIONS = "EllesmereUI"
_G.BINDING_NAME_EUI_TOGGLE_COLLECTIONS = "Mounts & Pets"
SLASH_EUICOLLECTIONS1 = "/mounts"
SLASH_EUICOLLECTIONS2 = "/collections"
SlashCmdList.EUICOLLECTIONS = function() CO.Toggle("MOUNT") end
SLASH_EUIPETJOURNAL1 = "/pets"
SlashCmdList.EUIPETJOURNAL = function() CO.Toggle("CRITTER") end

--------------------------------------------------------------------------------
--  Micro button (retail's Collections cell of the micro sheet), after the
--  dungeon finder; the game menu button is chained to it.
--------------------------------------------------------------------------------
local SHEET = R335 .. "uimicromenu2x"
local CELLS = {
    { 0.129883, 0.192383, 0.166016, 0.326172 },     -- up
    { 0.0654297, 0.12793, 0.822266, 0.982422 },     -- down
    { 0.129883, 0.192383, 0.00195312, 0.162109 },   -- mouse-over
    { 0.0654297, 0.12793, 0.658203, 0.818359 },     -- disabled
}
local micro = CreateFrame("Button", "EUICollectionsMicroButton", _G.EABMicroBar or MainMenuBarArtFrame)
micro:SetSize(32, 40)
for i, set in ipairs({ "SetNormalTexture", "SetPushedTexture", "SetHighlightTexture", "SetDisabledTexture" }) do
    micro[set](micro, SHEET)
    local get = set:gsub("^Set", "Get")
    local t = micro[get](micro)
    local c = CELLS[i]
    t:SetTexCoord(c[1], c[2], c[3], c[4])
    t:ClearAllPoints()
    t:SetAllPoints(micro)
end
micro:SetScript("OnClick", function() CO.Toggle() end)
micro:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local text = "Mounts & Pets"
    local key = GetBindingKey("EUI_TOGGLE_COLLECTIONS")
    if key then text = text .. " " .. NORMAL_FONT_COLOR_CODE .. "(" .. key .. ")" .. FONT_COLOR_CODE_CLOSE end
    GameTooltip:SetText(text, 1, 1, 1)
    GameTooltip:AddLine("The mounts and pets you have collected.", NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g,
        NORMAL_FONT_COLOR.b, 1)
    GameTooltip:Show()
end)
micro:SetScript("OnLeave", function() GameTooltip:Hide() end)
-- pressed while the window is open, as Blizzard's buttons are
f:HookScript("OnShow", function() micro:SetButtonState("PUSHED", 1) end)
f:HookScript("OnHide", function() micro:SetButtonState("NORMAL") end)

local function Chain(inVehicle)
    local lfd, menu = _G.LFDMicroButton, _G.MainMenuMicroButton
    if not (lfd and menu) then return end
    if inVehicle then
        micro:Hide()
        menu:ClearAllPoints()
        menu:SetPoint("BOTTOMLEFT", lfd, "BOTTOMRIGHT", -3, 0)
        return
    end
    micro:SetParent(lfd:GetParent())
    micro:ClearAllPoints()
    micro:SetPoint("BOTTOMLEFT", lfd, "BOTTOMRIGHT", -3, 0)
    micro:Show()
    menu:ClearAllPoints()
    menu:SetPoint("BOTTOMLEFT", micro, "BOTTOMRIGHT", -3, 0)
end
Chain(false)
if type(VehicleMenuBar_MoveMicroButtons) == "function" then
    hooksecurefunc("VehicleMenuBar_MoveMicroButtons", function(skin) Chain(skin ~= nil) end)
end
CO.Chain = Chain

--------------------------------------------------------------------------------
--  The character window's Pets tab: gone, unless the class has a combat pet
--  (then "Pet", with the pet's page only: the companion and mount pages are
--  this window's).
--------------------------------------------------------------------------------
local function PetTab()
    local tab2, tab3 = _G.CharacterFrameTab2, _G.CharacterFrameTab3
    if not (tab2 and tab3) then return end
    if HasPetUI() then
        tab2:Show()
        tab3:ClearAllPoints()
        tab3:SetPoint("LEFT", tab2, "RIGHT", -16, 0)
        if PetPaperDollFrame then PetPaperDollFrame.hidden = false end
    else
        tab2:Hide()
        tab3:ClearAllPoints()
        tab3:SetPoint("LEFT", tab2, "LEFT", 0, 0)
        if PetPaperDollFrame then
            PetPaperDollFrame.hidden = true
            if PetPaperDollFrame:IsVisible() then ToggleCharacter("PaperDollFrame") end
        end
    end
end

local function PetSubTabs()
    if not PetPaperDollFrame then return end
    for i = 1, 3 do
        local t = _G["PetPaperDollFrameTab" .. i]
        if t then t:Hide() end
    end
    if PetPaperDollFrame:IsVisible() and HasPetUI()
        and PanelTemplates_GetSelectedTab(PetPaperDollFrame) ~= 1 then
        PetPaperDollFrame_SetTab(1)
    end
end

local function TakePetTab()
    if type(PetPaperDollFrame_UpdateIsAvailable) == "function" then
        hooksecurefunc("PetPaperDollFrame_UpdateIsAvailable", PetTab)
    end
    if type(PetPaperDollFrame_UpdateTabs) == "function" then
        hooksecurefunc("PetPaperDollFrame_UpdateTabs", PetSubTabs)
    end
    if _G.CharacterFrameTab2 then _G.CharacterFrameTab2:SetText(PET or "Pet") end
    PetTab()
    -- Blizzard still pulses the character button and the old tab when a
    -- companion is learned: ours pulses instead
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("COMPANION_LEARNED")
    ev:SetScript("OnEvent", function()
        if _G.CharacterMicroButton then SetButtonPulse(_G.CharacterMicroButton, 0, 1) end
        if _G.CharacterFrameTab2 then SetButtonPulse(_G.CharacterFrameTab2, 0, 1) end
        SetButtonPulse(micro, 60, 1)
    end)
end

CO.Frame = f
CO.State = state

WSkin.RegisterWindow({
    key = "charsheet",
    frames = { "CharacterFrame", "EUICollectionsFrame" },   -- on first open (perf)
    apply = WSkin.WindowCallback("charsheet", TakePetTab),
})
