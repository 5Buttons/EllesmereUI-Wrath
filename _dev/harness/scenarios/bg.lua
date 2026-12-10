-- EllesmereUI 3.3.5 port, PLAN step 11: Bags load, a backpack with a few items, the bag
-- events, opening the bags and the bank, a hover and a click on each widget, the options.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/bg.lua

-- Backpack contents: slot -> item id. The rest of the bags stays empty.
local ITEMS = {
    [1] = { 6948, "Hearthstone", 1, 1, "Miscellaneous", "Junk", 1, "", "Interface\\Icons\\INV_Misc_Rune_01", 0 },
    [2] = { 2589, "Linen Cloth", 1, 5, "Trade Goods", "Cloth", 20, "", "Interface\\Icons\\INV_Fabric_Linen_01", 13 },
    [3] = { 33447, "Runic Healing Potion", 1, 75, "Consumable", "Potion", 20, "", "Interface\\Icons\\INV_Alchemy_Elixir_05", 1000 },
    [4] = { 40384, "Betrayer of Humanity", 4, 226, "Weapon", "Two-Handed Axes", 1, "INVTYPE_2HWEAPON", "Interface\\Icons\\INV_Axe_82", 200000 },
    [5] = { 4865, "Ruined Pelt", 0, 1, "Miscellaneous", "Junk", 10, "", "Interface\\Icons\\INV_Misc_Pelt_Wolf_Ruin_01", 5 },
    [7] = { 43016, "Dragonfin Filet", 1, 80, "Consumable", "Food & Drink", 20, "", "Interface\\Icons\\INV_Misc_Fish_52", 0 },
}
local COUNT = { [2] = 17, [3] = 5, [5] = 3, [7] = 12 }
local QCOLOR = { [0] = "ff9d9d9d", [1] = "ffffffff", [4] = "ffa335ee" }
local function link(it)
    return ("|c%s|Hitem:%d:0:0:0:0:0:0:0:80|h[%s]|h|r"):format(QCOLOR[it[3]], it[1], it[2])
end
local BYID = {}
for _, it in pairs(ITEMS) do BYID[it[1]] = it end
local function find(item)
    if type(item) == "number" then return BYID[item] end
    if type(item) == "string" then
        local id = tonumber(item:match("item:(%d+)"))
        if id then return BYID[id] end
        for _, it in pairs(ITEMS) do if it[2] == item then return it end end
    end
end

