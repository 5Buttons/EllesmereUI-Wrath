if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-- Blocks\MicroMenu.lua
-- Micro menu block factory and Blizzard micro menu hider.

local ADDON_NAME, ns = ...
local L = ns.L
local K = ns.BlockKit

-- Upvalues
local _G               = _G
local CreateFrame      = CreateFrame
local InCombatLockdown = InCombatLockdown
local C_Timer          = C_Timer
local GetTime          = GetTime
local pairs            = pairs
local ipairs           = ipairs
local type             = type
local pcall            = pcall
local format           = string.format
local tinsert          = table.insert
local tconcat          = table.concat
local floor            = math.floor
local max              = math.max

local CONTENT_BASE         = K.CONTENT_BASE
local InstKey              = K.InstKey
local MakeEventFrame       = K.MakeEventFrame
local RegisterInstEvents   = K.RegisterInstEvents
local UnregisterInstEvents = K.UnregisterInstEvents
local MaybeRelayout        = K.MaybeRelayout
local AttachTextOffset     = K.AttachTextOffset
local BlockColorOf         = K.BlockColorOf
local ParkSecureFrame      = K.ParkSecureFrame

-------------------------------------------------------------------------------
--  MICROMENU (SECURE; three verbatim mechanisms)
--    1. Secure click-passthrough buttons (*clickbutton1 -> Blizzard button)
--    2. Combat lockout via RegisterStateDriver _onstate-combatlock snippet (never addon-Lua EnableMouse/SetAlpha on these frames post-creation)
--    3. Blizzard micro menu hider via SecureHandlerStateTemplate _onstate-vis (never :Hide() on MicroMenuContainer from insecure code)
-------------------------------------------------------------------------------
local MM_SPACING = 2
local MM_MEDIA = ns.MICROMENU_MEDIA

-- Button key -> icon file in EllesmereUI\media\micromenu\ (one PNG per button).
local MM_ICON_FILE = {
    menu    = "menu-options",
    guild   = "menu-guild",
    social  = "menu-friends",
    char    = "menu-character",
    spell   = "menu-spellbook",
    ach     = "menu-achievements",
    quest   = "menu-quests",
    lfg     = "menu-group",
    pvp     = "menu-pvp",
    help    = "menu-cs",
}

