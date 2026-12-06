if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EUI_QoL_Bloodlust_Options.lua
--  Bloodlust Tracker section (embedded in the QoL Logs tab).
-------------------------------------------------------------------------------

if not EllesmereUI._ModuleNS["EllesmereUIQoL"] then return end  -- module disabled: no options page

local SHAPE_VALUES = {
    none     = "None",
    cropped  = "Cropped",
    square   = "Square",
    circle   = "Circle",
    csquare  = "Curved Square",
    diamond  = "Diamond",
    hexagon  = "Hexagon",
    portrait = "Portrait",
    shield   = "Shield",
}
local SHAPE_ORDER = { "none", "cropped", "---", "square", "circle", "csquare", "diamond", "hexagon", "portrait", "shield" }

-- Border Size as a 0-4 pixel slider over the stored word (none..strong): the
-- border is solid only, so the step is the pixel count. It writes the same
-- word the dropdown wrote and only on a real change.
local function BorderSizeSliderCfg(get, set, refresh, disabled, disabledTooltip)
    return { type="slider", text="Border Size", min=0, max=4, step=1,
      disabled=disabled, disabledTooltip=disabledTooltip,
      getValue=function()
          return EllesmereUI.BORDER_STEP_OF_LABEL[get("borderSize") or "thin"] or 1
      end,
      setValue=function(v)
          local word = EllesmereUI.BORDER_LABEL_OF_STEP[math.floor(v + 0.5)] or "thin"
          if word == (get("borderSize") or "thin") then return end
          set("borderSize", word); refresh()
      end }
end

local VIS_VALUES = {
    MPLUS_AND_RAID = "Dungeon and Raid",
    MPLUS          = "Dungeon",
    RAID           = "Raid",
    NEVER          = "Never",
}
local VIS_ORDER = { "MPLUS_AND_RAID", "MPLUS", "RAID", "NEVER" }

-- Settings cog holding one toggle, placed left of the row region's inline
-- controls (same shape as the Skip Cinematics cog). offFn greys and blocks
-- it; offReq is the DisabledTooltip requirement shown while blocked.
local function AttachToggleCog(rgn, title, label, get, set, offFn, offReq)
    EllesmereUI.BuildInlineCog(rgn, {
        title = title, gap = 9,
        rows = { { type="toggle", label=label, get=get, set=set } },
        disabled = offFn, disabledTooltip = offReq,
    })
end

-------------------------------------------------------------------------------
--  BLOODLUST TRACKER
-------------------------------------------------------------------------------
local function BL_DB()
    local fn = _G._EUI_Bloodlust_DB
    return fn and fn() or nil
end

local function BL_P()
    local d = BL_DB()
    return d and d.profile and d.profile.bloodlust
end

local function BL_Cfg(key, fallback)
    local bl = BL_P()
    if bl and bl[key] ~= nil then return bl[key] end
    return fallback
end

local function BL_Set(key, v)
    local bl = BL_P()
    if bl then bl[key] = v end
end

local function BL_Refresh()
    if _G._EUI_Bloodlust_Apply then _G._EUI_Bloodlust_Apply() end
end

local function MakeBloodlustBorderColorSwatches()
    return {
        { tooltip = "Custom Color",
          hasAlpha = false,
          getValue = function()
              local c = BL_Cfg("borderColor")
              if c then return c.r or 0, c.g or 0, c.b or 0 end
              return 0, 0, 0
          end,
          setValue = function(r, g, b)
              BL_Set("borderColor", { r = r, g = g, b = b, a = 1 })
              BL_Refresh()
          end,
          onClick = function(self)
              if BL_Cfg("borderUseClass") then
                  BL_Set("borderUseClass", false)
                  BL_Refresh(); EllesmereUI:RefreshPage()
                  return
              end
              if self._eabOrigClick then self._eabOrigClick(self) end
          end,
          refreshAlpha = function()
              if BL_Cfg("enabled") == false or BL_Cfg("visibility") == "NEVER" then return 0.15 end
              return BL_Cfg("borderUseClass") and 0.3 or 1
          end },
        { tooltip = "Class Colored",
          hasAlpha = false,
          getValue = function()
              local _, ct = UnitClass("player")
              local cc = ct and RAID_CLASS_COLORS and RAID_CLASS_COLORS[ct]
              if cc then return cc.r, cc.g, cc.b end
              return 1, 1, 1
          end,
          setValue = function() end,
          onClick = function()
              BL_Set("borderUseClass", true)
              BL_Refresh(); EllesmereUI:RefreshPage()
          end,
          refreshAlpha = function()
              if BL_Cfg("enabled") == false or BL_Cfg("visibility") == "NEVER" then return 0.15 end
              return BL_Cfg("borderUseClass") and 1 or 0.3
          end },
    }
end

