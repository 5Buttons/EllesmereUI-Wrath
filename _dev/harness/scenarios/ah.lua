-- EllesmereUI 3.3.5 port: the auction house in the retail look (EUI_AuctionHouse335.lua on
-- the Windows335 shell). Opens all three tabs, feeds one fake auction so a result row shows,
-- and checks that no stock auction art is left visible.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/ah.lua
local STOCK = { "whoframe-columntabs", "ui-auctionframe-filterbg", "ui-auctionframe-filterlines",
    "ui-auctionitemnameframe", "charactercreate-labelframe", "ui-auctionframe-itemslot", "ui-quickslot2",
    "auctionhousedressupframe", "ui-auctionpost", "ui-auctionframe-browse", "ui-auctionframe-bid",
    "ui-auctionframe-auction", "ui-chaticon-scrolldown", "ui-spellbookicon-" }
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
        local GetFFD = ns.WSkin.GetFFD

        -- one epic auction in the browse list
        G.GetNumAuctionItems = function(kind) if kind == "list" then return 1, 1 end return 0, 0 end
        G.GetAuctionItemInfo = function(kind, i)
            if kind == "list" and i == 1 then
                return "Fake Sword", "Interface\\Icons\\INV_Sword_04", 1, 4, 1, 80, 10000, 100, 50000, 0, nil, "Bob"
            end
        end
        G.GetAuctionItemTimeLeft = function() return 3 end

        H.phase = "open"
        H.call(G.LoadAddOn, "Blizzard_AuctionUI")
        H.run(0.2)
        H.call(G.ShowUIPanel, G.AuctionFrame)
        H.run(0.3)
        H.expect(ns.AuctionHouse335 ~= nil, "auction house module did not load")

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

        for tab = 1, 3 do
            H.phase = "tab " .. tab
            H.call(G.AuctionFrameTab_OnClick, G["AuctionFrameTab" .. tab])
            H.run(0.2)
            local left = Leftovers(G.AuctionFrame)
            for i = 1, math.min(#left, 8) do H.out("  left: " .. left[i]) end
            H.expect(#left == 0, ("tab %d: %d stock textures still drawn"):format(tab, #left))
        end

        H.phase = "browse row"
        H.call(G.AuctionFrameTab_OnClick, G.AuctionFrameTab1)
        H.run(0.1)
        H.call(G.AuctionFrameBrowse_Update)
        H.run(0.1)
        H.expect(G.BrowseButton1:IsShown(), "fake auction row not shown")
        H.expect(G.BrowseButton1Name:GetText() == "Fake Sword", "row name not set")
        H.expect(GetFFD(G.BrowseButton1Item).qBorder ~= nil, "row icon has no quality border")
        H.expect(GetFFD(G.BrowseButton1).ah335, "row not skinned")
        local p2 = GetFFD(G.AuctionFrameBrowse).ahPanel2
        H.expect(p2 and p2:IsVisible(), "results panel missing")
        H.expect(GetFFD(G.BrowseDropDown).ah335, "rarity dropdown not skinned")

        H.phase = "bottom edge"
        local sb = 0
        for _, r in ipairs({ G.AuctionFrame:GetRegions() }) do
            local p = r.GetTexture and r:GetTexture()
            if type(p) == "string" and p:find("modern_blizz", 1, true) then sb = r:GetBottom() end
        end
        H.out(("  shell bottom %s, tab top %s, close bottom %s, money bottom %s"):format(
            sb, G.AuctionFrameTab1:GetTop(), G.BrowseCloseButton:GetBottom(), G.AuctionFrameMoneyFrame:GetBottom()))
        H.expect(sb > 0 and math.abs(G.AuctionFrameTab1:GetTop() - sb) < 0.5, "tabs not flush under the shell")
        H.expect(G.BrowseCloseButton:GetBottom() >= sb + 4, "close button over the shell edge")
        H.expect(G.AuctionFrameMoneyFrame:GetBottom() >= sb + 4, "money over the shell edge")

        H.phase = "dress up"
        H.call(G.ShowUIPanel, G.AuctionDressUpFrame)
        G.AuctionDressUpFrame:Show()
        H.run(0.3)
        local left = Leftovers(G.AuctionDressUpFrame)
        for i = 1, math.min(#left, 8) do H.out("  left: " .. left[i]) end
        H.expect(#left == 0, "dress-up frame art still drawn")

        H.call(G.HideUIPanel, G.AuctionFrame)
        H.run(0.2)
    end,
}
