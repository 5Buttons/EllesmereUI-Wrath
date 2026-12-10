if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_ActionBars_Bars.lua
--
--  The secure bar frames, SetupBar and the first-install capture of
--  Blizzard's layout.
--  Loads after EUI_ActionBars_Paging.lua; reads ns._internals.
-------------------------------------------------------------------------------
local _, ns = ...

local _G = _G
local ipairs, pairs, type, pcall = ipairs, pairs, type, pcall
local min, max = math.min, math.max
local InCombatLockdown = InCombatLockdown
local RegisterStateDriver = RegisterStateDriver

local EAB, EAB_VTABLE, barButtons = ns.EAB, ns.EAB_VTABLE, ns.barButtons
local EFD = ns.EFD
local I = ns._internals
local BAR_CONFIG = I.BAR_CONFIG
local RegisterBarWithOverrideController = I.RegisterBarWithOverrideController
local BAR_SLOT_OFFSETS, barBaseSize, barFrames = I.BAR_SLOT_OFFSETS, I.barBaseSize, I.barFrames
local BINDING_MAP, buttonToBar, GetEABFlyout = I.BINDING_MAP, I.buttonToBar, I.GetEABFlyout
local GetOrCreateButton, ReRegisterButtonEvents = I.GetOrCreateButton, I.ReRegisterButtonEvents
local SecureSetupHandler_RegisterBarFrame = I.SecureSetupHandler_RegisterBarFrame
local GetClassPagingConditions = I.GetClassPagingConditions

