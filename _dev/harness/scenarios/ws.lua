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
               "EllesmereUIBlizzardSkin", "EllesmereUIFriends" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIBlizzardSkin", "EllesmereUIFriends" },
    -- savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    -- the user's WTF may set the charsheet card to Blizz Default; this scenario tests the EUI sheet
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF", edit = function(var, G)
        if var == "EllesmereUIDB" and G.EllesmereUIDB.blizzWindowSkinStyles then
            G.EllesmereUIDB.blizzWindowSkinStyles.charsheet = nil
        end
    end },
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

        -- a vendor with no items: Blizzard's MerchantFrame OnShow errors without one,
        -- and the skin now runs from a hook after it (first show)
        if G.GetMerchantNumItems() == nil then G.GetMerchantNumItems = function() return 0 end end

        -- PERF_AUDIT 1: these are skinned on their first show, not at login
        H.phase = "not built before first open"
        for _, name in ipairs({ "CharacterFrame", "FriendsFrame", "MailFrame", "MerchantFrame" }) do
            local d = WSkin.FFD[G[name]]
            H.expect(not (d and d.bg), name .. " skinned at login")
        end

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

        H.phase = "achievement search and points"
        -- H.expect(G.AchievementFrameHeaderShield:GetAlpha() == 0, "points shield still drawn")
        H.expect(G.AchievementFrameHeaderShield:GetAlpha() > 0, "points shield hidden (the MoP header keeps it)")
        G.AchievementFrameHeaderPoints:SetText(24910)
        H.expect(G.AchievementFrameHeaderPoints:GetText() == "24,910",
            "points not formatted: " .. tostring(G.AchievementFrameHeaderPoints:GetText()))
        local eb = G.EUIAchievementSearchBox
        H.expect(eb, "no achievement search box")
        if eb then
            local oldList, oldNum, oldInfo = G.GetCategoryList, G.GetCategoryNumAchievements, G.GetAchievementInfo
            G.GetCategoryList = function() return { 92, 96 } end
            G.GetCategoryNumAchievements = function() return 2, 1 end
            G.GetAchievementInfo = function(cat, i)
                local names = { [92] = { "Shutout", "Nerf Engineering" }, [96] = { "Justly Rewarded", "Three Car Garage" } }
                return cat * 10 + i, names[cat][i], 10, i == 1, 1, 1, 9, "", 0, "Interface\\Icons\\INV_Misc_QuestionMark"
            end
            H.call(eb.SetText, eb, "car")
            H.call(eb.Refresh)
            local n = 0
            for _, c in ipairs({ eb:GetChildren() }) do
                if c:GetObjectType() == "Frame" and c:IsShown() then
                    for _, r in ipairs({ c:GetChildren() }) do if r:GetObjectType() == "Button" and r:IsShown() then n = n + 1 end end
                end
            end
            H.out("  search 'car': " .. n .. " result(s)")
            H.expect(n == 1, "search did not find exactly Three Car Garage (" .. n .. ")")
            H.call(eb.SetText, eb, "")
            H.call(eb.Refresh)
            G.GetCategoryList, G.GetCategoryNumAchievements, G.GetAchievementInfo = oldList, oldNum, oldInfo
        end

        H.phase = "achievement rows"
        local rows = G.AchievementFrameAchievementsContainer and G.AchievementFrameAchievementsContainer.buttons
        local row = rows and rows[1]
        H.out("  achievement rows: " .. tostring(rows and #rows))
        for i, b in ipairs(rows or {}) do
            H.expect(b.icon.frame:GetAlpha() == 0, "achievement row " .. i .. " keeps its bronze icon frame")
        end
        if row then
            H.expect(WSkin.FFD[row] and WSkin.FFD[row].border, "achievement row has no house border")
            H.expect(not row:GetBackdrop(), "achievement row keeps its tooltip border")
            H.expect(G[row:GetName() .. "Background"]:GetAlpha() == 0, "achievement row keeps its parchment")
            H.expect(row.icon.frame:GetAlpha() == 0, "achievement icon keeps its bronze frame")
            H.call(row.icon.Desaturate, row.icon)
            H.expect(row.icon.texture:IsDesaturated(), "unearned achievement icon not grey")
            H.call(row.icon.Saturate, row.icon)
            H.expect(not row.icon.texture:IsDesaturated(), "earned achievement icon still grey")
            H.call(row.Saturate, row)
            local lr, lg, lb = row.label:GetTextColor()
            -- H.expect(lr > 0.9 and lb < 0.1, "earned achievement title not gold")
            H.expect(lr > 0.9 and lg > 0.8 and lb < 0.4, "earned achievement title not gold")   -- retail 1/0.85/0.35
            H.expect(select(1, row.description:GetTextColor()) > 0.9, "earned achievement text not white")
            H.call(row.Desaturate, row)
            H.expect(select(1, row.label:GetTextColor()) < 0.7, "unearned achievement title not grey")
            -- MoP look: dim gold title, white description
            local ur, ug, ub = row.label:GetTextColor()
            H.expect(ur > ub + 0.2, "unearned achievement title not dim gold")
            H.expect(select(1, row.description:GetTextColor()) > 0.9, "unearned achievement text not white")
        end
        H.expect(not G.AchievementFrame:GetBackdrop(), "achievement frame keeps its wood border")
        -- close X drawn (uitools-icon-close has a 3.3.5 file) and the active
        -- bottom tab lighter than the other (2026-12-09 report)
        local xd = WSkin.FFD[G.AchievementFrameCloseButton]
        H.expect(xd and xd.x and xd.x:GetTexture(), "achievement close button draws no X")
        local _, _, _, cx, cy = G.AchievementFrameCloseButton:GetPoint(1)
        -- H.expect(cy == 32, "achievement close X not at the shell top (" .. tostring(cy) .. ")")
        H.expect(cy == 6, "achievement close X not at the shell top (" .. tostring(cy) .. ")")
        -- MoP layout: header plate above the shell, slim scroll bars
        local hp = WSkin.FFD[G.AchievementFrameHeader] and WSkin.FFD[G.AchievementFrameHeader].plate
        H.expect(hp, "achievement header has no plate")
        -- local _, _, _, _, hy = G.AchievementFrameHeader:GetPoint(1)
        -- H.expect(hy == 5, "achievement header not lifted above the shell (" .. tostring(hy) .. ")")
        if hp then
            local _, rel, _, _, py = hp:GetPoint(1)
            H.expect(rel == G.AchievementFrame and py == 7, "header plate not on the shell's top edge")
            local _, trel = G.AchievementFrameHeaderTitle:GetPoint(1)
            H.expect(trel == hp, "achievement title not inside its plate")
        end
        local th = G.AchievementFrameAchievementsContainerScrollBar:GetThumbTexture()
        H.expect(th and th:GetWidth() == 4, "achievement scroll thumb not slim")
        G.ShowUIPanel(G.AchievementFrame)
        H.call(G.AchievementFrameTab2:GetScript("OnClick"), G.AchievementFrameTab2, "LeftButton")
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
            -- the fold state is saved: start from either (the WTF may hold folded bags)
            if G.CharacterBag0Slot:GetAlpha() == 0 then H.call(fold:GetScript("OnClick"), fold) end
            H.expect(G.CharacterBag0Slot:GetAlpha() == 1, "fold arrow does not open the bags")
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

        H.phase = "modern character sheet"
        H.call(G.HideUIPanel, G.CharacterFrame)
        H.call(G.ToggleCharacter, "PaperDollFrame")
        H.run(0.3)
        H.out("  paperdoll shown " .. tostring(G.PaperDollFrame:IsVisible()) .. " wide " .. tostring(ns.CharSheet335 and ns.CharSheet335.IsWide()))
        H.out("  character frame " .. G.CharacterFrame:GetWidth() .. "x" .. G.CharacterFrame:GetHeight())
        H.expect(G.CharacterFrame:GetWidth() == 663, "character frame not widened for the paper doll")
        local _, _, _, hx = G.CharacterHeadSlot:GetPoint(1)
        H.expect(hx == 25, "head slot not in the left column (" .. tostring(hx) .. ")")
        local lbl = G.EUICharSheet335PLAYERSTAT_BASE_STATS1Label
        H.out("  first stat: " .. tostring(lbl and lbl:GetText()) .. " = "
            .. tostring(G.EUICharSheet335PLAYERSTAT_BASE_STATS1StatText and G.EUICharSheet335PLAYERSTAT_BASE_STATS1StatText:GetText()))
        H.expect(lbl and lbl:GetText() and not lbl:GetText():find(":$"), "attribute rows not filled")
        H.expect(G.CharacterAttributesFrame:GetAlpha() == 0, "3.3.5 stat block still drawn")
        for _, r in ipairs({ G.PaperDollFrame:GetRegions() }) do
            if r:GetObjectType() == "Texture" then H.expect(r:GetAlpha() == 0, "paper doll art still drawn: " .. tostring(r:GetTexture())) end
        end
        H.expect(G.CharacterModelFrameRotateLeftButton:GetAlpha() == 0, "model rotate buttons still drawn")
        for _, n in ipairs({ "EUICharacterTitlesScrollScrollBar", "EUICharacterEquipmentScrollScrollBar" }) do
            H.expect(G[n] and G[n]:GetWidth() == 8, n .. " not the minimal scroll bar")
        end
        -- slot readout: gem fields are enchant ids, the icon must come through GetItemGem
        do
            local CR = EUI._CharSheetReadout
            H.expect(CR ~= nil, "character sheet readout handle missing")
            local oLink, oGem, oIcon = G.GetInventoryItemLink, G.GetItemGem, G.GetItemIcon
            G.GetInventoryItemLink = function(u, slot)
                if slot == G.CharacterHeadSlot:GetID() then return "|cffa335ee|Hitem:40000:0:3621:0:0:0:0:0:80|h[Helm]|h|r" end
                return oLink(u, slot)
            end
            G.GetItemGem = function(link, i)
                if i == 1 and link:find("item:40000:0:3621") then return "Gem", "|cff0070dd|Hitem:41285:0:0:0:0:0:0:0:80|h[Gem]|h|r" end
            end
            G.GetItemIcon = function(x)
                if type(x) == "string" and x:find("item:41285") then return "Interface\\Icons\\INV_Jewelcrafting_ShadowsongAmethyst_02" end
                return oIcon and oIcon(x)
            end
            local function GemShown()
                for _, c in ipairs({ G.CharacterHeadSlot:GetChildren() }) do
                    for _, r in ipairs({ c:GetRegions() }) do
                        if r:GetObjectType() == "Texture" and r:GetTexture() == "Interface\\Icons\\INV_Jewelcrafting_ShadowsongAmethyst_02" then
                            return c:IsShown()
                        end
                    end
                end
                return false
            end
            if CR then
                H.call(CR.Set, "showGems", true)   -- builds the scan tooltip
                -- the harness tooltip has no item cache: give the fake helm a name line
                local tip = G.EUICharSheetScanTooltip
                H.expect(tip ~= nil, "scan tooltip not built")
                if tip then
                    local oSet = tip.SetHyperlink
                    tip.SetHyperlink = function(self, l)
                        oSet(self, l)
                        if l:find("item:40000") and self:NumLines() == 0 then self:AddLine("Helm") end
                    end
                end
                H.call(CR.Set, "showGems", true)
                H.expect(GemShown(), "gem icon not taken through GetItemGem")
                H.call(CR.Set, "showGems", false)
                H.expect(not GemShown(), "Show Gems off still draws the gem")
                H.expect(CR.Get("showGems") == false, "showGems not stored")
                H.call(CR.Set, "showGems", true)
            end
            G.GetInventoryItemLink, G.GetItemGem, G.GetItemIcon = oLink, oGem, oIcon
        end
        -- equipment sets (2026-12-10): a click selects, Equip / double click equip,
        -- New Set opens Blizzard's popup; nothing equips on a plain click
        do
            local oNum, oInfo, oEquip = G.GetNumEquipmentSets, G.GetEquipmentSetInfo, G.EquipmentManager_EquipSet
            local equipped
            G.GetNumEquipmentSets = function() return 2 end
            G.GetEquipmentSetInfo = function(i)
                if i == 1 then return "holy", "Interface\\Icons\\Spell_Holy_HolyBolt", 1 end
                if i == 2 then return "ret", "Interface\\Icons\\Spell_Holy_AuraOfLight", 2 end
            end
            G.EquipmentManager_EquipSet = function(n) equipped = n end
            local pane = ns.CharSheet335.Side().equipment
            H.call(pane.Update)
            local rows = pane.buttons
            H.expect(rows[3] and rows[3]:IsShown() and rows[3].isNew, "no New Set row after the sets")
            H.expect(not pane.equip:IsEnabled() or pane.equip:IsEnabled() == 0, "Equip enabled with nothing selected")
            H.call(rows[2]:GetScript("OnClick"), rows[2], "LeftButton")
            H.expect(equipped == nil, "a plain click equipped the set")
            H.expect(pane.selected == "ret" and rows[2].sel:IsShown(), "click did not select the set")
            H.call(pane.equip:GetScript("OnClick"), pane.equip)
            H.expect(equipped == "ret", "Equip did not equip the selected set")
            equipped = nil
            H.call(rows[1]:GetScript("OnDoubleClick"), rows[1])
            H.expect(equipped == "holy", "double click did not equip")
            H.call(rows[3]:GetScript("OnClick"), rows[3], "LeftButton")
            H.run(0.2)
            H.expect(G.GearManagerDialogPopup:IsShown(), "New Set did not open the name / icon popup")
            local pop = G.GearManagerDialogPopup
            H.out(("  popup right %.0f, cancel right %.0f, okay left %.0f"):format(pop:GetRight(),
                G.GearManagerDialogPopupCancel:GetRight(), G.GearManagerDialogPopupOkay:GetLeft()))
            H.expect(G.GearManagerDialogPopupCancel:GetRight() <= pop:GetRight() - 39,
                "Cancel past the popup shell's right edge")
            H.expect(G.GearManagerDialogPopupOkay:GetLeft() >= pop:GetLeft() + 5, "Okay past the shell's left edge")
            G.GearManagerDialog:Hide()
            G.GetNumEquipmentSets, G.GetEquipmentSetInfo, G.EquipmentManager_EquipSet = oNum, oInfo, oEquip
            H.call(pane.Update)
        end
        H.call(G.ToggleCharacter, "ReputationFrame")
        H.run(0.3)
        H.expect(G.CharacterFrame:GetWidth() == 384, "character frame stays wide on reputation")
        -- the minimal bars keep their art (a second skin pass faded it, 2026-12-10)
        local function probe(n)
            local sb = G[n]
            H.expect(sb and sb:GetWidth() == 8, n .. " not the minimal scroll bar")
            for _, r in ipairs(sb and { sb:GetRegions() } or {}) do
                local f = r:GetTexture()
                if type(f) == "string" and f:find("retail335", 1, true) then
                    H.expect(r:GetAlpha() == 1, n .. " art faded: " .. f)
                end
            end
        end

        probe("ReputationListScrollFrameScrollBar")
        H.phase = "narrow character tabs"
        H.expect(G.ReputationBar1ReputationBarLeftTexture:GetAlpha() == 0, "reputation bar caps still drawn")
        H.expect((G.ReputationBar2ReputationBar:GetStatusBarTexture():GetTexture() or ""):find("WHITE8X8", 1, true),
            "reputation bar not flat: " .. tostring(G.ReputationBar2ReputationBar:GetStatusBarTexture():GetTexture()))
        H.expect(G.ReputationBar1ExpandOrCollapseButton:GetNormalTexture():GetAlpha() == 0, "reputation +/- art still drawn")
        H.out("  rep row 1: " .. tostring(G.ReputationBar1FactionName:GetText()) .. " font " .. tostring(select(2, G.ReputationBar1FactionName:GetFont())))
        H.call(G.ToggleCharacter, "SkillFrame")
        H.run(0.3)
        H.out("  skill row 2: " .. tostring(G.SkillRankFrame2SkillName:GetText()) .. " shown " .. tostring(G.SkillRankFrame2:IsShown()))
        H.expect(G.SkillRankFrame2BorderNormal:GetAlpha() == 0, "skill bar border still drawn")
        H.expect(G.SkillTypeLabel1:GetNormalTexture():GetAlpha() == 0, "skill header +/- art still drawn")
        local r, g, b, a = G.SkillRankFrame2:GetStatusBarColor()
        H.expect(a == 0.85, "skill fill not repainted (" .. tostring(a) .. ")")
        probe("SkillListScrollFrameScrollBar"); probe("SkillDetailScrollFrameScrollBar")
        H.call(G.LoadAddOn, "Blizzard_TokenUI")
        H.call(G.ToggleCharacter, "TokenFrame")
        H.run(0.3)
        local tb = G.TokenFrameContainer and G.TokenFrameContainer.buttons and G.TokenFrameContainer.buttons[2]
        H.out("  token row 2: " .. tostring(tb and tb.name:GetText()) .. " shown " .. tostring(tb and tb:IsShown()))
        H.expect(tb and (tb.highlight:GetTexture() or ""):find("WHITE8X8", 1, true), "token highlight not flat")
        H.expect(G.TokenFrameContainerButton1CategoryLeft:GetAlpha() == 0, "token header art still drawn")
        probe("TokenFrameContainerScrollBar")
        H.call(G.ToggleCharacter, "PaperDollFrame")
        H.run(0.3)
        H.expect(G.CharacterFrame:GetWidth() == 663, "character frame not wide again")
        H.call(G.HideUIPanel, G.CharacterFrame)
        H.run(0.2)

        H.phase = "addon list"
        local AM = ns.AddonManager335
        H.expect(AM and G.GameMenuButtonEUIAddons, "no AddOns game menu button")
        if AM then
            H.call(G.ShowUIPanel, G.GameMenuFrame)
            H.run(0.2)
            local mb = G.GameMenuButtonEUIAddons
            local _, rel = mb:GetPoint(1)
            H.expect(rel == G.GameMenuButtonMacros, "AddOns button not under Macros")
            H.expect(mb:GetWidth() == 210, "AddOns button not retail size (" .. mb:GetWidth() .. ")")
            for _, c in ipairs({ G.GameMenuFrame:GetChildren() }) do
                if c ~= mb and c:GetObjectType() == "Button" and c:IsShown() and c:GetNumPoints() > 0 then
                    local _, r2 = c:GetPoint(1)
                    H.expect(r2 ~= G.GameMenuButtonMacros, "two buttons hang under Macros: " .. tostring(c:GetName()))
                end
            end
            H.call(mb:GetScript("OnClick"), mb)
            H.run(0.2)
            local lf = G.EUIAddonListFrame
            H.expect(lf:IsShown() and not G.GameMenuFrame:IsShown(), "AddOns button did not open the list")
            H.expect(G.EUIAddonListFrameScrollScrollBar:GetWidth() == 8, "addon list scroll bar not the minimal one")
            local row = G.EUIAddonListFrameRow1
            H.out("  addon row 1: " .. tostring(row.text:GetText()) .. " [" .. tostring(row.status:GetText()) .. "], okay: " .. tostring(G.EUIAddonListFrameOkay:GetText()))
            H.expect(row:IsShown() and row.text:GetText(), "addon list empty")
            local tick = row.check:GetCheckedTexture()
            H.expect(tick and (tick:GetTexture() or ""):find("checkbox-minimal", 1, true), "addon rows have no tick art")
            G.EUIAddonListFrameSearch:SetText("zzzz")
            H.expect(not G.EUIAddonListFrameRow1:IsShown(), "addon search does not filter")
            G.EUIAddonListFrameSearch:SetText("")
            -- untick the first unprotected one: Okay turns into Reload, Cancel undoes it
            local target
            for r = 1, 15 do
                local rr = G["EUIAddonListFrameRow" .. r]
                if rr:IsShown() and G.EUI_COMPAT.Enabled(rr.check) and rr.check:GetChecked() then target = rr break end
            end
            if target then
                local idx = target.index
                target.check:SetChecked(false)
                H.call(target.check:GetScript("OnClick"), target.check)
                H.expect(not select(4, G.GetAddOnInfo(idx)), "unticking did not disable the addon")
                H.expect(G.EUIAddonListFrameOkay:GetText() ~= G.OKAY, "Okay not turned into Reload")
                H.call(G.EUIAddonListFrameCancel:GetScript("OnClick"), G.EUIAddonListFrameCancel)
                H.expect(select(4, G.GetAddOnInfo(idx)), "Cancel did not restore the addon")
            else
                H.expect(false, "no enabled unprotected addon row to test")
            end
        end
        H.run(0.2)

        H.phase = "mounts and pets"
        local CO = ns.Collections335
        H.expect(CO and G.EUICollectionsFrame, "no collections window")
        if CO then
            H.expect(G.EUICollectionsMicroButton:IsShown(), "collections micro button hidden")
            local _, rel = G.MainMenuMicroButton:GetPoint(1)
            H.expect(rel == G.EUICollectionsMicroButton, "game menu button not chained after collections")
            H.call(G.EUICollectionsMicroButton:GetScript("OnClick"), G.EUICollectionsMicroButton)
            H.run(0.2)
            H.expect(G.EUICollectionsFrame:IsShown(), "micro button did not open the window")
            H.expect(G.EUICollectionsFrameScrollScrollBar:GetWidth() == 8, "collections scroll bar not the minimal one")
            H.expect(G.ReputationListScrollFrameScrollBar:GetWidth() == 8, "reputation scroll bar not the minimal one")
            H.out("  row 1: " .. tostring(G.EUICollectionsFrameRow1.name:GetText()) .. ", row 2: "
                .. tostring(G.EUICollectionsFrameRow2.name:GetText()) .. ", summon: " .. tostring(G.EUICollectionsFrameSummon:GetText()))
            H.expect(G.EUICollectionsFrameRow1.name:GetText() == "Red Proto-Drake", "mounts not sorted by name")
            -- the active mount is the default selection: the button dismisses
            H.call(G.EUICollectionsFrameSummon:GetScript("OnClick"), G.EUICollectionsFrameSummon)
            H.expect(H.companionCalls[#H.companionCalls] == "MOUNT:dismiss", "summon on the active mount did not dismiss")
            -- favourite the frostwolf: it goes first
            H.call(G.EUICollectionsFrameRow2:GetScript("OnClick"), G.EUICollectionsFrameRow2, "RightButton")
            H.expect(G.EUICollectionsFrameRow1.name:GetText() == "Swift Frostwolf", "favourite not listed first")
            H.call(G.EUICollectionsFrameRandom:GetScript("OnClick"), G.EUICollectionsFrameRandom)
            H.expect(H.companionCalls[#H.companionCalls] == "MOUNT:1", "random favourite did not call the favourite")
            CO.ToggleFavorite("MOUNT", 28302)
            -- move filter: All -> Ground (Frostwolf only) -> Flying (Proto-Drake only) -> All
            local mf = G.EUICollectionsFrameMoveFilter
            H.expect(mf and mf:IsShown(), "no Ground/Flying filter on the mounts tab")
            if mf then
                H.call(mf:GetScript("OnClick"), mf)
                H.expect(G.EUICollectionsFrameRow1.name:GetText() == "Swift Frostwolf"
                    and not G.EUICollectionsFrameRow2:IsShown(), "Ground filter wrong")
                H.call(mf:GetScript("OnClick"), mf)
                H.expect(G.EUICollectionsFrameRow1.name:GetText() == "Red Proto-Drake"
                    and not G.EUICollectionsFrameRow2:IsShown(), "Flying filter wrong")
                H.call(mf:GetScript("OnClick"), mf)
                H.expect(G.EUICollectionsFrameRow2:IsShown(), "All does not show both mounts again")
            end
            H.call(G.EUICollectionsFrameTab2:GetScript("OnClick"), G.EUICollectionsFrameTab2)
            H.expect(not (mf and mf:IsShown()), "Ground/Flying filter shown on the pets tab")
            H.expect(G.EUICollectionsFrameRow1.name:GetText() == "Black Tabby Cat", "pets tab shows no pets")
            G.EUICollectionsFrameSearch:SetText("zzz")
            H.expect(not G.EUICollectionsFrameRow1:IsShown(), "search does not filter")
            G.EUICollectionsFrameSearch:SetText("")
            H.expect(WSkin.FFD[G.EUICollectionsFrameTab1] and WSkin.FFD[G.EUICollectionsFrameTab1].bg, "collections tabs not skinned")
            H.call(G.HideUIPanel, G.EUICollectionsFrame)
            H.expect(not G.CharacterFrameTab2:IsShown(), "character Pets tab still shown (no combat pet)")
        end
        H.run(0.2)

        H.phase = "talents (DragonUI port)"
        local TN = ns.DUI and ns.DUI.TalentModule and ns.DUI.TalentModule.ns
        H.expect(TN and TN.win and G.EUI_TalentFrame, "talent window not built")
        if TN and TN.win then
            H.call(G.TalentMicroButton:GetScript("OnClick"), G.TalentMicroButton)
            H.run(0.3)
            H.out("  talent window shown: " .. tostring(G.EUI_TalentFrame:IsShown()) .. ", level " .. tostring(G.UnitLevel("player")))
            H.expect(G.EUI_TalentFrame:IsShown(), "talent micro button did not open the window")
            H.expect(not TN.portrait:IsShown(), "talent window still shows the class portrait")
            -- the class background survives the EUI shell's fades (art host child)
            H.expect(TN.classArt:GetTexture() and TN.classArt:GetAlpha() == 1 and TN.classArt:IsShown(),
                "talent class background faded or missing: " .. tostring(TN.classArt:GetTexture()) .. " a=" .. tostring(TN.classArt:GetAlpha()))
            H.expect(WSkin.FFD[G.EUI_TalentFrameTab1] and WSkin.FFD[G.EUI_TalentFrameTab1].bg, "talent tabs not skinned")
            H.expect(G.EUI_TalentFrameTitleText:GetText() ~= nil, "talent title empty")
            H.call(TN.OpenGlyphs)
            H.run(0.3)
            H.call(TN.ToggleTalents)
            H.run(0.2)
            if TN.win:IsShown() then H.call(TN.ToggleTalents) end
            H.call(G.SlashCmdList.EUI_TALENTS)
            H.run(0.2)
            H.expect(G.EUI_TalentFrame:IsShown(), "/talents did not open the window")
            TN.viewGroup = 2
            H.call(TN.Repaint)
            H.run(0.2)
            H.call(G.EUI_TalentFrame.Hide, G.EUI_TalentFrame)
        end
        H.run(0.2)

        H.phase = "spellbook (DragonUI port)"
        local Book = ns.DUI and ns.DUI.SpellbookModule
        H.expect(Book and Book.applied and G.EUI_SpellbookFrame, "spell book not built")
        if Book and Book.applied then
            -- Blizzard's toggle (micro button / key outside the catcher) hands over to ours
            H.call(G.ToggleSpellBook, G.BOOKTYPE_SPELL)
            H.run(0.3)
            H.out("  spellbook shown: " .. tostring(G.EUI_SpellbookFrame:IsShown()) .. ", blizzard " .. tostring(G.SpellBookFrame:IsShown()))
            H.expect(G.EUI_SpellbookFrame:IsShown(), "Blizzard's book was not handed over")
            H.expect(not G.SpellBookFrame:IsShown(), "Blizzard's book still open")
            H.expect(G.EUI_SpellbookFrameTitleText:GetText() ~= nil, "spell book title empty")
            -- the page art survives the skin sweep ("spellbook-background" matched "-background")
            local pages, faded = 0, 0
            local function walk(f, depth)
                if depth > 6 then return end
                for _, r in ipairs({ f:GetRegions() }) do
                    local p = r.GetTexture and r:GetObjectType() == "Texture" and r:GetTexture()
                    if type(p) == "string" and p:find("spellbook-background", 1, true) then
                        pages = pages + 1
                        if r:GetAlpha() == 0 then faded = faded + 1 end
                    end
                end
                for _, c in ipairs({ f:GetChildren() }) do walk(c, depth + 1) end
            end
            walk(G.EUI_SpellbookFrame, 0)
            H.expect(pages > 0 and faded == 0, ("spell book pages faded: %d of %d"):format(faded, pages))
            if Book.search then
                Book.search:SetText("frost")
                H.run(0.2)
                Book.search:SetText("")
            end
            H.call(Book.CloseBook)
            H.run(0.2)
            H.expect(not G.EUI_SpellbookFrame:IsShown(), "spell book did not close")
            H.call(Book.OpenBook, true)
            H.run(0.2)
            H.call(Book.CloseBook)
        end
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

        -- Mail (EUI_Mail335): flat rows, no crest, white unread sender, boxed
        -- arrows, Open All empties every letter but the C.O.D. one.
        H.phase = "mail"
        H.call(G.ShowUIPanel, G.MailFrame)
        H.call(G.MailFrameTab_OnClick, nil, 1)
        H.call(G.InboxFrame_Update)
        H.run(0.2)
        do
            local row = G.MailItem1
            local crest = 0
            for _, r in ipairs({ row:GetRegions() }) do
                local p = r:GetObjectType() == "Texture" and r:IsShown() and r:GetTexture()
                if type(p) == "string" and p:find("MailItemBorder", 1, true) then crest = crest + 1 end
            end
            H.expect(crest == 0, "mail row still shows the MailItemBorder crest")
            local d = WSkin.FFD[row]
            H.expect(d and d.plate and d.plate:IsShown(), "filled mail row has no plate")
            local d4 = WSkin.FFD[G.MailItem4]
            H.expect(d4 and d4.plate and d4.plate:IsShown(), "empty mail row has no box (retail shows all seven)")
            local r, g, b = G.MailItem1Sender:GetTextColor()
            H.expect(r > 0.95 and g > 0.95 and b > 0.95, "unread sender is not white")
            H.expect(G.MailItem1ButtonSlot:GetAlpha() == 0, "empty-slot art under the mail icon")
            local pd = WSkin.FFD[G.InboxPrevPageButton]
            H.expect(pd and pd.block, "inbox page buttons not boxed")
            local labels = 0
            for _, rg in ipairs({ G.InboxNextPageButton:GetRegions() }) do
                if rg:GetObjectType() == "FontString" and rg:IsShown() then labels = labels + 1 end
            end
            H.expect(labels == 0, "NEXT label still beside the page button")
            local oa = G.EUIMailOpenAllButton
            H.expect(oa and oa:IsVisible(), "no Open All button")
            if oa then
                H.call(oa:GetScript("OnClick"), oa)
                H.run(5)
                H.out(("  open all: %d copper, %d items, %d letters left"):format(
                    H.mailTaken or 0, H.itemsTaken or 0, #H.mailbox))
                H.expect((H.mailTaken or 0) == 250000 and (H.itemsTaken or 0) == 2,
                    "Open All did not take the gold and both items")
                H.expect(#H.mailbox == 1 and H.mailbox[1].cod > 0, "Open All touched the C.O.D. letter")
            end
            H.call(G.MailFrameTab_OnClick, nil, 2)
            H.run(0.2)
            H.expect(WSkin.FFD[G.SendMailAttachment1] and WSkin.FFD[G.SendMailAttachment1].mail335,
                "send attachment slots not boxed")
            H.call(G.HideUIPanel, G.MailFrame)
            H.call(G.ShowUIPanel, G.OpenMailFrame)
            H.run(0.2)
            local nt = G.OpenMailAttachmentButton1:GetNormalTexture()
            H.expect(nt and nt:GetAlpha() == 0, "open-mail attachment keeps its quickslot art")
            H.call(G.HideUIPanel, G.OpenMailFrame)
        end

        -- Friends (EUI_Friends335): class icon, class-coloured name, status dot,
        -- last online for an offline friend from the cache.
        H.phase = "friends list"
        do
            G.EllesmereUIDB = G.EllesmereUIDB or {}
            G.EllesmereUIDB.friends335 = { [G.GetRealmName() or "?"] = {
                Kartanos = { 80, "MAGE", "Dalaran", G.time() - 3 * 86400 } } }
            H.call(G.ToggleFriendsFrame, 1)
            H.run(0.3)
            H.call(G.FriendsList_Update)
            H.run(0.2)
            do
                -- the status box on the tabs' left edge (2026-12-10, retail / Forever)
                local box = ns.WSkin.GetFFD(G.FriendsFrameStatusDropDown).box
                local t1 = G.FriendsTabHeaderTab1
                H.out(("  status box left %s, tabs left %.0f"):format(tostring(box and box:GetLeft()), t1:GetLeft()))
                H.expect(box and math.abs(box:GetLeft() - t1:GetLeft()) < 1, "status box not on the tabs' left edge")
                H.expect(box and box:GetBottom() >= t1:GetTop(), "status box overlaps the tabs")
            end
            local sf = G.FriendsFrameFriendsScrollFrame
            local on, off
            for _, b in ipairs(sf.buttons or {}) do
                if b:IsShown() and b.name:GetText() then
                    if b.name:GetText():find("Aertz", 1, true) then on = b end
                    if b.name:GetText():find("Kartanos", 1, true) then off = b end
                end
            end
            H.expect(on and off, "friend rows not filled")
            if on and off then
                local d = WSkin.FFD[on]
                H.expect(d and d.classIcon and d.classIcon:IsShown(), "online friend has no class icon")
                local c = G.RAID_CLASS_COLORS.WARLOCK
                local hex = ("|cff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255)
                H.expect(on.name:GetText():find(hex, 1, true), "online name not in class colour")
                H.expect(on.name:GetText():find(hex .. "Aertz, Level 80 Warlock", 1, true),
                    "level and class not in the class colour")
                H.expect(G.FriendsFrameOfflineHeader:GetAlpha() == 0, "offline divider art still shown")
                H.expect(on.status:GetTexture() == G.FRIENDS_TEXTURE_DND, "busy friend without the busy dot")
                local doff = WSkin.FFD[off]
                H.expect(doff and doff.classIcon:IsShown(), "offline friend lost the cached class icon")
                local info = off.info:GetText() or ""
                H.out("  offline info: " .. info .. " | online: " .. on.name:GetText())
                H.expect(info:find("Last online 3", 1, true), "offline friend shows no last online")
            end
            -- Friends List module settings: Class Icons off hides the icon
            local fr = G._EFR_DB and G._EFR_DB.profile and G._EFR_DB.profile.friends
            H.expect(fr ~= nil, "Friends List module settings missing (_EFR_DB)")
            if fr and on then
                fr.classIcons = false
                H.call(G.FriendsList_Update)
                H.run(0.1)
                H.expect(not WSkin.FFD[on].classIcon:IsShown(), "Class Icons off still shows the icon")
                fr.classIcons = true
                H.call(G.FriendsList_Update)
                -- auto-accept: an invite from a friend is taken, a stranger's is not
                local accepted = 0
                G.AcceptGroup = function() accepted = accepted + 1 end
                fr.autoAcceptFriendInvites = true
                H.call(G._EFR_SyncAutoAccept)
                H.fireEvent("PARTY_INVITE_REQUEST", "Aertz")
                H.fireEvent("PARTY_INVITE_REQUEST", "Stranger")
                H.run(0.1)
                H.expect(accepted == 1, "auto-accept: friend invites accepted " .. accepted .. " times (want 1)")
                fr.autoAcceptFriendInvites = false
                H.call(G._EFR_SyncAutoAccept)
            end
            H.call(G.ToggleFriendsFrame, 1)
        end

        -- 2026-12-10: achievement search clickable, quest text light, PvP / LFD art gone
        H.phase = "achievement search level"
        do
            local eb, hdr = G.EUIAchievementSearchBox, G.AchievementFrameHeader
            H.expect(eb and hdr and eb:GetFrameLevel() > hdr:GetFrameLevel(),
                "the search box sits under AchievementFrameHeader (clicks never reach it)")
        end
        -- 2026-12-10: the achievement/statistics panes' raised border-only
        -- frame took the sweep's black 0.3 plate and dimmed every row to 70%
        -- (fixed in Windows335 Backdrop()). Not testable here: the harness
        -- builds no XML <Backdrop>, so GetBackdrop is nil and Backdrop()
        -- never runs; verified in game.
        -- MoP-style statistics rows and comparison cards
        H.phase = "achievement stats and comparison"
        H.out("  phase: achievement stats and comparison")
        do
            local sc = G.AchievementFrameStatsContainer
            local btn = sc and sc.buttons and sc.buttons[1]
            H.expect(btn, "no statistics row buttons")
            if btn then
                H.call(G.AchievementFrameStats_SetHeader, btn, 130)
                H.expect(btn.left:GetAlpha() == 0 and btn.middle:GetAlpha() == 0, "stat header art still drawn")
                local d = WSkin.FFD[btn]
                H.expect(d and d.statPlate and d.statPlate:IsShown(), "stat header has no plate")
            end
            local cc = G.AchievementFrameComparisonContainer
            local row = cc and cc.buttons and cc.buttons[1]
            H.expect(row, "no comparison rows")
            H.out("  comparison row: " .. tostring(row and row.player and WSkin.FFD[row.player] and WSkin.FFD[row.player].compCard))
            if row then
                H.expect(WSkin.FFD[row.player] and WSkin.FFD[row.player].compCard, "comparison player card not skinned")
                H.expect(G[row.player:GetName() .. "Background"]:GetAlpha() == 0, "comparison card keeps its parchment")
                H.call(row.player.Saturate, row.player)
                local lr, lg, lb = row.player.label:GetTextColor()
                H.expect(lr > 0.9 and lg > 0.8 and lb < 0.4, "earned comparison title not gold")
                H.expect(row.friend.icon.frame:GetAlpha() == 0, "comparison friend icon keeps its bronze frame")
            end
            local cs = G.AchievementFrameComparisonStatsContainer
            local sb = cs and cs.buttons and cs.buttons[1]
            if sb then
                H.call(G.AchievementFrameComparisonStats_SetHeader, sb, 130)
                H.expect(sb.left2:GetAlpha() == 0, "comparison stat header art still drawn")
            end
        end
        H.phase = "quest text"
        do
            H.call(G.ShowUIPanel, G.QuestLogFrame)
            H.run(0.2)
            H.call(G.QuestInfo_Display, G.QUEST_TEMPLATE_LOG, G.QuestLogDetailScrollChildFrame, nil, nil, "Parchment")
            H.run(0.1)
            local r, g, b = G.QuestInfoDescriptionText:GetTextColor()
            H.out(("  quest description colour %.2f %.2f %.2f"):format(r, g, b))
            H.expect(r > 0.8 and g > 0.8 and b > 0.8, "quest description text still dark")
            local hr, hg, hb = G.QuestInfoTitleHeader:GetTextColor()
            H.expect(hr > 0.9 and hg > 0.7 and hb < 0.2, "quest title not gold")
            H.call(G.HideUIPanel, G.QuestLogFrame)
            H.run(0.2)
        end
        H.phase = "character stats scroll bar"
        do
            H.call(G.ShowUIPanel, G.CharacterFrame)
            H.run(0.3)
            local sc, bar = G.EUICharacterStatsScroll, G.EUICharacterStatsScrollScrollBar
            H.expect(sc and bar, "the stat column has no scroll bar")
            if sc and bar then
                local child = sc:GetScrollChild()
                local over = child:GetHeight() > sc:GetHeight() + 1
                H.out(("  stats %d in %d px, bar shown %s"):format(child:GetHeight(), sc:GetHeight(), tostring(bar:IsShown())))
                H.expect((bar:IsShown() and true or false) == over, "stat scroll bar shown " .. tostring(bar:IsShown()) .. " with overflow " .. tostring(over))
            end
            H.call(G.HideUIPanel, G.CharacterFrame)
            H.run(0.2)
        end
        H.phase = "pvp + lfd"
        do
            H.call(G.ShowUIPanel, G.PVPParentFrame)
            H.run(0.3)
            H.expect(G.PVPFrameBackground:GetAlpha() == 0, "PvP sheet art still drawn")
            H.expect(G.PVPTeam1Top:GetAlpha() == 0, "arena team frame art still drawn")
            H.call(G.HideUIPanel, G.PVPParentFrame)
            H.run(0.2)
            H.call(G.ShowUIPanel, G.LFDParentFrame)
            H.run(0.3)
            H.expect(G.LFDQueueFrameLayout:GetAlpha() == 0, "LFD frame art (eye ring, role strip) still drawn")
            H.call(G.HideUIPanel, G.LFDParentFrame)
            H.run(0.2)
        end

        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        H.call(EUI.SelectModule, EUI, "EllesmereUIFriends")
        H.run(0.3)
        H.expect(#H.findText("Class Icons") >= 1, "Friends List options page not built")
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
