if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_Mail335.lua
--
--  The mailbox in the retail look, on top of the window shell Windows335 lays
--  on MailFrame / OpenMailFrame (key "mail"):
--    inbox      flat rows (no MailItemBorder crest, no empty-slot art), the
--               letter icon squared with a 1px edge, sender white / subject
--               light grey while unread, both dimmed once read;
--               the Prev/Next spell-book page buttons as small boxed arrows
--               without their PREV/NEXT labels; an "Open All" button
--    open mail  item, money and letter buttons as the house item slots
--    send mail  dark boxed attachment slots
--  Open All (3.3.5 has none): walks the inbox from the last letter down, takes
--  the money, then each attachment, one request per tick; skips C.O.D. and GM
--  letters and stops when the bags are full or the mailbox closes.
-------------------------------------------------------------------------------
local ADDON_NAME, ns = ...

local WSkin = ns.WSkin
if not (WSkin and WSkin.RegisterWindow) then return end
local Theme = WSkin.Theme
local GetFFD = WSkin.GetFFD

-- local PLATE = { 0.15, 0.15, 0.15, 0.55 }
-- retail draws all seven rows, empty or not: dark boxes split by grey lines
-- (wish 2026-12-10, retail vs 3.3.5 screenshot)
local PLATE = { 0.09, 0.09, 0.09, 0.85 }        -- empty row
local PLATE_FILLED = { 0.14, 0.14, 0.14, 0.9 }  -- row with a letter
local LINE = { 0.28, 0.28, 0.28, 1 }
local OPEN_ALL = "Open All"
local TICK = 0.35          -- seconds between two take requests
local STUCK = 8            -- same letter unchanged this many ticks -> skip it

-------------------------------------------------------------------------------
--  Inbox rows
-------------------------------------------------------------------------------
local function Row(i)
    local row = _G["MailItem" .. i]
    if not row then return end
    local d = GetFFD(row)
    if d.mail335 then return end
    d.mail335 = true
    -- the crest (two MailItemBorder halves) and the brown separator line
    for _, r in ipairs({ row:GetRegions() }) do
        if r:GetObjectType() == "Texture" then r:Hide() end
    end
    local plate = WSkin.SolidTex(row, "BACKGROUND", PLATE[1], PLATE[2], PLATE[3], PLATE[4])
    -- plate:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
    -- plate:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 1)
    -- plate:Hide()
    plate:SetAllPoints(row)
    d.plate = plate
    -- 1px lines: top, left, right on every row; the bottom one only under the
    -- last, so neighbours share a single separator
    local function line()
        return WSkin.SolidTex(row, "BORDER", LINE[1], LINE[2], LINE[3], LINE[4])
    end
    local t, l, r = line(), line(), line()
    t:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0); t:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0); t:SetHeight(1)
    l:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0); l:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0); l:SetWidth(1)
    r:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0); r:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0); r:SetWidth(1)
    if i == INBOXITEMS_TO_DISPLAY then
        local b = line()
        b:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0); b:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
        b:SetHeight(1)
    end

    local btn = _G["MailItem" .. i .. "Button"]
    local slot = _G["MailItem" .. i .. "ButtonSlot"]
    local icon = _G["MailItem" .. i .. "ButtonIcon"]
    if slot then slot:SetAlpha(0) end
    if btn and icon then
        btn:SetSize(34, 34)
        btn:ClearAllPoints()
        btn:SetPoint("LEFT", row, "LEFT", 5, 0)
        WSkin.SquareIcon(icon, btn)
        local hl = btn:GetHighlightTexture()
        if hl then hl:SetTexture(1, 1, 1, 0.12) end
        local ck = btn:GetCheckedTexture()
        if ck then ck:SetTexture(Theme.accR, Theme.accG, Theme.accB, 0.3) end
    end
end

local function SkinPager(btn, ch)
    if not btn then return end
    for _, r in ipairs({ btn:GetRegions() }) do
        -- the unnamed PREV / NEXT label next to the button
        if r:GetObjectType() == "FontString" then r:Hide() end
    end
    btn:SetSize(22, 22)
    WSkin.PageButton(btn, ch, 12)
end

-------------------------------------------------------------------------------
--  Open All
-------------------------------------------------------------------------------
local openAll
local runner = CreateFrame("Frame")
runner:Hide()
local cur, elapsed, tries, lastSig = 0, 0, 0, nil

local function FreeBagSlots()
    local n = 0
    for bag = 0, NUM_BAG_SLOTS do
        local free, family = GetContainerNumFreeSlots(bag)
        -- special bags (herbs, ammo ...) take only their own kind
        if free and (family == 0 or family == nil) then n = n + free end
    end
    return n
end

local function UpdateOpenAll()
    if not openAll then return end
    if runner:IsShown() then
        openAll:Disable()
    elseif GetInboxNumItems() > 0 then
        openAll:Enable()
    else
        openAll:Disable()
    end
end

local function Stop(msg)
    runner:Hide()
    runner:UnregisterAllEvents()
    if msg and UIErrorsFrame then UIErrorsFrame:AddMessage(msg, 1, 0.1, 0.1) end
    UpdateOpenAll()
end

