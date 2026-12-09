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
                    H.expect(l > 0, name .. " shell not laid on the visible panel")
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

        H.phase = "calendar panels"
        for _, n in ipairs({ "CalendarCreateEventFrame", "CalendarViewEventFrame", "CalendarViewHolidayFrame" }) do
            local d = WSkin.FFD[G[n]]
            H.expect(d and d.bg, n .. " has no shell")
            H.expect(not (d and d.plate), n .. " got a plate under its shell")
        end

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
