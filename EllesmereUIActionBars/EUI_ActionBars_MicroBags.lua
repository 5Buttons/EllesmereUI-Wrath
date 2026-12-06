if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_ActionBars_MicroBags.lua (3.3.5a)
--
--  The micro buttons and bag slots are children of MainMenuBarArtFrame, which
--  is hidden with the stock bar. Two plain containers of ours take them over
--  in the roles of retail's MicroMenuContainer and BagsBar: EABMicroBar and
--  EABBagBar (EXTRA_BARS MicroBar / BagBar). The buttons keep Blizzard's own
--  art, sizes and chaining (as the 9.3.4 port and WoW Forever's stock bar);
--  the extra-bar holders (EUI_ActionBars_ExtraBars.lua) position the
--  containers like any other element. Their first spot is Blizzard's: the
--  micro row from x 552 and the bags ending 6 px from the right of the
--  1024 px bar, at its bottom.
--
--  Blizzard hands the micro buttons to the vehicle frame on entering and
--  back to MainMenuBarArtFrame on exit (VehicleMenuBar_MoveMicroButtons):
--  a post-hook docks them in our container again.
-------------------------------------------------------------------------------
local MICRO = { "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton",
    "AchievementMicroButton", "QuestLogMicroButton", "SocialsMicroButton",
    "PVPMicroButton", "LFDMicroButton", "MainMenuMicroButton", "HelpMicroButton" }
local BAGS = { "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot",
    "CharacterBag2Slot", "CharacterBag3Slot", "KeyRingButton" }

-- 28 + 9 x 25 wide (Blizzard's -3 overlap); the art is the lower 40 px of the
-- 58 px buttons (their hit rect skips the top 18).
local micro = CreateFrame("Frame", "EABMicroBar", UIParent)
micro:SetSize(253, 40)
micro:SetPoint("BOTTOMLEFT", UIParent, "BOTTOM", -512 + 552, 2)
-- Backpack 37 + four bags of 30 with Blizzard's 5/4/4/4 gaps.
local bags = CreateFrame("Frame", "EABBagBar", UIParent)
bags:SetSize(174, 37)
bags:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOM", 512 - 6, 2)

local function DockMicro()
    for i = 1, #MICRO do
        local b = _G[MICRO[i]]
        if b then
            b:SetParent(micro)
            b:Show()
        end
    end
    if CharacterMicroButton then
        CharacterMicroButton:ClearAllPoints()
        CharacterMicroButton:SetPoint("BOTTOMLEFT", micro, "BOTTOMLEFT", 0, 0)
    end
    if SocialsMicroButton and QuestLogMicroButton then
        SocialsMicroButton:ClearAllPoints()
        SocialsMicroButton:SetPoint("BOTTOMLEFT", QuestLogMicroButton, "BOTTOMRIGHT", -3, 0)
    end
end

local function DockBags()
    for i = 1, #BAGS do
        local b = _G[BAGS[i]]
        if b then b:SetParent(bags) end
    end
    if MainMenuBarBackpackButton then
        MainMenuBarBackpackButton:ClearAllPoints()
        MainMenuBarBackpackButton:SetPoint("BOTTOMRIGHT", bags, "BOTTOMRIGHT", 0, 0)
    end
end

DockMicro()
DockBags()
if type(VehicleMenuBar_MoveMicroButtons) == "function" then
    hooksecurefunc("VehicleMenuBar_MoveMicroButtons", DockMicro)
end