-------------------------------------------------------------------------------
--  Secure Bar Frame Creation
--  Each bar gets a SecureHandlerStateTemplate frame. Our buttons are created
--  with SetID(0) + an explicit "action" attribute, so CalculateAction resolves
--  the slot from that attribute (path 2), NOT from actionpage. Paging works by
--  the bar's _onstate-page handler doing ChildUpdate("eab-page", page), and each
--  button's _childupdate-eab-page snippet rewriting its "action" attribute. The
--  frame "actionpage" attribute is kept only for insecure range-check reads.
-------------------------------------------------------------------------------
local function CreateBarFrame(info)
    local key = info.key
    local frame = CreateFrame("Frame", "EABBar_" .. key, UIParent, "SecureHandlerStateTemplate")
    frame:SetSize(1, 1)
    frame:SetPoint("CENTER")
    -- Render above any Blizzard bar art that might bleed through
    frame:SetFrameLevel(math.max(frame:GetFrameLevel(), 10))
    -- Bar frames never intercept clicks (only buttons do); motion is enabled
    -- later by the hover system for OnEnter/OnLeave.
    if frame.SetMouseClickEnabled then
        frame:SetMouseClickEnabled(false)
    end
    frame._barKey = key
    frame._barInfo = info

    if key == "MainBar" then
        -- MainBar paging: the state driver evaluates conditions (forms,
        -- vehicle, override, possess, bonus bars, modifiers); _onstate-page
        -- runs ChildUpdate("eab-page", page), and each button's
        -- _childupdate-eab-page rewrites action = baseIndex + (page-1)*12.
        local barSettings = EAB and EAB.db and EAB.db.profile and EAB.db.profile.bars[key]
        local customPaging = barSettings and barSettings.paging
        local pagingConditions
        if EAB_VTABLE.HasCustomPaging(barSettings) then
            pagingConditions = EAB_VTABLE.BuildPagingConditions("MainBar", customPaging, 1)
        else
            -- No custom paging: use hardcoded class defaults (zero impact)
            pagingConditions = GetClassPagingConditions()
        end

        -- Mark MainBar as the override bar target so the override controller
        -- propagates vehicle/override/petbattle state changes.
        frame:SetAttribute("state-overridebar", true)

        -- Propagate page state to actionpage in the restricted environment so
        -- it stays untainted. The same write goes to MainActionBar: the native
        -- ACTIONBUTTONn keys fire Blizzard's ActionButton1-12, which resolve
        -- their slot from that frame's actionpage at click time, and Blizzard's
        -- own writer (ActionBarController_UpdateAll) cannot be relied on once
        -- the stock bars are disposed, so without the mirror a key can fire a
        -- page the icon does not show. The secure ChildUpdate is
        -- the missing half of the paging contract: each button gets an
        -- attribute change so OnAttributeChanged -> UpdateAction re-evaluates
        -- the derived slot even in combat. NEVER CallMethod here: vehicle/
        -- override transitions evaluate all state drivers in one secure pass,
        -- and CallMethod exits to insecure Lua mid-pass, tainting the context
        -- -- Blizzard's ActionBarController drivers in the same pass inherit
        -- it and OverrideActionBar:Show() hits ADDON_ACTION_BLOCKED. Page
        -- sync instead rides ACTIONBAR_PAGE_CHANGED (paging frame OnEvent).
        -- 3.3.5: no MainActionBar to mirror onto (retail only); the bar's keys
        -- click our buttons (SetOverrideBindingClick), which read this page.
        frame:SetAttributeNoHandler("_onstate-page", [[
            local page = tonumber(newstate) or 1
            self:SetAttribute("actionpage", page)
            control:ChildUpdate("eab-page", page)
        ]] .. ns._eabDynBindSnippet)
        -- Driver registered by UpdateKeybinds only while the keys need it.
        frame:SetAttributeNoHandler("_onstate-eabnative", ns._eabDynBindSnippet)

        frame:SetAttribute("eabpageconds", pagingConditions)
        RegisterStateDriver(frame, "page", pagingConditions)
        frame._eabPagingConds = pagingConditions
    end

    -- Bars 2-8 (nativeActionPage) and 9-10 (customPage): buttons have static action
    -- attrs set in SetupBar pointing at the bar's default page. Custom paging installs
    -- a state driver + ChildUpdate to recalculate the action attr on page change --
    -- identical machinery either way, differing only in the default page source.
    local defaultPage = info.nativeActionPage or info.customPage
    if defaultPage then
        frame:Execute(("self:SetAttribute('actionpage', %d)"):format(defaultPage))

        -- Configurable paging: install a state driver on top of the default
        -- page; when no conditions match, fall back to the bar's default.
        local barSettings = EAB and EAB.db and EAB.db.profile and EAB.db.profile.bars[key]
        local customPaging = barSettings and barSettings.paging
        frame._eabPagingConds = false
        if EAB_VTABLE.HasCustomPaging(barSettings) then
            frame:SetAttributeNoHandler("_onstate-page", [[
                local page = tonumber(newstate) or 1
                self:SetAttribute("actionpage", page)
                control:ChildUpdate("eab-page", page)
            ]])
            frame._eabPagingInstalled = true
            local conditions = EAB_VTABLE.BuildPagingConditions(key, customPaging, defaultPage)
            if conditions then
                RegisterStateDriver(frame, "page", conditions)
                frame._eabPagingConds = conditions
            end
        end
    end

    barFrames[key] = frame

    -- Empower re-check: setting "state-eabempower" dispatches ChildUpdate to
    -- re-evaluate pressAndHoldAction on all children. MUST be an _onstate-
    -- handler on a state- attribute: these bars are SecureHandlerStateTemplate,
    -- whose dispatcher only matches "^state%-(.+)" -> "_onstate-<id>". No
    -- _onattributechanged path exists here (that's SecureHandlerAttributeTemplate,
    -- i.e. OverrideController); a plain-attribute trigger fires NOTHING.
    frame:SetAttributeNoHandler("_onstate-eabempower", [[
        control:ChildUpdate("eab-empower", "")
    ]])

    -- Secure visibility: show/hide even in combat by setting the state
    -- attribute directly. RegisterStateDriver installs the snippet at
    -- creation (out of combat); later SetAttribute("state-eabvis", "hide")
    -- triggers it from the secure environment.
    frame:SetAttribute("_onstate-eabvis", [[
        if newstate == "hide" then
            self:Hide()
        else
            self:Show()
        end
    ]])
    -- If always-hidden or disabled, start hidden so the secure snippet hides
    -- it immediately, before combat can return after a brief reload regen.
    local s = EAB.db and EAB.db.profile.bars[key]
    local startHidden = s and (EAB.VisibilityCompat.IsNever(s) or s.enabled == false)
    RegisterStateDriver(frame, "eabvis", startHidden and "hide" or "show")

    -- Register with the override controller so vehicle/override/petbattle
    -- state changes propagate to this bar frame.
    RegisterBarWithOverrideController(frame)

    -- Register with secure handler so it can reparent buttons to this frame
    SecureSetupHandler_RegisterBarFrame(key, frame)
    -- Custom modifier paging rewrites button action attrs from a SECURE state
    -- driver, no dispatcher event exists. The driver's "state-page" write
    -- fires this frame's insecure OnAttributeChanged -- the one clean owning
    -- edge to retire the filled lists and slot->button map so the next
    -- cooldown pass rebuilds against the new mapping.
    frame:HookScript("OnAttributeChanged", function(f, name)
        if name == "state-page" then
            ns._cdFilledDirty = true
            ns._slotBtnMapDirty = true
            ns._cdDirtyUntil = GetTime() + 2
            -- Out-of-range coloring re-acquires the bar's new slots and the
            -- proc glows re-scan (EUI_ActionBars_Range.lua / _Glows.lua): the
            -- page is applied by now, which ACTIONBAR_PAGE_CHANGED's own
            -- passes cannot rely on (it fires before the state driver runs)
            if ns._eabRangePageEdge then ns._eabRangePageEdge(f._barKey) end
            if ns._eabQueueGlowRescan then ns._eabQueueGlowRescan() end
            -- WoW Forever: the Swing Timer swipe finds its buttons again.
            if ns.AB_SwingSweepPageEdge then ns.AB_SwingSweepPageEdge() end
        end
    end)

    -- Bar dormancy edges. OnShow/OnHide fire on EFFECTIVE visibility, secure
    -- driver flips included, and the dormancy handler is all unprotected API,
    -- so both edges are combat-legal. Buttons don't exist yet at creation
    -- time (handler no-ops until they do); FinishSetup's initial sync covers
    -- bars that START hidden (their OnHide never fires).
    frame:HookScript("OnShow", function(f)
        if ns.ApplyBarDormancy then ns.ApplyBarDormancy(f._barKey, false) end
    end)
    frame:HookScript("OnHide", function(f)
        if ns.ApplyBarDormancy then ns.ApplyBarDormancy(f._barKey, true) end
    end)
    return frame
