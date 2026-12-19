if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_AddonManager335.lua
--
--  The AddOn list in game (PLAN 15f, wish 2026-12-09/10): retail has it in
--  the game menu, 3.3.5 only at the character select screen. An "AddOns"
--  button after Macros opens it:
--    * every addon with a checkbox, dependants folded under the addon they
--      need (+/-), title, version, why it does not load (red), on demand;
--    * search, "Load out of date AddOns" (CVar checkAddonVersion), the
--      addons' memory;
--    * Enable All / Disable All, Okay & Reload, Cancel. Cancel (and closing)
--      puts every checkbox back as it was when the window opened.
--
--  In game the 3.3.5 calls take no character: EnableAddOn / DisableAddOn
--  change the one playing, written out on the reload (decomp; the
--  character-taking forms are the login screen's). Native calls only, no
--  !!!ClassicAPI (Tsoukie's AddonList needs it for GetAddOnEnableState).
--  The two addons this window lives in stay on (their boxes disabled).
--  Structure after DragonUI's modules/addonmanager.lua (MIT); look ours.
--  Part of the Game Menu card (key "gamemenu").
-------------------------------------------------------------------------------
local ADDON_NAME, ns = ...

local WSkin = ns.WSkin
if not (WSkin and WSkin.RegisterWindow) then return end
local Theme = WSkin.Theme

local AM = {}
ns.AddonManager335 = AM

local FLAT = "Interface\\Buttons\\WHITE8X8"
local W, H = 620, 480
local ROW_H, ROWS = 22, 15
local LIST_TOP = 74
local PROTECTED = { EllesmereUI = true, EllesmereUIBlizzardSkin = true }

-- Strings are made at load, before the theme's font is known: they start
-- on a client font and take the house font on the first show.
local texts = {}
local function Text(parent, size, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(GameFontHighlight)
    fs:SetTextColor(r or 1, g or 1, b or 1)
    texts[fs] = size or 12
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
local tree, shown, collapsed, snapshot = {}, {}, {}, {}
local snapshotCVar, applied
local query = ""

local function Enabled(i) return select(4, GetAddOnInfo(i)) and true or false end

-- An addon's root: the first required dependency, followed up the chain.
local function BuildTree()
    wipe(tree)
    local n = GetNumAddOns()
    local byName = {}
    for i = 1, n do
        local name = GetAddOnInfo(i)
        if name then byName[name:lower()] = i end
    end
    local function Root(i)
        local seen = {}
        while i and not seen[i] do
            seen[i] = true
            local dep = GetAddOnDependencies(i)
            local up = dep and byName[dep:lower()]
            if not up then return i end
            i = up
        end
        return i
    end
    local kids = {}
    local roots = {}
    for i = 1, n do
        -- Blizzard's own (secure) addons are not the player's to switch, the
        -- login screen's list leaves them out too
        local name, _, _, _, _, _, security = GetAddOnInfo(i)
        if security == "SECURE" or (name and name:find("^Blizzard_")) then
            -- skipped
        else
        local r = Root(i)
        if r == i then
            roots[#roots + 1] = i
        else
            kids[r] = kids[r] or {}
            table.insert(kids[r], i)
        end
        end
    end
    local function Title(i)
        local name, title = GetAddOnInfo(i)
        return ((title or name or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")):lower()
    end
    table.sort(roots, function(a, b) return Title(a) < Title(b) end)
    for _, r in ipairs(roots) do
        if kids[r] then table.sort(kids[r], function(a, b) return Title(a) < Title(b) end) end
        tree[#tree + 1] = { index = r, children = kids[r] }
    end
end

local function Matches(i)
    if query == "" then return true end
    local name, title = GetAddOnInfo(i)
    return (name and name:lower():find(query, 1, true)) or (title and title:lower():find(query, 1, true))
end

local function Filter()
    wipe(shown)
    for _, node in ipairs(tree) do
        local own = Matches(node.index)
        local childHit = false
        if not own and node.children then
            for _, c in ipairs(node.children) do if Matches(c) then childHit = true break end end
        end
        if own or childHit then
            shown[#shown + 1] = { index = node.index, parent = true, hasChildren = node.children ~= nil }
            local name = GetAddOnInfo(node.index)
            -- a search opens the folds it found something in
            if node.children and (not collapsed[name] or (query ~= "" and childHit)) then
                for _, c in ipairs(node.children) do
                    if query == "" or own or Matches(c) then
                        shown[#shown + 1] = { index = c, parentIndex = node.index }
                    end
                end
            end
        end
    end
end

local function TakeSnapshot()
    wipe(snapshot)
    for i = 1, GetNumAddOns() do snapshot[i] = Enabled(i) end
    snapshotCVar = GetCVar("checkAddonVersion")
    applied = false
end

local function Restore()
    if applied then return end
    for i, was in ipairs(snapshot) do
        if Enabled(i) ~= was then
            if was then EnableAddOn(i) else DisableAddOn(i) end
        end
    end
    if snapshotCVar then SetCVar("checkAddonVersion", snapshotCVar) end
end

local function Changed()
    for i, was in ipairs(snapshot) do
        if Enabled(i) ~= was then return true end
    end
    return snapshotCVar and GetCVar("checkAddonVersion") ~= snapshotCVar
end

--------------------------------------------------------------------------------
--  Window
--------------------------------------------------------------------------------
local f = CreateFrame("Frame", "EUIAddonListFrame", UIParent)
f:SetSize(W, H)
f:SetPoint("CENTER")
f:SetFrameStrata("DIALOG")
f:SetToplevel(true)
f:EnableMouse(true)
f:SetMovable(true)
f:SetClampedToScreen(true)
f:Hide()
tinsert(UISpecialFrames, "EUIAddonListFrame")

local title = Text(f, 13)
title:SetPoint("TOP", f, "TOP", 0, -10)
title:SetText(ADDONS or "AddOns")
_G.EUIAddonListFrameTitleText = title

local close = CreateFrame("Button", "EUIAddonListFrameCloseButton", f, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 2, 2)

local grip = CreateFrame("Frame", nil, f)
grip:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
grip:SetPoint("TOPRIGHT", f, "TOPRIGHT", -30, 0)
grip:SetHeight(30)
grip:EnableMouse(true)
grip:RegisterForDrag("LeftButton")
grip:SetScript("OnDragStart", function() f:StartMoving() end)
grip:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)

local Update

-- "Load out of date AddOns"
local outdated = CreateFrame("CheckButton", "EUIAddonListFrameOutdated", f, "UICheckButtonTemplate")
outdated:SetSize(22, 22)
outdated:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -36)
local outdatedText = Text(f, 12, 0.85, 0.85, 0.85)
outdatedText:SetPoint("LEFT", outdated, "RIGHT", 4, 0)
outdatedText:SetText(ADDON_FORCE_LOAD or "Load out of date AddOns")
outdated:SetScript("OnClick", function(self)
    SetCVar("checkAddonVersion", self:GetChecked() and "0" or "1")
    Update()
end)

local search = CreateFrame("EditBox", "EUIAddonListFrameSearch", f)
search:SetSize(180, 22)
search:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -36)
search:SetAutoFocus(false)
search:SetFontObject(ChatFontNormal)
search:SetTextInsets(6, 6, 0, 0)
WSkin.EditBox(search)
local hint = Text(search, 12, 0.5, 0.5, 0.5)
hint:SetPoint("LEFT", search, "LEFT", 6, 0)
hint:SetText(SEARCH or "Search")
search:SetScript("OnTextChanged", function(self)
    query = (self:GetText() or ""):lower()
    hint:SetShown(query == "" and not self:HasFocus())
    FauxScrollFrame_SetOffset(EUIAddonListFrameScroll, 0)
    EUIAddonListFrameScrollScrollBar:SetValue(0)
    Filter()
    Update()
end)
search:SetScript("OnEditFocusGained", function() hint:Hide() end)
search:SetScript("OnEditFocusLost", function(self) hint:SetShown((self:GetText() or "") == "") end)
search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

local memory = Text(f, 11, 0.6, 0.6, 0.6)
memory:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -LIST_TOP + 14)

local list = CreateFrame("Frame", nil, f)
list:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -LIST_TOP)
list:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -LIST_TOP)
list:SetHeight(ROWS * ROW_H + 8)
local listBg = Tex(list, "BACKGROUND", 0, 0, 0, 0.35)
listBg:SetAllPoints(list)

local scroll = CreateFrame("ScrollFrame", "EUIAddonListFrameScroll", f, "FauxScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -4)
scroll:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -24, 4)
scroll:SetScript("OnVerticalScroll", function(self, offset)
    FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H, Update)
end)

-- Retail's minimal checkbox (wish 2026-12-10: a gold tick, not a dark dot):
-- DragonUI's checkbox-minimal sheet (MIT, see LICENSE-DragonUI.txt in
-- EllesmereUI/media/retail335), box / tick / disabled tick per its atlas.
local CHECK_SHEET = "Interface\\AddOns\\EllesmereUI\\media\\retail335\\checkbox-minimal"
local function MinimalCheck(cb, size)
    cb:SetSize(size, size)
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture",
            "GetCheckedTexture", "GetDisabledCheckedTexture", "GetDisabledTexture" }) do
        local t = cb[get] and cb[get](cb)
        if t then t:SetAlpha(0) end
    end
    local box = cb:CreateTexture(nil, "BACKGROUND")
    box:SetTexture(CHECK_SHEET)
    box:SetTexCoord(1 / 64, 31 / 64, 1 / 64, 30 / 64)
    box:SetAllPoints(cb)
    cb:SetCheckedTexture(CHECK_SHEET)
    local tick = cb:GetCheckedTexture()
    tick:SetTexCoord(1 / 64, 31 / 64, 32 / 64, 61 / 64)
    tick:SetAlpha(1)
    tick:ClearAllPoints()
    tick:SetAllPoints(cb)
    cb:SetDisabledCheckedTexture(CHECK_SHEET)
    local off = cb:GetDisabledCheckedTexture()
    off:SetTexCoord(33 / 64, 63 / 64, 1 / 64, 30 / 64)
    off:SetAlpha(1)
    off:ClearAllPoints()
    off:SetAllPoints(cb)
    local hl = cb:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture(CHECK_SHEET)
    hl:SetTexCoord(1 / 64, 31 / 64, 1 / 64, 30 / 64)
    hl:SetAllPoints(cb)
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.3)
end

