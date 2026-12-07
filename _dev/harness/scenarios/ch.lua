-- EllesmereUI 3.3.5 port, PLAN step 10: Chat load, the chat events a session sees, the
-- text reaching the chat windows, a hover and a click on each sidebar widget, the options.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/ch.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUIChat" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIChat" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    run = function(H)
        local G = H.G
        local EUI = G.EllesmereUI
        H.phase = "after login"
        H.run(3)

        -- Chat events with their 3.3.5 arguments (text, sender, language, channel
        -- string, target, flags, zone id, channel number, channel name, counter, guid).
        local guid = "0x0000000000000042"
        local function msg(ev, text, sender, chanStr, chanNum, chanName)
            H.phase = "event " .. ev
            H.fireEvent(ev, text, sender or "Arthas", "Common", chanStr or "", "", "", 0,
                chanNum or 0, chanName or "", 1, guid)
            H.run(0.2)
        end
        -- The server sends each window's message groups; the harness has none.
        for _, grp in ipairs({ "SAY", "YELL", "GUILD", "PARTY", "RAID", "WHISPER", "CHANNEL", "EMOTE",
                               "SYSTEM", "LOOT" }) do
            H.call(G.ChatFrame_AddMessageGroup, G.ChatFrame1, grp)
        end
        H.call(G.ChatFrame_AddChannel, G.ChatFrame1, "Trade - City")
        local before = G.ChatFrame1:GetNumMessages()
        msg("CHAT_MSG_SAY", "hello world")
        msg("CHAT_MSG_YELL", "loud")
        msg("CHAT_MSG_GUILD", "guild text")
        msg("CHAT_MSG_PARTY", "party text")
        msg("CHAT_MSG_RAID", "raid text")
        msg("CHAT_MSG_WHISPER", "psst")
        msg("CHAT_MSG_WHISPER_INFORM", "psst back", "Jaina")
        msg("CHAT_MSG_CHANNEL", "lfg ICC", "Thrall", "2. Trade - City", 2, "Trade - City")
        msg("CHAT_MSG_EMOTE", "waves")
        H.phase = "event CHAT_MSG_SYSTEM"
        H.fireEvent("CHAT_MSG_SYSTEM", "You are now AFK.")
        H.run(0.2)
        H.phase = "event CHAT_MSG_LOOT"
        H.fireEvent("CHAT_MSG_LOOT", "You receive loot: |cff9d9d9d|Hitem:2589:0:0:0:0:0:0:0:80|h[Linen Cloth]|h|r.")
        H.run(0.5)
        local got = G.ChatFrame1:GetNumMessages() - before
        H.out(("  ChatFrame1 gained %d messages"):format(got))
        H.expect(got >= 8, "only " .. got .. " chat messages reached ChatFrame1")

        -- The edit box: open, type a command, send.
        H.phase = "edit box"
        H.call(G.ChatFrame_OpenChat, "/s test", G.DEFAULT_CHAT_FRAME)
        H.run(0.3)
        local eb = G.ChatFrame1EditBox
        if eb and eb:IsShown() then
            local enter = eb:GetScript("OnEnterPressed")
            if enter then H.call(enter, eb) end
        end
        H.run(0.5)

        -- Hover and click every widget of the chat panel (sidebar, tabs, buttons).
        local d = EUI._chatCFD and EUI._chatCFD(G.ChatFrame1) or {}
        local roots = { [G.ChatFrame1] = true, [G.GeneralDockManager or 0] = true }
        if d.sidebar then roots[d.sidebar] = true end
        if d.bg then roots[d.bg] = true end
        local function under(w)
            local q = w
            while q do
                if roots[q] then return true end
                local n = q.GetName and q:GetName()
                if n and n:find("^ChatFrame%d+Tab") then return true end
                q = q.GetParent and q:GetParent()
            end
        end
        local hot = H.findAll(function(w)
            return w.GetScript and w.HasScript and w:HasScript("OnEnter")
                and w:GetScript("OnEnter") and H.visible(w) and under(w)
        end)
        H.out(("  %d hoverable chat widgets"):format(#hot))
        for i, w in ipairs(hot) do
            local n = w:GetName() or tostring(i)
            H.phase = "hover " .. n
            H.call(w:GetScript("OnEnter"), w)
            H.run(0.2)
            local click = w:HasScript("OnClick") and w:GetScript("OnClick")
            H.phase = "click " .. n
            if click and w:GetObjectType() ~= "CheckButton" then H.call(click, w, "LeftButton", false) end
            H.run(0.2)
            local leave = w:GetScript("OnLeave")
            if leave then H.call(leave, w) end
            H.run(0.1)
        end
        H.call(G.CloseAllWindows)
        H.run(1)

        -- Options: every Chat page
        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("Chat") then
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
        H.expect(pages > 0, "no Chat option pages")
        H.slash("/eui")
        H.run(1)
        H.phase = "idle"
        H.run(10)
    end,
}