-- One request per call; false when there is nothing left to take.
local function Step()
    local num = GetInboxNumItems()
    if cur > num then cur = num end
    while cur >= 1 do
        local _, _, _, _, money, cod, _, itemCount, _, _, _, _, isGM = GetInboxHeaderInfo(cur)
        money, cod = money or 0, cod or 0
        local sig = cur .. ":" .. money .. ":" .. (itemCount or 0)
        if sig == lastSig then tries = tries + 1 else tries, lastSig = 0, sig end
        if cod > 0 or isGM or tries >= STUCK then
            cur, tries, lastSig = cur - 1, 0, nil
        elseif money > 0 then
            TakeInboxMoney(cur)
            return true
        elseif itemCount and itemCount > 0 then
            if FreeBagSlots() == 0 then
                Stop(ERR_INV_FULL)
                return true
            end
            for j = 1, ATTACHMENTS_MAX_RECEIVE do
                if GetInboxItem(cur, j) then
                    TakeInboxItem(cur, j)
                    return true
                end
            end
            cur = cur - 1
        else
            cur = cur - 1
        end
    end
    return false
end

runner:SetScript("OnUpdate", function(self, dt)
    elapsed = elapsed + dt
    if elapsed < TICK then return end
    elapsed = 0
    if not Step() then Stop() end
end)
runner:SetScript("OnEvent", function(self, event, msg)
    if event == "MAIL_CLOSED" then
        Stop()
    elseif event == "UI_ERROR_MESSAGE" and (msg == ERR_INV_FULL or msg == ERR_ITEM_MAX_COUNT) then
        Stop()
    end
end)

local function StartOpenAll()
    if runner:IsShown() then return end
    cur, elapsed, tries, lastSig = GetInboxNumItems(), TICK, 0, nil
    runner:RegisterEvent("MAIL_CLOSED")
    runner:RegisterEvent("UI_ERROR_MESSAGE")
    runner:Show()
    UpdateOpenAll()
end
ns.Mail335 = { OpenAll = StartOpenAll, IsOpening = function() return runner:IsShown() end }

-------------------------------------------------------------------------------
--  Inbox update: colours, plates, Open All state
-------------------------------------------------------------------------------
local function UpdateInbox()
    for i = 1, INBOXITEMS_TO_DISPLAY do
        local row = _G["MailItem" .. i]
        local d = row and GetFFD(row)
        local btn = _G["MailItem" .. i .. "Button"]
        if d and d.plate and btn then
            local has = btn:IsShown() and btn.index
            -- d.plate:SetShown(has and true or false)
            local p = has and PLATE_FILLED or PLATE
            d.plate:SetTexture(p[1], p[2], p[3], p[4])
            if has then
                local wasRead = select(9, GetInboxHeaderInfo(btn.index))
                local sender = _G["MailItem" .. i .. "Sender"]
                local subject = _G["MailItem" .. i .. "Subject"]
                if wasRead then
                    sender:SetTextColor(0.6, 0.6, 0.6)
                    subject:SetTextColor(0.5, 0.5, 0.5)
                else
                    sender:SetTextColor(1, 1, 1)
                    subject:SetTextColor(0.8, 0.8, 0.8)
                end
            end
        end
    end
    UpdateOpenAll()
end

local function SkinInbox()
    for i = 1, INBOXITEMS_TO_DISPLAY do Row(i) end
    SkinPager(_G.InboxPrevPageButton, "<")
    SkinPager(_G.InboxNextPageButton, ">")

    openAll = CreateFrame("Button", "EUIMailOpenAllButton", _G.InboxFrame, "UIPanelButtonTemplate")
    openAll:SetSize(100, 22)
    openAll:SetPoint("CENTER", _G.InboxFrame, "BOTTOMLEFT", 182, 104)
    openAll:SetText(OPEN_ALL)
    openAll:SetScript("OnClick", StartOpenAll)
    WSkin.Button(openAll)

    -- the page number sat where Open All is now: right-aligned left of Next
    local page = _G.InboxCurrentPage
    if page then
        page:ClearAllPoints()
        page:SetPoint("RIGHT", _G.InboxNextPageButton, "LEFT", -6, 0)
        page:SetWidth(60)
        page:SetJustifyH("RIGHT")
    end

    hooksecurefunc("InboxFrame_Update", UpdateInbox)
    UpdateInbox()
end

-------------------------------------------------------------------------------
--  Open mail and send mail
-------------------------------------------------------------------------------
local function SkinOpenMail()
    WSkin.ItemButton(_G.OpenMailLetterButton)
    WSkin.ItemButton(_G.OpenMailMoneyButton)
    for i = 1, ATTACHMENTS_MAX_RECEIVE do
        WSkin.ItemButton(_G["OpenMailAttachmentButton" .. i])
    end
end

-- The send slots draw the item as their normal texture, so the item-slot skin
-- (which fades the normal texture) does not fit: a dark box under it instead.
local function SkinSendMail()
    for i = 1, ATTACHMENTS_MAX_SEND do
        local b = _G["SendMailAttachment" .. i]
        if b and not GetFFD(b).mail335 then
            GetFFD(b).mail335 = true
            local bg = WSkin.SolidTex(b, "BACKGROUND", Theme.insetR, Theme.insetG, Theme.insetB, Theme.insetA)
            bg:SetAllPoints(b)
            WSkin.AddBorder(b)
            local hl = b:GetHighlightTexture()
            if hl then hl:SetTexture(1, 1, 1, 0.12) end
        end
    end
end

WSkin.RegisterWindow({
    key = "mail",
    frames = { "MailFrame" },   -- built on first open (perf)
    apply = WSkin.WindowCallback("mail", function()
        SkinInbox()
        SkinOpenMail()
        SkinSendMail()
    end),
})
