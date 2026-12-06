if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_ActionBars_Disposal.lua
--
--  The hidden dump frame and the early disposal of Blizzard's stock action
--  bars, which runs while this file loads.
--  Loads after EllesmereUIActionBars.lua; reads ns._internals.
-------------------------------------------------------------------------------
local _, ns = ...

local _G = _G
local ipairs = ipairs
local InCombatLockdown = InCombatLockdown

local I = ns._internals

-------------------------------------------------------------------------------
--  Hidden Dump Frame -- reparenting stock frames here is safer than :Hide(),
--  which can trigger taint chains in protected code paths. Full-size so
--  reparented frames keep valid rect queries.
-------------------------------------------------------------------------------
local hiddenParent = CreateFrame("Frame", "EABHiddenParent", UIParent)
hiddenParent:SetAllPoints(UIParent)
hiddenParent:Hide()

-- Quietly hide a Blizzard action button without ever calling a protected
-- Hide()/SetShown(): Blizzard's own UpdateShownButtons (ActionBar.lua) reads
-- the statehidden attribute on its next pass and calls SetShown(false)
-- itself. That next pass is not immediate, so this alone does not guarantee
-- the button reports Hidden right away -- every caller already reparents or
-- hides the button's bar ancestor first, which is what keeps it invisible
-- in the meantime. On ns, not a file local.
function ns.QuietlyHideBlizzButton(btn)
    btn:UnregisterAllEvents()
    btn:SetAttributeNoHandler("statehidden", true)
end

-- Re-hide a stock bar Blizzard just re-Show()'d, without calling Hide() or
-- HideBase(): both route through a protected setter (SetShownBase, reached
-- either directly or via Edit Mode's HideOverride/UpdateVisibility) from
-- addon-context Lua, and the next combat-transition SetShownBase call then
-- hits ADDON_ACTION_BLOCKED -- the confirmed cause of the
-- MultiBarBottomLeftButton1 SetShown crash reported from Cooldown Manager
-- play. Reparenting under hiddenParent needs no protected call and achieves
-- the same result: the bar stays effectively invisible regardless of its
-- own Shown state. On ns, not a file local.
function ns.ReassertHiddenOnShow(bar)
    bar:HookScript("OnShow", function(self)
        if not InCombatLockdown() then
            self:SetParent(hiddenParent)
        end
    end)
end

-- 3.3.5 has no ActionBarButtonEventsFrame/ActionBarActionEventsFrame: each
-- Blizzard action button registers its own events (ActionButton_OnLoad), and
-- QuietlyHideBlizzButton drops them. No override/extra action bar either.

-------------------------------------------------------------------------------
--  Early Blizzard Bar Disposal (file load time): runs before combat state is
--  restored, so protected calls (SetParent) execute cleanly.
-------------------------------------------------------------------------------
do
    -- No Hide(): reparenting to hiddenParent (kept permanently Hidden) makes a
    -- bar effectively invisible regardless of its own Shown state -- see
    -- ReassertHiddenOnShow's note above hiddenParent's creation.
    for _, frameName in ipairs({ "MultiBarBottomLeft", "MultiBarBottomRight",
                                 "MultiBarLeft", "MultiBarRight" }) do
        local frame = _G[frameName]
        if frame then
            frame:UnregisterAllEvents()
            frame:SetParent(hiddenParent)
        end
    end
end

-- Entry points the files after this one re-import by name.
I.hiddenParent = hiddenParent
