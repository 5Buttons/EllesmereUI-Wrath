# Headless 3.3.5a addon harness

Runs WoW addons outside the game against a model of the 3.3.5a client
(build 12340, Lua 5.1). The model comes from the client decompilation, so
an API, widget method, script handler or event that the client lacks is
missing here too. Calling it fails here the same way it fails in game.

Use it in any backport (Retail/Classic → 3.3.5a). It loads the real
FrameXML, then the addons, then simulates login and whatever the scenario
does: slash commands, clicks, events and time. It reports every Lua error,
grouped by whose code raised it. This catches most "does it load / does it
error / does the page build" bugs without starting the game.

## Quick start

```
pip install lupa
python run.py scenarios/example.lua -v --chat
```

The example loads `examples/HelloAddon`, opens its frame with `/hello`, then
runs `/hello red`, which calls Retail's `Texture:SetColorTexture`. The 3.3.5a
client has no such method, so the run ends with one error in the tested
addon and exit code 1. Your own backport works the same way: copy or
vendor this folder, write a scenario for your addon, run it after every
change.

## Requirements

- Python 3 with `lupa` (`pip install lupa`). It uses the `lupa.lua51` runtime.
- The wowdecomp tree, only to regenerate `api335.json`, which is checked in.
- A FrameXML dump of the client: `FrameXML/` with `FrameXML.toc`, plus
  `AddOns/Blizzard_*`. This is what the client's interface files look like
  when extracted from the MPQs.

## Files

| File | What |
|---|---|
| `gen_api.py` | Reads the decomp and writes `api335.json` |
| `api335.json` | Widget classes, methods and script names; 2049 global C functions; 606 events; the client's `compat.lua` |
| `run.py` | Driver: `python run.py <scenario.lua> [-v] [--chat] [--disable=ADDON[,ADDON]]` |
| `engine/sim.lua` | Error collection, file/TOC/addon loading, SavedVariables, events, ticks, slash commands, scenario helpers |
| `engine/widgets.lua` | One metatable per widget type, holding exactly the client's methods |
| `engine/api.lua` | The Lua environment the client builds (see below), C-function stubs, hand-written API |
| `engine/xml.lua` | XML loader: templates, `$parent`, layers, scripts, fonts, animations |
| `engine/main.lua` | Boot order and the final report |
| `scenarios/*.lua` | One file per test run (`example.lua`, `framexml_only.lua`) |
| `examples/HelloAddon` | Tiny addon the example scenario tests |

Regenerate the API after a decomp update:
`python gen_api.py <wowdecomp root>`.

## How faithful it is

**Exact (taken from the decomp):**
- The Lua base library, including what the client leaves out: no `print`,
  `dofile`, `loadfile`, `require`, `os`, `io` or `debug`.
- The `string`, `table` and `math` library contents, including
  `table.wipe`, `table.removemulti`, `string.gfind`, `math.mod` and the
  `bit` library.
- `string.format` with positional `%2$s` and `%F`.
- `compat.lua`, run verbatim: `tinsert`, `strfind`, `sin` in degrees, and so on.
- `s_extraFuncs`: `strsplit`, `strtrim`, `strjoin`, `hooksecurefunc` with
  the client's error messages, `debugstack` and others.
- Which methods each widget type has, and which script handlers it accepts.
  A wrong one fails with `X doesn't have a "OnFoo" script`.
- Which global C functions exist. Anything not registered in game stays nil.
- Which events exist. `RegisterEvent` with an unknown event does nothing,
  as in the client, and the harness reports a warning.
- Chunk names `Interface\AddOns\X\file.lua`, so error messages and
  `debugstack` look as they do in game, backslashes included. Addon files
  get `(addonName, ns)` as varargs.
- Load order: FrameXML.toc, then addons alphabetically with their
  dependencies first. SavedVariables are restored after an addon's files
  have run. Then `ADDON_LOADED`, followed by the login events.

**Approximated:**
- C functions return neutral answers: nothing, or 0 for `GetNum*`,
  `*Count` and `GetMax*`. The player, unit, CVar, AddOn and time functions
  are hand-written.
- Layout: edges (`GetLeft`, `GetCenter`, `GetRect`, ...) are resolved from
  the points through the anchor chain, with effective scale, against a
  UIParent of the configured size. Sizes are as set (not derived from two
  opposite anchors), and nothing is clamped to the screen.
- Key bindings: `SetBinding`, `GetBindingKey`, override bindings per owner
  (`SetOverrideBinding`, `SetOverrideBindingClick` as `CLICK name:button`,
  `ClearOverrideBindings`) and `GetBindingAction(key, true)`. Nothing is
  saved, and no key ever presses.
- Animations finish after their duration. Rendering, mouse hit-testing,
  taint and combat are not modeled. Secure frames are: protected templates,
  frame handles and restricted snippets run through Blizzard's own
  RestrictedExecution/SecureHandlers code.

**Reading the report:** look at "ERRORS in tested addons" first. The section
"errors in harness" means the harness lacks something. "FrameXML errors" are
Blizzard code tripping over missing game data. Both are about the harness,
not the addon under test, unless a tested addon depends on that piece.

## Scenario file

A scenario is a Lua file that returns a table. Paths are relative to the
scenario file.

