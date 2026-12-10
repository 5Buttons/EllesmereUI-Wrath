--------------------------------------------------------------------------------
--  Compat_Quest.lua  (3.3.5a backport)
--
--  The quest log as the Quest Tracker reads it on WoW Forever: C_QuestLog by
--  questID, C_SuperTrack, C_GossipInfo's quest lists, the Classic-shaped
--  reward getters that take a questID, and the events QUEST_ACCEPTED,
--  QUEST_WATCH_UPDATE (questID), QUEST_WATCH_LIST_CHANGED, QUEST_REMOVED,
--  QUEST_TURNED_IN and SUPER_TRACKING_CHANGED.
--
--  3.3.5 reads the quest log by log index, and the reward and text getters
--  read the selected quest; here they select the quest, read, and restore the
--  selection. GetQuestLogTitle reaches every entry: the quests under a
--  collapsed header come after the shown entries (CGQuestLog::
--  FilterAndSortQuests), so a questID is found even then, while
--  C_QuestLog.GetNumQuestLogEntries counts the shown entries as 3.3.5 does.
--  Focus (super tracking) is this session's choice only: 3.3.5 has none.
--------------------------------------------------------------------------------
local C = EUI_COMPAT
if not C then return end
local env = EUI_ENV
local GetQuestLogTitle, GetQuestLogSelection, SelectQuestLogEntry =
      GetQuestLogTitle, GetQuestLogSelection, SelectQuestLogEntry

env.Enum.QuestFrequency = env.Enum.QuestFrequency or { Default = 0, Daily = 1, Weekly = 2 }
env.Enum.QuestWatchType = env.Enum.QuestWatchType or { Automatic = 0, Manual = 1 }
env.Enum.QuestClassification = env.Enum.QuestClassification or {
    Important = 0, Legendary = 1, Campaign = 2, Calling = 3, Meta = 4, Recurring = 5,
    Questline = 6, Normal = 7, BonusObjective = 8, Threat = 9, WorldQuest = 10,
}
-- env assignments land in _G (Compat_Env): C.Def keeps these private.
local K = rawget(env, "Constants")
if not K then K = setmetatable({}, { __index = _G.Constants }); C.Def("Constants", K) end
K.QuestWatchConsts = { MAX_QUEST_WATCHES = MAX_WATCHABLE_QUESTS or 25 }
-- 3.3.5's macro window (Blizzard_MacroUI) holds 36 account and 18 character macros.
K.MacroConsts = { MAX_ACCOUNT_MACROS = 36, MAX_CHARACTER_MACROS = 18 }

local MAX_ENTRIES = 100   -- 25 quests and their headers

-- The questID at a log index (nil for a header or past the end).
local function QID(i)
    if not i then return nil end
    local title, _, _, _, isHeader, _, _, _, id = GetQuestLogTitle(i)
    if title and not isHeader and id and id ~= 0 then return id end
end

-- questID -> log index, checked on each read and rebuilt when stale.
local idxOf = {}
local function Index(questID)
    if not questID then return nil end
    local i = idxOf[questID]
    if i and QID(i) == questID then return i end
    wipe(idxOf)
    for n = 1, MAX_ENTRIES do
        local title, _, _, _, isHeader, _, _, _, id = GetQuestLogTitle(n)
        if not title then break end
        if not isHeader and id and id ~= 0 then idxOf[id] = n end
    end
    return idxOf[questID]
end
C.QuestLogIndex = Index

-- Runs fn(...) with the quest selected, then selects the previous entry again.
local function WithSelected(questID, fn, ...)
    local i = Index(questID)
    if not i then return fn(...) end
    local prev = GetQuestLogSelection()
    if prev == i then return fn(...) end
    SelectQuestLogEntry(i)
    local a, b, c, d, e, f = fn(...)
    SelectQuestLogEntry(prev or 0)
    return a, b, c, d, e, f
end
C.WithQuestSelected = WithSelected

