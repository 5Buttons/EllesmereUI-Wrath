if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EllesmereUIFriends.lua (3.3.5a port)
--
--  The Friends List module of the sidebar (UI Enhancements). Upstream's module
--  is a whole retail friends list; this port keeps 3.3.5's own list and only
--  holds the settings of what EllesmereUIBlizzardSkin adds to its rows
--  (Frames\EUI_Friends335.lua reads them through _G._EFR_DB, upstream's name):
--    classIcons        square class icon at the row's left
--    classColorNames   "Name, Level 80 Warlock" in the class colour
--    statusAfterName   the online / away / busy dot after the name
--    lastOnline        "Last online 3 days ago" for offline friends
--  and auto-accepting group invites from friends (and, if picked, guildmates).
--  Switched off in the sidebar, the rows keep only the window skin.
-------------------------------------------------------------------------------
local ADDON_NAME, ns = ...
if not (EllesmereUI and EllesmereUI._ModuleNS and EllesmereUI.Lite and EllesmereUI.Lite.NewDB) then
    EUI_CLIENT_BLOCKED = true; return
end -- stale-parent guard
EllesmereUI._ModuleNS[ADDON_NAME] = ns  -- the options page reads this module ns via the registry

local defaults = { profile = { friends = {
    classIcons = true,
    classColorNames = true,
    statusAfterName = true,
    lastOnline = true,
    autoAcceptFriendInvites = false,
    autoAcceptGuildInvites = false,
} } }

local addon = EllesmereUI.Lite.NewAddon(ADDON_NAME)

local function FR()
    local db = ns.db
    return db and db.profile and db.profile.friends
end
ns.FR = FR

-- Repaint the list after a setting changed (the rows are re-set by Blizzard's
-- own update, which our row hook follows).
function ns.Repaint()
    if FriendsListFrame and FriendsListFrame:IsVisible() then FriendsList_Update() end
end
_G._EFR_ProcessFriendButtons = ns.Repaint

-------------------------------------------------------------------------------
--  Auto-accept group invites (PARTY_INVITE_REQUEST passes the inviter's name)
-------------------------------------------------------------------------------
local function IsFriend(who)
    for i = 1, GetNumFriends() or 0 do
        if GetFriendInfo(i) == who then return true end
    end
    return false
end

local function IsGuildmate(who)
    if not IsInGuild() then return false end
    for i = 1, GetNumGuildMembers(true) or 0 do
        if GetGuildRosterInfo(i) == who then return true end
    end
    return false
end

local invites = CreateFrame("Frame")
invites:SetScript("OnEvent", function(self, event, who)
    local f = FR()
    if not (f and f.autoAcceptFriendInvites and who) then return end
    -- the name may come as Name-Realm on cross-realm servers
    local short = who:match("^([^%-]+)") or who
    if IsFriend(short) or (f.autoAcceptGuildInvites and IsGuildmate(short)) then
        AcceptGroup()
        StaticPopup_Hide("PARTY_INVITE")
    end
end)

function ns.SyncAutoAccept()
    local f = FR()
    if f and f.autoAcceptFriendInvites then
        invites:RegisterEvent("PARTY_INVITE_REQUEST")
    else
        invites:UnregisterEvent("PARTY_INVITE_REQUEST")
    end
end
_G._EFR_SyncAutoAccept = ns.SyncAutoAccept

function addon:OnInitialize()
    self.db = EllesmereUI.Lite.NewDB("EllesmereUIFriendsDB", defaults)
    ns.db = self.db
    _G._EFR_DB = self.db
    ns.SyncAutoAccept()
end