```lua
return {
    framexml  = "C:/path/to/framexml",          -- folder with FrameXML/ and AddOns/
    addonDirs = { "../../.." },                 -- folders that hold addon folders
    enable    = { "MyAddon", "MyAddon_Options" },  -- addons to load (LoD ones load on demand)
    tested    = nil,                            -- whose errors count (default: enable)
    disabled  = { },                            -- present but disabled
    savedVariables = { wtf = "C:/Games/X/WTF" },  -- newest account/char with SVs of `enable` (read only)
    -- or: savedVariables = { account = ".../SavedVariables", character = ".../SavedVariables" },
    -- plus edit = function(var, G) ... end: runs per restored variable before ADDON_LOADED
    --   (turn on options that are read at load), e.g. if var == "MyAddonDB" then G.MyAddonDB.x = true end
    player = { name = "Tester", class = "Mage", classFile = "MAGE", classId = 8, level = 80 },
    cvars  = { uiScale = "0.8" },
    stubs  = { GetMoney = function() return 100 end },  -- override any C function
    auras  = { player = { { name = "Arcane Intellect", icon = "Interface/Icons/Spell_Holy_MagicalSentry",
               duration = 3600, remaining = 3000, caster = "player", spellId = 42995 } } },
               -- UnitAura/UnitBuff/UnitDebuff; harmful = true for debuffs; H.auras is live
    units  = { target = { name = "Kobold", level = 80, canAttack = true, reaction = 2,
                          health = 6000, healthMax = 12000, cast = { name = "Fireball", duration = 3 } } },
               -- Unit* APIs incl. UnitCastingInfo/UnitChannelInfo; "player" comes from `player`;
               -- H.units is live: set H.units.target at run time, then fire PLAYER_TARGET_CHANGED
               -- groups: party1..N / raid1..N (no gaps; the player among the raid entries) with
               -- leader, rank, subgroup, role, assignedRole, readyCheck, outOfRange; then fire
               -- PARTY_MEMBERS_CHANGED / RAID_ROSTER_UPDATE
    events = nil,                               -- extra event names a client DLL adds (default: none)
    locale = "enUS",
    loginEvents = nil,                          -- default: SPELLS_CHANGED, PLAYER_LOGIN, PLAYER_ENTERING_WORLD, ...
    run = function(H)                           -- runs after login, outside the game env
        local G = H.G                           -- the game's global table
        H.slash("/myaddon")
        H.run(1)                                -- advance 1 s of OnUpdate/animation time
        H.click("MyAddonCloseButton")
        H.fireEvent("PLAYER_REGEN_DISABLED")
        H.expect(G.MyAddonFrame:IsShown(), "frame did not open")
    end,
}
```

Scenario helpers:
- `H.G`: the game globals.
- `H.units`, `H.auras`: live unit and aura tables (see `units`, `auras`).
- `H.addonByName.<lowercase>.ns`: an addon's private namespace.
- `H.state[w]`: a widget's internal state (text, points, handlers).
- `H.slash(line)`
- `H.click(w)`
- `H.fireEvent(ev, ...)`
- `H.run(sec)` and `H.tick(dt)`
- `H.call(fn, ...)`: calls `fn` protected; errors are recorded.
- `H.expect(cond, msg)`: counts as an addon error when it fails.
- `H.findAll(pred)`
- `H.findText(pattern)`
- `H.textOf(w)`
- `H.countVisibleText(root)`
- `H.visible(w)`
- `H.out(s)`

Set `H.phase = "..."` to label which step an error came from.

The exit code is the number of errors in the tested addons plus errors in the
scenario script itself (a scenario that errors stops checking), so 0 means clean.
`-v` lists everything with stacks. `--chat` echoes chat-frame output.
`--disable=ADDON[,ADDON]` leaves addons of `enable` unloaded: run a scenario
once more without an optional compat library (for example `!!!ClassicAPI`),
whose templates and functions otherwise hide what the addon lacks on clients
without it. `CreateFrame` and `CreateAnimationGroup` raise the client's
`Couldn't find inherited node` error for a template no loaded XML defines.

## Workflow in a backport

1. Write a scenario per area: login only, open the options and visit every
   page, use the module.
2. Run it after every change, next to lint and deploy:
   `python run.py scenarios/<x>.lua`.
3. A tested-addon error is a port bug until shown otherwise. Fix it in the
   addon, not in the harness.
4. A harness error, or a FrameXML error the addon depends on, means the
   model has a gap. Fill it in `engine/api.lua` or `engine/widgets.lua` from
   the decomp, never from Retail docs. Check the C function, for example
   `grep -rn "Script_<Name>" <decomp>`.
5. In-game testing is still needed for anything visual: layout, textures,
   fonts, secure frames and combat. The harness tells you whether the code
   runs. It cannot tell you whether the result looks right.

## Extending

- **A missing C function returns nothing useful.** Hand-write it in
  `engine/api.lua`, after the stubs. Only names in `api335.json` survive
  the final filter, so you cannot add an API the client lacks by mistake.
- **A widget method needs behavior.** Add `M.<Method>` in
  `engine/widgets.lua`. It is used only by types whose class has that
  method.
- **New XML elements.** Handle them in `build()` in `engine/xml.lua`.
- **Another client build.** Point `gen_api.py` at that build's decomp.
  Adjust the `TYPES` map and the base-library lists at the top of
  `engine/api.lua`.

## Notes on sources

- `api335.json` is generated from the community decompilation
  [wowdecomp](https://discord.gg/DsZMGUD8aT) of the 3.3.5a client. It holds
  API names, events and the client's built-in `compat.lua`.
- No game files are included. Bring your own FrameXML dump, extracted from
  your client's MPQs.