end

-- Rebuild the paging state driver for a bar after settings change. Called from the
-- options panel when the user modifies paging config, and from ApplyAll with
-- onlyIfChanged so a profile swap or spec override apply picks up the new paging
-- settings; onlyIfChanged skips a bar whose conditions match the ones installed
-- (frame._eabPagingConds, false = fixed page) instead of re-registering its driver
-- on every full apply, and returns true for a rebuilt bar instead of running the
-- keybind pass, which ApplyAll runs once for all of them. Must be called out of combat.
function ns.RebuildBarPaging(barKey, onlyIfChanged)
    if InCombatLockdown() then return end
    local frame = barFrames[barKey]
    if not frame then return end
    local info = frame._barInfo
    if not info then return end
    local barSettings = EAB and EAB.db and EAB.db.profile and EAB.db.profile.bars[barKey]
    local customPaging = barSettings and barSettings.paging

    if barKey == "MainBar" then
        local pagingConditions
        if EAB_VTABLE.HasCustomPaging(barSettings) then
            pagingConditions = EAB_VTABLE.BuildPagingConditions("MainBar", customPaging, 1)
        else
            pagingConditions = GetClassPagingConditions()
        end
        if onlyIfChanged and pagingConditions == frame._eabPagingConds then return end
        frame._eabPagingConds = pagingConditions
        frame:SetAttribute("eabpageconds", pagingConditions)
        -- Force re-evaluation by unregistering first
        UnregisterStateDriver(frame, "page")
        RegisterStateDriver(frame, "page", pagingConditions)
    elseif info.nativeActionPage or info.customPage then
        local defaultPage = info.nativeActionPage or info.customPage
        local hasCustom = EAB_VTABLE.HasCustomPaging(barSettings)
        local conditions = hasCustom
            and EAB_VTABLE.BuildPagingConditions(barKey, customPaging, defaultPage) or false
        if onlyIfChanged and conditions == frame._eabPagingConds then return end
        frame._eabPagingConds = conditions
        if hasCustom then
            -- Install handler if not already present
            if not frame._eabPagingInstalled then
                frame:SetAttributeNoHandler("_onstate-page", [[
                    local page = tonumber(newstate) or 1
                    self:SetAttribute("actionpage", page)
                    control:ChildUpdate("eab-page", page)
                ]])
                frame._eabPagingInstalled = true
                -- Must set the secure "action" attr (buttons are ID=0, so
                -- CalculateAction never consults "actionpage"). Same builder
                -- as SetupBar so paging added live behaves identically -- no /reload needed.
                local btns = barButtons[barKey]
                if btns then
                    for idx, btn in ipairs(btns) do
                        if not btn:GetAttribute("_childupdate-eab-page") then
                            btn:SetAttributeNoHandler("_childupdate-eab-page", ns._eabBuildPageChildSnippet(idx))
                        end
                    end
                end
            end
            if conditions then
                UnregisterStateDriver(frame, "page")
                RegisterStateDriver(frame, "page", conditions)
            end
        else
            -- No paging: restore the fixed page on frame, buttons and state-page,
            -- so re-adding paging later is a state change the driver acts on.
            UnregisterStateDriver(frame, "page")
            -- upstream 10.1 (b62dea272) used self:ChildUpdate; on 3.3.5 the
            -- header's ChildUpdate is control's (recipes/secure.md)
            -- frame:Execute(("self:SetAttribute('state-page', '%d'); self:SetAttribute('actionpage', %d); self:ChildUpdate('eab-page', %d)")
            --     :format(defaultPage, defaultPage, defaultPage))
            frame:Execute(("self:SetAttribute('state-page', '%d'); self:SetAttribute('actionpage', %d); control:ChildUpdate('eab-page', %d)")
                :format(defaultPage, defaultPage, defaultPage))
        end
    end

    -- Keybind routing derives from paging config (UpdateKeybinds pass 1):
    -- custom paging and auto-paging opt-outs both force click-routed keys.
    -- Rebuild now since toggling a paging setting fires no binding event
    -- (waiting on UPDATE_BINDINGS could wait forever); the signature diff
    -- makes this a no-op when routing didn't change, and UpdateKeybinds
    -- re-arms itself out of combat, so calling it unconditionally is safe.
    if onlyIfChanged then return true end
    if _G._EAB_UpdateKeybinds then _G._EAB_UpdateKeybinds() end
