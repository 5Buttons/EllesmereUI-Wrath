if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_ActionBars_TotemBar.lua (3.3.5a)
--
--  The shaman totem bar (MultiCastActionBarFrame) is a child of MainMenuBar,
--  which is hidden with the stock bar. Our container EABTotemBar takes it
--  over (EXTRA_BARS TotemBar; the extra-bar holder positions it like the
--  micro menu). Blizzard keeps driving the bar's contents and when it shows
--  (MultiCastActionBarFrame_Update, Show/HideMultiCastActionBar).
--
--  Two parts of the stock code would pull it back: UIParent's frame position
--  manager anchors it to MainMenuBar (ignoreFramePositionManager stops that),
--  and its slide OnUpdate re-anchors it to its parent's TOPLEFT every frame of
--  a slide. That OnUpdate is replaced by one that only finishes the slide
--  (state, completed, the hide at the end) without moving the frame.
-------------------------------------------------------------------------------
local bar = MultiCastActionBarFrame
if not bar then return end

local holder = CreateFrame("Frame", "EABTotemBar", UIParent)
holder:SetSize(230, 38)
-- Blizzard's spot: 30 px into the 1024 px bar, on top of it (53 px high).
holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOM", -512 + 30, 53)

bar.ignoreFramePositionManager = true
bar:SetParent(holder)
bar:ClearAllPoints()
bar:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)

bar:SetScript("OnUpdate", function(self)
    if self.mode ~= "show" and self.mode ~= "hide" then return end
    if InCombatLockdown() then return end  -- protected children: finish after combat
    self.completed = true
    if self.mode == "show" then
        self.state = "top"
    else
        self.state = "bottom"
        self:Hide()
    end
    self.mode = "none"
end)