return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUIBags" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIBags" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    stubs = {
        -- texture, count, locked, quality, readable, lootable, link
        GetContainerItemInfo = function(bag, slot)
            local it = bag == 0 and ITEMS[slot]
            if not it then return nil end
            return it[9], COUNT[slot] or 1, nil, it[3], nil, nil, link(it)
        end,
        GetContainerItemLink = function(bag, slot)
            local it = bag == 0 and ITEMS[slot]
            return it and link(it) or nil
        end,
        GetContainerNumFreeSlots = function(bag)
            if bag == 0 then return 10, 0 end
            local n = ({ [-1] = 28, [-2] = 32 })[bag] or 0
            return n, 0
        end,
        GetContainerItemCooldown = function() return 0, 0, 1 end,
        GetContainerItemQuestInfo = function() return nil, nil, nil end,
        -- name, link, quality, iLevel, reqLevel, class, subclass, maxStack, equipLoc, texture, sellPrice
        GetItemInfo = function(item)
            local it = find(item)
            if not it then return nil end
            return it[2], link(it), it[3], it[4], 1, it[5], it[6], it[7], it[8], it[9], it[10]
        end,
        GetItemIcon = function(item) local it = find(item); return it and it[9] end,
        -- The macro icon lists (client data): a few of each kind.
        GetNumMacroIcons = function() return 40 end,
        GetMacroIconInfo = function(i) return "Interface\\Icons\\Spell_Nature_Icon" .. i end,
        GetNumMacroItemIcons = function() return 20 end,
        GetMacroItemIconInfo = function(i) return "Interface\\Icons\\INV_Misc_Icon" .. i end,
        GetItemCount = function(item)
            local it = find(item)
            if not it then return 0 end
            for slot, x in pairs(ITEMS) do if x == it then return COUNT[slot] or 1 end end
            return 0
        end,
    },
    run = function(H)
        local G = H.G
        local EUI = G.EllesmereUI
        H.phase = "after login"
        H.run(3)

        local function ev(name, ...)
            H.phase = "event " .. name
            H.fireEvent(name, ...)
            H.run(0.3)
        end
        ev("BAG_UPDATE", 0)
        ev("BAG_UPDATE_COOLDOWN")
        ev("ITEM_LOCK_CHANGED", 0, 2)
        ev("PLAYER_MONEY")
        ev("UNIT_INVENTORY_CHANGED", "player")

        -- Open the bags the ways the game does: the B key, the backpack button, a bag key.
        -- 3.3.5: B is OpenAllBags (a toggle), the backpack key ToggleBackpack.
        local main = G.EUI_MainBagFrame
        H.phase = "B key"
        H.call(G.OpenAllBags)
        H.run(0.5)
        H.expect(main and H.visible(main), "the bag window is not shown after OpenAllBags")
        H.call(G.OpenAllBags)
        H.run(0.5)
        H.expect(main and not H.visible(main), "the bag window stays open after a second OpenAllBags")
        -- upstream 10.0.8 Protected Items: protect the Ruined Pelt, its tooltip says so
        H.phase = "protected items"
        local bagsNS = H.addonByName.ellesmereuibags.ns
        G.EllesmereUI._bagsDB.profile.bagShowProtectIcon = true
        G.EllesmereUIDB.bagProtectedItems = { [4865] = true }
        H.call(function() G.EUI_Bags:SyncHeaderIcons() end)
        H.expect(bagsNS.IsItemProtected(4865) and not bagsNS.IsItemProtected(2589), "protected list not read")
        H.expect(G.EUI_Bags._protectBtn ~= nil, "no Protect icon in the bag header")
        local added = {}
        local realAdd = G.GameTooltip.AddLine
        G.GameTooltip.AddLine = function(self, text, ...) added[#added + 1] = tostring(text); return realAdd(self, text, ...) end
        G.GameTooltip.GetItem = function() return "Ruined Pelt", link(ITEMS[5]) end
        H.fire(G.GameTooltip, "OnTooltipSetItem")
        G.GameTooltip.AddLine, G.GameTooltip.GetItem = realAdd, nil
        local line = table.concat(added, " / ")
        H.out("protected tooltip: " .. line)
        H.expect(line:find("Protected", 1, true) and line:find("UI-LFG-ICON-LOCK", 1, true), "no protected line on the item tooltip")
        G.EllesmereUI._bagsDB.profile.bagShowProtectIcon = nil
        G.EllesmereUIDB.bagProtectedItems = nil
        H.call(function() G.EUI_Bags:SyncHeaderIcons() end)

        H.phase = "backpack key"
        H.call(G.ToggleBackpack)
        H.run(0.5)
        H.expect(main and H.visible(main), "the bag window is not shown after ToggleBackpack")
        H.call(G.ToggleBackpack)
        H.run(0.5)
        H.expect(main and not H.visible(main), "the bag window stays open after a second ToggleBackpack")
        H.phase = "close button"
        H.call(G.OpenAllBags)
        H.run(0.5)
        main:Hide()
        H.run(0.2)
        H.call(G.OpenAllBags)
        H.run(0.5)
        H.expect(main and H.visible(main), "B after closing with the close button does not reopen")
        ev("BAG_UPDATE", 0)
        H.run(1)
        -- Categories come from the item classes (3.3.5: localized type strings).
        for _, cat in ipairs({ "Weapons", "Consumables", "Trade Goods" }) do
            local hits = H.findText("^" .. cat)
            H.out(("  category %-12s %d label(s)"):format(cat, #hits))
            H.expect(#hits > 0, "no visible \"" .. cat .. "\" category header")
        end

        -- Hover and click every widget of the open bag window.
        local function under(w, root)
            local q = w
            while q do
                if q == root then return true end
                q = q.GetParent and q:GetParent()
            end
        end
        local function poke(root, label)
            if not (root and H.visible(root)) then return 0 end
            local hot = H.findAll(function(w)
                return w ~= root and w.GetScript and w.HasScript and w:HasScript("OnEnter")
                    and w:GetScript("OnEnter") and H.visible(w) and under(w, root)
            end)
            H.out(("  %s: %d hoverable widgets"):format(label, #hot))
            for i, w in ipairs(hot) do
                local n = w:GetName() or (label .. " " .. i)
                H.phase = "hover " .. n
                H.call(w:GetScript("OnEnter"), w)
                H.run(0.1)
                local leave = w:GetScript("OnLeave")
                if leave then H.call(leave, w) end
                local click = w:HasScript("OnClick") and w:GetScript("OnClick")
                -- Item buttons: a right click would use the item; left-click picks up / drops.
                if click and w:GetObjectType() ~= "CheckButton" then
                    H.phase = "click " .. n
                    H.call(click, w, "LeftButton", false)
                    H.run(0.1)
                    if G.CursorHasItem and G.CursorHasItem() then H.call(G.ClearCursor) end
                end
            end
            return #hot
        end
        -- Search box: a name match stays, the rest dims or goes.
        local search = G.EUI_BagSearchBox
        H.expect(search and H.visible(search), "the bag search box is not shown")
        if search and H.visible(search) then
            H.phase = "search"
            -- Items drawn at full alpha, by icon: the match stays, the rest dims or goes.
            local function shownIcons()
                local out = {}
                for _, w in ipairs(H.findAll(function(w)
                    return w.GetObjectType and w:GetObjectType() == "Texture" and H.visible(w)
                        and type(w:GetTexture()) == "string" and w:GetTexture():find("INV_[%w_]+$")
                        and under(w, main)
                end)) do
                    local q, a = w, 1
                    while q and q ~= main do a = a * (q:GetAlpha() or 1); q = q:GetParent() end
                    if a > 0.5 then out[w:GetTexture():match("(INV_[%w_]+)$")] = true end
                end
                return out
            end
            search:SetText("cloth")
            local f = search:GetScript("OnTextChanged")
            if f then H.call(f, search, true) end
            H.run(0.5)
            local icons = shownIcons()
            H.out(("  search 'cloth': linen %s, hearthstone %s"):format(
                tostring(icons.INV_Fabric_Linen_01), tostring(icons.INV_Misc_Rune_01)))
            H.expect(icons.INV_Fabric_Linen_01, "the search hides its match (Linen Cloth)")
            H.expect(not icons.INV_Misc_Rune_01, "the search 'cloth' still shows the Hearthstone")
            search:SetText("")
            if f then H.call(f, search, true) end
            H.run(0.5)
        end

        local n = poke(main, "bags")
        H.expect(n >= 6, "only " .. n .. " hoverable widgets in the bag window")

        -- Merchant: OpenBackpack on show, CloseBackpack on hide (bags closed first)
        H.call(G.CloseAllBags)
        H.run(0.3)
        H.phase = "merchant"
        H.call(G.OpenBackpack)
        H.run(0.5)
        H.expect(H.visible(main), "OpenBackpack (merchant) does not open the bag window")
        H.call(G.CloseBackpack)
        H.run(0.5)
        H.expect(not H.visible(main), "CloseBackpack (merchant) leaves the bag window open")
        H.call(G.OpenAllBags)
        H.run(0.5)

        -- Bank
        H.phase = "bank"
        ev("BANKFRAME_OPENED")
        H.run(1)
        local bank = G.EUI_BankFrame
        H.expect(bank and H.visible(bank), "the bank window is not shown after BANKFRAME_OPENED")
        ev("PLAYERBANKSLOTS_CHANGED", 1)
        poke(bank, "bank")
        ev("BANKFRAME_CLOSED")
        H.run(1)

        -- Keyring
        if G.EUI_BagsKeyringFrame then poke(G.EUI_BagsKeyringFrame, "keyring") end

        -- Close
        H.phase = "close bags"
        H.call(G.CloseAllBags)
        H.run(0.5)
        H.call(G.ToggleBackpack)
        H.run(0.5)
        H.call(G.CloseAllWindows)
        H.run(1)

        -- Combat with the bags open
        H.call(G.OpenAllBags)
        ev("PLAYER_REGEN_DISABLED")
        ev("BAG_UPDATE", 0)
        ev("PLAYER_REGEN_ENABLED")
        H.call(G.CloseAllBags)

        -- The icon picker (a custom category's icon): the game's macro icons.
        H.phase = "context menu"
        -- The compat MenuUtil (the bag menus' builder) on UIDropDownMenu.
        local picked, on = nil, false
        H.call(G.EUI_ENV.MenuUtil.CreateContextMenu, G.UIParent, function(_, root)
            root:CreateTitle("Title")
            root:CreateButton("Pick", function() picked = true end)
            local box = root:CreateCheckbox("Box", function() return on end, function() on = not on end)
            box:SetEnabled(function() return true end)
            root:CreateDivider()
            local sub = root:CreateButton("Sub")
            sub:CreateButton("Inner", function() end)
        end)
        H.run(0.2)
        H.expect(G.DropDownList1:IsShown() and G.DropDownList1.numButtons == 5,
            "the compat context menu did not open with its 5 rows")
        H.call(G.DropDownList1Button2.Click, G.DropDownList1Button2)
        H.call(G.ToggleDropDownMenu, 1, nil, G.EUI_CompatContextMenu, "cursor", 0, 0)
        H.call(G.DropDownList1Button3.Click, G.DropDownList1Button3)
        H.expect(picked and on, "the compat context menu rows do not run their callbacks")
        H.call(G.CloseDropDownMenus)

        H.phase = "icon picker"
        local picked
        local handle = H.call(EUI.ShowIconPicker, { onPick = function(icon) picked = icon end })
        H.run(0.5)
        local cells = H.findAll(function(w)
            return w.value ~= nil and w.GetScript and w:HasScript("OnClick") and w:GetScript("OnClick") and H.visible(w)
        end)
        H.out(("  icon picker: %d icon cells shown"):format(#cells))
        H.expect(#cells >= 20, "the icon picker shows only " .. #cells .. " icons")
        if cells[1] then H.call(cells[1]:GetScript("OnClick"), cells[1], "LeftButton", false) end
        H.run(0.3)
        H.out("  icon picker: picked " .. tostring(picked))
        if EUI.IconPickerShown and EUI.IconPickerShown() and EUI.CloseIconPicker then
            H.call(EUI.CloseIconPicker, handle)
        end
        H.run(0.3)

        -- Options: every Bags page
        -- 2026-12-10: every numeric default category icon draws on 3.3.5 (red "?"
        -- for ids newer than the client's art); read from the source, the
        -- defaults table is local to EllesmereUIBags_Categories.lua
        H.phase = "category icons"
        do
            local f = io.open("EllesmereUIBags/EllesmereUIBags_Categories.lua", "r")
            H.expect(f, "cannot read EllesmereUIBags_Categories.lua (run from the repo root)")
            if f then
                local src = f:read("*a"); f:close()
                local ids = G.EUI_COMPAT.FILE_IDS
                local n, bad = 0, {}
                for id in src:gmatch("icon = (%d+)") do
                    n = n + 1
                    local c = G.EllesmereUI.ClientIcon(tonumber(id))
                    -- if not ids[c] then bad[#bad + 1] = id end
                    -- a number: in the 3.3.5 art; a path: our own exported TGA on disk
                    local ok
                    if type(c) == "string" then
                        local rel = c:gsub("^Interface\\AddOns\\", ""):gsub("\\", "/") .. ".tga"
                        local fh = io.open(rel, "rb")
                        ok = fh ~= nil
                        if fh then fh:close() end
                    else
                        ok = ids[c] ~= nil
                    end
                    if not ok then bad[#bad + 1] = id end
                end
                H.out("  numeric category icons: " .. n .. ", without 3.3.5 art: " .. #bad)
                H.expect(#bad == 0, "category icons with no 3.3.5 art: " .. table.concat(bad, ", "))
            end
        end

        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        -- Sell Junk (2026-12-10 BugSack: C_Container.GetContainerItemPurchaseInfo
        -- missing): the grey pelt in slot 5 goes, the refund check runs on 3.3.5
        H.phase = "sell junk"
        do
            local used = {}
            local oUse = G.UseContainerItem
            G.UseContainerItem = function(bag, slot) used[#used + 1] = bag * 1000 + slot end
            G.EUI_Bags._junkSelling = false
            H.call(G.EUI_Bags.SellJunk, G.EUI_Bags, true)
            H.run(0.5)
            H.out("  sold slots: " .. table.concat(used, ","))
            H.expect(used[1] == 5, "Sell Junk did not sell the grey pelt")
            G.UseContainerItem = oUse
            H.run(2.5)
        end
        H.run(1)
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("Bags") then
                H.call(EUI.SelectModule, EUI, key)
                H.run(0.3)
                for _, page in ipairs(m.pages or {}) do
                    H.phase = "page " .. key .. " / " .. tostring(page)
                    H.call(EUI.SelectPage, EUI, page)
                    H.run(0.3)
                    pages = pages + 1
                    local c = H.countVisibleText(G.EllesmereUIFrame)
                    H.out(("  %-28s %-30s %4d texts"):format(key, tostring(page), c))
                    H.expect(c >= 5, ("page %s / %s shows only %d texts"):format(key, tostring(page), c))
                end
            end
        end
        H.expect(pages > 0, "no Bags option pages")
        H.slash("/eui")
        H.run(1)
        H.phase = "idle"
        H.run(10)
    end,
}
