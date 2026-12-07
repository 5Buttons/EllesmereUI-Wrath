-- EllesmereUI 3.3.5 port, PLAN step 15b: Quest Tracker. A quest log of two zones and
-- three quests (stubbed 3.3.5 quest log API): the custom tracker lists the watched
-- quests, follows a new watch, objective progress and a turn-in, opens the quest
-- log on a click, then every option page.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/qt.lua
local LOG = {
    { "Elwynn Forest", header = true },
    { "The Fargodeep Mine", 10, id = 62, obj = { { "Kobold Vermin slain: 3/10", "monster" } } },
    { "A Threat Within", 8, id = 783, obj = {} , complete = true },
    { "Westfall", header = true },
    { "The Defias Brotherhood", 18, id = 65, obj = { { "Defias Messenger slain: 0/1", "monster" } } },
}
local watches = { 62 }
local selected = 0
local function entry(i) return LOG[i] end
local function indexOf(id)
    for i, e in ipairs(LOG) do if e.id == id then return i end end
end
local function numQuests()
    local n = 0
    for _, e in ipairs(LOG) do if not e.header then n = n + 1 end end
    return n
end
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales",
               "EllesmereUIQuestTracker" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIQuestTracker" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Warrior", classFile = "WARRIOR", classId = 1,
               race = "Human", raceFile = "Human", level = 12 },
    stubs = {
        GetNumQuestLogEntries = function() return #LOG, numQuests() end,
        GetQuestLogTitle = function(i)
            local e = entry(i)
            if not e then return nil end
            if e.header then return e[1], 0, nil, 0, 1, nil, nil, nil, 0 end
            return e[1], e[2], nil, 0, nil, nil, e.complete and 1 or nil, nil, e.id
        end,
        GetNumQuestWatches = function() return #watches end,
        GetQuestIndexForWatch = function(w) return watches[w] and indexOf(watches[w]) end,
        IsQuestWatched = function(i)
            local e = entry(i)
            for _, id in ipairs(watches) do if e and id == e.id then return 1 end end
        end,
        AddQuestWatch = function(i)
            local e = entry(i)
            if e and e.id then watches[#watches + 1] = e.id end
        end,
        RemoveQuestWatch = function(i)
            local e = entry(i or selected)
            for n = #watches, 1, -1 do if e and watches[n] == e.id then table.remove(watches, n) end end
        end,
        GetNumQuestLeaderBoards = function(i) local e = entry(i or selected); return e and e.obj and #e.obj or 0 end,
        GetQuestLogLeaderBoard = function(o, i)
            local e = entry(i); local ob = e and e.obj and e.obj[o]
            if not ob then return nil end
            return ob[1], ob[2], ob.done and 1 or nil
        end,
        GetQuestLogSelection = function() return selected end,
        SelectQuestLogEntry = function(i) selected = i end,
        GetQuestLogPushable = function() return 1 end,
        GetQuestLink = function(i)
            local e = entry(i)
            return e and e.id and ("|cffffff00|Hquest:%d:%d|h[%s]|h|r"):format(e.id, e[2], e[1]) or nil
        end,
        GetQuestLogCompletionText = function() return nil end,
        GetQuestLogQuestText = function()
            local e = entry(selected)
            return e and (e[1] .. " description") or nil, e and (e[1] .. " objectives") or nil
        end,
        GetQuestLogRewardXP = function() return 450 end,
        GetQuestLogRewardMoney = function() return 120 end,
        GetNumQuestLogRewards = function() return 0 end,
        GetNumQuestLogChoices = function() return 0 end,
        GetQuestTimers = function() end,
        GetQuestLogSpecialItemInfo = function() return nil end,
        GetQuestGreenRange = function() return 5 end,
        GetQuestSortIndex = function(i) return i end,
        GetQuestLogRequiredMoney = function() return 0 end,
        GetQuestLogTimeLeft = function() return nil end,
        GetQuestLogGroupNum = function() return 0 end,
        GetQuestLogRewardSpell = function() return nil end,
        GetQuestLogRewardHonor = function() return 0 end,
        GetQuestLogRewardTalents = function() return 0 end,
        GetQuestLogRewardArenaPoints = function() return 0 end,
        GetNumQuestLogRewardFactions = function() return 0 end,
        GetQuestLogRewardTitle = function() return nil end,
        GetTitleText = function() return "A Threat Within" end,
        GetRewardXP = function() return 450 end,
        GetRewardMoney = function() return 120 end,
    },
    run = function(H)
        local G = H.G
        local EUI = G.EllesmereUI
        H.phase = "after login"
        H.run(3)
        H.expect(G.EllesmereUIQuestTrackerDB ~= nil, "the module's saved variables were not set up")
        local tracker = G.EUI_CustomQuestTracker
        H.expect(tracker ~= nil, "the custom tracker was not built")
        H.expect(G.WatchFrame == nil or not H.visible(G.WatchFrame), "Blizzard's WatchFrame still shows")

        local function ev(name, ...)
            H.phase = "event " .. name
            H.fireEvent(name, ...)
            H.run(0.5)
        end
        local function shows(text)
            local hits = H.findText(text, "FontString")
            for _, fs in ipairs(hits) do
                local p = fs
                while p do
                    if p == tracker then return true end
                    p = p.GetParent and p:GetParent()
                end
            end
            return false
        end
        ev("PLAYER_ENTERING_WORLD")
        ev("QUEST_LOG_UPDATE")
        H.out("  tracker texts: " .. H.countVisibleText(tracker))
        H.expect(tracker and H.visible(tracker), "the tracker is hidden with a watched quest")
        H.expect(shows("Fargodeep"), "the watched quest is not listed")
        H.expect(shows("Kobold Vermin slain: 3/10"), "its objective is not listed")
        H.expect(not shows("Defias Brotherhood"), "an unwatched quest is listed")

        -- A watch from the quest log (shift-click there).
        H.phase = "add watch"
        H.call(G.AddQuestWatch, 5)
        ev("QUEST_LOG_UPDATE")
        H.expect(shows("Defias Brotherhood"), "a quest watched from the quest log is not listed")

        -- Objective progress.
        LOG[2].obj[1][1] = "Kobold Vermin slain: 4/10"
        ev("QUEST_WATCH_UPDATE", 2)
        ev("QUEST_LOG_UPDATE")
        H.expect(shows("Kobold Vermin slain: 4/10"), "objective progress is not shown")

        -- A complete quest, watched: its turn-in line.
        H.call(G.AddQuestWatch, 3)
        ev("QUEST_LOG_UPDATE")
        H.expect(shows("A Threat Within"), "the complete quest is not listed")

        -- Click a quest title: the quest log opens at it.
        H.phase = "quest click"
        for _, fs in ipairs(H.findText("Fargodeep", "FontString")) do
            local b = fs:GetParent()
            if b and b.GetObjectType and b:GetObjectType() == "Button" then
                H.click(b, "LeftButton")
                H.run(0.3)
                H.out("  quest details after click: " .. tostring(G.QuestLogDetailFrame and H.visible(G.QuestLogDetailFrame)))
                H.click(b, "RightButton")
                H.run(0.3)
                break
            end
        end
        if G.QuestLogDetailFrame then G.HideUIPanel(G.QuestLogDetailFrame) end
        H.run(0.3)

        -- Focus.
        H.phase = "focus"
        H.call(G.EllesmereUIQuestTracker.CustomQuestActions.Focus, 62)
        H.run(0.5)

        -- Turn-in: the reward page, then the quest leaves the log.
        ev("QUEST_COMPLETE")
        table.remove(LOG, 3)
        table.remove(watches, 3)   -- the game drops the watch with the quest
        ev("QUEST_LOG_UPDATE")
        H.expect(not shows("A Threat Within"), "a turned-in quest is still listed")
        H.expect(shows("Fargodeep"), "the other quests went with the turn-in")

        -- Untrack from the tracker (watch list follows).
        H.phase = "untrack"
        H.call(G.EllesmereUIQuestTracker.CustomQuestActions.Untrack, 65)
        ev("QUEST_LOG_UPDATE")
        H.expect(not shows("Defias Brotherhood"), "an untracked quest is still listed")
        H.expect(#watches == 1, "untrack left the game's watch list at " .. #watches)

        -- Details window.
        H.phase = "details"
        H.call(G.EllesmereUIQuestTracker.ShowQuestDetails, 62)
        H.run(0.5)

        -- Options: every Quest Tracker page
        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("QuestTracker") then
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
        H.expect(pages > 0, "no Quest Tracker option pages")
        H.slash("/eui")
        H.run(1)
        H.phase = "idle"
        H.run(10)
    end,
}
