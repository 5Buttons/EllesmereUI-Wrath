-- EllesmereUI 3.3.5 port: chat bubbles. A 3.3.5 bubble is an unnamed WorldFrame child holding
-- the ChatBubble-Background backdrop texture and the FontString (Ui/ChatBubbleFrame.cpp). The
-- harness has no engine bubbles, so this builds the same shape by hand.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/cb.lua
return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales",
               "EllesmereUIBlizzardSkin", "EllesmereUIForeverEssentials" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUIBlizzardSkin", "EllesmereUIForeverEssentials" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Hunter", classFile = "HUNTER", classId = 3,
               race = "Orc", raceFile = "Orc", level = 80 },
    run = function(H)
        local G = H.G
        H.phase = "after login"
        H.run(3)
        local CB = G.EllesmereUI and G.EllesmereUI.ChatBubbles
        H.expect(CB ~= nil, "chat bubble module did not load")
        if not CB then return end

        local function FakeBubble(text)
            local f = G.CreateFrame("Frame", nil, G.WorldFrame)
            f:SetSize(120, 30)
            f:SetPoint("CENTER", G.WorldFrame, "CENTER", 0, 100)
            local bg = f:CreateTexture(nil, "BACKGROUND")
            bg:SetTexture("Interface\\Tooltips\\ChatBubble-Background")
            local fs = f:CreateFontString(nil, "ARTWORK")
            fs:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
            fs:SetTextColor(1, 1, 1, 1)
            fs:SetText(text)
            f:Hide()
            return f, bg, fs
        end
        local function OverlayWith(text)
            for _, w in ipairs(H.findText(text)) do
                if w:GetParent() ~= nil and w:GetParent():GetParent() == G.UIParent and H.visible(w) then return w end
            end
        end

        H.phase = "enable"
        local db = CB.DB(true)
        db.enabled = true
        H.call(CB.Refresh)
        H.expect(G.GetCVar("chatBubbles") == "1", "chatBubbles switch not held on")

        -- an existing nameplate-like child must not be taken for a bubble
        G.CreateFrame("Frame", nil, G.WorldFrame):CreateTexture():SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-BarFill")

        H.phase = "bubble built before the event"
        local f1, bg1, fs1 = FakeBubble("hello from say")
        H.fireEvent("CHAT_MSG_SAY", "hello from say", "Bob")
        f1:Show()
        H.run(0.1)
        H.expect(#CB._FindBubbles() >= 1, "fake bubble not discovered")
        H.expect(OverlayWith("hello from say") ~= nil, "no styled overlay for the say line")
        H.expect(bg1:GetAlpha() == 0 and fs1:GetAlpha() == 0, "Blizzard chrome/text not blanked")
        f1:Hide()
        H.run(0.1)
        H.expect(bg1:GetAlpha() == 1, "chrome not handed back on hide")
        H.expect(OverlayWith("hello from say") == nil, "overlay left standing after hide")

        H.phase = "bubble built after the event"
        H.fireEvent("CHAT_MSG_YELL", "late yell", "Bob")
        local f2, bg2 = FakeBubble("late yell")
        f2:Show()
        H.run(0.2)
        H.expect(OverlayWith("late yell") ~= nil, "late bubble not claimed by the retry")
        H.expect(bg2:GetAlpha() == 0, "late bubble chrome not blanked")

        H.phase = "options pages"
        H.slash("/eui")
        H.run(1)
        local EUI = G.EllesmereUI
        H.call(EUI.SelectModule, EUI, "EllesmereUIBlizzardSkin")
        H.run(0.3)
        H.call(EUI.SelectPage, EUI, "Chat Bubbles")
        H.run(0.3)
        H.expect(H.countVisibleText(G.EllesmereUIFrame) >= 5, "chat bubbles page empty")
        H.expect(#H.findText("Only works outside of Instances") == 0, "instance warning still shown")
        H.expect(#H.findText("^Emotes$") == 0, "emote channel still offered")
        H.call(EUI.SelectModule, EUI, "EllesmereUIForeverEssentials")
        H.run(0.3)
        H.call(EUI.SelectPage, EUI, "General")
        H.run(0.3)
        H.expect(#H.findText("CHARACTER SHEET") > 0, "character sheet section missing on Wrath Essentials > General")
        H.expect(#H.findText("Show Gems") > 0, "Show Gems toggle missing")

        H.phase = "disable"
        db.enabled = false
        H.call(CB.Refresh)
        H.run(0.1)
        H.expect(bg2:GetAlpha() == 1, "chrome not handed back on disable")
    end,
}