-- 3.3.5a: the retail sheet only under Window Look Modern; Standard gets the flat house box with Blizzard's gold tick.
local function Check(cb, size)
    if EllesmereUI.ModernWindows() then return MinimalCheck(cb, size) end
    cb:SetSize(size + 4, size + 4)
    cb:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    cb:SetDisabledCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check-Disabled")
    WSkin.Checkbox(cb, { stockCheck = true, borderInset = 4, hover = 0.06 })
end

-- A drawn +/- (as the character panes').
local function Sign(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(16, 16)
    local h = Tex(b, "OVERLAY", 0.8, 0.8, 0.8, 1)
    h:SetSize(9, 2)
    h:SetPoint("CENTER")
    local v = Tex(b, "OVERLAY", 0.8, 0.8, 0.8, 1)
    v:SetSize(2, 9)
    v:SetPoint("CENTER")
    function b:SetOpen(open) v:SetShown(not open) end
    return b
end

local function RowTooltip(self)
    local i = self.index
    if not i then return end
    local name, atitle, notes, _, loadable, reason = GetAddOnInfo(i)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(atitle or name, 1, 1, 1)
    local version = GetAddOnMetadata(i, "Version")
    local author = GetAddOnMetadata(i, "Author")
    if version then GameTooltip:AddLine((GAME_VERSION_LABEL or "Version") .. ": " .. version, 0.7, 0.7, 0.7) end
    if author then GameTooltip:AddLine("Author: " .. author, 0.7, 0.7, 0.7) end
    local deps = { GetAddOnDependencies(i) }
    if #deps > 0 then GameTooltip:AddLine((ADDON_DEPENDENCIES or "Dependencies: ") .. table.concat(deps, ", "), 0.6, 0.6, 0.6, true) end
    if notes then GameTooltip:AddLine(notes, 1, 0.82, 0, true) end
    if IsAddOnLoaded(i) then
        local mem = GetAddOnMemoryUsage(i)
        GameTooltip:AddLine(format("%.2f MB", mem / 1024), 0.6, 0.6, 0.6)
    end
    if not loadable and reason then GameTooltip:AddLine(_G["ADDON_" .. reason] or reason, 1, 0.2, 0.2) end
    GameTooltip:Show()
end

local rows = {}
for r = 1, ROWS do
    local row = CreateFrame("Button", "EUIAddonListFrameRow" .. r, list)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", list, "TOPLEFT", 4, -4 - (r - 1) * ROW_H)
    row:SetPoint("RIGHT", list, "RIGHT", -28, 0)
    local hl = Tex(row, "HIGHLIGHT", 1, 1, 1, 0.06)
    hl:SetAllPoints(row)
    row.sign = Sign(row)
    row.check = CreateFrame("CheckButton", nil, row)
    -- row.check:SetSize(16, 16)
    -- WSkin.Checkbox(row.check)
    -- MinimalCheck(row.check, 20)
    Check(row.check, 20)
    row.text = Text(row, 12)
    row.text:SetPoint("LEFT", row.check, "RIGHT", 8, 0)
    row.text:SetJustifyH("LEFT")
    row.status = Text(row, 11, 0.6, 0.6, 0.6)
    row.status:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.status:SetJustifyH("RIGHT")
    row.version = Text(row, 11, 0.45, 0.45, 0.45)
    row.version:SetPoint("RIGHT", row.status, "LEFT", -12, 0)
    row.text:SetPoint("RIGHT", row.version, "LEFT", -10, 0)
    row.check:SetScript("OnClick", function(self)
        local i = row.index
        if self:GetChecked() then EnableAddOn(i) else DisableAddOn(i) end
        Update()
    end)
    row.sign:SetScript("OnClick", function()
        local name = GetAddOnInfo(row.index)
        collapsed[name] = not collapsed[name] or nil
        Filter()
        Update()
    end)
    -- a click on the row toggles it too
    row:SetScript("OnClick", function() if EUI_COMPAT.Enabled(row.check) then row.check:Click() end end)
    row:SetScript("OnEnter", RowTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.check:SetScript("OnEnter", function() RowTooltip(row) end)
    row.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[r] = row
end

local function Fill(row, e)
    local i = e.index
    local name, atitle, _, enabled, loadable, reason = GetAddOnInfo(i)
    row.index = i
    local indent = e.parentIndex and 30 or 4
    row.sign:ClearAllPoints()
    row.sign:SetPoint("LEFT", row, "LEFT", indent - 2, 0)
    row.check:ClearAllPoints()
    row.check:SetPoint("LEFT", row, "LEFT", indent + 18, 0)
    if e.hasChildren then
        row.sign:Show()
        row.sign:SetOpen(not collapsed[name] or query ~= "")
    else
        row.sign:Hide()
    end
    row.check:SetChecked(enabled)
    row.text:SetText(atitle or name)
    row.version:SetText(GetAddOnMetadata(i, "Version") or "")

    local depsOn = true
    for _, dep in ipairs({ GetAddOnDependencies(i) }) do
        if not select(4, GetAddOnInfo(dep)) then depsOn = false break end
    end
    if PROTECTED[name] then
        row.check:Disable()
        row.check:SetChecked(true)
        row.text:SetTextColor(1, 1, 1)
        row.status:SetText("Required")
        row.status:SetTextColor(0.5, 0.5, 0.5)
    elseif not enabled then
        row.check:Enable()
        row.text:SetTextColor(0.5, 0.5, 0.5)
        row.status:SetText(ADDON_DISABLED or "Disabled")
        row.status:SetTextColor(0.5, 0.5, 0.5)
    elseif not loadable and reason then
        row.check:Enable()
        row.text:SetTextColor(1, 0.3, 0.3)
        row.status:SetText(_G["ADDON_" .. reason] or reason)
        row.status:SetTextColor(1, 0.3, 0.3)
    elseif not depsOn then
        row.check:Enable()
        row.text:SetTextColor(1, 0.45, 0.45)
        row.status:SetText(ADDON_DEP_DISABLED or "Dependency disabled")
        row.status:SetTextColor(1, 0.45, 0.45)
    else
        row.check:Enable()
        row.text:SetTextColor(1, 1, 1)
        row.status:SetText(IsAddOnLoadOnDemand(i) and not IsAddOnLoaded(i) and (ADDON_DEMAND_LOADED or "On demand") or "")
        row.status:SetTextColor(0.6, 0.6, 0.6)
    end
end

-- Bottom buttons ------------------------------------------------------------
local function Button(name, text, w)
    local b = CreateFrame("Button", name, f, "UIPanelButtonTemplate")
    b:SetSize(w, 24)
    b:SetText(text)
    return b
end
local enableAll = Button("EUIAddonListFrameEnableAll", ENABLE_ALL_ADDONS or "Enable All", 110)
enableAll:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 14)
enableAll:SetScript("OnClick", function() EnableAllAddOns(); Update() end)
local disableAll = Button("EUIAddonListFrameDisableAll", DISABLE_ALL_ADDONS or "Disable All", 110)
disableAll:SetPoint("LEFT", enableAll, "RIGHT", 6, 0)
disableAll:SetScript("OnClick", function()
    for i = 1, GetNumAddOns() do
        if not PROTECTED[GetAddOnInfo(i)] then DisableAddOn(i) end
    end
    Update()
end)
local cancel = Button("EUIAddonListFrameCancel", CANCEL, 90)
cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 14)
cancel:SetScript("OnClick", function() f:Hide() end)
local okay = Button("EUIAddonListFrameOkay", OKAY, 130)
okay:SetPoint("RIGHT", cancel, "LEFT", -6, 0)
okay:SetScript("OnClick", function()
    if Changed() then
        applied = true
        ReloadUI()
    else
        f:Hide()
    end
end)

Update = function()
    if not f:IsShown() then return end
    FauxScrollFrame_Update(scroll, #shown, ROWS, ROW_H)
    local offset = FauxScrollFrame_GetOffset(scroll)
    for r, row in ipairs(rows) do
        local e = shown[offset + r]
        if e then Fill(row, e); row:Show() else row.index = nil; row:Hide() end
    end
    outdated:SetChecked(GetCVar("checkAddonVersion") == "0")
    -- Okay reloads only when something changed (retail: "Okay" vs "Reload UI")
    okay:SetText(Changed() and (RELOADUI or "Reload UI") or OKAY)
end
AM.Update = Update

local function Memory()
    UpdateAddOnMemoryUsage()
    local total, n, loaded = 0, GetNumAddOns(), 0
    for i = 1, n do
        if IsAddOnLoaded(i) then
            total = total + GetAddOnMemoryUsage(i)
            loaded = loaded + 1
        end
    end
    memory:SetText(format("%d AddOns, %d loaded  ·  %.1f MB", n, loaded, total / 1024))
end

local styled
local function Style()
    if styled or not Theme.fontPath then return end
    styled = true
    for fs, size in pairs(texts) do fs:SetFont(Theme.fontPath, size, Theme.fontFlag or "") end
    WSkin.Font(search, 1, 1, 1, 12)
    -- the window sweep skips named addon frames: the controls by hand
    if ns.ScrollBar335 then ns.ScrollBar335(EUIAddonListFrameScrollScrollBar) end
    for _, b in ipairs({ enableAll, disableAll, okay, cancel }) do WSkin.Button(b) end
    WSkin.CloseButton(close)
    -- WSkin.Checkbox(outdated)
    -- MinimalCheck(outdated, 20)
    Check(outdated, 20)
end

f:SetScript("OnShow", function()
    Style()
    PlaySound("igMainMenuOpen")
    TakeSnapshot()
    BuildTree()
    query = ""
    search:SetText("")
    Filter()
    Memory()
    Update()
end)
-- Alt-Z hides UIParent and fires OnHide too: only a real close puts the
-- boxes back
f:SetScript("OnHide", function(self)
    if not self:IsShown() then Restore() end
    PlaySound("igMainMenuClose")
end)
local memTimer = 0
f:SetScript("OnUpdate", function(_, elapsed)
    memTimer = memTimer + elapsed
    if memTimer > 10 then memTimer = 0; Memory() end
end)

function AM.Toggle()
    if f:IsShown() then f:Hide() else f:Show() end
end
SLASH_EUIADDONS1 = "/addons"
SlashCmdList.EUIADDONS = AM.Toggle

--------------------------------------------------------------------------------
--  Game menu button: after Macros; whatever hung under Macros hangs under it
--  (Blizzard's Ratings / EllesmereUI's rows / Logout). Runs on every show,
--  before the game menu skin's layout (which reads the chain).
--------------------------------------------------------------------------------
local menuBtn = CreateFrame("Button", "GameMenuButtonEUIAddons", GameMenuFrame, "GameMenuButtonTemplate")
menuBtn:SetText(ADDONS or "AddOns")
menuBtn:SetScript("OnClick", function()
    PlaySound("igMainMenuOption")
    HideUIPanel(GameMenuFrame)
    f:Show()
end)

function AM.Insert()
    local macros = _G.GameMenuButtonMacros
    if not macros then return end
    for _, c in ipairs({ GameMenuFrame:GetChildren() }) do
        if c ~= menuBtn and c:GetObjectType() == "Button" and c:GetNumPoints() > 0 then
            local p, rel, rp, x, y = c:GetPoint(1)
            if rel == macros and p == "TOP" and rp == "BOTTOM" then
                c:ClearAllPoints()
                c:SetPoint(p, menuBtn, rp, x, y)
            end
        end
    end
    menuBtn:ClearAllPoints()
    menuBtn:SetPoint("TOP", macros, "BOTTOM", 0, -1)
    menuBtn:Show()
end
AM.Insert()
GameMenuFrame:HookScript("OnShow", AM.Insert)
if _G.GameMenuButtonLogout then _G.GameMenuButtonLogout:HookScript("OnShow", AM.Insert) end

AM.Frame = f
