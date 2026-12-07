-- EllesmereUI 3.3.5 port, PLAN step 13: the first-run setup wizard on a fresh install
-- (no saved variables). Every step is shown, each of its clickable widgets hovered and
-- clicked, then Next, up to Finish & Reload.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/wz.lua
local MODULES = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUIUnitFrames",
    "EllesmereUIRaidFrames", "EllesmereUIActionBars", "EllesmereUIQoL", "EllesmereUIDataBars",
    "EllesmereUIMinimap", "EllesmereUIChat", "EllesmereUIBags", "EllesmereUINameplates" }
local enable = { "!!!ClassicAPI" }
for _, m in ipairs(MODULES) do enable[#enable + 1] = m end

return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = enable,
    tested = MODULES,
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        local EUI = G.EllesmereUI
        H.phase = "after login"
        H.run(3)
        local W = EUI._SetupWizard
        H.expect(W and W.IsShown(), "the setup wizard is not shown on a fresh install")
        if not (W and W.IsShown()) then return end
        local ui = W._ui

        local function under(w, root)
            local q = w
            while q do
                if q == root then return true end
                q = q.GetParent and q:GetParent()
            end
        end
        -- Hover and click every widget of the current step (cards, toggles, links).
        local function poke(label)
            local hot = H.findAll(function(w)
                return w.GetScript and w.HasScript and w:HasScript("OnClick") and w:GetScript("OnClick")
                    and H.visible(w) and under(w, ui.stepArea)
            end)
            for i, w in ipairs(hot) do
                -- A pick that moves on (a card's Advance) ends this step's pass.
                if ui.title:GetText() ~= label or not H.visible(w) then break end
                H.phase = label .. ": widget " .. i .. "/" .. #hot
                local enter = w:HasScript("OnEnter") and w:GetScript("OnEnter")
                if enter then H.call(enter, w) end
                H.call(w:GetScript("OnClick"), w, "LeftButton", false)
                H.run(0.1)
                local leave = w:HasScript("OnLeave") and w:GetScript("OnLeave")
                if leave then H.call(leave, w) end
            end
            return #hot
        end

        local seen, steps = {}, 0
        for _ = 1, 12 do
            if not W.IsShown() then break end
            local title = ui.title:GetText() or "?"
            local eyebrow = ui.eyebrow:GetText() or ""
            if seen[eyebrow .. title] then
                H.expect(false, "Next does not leave step \"" .. title .. "\"")
                break
            end
            seen[eyebrow .. title] = true
            steps = steps + 1
            local n = poke(title)
            -- The Modules step's clicks toggled modules off: Check All turns every one on.
            for _, fs in ipairs(H.findText("^Check All$")) do
                local b = fs:GetParent()
                if not (b:HasScript("OnClick") and under(b, ui.stepArea)) then break end
                H.phase = title .. ": Check All"
                H.call(b:GetScript("OnClick"), b, "LeftButton", false)
                H.run(0.1)
            end
            local texts = H.countVisibleText(ui.stepArea)
            H.out(("  %-14s %-34s %3d widgets %4d texts"):format(eyebrow, title, n, texts))
            H.expect(texts >= 2, "step \"" .. title .. "\" shows only " .. texts .. " texts")
            -- Next, unless a pick already moved on.
            if ui.title:GetText() == title then
                H.phase = title .. ": Next"
                H.call(ui.next:GetScript("OnClick"), ui.next, "LeftButton", false)
                H.run(1)
            end
            -- Finish: ReloadUI, then the pre-reload work stamps the first run (the
            -- harness does not reload, so the window stays).
            if G.EllesmereUIDB and G.EllesmereUIDB.setupWizardDone then break end
        end
        H.out(("  %d steps shown"):format(steps))
        H.expect(steps >= 5, "only " .. steps .. " wizard steps")
        H.expect(G.EllesmereUIDB and G.EllesmereUIDB.setupWizardDone, "Finish does not stamp setupWizardDone")
        H.phase = "idle"
        H.run(5)
    end,
}
