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
    end,
}
