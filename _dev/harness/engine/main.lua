-- Entry point, called by run.py with H = { G, api, config, readFile, listDir, out, engineDir }.
local H = ...
local c = H.config

local function engine(name)
    local src = assert(H.readFile(H.engineDir .. name .. ".lua"), "missing engine file " .. name)
    local f = assert(loadstring(src, "@harness/" .. name .. ".lua"))
    f(H)
end
engine("sim")
engine("widgets")
engine("api")
engine("xml")

H.verbose = c.verbose
H.chat = {}
function H.echo(frame, text)
    H.chat[#H.chat + 1] = text
    if c.showChat then H.out("  [" .. frame .. "] " .. text) end
end

-- roots map real folders to the client's paths (error messages, debugstack)
H.roots = {}
if c.framexml then
    H.roots[#H.roots + 1] = { fs = c.framexml .. "FrameXML/", game = "Interface\\FrameXML\\" }
    H.roots[#H.roots + 1] = { fs = c.framexml .. "AddOns/", game = "Interface\\AddOns\\" }
end
for _, d in ipairs(c.addonDirs or {}) do H.roots[#H.roots + 1] = { fs = d, game = "Interface\\AddOns\\" } end

-- Blizzard load-on-demand addons shipped with FrameXML
if c.framexml then
    for _, name in ipairs(H.listDir(c.framexml .. "AddOns/") or {}) do
        H.registerAddon(c.framexml .. "AddOns/", name, true)
    end
end
for _, name in ipairs(c.enable or {}) do
    local found
    for _, d in ipairs(c.addonDirs or {}) do
        if H.readFile(d .. name .. "/" .. name .. ".toc") then
            found = H.registerAddon(d, name, true)
            break
        end
    end
    if not found then H.report("load", "addon " .. name .. " not found in addonDirs", "", { kind = "addon", addon = name }) end
end
for _, name in ipairs(c.disabled or {}) do
    for _, d in ipairs(c.addonDirs or {}) do
        if H.readFile(d .. name .. "/" .. name .. ".toc") then H.registerAddon(d, name, false); break end
    end
end
H.testedAddons = c.tested or c.enable or {}

H.boot()
if c.run then
    H.phase = "scenario"
    H.call(c.run, H)
end

-- Report ----------------------------------------------------------------------------------------
local function gameLines(stack, max)
    local out = {}
    for line in stack:gmatch("[^\n]+") do
        line = line:gsub("^%s+", "")
        if line:find("%.[lx][um][al]:%d+") and not line:find("^harness/") and #out < max then out[#out + 1] = "      " .. line end
    end
    return table.concat(out, "\n")
end
local byOrigin = {}
for _, p in ipairs(H.problems) do
    local k = p.kind == "warn" and "warn:" .. p.origin or p.origin
    byOrigin[k] = byOrigin[k] or {}
    table.insert(byOrigin[k], p)
end
local function section(title, list, full)
    if not list then return end
    H.out(("== %s (%d)"):format(title, #list))
    for i, p in ipairs(list) do
        if not full and i > (c.maxListed or 15) then H.out("   ... " .. (#list - i + 1) .. " more (verbose = true)"); break end
        H.out(("  %s[%s] %s%s"):format(p.count > 1 and ("x" .. p.count .. " ") or "", p.phase or "?", p.msg,
            p.kind ~= "lua" and (" (" .. p.kind .. ")") or ""))
        if full then
            local s = gameLines(p.stack, c.stackLines or 4)
            if s ~= "" then H.out(s) end
        end
    end
end
section("ERRORS in tested addons", byOrigin.addon, true)
section("warnings in tested addons", byOrigin["warn:addon"], true)
section("errors in other addons", byOrigin["other-addon"], c.verbose)
section("errors in the scenario script", byOrigin.scenario, true)
section("errors in harness (missing API emulation?)", byOrigin.harness, true)
section("FrameXML errors (harness fidelity, not the port)", byOrigin.framexml, c.verbose)
section("other warnings", byOrigin["warn:harness"], c.verbose)
local n = byOrigin.addon and #byOrigin.addon or 0
-- A scenario that errors stops checking: count it, or its later expects pass silently.
local ns = byOrigin.scenario and #byOrigin.scenario or 0
H.out(("RESULT: %d error(s) in tested addons%s"):format(n,
    ns > 0 and (", %d in the scenario script"):format(ns) or ""))
return n + ns
