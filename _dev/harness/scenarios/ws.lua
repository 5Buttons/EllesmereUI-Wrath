-- EllesmereUI 3.3.5 port, PLAN step 15d: Blizzard window skins (WindowEngine + 3.3.5 packs).
-- Opens every skinned 3.3.5 window (load-on-demand ones after LoadAddOn), checks the shell,
-- the faded art and the tabs, then opens the Window Skins options page.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/ws.lua
local WINDOWS = {
    { "MerchantFrame" }, { "MailFrame" }, { "OpenMailFrame" }, { "TradeFrame" },
    { "GossipFrame" }, { "QuestFrame" }, { "QuestLogFrame" }, { "ItemTextFrame" },
    { "DressUpFrame" }, { "PetStableFrame" }, { "SpellBookFrame" },
    { "PlayerTalentFrame", "Blizzard_TalentUI" }, { "ClassTrainerFrame", "Blizzard_TrainerUI" },
    { "MacroFrame", "Blizzard_MacroUI" }, { "TradeSkillFrame", "Blizzard_TradeSkillUI" },
    { "ItemSocketingFrame", "Blizzard_ItemSocketingUI" }, { "AuctionFrame", "Blizzard_AuctionUI" },
    { "AchievementFrame", "Blizzard_AchievementUI" }, { "CalendarFrame", "Blizzard_Calendar" },
    { "CharacterFrame" }, { "FriendsFrame" }, { "PVPParentFrame" }, { "LFDParentFrame" },
    { "LFRParentFrame" }, { "GameMenuFrame", full = true },
}
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales",
               "EllesmereUIBlizzardSkin" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIBlizzardSkin" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Hunter", classFile = "HUNTER", classId = 3,
               race = "Orc", raceFile = "Orc", level = 80 },
    run = function(H)
        local G = H.G
        local EUI = G.EllesmereUI
        H.phase = "after login"
        H.run(3)
        H.expect(not G.EUI_CLIENT_BLOCKED, "a stale-parent guard blocked every EUI addon after it")
        local ns = H.addonByName.ellesmereuiblizzardskin.ns
        local WSkin = ns.WSkin
        H.expect(WSkin ~= nil, "the window engine did not load")
        if not WSkin then return end

        for _, w in ipairs(WINDOWS) do
            local name, addon = w[1], w[2]
            H.phase = "window " .. name
            if addon then H.call(G.LoadAddOn, addon) end
            H.run(0.2)
            local f = G[name]
            H.expect(f ~= nil, name .. " does not exist")
            if f then
                H.call(G.ShowUIPanel, f)
                H.run(0.3)
                local d = WSkin.FFD[f]
                H.expect(d and d.bg, name .. " has no shell")
                if d and d.bg then
                    local l = d.bg:GetLeft() and (d.bg:GetLeft() - f:GetLeft()) or -1
                    H.out(("  %-20s shell inset left %d, %s"):format(name, l, tostring(d.topBar ~= nil)))
                    H.expect(w.full or l > 0, name .. " shell not laid on the visible panel")
                end
                -- no Blizzard quadrant art left visible on the window itself
                local shown = 0
                for _, r in ipairs({ f:GetRegions() }) do
                    if r:GetObjectType() == "Texture" and r:IsShown() and r:GetAlpha() > 0 then
                        local p = r:GetTexture()
                        if type(p) == "string" and p:lower():find("interface\\", 1, true)
                            and not p:lower():find("ellesmereui", 1, true) then
                            shown = shown + 1
                            H.out("    still drawn: " .. p)
                        end
                    end
                end
                H.expect(shown == 0, name .. " keeps " .. shown .. " Blizzard textures")
                H.call(G.HideUIPanel, f)
                H.run(0.2)
            end
        end

        H.phase = "achievement rows"
        local rows = G.AchievementFrameAchievementsContainer and G.AchievementFrameAchievementsContainer.buttons
        local row = rows and rows[1]
        H.out("  achievement rows: " .. tostring(rows and #rows))
        if row then
            H.expect(WSkin.FFD[row] and WSkin.FFD[row].border, "achievement row has no house border")
            H.expect(not row:GetBackdrop(), "achievement row keeps its tooltip border")
            H.expect(G[row:GetName() .. "Background"]:GetAlpha() == 0, "achievement row keeps its parchment")
        end
        H.expect(not G.AchievementFrame:GetBackdrop(), "achievement frame keeps its wood border")
        -- close X drawn (uitools-icon-close has a 3.3.5 file) and the active
        -- bottom tab lighter than the other (2026-12-09 report)
        local xd = WSkin.FFD[G.AchievementFrameCloseButton]
        H.expect(xd and xd.x and xd.x:GetTexture(), "achievement close button draws no X")
        local _, _, _, cx, cy = G.AchievementFrameCloseButton:GetPoint(1)
        H.expect(cy == 32, "achievement close X not at the shell top (" .. tostring(cy) .. ")")
        G.ShowUIPanel(G.AchievementFrame)
        H.call(G.AchievementFrameTab_OnClick, 2)
        local t1, t2 = WSkin.FFD[G.AchievementFrameTab1], WSkin.FFD[G.AchievementFrameTab2]
        H.expect(t2.selOverride and not t1.selOverride, "achievement tab selection not tracked")
        H.expect(t2.painted == true and t1.painted == false, "active achievement tab not painted lighter")
        H.call(G.AchievementFrameTab_OnClick, 1)
        H.call(G.HideUIPanel, G.AchievementFrame)
        -- the retail pack's look (2026-12-09 screenshot): bordered category rows,
        -- flat accent bars, no black (parchment) text
        local cat = G.AchievementFrameCategoriesContainer and G.AchievementFrameCategoriesContainer.buttons
        cat = cat and cat[1]
        -- (the harness has no achievement categories: Blizzard makes no buttons there)
        if cat then H.expect(WSkin.FFD[cat] and WSkin.FFD[cat].catRow, "achievement category rows not skinned") end
        local bar = G.AchievementFrameSummaryCategoriesCategory1
        local bt = bar and bar:GetStatusBarTexture()
        H.expect(bt and tostring(bt:GetTexture()):lower():find("white8x8", 1, true), "summary bar keeps Blizzard's bar texture")
        local sum = G.AchievementFrameSummaryAchievement1
        if sum and sum.description then
            sum.description:SetTextColor(0, 0, 0, 1)
            local r = sum.description:GetTextColor()
            H.expect(r > 0.5, "summary description stays black (" .. tostring(r) .. ")")
        end

        H.phase = "calendar panels"
        for _, n in ipairs({ "CalendarCreateEventFrame", "CalendarViewEventFrame", "CalendarViewHolidayFrame" }) do
            local d = WSkin.FFD[G[n]]
            H.expect(d and d.bg, n .. " has no shell")
            H.expect(not (d and d.plate), n .. " got a plate under its shell")
        end

        H.phase = "micro menu + bag bar"
        -- retail art (DragonUI's sheets): 32x40 buttons on the dark slot
        for _, n in ipairs({ "CharacterMicroButton", "SpellbookMicroButton", "PVPMicroButton", "HelpMicroButton" }) do
            local d = WSkin.FFD[G[n]]
            H.expect(d and d.slot, n .. " has no slot")
            H.expect(G[n]:GetWidth() == 32 and G[n]:GetHeight() == 40, n .. " not 32x40")
        end
        local nt = G.SpellbookMicroButton:GetNormalTexture()
        H.expect(tostring(nt:GetTexture()):lower():find("uimicromenu2x", 1, true), "spellbook keeps 3.3.5 art")
        H.expect(G.CharacterMicroButton:GetNormalTexture():GetAlpha() == 0, "character micro ring still drawn")
        H.expect(G.PVPMicroButtonTexture:GetAlpha() == 0, "3.3.5 pvp crest still drawn")
        H.call(G.PVPMicroButton_SetNormal)
        H.expect(G.PVPMicroButtonTexture:GetAlpha() == 0, "3.3.5 pvp crest back after SetNormal")
        H.expect(G.MainMenuBarBackpackButton:GetWidth() == 50, "backpack not retail size")
        local ic = G.MainMenuBarBackpackButtonIconTexture
        H.expect(tostring(ic:GetTexture()):lower():find("bagslots2x", 1, true), "backpack keeps 3.3.5 icon")
        H.expect(WSkin.FFD[G.CharacterBag0Slot] and WSkin.FFD[G.CharacterBag0Slot].ring, "bag slot has no ring")
        H.expect(G.CharacterBag0Slot:GetNormalTexture():GetAlpha() == 0, "bag slot keeps its 3.3.5 ring")
        H.expect(tostring(G.KeyRingButton:GetNormalTexture():GetTexture()):lower():find("bagslots2key", 1, true), "keyring keeps 3.3.5 art")
        if G.EABBagBar then H.expect(G.EABBagBar:GetWidth() == 188, "bag dock not resized") end
        local fold = WSkin.FFD[G.MainMenuBarBackpackButton].fold
        H.expect(fold and fold:IsShown(), "bag fold arrow missing")
        if fold then
            H.call(fold:GetScript("OnClick"), fold)
            H.expect(G.CharacterBag0Slot:GetAlpha() == 0, "fold arrow does not fold the bags")
            H.call(fold:GetScript("OnClick"), fold)
            H.expect(G.CharacterBag0Slot:GetAlpha() == 1, "fold arrow does not open the bags")
        end

        H.phase = "game menu size"
        H.call(G.ShowUIPanel, G.GameMenuFrame)
        H.run(0.2)
        H.expect(G.GameMenuButtonOptions:GetWidth() == 210, "game menu buttons not retail size")
        H.expect(G.GameMenuFrame:GetWidth() == 258, "game menu frame not widened")
        H.out("  game menu height " .. G.GameMenuFrame:GetHeight())
        H.expect(G.GameMenuFrame:GetHeight() > 300, "game menu frame not grown")
        H.call(G.HideUIPanel, G.GameMenuFrame)
        H.run(0.2)

        H.phase = "friends tabs"
        H.call(G.ToggleFriendsFrame, 1)
        H.run(0.3)
        local ft = WSkin.FFD[G.FriendsTabHeaderTab1]
        H.expect(ft and ft.underline, "friends header tabs not skinned")
        H.call(G.ToggleFriendsFrame, 1)
        H.run(0.2)

        H.phase = "tabs"
        H.call(G.ShowUIPanel, G.MerchantFrame)
        H.run(0.2)
        H.call(G.PanelTemplates_SetTab, G.MerchantFrame, 2)
        H.run(0.2)
        local t1, t2 = WSkin.FFD[G.MerchantFrameTab1], WSkin.FFD[G.MerchantFrameTab2]
        H.expect(t1 and t1.underline and t2 and t2.underline, "merchant tabs not skinned")
        if t2 and t2.underline then
            H.expect(t2.underline:IsShown() and not t1.underline:IsShown(), "tab selection not followed")
        end
        H.call(G.HideUIPanel, G.MerchantFrame)

        H.phase = "spellbook scroll + close"
        H.call(G.ToggleSpellBook, "spell")
        H.run(0.3)
        H.expect(WSkin.FFD[G.SpellBookCloseButton] and WSkin.FFD[G.SpellBookCloseButton].x,
            "spell book close button not skinned")
        H.call(G.ToggleSpellBook, "spell")

        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        H.call(EUI.SelectModule, EUI, "EllesmereUIBlizzardSkin")
        H.run(0.3)
        H.call(EUI.SelectPage, EUI, "Blizzard Window Skins")
        H.run(0.5)
        local c = H.countVisibleText(G.EllesmereUIFrame)
        H.out("  window skins page texts: " .. c)
        H.expect(c >= 10, "window skins page shows only " .. c .. " texts")
        H.slash("/eui")
        H.phase = "idle"
        H.run(5)
    end,
}
