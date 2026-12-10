-- EllesmereUI 3.3.5 port: Quality of Life's Train All button must not sit on
-- the trainer's money display (2026-12-10 "train all button overlays with gold").
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/trainer.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUILocales", "EllesmereUIBlizzardSkin", "EllesmereUIQoL" },
    tested = { "EllesmereUI", "EllesmereUIBlizzardSkin", "EllesmereUIQoL" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF", edit = function(var, G)
        if var == "EllesmereUIDB" then G.EllesmereUIDB.trainAllButton = true end
    end },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        H.run(2)
        G.GetNumTrainerServices = function() return 2 end
        G.GetTrainerServiceInfo = function(i) return "Holy Shock", "Rank " .. (i + 1), "available", false end
        G.GetTrainerServiceCost = function() return 1040, false, 0 end
        G.GetMoney = function() return 116774480 end
        H.call(G.LoadAddOn, "Blizzard_TrainerUI")
        H.run(0.5)
        H.call(G.ShowUIPanel, G.ClassTrainerFrame)
        H.run(0.5)
        H.call(G.ClassTrainerFrame_Update)
        H.run(0.3)
        local b, m, f = G.EUI_TrainAllButton, G.ClassTrainerMoneyFrame, G.ClassTrainerFrame
        H.expect(b and b:IsVisible(), "no Train All button")
        if not (b and m) then return end
        local function box(x) return x:GetLeft(), x:GetRight(), x:GetBottom(), x:GetTop() end
        local bl, br, bb, bt = box(b)
        local ml, mr, mb, mt = box(m)
        H.out(("  train all %.0f-%.0f x %.0f-%.0f, money %.0f-%.0f x %.0f-%.0f, frame %.0f-%.0f"):format(
            bl, br, bb, bt, ml, mr, mb, mt, f:GetLeft(), f:GetRight()))
        local overlap = bl < mr and br > ml and bb < mt and bt > mb
        H.expect(not overlap, "Train All overlaps the money display")
        H.expect(bl >= f:GetLeft() and br <= f:GetRight(), "Train All outside the window")
        local dd = G.ClassTrainerFrameFilterDropDown
        H.expect(br <= dd:GetLeft() + 17, "Train All runs into the Filter box")
    end,
}