-- Section-only builder for embedding in the QoL Logs tab. Returns total height consumed.
_G._EUI_BuildBloodlustSection = function(parent, yOffset, W, PP)
    local y = yOffset
    local _, h, row

    _, h = W:SectionHeader(parent, "BLOODLUST TRACKER", y); y = y - h

    -- Live preview: the icon is forced on screen for as long as this page is, so the
    -- ready label, sizes and offsets can be judged without waiting for a real lust.
    -- The runtime keys off the page's own visibility, so the OnHide hook only has to
    -- poke it; a hidden search pre-build never owns the preview.
    -- The OnSHOW hook is what makes revisits work: the options panel caches built
    -- pages and re-shows the wrapper without re-running this builder, so without it
    -- the preview would arm on the first visit only.
    if not EllesmereUI._prebuilding and _G._EUI_Bloodlust_SetPreviewOwner then
        _G._EUI_Bloodlust_SetPreviewOwner(parent)
        if not parent._blPreviewHooked then
            parent._blPreviewHooked = true
            parent:HookScript("OnShow", function()
                if _G._EUI_Bloodlust_SetPreviewOwner then
                    _G._EUI_Bloodlust_SetPreviewOwner(parent)
                end
            end)
            parent:HookScript("OnHide", function()
                if _G._EUI_Bloodlust_UpdateVisibility then
                    _G._EUI_Bloodlust_UpdateVisibility()
                end
            end)
        end
    end

    row, h = W:DualRow(parent, y,
        { type="dropdown", text="Enable Bloodlust Icon",
          values=VIS_VALUES, order=VIS_ORDER,
          getValue=function() return BL_Cfg("visibility") or "NEVER" end,
          -- DependentSetValue: the rows below Row 1 are hidden while Never;
          -- only the Never <-> shown flip forces the full rebuild.
          setValue=EllesmereUI.DependentSetValue(
              function() return BL_Cfg("visibility") ~= "NEVER" end,
              function(v)
                  BL_Set("visibility", v)
                  BL_Refresh(); EllesmereUI:RefreshPage()
              end) },
        { type="slider", text="Icon Size",
          disabled=function() return BL_Cfg("visibility") == "NEVER" end,
          disabledTooltip="Bloodlust Icon",
          min=16, max=120, step=1, isPercent=false,
          getValue=function() return BL_Cfg("iconSize") or 40 end,
          setValue=function(v) BL_Set("iconSize", v); BL_Refresh() end })
    y = y - h

    -- Rows below are HIDDEN entirely while the icon is set to Never (the
    -- dropdown's DependentSetValue forces the rebuild on flips).
    if BL_Cfg("visibility") ~= "NEVER" then
    row, h = W:DualRow(parent, y,
        { type="dropdown", text="Icon Shape",
          values=SHAPE_VALUES, order=SHAPE_ORDER,
          getValue=function() return BL_Cfg("shape") or "none" end,
          setValue=function(v) BL_Set("shape", v); BL_Refresh() end },
        { type="multiSwatch", text="Border Color",
          swatches = MakeBloodlustBorderColorSwatches() })
    y = y - h

    row, h = W:DualRow(parent, y,
        BorderSizeSliderCfg(BL_Cfg, BL_Set, BL_Refresh),
        { type="slider", text="Icon Zoom",
          disabled=function()
              local s = BL_Cfg("shape") or "none"
              return s ~= "none" and s ~= "cropped"
          end,
          disabledTooltip="This option requires Icon Shape to be set to None or Cropped",
          min=0, max=20, step=0.5, isPercent=false,
          getValue=function() return BL_Cfg("iconZoom") or 11 end,
          setValue=function(v) BL_Set("iconZoom", v); BL_Refresh() end })
    y = y - h

    row, h = W:DualRow(parent, y,
        { type="slider", text="Duration Size",
          min=8, max=30, step=1, isPercent=false,
          getValue=function() return BL_Cfg("durationSize") or 12 end,
          setValue=function(v) BL_Set("durationSize", v); BL_Refresh() end },
        { type="slider", text="Count Size",
          min=8, max=20, step=1, isPercent=false,
          getValue=function() return BL_Cfg("countSize") or 11 end,
          setValue=function(v) BL_Set("countSize", v); BL_Refresh() end })
    y = y - h

    do
        -- disabledFn/disabledText: optional, block the popup + grey the cog while
        -- the row it belongs to is disabled (Duration/Count Position pass neither
        -- and stay always-on, unchanged). anchorTo: optional, anchor the cog to
        -- something other than the row's own control while keeping rgn as parent
        -- (parenting it to the anchor instead would multiply the cog's disabled
        -- alpha by that anchor's, greying it into invisibility).
        local function _attachOffsetCog(rgn, popupTitle, xKey, yKey, disabledFn, disabledText, anchorTo)
            EllesmereUI.BuildInlineCog(rgn, {
                title = popupTitle,
                rows = {
                    { type="slider", label="X Offset", min=-50, max=50, step=1,
                      get=function() return BL_Cfg(xKey) or 0 end,
                      set=function(v) BL_Set(xKey, v); BL_Refresh() end },
                    { type="slider", label="Y Offset", min=-50, max=50, step=1,
                      get=function() return BL_Cfg(yKey) or 0 end,
                      set=function(v) BL_Set(yKey, v); BL_Refresh() end },
                },
                icon = EllesmereUI.RESIZE_ICON, gap = 6, chain = false, anchorTo = anchorTo,
                disabled = disabledFn, disabledTooltip = disabledText,
            })
        end
        _attachOffsetCog(row._leftRegion,  "Duration Position", "durationOffsetX", "durationOffsetY")
        _attachOffsetCog(row._rightRegion, "Count Position",    "countOffsetX",    "countOffsetY")

        -- Show Sated / Show Ready: independent toggles. Sated gates the real lockout
        -- countdown, Ready gates the label shown once that lockout is gone -- either,
        -- both or neither can be on.
        -- Toggle controls don't self-trigger a refresh pass (unlike sliders/
        -- dropdowns), so without the explicit RefreshPage() the Ready row below
        -- stays stale (not greyed/ungreyed) until something else repaints the page.
        row, h = W:DualRow(parent, y,
            { type="toggle", text="Show Icon when Sated",
              tooltip="Show the Sated/Exhaustion lockout countdown on the icon.",
              getValue=function() return BL_Cfg("showSated") ~= false end,
              setValue=function(v)
                  BL_Set("showSated", v); BL_Refresh(); EllesmereUI:RefreshPage()
              end },
            { type="toggle", text="Show Icon with Ready Text",
              tooltip="Once the lockout expires, show a Ready label on the icon in place of the countdown. The visibility rule above still applies.",
              getValue=function() return BL_Cfg("showReady") == true end,
              setValue=function(v)
                  BL_Set("showReady", v); BL_Refresh(); EllesmereUI:RefreshPage()
              end })
        y = y - h

        if not EllesmereUI._prebuilding then
            AttachToggleCog(row._leftRegion, "Sated Settings", "Desaturate when Sated",
                function() return BL_Cfg("desaturateSated") ~= false end,
                function(v) BL_Set("desaturateSated", v); BL_Refresh() end,
                function() return BL_Cfg("showSated") == false end, "Show Icon when Sated")
        end

        -- Ready appearance: offset cog, colour swatch and size slider on one row,
        -- disabled (not hidden) while Show Ready is off so the layout never
        -- reshuffles on the toggle.
        local function readyOff() return BL_Cfg("showReady") ~= true end
        row, h = W:DualRow(parent, y,
            { type="slider", text="Ready Size",
              disabled=readyOff,
              disabledTooltip="Show Icon with Ready Text",
              min=8, max=30, step=1, isPercent=false,
              getValue=function() return BL_Cfg("readySize") or 12 end,
              setValue=function(v) BL_Set("readySize", v); BL_Refresh() end },
            { type="label", text="" })
        y = y - h
        do
            local leftRgn = row._leftRegion
            local swatch, updateSwatch = EllesmereUI.BuildColorSwatch(leftRgn, leftRgn:GetFrameLevel() + 5,
                function()
                    local c = BL_Cfg("readyColor")
                    if c then return c.r or 1, c.g or 1, c.b or 1 end
                    return 1, 1, 1
                end,
                function(r, g, b)
                    BL_Set("readyColor", { r = r, g = g, b = b })
                    BL_Refresh()
                end, false, 20)
            PP.Point(swatch, "RIGHT", leftRgn._control, "LEFT", -12, 0)
            EllesmereUI.RegisterWidgetRefresh(function()
                local off = readyOff()
                swatch:SetAlpha(off and 0.3 or 1)
                updateSwatch()
            end)
            -- The slider's own "disabled" already blocks clicks on itself; the
            -- swatch is a manual inline extra, so it needs the same click-block
            -- overlay the ActionBars range-colour swatch uses.
            local readyColorBlock = CreateFrame("Frame", nil, swatch)
            readyColorBlock:SetAllPoints()
            readyColorBlock:SetFrameLevel(swatch:GetFrameLevel() + 10)
            readyColorBlock:EnableMouse(true)
            readyColorBlock:SetScript("OnEnter", function()
                EllesmereUI.ShowWidgetTooltip(swatch, EllesmereUI.DisabledTooltip("Show Icon with Ready Text"))
            end)
            readyColorBlock:SetScript("OnLeave", function() EllesmereUI.HideWidgetTooltip() end)
            EllesmereUI.RegisterWidgetRefresh(function()
                readyColorBlock:SetShown(readyOff())
            end)
            readyColorBlock:SetShown(readyOff())
            -- Cog anchors LEFT of the swatch (not the slider) so it lands in the
            -- empty gap instead of stacking both on the slider's left edge, while
            -- staying parented to the row region like the other two.
            _attachOffsetCog(leftRgn, "Ready Position", "readyOffsetX", "readyOffsetY",
                readyOff, "Show Icon with Ready Text", swatch)
        end
    end
    end   -- close Bloodlust hidden-while-Never gate

    _, h = W:Spacer(parent, y, 20); y = y - h

    return math.abs(y - yOffset)
end
