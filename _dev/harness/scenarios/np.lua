-- EllesmereUI 3.3.5 port, PLAN step 12: Nameplates on awesome_wotlk. The scenario stands in
-- for the client DLL: C_NamePlate, 3.3.5 plate frames (two StatusBars and eleven regions, in
-- the client's order) carrying a .unit token, and the NAME_PLATE_* events. Plates come and
-- go for a hostile NPC, a hostile player and a friendly NPC; target, health, casts and auras
-- change on them; then the options pages.
-- Run from the repo root:  python _dev/harness/run.py _dev/harness/scenarios/np.lua

local active = {}   -- token -> plate
local all = {}      -- every plate made
local G             -- the harness globals, set in run

local C_NamePlate = {}
function C_NamePlate.GetNamePlates()
    local out = {}
    for _, plate in pairs(active) do out[#out + 1] = plate end
    return out
end
function C_NamePlate.GetNamePlateForUnit(unit)
    if type(unit) ~= "string" then return nil end
    if active[unit] then return active[unit] end
    for token, plate in pairs(active) do
        if G.UnitIsUnit(unit, token) then return plate end
    end
end
function C_NamePlate.GetNamePlateByGUID(guid)
    for token, plate in pairs(active) do
        if G.UnitGUID(token) == guid then return plate end
    end
end

-- A 3.3.5 nameplate: healthBar, castBar; threat, border, cast border, cast shield, cast
-- icon, highlight, name, level, boss icon, raid icon, elite icon.
local function NativePlate()
    local p = G.CreateFrame("Frame", nil, G.WorldFrame)
    p:SetWidth(110); p:SetHeight(40)
    p:EnableMouse(true)
    local hb = G.CreateFrame("StatusBar", nil, p)
    hb:SetPoint("BOTTOM", p, "BOTTOM", 0, 5); hb:SetWidth(100); hb:SetHeight(8)
    hb:SetMinMaxValues(0, 100); hb:SetValue(100)
    hb:SetStatusBarTexture("Interface\\TargetingFrame\\UI-TargetingFrame-BarFill")
    local cb = G.CreateFrame("StatusBar", nil, p)
    cb:SetPoint("TOP", hb, "BOTTOM", 0, -2); cb:SetWidth(100); cb:SetHeight(8)
    cb:Hide()
    for _, tex in ipairs({ "Threat", "Border", "CastBorder", "CastShield", "CastIcon", "Highlight" }) do
        local t = p:CreateTexture(nil, "ARTWORK")
        t:SetTexture("Interface\\Tooltips\\Nameplate-" .. tex)
        t:SetAllPoints(p)
    end
    local name = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    name:SetPoint("BOTTOM", hb, "TOP", 0, 2)
    local level = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    level:SetPoint("LEFT", hb, "RIGHT", 2, 0)
    for _ = 1, 3 do
        local t = p:CreateTexture(nil, "ARTWORK")
        t:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
        t:SetPoint("LEFT", hb, "LEFT", -16, 0)
        t:SetWidth(14); t:SetHeight(14)
    end
    all[#all + 1] = p
    return p
end

return {
    framexml = "C:/Games/Chromiefresh/DetailsPortTools/framexml",
    addonDirs = { "../../..", "C:/Games/Chromiefresh/Interface/AddOns" },
    enable = { "!!!ClassicAPI", "EllesmereUI", "EllesmereUIOptions", "EllesmereUILocales", "EllesmereUINameplates" },
    tested = { "EllesmereUI", "EllesmereUIOptions", "EllesmereUINameplates" },
    savedVariables = { wtf = "C:/Games/Chromiefresh/WTF" },
    player = { class = "Paladin", classFile = "PALADIN", classId = 2,
               race = "Blood Elf", raceFile = "BloodElf", level = 80 },
    stubs = { C_NamePlate = C_NamePlate },
    events = { "NAME_PLATE_CREATED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED" },
    units = {
        nameplate1 = { name = "Frostbrood Vanquisher", level = 82, classification = "elite", health = 80000,
                       healthMax = 100000, canAttack = true, reaction = 2, guid = "0xF130007F0000A001" },
        nameplate2 = { name = "Thrall", class = "Shaman", classFile = "SHAMAN", level = 80, isPlayer = true,
                       health = 30000, healthMax = 30000, canAttack = true, reaction = 1,
                       guid = "0x0000000000000099" },
        nameplate3 = { name = "Guard", level = 80, health = 50000, healthMax = 50000, canAttack = false,
                       reaction = 5, guid = "0xF130007F0000A003" },
        nameplate4 = { name = "Jaina", class = "Mage", classFile = "MAGE", level = 80, isPlayer = true,
                       health = 20000, healthMax = 20000, canAttack = false, reaction = 5, isFriend = true,
                       guid = "0x00000000000000A4" },
    },
    run = function(H)
        G = H.G
        local EUI = G.EllesmereUI
        H.phase = "after login"
        H.run(3)

        local function ev(name, ...)
            H.phase = "event " .. name .. (select("#", ...) > 0 and (" " .. tostring((...))) or "")
            H.fireEvent(name, ...)
            H.run(0.2)
        end
        local function add(token)
            local plate = NativePlate()
            plate.unit = token
            ev("NAME_PLATE_CREATED", plate)
            active[token] = plate
            plate:Show()
            ev("NAME_PLATE_UNIT_ADDED", token)
            return plate
        end
        local function remove(token)
            ev("NAME_PLATE_UNIT_REMOVED", token)
            local plate = active[token]
            active[token] = nil
            if plate then plate:Hide() end
        end

        -- Friendly players as Name Only (the default style), whatever the saved profile says
        local npNs = H.addonByName.ellesmereuinameplates.ns
        local fp = npNs.db and npNs.db.profile
        if fp then
            fp.showFriendlyPlayers = true
            fp.friendlyNameOnly = true
            fp.friendlyNameColorMode = nil
            fp.classColorFriendly = true
            if npNs.UpdateFriendlyNameplateSystem then H.call(npNs.UpdateFriendlyNameplateSystem) end
        end

        local p1 = add("nameplate1")
        add("nameplate2")
        add("nameplate3")
        local p4 = add("nameplate4")
        H.run(1)

        -- 3.3.5 has no client Name Only form: the friendly player's plate keeps only its name
        H.phase = "friendly player name only"
        do
            local uf = p4.UnitFrame
            H.expect(uf and uf.nativeParts335, "friendly player plate has no native parts list")
            if uf and uf.nativeParts335 then
                H.expect(uf.healthBar:GetAlpha() == 0, "Name Only: the friendly player's health bar still shows")
                local border = uf.nativeParts335[4]
                H.expect(border and border:GetAlpha() == 0, "Name Only: the plate border still shows")
                H.expect(uf.name:GetAlpha() > 0 and uf.name:IsVisible(), "Name Only: the name is gone")
                local r, g, b = uf.name:GetTextColor()
                local c = G.RAID_CLASS_COLORS.MAGE
                H.out(("  Jaina name colour %.2f %.2f %.2f"):format(r, g, b))
                H.expect(math.abs(r - c.r) < 0.02 and math.abs(g - c.g) < 0.02, "Name Only name not in class colour")
                -- the client repaints the name white from C on mouseover: the keeper restores it
                uf.name:SetTextColor(1, 1, 1)
                H.fireEvent("UPDATE_MOUSEOVER_UNIT")
                H.run(0.1)
                local r2, g2 = uf.name:GetTextColor()
                H.out(("  after the client's white + mouseover %.2f %.2f"):format(r2, g2))
                H.expect(math.abs(r2 - c.r) < 0.02 and math.abs(g2 - c.g) < 0.02, "mouseover leaves the name-only name white")
                -- the Nameplate style gives the parts back on a live plate
                fp.friendlyNameOnly = false
                H.call(npNs.UpdateFriendlyNameplateSystem)
                H.run(0.2)
                H.expect(uf.healthBar:GetAlpha() == 1, "leaving Name Only does not give the bar back")
                fp.friendlyNameOnly = true
                H.call(npNs.UpdateFriendlyNameplateSystem)
                H.run(0.2)
            end
        end

        -- The hostile plates are ours, the native parts hidden; the friendly NPC's stay.
        local function euiOver(plate)
            local n = 0
            for _, w in ipairs(H.findAll(function(w) return H.visible(w) end)) do
                local q = w.GetParent and w:GetParent()
                while q do
                    if q == plate then n = n + 1; break end
                    q = q.GetParent and q:GetParent()
                end
            end
            return n
        end
        H.out(("  plate 1: %d visible widgets under it, UnitFrame alpha %s"):format(
            euiOver(p1), tostring(p1.UnitFrame and p1.UnitFrame:GetAlpha())))
        local texts = H.findText("Frostbrood")
        H.out(("  'Frostbrood' shown by %d font strings"):format(#texts))
        H.expect(#texts >= 1, "the hostile NPC's name is not shown")

        -- Target, health, power, threat, raid marker
        H.phase = "target"
        H.units.target = H.units.nameplate1
        ev("PLAYER_TARGET_CHANGED")
        H.units.nameplate1.health = 40000
        ev("UNIT_HEALTH", "nameplate1")
        local hp
        for _, w in ipairs(H.findAll(function(w)
            return w.GetObjectType and w:GetObjectType() == "StatusBar" and H.visible(w)
        end)) do
            local _, mx = w:GetMinMaxValues()
            if mx == 100000 then hp = w:GetValue() end
        end
        H.out("  health bar value after UNIT_HEALTH: " .. tostring(hp))
        H.expect(hp == 40000, "the plate's health bar does not follow UNIT_HEALTH")
        ev("UNIT_MAXHEALTH", "nameplate1")
        ev("UNIT_THREAT_LIST_UPDATE", "nameplate1")
        ev("UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
        ev("RAID_TARGET_UPDATE")
        ev("UNIT_FACTION", "nameplate2")
        ev("UNIT_NAME_UPDATE", "nameplate2")
        H.units.mouseover = H.units.nameplate2
        ev("UPDATE_MOUSEOVER_UNIT")

        -- Casts: a cast that ends, an interrupted one, a channel
        H.units.nameplate1.cast = { name = "Frost Breath", icon = "Interface\\Icons\\Spell_Frost_FrostBreath",
                                    duration = 2, castID = 1 }
        ev("UNIT_SPELLCAST_START", "nameplate1", "Frost Breath", "", 1)
        H.run(1)
        H.expect(#H.findText("Frost Breath") >= 1, "no cast bar text for Frost Breath")
        H.units.nameplate1.cast = nil
        ev("UNIT_SPELLCAST_STOP", "nameplate1", "Frost Breath", "", 1)
        H.units.nameplate2.cast = { name = "Lightning Bolt", icon = "Interface\\Icons\\Spell_Nature_Lightning",
                                    duration = 2.5, castID = 2, notInterruptible = false }
        ev("UNIT_SPELLCAST_START", "nameplate2", "Lightning Bolt", "", 2)
        H.run(0.5)
        H.units.nameplate2.cast = nil
        ev("UNIT_SPELLCAST_INTERRUPTED", "nameplate2", "Lightning Bolt", "", 2)
        H.units.nameplate1.channel = { name = "Blizzard", icon = "Interface\\Icons\\Spell_Frost_IceStorm",
                                       duration = 3 }
        ev("UNIT_SPELLCAST_CHANNEL_START", "nameplate1", "Blizzard", "")
        H.run(1)
        H.units.nameplate1.channel = nil
        ev("UNIT_SPELLCAST_CHANNEL_STOP", "nameplate1", "Blizzard", "")

        -- Auras: the player's debuff and a buff on the NPC
        H.auras.nameplate1 = {
            { name = "Judgement of Light", icon = "Interface\\Icons\\Spell_Holy_RighteousFury", count = 1,
              duration = 20, remaining = 15, caster = "player", spellId = 20271, harmful = true },
            { name = "Frenzy", icon = "Interface\\Icons\\Ability_Druid_ChallangingRoar", count = 3,
              duration = 10, remaining = 8, caster = "nameplate1", spellId = 19451, harmful = false,
              stealable = true },
        }
        ev("UNIT_AURA", "nameplate1")
        H.run(1)
        local function iconShown(path)
            return #H.findAll(function(w)
                return w.GetTexture and w:GetObjectType() == "Texture" and w:GetTexture() == path
                    and H.visible(w)
            end)
        end
        local deb = iconShown(H.auras.nameplate1[1].icon)
        local buf = iconShown(H.auras.nameplate1[2].icon)
        H.out(("  aura icons shown: player debuff %d, NPC buff %d"):format(deb, buf))
        H.expect(deb >= 1, "the player's debuff is not shown on the plate")
        H.expect(buf >= 1, "the NPC's buff is not shown on the plate")

        -- Combat, then plates leave and a token comes back on a fresh plate
        ev("PLAYER_REGEN_DISABLED")
        H.run(1)
        ev("PLAYER_REGEN_ENABLED")
        remove("nameplate2")
        remove("nameplate3")
        H.units.target = nil
        ev("PLAYER_TARGET_CHANGED")
        remove("nameplate1")
        H.run(0.5)
        add("nameplate1")
        H.run(1)
        remove("nameplate1")

        -- Options: every Nameplates page
        H.phase = "options"
        H.slash("/eui")
        H.run(1)
        local modules = H.addonByName.ellesmereui.ns.modules or {}
        local pages = 0
        for key, m in pairs(modules) do
            if key:find("Nameplates") then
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
        H.expect(pages > 0, "no Nameplates option pages")
        H.slash("/eui")
        H.run(1)
        H.phase = "idle"
        H.run(5)
    end,
}
