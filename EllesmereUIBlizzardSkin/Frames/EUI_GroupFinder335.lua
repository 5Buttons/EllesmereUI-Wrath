if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_GroupFinder335.lua
--
--  The dungeon finder, raid browser and battleground pane in the retail look,
--  on top of the shells Windows335 lays on them (key "lfg"):
--    portraits   the eye and the battleground portrait gone
--    checkboxes  the role checks and the dungeon / raid list checks as house
--                checkboxes
--    dropdowns   the dungeon type and raid dropdowns as dark boxes (the MoP
--                fork's SkinLegacyDropdown idea; EllesmereUI MoP, same author
--                and licence; the box is the auction house's, ns.Dropdown335)
--    rewards     the random dungeon's reward items as house item slots
--    headers     the raid browser's column headers as the auction sort bar
-------------------------------------------------------------------------------
local ADDON_NAME, ns = ...

local WSkin = ns.WSkin
if not (WSkin and WSkin.RegisterWindow) then return end
local GetFFD = WSkin.GetFFD

local CHECK = { borderInset = 4, hover = 0.06 }

local function Hide(n)
    local t = _G[n]
    if t and t.SetAlpha then t:SetAlpha(0) end
end

local function Check(cb)
    if cb and cb.GetCheckedTexture then WSkin.Checkbox(cb, CHECK) end
end

-- the role buttons' check boxes ride the template's checkButton key
local function RoleChecks(prefix)
    for _, role in ipairs({ "Tank", "Healer", "DPS", "Leader" }) do
        local b = _G[prefix .. role]
        if b then Check(b.checkButton) end
    end
end

local function ListChecks(prefix, n)
    for i = 1, n do
        local row = _G[prefix .. i]
        if row then Check(row.enableButton or _G[prefix .. i .. "EnableButton"]) end
    end
end

-- Random dungeon rewards: built on demand by LFDQueueFrameRandom_UpdateFrame.
local REWARDS = "LFDQueueFrameRandomScrollFrameChildFrameItem"
local function Rewards()
    local i = 1
    while _G[REWARDS .. i] do
        local b = _G[REWARDS .. i]
        if not GetFFD(b).lfg335 then
            GetFFD(b).lfg335 = true
            Hide(REWARDS .. i .. "NameFrame")
            WSkin.ItemButton(b, { icon = _G[REWARDS .. i .. "IconTexture"] })
        end
        i = i + 1
    end
end

local hooked
local function Apply()
    -- dungeon finder
    Hide("LFDParentFramePortraitTexture")
    Hide("LFDParentFramePortraitIcon")
    RoleChecks("LFDQueueFrameRoleButton")
    ListChecks("LFDQueueFrameSpecificListButton", NUM_LFD_CHOICE_BUTTONS or 15)
    if ns.Dropdown335 then ns.Dropdown335(_G.LFDQueueFrameTypeDropDown) end
    Rewards()
    -- raid browser
    RoleChecks("LFRQueueFrameRoleButton")
    ListChecks("LFRQueueFrameSpecificListButton", NUM_LFR_CHOICE_BUTTONS or 14)
    if ns.Dropdown335 then ns.Dropdown335(_G.LFRBrowseFrameRaidDropDown) end
    if ns.SortButton335 then
        for i = 1, 7 do
            local h = _G["LFRBrowseFrameColumnHeader" .. i]
            if h then ns.SortButton335(h) end
        end
    end
    -- battlegrounds
    Hide("PVPBattlegroundFramePortrait")
    if not hooked then
        hooked = true
        hooksecurefunc("LFDQueueFrameRandom_UpdateFrame", Rewards)
    end
end

ns.GroupFinder335 = Apply   -- harness

WSkin.RegisterWindow({
    key = "lfg",
    apply = WSkin.WindowCallback("lfg", Apply),
})