-- 3.3.5: spellbook and talents are two micro buttons; the guild lives on the
-- Social frame's guild tab (no micro button of its own).
local mmButtonDefs = {
    { key = 'menu',    binding = 'TOGGLEGAMEMENU',    label = MAINMENU_BUTTON,                  special = true },
    { key = 'guild',   binding = 'TOGGLEGUILDTAB',    label = GUILD,                            info = true, special = true },
    { key = 'social',  binding = 'TOGGLESOCIAL',      label = SOCIAL_LABEL or SOCIAL_BUTTON,    info = true },
    { key = 'char',    binding = 'TOGGLECHARACTER0',  label = CHARACTER_BUTTON },
    { key = 'spell',   binding = 'TOGGLESPELLBOOK',   label = SPELLBOOK },
    -- Full icon path: the shared micromenu art holds glyphs this strip's own set lacks.
    { key = 'talent',  binding = 'TOGGLETALENTS',     label = TALENTS, onWhenUnset = true, icon = MM_MEDIA .. "menu-vault.tga" },
    { key = 'ach',     binding = 'TOGGLEACHIEVEMENT', label = ACHIEVEMENTS },
    { key = 'quest',   binding = 'TOGGLEQUESTLOG',    label = QUEST_LOG },
    { key = 'lfg',     binding = 'TOGGLELFGPARENT',   label = DUNGEONS_BUTTON },
    { key = 'pvp',     binding = 'TOGGLECHARACTER4',  label = PLAYER_V_PLAYER },
    { key = 'help',    binding = false,               label = HELP_BUTTON },
}
local mmButtonOrder = {}
local mmButtonDefsByKey = {}
for _, def in ipairs(mmButtonDefs) do
    mmButtonOrder[#mmButtonOrder + 1] = def.key
    mmButtonDefsByKey[def.key] = def
end

-- Blizzard micro buttons the secure buttons click through to.
local MM_MICRO_BUTTON_NAMES = {
    social  = "SocialsMicroButton",
    char    = "CharacterMicroButton",
    spell   = "SpellbookMicroButton",
    talent  = "TalentMicroButton",
    ach     = "AchievementMicroButton",
    quest   = "QuestLogMicroButton",
    lfg     = "LFDMicroButton",
    pvp     = "PVPMicroButton",
    help    = "HelpMicroButton",
}

-- Whether a block shows one button. A button added after blocks were saved
-- (onWhenUnset) reads a missing setting as on, as the options checklist does.
local function MMButtonOn(mm, key)
    local v = mm[key]
    if v == nil then
        local def = mmButtonDefsByKey[key]
        return def and def.onWhenUnset or false
    end
    return v
end

-- Plain-button click handlers (no Blizzard secure backing). Shared table: they close over no instance state.
local mmClickFunctions = {}
mmClickFunctions.menu = function(_, button)
    if button == "LeftButton" then
        if not InCombatLockdown() then ToggleFrame(GameMenuFrame) end
    elseif button == "RightButton" then
        if IsShiftKeyDown() then EllesmereUI.RequestReload(EllesmereUI.L("Reload UI"), EllesmereUI.L("Reload the UI now?"))
        elseif _G.AddonList and not InCombatLockdown() then ToggleFrame(_G.AddonList) end
    end
end
local function MMBlockedInCombat(button)
    return button ~= "LeftButton" or InCombatLockdown()
end
mmClickFunctions.guild = function(_, button)
    if MMBlockedInCombat(button) then return end
    ToggleFriendsFrame(3)
end

-- Blizzard micro menu hider. Calling frame:Hide() from addon Lua on Edit Mode managed
-- frames (MicroMenuContainer) taints the managed frame system, blocking the next
-- ActionBarController_UpdateAll (e.g. vehicle exit); the hider's _onstate-vis runs inside the secure context instead.
local mmHiders = {}
local function MMGetHider(frame)
    local hider = mmHiders[frame]
    if hider then return hider end
    if InCombatLockdown() then return nil end
    hider = CreateFrame("Frame", nil, nil, "SecureHandlerStateTemplate")
    hider:SetFrameRef("target", frame)
    hider:SetAttribute("_onstate-vis", [[
        local target = self:GetFrameRef('target')
        if newstate == 'hide' then target:Hide() else target:Show() end
    ]])
    mmHiders[frame] = hider
    return hider
end

-- Union semantics: Blizzard's micro menu is hidden iff ANY micromenu block on an
-- enabled, non-deleted bar sets settings.disableBlizzardMicroMenu. Recomputed on
-- every micromenu Refresh/Destroy and every bar enable/disable/delete (engine calls this from AfterBarStateChange).
local mmLastApplied = nil  -- last driver state pushed ("hide"/"show"); nil = never touched
-- force: re-push the driver even when the wanted state is unchanged. The driver registers
-- a CONSTANT state string, so its snippet runs once and never re-evaluates: anything that
-- hides the container later (a pet battle) is never undone, and the steady-state guard below
-- makes later refreshes no-ops. Callers repairing an EXTERNAL actor's move pass force; settings-driven callers pass nothing.
function ns.RefreshMicroMenuHider(force)
    local hide = false
    local profile = ns.GetProfile()
    if profile then
        local bars = profile.bars
        for i = 1, #bars do
            local bar = bars[i]
            if not ns.VisIsNever(bar) then
                for j = 1, #bar.blocks do
                    local b = bar.blocks[j]
                    if b.type == "micromenu" and b.settings and b.settings.disableBlizzardMicroMenu then
                        hide = true
                    end
                end
            end
        end
    end
    -- Never touch Blizzard's micro menu until a block opts in: with nothing applied a "show" needs no restore, so no hiders on the managed frames.
    if not hide and mmLastApplied == nil then return end
    -- Steady-state guard: re-registering the same driver re-runs the secure snippet (and
    -- re-Shows the target) for nothing. Push only changes, unless a caller is repairing an external hide, where the re-run IS the repair.
    local want = hide and "hide" or "show"
    if not force and want == mmLastApplied then return end
    mmLastApplied = want
    ns.DeferUntilOOC("edb_mm_blizz", function()
        -- Build the target list without array holes (any of these globals may be absent on a given client).
        -- 3.3.5: Action Bars docks the micro buttons into its own EABMicroBar.
        local targets = {}
        if _G.EABMicroBar then targets[1] = _G.EABMicroBar end
        for i = 1, #targets do
            local hider = MMGetHider(targets[i])
            if hider then
                UnregisterStateDriver(hider, "vis")
                RegisterStateDriver(hider, "vis", want)
            end
        end
        -- Action Bars' micro menu end caps follow the container's shown state
        -- (a no-op while that bar shows none).
        local ab = EllesmereUI._ModuleNS.EllesmereUIActionBars
        if ab and ab.AB_ExtraCapsShown then ab.AB_ExtraCapsShown("MicroBar") end
    end)
end

-- Character stats tooltip (always on). Fixed set: equipped item
-- level, primary stat, and the four secondary percentages with raw combat rating in
-- parentheses. Versatility is pcall-wrapped: GetVersatilityBonus/GetCombatRatingBonus
-- can return a secret value under tainted execution (arithmetic on it errors), so drop the line instead.
local CS_DIM = "|cffaaaaaa"

-- No specs on 3.3.5: the highest of Strength, Agility and Intellect.
local MM_PRIMARY = { { 1, SPELL_STAT1_NAME }, { 2, SPELL_STAT2_NAME }, { 4, SPELL_STAT4_NAME } }
local function MMPrimaryStat()
    local bestLabel, bestIdx, best = nil, nil, -1
    for _, p in ipairs(MM_PRIMARY) do
        local _, eff = UnitStat("player", p[1])
        if (eff or 0) > best then best, bestLabel, bestIdx = eff, p[2], p[1] end
    end
    return bestLabel, bestIdx
end

local function MMAddCharStats()
    local ar, ag, ab = ns.GetAccent()
    -- Stat reads return SECRET numbers in restricted content. They do NOT error on
    -- read: format() carries the secret into the row text, which detonates in
    -- Tip_Show's width measuring. Check every value and drop that row alone (Tip_AddDouble also refuses secret rows as a net).
    local function clean(v)
        return v or 0
    end
    local function pctRating(label, pct, rating)
        pct, rating = clean(pct), clean(rating)
        if not (pct and rating) then return end
        ns.Tip_AddDouble(label,
            format("%.2f%%", pct) .. " " .. CS_DIM .. "(" .. floor(rating + 0.5) .. ")|r",
            ar, ag, ab, 1, 1, 1)
    end

    ns.Tip_AddLine(" ")

    local _, eq = GetAverageItemLevel()
    eq = clean(eq)
    if eq then
        ns.Tip_AddDouble(STAT_AVERAGE_ITEM_LEVEL or "Item Level", format("%.1f", eq), ar, ag, ab, 1, 1, 1)
    end

    local pLabel, pIdx = MMPrimaryStat()
    if pLabel and pIdx then
        local _, eff = UnitStat("player", pIdx)
        eff = clean(eff)
        if eff then
            ns.Tip_AddDouble(pLabel, format("%.0f", eff), ar, ag, ab, 1, 1, 1)
        end
    end

    -- 3.3.5 has no Mastery or Versatility.
    local crit, critCR = EllesmereUI.ForeverCritChance()
    local haste, hasteCR = EllesmereUI.ForeverHaste()
    pctRating(STAT_CRITICAL_STRIKE or "Critical Strike", crit,  GetCombatRating(critCR))
    pctRating(STAT_HASTE or "Haste",                     haste, GetCombatRating(hasteCR))
end

-- Interactive Social / Guild tooltips (always on): online member lists
-- built on the owned Tip system's insecure clickable-row primitive (Tip_AddClickable).
-- Every action (whisper/invite) is UNPROTECTED, so rows stay clickable in and out of combat. Shift is the fixed invite modifier.

-- Whisper by character name. Explicit DEFAULT_CHAT_FRAME skips ChatFrame_SendTell's FCF_OpenTemporaryWindow
-- path, which drives the secret window list and taints all of chat. Whispers are
-- suppressed in protected content (Mythic+/raid); invites are unaffected (InviteUnit opens no window).
local function MMOpenWhisper(charName)
    -- Suppress whispers wherever chat is taint-sensitive: (1) protected content, (2)
    -- while /euidev is on -- it forces the same secret-value restricted environment
    -- as a real Mythic+. InProtectedInstance() itself reports true in dev mode; the
    -- separate branch exists only for the clearer message.
    local blocked
    if EllesmereUI.IsDevModeActive() then
        blocked = "This action is protected while dev mode (/euidev) is on."
    elseif EllesmereUI.InProtectedInstance() then
        blocked = "This action is protected in Mythic+ and raid combat."
    end
    if blocked then
        if UIErrorsFrame then UIErrorsFrame:AddMessage(blocked, 1.0, 0.3, 0.3, 1.0) end
        return
    end
    if charName and charName ~= "" then
        local sendTell = ChatFrame_SendTell
        -- Fix "Name-Realm-Realm" to "Name-Realm"
        local target = EllesmereUI.BuildFullName(charName) or charName
        if sendTell then sendTell(target, DEFAULT_CHAT_FRAME) end
    end
end

-- GuildRoster() itself fires GUILD_ROSTER_UPDATE, and the server rate-limits it (~10s); throttle so hovering the guild button does not spam requests.
local mmLastTipRoster = 0

-- Member rows per tooltip, as in the minimap friends tooltip: a big friend list or
-- guild otherwise grows it past the screen. The rest become one "...and N more" line.
local MM_TIP_MAX_ROWS = 30

local function MMBuildSocialTip()
    local ar, ag, ab = ns.GetAccent()

    ns.Tip_AddLine(" ")

    local shown, hidden = 0, 0

    if (C_FriendList.GetNumOnlineFriends() or 0) > 0 then
        for i = 1, C_FriendList.GetNumFriends() do
            local fi = C_FriendList.GetFriendInfoByIndex(i)
            local online = fi and fi.connected
            if online and shown >= MM_TIP_MAX_ROWS then
                hidden = hidden + 1
            elseif online then
                local icon = FRIENDS_TEXTURE_ONLINE
                if fi.afk then icon = FRIENDS_TEXTURE_AFK end
                if fi.dnd then icon = FRIENDS_TEXTURE_DND end
                -- No |c codes on the left (hover recolor needs a plain string); the class
                -- colour rides the left-color args (white when the class is unknown).
                local left = format("|T%s:16|t %s  %s", icon, fi.name or "?", fi.level or "")
                local cr, cg, cb = 1, 1, 1
                local token = EllesmereUI.ClassTokenFromLocalized(fi.className)
                if token then
                    local cc = EllesmereUI.GetClassColor(token)
                    cr, cg, cb = cc.r, cc.g, cc.b
                end
                local fname = fi.name
                ns.Tip_AddClickable(left, fi.area or "", function(mouseButton)
                    local n = fname
                    if not n then return end
                    if mouseButton == "RightButton" then
                        MMOpenWhisper(n)
                    elseif mouseButton == "LeftButton" and IsShiftKeyDown() then
                        C_PartyInfo.InviteUnit(n)
                    end
                end, cr, cg, cb, 0.8, 0.8, 0.8)
                shown = shown + 1
            end
        end
    end

    if shown == 0 then
        ns.Tip_AddLine(L["NO_FRIENDS_ONLINE"], 0.6, 0.6, 0.6)
        return
    end
    if hidden > 0 then ns.Tip_AddLine(format("...and %d more", hidden), 0.53, 0.53, 0.53) end

    ns.Tip_AddLine(" ")
    ns.Tip_AddDouble(L["SHIFT_LEFT_CLICK"], L["INVITE"],       1, 1, 1, ar, ag, ab)
    ns.Tip_AddDouble(L["RIGHT_CLICK"],      L["WHISPER"],      1, 1, 1, ar, ag, ab)
end

local function MMBuildGuildTip()
    local ar, ag, ab = ns.GetAccent()
    ns.Tip_AddLine(" ")
    if not IsInGuild() then
        ns.Tip_AddLine(L["NOT_IN_GUILD"], 0.6, 0.6, 0.6)
        return
    end

    local now = GetTime()
    if not InCombatLockdown() and (now - mmLastTipRoster) >= 10 then
        mmLastTipRoster = now
        C_GuildInfo.GuildRoster()
    end

    local gName = GetGuildInfo("player")
    if gName then ns.Tip_AddLine("|cff00ff00" .. gName .. "|r") end

    local shown, hidden = 0, 0
    for i = 1, GetNumGuildMembers() do
        local name, _, _, level, _, zone, _, _, isOnline, status, class = GetGuildRosterInfo(i)
        if isOnline and shown >= MM_TIP_MAX_ROWS then
            hidden = hidden + 1
        elseif isOnline then
            shown = shown + 1
            local clr, clg, clb = 1, 1, 1
            if class then
                local cc = EllesmereUI.GetClassColor(class)
                clr, clg, clb = cc.r, cc.g, cc.b
            end
            local st  = (status == 1 and DEFAULT_AFK_MESSAGE) or (status == 2 and DEFAULT_DND_MESSAGE) or ""
            local cn  = name and name:match("[^-]+") or "?"
            -- Left plain (no |c): the class color rides the left-color args so the hover recolor to accent shows, like the M+ teleport rows.
            local left  = format("%s  %s %s", level or "", cn, st)
            local fname = name
            ns.Tip_AddClickable(left, zone or "", function(mouseButton)
                if not fname then return end
                if mouseButton == "LeftButton" then
                    if IsShiftKeyDown() then C_PartyInfo.InviteUnit(EllesmereUI.BuildFullName(fname) or fname)
                    else MMOpenWhisper(fname) end
                end
            end, clr, clg, clb, 1, 1, 1)
        end
    end
    if hidden > 0 then ns.Tip_AddLine(format("...and %d more", hidden), 0.53, 0.53, 0.53) end

    ns.Tip_AddLine(" ")
    ns.Tip_AddDouble(L["LEFT_CLICK"],       L["WHISPER"], 1, 1, 1, ar, ag, ab)
    ns.Tip_AddDouble(L["SHIFT_LEFT_CLICK"], L["INVITE"],  1, 1, 1, ar, ag, ab)
end

ns.BlockFactories.micromenu = function(blockCfg, slot, content, barCtx)
    local inst = { cfg = blockCfg, slot = slot, content = content, ctx = barCtx }
    inst.key = InstKey(barCtx, blockCfg)
    inst.events = {
        "GUILD_ROSTER_UPDATE", "FRIENDLIST_UPDATE",
        "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD",
    }

    -- Per-instance button sets (unique global names per instance).
    local frames = {}
    local icons = {}
    local textFS = {}
    local bgTexture = {}
    local lastRosterRequest = 0

    local function D() return blockCfg.settings or {} end
    local function BC() return barCtx.cfg end

    local function GetIconSize()
        -- Fixed content size: bar Height never scales icons (Content Scale does).
        return max(16, floor(CONTENT_BASE * 0.82 + 0.5))
    end

    local function SocialFontSize()
        -- 0.3667 ratio = 11px at the 30px base.
        return max(7, floor(CONTENT_BASE * 0.3667 + 0.5))
    end

    local function ShowButtonTooltip(name)
        local frame = frames[name]; if not frame then return end
        local def = mmButtonDefsByKey[name]; if not def then return end
        local r, g, b = 1, 1, 1
        ns.Tip_Begin(frame)
        local title = '|cFFFFFFFF' .. (def.label or name) .. '|r'
        if def.binding then
            local k1, k2 = GetBindingKey(def.binding)
            local keys = {}
            if k1 and k1 ~= '' then keys[#keys + 1] = GetBindingText(k1) end
            if k2 and k2 ~= '' then keys[#keys + 1] = GetBindingText(k2) end
            if #keys > 0 then
                title = title .. ' |cFFFFD200(' .. tconcat(keys, ' / ') .. ')|r'
            end
        end
        ns.Tip_AddLine(title, r, g, b)

        if name == 'ach' then
            local pts = 0
            if GetTotalAchievementPoints then pts = GetTotalAchievementPoints() or 0 end
            local hexAccent = format('%02x%02x%02x', floor(r * 255), floor(g * 255), floor(b * 255))
            ns.Tip_AddLine(" ")
            ns.Tip_AddDouble('|cFFFFFFFF' .. L["ACH_POINTS"] .. '|r', '|cFF' .. hexAccent .. pts .. '|r', 1, 1, 1, r, g, b)
        end

        if name == 'char' then
            -- Secret handling lives inside (every stat value is issecretvalue-checked);
            -- pcall is only a last resort so an API surprise never kills the rest of the tooltip.
            pcall(MMAddCharStats)
        end

        if name == 'social' then pcall(MMBuildSocialTip) end
        if name == 'guild'  then pcall(MMBuildGuildTip)  end

        ns.Tip_Show()
    end

    -- Per-button hover/click wiring. Runs once per frame, at creation time.
    local function SetupButtonScripts(name, frame)
        local isSecure = frame:GetAttribute("*clickbutton1") ~= nil
        if not isSecure then
            -- Plain button (special actions with no Blizzard micro button: menu, guild). Safe to call EnableMouse/SetScript freely.
            frame:EnableMouse(true)
            frame:RegisterForClicks("AnyUp")
            local fn = mmClickFunctions[name]
            if fn then
                frame:SetScript("OnClick", fn)
            else
                frame:SetScript("OnClick", function() end)
            end
        else
            -- Secure button: RegisterForClicks is permitted before combat;
            -- SetScript("OnClick") is not.
            frame:RegisterForClicks("AnyUp")
        end

        -- OnEnter / OnLeave are never protected, safe on all button types.
        frame:SetScript("OnEnter", function()
            -- Hover tint stays alive in combat (our textures/fonts only).
            local r, g, b = ns.GetAccent()
            if icons[name] then
                icons[name]:SetVertexColor(r, g, b, 1)
            end
            -- The counter text (guild/social) follows its button's hover.
            if textFS[name] then
                textFS[name]:SetTextColor(r, g, b, 1)
            end
            if InCombatLockdown() then
                -- The FULL tooltip reads combat-restricted surfaces (char stat
                -- secrets, guild/social rosters); in lockdown show a notice.
                local def = mmButtonDefsByKey[name]
                ns.Tip_Begin(frame)
                ns.Tip_AddLine('|cFFFFFFFF' .. ((def and def.label) or name) .. '|r', 1, 1, 1)
                ns.Tip_AddLine(L["CANNOT_USE_COMBAT"], 0.65, 0.65, 0.65)
                ns.Tip_Show()
                return
            end
            ShowButtonTooltip(name)
        end)
        frame:SetScript("OnLeave", function()
            local br, bgr, bb = BlockColorOf(blockCfg)
            if icons[name] then icons[name]:SetVertexColor(br, bgr, bb, 1) end
            if textFS[name] then textFS[name]:SetTextColor(br, bgr, bb, 1) end
            ns.Tip_HideUnlessInteractive(frame)
        end)
    end

    -- Create one button frame (idempotent). Returns nil in combat: secure frame creation/attribute setup must wait for PLAYER_REGEN_ENABLED.
    local function EnsureButtonFrame(def)
        local key = def.key
        if frames[key] then return frames[key] end
        if InCombatLockdown() then
            -- Secure creation must wait for regen; the deferred marker is the only thing that still hides the strip in combat.
            inst._mmDeferred = true
            return nil
        end
        local microBtnName = MM_MICRO_BUTTON_NAMES[key]
        local microRef
        if type(microBtnName) == "table" then
            for _, n in ipairs(microBtnName) do
                microRef = _G[n]
                if microRef then break end
            end
        elseif microBtnName then
            microRef = _G[microBtnName]
        end
        local frame
        local gname = "EWB_MM_" .. inst.key .. "_" .. key
        if microRef then
            -- Taint-safe: pass clicks through to the Blizzard MicroButton.
            frame = CreateFrame("Button", gname, content,
                "SecureActionButtonTemplate,SecureHandlerStateTemplate")
            frame:SetAttribute("*clickbutton1", microRef)
            frame:SetAttribute("*type1", "click")
            frame:EnableMouse(true)
            frame:RegisterForClicks("AnyUp")
            -- Combat: drop the click ACTION only, from inside the secure env. Stays
            -- mouse-enabled so hover works (OnEnter shows the combat notice); a click while *type1 is nil does nothing.
            RegisterStateDriver(frame, "combatlock", "[combat] combat; nocombat")
            frame:SetAttribute("_onstate-combatlock", [[
                if newstate == 'combat' then
                    self:SetAttribute('*type1', nil)
                else
                    self:SetAttribute('*type1', 'click')
                end
            ]])
        else
            -- Plain button for special actions with no secure backing.
            frame = CreateFrame("Button", gname, content)
            frame:EnableMouse(true)
        end
        frames[key] = frame
        if def.info then
            textFS[key]    = frame:CreateFontString(nil, "OVERLAY")
            bgTexture[key] = frame:CreateTexture(nil, "OVERLAY")
            AttachTextOffset(inst, textFS[key])
        end
        icons[key] = frame:CreateTexture(nil, "OVERLAY")
        icons[key]:SetTexture(def.icon or (MM_MEDIA .. (MM_ICON_FILE[key] or key) .. ".tga"))
        SetupButtonScripts(key, frame)
        return frame
    end

    -- Materialise buttons for every enabled key. Tolerates a nil/partial set in combat; the REGEN_ENABLED event retries.
    local function CreateFramesInner()
        local mm = D()
        for _, def in ipairs(mmButtonDefs) do
            if MMButtonOn(mm, def.key) then EnsureButtonFrame(def) end
        end
        -- A full out-of-combat pass clears the deferred marker .
        if not InCombatLockdown() then inst._mmDeferred = nil end
    end

    local function ApplyCombatState()
        -- Combat does not hide the strip or kill mouse: buttons stay visible and
        -- hoverable (combat notice tooltip), clicks are inert in lockdown (secure
        -- buttons drop *type1 via their state driver). The one combat hide left: a strip
        -- whose enabled buttons could not all be built yet stays hidden until the REGEN retry materializes them.
        if inst._mmDeferred and InCombatLockdown() then
            content:Hide()
        else
            content:Show()
        end
    end

    local function UpdateGuildText()
        local mm = D()
        if not textFS.guild or not mm.guild or mm.hideSocialText then return end
        if not IsInGuild() then
            textFS.guild:Hide()
            return
        end
        -- Throttled: GuildRoster() itself fires GUILD_ROSTER_UPDATE, which re-enters this function; unthrottled that is a request loop.
        local now = GetTime()
        if not InCombatLockdown() and (now - lastRosterRequest) >= 15 then
            lastRosterRequest = now
            C_GuildInfo.GuildRoster()
        end
        local _, online = GetNumGuildMembers()
        ns.SetFont(textFS.guild, SocialFontSize(), BC())
        -- Keep the hover tint if a roster event repaints mid-hover.
        if frames.guild and frames.guild:IsMouseOver() then
            local ar, ag, ab = ns.GetAccent()
            textFS.guild:SetTextColor(ar, ag, ab, 1)
        else
            textFS.guild:SetTextColor(BlockColorOf(blockCfg))
        end
        textFS.guild:SetText(online)
        -- Plain button-center anchor: the block's Text Position offsets are the ONE positioning input (the wrapper injects them here).
        textFS.guild:SetPoint('CENTER', frames.guild, 'CENTER', 0, 0)
        if bgTexture.guild then
            bgTexture.guild:SetPoint('CENTER', textFS.guild)
            bgTexture.guild:SetTexture(0.04, 0.04, 0.04, 0.85)
            bgTexture.guild:Show()
        end
        textFS.guild:Show()
    end

    local function UpdateFriendText()
        local mm = D()
        if mm.hideSocialText or not mm.social or not textFS.social then return end
        local total = C_FriendList.GetNumOnlineFriends() or 0
        ns.SetFont(textFS.social, SocialFontSize(), BC())
        -- Keep the hover tint if a roster event repaints mid-hover.
        if frames.social and frames.social:IsMouseOver() then
            local ar, ag, ab = ns.GetAccent()
            textFS.social:SetTextColor(ar, ag, ab, 1)
        else
            textFS.social:SetTextColor(BlockColorOf(blockCfg))
        end
        textFS.social:SetText(total)
        -- Plain button-center anchor (see the guild counter note).
        textFS.social:SetPoint('CENTER', frames.social, 'CENTER', 0, 0)
        if bgTexture.social then
            bgTexture.social:SetPoint('CENTER', textFS.social)
            bgTexture.social:SetTexture(0.04, 0.04, 0.04, 0.85)
        end
    end

    function inst:Refresh()
        ns.RefreshMicroMenuHider()
        ApplyCombatState()
        if not content:IsShown() then return end
        if InCombatLockdown() then return end

        local mm = D()
        -- Materialise any buttons enabled after creation (options toggle).
        CreateFramesInner()
        if not next(frames) then return end
        local ICON_SIZE = GetIconSize()
        local isVertical = barCtx.IsVertical()
        local totalWidth, totalHeight, prev = 0, 0, nil
        for _, key in ipairs(mmButtonOrder) do
            local frame = frames[key]
            -- Hide buttons toggled off after creation; lay out enabled ones.
            if frame and not MMButtonOn(mm, key) then
                frame:Hide()
                frame = nil
            end
            if frame then
                frame:Show()
                frame:SetSize(ICON_SIZE, ICON_SIZE)
                if icons[key] then
                    icons[key]:ClearAllPoints()
                    icons[key]:SetPoint("CENTER")
                    -- The drawn image sits 6px smaller than the button (click target and
                    -- layout keep ICON_SIZE). Uniform for the whole set, no per-button special cases.
                    local iconSize = max(8, ICON_SIZE - 6)
                    icons[key]:SetSize(iconSize, iconSize)
                    icons[key]:SetVertexColor(BlockColorOf(blockCfg))
                end
                frame:ClearAllPoints()
                local spacing = mm.iconSpacing or MM_SPACING
                if prev and prev == frames.menu then spacing = mm.mainMenuSpacing or 4 end
                if not prev then
                    if isVertical then frame:SetPoint("TOP", content, "TOP", 0, 0)
                    else               frame:SetPoint("LEFT", content, "LEFT", 0, 0) end
                else
                    if isVertical then frame:SetPoint("TOP", prev, "BOTTOM", 0, -spacing)
                    else               frame:SetPoint("LEFT", prev, "RIGHT", spacing, 0) end
                end
                local prevSpacing = 0
                if prev then prevSpacing = spacing end
                if isVertical then
                    totalHeight = totalHeight + ICON_SIZE + prevSpacing
                    totalWidth  = max(totalWidth, ICON_SIZE)
                else
                    totalWidth  = totalWidth + ICON_SIZE + prevSpacing
                    totalHeight = max(totalHeight, ICON_SIZE)
                end
                prev = frame
            end
        end

        content:SetSize(max(totalWidth, 1), max(totalHeight, 1))

        if mm.hideSocialText then
            for _, fs in pairs(textFS) do fs:Hide() end
        else
            UpdateFriendText(); UpdateGuildText()
        end
        MaybeRelayout(inst)
    end

    inst.eventFrame = MakeEventFrame(inst, function(self, event)
        if event == 'GUILD_ROSTER_UPDATE' then
            UpdateGuildText()
        elseif event == 'FRIENDLIST_UPDATE' then
            UpdateFriendText()
        else
            -- REGEN x2 / PLAYER_ENTERING_WORLD: retry deferred button creation and re-apply the combat state.
            ApplyCombatState()
            self:Refresh()
        end
    end)

    CreateFramesInner()

    function inst:Enable()
        content:Show()
        RegisterInstEvents(self)
        ns.RefreshMicroMenuHider()
        ApplyCombatState()
    end

    function inst:Disable()
        UnregisterInstEvents(self)
        content:Hide()
    end

    function inst:GetAutoLength()
        local mm = D()
        local ICON_SIZE = GetIconSize()
        local count = 0
        for _, key in ipairs(mmButtonOrder) do
            if frames[key] and MMButtonOn(mm, key) then count = count + 1 end
        end
        if count == 0 then return 50 end
        local spacing = mm.iconSpacing or 2
        return max(count * ICON_SIZE + (count - 1) * spacing, 50)
    end

    function inst:Destroy()
        self._dead = true
        for key, frame in pairs(frames) do
            ParkSecureFrame(frame, self.key .. "_" .. key)
        end
        content:Hide()
        -- The union recomputes without this instance's bar/block cfg (the
        -- engine removes the cfg before calling Destroy).
        ns.RefreshMicroMenuHider()
    end

    return inst
end
