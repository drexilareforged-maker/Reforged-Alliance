-- ui5 (2026-12-19) Effects Quality 0.75 at Ultra and High: the presets' values, the item's default, and the one-time change of a
-- profile that kept the older Ultra or High's 1.0 (options.lua SetEffectsQuality / RemasterEffectsQualityMigrated). A front-end
-- test (tools: pic_run.ps1 -Front or `--stage setup --lua <file> --frames 2` on a COPY of a preferences file with
-- options = { remaster_preset = 4, remaster_effects_quality = 1 }).
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local looks = import("/lua/options/options.lua")
local logic = import("/lua/options/optionslogic.lua")
local Prefs = import("/lua/user/prefs.lua")
local MARK = 'remaster_effects_quality_075'

-- the presets
for level, want in { [0] = 1, [1] = 0.5, [2] = 0.75, [3] = 0.75, [4] = 0.75 } do
    check("preset " .. level .. " effects quality", looks.RemasterPresetValues(level).remaster_effects_quality, want)
end
check("the item's default (a new profile starts on Ultra)", logic.FindOptionItem('remaster_effects_quality').default, 0.75)
check("Ultra is the preset default", logic.FindOptionItem('remaster_preset').default, 4)

-- the rule
local M = looks.RemasterEffectsQualityMigrated
local function rule(value, preset, marked)
    local v, changed = M(value, { remaster_preset = preset }, marked)
    return tostring(v) .. "/" .. tostring(changed)
end
check("Ultra with 1.0: becomes 0.75", rule(1, 4, false), "0.75/true")
check("High with 1.0: becomes 0.75", rule(1, 3, false), "0.75/true")
check("Medium with 1.0 (never made by the menu): left", rule(1, 2, false), "1/false")
check("Custom with 1.0 (set by hand): left", rule(1, 5, false), "1/false")
check("Off with 1.0 (the original look): left", rule(1, 0, false), "1/false")
check("Ultra with 0.5 set by hand: left", rule(0.5, 4, false), "0.5/false")
check("already done once: left", rule(1, 4, true), "1/false")
local v0, c0 = M(1, nil, false)
check("no options table: left", tostring(v0) .. "/" .. tostring(c0), "1/false")

-- through the start-up (optionslogic.Apply(true), as the program does at start)
local function profile(preset, quality, marked)
    local o = Prefs.GetFromCurrentProfile('options') or {}
    o.remaster_preset = preset
    o.remaster_effects_quality = quality
    Prefs.SetToCurrentProfile('options', o)
    Prefs.SetToCurrentProfile(MARK, marked and 1 or nil)
end
local function now() return (Prefs.GetFromCurrentProfile('options') or {}).remaster_effects_quality end
profile(4, 1, false)
logic.Apply(true)
check("start-up: Ultra with 1.0 becomes 0.75", now(), 0.75)
check("start-up: the one-time mark is set", Prefs.GetFromCurrentProfile(MARK), 1)
-- the player sets Full by hand afterwards (the dialog's OK: SetCurrent) and the next start keeps it
local cur = logic.GetCurrent()
cur.remaster_effects_quality = 1
cur.remaster_preset = 5
logic.SetCurrent(cur)
logic.Apply(true)
check("a later start keeps the player's own 1.0", now(), 1)
profile(3, 1, false)
logic.Apply(true)
check("start-up: High with 1.0 becomes 0.75", now(), 0.75)
profile(5, 1, false)
logic.Apply(true)
check("start-up: Custom with 1.0 stays", now(), 1)
check("start-up: the mark is set for them too (once only)", Prefs.GetFromCurrentProfile(MARK), 1)
profile(4, 1, true)
logic.Apply(true)
check("start-up: marked profile stays", now(), 1)
-- a new profile: nothing stored, the defaults
Prefs.SetToCurrentProfile('options', {})
Prefs.SetToCurrentProfile(MARK, nil)
local fresh = logic.GetCurrent()
check("a new profile: Ultra, Effects Quality 0.75", tostring(fresh.remaster_preset) .. " " .. tostring(fresh.remaster_effects_quality), "4 0.75")
logic.Apply(true)
check("a new profile after start-up: still 0.75", now(), 0.75)
-- the menu's Reset keeps nothing to migrate
local reset = logic.GetCurrent()
reset.remaster_effects_quality = 0.5
reset.remaster_preset = 5
logic.SetCurrent(reset)
logic.ResetToDefaults()
check("Reset to defaults: Ultra with 0.75", tostring(logic.GetCurrent().remaster_preset) .. " " .. tostring(logic.GetCurrent().remaster_effects_quality), "4 0.75")
LOG("TEST done: " .. failed .. " failed")
ExitApplication()