local QL = C.NS("C_QuestLog")
QL.GetNumQuestLogEntries = function() return GetNumQuestLogEntries() end
QL.GetInfo = function(i)
    local title, level, tag, group, isHeader, isCollapsed, complete, daily, id = GetQuestLogTitle(i)
    if not title then return nil end
    return {
        title = title, level = level, difficultyLevel = level, suggestedGroup = group or 0,
        isHeader = isHeader and true or false, isCollapsed = isCollapsed and true or false,
        isComplete = complete == 1, frequency = daily and 1 or 0,
        questClassification = daily and 5 or 7,   -- Recurring / Normal
        questID = (not isHeader and id ~= 0) and id or nil, questLogIndex = i,
        isOnMap = false, hasLocalPOI = false, isHidden = false, isTask = false,
        isBounty = false, isStory = false, isScaling = false, isAutoComplete = false,
        startEvent = false, overridesSortOrder = false, readyForTranslation = true,
        questTag = tag,
    }
end
QL.GetLogIndexForQuestID = Index
QL.GetQuestIDForLogIndex = QID
QL.IsOnQuest = function(id) return Index(id) ~= nil end
QL.GetTitleForQuestID = function(id)
    local i = Index(id)
    return i and (GetQuestLogTitle(i)) or nil
end
QL.GetQuestDifficultyLevel = function(id)
    local i = Index(id)
    return i and select(2, GetQuestLogTitle(i)) or nil
end
QL.IsComplete = function(id)
    local i = Index(id)
    return i ~= nil and select(7, GetQuestLogTitle(i)) == 1
end
QL.IsFailed = function(id)
    local i = Index(id)
    return i ~= nil and select(7, GetQuestLogTitle(i)) == -1
end
QL.GetTrivialRange = function() return GetQuestGreenRange() end
QL.IsQuestTrivial = function(id)
    local level = QL.GetQuestDifficultyLevel(id)
    if not level or level <= 0 then return false end
    return level - UnitLevel("player") < -GetQuestGreenRange()
end
QL.IsPushableQuest = function(id)
    local i = Index(id)
    return i ~= nil and GetQuestLogPushable(i) == 1
end

-- "Kobold Vermin slain: 3/10": the counts end the text.
QL.GetQuestObjectives = function(id)
    local list = {}
    local i = Index(id)
    if not i then return list end
    for o = 1, GetNumQuestLeaderBoards(i) or 0 do
        local text, kind, done = GetQuestLogLeaderBoard(o, i)
        local have, need = (text or ""):match("(%d+)%s*/%s*(%d+)%s*$")
        list[o] = {
            text = text or "", type = kind or "", finished = done and true or false,
            numFulfilled = tonumber(have) or (done and 1 or 0), numRequired = tonumber(need) or 1,
        }
    end
    return list
end

QL.GetNumQuestWatches = function() return GetNumQuestWatches() end
QL.GetQuestIDForQuestWatchIndex = function(w) return QID(GetQuestIndexForWatch(w)) end
QL.GetQuestWatchType = function(id)
    local i = Index(id)
    if i and IsQuestWatched(i) then return 1 end
end
QL.AddQuestWatch = function(id)
    local i = Index(id)
    if i then AddQuestWatch(i) end
    return i ~= nil
end
QL.RemoveQuestWatch = function(id)
    local i = Index(id)
    if i then RemoveQuestWatch(i) end
    return i ~= nil
end

