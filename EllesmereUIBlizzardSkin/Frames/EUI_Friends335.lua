if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_Friends335.lua
--
--  The friends list rows in the retail look, with three ideas from
--  ElvUI_EnhancedFriendsList (written fresh here, none of its code or art):
--    class icon     the square class icon at the row's left (retail), greyed
--                   while offline
--    enhanced name  the name in its class colour, ", Level 80 Warlock" white
--    status icon    the online / away / busy dot right after the name
--    last seen      offline friends show "Last online 3 days" and their
--                   last class / level / zone, remembered per realm in
--                   EllesmereUIDB.friends335 whenever a friend is seen online
--  3.3.5's GetFriendInfo has no class or level for an offline friend (it
--  answers 0 / "Unknown"), hence the cache.
--  Hooks the friends scroll frame's buttonFunc (FriendsFrame_SetButton is
--  stored there at OnLoad, a hook on the global would never run).
-------------------------------------------------------------------------------
local ADDON_NAME, ns = ...

local WSkin = ns.WSkin
if not (WSkin and WSkin.RegisterWindow) then return end
local GetFFD = WSkin.GetFFD

local CLASS_ICONS = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local ICON = 26
local PLATE_ON = { 0.15, 0.15, 0.15, 0.55 }
local PLATE_OFF = { 0.10, 0.10, 0.10, 0.40 }
local OFFLINE_DIM = 0.6

-- localized class name (both genders) -> class file
local classFile = {}
for k, v in pairs(LOCALIZED_CLASS_NAMES_MALE) do classFile[v] = k end
for k, v in pairs(LOCALIZED_CLASS_NAMES_FEMALE) do classFile[v] = k end

-------------------------------------------------------------------------------
--  Last-seen cache: friends335[realm][name] = { level, classFile, area, time }
-------------------------------------------------------------------------------
local function Cache()
    if not EllesmereUIDB then return nil end
    local all = EllesmereUIDB.friends335
    if not all then all = {}; EllesmereUIDB.friends335 = all end
    local realm = GetRealmName() or "?"
    local t = all[realm]
    if not t then t = {}; all[realm] = t end
    return t
end

local function Remember(name, level, class, area)
    local c = name and Cache()
    if not c then return end
    c[name] = { level, classFile[class] or class, area, time() }
end

local function RememberAll()
    local _, online = GetNumFriends()
    for i = 1, online or 0 do
        local name, level, class, area, connected = GetFriendInfo(i)
        if name and connected then Remember(name, level, class, area) end
    end
end

-------------------------------------------------------------------------------
--  Rows
-------------------------------------------------------------------------------
local function Hex(r, g, b)
    return format("|cff%02x%02x%02x", r * 255, g * 255, b * 255)
end

local function ClassHex(file, dim)
    local c = file and (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[file] or RAID_CLASS_COLORS[file])
    if not c then
        return dim and Hex(FRIENDS_GRAY_COLOR.r, FRIENDS_GRAY_COLOR.g, FRIENDS_GRAY_COLOR.b) or "|cffffffff"
    end
    local m = dim and OFFLINE_DIM or 1
    return Hex(c.r * m, c.g * m, c.b * m)
end

local function Row(button)
    local d = GetFFD(button)
    if d.friends335 then return d end
    d.friends335 = true
    -- on a holder frame, so hiding it hides the 1px edge with the icon
    local holder = CreateFrame("Frame", nil, button)
    holder:SetSize(ICON, ICON)
    holder:SetPoint("LEFT", button, "LEFT", 4, 0)
    local icon = holder:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(holder)
    icon:SetTexture(CLASS_ICONS)
    WSkin.BorderRegion(holder, icon)
    holder:Hide()
    d.classIcon = holder
    d.classTex = icon
    return d
end

-- Blizzard's layout, for rows that are not WoW friends (Real ID, header)
local function DefaultLayout(button, d)
    d.classIcon:Hide()
    button.status:ClearAllPoints()
    button.status:SetPoint("TOPLEFT", button, "TOPLEFT", 4, -2)
    button.name:ClearAllPoints()
    button.name:SetPoint("TOPLEFT", button, "TOPLEFT", 20, -3)
