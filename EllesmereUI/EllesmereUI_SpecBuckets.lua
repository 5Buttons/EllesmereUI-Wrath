if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EllesmereUI_SpecBuckets.lua
--  Spec-bucket rosters for the Buff/Debuff Manager and Player Aura Bars pages
--  (kept from the retail Spec Overrides engine, which the 3.3.5a port drops).
-------------------------------------------------------------------------------

-- Editing-spec GROUP buckets, in menu order. Names run through L() at build
-- time. Only "allspecs" is offered on 3.3.5a (no role buckets); the others
-- stay so saved data keyed by them still resolves.
EllesmereUI.SPEC_GROUP_BUCKETS = {
    { key = "allspecs",  name = "All Specs",
        icon = "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend" },
    { key = "nonhealer", name = "All Non Healers/Aug",
        icon = "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend" },
    { key = "tanks",     name = "All Tanks",
        icon = "Interface\\Icons\\Ability_Warrior_DefensiveStance" },
    { key = "dps",       name = "All DPS (Non-Aug)",
        icon = "Interface\\Icons\\Ability_DualWield" },
    { key = "healers",   name = "All Healers/Aug",
        icon = "Interface\\Icons\\Spell_Holy_Renew" },
}
EllesmereUI.SPEC_GROUP_BUCKET_INFO = {}
for _, g in ipairs(EllesmereUI.SPEC_GROUP_BUCKETS) do
    EllesmereUI.SPEC_GROUP_BUCKET_INFO[g.key] = g
end

-- Editing-spec roster: All Specs, "---a", then one row per class keyed by the
-- bucket that class edits (foreverKeyFor(classToken); a nil key skips the
-- class). Returns fresh tables: values, order, icons, classes (class file per
-- key). lead is accepted for the callers' signature and not called.
function EllesmereUI.BuildSpecBucketRoster(lead, foreverKeyFor)
    local values, order, icons, classes = {}, {}, {}, {}
    local all = EllesmereUI.SPEC_GROUP_BUCKET_INFO.allspecs
    values.allspecs = EllesmereUI.L(all.name)
    order[1] = "allspecs"
    icons.allspecs = all.icon
    local list = EllesmereUI.ForeverClasses()
    for i = 1, #list do
        local token = list[i]
        local key = foreverKeyFor and foreverKeyFor(token)
        if key and values[key] == nil then
            if #order == 1 then order[2] = "---a" end
            values[key] = EllesmereUI.ForeverClassName(token)
            order[#order + 1] = key
            icons[key] = EllesmereUI.ForeverClassIcon(token)
            classes[key] = token
        end
    end
    return values, order, icons, classes
end

-- Right-click "Add To" items: the roster minus dividers, the edited bucket
-- (selKey, the source) disabled. foreverKeyFor: see BuildSpecBucketRoster.
function EllesmereUI.SpecBucketMenuItems(selKey, lead, foreverKeyFor)
    local values, order, icons = EllesmereUI.BuildSpecBucketRoster(lead, foreverKeyFor)
    local items = {}
    for i = 1, #order do
        local key = order[i]
        if not key:match("^%-%-%-") then
            items[#items + 1] = {
                key = key, label = values[key], icon = icons[key],
                disabled = key == selKey,
            }
        end
    end
    return items
end

-- Saved-value sentinel for "explicitly nil" (profile data written by the
-- retail override engine still carries it) and the override marker color.
EllesmereUI.SPECOV_NIL = "__SPECOV_NIL__"
EllesmereUI._SPECOV_GOLD = { 199/255, 166/255, 90/255 }

-- folder -> global apply-function names, for a module's full refresh (the
-- options undo: Apply to All, Appearance's Dark Mode). False for a folder
-- that is not listed.
local REFRESH_FNS = {
    EllesmereUIMinimap     = { "_EMM_FullRebuildMinimap" },
    EllesmereUIActionBars  = { "_EAB_Apply" },
    EllesmereUIUnitFrames  = { "_EUF_ReloadFrames", "_EUF_RefreshUnitNames" },
    EllesmereUIRaidFrames  = { "_ERF_RefreshAll" },
    EllesmereUINameplates  = { "_ENP_RefreshAllSettings" },
    EllesmereUIChat        = { "_ECHAT_RefreshAll" },
    EllesmereUIDataBars    = { "_EDB_Apply" },
}
function EllesmereUI.RunModuleRefresh(folder)
    local names = REFRESH_FNS[folder]
    if not names then return false end
    for i = 1, #names do
        local fn = _G[names[i]]
        if fn then fn() end
    end
    return true
end

--- Called by the widget factory whenever an options widget writes a value
--- (EUI_Options_Undo.lua hooks it as the undo barrier). Without spec-override
--- sessions only the inline cog notice remains of the 10.x body.
function EllesmereUI._NotifySettingWrite(frame, snap)
    local cogNotice = EllesmereUI._CogWriteNotice
    if cogNotice then cogNotice(frame) end
end
