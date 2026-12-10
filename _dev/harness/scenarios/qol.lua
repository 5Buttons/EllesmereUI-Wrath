-- EllesmereUI 3.3.5 port, PLAN step 9a: Quality of Life loads, builds its options, reacts.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/qol.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUIQoL" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIQoL" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        H.phase = "after login"
        H.run(3)

        -- Options: every QoL page
        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local EUI = G.EllesmereUI
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("QoL") then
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
        H.expect(pages > 0, "no QoL option pages")
        -- The Bloodlust Tracker section sits at the bottom of the first QoL page
        H.phase = "bloodlust options"
        H.call(EUI.SelectModule, EUI, "EllesmereUIQoL")
        H.call(EUI.SelectPage, EUI, modules.EllesmereUIQoL.pages[1])
        H.run(0.3)
        H.expect(#H.findText("Bloodlust") > 0, "no Bloodlust Tracker section on the QoL page")
        H.slash("/eui")
        H.run(1)

        -- Loot Roll Frame: a 3.3.5 roll (12 returns, Disenchant allowed)
        H.phase = "loot rolls"
        local LR = EUI._LootRolls
        local cfg = LR.Cfg()
        local wasOn = cfg.enabled
        cfg.enabled = true
        H.call(LR.Apply)
        H.expect(not G.UIParent:IsEventRegistered("START_LOOT_ROLL"), "UIParent still opens the roll popups")
        local rolled
        G.GetLootRollItemInfo = function(id)
            if id ~= 7 then return end
            return "Interface\\Icons\\INV_Sword_04", "Test Blade", 1, 3, nil, 1, 1, 1, 0, 0, 0, 0
        end
        local link = "|cff0070dd|Hitem:2000:0:0:0:0:0:0:0:80|h[Test Blade]|h|r"
        G.GetLootRollItemLink = function(id) return id == 7 and link or nil end
        G.GetLootRollTimeLeft = function(id) return id == 7 and 50000 or 0 end
        G.RollOnLoot = function(_, t) rolled = t end
        H.fireEvent("START_LOOT_ROLL", 7, 60000)
        H.run(0.5)
        local rows = H.addonByName.ellesmereuiqol.ns.LR_Rows
        local r = rows[1]
        H.expect(r ~= nil, "no row for the roll")
        if r then
            local _, hi = r.bar:GetMinMaxValues()
            H.expect(hi == 60 and r.bar:GetValue() > 49 and r.bar:GetValue() <= 50,
                ("bar %s/%s, expected ~50/60"):format(tostring(r.bar:GetValue()), tostring(hi)))
            local de = r.buttons.disenchant
            H.expect(de and de:IsShown() and de:IsEnabled() == 1, "Disenchant button missing or disabled")
            H.call(de and de:GetScript("OnClick"), de, "LeftButton")
            H.expect(rolled == 3, "Disenchant rolled " .. tostring(rolled))
        end
        H.fireEvent("CANCEL_LOOT_ROLL", 7)
        H.run(0.5)
        cfg.enabled = wasOn

        -- Bloodlust Tracker (3.3.5a: WotLK Heroism/Bloodlust lockouts)
        H.phase = "bloodlust tracker"
        do
            local db = G._EUI_Bloodlust_DB and G._EUI_Bloodlust_DB()
            H.expect(db and db.profile and db.profile.bloodlust, "no bloodlust settings")
            local bl = db and db.profile.bloodlust
            if bl then
                local E, CUA = G.EUI_ENV, G.EUI_ENV.C_UnitAuras
                local oGII, oAura = rawget(E, "GetInstanceInfo"), CUA.GetPlayerAuraBySpellID
                E.GetInstanceInfo = function() return "Naxxramas", "raid" end
                local now = G.GetTime()
                CUA.GetPlayerAuraBySpellID = function(id)
                    if id == 57724 then
                        return { spellId = 57724, name = "Sated", icon = "Interface\\Icons\\Spell_Nature_BloodLust",
                                 duration = 600, expirationTime = now + 300 }
                    end
                end
                local oVis = bl.visibility
                bl.enabled, bl.visibility = true, "MPLUS_AND_RAID"
                H.call(G._EUI_Bloodlust_Apply)
                H.fireEvent("UNIT_AURA", "player")
                H.run(1)
                local icon = G.EllesmereUIBloodlustIcon
                H.expect(icon and H.visible(icon), "Bloodlust icon not shown while Sated in a raid")
                local txt = #H.findText("^[45]:%d%d$") > 0
                H.out("bloodlust countdown shown: " .. tostring(txt))
                H.expect(txt, "no lockout countdown on the Bloodlust icon")
                CUA.GetPlayerAuraBySpellID = oAura
                E.GetInstanceInfo = oGII
                bl.visibility = oVis
                H.call(G._EUI_Bloodlust_Apply)
                H.run(0.3)
            end
        end

        -- Raid Tools on 3.3.5: target markers via /script, no world markers or
        -- role check, pull through DBM's /dbm pull
        H.phase = "raid tools"
        local rtdb = G._EUI_RaidTools_DB and G._EUI_RaidTools_DB()
        local rt = rtdb and rtdb.profile.raidTools
        H.expect(rt, "no Raid Tools profile")
        if rt then
            local oMode, oShow, oCol = rt.mode, rt.showAs, rt.collapsedIcon
            rt.mode, rt.showAs, rt.collapsedIcon = "always", "one", false
            H.call(G._EUI_RaidTools_Apply)
            H.run(1)
            H.expect(G.EllesmereUIRaidToolsGroup and H.visible(G.EllesmereUIRaidToolsGroup), "Raid Tools window not shown")
            H.expect(#H.findText("Ready Check") > 0, "no Ready Check button")
            H.expect(#H.findText("World Markers") == 0, "World Markers row still shown")
            H.expect(#H.findText("Role Check") == 0, "Role Check button still shown")
            -- marker: the secure macro runs SetRaidTargetIcon
            local skull = H.findAll(function(w)
                return w.GetAttribute and w:GetAttribute("macrotext1") == '/script SetRaidTargetIcon("target",8)'
                    and H.visible(w)
            end)[1]
            H.expect(skull, "no visible Skull marker button with the /script macro")
            local ran, marked = {}, {}
            local oRun, oSet = G.RunMacroText, G.SetRaidTarget
            G.RunMacroText = function(t) ran[#ran + 1] = t end
            G.SetRaidTarget = function(u, i) marked[#marked + 1] = u .. "=" .. tostring(i) end
            if skull then
                H.click(skull, "LeftButton")
                H.out("marker macro: " .. tostring(ran[1]))
                H.expect(ran[1] == '/script SetRaidTargetIcon("target",8)', "Skull click did not run its macro")
                if ran[1] then H.call(G.setfenv(assert(G.loadstring((ran[1]:gsub("^/script ", "")))), G)) end
                H.out("SetRaidTarget: " .. tostring(marked[1]))
                H.expect(marked[1] == "target=8", "macro did not set the skull on the target")
            end
            G.RunMacroText, G.SetRaidTarget = oRun, oSet
            -- pull: no BigWigs, no DBM /pull -> "/dbm pull N"
            local dbmMsg
            local oPull, oDbm = G.SlashCmdList.DEADLYBOSSMODSPULL, G.SlashCmdList.DEADLYBOSSMODS
            G.SlashCmdList.DEADLYBOSSMODSPULL = nil
            G.SlashCmdList.DEADLYBOSSMODS = function(m) dbmMsg = m end
            local pullBtn = H.findAll(function(w) return w.secs and H.visible(w) end)[1]
            H.expect(pullBtn, "no visible pull button")
            if pullBtn then
                H.click(pullBtn)
                H.out("dbm got: " .. tostring(dbmMsg))
                H.expect(dbmMsg == "pull " .. pullBtn.secs, "pull did not reach DBM")
            end
            G.SlashCmdList.DEADLYBOSSMODSPULL, G.SlashCmdList.DEADLYBOSSMODS = oPull, oDbm
            -- compact band builds too
            rt.showAs = "compact"
            H.call(G._EUI_RaidTools_Apply)
            H.run(0.5)
            rt.mode, rt.showAs, rt.collapsedIcon = oMode, oShow, oCol
            H.call(G._EUI_RaidTools_Apply)
            H.run(0.5)
        end
    end,
}
