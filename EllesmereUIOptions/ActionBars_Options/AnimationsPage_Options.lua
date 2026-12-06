if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  ActionBars_Options\AnimationsPage_Options.lua
--  Action Bars options: the Bar Animations page (Bar Interactions, Custom
--  Proc Glow). EUI_ActionBars_Options.lua calls the init function once at
--  load, at the block's original place, so the Custom Proc Glow site
--  registers in the same order as before; it returns the page builder.
-------------------------------------------------------------------------------
local ns = EllesmereUI._ModuleNS["EllesmereUIActionBars"]
if not ns then return end  -- module disabled: no options page
-- Options page pool (EllesmereUI_FramePool.lua, first in this addon): a frame
-- made here on a pool host (a kept page and every frame it hands out) is reset
-- and dressed again by the next build instead of made anew; on any other
-- parent this is CreateFrame. The preview icons are made again by every build
-- (never held back for a later one), so the pool hands each build the same ones.
local CreateFrame = EllesmereUI._Pool.CreateFrame

local function InitAnimationsPage(PP, EAB, PAGE_ANIMATIONS)
    local SECTION_BAR_INTERACTIONS = "BAR INTERACTIONS"

    -- "Light" here is a strength, not the Holy school or Blessing of Light: it
    -- has a key of its own, and English (or a locale without it) shows "Light".
    local lightLabel = EllesmereUI.L("Light (Strength)")
    if lightLabel == "Light (Strength)" then lightLabel = "Light" end
    local interactionTypeValues = { [1] = lightLabel, [2] = "Medium", [3] = "Strong", [4] = "Solid Color", [5] = "Border", [6] = "None" }
    local interactionTypeOrder  = { 1, 2, 3, 4, 5, 6 }
    local pushedTypeValues, pushedTypeOrder = interactionTypeValues, interactionTypeOrder
    local highlightTypeValues, highlightTypeOrder = interactionTypeValues, interactionTypeOrder
    -- 3.3.5a: no spell activation overlay and no Assisted Combat, so the
    -- Custom Proc Glow and Assisted Highlight section is gone (9.3.4 port).

    -----------------------------------------------------------------------
    --  Preview icon helper for animation dropdown rows: small square icon with a 1px
    --  border, parented to a DualRow's left region, centered between label and dropdown.
    -----------------------------------------------------------------------
    local PREVIEW_ICON_SIZE = 30

    local function CreatePreviewIcon(parentRegion)
        local f = CreateFrame("Frame", nil, parentRegion)
        f:EnableMouse(false)
        PP.Size(f, PREVIEW_ICON_SIZE, PREVIEW_ICON_SIZE)
        -- Center vertically, positioned roughly between label and dropdown
        PP.Point(f, "RIGHT", parentRegion, "RIGHT", -200, 0)

        local icon = f:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:SetTexture(0.15, 0.15, 0.15, 1)
        f._icon = icon

        PP.CreateBorder(f, 0, 0, 0, 1, 1, "OVERLAY", 7)

        return f
    end

    -- Unified interaction preview (pushed / highlight)
    local INTERACTION_DEFAULTS = {
        pushed    = { typeDefault = 3, texFallback = 2, solidColor = { r = 1, g = 0.792, b = 0.427, a = 1 } },
        highlight = { typeDefault = 2, texFallback = 1, solidColor = { r = 0.973, g = 0.839, b = 0.604, a = 1 } },
    }
    local function UpdateInteractionPreview(f, prefix)
        if not f then return end
        local p = EAB.db.profile
        local defs = INTERACTION_DEFAULTS[prefix]
        local iType = p[prefix .. "TextureType"] or defs.typeDefault
        if not f._overlay then
            local ov = f:CreateTexture(nil, "OVERLAY", nil, 1)
            ov:SetAllPoints()
            f._overlay = ov
        end
        if not f._borderOv then
            f._borderOv = {}
            for i = 1, 4 do
                local t = f:CreateTexture(nil, "OVERLAY", nil, 2)
                t:SetTexture(1, 1, 1, 1)
                f._borderOv[i] = t
            end
        end
        local ov = f._overlay
        local bo = f._borderOv
        if iType == 6 then
            ov:Hide()
            for i = 1, 4 do bo[i]:Hide() end
        elseif iType == 4 then
            ov:SetTexture("Interface\\BUTTONS\\WHITE8X8")
            ov:SetTexCoord(0, 1, 0, 1)
            ov:SetDesaturated(false)
            local cr, cg, cb, ca
            if p[prefix .. "UseClassColor"] then
                local _, class = UnitClass("player")
                local cc = RAID_CLASS_COLORS[class]
                cr, cg, cb = cc and cc.r or 1, cc and cc.g or 1, cc and cc.b or 1
                ca = 1
            else
                local c = p[prefix .. "CustomColor"] or defs.solidColor
                cr, cg, cb, ca = c.r, c.g, c.b, c.a
            end
            ov:SetVertexColor(cr, cg, cb, 0.3)
            ov:Show()
            for i = 1, 4 do bo[i]:Hide() end
        elseif iType == 5 then
            ov:Hide()
            local bsz = p[prefix .. "BorderSize"] or 4
            local cr, cg, cb, ca
            if p[prefix .. "UseClassColor"] then
                local _, class = UnitClass("player")
                local cc = RAID_CLASS_COLORS[class]
                cr, cg, cb = cc and cc.r or 1, cc and cc.g or 1, cc and cc.b or 1
                ca = 1
            else
                local c = p[prefix .. "CustomColor"] or { r = 1, g = 0.792, b = 0.427, a = 1 }
                cr, cg, cb, ca = c.r, c.g, c.b, c.a
            end
            for i = 1, 4 do bo[i]:SetVertexColor(cr, cg, cb, ca) end
            bo[1]:ClearAllPoints(); bo[1]:SetPoint("TOPLEFT", f); bo[1]:SetPoint("TOPRIGHT", f); PP.Height(bo[1], bsz); bo[1]:Show()
            bo[2]:ClearAllPoints(); bo[2]:SetPoint("BOTTOMLEFT", f); bo[2]:SetPoint("BOTTOMRIGHT", f); PP.Height(bo[2], bsz); bo[2]:Show()
            bo[3]:ClearAllPoints(); bo[3]:SetPoint("TOPLEFT", bo[1], "BOTTOMLEFT"); bo[3]:SetPoint("BOTTOMLEFT", bo[2], "TOPLEFT"); PP.Width(bo[3], bsz); bo[3]:Show()
            bo[4]:ClearAllPoints(); bo[4]:SetPoint("TOPRIGHT", bo[1], "BOTTOMRIGHT"); bo[4]:SetPoint("BOTTOMRIGHT", bo[2], "TOPRIGHT"); PP.Width(bo[4], bsz); bo[4]:Show()
        else
            local texIdx = iType
            if texIdx < 1 or texIdx > 3 then texIdx = defs.texFallback end
            ov:SetTexture(ns.HIGHLIGHT_TEXTURES[texIdx])
            ov:SetTexCoord(0, 1, 0, 1)
            if p[prefix .. "UseClassColor"] then
                local _, class = UnitClass("player")
                local cc = RAID_CLASS_COLORS[class]
                ov:SetDesaturated(true)
                ov:SetVertexColor(cc and cc.r or 1, cc and cc.g or 1, cc and cc.b or 1, 1)
            else
                local c = p[prefix .. "CustomColor"] or { r = 1, g = 0.792, b = 0.427, a = 1 }
                ov:SetDesaturated(true)
                ov:SetVertexColor(c.r, c.g, c.b, c.a)
            end
            ov:Show()
            for i = 1, 4 do bo[i]:Hide() end
        end
    end
    local function UpdatePushedPreview(f)    UpdateInteractionPreview(f, "pushed")    end
    local function UpdateHighlightPreview(f) UpdateInteractionPreview(f, "highlight") end

    -- The icon of the Nth filled action button, for the previews.
    local function GetNthActionButtonIcon(n)
        -- Find the Nth action button with an assigned spell across bars 1-8
        n = n or 1
        local BAR_CONFIG = {
            { prefix = "ActionButton", count = 12 },
            { prefix = "MultiBarBottomLeftButton", count = 12 },
            { prefix = "MultiBarBottomRightButton", count = 12 },
            { prefix = "MultiBarRightButton", count = 12 },
            { prefix = "MultiBarLeftButton", count = 12 },
        }
        local found = 0
        for _, bar in ipairs(BAR_CONFIG) do
            for i = 1, bar.count do
                local btn = _G[bar.prefix .. i]
                if btn and btn.icon then
                    local tex = btn.icon:GetTexture()
                    if tex and tex ~= 0 and tex ~= "" and tex ~= 136235 then
                        found = found + 1
                        if found >= n then return tex end
                    end
                end
            end
        end
        return 136197  -- fallback: generic spell icon
    end

    -- Persistent preview icon frames (survive page cache restores)
    local _pushedPreview, _highlightPreview

    local function BuildAnimationsPage(pageName, parent, yOffset)
        local W = EllesmereUI.Widgets
        local y = yOffset
        local _, h, row
        local p = EAB.db.profile

        -- No content header for animations page (global settings, no bar selector)
        EllesmereUI:ClearContentHeader()

        parent._showRowDivider = true

        -------------------------------------------------------------------
        --  BAR INTERACTIONS
        -------------------------------------------------------------------
        _, h = W:SectionHeader(parent, SECTION_BAR_INTERACTIONS, y);  y = y - h

        local INTERACTIONS_TIP = "The hover, press, swipe line and active border effects."

        -- Helper: apply unified color to ALL interaction systems
        local function ApplyAllInteractionColors()
            EAB:ApplyPushedTextures()
            EAB:ApplyHighlightTextures()
            EAB:ApplyCooldownEdge()
            EAB:ApplyMiscTextures()
            UpdatePushedPreview(_pushedPreview)
            UpdateHighlightPreview(_highlightPreview)
        end

        local function SetUnifiedColor(r, g, b, a)
            p.pushedCustomColor = { r = r, g = g, b = b, a = a }
            p.highlightCustomColor = { r = r, g = g, b = b, a = a }
            p.cooldownEdgeColor = { r = r, g = g, b = b, a = a }
            ApplyAllInteractionColors()
        end

        local function SetUnifiedClassColor(v)
            p.pushedUseClassColor = v
            p.highlightUseClassColor = v
            p.cooldownEdgeUseClassColor = v
            ApplyAllInteractionColors()
            EllesmereUI:RefreshPage()
        end

        _, h = W:DualRow(parent, y,
            { type="colorpicker", text="Bar Interactions Color",
              tooltip=INTERACTIONS_TIP,
              disabled=function() return EllesmereUI.BlizzStyle.Get("actionbars") or p.pushedUseClassColor end,
              disabledTooltip=function()
                  if EllesmereUI.BlizzStyle.Get("actionbars") then return EllesmereUI.DisabledTooltip(EllesmereUI.BlizzStyle.Label("actionbars"), "disabled") end
                  return "This option requires Class Colors to be disabled"
              end,
              rawTooltip=true,
              getValue=function()
                  local c = p.pushedCustomColor
                  if not c then return 0.973, 0.839, 0.604, 1 end
                  return c.r, c.g, c.b, c.a
              end,
              setValue=function(r, g, b, a)
                  SetUnifiedColor(r, g, b, a)
              end,
              hasAlpha=true },
            { type="toggle", text="Class Colored Bar Interactions",
              tooltip=INTERACTIONS_TIP,
              disabled=function() return EllesmereUI.BlizzStyle.Get("actionbars") end,
              disabledTooltip=EllesmereUI.BlizzStyle.Label("actionbars"), requireState="disabled",
              getValue=function() return p.pushedUseClassColor end,
              setValue=function(v)
                  SetUnifiedClassColor(v)
              end });  y = y - h

        row, h = W:DualRow(parent, y,
            { type="dropdown", text="Pushed Type",
              disabled=function() return EllesmereUI.BlizzStyle.Get("actionbars") end,
              disabledTooltip=EllesmereUI.BlizzStyle.Label("actionbars"), requireState="disabled",
              values=pushedTypeValues, order=pushedTypeOrder,
              getValue=function() return p.pushedTextureType or 2 end,
              setValue=function(v)
                  p.pushedTextureType = v
                  EAB:ApplyPushedTextures()
                  UpdatePushedPreview(_pushedPreview)
                  EllesmereUI:RefreshPage()
              end },
            { type="dropdown", text="Highlight Type",
              tooltip="Overlay shown while you hover a button.",
              disabled=function() return EllesmereUI.BlizzStyle.Get("actionbars") end,
              disabledTooltip=EllesmereUI.BlizzStyle.Label("actionbars"), requireState="disabled",
              values=highlightTypeValues, order=highlightTypeOrder,
              getValue=function() return p.highlightTextureType or 2 end,
              setValue=function(v)
                  p.highlightTextureType = v
                  EAB:ApplyHighlightTextures()
                  UpdateHighlightPreview(_highlightPreview)
                  EllesmereUI:RefreshPage()
              end })
        do
            local leftRgn = row._leftRegion
            -- Preview chrome: the search pre-build's absorber row cannot host frames.
            if not EllesmereUI._prebuilding then
                _pushedPreview = CreatePreviewIcon(leftRgn)
                if _pushedPreview._icon then
                    _pushedPreview._icon:SetTexture(GetNthActionButtonIcon(1))
                    _pushedPreview._icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                end
                UpdatePushedPreview(_pushedPreview)
                EllesmereUI.RegisterWidgetRefresh(function() UpdatePushedPreview(_pushedPreview) end)
            end

            EllesmereUI.BuildInlineCog(leftRgn, {
                title = "Pushed Border Settings",
                anchorTo = _pushedPreview, chain = false,
                captureRegion = leftRgn,
                disabled = function() return (p.pushedTextureType or 2) ~= 5 end,
                disabledTooltip = "Border Pushed Type",
                rows = {
                    { type="slider", label="Border Size", min=1, max=10, step=1,
                      get=function() return p.pushedBorderSize or 4 end,
                      set=function(v)
                          p.pushedBorderSize = v
                          EAB:ApplyPushedTextures()
                          UpdatePushedPreview(_pushedPreview)
                      end },
                    { type="toggle", label="Match Bar Border",
                      tooltip="Lights the button's own border on textured border styles.",
                      get=function() return p.pushedBorderMatchBar or false end,
                      set=function(v)
                          p.pushedBorderMatchBar = v
                          EAB:ApplyPushedTextures()
                      end },
                },
            })

            local rightRgn = row._rightRegion
            if not EllesmereUI._prebuilding then
                _highlightPreview = CreatePreviewIcon(rightRgn)
                if _highlightPreview._icon then
                    _highlightPreview._icon:SetTexture(GetNthActionButtonIcon(2))
                    _highlightPreview._icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                end
                UpdateHighlightPreview(_highlightPreview)
                EllesmereUI.RegisterWidgetRefresh(function() UpdateHighlightPreview(_highlightPreview) end)
            end

            EllesmereUI.BuildInlineCog(rightRgn, {
                title = "Highlight Border Settings",
                anchorTo = _highlightPreview, chain = false,
                captureRegion = rightRgn,
                disabled = function() return (p.highlightTextureType or 2) ~= 5 end,
                disabledTooltip = "Border Highlight Type",
                rows = {
                    { type="slider", label="Border Size", min=1, max=10, step=1,
                      get=function() return p.highlightBorderSize or 4 end,
                      set=function(v)
                          p.highlightBorderSize = v
                          EAB:ApplyHighlightTextures()
                          UpdateHighlightPreview(_highlightPreview)
                      end },
                    { type="toggle", label="Match Bar Border",
                      tooltip="Lights the button's own border on textured border styles.",
                      get=function() return p.highlightBorderMatchBar or false end,
                      set=function(v)
                          p.highlightBorderMatchBar = v
                          EAB:ApplyHighlightTextures()
                      end },
                },
            })
        end
        y = y - h

        local function castAnimForced()
            local bars = EAB.db.profile.bars
            if not bars then return false end
            for _, s in pairs(bars) do
                if s.buttonShape and s.buttonShape ~= "none" then return true end
            end
            return false
        end
        local castRow
        castRow, h = W:DualRow(parent, y,
            { type="toggle", text="Hide Casting Animations",
              tooltip="Hides the swipe that plays over the icon while casting.",
              disabled=castAnimForced,
              disabledTooltip="This option requires a non-custom shaped action bar",
              rawTooltip=true,
              getValue=function() return p.hideCastingAnimations or castAnimForced() end,
              setValue=function(v)
                  p.hideCastingAnimations = v
                  -- ActionBarActionEventsFrame dies at file-load; ApplySettings owns casting animation visibility.
              end },
            { type="toggle", text="Show Highlight on Spell Cast",
              rawTooltip=true,
              getValue=function() return p.showCastHighlight ~= false end,
              setValue=function(v)
                  p.showCastHighlight = v
                  EAB:ApplyCheckedTextures()
                  -- The Spell Cast Highlight cog dims with this toggle.
                  EllesmereUI:RefreshPage()
              end })
        -- Spell Cast Highlight cog: the checked highlight as the button's own
        -- border on bars with a textured style (BuildInlineCog returns nothing
        -- during the search pre-build).
        EllesmereUI.BuildInlineCog(castRow._rightRegion, {
            title = "Spell Cast Highlight",
            captureRegion = castRow._rightRegion,
            disabled = function()
                return p.showCastHighlight == false or (EllesmereUI.BlizzStyle.Get("actionbars") and true or false)
            end,
            disabledTooltip = function()
                if EllesmereUI.BlizzStyle.Get("actionbars") then return EllesmereUI.DisabledTooltip(EllesmereUI.BlizzStyle.Label("actionbars"), "disabled") end
                return EllesmereUI.DisabledTooltip("Show Highlight on Spell Cast")
            end,
            rawTooltip = true,
            rows = {
                { type="toggle", label="Show as Border",
                  tooltip="Uses the button's own border on textured border styles.",
                  get=function() return p.castHighlightBorder or false end,
                  set=function(v)
                      p.castHighlightBorder = v
                      EAB:ApplyCheckedTextures()
                  end },
            },
        })
        y = y - h

        -- WoW Forever, a class with on-next-swing attacks: the weapon swing as a
        -- swipe on their buttons (EUI_ActionBars_ForeverSwingSweep.lua).
        if ns.AB_SwingSweepApply then
            _, h = W:DualRow(parent, y,
                { type="toggle", text="Show Swing Timer on Attacks",
                  tooltip="Swipes on-next-swing attack buttons with each weapon swing.",
                  getValue=function() return p.swingTimerSwipe or false end,
                  setValue=function(v)
                      p.swingTimerSwipe = v
                      ns.AB_SwingSweepApply()
                  end },
                EllesmereUI.BlankRowCfg());  y = y - h
        end

        return math.abs(y)
    end

    return BuildAnimationsPage
end

-- Used by EUI_ActionBars_Options.lua
ns.ABO_InitAnimationsPage = InitAnimationsPage