-- Timed quests: { questID, questTimer (seconds left) } in log order.
QL.GetQuestTimers = function()
    local out = {}
    local t = { GetQuestTimers() }
    for n = 1, #t do
        local id = QID(GetQuestIndexForTimer(n))
        if id then out[#out + 1] = { questID = id, questTimer = t[n] } end
    end
    return out
end
QL.GetTimeAllowed = function() return nil end   -- the total is not known on 3.3.5
QL.GetMaxNumQuestsCanAccept = function() return MAX_QUESTLOG_QUESTS or 25 end
QL.GetNextWaypointText = function() return nil end
QL.GetDistanceSqToQuest = function() return nil end
QL.GetMapForQuestPOIs = function() return nil end
-- Quest points on a map (upstream 10.1's Zone Only filter and zone sort): 3.3.5
-- has no such list here, so none; the tracker falls back to isOnMap then.
QL.GetQuestsOnMap = function() return {} end
QL.SetSelectedQuest = function(id)
    local i = Index(id)
    if i then SelectQuestLogEntry(i) end
end
QL.GetSelectedQuest = function() return QID(GetQuestLogSelection()) end
QL.SetAbandonQuest = function() SetAbandonQuest() end
QL.AbandonQuest = function() AbandonQuest() end
QL.CanAbandonQuest = function(id) return Index(id) ~= nil end
QL.ShouldShowQuestRewards = function() return true end
QL.GetQuestTagInfo = function(id)
    local i = Index(id)
    local tag = i and select(3, GetQuestLogTitle(i))
    if tag and tag ~= "" then return { tagName = tag } end
end
QL.GetQuestRewardCurrencies = function() return {} end
QL.IsQuestFlaggedCompleted = function() return false end

-- The Classic shapes that take a questID (3.3.5 reads the selected quest).
local function Selected(name)
    local real = _G[name]
    C.Def(name, function(id, ...)
        if id == nil then return real(...) end
        return WithSelected(id, real, ...)
    end)
end
Selected("GetQuestLogRewardXP")
Selected("GetQuestLogRewardMoney")
Selected("GetNumQuestLogRewards")
Selected("GetNumQuestLogChoices")
Selected("GetQuestLogRewardHonor")
-- (index, questID)
for _, name in ipairs({ "GetQuestLogRewardInfo", "GetQuestLogChoiceInfo" }) do
    local real = _G[name]
    C.Def(name, function(n, id)
        if id == nil then return real(n) end
        return WithSelected(id, real, n)
    end)
end
-- (logIndex)
do
    local real = GetQuestLogQuestText
    C.Def("GetQuestLogQuestText", function(i)
        local id = QID(i)
        if not id then return real() end
        return WithSelected(id, real)
    end)
end
-- GetQuestLink(questID); 3.3.5 takes the log index.
do
    local real = GetQuestLink
    C.Def("GetQuestLink", function(id)
        local i = Index(id)
        return i and real(i) or nil
    end)
end
C.Def("GetQuestProgressBarPercent", function() return 0 end)
C.Def("GetQuestID", function() return 0 end)
C.Def("GetQuestExpansion", function() return 2 end)
C.Def("GetServerExpansionLevel", function() return 2 end)
C.Def("IsPlayerMoving", function() return GetUnitSpeed("player") > 0 end)
C.Def("SecondsToClock", function(s)
    s = math.max(math.floor(s or 0), 0)
    local h, m = math.floor(s / 3600), math.floor(s % 3600 / 60)
    if h > 0 then return string.format("%d:%02d:%02d", h, m, s % 60) end
    return string.format("%d:%02d", m, s % 60)
end)

--------------------------------------------------------------------------------
--  Focus (super tracking): kept for the session.
--------------------------------------------------------------------------------
local ST = C.NS("C_SuperTrack")
local superID = 0
ST.GetSuperTrackedQuestID = function() return superID end
ST.SetSuperTrackedQuestID = function(id)
    id = id or 0
    if id == superID then return end
    superID = id
    C.FireSynthetic("SUPER_TRACKING_CHANGED")
end
ST.IsSuperTrackingQuest = function() return superID ~= 0 end
ST.IsSuperTrackingAnything = ST.IsSuperTrackingQuest

C.NS("C_TradeSkillUI").GetRecipesTracked = function() return {} end
-- WoW Forever's title parts: "[12] " before the title, "(Elite)" after it.
local QU = C.NS("QuestUtilsOverrides")
QU.GetQuestTitlePrefix = function(info)
    local level = info and info.difficultyLevel
    if level and level > 0 then return "[" .. level .. "] " end
end
QU.GetQuestTagText = function(id)
    local i = Index(id)
    local tag = i and select(3, GetQuestLogTitle(i))
    if tag and tag ~= "" then return "(" .. tag .. ")" end
end
local TI = C.NS("C_TooltipInfo")
if not TI.GetQuestPartyProgress then TI.GetQuestPartyProgress = function() return nil end end

-- A quest's link into the open chat box (true when it went in).
C.NS("ChatFrameUtil").TryInsertQuestLinkForQuestID = function(id)
    local link = env.GetQuestLink(id)
    return link and ChatEdit_InsertLink(link) and true or false
end
C.DefMissing("QUEST_WATCH_QUEST_READY", "Ready for turn-in")
C.DefMissing("SUPER_TRACK_QUEST", "Focus Quest")
C.DefMissing("STOP_SUPER_TRACK_QUEST", "Stop Focusing")
C.DefMissing("TRACKER_HEADER_QUESTS", QUESTS_LABEL or "Quests")
C.DefMissing("UNTRACK_QUEST_ABBREV", "Untrack")
C.DefMissing("RETRIEVING_DATA", "Retrieving data")
C.DefMissing("BONUS_OBJECTIVE_EXPERIENCE_FORMAT", "%d experience")
C.DefMissing("LE_PARTY_CATEGORY_HOME", 1)
C.DefMissing("LE_PARTY_CATEGORY_INSTANCE", 2)
C.DefMissing("DIM_RED_FONT_COLOR", { r = 0.75, g = 0.15, b = 0.15 })

--------------------------------------------------------------------------------
--  Gossip quest lists. 3.3.5 has no questID there: the list position stands
--  in for it, and the Select calls take it back.
--------------------------------------------------------------------------------
local GI = C.NS("C_GossipInfo")
GI.GetActiveQuests = function()
    local t, out = { GetGossipActiveQuests() }, {}
    for n = 1, #t, 4 do
        out[#out + 1] = { title = t[n], questLevel = t[n + 1], isTrivial = t[n + 2] and true or false,
            isComplete = t[n + 3] and true or false, questID = #out + 1 }
    end
    return out
end
GI.GetAvailableQuests = function()
    local t, out = { GetGossipAvailableQuests() }, {}
    for n = 1, #t, 5 do
        out[#out + 1] = { title = t[n], questLevel = t[n + 1], isTrivial = t[n + 2] and true or false,
            frequency = t[n + 3] and 1 or 0, repeatable = t[n + 4] and true or false, questID = #out + 1 }
    end
    return out
end
GI.SelectActiveQuest = function(n) SelectGossipActiveQuest(n) end
GI.SelectAvailableQuest = function(n) SelectGossipAvailableQuest(n) end

--------------------------------------------------------------------------------
--  Events
--------------------------------------------------------------------------------
local function xIndexToID(real, i) return QID(i) end
C.EVENT_TRANSFORM.QUEST_ACCEPTED = xIndexToID
C.EVENT_TRANSFORM.QUEST_WATCH_UPDATE = xIndexToID
for _, e in ipairs({ "QUEST_WATCH_LIST_CHANGED", "QUEST_REMOVED", "QUEST_TURNED_IN",
                     "SUPER_TRACKING_CHANGED" }) do
    C.EVENT_SYNTH[e] = true
end
C.EVENT_DROP.TRACKED_RECIPE_UPDATE = true
C.EVENT_DROP.TRACKED_ACHIEVEMENT_LIST_CHANGED = true
C.EVENT_DROP.ITEM_DATA_LOAD_RESULT = true

-- Watch list edits from anywhere (the quest log, the auto watch on accept, the
-- tracker): QUEST_WATCH_LIST_CHANGED(questID, added).
hooksecurefunc("AddQuestWatch", function(i)
    local id = QID(i)
    if id then C.FireSynthetic("QUEST_WATCH_LIST_CHANGED", id, true) end
end)
hooksecurefunc("RemoveQuestWatch", function(i)
    local id = QID(i or GetQuestLogSelection())
    if id then C.FireSynthetic("QUEST_WATCH_LIST_CHANGED", id, false) end
end)

-- QUEST_REMOVED: a questID gone from the log. The title on the reward page
-- names a quest being turned in; when it leaves the log it also fires
-- QUEST_TURNED_IN(questID, xp, money).
local inLog, seen = {}, {}
local turningIn, turnXP, turnMoney
local f = CreateFrame("Frame")
f:RegisterEvent("QUEST_LOG_UPDATE")
f:RegisterEvent("QUEST_COMPLETE")
f:SetScript("OnEvent", function(_, event)
    if event == "QUEST_COMPLETE" then
        turningIn, turnXP, turnMoney = GetTitleText(), GetRewardXP() or 0, GetRewardMoney() or 0
        return
    end
    wipe(seen)
    for n = 1, MAX_ENTRIES do
        local title, _, _, _, isHeader, _, _, _, id = GetQuestLogTitle(n)
        if not title then break end
        if not isHeader and id and id ~= 0 then seen[id] = title end
    end
    -- An empty read at login or a loading screen is no removal.
    -- (Quests whose data is not cached yet are left out of the log too.)
    if next(seen) == nil and next(inLog, next(inLog)) ~= nil then return end
    for id, title in pairs(inLog) do
        if not seen[id] then
            inLog[id] = nil
            C.FireSynthetic("QUEST_REMOVED", id)
            if turningIn and title == turningIn then
                turningIn = nil
                C.FireSynthetic("QUEST_TURNED_IN", id, turnXP, turnMoney)
            end
        end
    end
    for id, title in pairs(seen) do inLog[id] = title end
end)
