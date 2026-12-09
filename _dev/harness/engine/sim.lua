-- Runtime of the headless harness: error collection, file/addon loading,
-- events, time, slash commands, scenario helpers.
-- Loaded first; the other engine files use H.call/H.report at run time.
local H = ...
local debug, os = debug, os
H.now = 1000
H.events = {}
H.KNOWN_EVENTS = {}
for _, e in ipairs(H.api.events) do H.KNOWN_EVENTS[e] = true end
-- events a client extension (DLL) adds, e.g. events = { "NAME_PLATE_UNIT_ADDED" }
for _, e in ipairs(H.config.events or {}) do H.KNOWN_EVENTS[e] = true end

-- Error collection -----------------------------------------------------------------------
-- Every problem lands in H.problems, deduplicated by message. "origin" says whose
-- code raised it: the addons under test ("addon"), FrameXML / Blizzard addons
-- ("framexml"), or the harness itself ("harness").
H.problems, H.problemIndex = {}, {}
function H.stack(level)
    return (debug.traceback("", (level or 1) + 1):gsub("^\nstack traceback:\n", ""))
end
-- Every file the harness ran, by game path -> { origin, addon }. Lua cuts
-- chunk names to 60 chars ("...rface\AddOns\X.lua"), so a location is
-- matched by its tail against this table.
H.fileOrigin = {}
local tailCache = {}
local function fileOf(path)
    local o = H.fileOrigin[path]
    if o then return o end
    if path:sub(1, 3) == "..." then
        local tail = path:sub(4)
        if tailCache[tail] ~= nil then return tailCache[tail] or nil end
        for full, info in pairs(H.fileOrigin) do
            if full:sub(-#tail) == tail then tailCache[tail] = info; return info end
        end
        tailCache[tail] = false
    end
end
local function originOf(text)
    -- "path:line:" locations, first one wins
    for path in text:gmatch("([^%s:<>]+%.[lx][um][al]):%d+") do
        local o = fileOf(path)
        if o then return o.origin, o.addon end
        if H.scenarioFile and path:find(H.scenarioFile, 1, true) then return "scenario" end
    end
    for _, name in ipairs(H.testedAddons or {}) do
        if text:find("AddOns\\" .. name .. "\\", 1, true) then return "addon", name end
    end
    if text:find("Interface\\FrameXML", 1, true) or text:find("AddOns\\Blizzard_", 1, true) then return "framexml" end
    if text:find("AddOns\\", 1, true) then return "other-addon" end
    return "harness"
end
function H.report(kind, msg, stack, ctx)
    msg = tostring(msg)
    stack = stack or ""
    local origin, addon = originOf(msg)
    if origin == "harness" then
        -- the message has no location: blame the first game file on the stack
        for line in stack:gmatch("[^\n]+") do
            local o, a = originOf(line)
            if o ~= "harness" then origin, addon = o, a; break end
        end
    end
    if origin == "harness" and ctx and ctx.kind then origin, addon = ctx.kind, ctx.addon end
    -- Raised inside FrameXML (an error() in SecureHandlers, a Usage: check) but
    -- called by a tested addon: the addon's bug, don't bury it under FrameXML.
    if origin == "framexml" then
        for line in stack:gmatch("[^\n]+") do
            local o, a = originOf(line)
            if o == "addon" then origin, addon = o, a; break end
        end
    end
    if kind == "expect" then origin = "addon" end   -- a failed expectation is a finding about the tested addons
    local key = kind .. "|" .. msg
    local p = H.problemIndex[key]
    if p then p.count = p.count + 1; return p end
    p = { kind = kind, msg = msg, stack = stack, origin = origin, addon = addon, count = 1,
          phase = H.phase, seq = #H.problems + 1 }
    H.problems[#H.problems + 1] = p
    H.problemIndex[key] = p
    if H.verbose then H.out(("[%s/%s] %s"):format(origin, kind, msg)) end
    return p
end
function H.warn(msg, stack) return H.report("warn", msg, stack) end

-- Error handler. In the client the default handler shows the error; here it
-- records it. geterrorhandler() hands out this dispatcher, so addons that run
-- code via xpcall(fn, geterrorhandler()) (timers, safe-call helpers) are
-- covered too. A handler set with seterrorhandler is called after recording.
H.userErrorHandler = nil
local dispatching = false
local function onError(err)
    H.report("lua", err, H.stack(2))
    local h = H.userErrorHandler
    if h and not dispatching then
        dispatching = true                     -- no recursion if the handler fails
        pcall(h, err)
        dispatching = false
    end
    return err
end
H.errorHandler = onError
function H.call(fn, ...)
    if fn == nil then return end
    local n, args = select("#", ...), { ... }
    local res = { xpcall(function() return fn(unpack(args, 1, n)) end, onError) }
    if res[1] then return unpack(res, 2, table.maxn(res)) end
end

-- Files --------------------------------------------------------------------------------------
-- H.roots: { { fs = "C:/.../AddOns/", game = "Interface\\AddOns\\" }, ... }
function H.gamePath(fsPath)
    local p = fsPath:gsub("\\", "/")
    for _, r in ipairs(H.roots) do
        local root = r.fs:gsub("\\", "/")
        if p:sub(1, #root):lower() == root:lower() then
            return r.game .. p:sub(#root + 1):gsub("/", "\\")
        end
    end
    return (p:gsub("/", "\\"))
end
function H.runLua(src, chunkname, ctx)
    local f, err = loadstring(src, chunkname)
    if not f then
        H.report("syntax", err, "", ctx)
        return
    end
    setfenv(f, H.G)
    local gp = chunkname:match("^@(.*)")
    if gp and ctx then H.fileOrigin[gp] = { origin = ctx.kind or "harness", addon = ctx.addon } end
    if ctx and ctx.addon then
        return H.call(f, ctx.addon, ctx.ns)
    end
    return H.call(f)
end
-- Blizzard's code: FrameXML and the Blizzard_* addons (secure in the client).
function H.isBlizzardSource(src)
    src = src and src:lower():gsub("\\", "/")
    return src ~= nil and (src:find("interface/framexml/", 1, true) ~= nil
        or src:find("interface/addons/blizzard_", 1, true) ~= nil)
end
function H.loadFile(path, ctx)
    path = path:gsub("\\", "/")
    if path:lower():match("%.xml$") then
        local was = H.loadingBlizzard
        H.loadingBlizzard = H.isBlizzardSource(H.gamePath(path))
        local r = H.loadXML(path, ctx)
        H.loadingBlizzard = was
        return r
    end
    local src = H.readFile(path)
    if not src then
        H.report("load", "Couldn't open " .. H.gamePath(path), "", ctx)
        return
    end
    src = src:gsub("^\239\187\191", "")
    return H.runLua(src, "@" .. H.gamePath(path), ctx)
end

-- TOC ---------------------------------------------------------------------------------------
function H.parseToc(path)
    local src = H.readFile(path)
    if not src then return nil end
    local meta, files = {}, {}
    for line in (src:gsub("\r", "") .. "\n"):gmatch("([^\n]*)\n") do
        local k, v = line:match("^##%s*([^:]+):%s*(.-)%s*$")
        if k then meta[k] = v
        elseif not line:match("^%s*#") and line:match("%S") then
            files[#files + 1] = (line:gsub("^%s+", ""):gsub("%s+$", ""):gsub("\\", "/"))
        end
    end
    return meta, files
end
local function list(v)
    local out = {}
    for x in (v or ""):gmatch("[^,%s]+") do out[#out + 1] = x end
    return out
end

-- AddOn registry: H.addons (array) built from the AddOns folders.
H.addons = {}
function H.registerAddon(dir, name, enabled)
    local meta, files = H.parseToc(dir .. name .. "/" .. name .. ".toc")
    if not meta then return end
    local deps = list(meta.Dependencies or meta.RequiredDeps)
    for k, v in pairs(meta) do
        if k:match("^Dep") and k ~= "Dependencies" then for _, d in ipairs(list(v)) do deps[#deps + 1] = d end end
    end
    local a = {
        name = name, dir = dir .. name .. "/", meta = meta, files = files, deps = deps,
        optdeps = list(meta.OptionalDeps), enabled = enabled, lod = meta.LoadOnDemand == "1",
        loadable = true, loaded = false,
        sv = list(meta.SavedVariables), svpc = list(meta.SavedVariablesPerCharacter),
    }
    H.addons[#H.addons + 1] = a
    H.addonByName = H.addonByName or {}
    H.addonByName[name:lower()] = a
    return a
end

function H.loadAddon(a)
    if a.loaded or a.loading then return a.loaded end
    a.loading = true
    for _, d in ipairs(a.deps) do
        local da = H.addonByName[d:lower()]
        if not da or not da.enabled then
            H.report("load", a.name .. ": missing dependency " .. d, "", { kind = "addon", addon = a.name })
            a.loading = false
            return false
        end
        H.loadAddon(da)
    end
    for _, d in ipairs(a.optdeps) do
        local da = H.addonByName[d:lower()]
        if da and da.enabled and not da.lod then H.loadAddon(da) end
    end
    local iface = tonumber(a.meta.Interface)
    if iface and iface ~= 30300 and not a.name:match("^Blizzard_") and not H.config.loadOutOfDate then
        H.warn(a.name .. ": TOC Interface " .. tostring(a.meta.Interface) .. " is out of date (client 30300)")
    end
    local ctx = { kind = H.isTested(a.name) and "addon" or "other-addon", addon = a.name, ns = {} }
    a.ns = ctx.ns
    local phase = H.phase
    H.phase = "load " .. a.name
    for _, f in ipairs(a.files) do H.loadFile(a.dir .. f, ctx) end
    -- SavedVariables are restored after the files ran, right before ADDON_LOADED
    for _, var in ipairs(a.sv) do H.restoreSV(var, false) end
    for _, var in ipairs(a.svpc) do H.restoreSV(var, true) end
    a.loaded = true
    a.loading = false
    H.fireEvent("ADDON_LOADED", a.name)
    H.phase = phase
    return true
end
function H.isTested(name)
    for _, n in ipairs(H.testedAddons or {}) do if n:lower() == name:lower() then return true end end
    return false
end

-- SavedVariables: H.config.savedVariables = { account = "WTF/Account/X/SavedVariables/",
-- character = "WTF/Account/X/Realm/Char/SavedVariables/" } (optional)
H.svFiles = {}
function H.restoreSV(var, perChar)
    local sv = H.config.savedVariables
    local dir = sv and (perChar and sv.character or sv.account)
    if not dir then return end
    for _, a in ipairs(H.addons) do
        if a.loading then
            local path = dir .. a.name .. ".lua"
            if not H.svFiles[path] then
                H.svFiles[path] = true
                local src = H.readFile(path)
                if src then
                    local f = loadstring(src, "@" .. path)
                    if f then
                        local env = {}
                        setfenv(f, env)
                        pcall(f)
                        for k, v in pairs(env) do H.svCache = H.svCache or {}; H.svCache[k] = v end
                    end
                end
            end
        end
    end
    if H.svCache and H.svCache[var] ~= nil then H.G[var] = H.svCache[var] end
    -- savedVariables.edit(var, G): change a restored variable (or create it) before ADDON_LOADED
    if sv and sv.edit then
        local ok, err = pcall(sv.edit, var, H.G)
        if not ok then H.warn("savedVariables.edit(" .. var .. "): " .. tostring(err)) end
    end
end

-- Events / time --------------------------------------------------------------------------------
function H.fireEvent(ev, ...)
    if not H.KNOWN_EVENTS[ev] then H.warn("scenario fired unknown event " .. ev) end
    local set = H.events[ev]
    if not set then return end
    local frames = {}
    for f in pairs(set) do frames[#frames + 1] = f end
    table.sort(frames, function(a, b) return H.state[a].id0 < H.state[b].id0 end)
    for _, f in ipairs(frames) do
        if set[f] then H.fire(f, "OnEvent", ev, ...) end
    end
end
function H.tick(dt)
    dt = dt or 0.05
    H.now = H.now + dt
    local list = {}
    for f in pairs(H.updaters) do list[#list + 1] = f end
    table.sort(list, function(a, b) return H.state[a].id0 < H.state[b].id0 end)
    for _, f in ipairs(list) do
        if H.updaters[f] and H.visible(f) then H.fire(f, "OnUpdate", dt) end
    end
    local done = {}
    for g in pairs(H.playing) do
        if H.state[g].playEnd and H.state[g].playEnd <= H.now then done[#done + 1] = g end
    end
    for _, g in ipairs(done) do
        local st = H.state[g]
        -- A looping group starts its next pass (OnLoop) instead of finishing.
        local loop = st.kv and st.kv.GetLooping and st.kv.GetLooping[1]
        if (loop == "REPEAT" or loop == "BOUNCE") and st.playing then
            st.loopFwd = not st.loopFwd
            st.playEnd = H.now + math.max(st.loopLen or 0.01, 0.01)
            H.fire(g, "OnLoop", (loop == "BOUNCE" and not st.loopFwd) and "REVERSE" or "FORWARD")
        else
            -- CSimpleAnimGroup: each animation ends (its OnFinished) while the group
            -- still plays; then AdvanceLoopState runs the group's OnFinished with
            -- the group still playing (flag 0x10), and ends it unless that played it again.
            for _, a in ipairs(st.anims or {}) do H.state[a].done = true end
            for _, a in ipairs(st.anims or {}) do H.fire(a, "OnFinished", false) end
            if st.playing then
                st.finishing = true
                H.fire(g, "OnFinished", false)
                if st.finishing then
                    st.finishing = false
                    st.playing = false
                    H.playing[g] = nil
                    H.animAlphaEnd(g)
                end
            end
        end
    end
end
function H.run(seconds, step)
    step = step or 0.05
    local t = 0
    while t < seconds do H.tick(step); t = t + step end
end

-- Slash commands (what ChatEdit_ParseText does) -------------------------------------------------
function H.slash(line)
    local cmd, msg = line:match("^(/%S+)%s*(.-)$")
    if not cmd then error("H.slash: not a slash command: " .. tostring(line), 2) end
    cmd = cmd:upper()
    local list = H.G.SlashCmdList
    if type(list) == "table" then
        for key, fn in pairs(list) do
            local i = 1
            while true do
                local s = H.G["SLASH_" .. key .. i]
                if not s then break end
                if s:upper() == cmd then
                    H.phase = "slash " .. line
                    H.call(fn, msg, H.G.DEFAULT_CHAT_FRAME and H.G.DEFAULT_CHAT_FRAME.editBox)
                    return true
                end
                i = i + 1
            end
        end
    end
    H.warn("unknown slash command " .. cmd)
    return false
end

-- Scenario helpers ---------------------------------------------------------------------------------
function H.get(name) return H.G[name] end
-- every widget whose state matches pred(widget, state)
function H.findAll(pred)
    local out = {}
    for w, st in pairs(H.state) do
        if pred(w, st) then out[#out + 1] = w end
    end
    table.sort(out, function(a, b) return H.state[a].id0 < H.state[b].id0 end)
    return out
end
function H.click(w, button)
    if type(w) == "string" then w = H.G[w] end
    if not w then error("H.click: no widget", 2) end
    H.phase = "click " .. tostring(H.state[w].name or H.state[w].text or "?")
    H.fire(w, "OnMouseDown", button or "LeftButton")
    H.fire(w, "OnMouseUp", button or "LeftButton")
    if H.state[w].disabled then return end
    w:Click(button or "LeftButton")
end
function H.textOf(w)
    local st = H.state[w]
    if st.text then return st.text end
    if st.fontString then return H.state[st.fontString].text end
    for _, r in ipairs(st.regions) do
        if H.state[r].type == "FontString" and H.state[r].text then return H.state[r].text end
    end
end
-- visible widgets of type t (or any) whose own text matches pattern
function H.findText(pattern, t)
    return H.findAll(function(w, st)
        if t and st.type ~= t then return false end
        local txt = H.textOf(w)
        return txt and txt:find(pattern) and H.visible(w)
    end)
end
-- number of visible FontStrings with text below widget w (or anywhere)
function H.countVisibleText(w)
    local n = 0
    for x, st in pairs(H.state) do
        if st.type == "FontString" and st.text and st.text ~= "" and H.visible(x) then
            if not w then n = n + 1
            else
                local p = st.parent
                while p and p ~= w do p = H.state[p].parent end
                if p then n = n + 1 end
            end
        end
    end
    return n
end
function H.expect(cond, msg)
    if not cond then H.report("expect", msg or "expectation failed", H.stack(2), { kind = "addon" }) end
    return cond
end

-- Login: load FrameXML, then all enabled addons, then the login event sequence.
function H.boot()
    local c = H.config
    if c.framexml then
        H.phase = "FrameXML"
        local meta, files = H.parseToc(c.framexml .. "FrameXML/FrameXML.toc")
        local ctx = { kind = "framexml" }
        for _, f in ipairs(files or {}) do H.loadFile(c.framexml .. "FrameXML/" .. f, ctx) end
    end
    H.ensureCoreFrames()
    for _, a in ipairs(H.addons) do
        if a.enabled and not a.lod then H.loadAddon(a) end
    end
    H.phase = "login"
    H.loggedIn = true
    for _, ev in ipairs(c.loginEvents or { "SPELLS_CHANGED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD",
        "VARIABLES_LOADED", "PLAYER_ALIVE", "UPDATE_BINDINGS", "PLAYER_TALENT_UPDATE" }) do
        H.fireEvent(ev)
    end
    H.phase = "after login"
    H.run(1)
end
