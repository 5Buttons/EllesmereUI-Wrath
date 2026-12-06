-- EllesmereUI 3.3.5 port, PLAN step 8: ActionBars load, build, page, react.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/ab.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUIActionBars" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIActionBars" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        H.phase = "after login"
        H.run(3)
        -- The module's stale-parent guard (line 11) needs every one of these.
        for _, n in ipairs({ "_ModuleNS", "NewInternals", "NewCombatQueue", "SetFramePoint", "HideFrame", "_Pool",
            "PadGamepadUI", "PadModeOn", "RequestTimePlayed", "FormatDuration", "CharData", "ForeverNextSwingOf",
            "ForeverNextSwingNames", "GetActiveProfileData", "ForeverClassSpec", "EditModeOpen", "BuildPopupShell",
            "MakeActionButton", "Motion", "HoldCountText", "WriteCountText", "ReleaseCountText", "Gradient",
            "GetBorderGradientPainter", "CropFactor", "CropTexCoords", "RoundedStyleOK", "RoundAuraCorners",
            "MaskRoundedIconLayer", "ApplyRoundedIconSwipe", "TrackRoundedBorderColor", "RoundedBorderColor",
            "RoundCorners", "GradientEndColor" }) do
            H.expect(G.EllesmereUI[n] ~= nil, "parent lacks EllesmereUI." .. n)
        end

        -- 3.3.5 bar set: 1-5, Bar9 (shown as Bar 6), stance, pet; no 6-8/10.
        local abNs = H.addonByName.ellesmereuiactionbars.ns
        local I = abNs._internals
        for _, k in ipairs({ "MainBar", "Bar2", "Bar3", "Bar4", "Bar5", "Bar9", "StanceBar", "PetBar" }) do
            H.expect(I.barFrames[k] ~= nil, "no bar frame " .. k)
        end
        for _, k in ipairs({ "Bar6", "Bar7", "Bar8", "Bar10" }) do
            H.expect(I.barFrames[k] == nil, "retail-only bar " .. k .. " exists")
        end
        -- Micro menu and bags: our containers hold Blizzard's buttons (the stock
        -- bar is hidden), at Blizzard's spot, and take them back after a vehicle.
        local mb, bb = G.EABMicroBar, G.EABBagBar
        H.expect(mb and G.CharacterMicroButton:GetParent() == mb, "micro buttons not in EABMicroBar")
        H.expect(bb and G.MainMenuBarBackpackButton:GetParent() == bb, "bag slots not in EABBagBar")
        local savedPos = abNs.EAB.db.profile.barPositions or {}
        if mb and bb and not savedPos.MicroBar and not savedPos.BagBar then  -- first spot = Blizzard's
            local W = G.UIParent:GetWidth()
            H.expect(math.abs(mb:GetLeft() - (W / 2 + 40)) < 1.5 and math.abs(mb:GetBottom() - 2) < 1.5,
                ("micro bar not at Blizzard's spot: %.1f, %.1f"):format(mb:GetLeft() - W / 2, mb:GetBottom()))
            H.expect(math.abs(bb:GetRight() - (W / 2 + 506)) < 1.5,
                ("bag bar not at Blizzard's spot: right %.1f"):format(bb:GetRight() - W / 2))
        end
        H.expect(G.EllesmereEAB_MicroBar and G.EllesmereEAB_BagBar, "no unlock holders for micro/bags")
        H.call(G.VehicleMenuBar_MoveMicroButtons)
        H.expect(G.CharacterMicroButton:GetParent() == mb, "micro buttons not re-docked after vehicle exit")
        -- Totem bar: in our container; neither the position manager nor the
        -- slide moves it; the slide still ends shown / hidden.
        local tb, mc = G.EABTotemBar, G.MultiCastActionBarFrame
        H.expect(tb and mc:GetParent() == tb, "MultiCastActionBarFrame not in EABTotemBar")
        if tb then
            local function docked()
                local p, rel, rp, x, y = mc:GetPoint(1)
                return mc:GetNumPoints() == 1 and p == "BOTTOMLEFT" and rel == tb and rp == "BOTTOMLEFT" and x == 0 and y == 0
            end
            H.call(G.UIParent_ManageFramePositions)
            H.expect(docked(), "position manager moved the totem bar")
            H.call(G.ShowMultiCastActionBar)
            H.run(0.5)
            H.expect(docked() and mc:IsShown() and mc.state == "top", "totem slide-in: not docked/shown/top")
            H.call(G.HideMultiCastActionBar)
            H.run(0.5)
            H.expect(docked() and not mc:IsShown() and mc.state == "bottom", "totem slide-out: not docked/hidden")
        end

        -- First-install capture reads the stock 3.3.5 layout.
        local cap = H.call(I.CaptureBlizzardDefaults)
        H.expect(cap and cap.MainBar and cap.MainBar.orientation == "horizontal"
            and cap.MainBar.y < 0, "MainBar capture not a bottom row")
        H.expect(cap and cap.Bar4 and cap.Bar4.orientation == "vertical", "Bar4 capture not vertical")
        if cap and cap.MainBar then
            H.out(("  capture MainBar x=%.0f y=%.0f  Bar4 %s"):format(cap.MainBar.x, cap.MainBar.y,
                cap.Bar4 and cap.Bar4.orientation or "-"))
        end

        -- Keys: every action bar key clicks our button (3.3.5 native commands
        -- would click Blizzard's hidden bonus/vehicle buttons); stance stays native.
        G.SetBinding("1", "ACTIONBUTTON1")
        G.SetBinding("SHIFT-1", "MULTIACTIONBAR1BUTTON1")
        G.SetBinding("CTRL-1", "SHAPESHIFTBUTTON1")
        H.call(G._EAB_UpdateKeybinds)
        local function clickTarget(key)
            return (G.GetBindingAction(key, true) or ""):match("^CLICK ([^:]+):")
        end
        local b1, b2 = abNs.barButtons.MainBar[1], abNs.barButtons.Bar2[1]
        H.expect(b1 and clickTarget("1") == b1:GetName(), "key 1 does not click Action Bar 1 button 1: "
            .. tostring(G.GetBindingAction("1", true)))
        H.expect(b2 and clickTarget("SHIFT-1") == b2:GetName(), "SHIFT-1 does not click Action Bar 2 button 1: "
            .. tostring(G.GetBindingAction("SHIFT-1", true)))
        H.expect(G.GetBindingAction("CTRL-1", true) == "SHAPESHIFTBUTTON1", "stance key not native: "
            .. tostring(G.GetBindingAction("CTRL-1", true)))

        -- /kb: no Quick Keybind Mode on 3.3.5; it opens Blizzard's Key Bindings.
        H.slash("/kb")
        H.run(0.2)
        H.expect(G.KeyBindingFrame and G.KeyBindingFrame:IsShown(), "/kb did not open KeyBindingFrame")
        if G.KeyBindingFrame then G.HideUIPanel(G.KeyBindingFrame) end

        -- Range: the compat poll turns IsActionInRange changes into
        -- ACTION_RANGE_CHECK_UPDATE (3.3.5 has no range event).
        local seen = {}
        local rf = G.EUI_ENV.CreateFrame("Frame")  -- synthetic events reach env frames
        rf:RegisterEvent("ACTION_RANGE_CHECK_UPDATE")
        rf:SetScript("OnEvent", function(_, _, slot, inRange, checks) seen[#seen + 1] = { slot, inRange, checks } end)
        local CAB = G.EUI_ENV.C_ActionBar  -- the port's compat env, not _G
        local realRange = G.IsActionInRange
        G.IsActionInRange = function(slot) if slot == 133 then return 0 end return realRange(slot) end
        CAB.EnableActionRangeCheck(133, true)
        H.run(0.5)
        local hit = seen[#seen]
        H.expect(hit and hit[1] == 133 and hit[2] == false and hit[3] == true,
            "no ACTION_RANGE_CHECK_UPDATE(133, false, true) from the range poll")
        CAB.EnableActionRangeCheck(133, false)
        G.IsActionInRange = realRange

        -- Button keys: the 3.3.5 template names its children; our buttons
        -- carry the retail keys the styling and cooldown code read.
        H.expect(b1 and b1.cooldown == G.EABButton1Cooldown and b1.icon == G.EABButton1Icon
            and b1.Count == G.EABButton1Count, "EABButton1 lacks cooldown/icon/Count keys")
        -- EUI style borders on the mirrored keys (NormalTexture is a texture:
        -- no scripts on 3.3.5), whatever style the loaded profile uses.
        do
            local prof = abNs.EAB.db.profile
            local cs, bs = prof.useClassicStyle, prof.useBlizzardStyle
            prof.useClassicStyle, prof.useBlizzardStyle = nil, nil
            H.call(abNs.EAB.ApplyBordersForBar, abNs.EAB, "MainBar")
            prof.useClassicStyle, prof.useBlizzardStyle = cs, bs
            H.call(abNs.EAB.ApplyBordersForBar, abNs.EAB, "MainBar")
        end
        -- Countdown numbers (3.3.5 draws none): our text, per profile, ended by
        -- time or by the cooldown hiding (CooldownFrame_SetTimer clears with Hide).
        local EFD = abNs.EFD
        local function cdText(b) local fs = EFD(b.cooldown).cdText return fs and fs:GetText() end
        if b1 and b1.cooldown then
            b1.cooldown:Show()
            b1.cooldown:SetCooldown(G.GetTime(), 30)
            H.run(0.3)
            H.expect(cdText(b1) == "30", "no countdown text on a 30 s cooldown: " .. tostring(cdText(b1)))
            local prof = abNs.EAB.db.profile
            prof.showCooldownNumbers = false
            H.call(abNs.EAB.RefreshCountdowns)
            H.run(0.3)
            H.expect(cdText(b1) == "", "countdown not hidden by the option: " .. tostring(cdText(b1)))
            prof.showCooldownNumbers = true
            b1.cooldown:Hide()
            H.run(0.3)
            H.expect((cdText(b1) or "") == "", "countdown survived the cooldown hiding")
            b1.cooldown:Show()
            b1.cooldown:SetCooldown(G.GetTime(), 1.5)  -- GCD: no number
            H.run(0.3)
            H.expect((cdText(b1) or "") == "", "GCD got a countdown number")
        end
        local pet1 = abNs.barButtons.PetBar and abNs.barButtons.PetBar[1]
        H.expect(pet1 and EFD(pet1.cooldown).cdText, "pet button has no countdown")

        -- Showgrid in combat: a spell picked up reveals parked empty slots via
        -- ActionButton1's counter (3.3.5: +-1 per ACTIONBAR_SHOW/HIDEGRID).
        abNs.EAB.db.profile.bars.Bar2.alwaysShowButtons = false
        H.call(abNs.EAB.ApplyAlwaysShowButtons, abNs.EAB, "Bar2")
        H.run(0.5)
        local parked
        for _, b in ipairs(abNs.barButtons.Bar2 or {}) do
            if not G.HasAction(b:GetAttribute("action") or 0) and not b:IsShown() then parked = b break end
        end
        H.out("  parked empty slot: " .. tostring(parked and parked:GetName()))
        if parked then
            H.fireEvent("PLAYER_REGEN_DISABLED")
            H.fireEvent("ACTIONBAR_SHOWGRID")
            H.run(0.1)
            H.expect(G.ActionButton1:GetAttribute("showgrid") == 1, "ActionButton1 showgrid not counted: "
                .. tostring(G.ActionButton1:GetAttribute("showgrid")))
            H.expect(parked:IsShown(), "combat pickup did not reveal the empty slot")
            H.fireEvent("ACTIONBAR_HIDEGRID")
            H.run(0.1)
            H.expect(not parked:IsShown(), "combat drop did not hide the empty slot again")
            H.fireEvent("PLAYER_REGEN_ENABLED")
            H.run(0.3)
        end
        abNs.EAB.db.profile.bars.Bar2.alwaysShowButtons = true
        H.call(abNs.EAB.ApplyAlwaysShowButtons, abNs.EAB, "Bar2")

        -- Sheet glows (GCD, Modern, Classic): no FlipBook type on 3.3.5; the
        -- bundled sheets play through a SetTexCoord stepper on a plain Animation.
        local Glows = G.EllesmereUI.Glows
        local host = G.CreateFrame("Frame", nil, G.UIParent)
        host:SetSize(36, 36)
        for idx = 5, 7 do
            local entry = Glows.STYLES[idx]
            H.call(Glows.StartFlipBookGlow, host, 36, entry, 1, 0, 0, 36)
            local d = host._euiFlipData
            local tex = d and d.tex:GetTexture()
            H.expect(tex and tex:find("EllesmereUI\\media\\glow\\", 1, true) and tex:find("_desaturated", 1, true),
                entry.name .. ": tinted glow not on the bundled desaturated sheet: " .. tostring(tex))
            local file = tex and ("EllesmereUI/Media/glow/" .. tex:match("([^\\]+)$") .. ".blp")
            local fh = file and io.open(file, "rb")
            H.expect(fh ~= nil, entry.name .. ": sheet file missing: " .. tostring(file))
            if fh then fh:close() end
            if d then
                local c0 = table.concat({ d.tex:GetTexCoord() }, ",")
                d.anim.GetProgress = function() return 0.5 end
                d.anim:GetScript("OnUpdate")(d.anim, 0.016)
                local c1 = table.concat({ d.tex:GetTexCoord() }, ",")
                H.expect(c1 ~= c0, entry.name .. ": stepper did not advance the cell")
            end
            H.call(Glows.StopFlipBookGlow, host)
        end
        -- Retail atlases cut by _dev/atlas335.py: GetAtlasInfo (env) gives the
        -- 1x size, SetAtlas / StockAtlas draw the cut-out file at that size.
        local info = G.EUI_ENV.C_Texture.GetAtlasInfo("UI-HUD-ActionBar-IconFrame")
        H.expect(info and info.width == 46 and info.height == 45, "GetAtlasInfo(IconFrame) not 46x45: "
            .. tostring(info and info.width) .. "x" .. tostring(info and info.height))
        local at = host:CreateTexture()
        H.call(G.EllesmereUI.StockAtlas, at, "UI-HUD-ActionBar-IconFrame-Slot", true)
        local atex = at:GetTexture()
        H.expect(atex and atex:find("media\\atlas\\ui-hud-actionbar-iconframe-slot", 1, true),
            "StockAtlas(IconFrame-Slot) did not draw the cut-out: " .. tostring(atex))
        H.expect(at:GetWidth() == 64 and at:GetHeight() == 62, "SetAtlas useAtlasSize not 64x62")
        for name, e in pairs(G.EUI_COMPAT.ATLAS_RETAIL) do
            local f = io.open("EllesmereUI/media/atlas/" .. e[1]:match("([^\\]+)$") .. ".tga", "rb")
            H.expect(f ~= nil, "atlas file missing for " .. name)
            if f then f:close() end
        end

        -- Pandemic border: the retail atlas maps to the bundled export.
        H.call(Glows.ShowPandemicBorder, host, 36, 36)
        local pan = host._euiPanTex and host._euiPanTex:GetTexture()
        H.expect(pan and pan:find("PandemicBorder", 1, true), "pandemic border not drawn: " .. tostring(pan))
        H.expect(io.open("EllesmereUI/Media/glow/PandemicBorder.tga", "rb") ~= nil, "PandemicBorder.tga missing")

        -- Options: every Action Bars page
        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local EUI = G.EllesmereUI
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("ActionBars") then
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
        H.expect(pages > 0, "no Action Bars option pages")
        H.slash("/eui")
        H.run(1)
    end,
}