end


-------------------------------------------------------------------------------
--  Bar Setup creates frames and buttons for each bar
-------------------------------------------------------------------------------
-- Build a bar's buttons into an EXISTING bar frame and record its base size.
-- Split out of SetupBar so a bar whose buttons were skipped at load can have
-- them built later, at the reveal edge: CreateBarFrame always creates a frame,
-- so re-running SetupBar there would leave a second one behind.
-- On ns rather than a file local: the lazy bar build in
-- EUI_ActionBars_VisibilityDrivers.lua calls it too.
ns.BuildBarButtons = function(info, frame, skipProtected)
    -- Shrink the clickable area to match a custom visual shape so a square
    -- hit rect can't steal clicks from diamond/circle/etc neighbours. Insets
    -- are a fraction of button size; "none" resets to full square.
    -- Out-of-combat only (SetHitRectInsets on a protected button is unsafe
    -- in combat), behind the same not-skipProtected guard as SetParent.
    local function ApplyShapeHitRects(btn, shape)
        if not btn then return end
        local w, h = btn:GetSize()
        if not w or w == 0 then w = 45 end
        if not h or h == 0 then h = 45 end
        local insetX, insetY = 0, 0
        if shape == "diamond" or shape == "circle" then
            insetX = math.floor(w * 0.146)
            insetY = math.floor(h * 0.146)
        elseif shape == "hexagon" then
            insetX = math.floor(w * 0.12)
            insetY = math.floor(h * 0.12)
        elseif shape == "shield" then
            insetX = math.floor(w * 0.10)
            insetY = math.floor(h * 0.15)
        end
        btn:SetHitRectInsets(insetX, insetX, insetY, insetY)
    end

    local key = info.key
    local buttons = {}
    -- The layout shape: stock styles draw no custom shape, so their hit rects stay full.
    local buttonShape = EAB and EAB.db and EAB.db.profile and EAB.db.profile.bars[key]
        and ns.AB_LayoutShape(EAB.db.profile.bars[key]) or "none"

    if info.isStance then
        -- Stance bar: reuse ShapeshiftButton1-N
        for i = 1, info.count do
            local btn = _G["ShapeshiftButton" .. i]
            if btn then
                btn.icon = btn.icon or _G[btn:GetName() .. "Icon"]  -- 3.3.5: named child, no .icon key
                btn.cooldown = btn.cooldown or _G[btn:GetName() .. "Cooldown"]
                ns.AttachCountdown(btn.cooldown)
                if not skipProtected then
                    ApplyShapeHitRects(btn, buttonShape)
                    btn:SetAttributeNoHandler("statehidden", nil)
                    ReRegisterButtonEvents(btn, "stance")
                    btn:SetParent(frame)
                end
                buttons[i] = btn
            end
        end
    elseif info.isPetBar then
        -- Pet bar: reuse PetActionButton1-N
        for i = 1, info.count do
            local btn = _G["PetActionButton" .. i]
            if btn then
                -- 3.3.5: the pet button's parts are named globals and its
                -- flash is a global function; expose them as the retail
                -- fields/methods the rest of the bar code reads.
                local n = btn:GetName()
                btn.icon = btn.icon or _G[n .. "Icon"]
                btn.cooldown = btn.cooldown or _G[n .. "Cooldown"]
                ns.AttachCountdown(btn.cooldown)
                btn.StartFlash = btn.StartFlash or PetActionButton_StartFlash
                btn.StopFlash = btn.StopFlash or PetActionButton_StopFlash
                if not skipProtected then
                    ApplyShapeHitRects(btn, buttonShape)
                    btn:SetAttributeNoHandler("statehidden", nil)
                    ReRegisterButtonEvents(btn, "pet")
                    btn:SetParent(frame)
                end
                buttons[i] = btn
                -- Hook drag handlers so spellbook drops work even though
                -- the original PetActionBar is hidden and unregistered.
                btn:HookScript("OnReceiveDrag", function(self)
                    if InCombatLockdown() then return end
                    -- Blizzard's mixin handler runs first; fall back to
                    -- PickupPetAction if it didn't fire. The resulting
                    -- PET_BAR_UPDATE triggers our full refresh automatically.
                    local cType = GetCursorInfo()
                    if cType == "petaction" then
                        PickupPetAction(self:GetID())
                    end
                end)
            end
        end
    else
        -- Action bars (never stance/pet in this branch): our own EABButtons.
        local slotOffset = BAR_SLOT_OFFSETS[key] or 0
        -- A paged bar's state driver resolves as its frame is made, before
        -- these buttons exist, so the page it stands on then (a form, a
        -- stance or a held modifier at a login or /reload, or at a later
        -- build) reached no button: each starts on that page, at the slot
        -- its _childupdate-eab-page sets.
        local curPage = frame._eabPagingConds and tonumber(frame:GetAttribute("state-page"))
        for i = 1, info.count do
            local slot = slotOffset + i
            local btn = GetOrCreateButton(slot, frame, info, i, skipProtected)
            if btn then
                -- The bar's key before the first paint below, so the count
                -- alpha reads this bar's Charge Numbers (LayoutBar stamps the
                -- same key later).
                EFD(btn).barKey = key
                local bindPrefix = BINDING_MAP[key]
                if not skipProtected then
                    ApplyShapeHitRects(btn, buttonShape)
                    local action = curPage and (i + (curPage - 1) * 12) or slot
                    -- Explicit action attr: CalculateAction sees it non-zero
                    -- and returns it directly (path 2).
                    btn:SetAttribute("action", action)
                    if bindPrefix then
                        btn:SetAttributeNoHandler("binding", bindPrefix .. i)
                    end
                    -- Force visual refresh; events are centrally dispatched
                    -- (per-button registration on 96 buttons caused mass
                    -- OnEvent->UpdateAction calls per tick -- screen blink).
                    -- Taint-safe refresh; avoids passing secret cooldown values through a tainted call.
                    EAB_VTABLE.ForceButtonRefresh(btn, action)
                    -- Reconcile attack visuals and the equipped border on rebuild.
                    ns.AB_SyncAttackState(btn, action)
                    ns.AB_SyncEquippedBorder(btn, action)
                end
                if bindPrefix then
                    btn.commandName = bindPrefix .. i
                end
                -- 3.3.5: up only. Its SecureActionButton has no useOnKeyDown
                -- and acts on every registered edge, so down+up cast twice.
                btn:RegisterForClicks("AnyUp")
                btn:SetAttribute("useOnKeyDown", GetCVarBool("ActionButtonUseKeyDown"))
                if btn.EnableMouseWheel then
                    btn:EnableMouseWheel(true)
                end
                if not skipProtected then
                    btn:SetAttribute("showgrid", 1)
                end
                GetEABFlyout():RegisterButton(btn)
                -- Page child-update: rewrites the secure "action" attr on a page
                -- change, then re-checks hold-release. Shared builder so SetupBar
                -- and RebuildBarPaging install byte-identical handlers.
                if (key == "MainBar" or frame._eabPagingInstalled)
                   and not btn:GetAttribute("_childupdate-eab-page") then
                    btn:SetAttributeNoHandler("_childupdate-eab-page", ns._eabBuildPageChildSnippet(i))
                end
                -- Empower re-check on slot change (spec swap, drag, etc.)
                -- The bar header's _onstate-eabempower dispatches ChildUpdate
                -- when addon code sets "state-eabempower".
                if not btn:GetAttribute("_childupdate-eab-empower") then
                    btn:SetAttributeNoHandler("_childupdate-eab-empower", ns._eabEmpowerSnippet)
                end
                buttons[i] = btn
                buttonToBar[btn] = { barKey = key, index = i }
            end
        end
    end

    barButtons[key] = buttons
    ns._eabBarNoButtons[key] = nil

    -- Store original button size before any shape/scale modifications.
    -- StanceButtons and PetActionButtons are 30x30; action buttons are 45x45.
    -- Round to nearest integer to eliminate floating-point noise from Blizzard's
    -- scaling the intended sizes are always whole numbers.
    local btn1 = buttons[1]
    barBaseSize[key] = {
        w = math.floor((btn1 and btn1:GetWidth() or 45) + 0.5),
        h = math.floor((btn1 and btn1:GetHeight() or 45) + 0.5),
    }

    return buttons