end

local function SetButton(button, index)
    if not (button and button.name and button.status) then return end
    local d = Row(button)
    if button.buttonType ~= FRIENDS_BUTTON_TYPE_WOW then
        DefaultLayout(button, d)
        return
    end
    local name, level, class, area, connected, status = GetFriendInfo(button.id)
    if not name then return end
    local file = classFile[class]
    if connected then
        Remember(name, level, class, area)
    else
        local c = Cache()
        local seen = c and c[name]
        if seen then
            level, file, area = seen[1], seen[2], seen[3]
        else
            level, file, area = nil, nil, nil
        end
    end

    -- plate
    local p = connected and PLATE_ON or PLATE_OFF
    button.background:SetTexture(p[1], p[2], p[3], p[4])

    -- class icon
    local icon = d.classTex
    local tc = file and CLASS_ICON_TCOORDS[file]
    if tc then
        -- trim the icon's own bevel (about 2px of a 64px cell)
        local w, h = (tc[2] - tc[1]) * 0.06, (tc[4] - tc[3]) * 0.06
        icon:SetTexCoord(tc[1] + w, tc[2] - w, tc[3] + h, tc[4] - h)
        icon:SetDesaturated(not connected)
        d.classIcon:SetAlpha(connected and 1 or 0.6)
        d.classIcon:Show()
    else
        d.classIcon:Hide()
    end

    -- name: class-coloured name, level and class in white (dim when offline)
    local text = ClassHex(file, not connected) .. name .. "|r"
    if connected and level and level > 0 then
        text = text .. "|cffffffff, " .. format(FRIENDS_LEVEL_TEMPLATE, level, class) .. "|r"
    end
    button.name:SetText(text)
    button.name:ClearAllPoints()
    button.name:SetPoint("TOPLEFT", button, "TOPLEFT", ICON + 10, -4)
    button.name:SetWidth(button:GetWidth() - ICON - 60)

    -- status dot right after the name
    local st = button.status
    if connected then
        st:SetTexture(status == CHAT_FLAG_AFK and FRIENDS_TEXTURE_AFK
            or status == CHAT_FLAG_DND and FRIENDS_TEXTURE_DND or FRIENDS_TEXTURE_ONLINE)
    else
        st:SetTexture(FRIENDS_TEXTURE_OFFLINE)
    end
    st:SetSize(12, 12)
    st:ClearAllPoints()
    st:SetPoint("LEFT", button.name, "LEFT",
        math.min(button.name:GetStringWidth(), button.name:GetWidth()) + 3, 0)

    -- info: zone (online) / last online (offline)
    local info
    if connected then
        info = area or ""
        button.info:SetTextColor(0.8, 0.8, 0.8)
    else
        local seen = Cache() and Cache()[name]
        if seen and seen[4] then
            -- "last online %s ago": capitalised as the line's start
            info = format(BNET_LAST_ONLINE_TIME, FriendsFrame_GetLastOnline(seen[4])):gsub("^%l", string.upper)
        else
            info = FRIENDS_LIST_OFFLINE
        end
        button.info:SetTextColor(FRIENDS_GRAY_COLOR.r, FRIENDS_GRAY_COLOR.g, FRIENDS_GRAY_COLOR.b)
    end
    button.info:SetText(info)
end

local function SkinFriends()
    local sf = _G.FriendsFrameFriendsScrollFrame
    if not sf or GetFFD(sf).friends335 then return end
    GetFFD(sf).friends335 = true
    if sf.buttons then
        for _, b in ipairs(sf.buttons) do Row(b) end
    end
    if type(sf.buttonFunc) == "function" then
        hooksecurefunc(sf, "buttonFunc", SetButton)
    end
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("FRIENDLIST_UPDATE")
    ev:SetScript("OnEvent", RememberAll)
    RememberAll()
    if _G.FriendsListFrame and _G.FriendsListFrame:IsVisible() then FriendsList_Update() end
end

WSkin.RegisterWindow({
    key = "socialui",
    apply = WSkin.WindowCallback("socialui", SkinFriends),
})
