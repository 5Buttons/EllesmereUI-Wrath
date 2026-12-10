-- EllesmereUI 3.3.5 port: dungeon finder, raid browser and PvP panes in the retail look
-- (Windows335 shells + EUI_GroupFinder335.lua). Opens each pane and tab and checks that no
-- stock art of the kinds we replace is left visible.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/lfg.lua
local STOCK = { "ui-lfr-frame", "lfg-eye", "ui-lfg-portrait", "ui-questitemnameframe",
    "charactercreate-labelframe", "whoframe-columntabs", "ui-checkbox-up", "ui-chaticon-scrolldown",
    "ui-battlefield-icon", "ui-lfg-frame", "ui-character-pvp" }
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUIBlizzardSkin" },
    tested = { "EllesmereUI", "EllesmereUIBlizzardSkin" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Hunter", classFile = "HUNTER", classId = 3, race = "Orc", raceFile = "Orc", level = 80 },
    run = function(H)
        local G = H.G
        H.phase = "after login"
        H.run(3)
        local ns = H.addonByName.ellesmereuiblizzardskin.ns
        H.expect(ns.GroupFinder335 ~= nil, "group finder module did not load")
        local function Leftovers(root)
            local found = {}
            local function Walk(f)
                for _, r in ipairs({ f:GetRegions() }) do
                    if r:GetObjectType() == "Texture" and r:IsVisible() and r:GetAlpha() > 0
                        and r:GetDrawLayer() ~= "HIGHLIGHT" then
                        local p = r:GetTexture()
                        p = type(p) == "string" and p:lower() or ""
                        for _, s in ipairs(STOCK) do
                            if p:find(s, 1, true) then found[#found + 1] = (r:GetName() or "?") .. " " .. p; break end
                        end
                    end
                end
                for _, c in ipairs({ f:GetChildren() }) do Walk(c) end
            end
            Walk(root)
            return found
        end
        local function Check(label, f)
            local left = Leftovers(f)
            for i = 1, math.min(#left, 8) do H.out("  left: " .. left[i]) end
            H.expect(#left == 0, ("%s: %d stock textures still drawn"):format(label, #left))
        end
        for _, n in ipairs({ "LFDParentFrame", "LFRParentFrame", "PVPParentFrame" }) do
            H.phase = n
            H.call(G.ShowUIPanel, G[n]); H.run(0.4)
            Check(n, G[n])
            local tab2 = G[n == "LFRParentFrame" and "LFRParentFrameTab2" or n == "PVPParentFrame" and "PVPParentFrameTab2"]
            if tab2 then
                H.phase = n .. " tab 2"
                H.call(tab2:GetScript("OnClick"), tab2); H.run(0.3)
                Check(n .. " tab 2", G[n])
            end
            H.call(G.HideUIPanel, G[n]); H.run(0.2)
        end
        -- 2026-12-10: only the arrow end of the Type box answered clicks
        H.phase = "type dropdown box"
        H.call(G.ShowUIPanel, G.LFDParentFrame); H.run(0.3)
        local box = ns.WSkin.GetFFD(G.LFDQueueFrameTypeDropDown).box
        -- (IsMouseEnabled is a stub in the harness: the click below is the test)
        H.expect(box ~= nil, "type dropdown has no box")
        if box then
            H.call(box:GetScript("OnClick"), box, "LeftButton")
            H.run(0.1)
            H.expect(G.DropDownList1:IsShown(), "a click on the box does not open the list")
            H.call(G.CloseDropDownMenus)
        end
        H.call(G.HideUIPanel, G.LFDParentFrame); H.run(0.2)

        -- 2026-12-10: the arena cards ran over the shell's right edge
        H.phase = "arena cards"
        H.call(G.ShowUIPanel, G.PVPParentFrame); H.run(0.4)
        local shellRight = G.PVPParentFrame:GetRight() - 32   -- STD right inset
        for i = 1, 3 do
            for _, c in ipairs({ G["PVPTeam" .. i]:GetChildren() }) do
                local r = c:GetRight()
                if r and c:IsVisible() and r > shellRight + 0.5 then
                    H.expect(false, ("PVPTeam%d child ends at %.0f, shell at %.0f"):format(i, r, shellRight))
                end
            end
        end
        H.call(G.HideUIPanel, G.PVPParentFrame); H.run(0.2)

        H.phase = "rewards"
        local item = G.LFDQueueFrameRandomScrollFrameChildFrameItem1
        H.expect(item and ns.WSkin.GetFFD(item).lfg335, "random dungeon reward not skinned")
        -- 2026-12-10: the emblem icon was gone in game
        H.phase = "reward icon"
        H.call(G.ShowUIPanel, G.LFDParentFrame); H.run(0.3)
        H.call(G.SetItemButtonTexture, item, "Interface\\Icons\\Spell_Holy_ChampionsBond")
        H.call(G.HideUIPanel, G.LFDParentFrame); H.run(0.2)
        H.call(G.ShowUIPanel, G.LFDParentFrame); H.run(0.4)
        local icon = G.LFDQueueFrameRandomScrollFrameChildFrameItem1IconTexture
        H.out(("  icon shown %s alpha %s tex %s layer %s"):format(tostring(icon:IsShown()), icon:GetAlpha(),
            tostring(icon:GetTexture()), tostring(icon:GetDrawLayer())))
        H.expect(icon:IsShown() and icon:GetAlpha() > 0 and icon:GetTexture(), "reward icon not drawn")
        -- 3.3.5 has no sublevels: a plate in the icon's layer covers it
        local plate = ns.WSkin.GetFFD(item).itemPlate
        H.expect(not plate or plate:GetDrawLayer() ~= icon:GetDrawLayer(), "item plate shares the icon's layer")
        H.call(G.HideUIPanel, G.LFDParentFrame); H.run(0.2)
    end,
}