end

-- Keeps every bar frame on screen, the way Blizzard's own bars are: bar
-- positions are offsets from the screen centre, so a higher UI Scale, an
-- import made at another scale or a narrower screen would otherwise push a bar
-- near an edge past it. Display only: the saved position is never rewritten,
-- so the bar goes back to it once the screen has room. Protected on our secure
-- bar frames in combat, so the combat /reload build runs this at combat end.
-- On ns, not a file local.
ns._eabClampAllBars = function()
    for _, f in pairs(barFrames) do
        f:SetClampedToScreen(true)
    end
end

local function SetupBar(info, skipProtected)
    local key = info.key
    local frame = CreateBarFrame(info)
    if skipProtected or InCombatLockdown() then
        -- One key: every bar of the combat build shares the single pass.
        ns.CombatQueue.Defer("EABClampBars", ns._eabClampAllBars)
    else
        frame:SetClampedToScreen(true)
    end
    -- A bar that can never become visible AND has no key bound gets no buttons
    -- at load: the button loop is 95 % of such a bar's setup cost, and most of
    -- that is Blizzard's CreateFrame on the action button template, which only
    -- a lower button count can reach. A hidden bar with keys keeps its buttons:
    -- its bindings stay live by contract and click-routed keys need a button to
    -- route to. The frame IS still built, so barFrames[key] stays non-nil for
    -- its 52 indexing sites and barButtons[key] is empty, not nil.
    -- ns._eabBuildSkippedBars builds them when the bar leaves the Never set or
    -- a key lands on it.
    if ns.IsNeverBar(info) and not ns.BarHasBoundKeys(info) then
        barButtons[key] = {}
        ns._eabBarNoButtons[key] = true
        -- Placeholder only, same fallback the button-derived value would take
        -- with no buttons. BuildBarButtons recomputes it from the real button.
        barBaseSize[key] = { w = 45, h = 45 }
        return frame, barButtons[key]
    end
    return frame, ns.BuildBarButtons(info, frame, skipProtected)
