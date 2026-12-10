if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_Friends_Options.lua (3.3.5a port)
--  Registers the Friends List module (EllesmereUIFriends) with EllesmereUI.
--  Upstream's page drives a whole retail friends list (icon themes, borders,
--  faction banners, region icons); the port's module only adds to 3.3.5's own
--  list, so the page holds those additions and auto-accept.
-------------------------------------------------------------------------------
local ADDON_NAME = "EllesmereUIFriends"
local ns = EllesmereUI._ModuleNS[ADDON_NAME]  -- module namespace (published by the module at its load)
if not ns then return end  -- module disabled: no options page

local CreateFrame = EllesmereUI._Pool.CreateFrame

local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    if not EllesmereUI or not EllesmereUI.RegisterModule then return end

    local function FR() return ns.FR and ns.FR() end
    local function Repaint() if ns.Repaint then ns.Repaint() end end

    local function Toggle(text, key, tooltip, after)
        return { type = "toggle", text = text, tooltip = tooltip,
            getValue = function() local f = FR(); return f and f[key] end,
            setValue = function(v)
                local f = FR(); if not f then return end
                f[key] = v
                if after then after() end
                Repaint()
            end }
    end

    local function BuildFriendsPage(pageName, parent, yOffset)
        local W = EllesmereUI.Widgets
        local y = yOffset
        local _, row, h
        EllesmereUI:ClearContentHeader()

        _, h = W:SectionHeader(parent, "DISPLAY", y);  y = y - h
        _, h = W:DualRow(parent, y,
            Toggle("Class Icons", "classIcons", "The class icon at the left of each friend."),
            Toggle("Class Color Names", "classColorNames", "Name, level and class in the class color."));  y = y - h
        _, h = W:DualRow(parent, y,
            Toggle("Status Icon After Name", "statusAfterName",
                "The online / away / busy dot right after the name instead of before it."),
            Toggle("Show Last Online", "lastOnline",
                "Offline friends show when they were last seen online (remembered from your own sessions)."));
        y = y - h

        _, h = W:SectionHeader(parent, "GROUP INVITES", y);  y = y - h
        row, h = W:DualRow(parent, y,
            Toggle("Auto-Accept Friend Invites", "autoAcceptFriendInvites", "Accepts group invites from friends.",
                function() if ns.SyncAutoAccept then ns.SyncAutoAccept() end; EllesmereUI:RefreshPage() end),
            { type = "toggle", text = "Accept Invites from Guildmates",
              disabled = function() local f = FR(); return not (f and f.autoAcceptFriendInvites) end,
              disabledTooltip = "Auto-Accept Friend Invites",
              getValue = function() local f = FR(); return f and f.autoAcceptGuildInvites end,
              setValue = function(v) local f = FR(); if f then f.autoAcceptGuildInvites = v end end });
        y = y - h

        return math.abs(y)
    end

    EllesmereUI:RegisterModule(ADDON_NAME, {
        title       = "Friends List",
        description = "Class icons, class colored names, status and last online for the friends list.",
        pages       = { "Friends" },
        buildPage   = function(pageName, parent, yOffset)
            if pageName == "Friends" then return BuildFriendsPage(pageName, parent, yOffset) end
        end,
        onReset = function()
            if ns.db and ns.db.ResetProfile then ns.db:ResetProfile() end
            EllesmereUI:InvalidatePageCache()
            if ns.SyncAutoAccept then ns.SyncAutoAccept() end
            Repaint()
        end,
    })

    SLASH_EFR1 = "/efr"
    SlashCmdList.EFR = function()
        if InCombatLockdown and InCombatLockdown() then return end
        EllesmereUI:ShowModule(ADDON_NAME)
    end
end)
-- LoadOnDemand: this addon loads after PLAYER_LOGIN, so the event above will never fire; run the init now.
if IsLoggedIn() then initFrame:GetScript("OnEvent")(initFrame) end
