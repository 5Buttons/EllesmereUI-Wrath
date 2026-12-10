-- EllesmereUI 3.3.5 port: log in, open /eui, visit every module page.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/eui.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },  -- repo first; the game folder for the user's other addons
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales" },
    -- the newest account's saved variables (read only); without them EUI waits for its first-install popup
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        H.slash("/eui")
        H.run(1)
        local EUI = G.EllesmereUI
        local ns = H.addonByName.ellesmereui.ns
        local modules = ns.modules
        H.expect(type(modules) == "table" and next(modules), "no modules registered")
        local keys = {}
        for k in pairs(modules) do keys[#keys + 1] = k end
        table.sort(keys)
        local pages = 0
        for _, key in ipairs(keys) do
            H.phase = "module " .. key
            H.call(EUI.SelectModule, EUI, key)
            H.run(0.2)
            for _, page in ipairs(modules[key].pages or {}) do
                H.phase = "page " .. key .. " / " .. tostring(page)
                H.call(EUI.SelectPage, EUI, page)
                H.run(0.2)
                pages = pages + 1
                local n = H.countVisibleText(G.EllesmereUIFrame)
                if H.config.verbose then H.out(("  %-28s %-30s %4d texts"):format(key, tostring(page), n)) end
                H.expect(n >= 5, ("page %s / %s shows only %d texts"):format(key, tostring(page), n))
            end
        end
        H.out(("visited %d modules, %d pages"):format(#keys, pages))

        -- Patch notes (port): the port's card on top; upstream lines for modules
        -- the port does not ship, and retail-only lines, are filtered out
        H.phase = "patch notes"
        local patches = EUI._WHATSNEW_PATCHES
        H.expect(patches[1] and patches[1].version == "10.1.1 (3.3.5a)", "port card is not the newest patch")
        local leaked
        for _, p in ipairs(patches) do
            for _, k in ipairs({ "heroes", "features", "fixes" }) do
                for _, e in ipairs(p[k] or {}) do
                    if e.retail or e.module == "Cooldown Manager" or e.module == "Quickdraw" then leaked = (e.title or e.text) end
                end
            end
        end
        H.expect(not leaked, "patch notes still list: " .. tostring(leaked))
        H.call(EUI.SelectModule, EUI, "_EUIPatchNotes")
        H.run(0.2)
        H.expect(#H.findText("10%.1%.1 %(3%.3%.5a%)") > 0, "port card title not shown")

        -- Dual Spec (PLAN 4d): Primary/Secondary buttons, profile follows the talent group
        H.phase = "dual spec buttons"
        H.call(EUI.SelectModule, EUI, "_EUIProfiles")
        H.call(EUI.SelectPage, EUI, "Profiles")
        H.run(0.2)
        local function under(root, text)
            local n = 0
            for _, w in ipairs(H.findText("^" .. text .. "$", "FontString")) do
                local p = H.state[w].parent
                while p and p ~= root do p = H.state[p].parent end
                if p then n = n + 1 end
            end
            return n
        end
        local root = EUI._profilesRoot
        H.expect(root and under(root, "Primary") == 1 and under(root, "Secondary") == 1,
            "Primary/Secondary buttons missing on the Profiles page")
        H.phase = "dual spec switch"
        local db = G.EllesmereUIDB
        local first = EUI.GetActiveProfileName()
        H.call(EUI.SaveCurrentAsProfile, "HarnessSecond")
        H.call(EUI.SwitchProfile, first)
        db.specProfiles = { [1] = first, [2] = "HarnessSecond" }
        local group = 1
        G.GetActiveTalentGroup = function() return group end
        group = 2
        H.fireEvent("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
        H.run(1)
        H.expect(EUI.GetActiveProfileName() == "HarnessSecond", "talent group 2 did not switch to its profile (" .. tostring(EUI.GetActiveProfileName()) .. ")")
        group = 1
        H.fireEvent("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
        H.run(1)
        H.expect(EUI.GetActiveProfileName() == first, "talent group 1 did not switch back (" .. tostring(EUI.GetActiveProfileName()) .. ")")
        -- Its fade-in must end opaque (ClassicAPI ships its own SetToAlpha).
        H.phase = "confirm popup"
        H.call(EUI.ShowConfirmPopup, EUI, { title = "Reset", message = "x", typeToConfirm = "Confirm", onConfirm = function() end })
        H.run(1)
        H.expect(G.EUIConfirmDimmer:IsShown() and G.EUIConfirmDimmer:GetAlpha() > 0.99,
            "confirm popup stayed transparent (alpha " .. tostring(G.EUIConfirmDimmer:GetAlpha()) .. ")")
        G.EUIConfirmDimmer:Hide()
        H.phase = "close"
        H.slash("/eui")
        H.run(1)

        -- AuraKit (PLAN 5): a container on the Lua aura engine shows the player's buffs
        H.phase = "aurakit"
        local AK = EUI.AuraKit
        H.expect(AK and AK.CreateContainer, "EllesmereUI.AuraKit missing")
        if AK and AK.CreateContainer then
            H.auras.player = {
                { name = "Blessing of Kings", icon = "Interface\\Icons\\Spell_Magic_GreaterBlessingofKings",
                  duration = 600, remaining = 590, caster = "player", spellId = 20217 },
                { name = "Seal of Command", icon = "Interface\\Icons\\Ability_Warrior_InnerRage",
                  duration = 1800, remaining = 75, caster = "player", spellId = 20375 },
                { name = "Weakened Soul", icon = "Interface\\Icons\\Spell_Holy_AshesToAshes",
                  duration = 15, remaining = 9, caster = "player", spellId = 6788, harmful = true, debuffType = "Magic" },
            }
            AK.styles.HarnessAura = AK.styles.HarnessAura or {}
            local got = {}
            local parent = G.CreateFrame("Frame", nil, G.UIParent)
            parent:SetSize(200, 40)
            parent:SetPoint("CENTER")
            local c = H.call(AK.CreateContainer, parent, "player", {
                layout = { anchorPoint = "TOPLEFT", growthH = "RIGHT", growthV = "DOWN", padding = { 2, 2, 2, 2 }, rowWidth = 8 },
                groups = {
                    { key = "buffs", filter = { "HELPFUL" }, maxFrameCount = 8, style = "HarnessAura",
                      extraInit = function(b, d) got[#got + 1] = { b = b, d = d, kind = "buff" } end },
                    { key = "debuffs", filter = { "HARMFUL" }, maxFrameCount = 4, style = "HarnessAura",
                      extraInit = function(b, d) got[#got + 1] = { b = b, d = d, kind = "debuff" } end },
                },
            })
            H.fireEvent("UNIT_AURA", "player")
            H.run(1)
            local shown = { buff = 0, debuff = 0 }
            for _, e in ipairs(got) do
                if H.visible(e.b) then
                    shown[e.kind] = shown[e.kind] + 1
                    local tex = e.d.icon and e.d.icon:GetTexture()
                    H.expect(tex and tex:find("Icons"), "shown aura button without icon")
                end
            end
            H.out(("aurakit: %d buttons built, %d buffs / %d debuffs shown"):format(#got, shown.buff, shown.debuff))
            H.expect(c, "AK.CreateContainer failed")
            H.expect(shown.buff == 2, "expected 2 buffs shown, got " .. shown.buff)
            H.expect(shown.debuff == 1, "expected 1 debuff shown, got " .. shown.debuff)
            -- one aura falls off
            table.remove(H.auras.player, 1)
            H.fireEvent("UNIT_AURA", "player")
            H.run(1)
            shown.buff = 0
            for _, e in ipairs(got) do
                if e.kind == "buff" and H.visible(e.b) then shown.buff = shown.buff + 1 end
            end
            H.expect(shown.buff == 1, "after removal expected 1 buff shown, got " .. shown.buff)
            -- duration formatter bands
            local f = AK.GetDurationFormatter(false, 0, 0)
            H.out("aurakit fmt: " .. table.concat({ tostring(f(9.4)), tostring(f(75)), tostring(f(600)), tostring(f(7200)), tostring(f(200000)) }, " | "))
        end

        -- Alpha fades end where they should: 3.3.5 writes the alpha from Play
        -- back after OnFinished (the confirm popup and wizard steps stayed at 0).
        -- 3.3.5 crashes on AnimationGroup:Stop inside the group's own OnFinished
        -- (2026-12-09 in game): the compat guard skips that Stop, a running
        -- group still stops, and the model reports an unguarded one.
        H.phase = "stop in OnFinished"
        do
            local C = G.EUI_COMPAT
            local f = G.CreateFrame("Frame", nil, G.UIParent)
            local function Make()
                local ag = f:CreateAnimationGroup()
                local a = ag:CreateAnimation("Alpha")
                a:SetFromAlpha(1); a:SetToAlpha(0); a:SetDuration(0.1)
                return ag
            end
            local ag = C.GuardStop(Make())
            local ended = 0
            ag:SetScript("OnFinished", function(self) ended = ended + 1; self:Stop() end)
            ag:Play()
            H.run(0.3)
            H.expect(ended == 1 and not ag:IsPlaying(), "guarded group: OnFinished " .. ended .. ", playing " .. tostring(ag:IsPlaying()))
            ag:Play()
            H.run(0.02)
            ag:Stop()
            H.expect(not ag:IsPlaying(), "guarded group did not stop while running")
            -- the model: a native Stop there is reported as a client crash
            local raw = Make()
            local crashed
            raw:SetScript("OnFinished", function(self) crashed = not pcall(self.Stop, self) end)
            local nReport = H.report
            H.report = function() end
            raw:Play()
            H.run(0.3)
            H.report = nReport
            H.expect(crashed, "harness model: unguarded Stop in OnFinished not reported")
        end

        H.phase = "alpha fade"
        do
            local f = G.CreateFrame("Frame", nil, G.UIParent)
            f:SetAlpha(0)
            local ag = f:CreateAnimationGroup()
            local a = ag:CreateAnimation("Alpha")
            a:SetFromAlpha(0); a:SetToAlpha(1); a:SetDuration(0.2)
            ag:SetToFinalAlpha(true)
            ag:Play()
            H.run(0.5)
            H.expect(f:GetAlpha() > 0.99, "fade-in ended at alpha " .. f:GetAlpha())
            -- the Motion engine sets its own OnFinished after SetToFinalAlpha
            local done = false
            ag:SetScript("OnFinished", function() done = true end)
            f:SetAlpha(0)
            ag:Play()
            H.run(0.5)
            H.expect(done, "OnFinished did not run")
            H.expect(f:GetAlpha() > 0.99, "fade-in under a SetScript OnFinished ended at alpha " .. f:GetAlpha())
            -- fade-out
            a:SetFromAlpha(1); a:SetToAlpha(0)
            ag:Play()
            H.run(0.5)
            H.expect(f:GetAlpha() < 0.01, "fade-out ended at alpha " .. f:GetAlpha())
            -- a stopped fade keeps the alpha from before Play (no target)
            a:SetFromAlpha(0); a:SetToAlpha(1)
            ag:Play()
            H.run(0.05)
            ag:Stop()
            H.run(0.3)
            H.expect(f:GetAlpha() < 0.01, "stopped fade-in jumped to alpha " .. f:GetAlpha())
        end

        -- The frame pool's dev self-check (/run EllesmereUI._Pool._DevVerifyReset()):
        -- it mutates fresh pooled frames, so a call the client cannot take on a
        -- bare widget crashes the game (2026-12-09: SetRotatesTexture).
        H.phase = "pool self-check"
        local Pool = G.EllesmereUI._Pool
        H.expect(Pool and Pool._DevVerifyReset, "no pool self-check (options not loaded?)")
        if Pool and Pool._DevVerifyReset then
            -- every reset must match a new object (2026-12-09 in game: 130
            -- differences, 3.3.5 has no SetToDefaults)

            -- Not reported in game (2026-12-09 run): where the harness models the
            -- engine less closely (value clamping, flag nil/false, pivots).
            local MODEL_GAPS = {
                ["Button IsEnabled"] = true, ["CheckButton IsEnabled"] = true,
                ["EditBox IsAutoFocus"] = true, ["EditBox GetText"] = true,
                ["StatusBar GetValue"] = true, ["Texture GetRotation#2"] = true,
            }
            local pe, real = EUI.PrintError, 0
            EUI.PrintError = function(msg)
                local what = tostring(msg):match("^pool check: (.-): new=")
                if what and not MODEL_GAPS[what] then real = real + 1; print("  " .. tostring(msg)) end
                return pe(msg)
            end
            local ok, n = pcall(Pool._DevVerifyReset)
            EUI.PrintError = pe
            H.expect(ok, "pool self-check failed: " .. tostring(n))
            H.expect(not ok or real == 0, "pool self-check: " .. real .. " difference(s)")
            H.run(1)
        end
    end,
}