end

-------------------------------------------------------------------------------
--  First-Install Capture: no saved vars, so read the stock bars' layout for
--  initial bar positions, orientation and visibility. 3.3.5 has no Edit Mode:
--  each bar's rect is the bounding box of its Blizzard buttons (they keep
--  their stock anchors under hiddenParent), its icon size the stock button
--  size, and Bars 2-5 are on or off per GetActionBarToggles (Interface
--  Options > ActionBars).
-------------------------------------------------------------------------------
local function CaptureBlizzardDefaults()
    local captured = {}
    local uiW, uiH = UIParent:GetSize()
    local uiScale = UIParent:GetEffectiveScale()
    local toggles = { GetActionBarToggles() }   -- bottom left, bottom right, right, left
    local TOGGLE = { Bar2 = 1, Bar3 = 2, Bar4 = 3, Bar5 = 4 }

    for _, info in ipairs(BAR_CONFIG) do
        local prefix = info.blizzBtnPrefix
        if prefix then
            local l, r, t, b
            for i = 1, info.count do
                local btn = _G[prefix .. i]
                local bl = btn and btn:GetLeft()
                local br, bt, bb = btn and btn:GetRight(), btn and btn:GetTop(), btn and btn:GetBottom()
                if bl and br and bt and bb then
                    local k = btn:GetEffectiveScale() / uiScale
                    bl, br, bt, bb = bl * k, br * k, bt * k, bb * k
                    l = l and math.min(l, bl) or bl
                    r = r and math.max(r, br) or br
                    t = t and math.max(t, bt) or bt
                    b = b and math.min(b, bb) or bb
                end
            end
            if l then
                local data = {
                    point = "CENTER", relPoint = "CENTER",
                    x = (l + r) / 2 - uiW / 2, y = (t + b) / 2 - uiH / 2,
                    orientation = (r - l) >= (t - b) and "horizontal" or "vertical",
                    blizzIconScale = 1,
                }
                local ti = TOGGLE[info.key]
                if ti and not toggles[ti] then data.visibility = 3 end
                captured[info.key] = data
            end
        end
    end
    return captured
end

-- First-install end cap span: the elements in one row directly beside
-- Blizzard's Action Bar 1 at capture time (horizontal bars 2-8 shown at all
-- times, the micro menu, the bag bar; stance and pet bars depend on the class,
-- so never), walked outward from bar 1 on each side. The last one each way
-- carries bar 1's cap for that side (ns.AB_CapsSides). Same row = vertical
-- overlap of at least half the shorter one; directly beside = facing edges
-- -8..12 apart (Blizzard's WoW Forever row leaves 4.5 and 7), the nearest
-- first. Returns the left and right bar keys, nil for none.
function ns.AB_CaptureCapSpan(captured)
    local main = _G.MainActionBar
    local mc = captured and captured.MainBar
    if not main or not mc or mc.orientation == "vertical" then return nil, nil end
    local uiS = UIParent:GetEffectiveScale()
    local function Rect(f)
        if not (f and f.GetLeft) then return nil end
        local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
        if not (l and r and t and b) or r - l < 1 or t - b < 1 then return nil end
        local k = f:GetEffectiveScale() / uiS
        return { l * k, r * k, t * k, b * k }
    end
    local home = Rect(main)
    if not home or home[2] - home[1] < 20 then return nil, nil end
    local cands = {}
    for _, info in ipairs(BAR_CONFIG) do
        local d = captured[info.key]
        if info.key ~= "MainBar" and d and info.blizzFrame and not info.isStance and not info.isPetBar
            and d.orientation == "horizontal" and (d.visibility == nil or d.visibility == 0) then
            local r = Rect(_G[info.blizzFrame])
            if r then cands[#cands + 1] = { key = info.key, r = r } end
        end
    end
    local mcf, mm = _G.MicroMenuContainer, _G.MicroMenu
    if mcf and mcf:IsShown() and mm and mm:GetParent() == mcf and mm:IsShown() and mm.isHorizontal ~= false then
        local r = Rect(mcf)
        if r then cands[#cands + 1] = { key = "MicroBar", r = r } end
    end
    local bags = _G.BagsBar
    if bags and bags:IsShown() and bags.isHorizontal ~= false then
        local r = Rect(bags)
        if r then cands[#cands + 1] = { key = "BagBar", r = r } end
    end
    local function Walk(dir)
        local cur, last, used = home, nil, {}
        while true do
            local best, bestGap
            for i = 1, #cands do
                local c = cands[i]
                if not used[c] then
                    local r = c.r
                    local ov = min(cur[3], r[3]) - max(cur[4], r[4])
                    if ov >= 0.5 * min(cur[3] - cur[4], r[3] - r[4]) then
                        local gap = (dir > 0) and (r[1] - cur[2]) or (cur[1] - r[2])
                        if gap >= -8 and gap <= 12 and (not bestGap or gap < bestGap) then
                            best, bestGap = c, gap
                        end
                    end
                end
            end
            if not best then return last end
            used[best] = true
            last, cur = best.key, best.r
        end
    end
    return Walk(-1), Walk(1)
end

-- Entry points the files after this one re-import by name.
I.CaptureBlizzardDefaults, I.SetupBar = CaptureBlizzardDefaults, SetupBar
