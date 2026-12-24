-- [fix-hotkeys] (2026-12-23, TODO 58) A key map brought from another client (/moho64ui/reforged/hotkeys.lua TakeImported): in
-- every hotkey preset, with the names the launcher writes and with that client's own names (a first start's import): the
-- orders stay, the build keys and their factory units stand on the imported keys and no longer on the preset's, once; the
-- preset changed and back; the player's own build keys kept, and replaced by an import after that; a Reset; a profile
-- without an import unchanged; the note. Inside a Vanilla game nothing is
-- taken (the main menu, where no game's mode is known, does take it, before either kind of game). Run in any game with a player (Reforged or Vanilla).
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function flat(t)
    local l = {}
    for k, a in t or {} do table.insert(l, k .. '=' .. tostring(a)) end
    table.sort(l)
    return table.concat(l, ' ')
end
-- the other client's names, and what the launcher makes of them
local Theirs = { A = 'sensors', D = 'mass', E = 'reclaim', ['Shift-E'] = 'shift_reclaim', F = 'pgen', J = 'mml', M = 'upgrades',
    Q = 'attack', W = 'builders', Y = 'xp', Esc = 'stop', Z = 'toggle_repeat_build', ['3'] = 'Engies' }
local Ours = { A = 'reforged_hb_intel', D = 'reforged_hb_extractor', E = 'reclaim', ['Shift-E'] = 'shift_reclaim', F = 'reforged_hb_power',
    J = 'reforged_hu_t2_missile', M = 'reforged_hotbuild_upgrade', Q = 'attack', W = 'reforged_hb_factory',
    Y = 'reforged_hotbuild_experimental', Esc = 'stop', Z = 'reforged_repeat_build' }
local Build = 'A=reforged_hb_intel D=reforged_hb_extractor F=reforged_hb_power M=reforged_hotbuild_upgrade W=reforged_hb_factory Y=reforged_hotbuild_experimental'
local Unit = 'A=reforged_hu_t1_scout D=reforged_hu_t2_engineer F=reforged_hu_t2_tank J=reforged_hu_t2_missile M=reforged_hu_t3_transport W=reforged_hu_t1_engineer Y=reforged_hu_t1_antiair'

ForkThread(function()
    WaitSeconds(3)
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local HB = import('/moho64ui/reforged/hotbuild.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local function get(k) return Prefs.GetFromCurrentProfile(k) end
    local function bring(map)   -- (what an import leaves: the map in place of the player's)
        Prefs.SetToCurrentProfile('UserKeyMap', map)
        Prefs.SetToCurrentProfile('UserKeyMapRemasterActions', nil)
        HK.Changed()
    end
    local function wipe()
        Prefs.SetToCurrentProfile('ReforgedHotkeys', nil)
        Prefs.SetToCurrentProfile('ReforgedImportNote', nil)
        bring(nil)
    end
    if import('/moho64ui/reforged/mode.lua').Vanilla() then
        bring(Ours)
        check("Vanilla: E is Reclaim", HK.Current().orders.E, 'reclaim')
        check("Vanilla: the saved map is left as it was", flat(get('UserKeyMap')), flat(Ours))
        check("Vanilla: no note", get('ReforgedImportNote'), nil)
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end
    for _, preset in HK.PresetOrder do
        for how, map in { launcher = Ours, ['first start'] = Theirs } do
            local say = preset .. ', ' .. how .. ': '
            wipe()
            HK.SetPreset(preset)
            local clean = HK.Current()
            local cleanAll = flat(clean.build) .. '|' .. flat(clean.unit) .. '|' .. flat(clean.orders)
            check(say .. "without an import nothing is written", tostring(get('UserKeyMap')) .. tostring(get('ReforgedImportNote')) .. tostring(((get('ReforgedHotkeys') or {}).presets or {})[preset] and ((get('ReforgedHotkeys') or {}).presets or {})[preset].build), 'nilnilnil')
            bring(map)
            local L = HK.Current()
            check(say .. "the build keys", flat(L.build), Build)
            check(say .. "the factory's keys", flat(L.unit), Unit)
            check(say .. "E is Reclaim, Q Attack, Z Repeat build", tostring(L.orders.E) .. tostring(L.orders.Q) .. tostring(L.orders.Z), 'reclaimattackreforged_repeat_build')
            local inMap = false
            for _, a in get('UserKeyMap') do if HB.Family(a) or a == 'builders' then inMap = true end end
            check(say .. "no build key left in the order map", inMap, false)
            local note = get('ReforgedImportNote') or {}
            check(say .. "noted", note.moved, HK.Presets[preset].name)
            check(say .. "the keys without a match", note.left and (note.left[1][1] .. note.left[1][2]) or 'none', how == 'launcher' and 'none' or '3Engies')
            -- once: the player's own change after it stays, also over another preset and back
            HK.Bind('reforged_hb_shield', 'R')
            HK.Unbind('reforged_hb_intel')
            local b, u = flat(HK.Current().build), flat(HK.Current().unit)
            HK.SetPreset(preset == 'alt' and 'hotbuild' or 'alt')
            check(say .. "another preset has its own keys", flat(HK.Current().build) ~= b, true)
            HK.SetPreset(preset)
            check(say .. "back: the build keys as the player left them", flat(HK.Current().build) .. flat(HK.Current().unit), b .. u)
            check(say .. "back: E is Reclaim", HK.Current().orders.E, 'reclaim')
            HK.Reset()
            local R = HK.Current()
            check(say .. "Reset gives the preset", flat(R.build) .. '|' .. flat(R.unit) .. '|' .. flat(R.orders), cleanAll)
        end
        -- the player's own build keys first, then an import: kept; imported again: the import's
        wipe()
        HK.Bind('reforged_hb_shield', 'P')
        local own = flat(HK.Current().build) .. '|' .. flat(HK.Current().unit)
        bring(Ours)
        check(preset .. ": the player's own build keys are kept", flat(HK.Current().build) .. '|' .. flat(HK.Current().unit), own)
        check(preset .. ": and the note says so", (get('ReforgedImportNote') or {}).kept, true)
        bring(Ours)
        check(preset .. ": imported again: the import's", flat(HK.Current().build), Build)
        -- one single building's key alone comes on top of the preset's
        wipe()
        local before = HK.Current().build
        bring({ E = 'reclaim', ['Ctrl-Shift-Y'] = 'reforged_one_wall' })
        local more = HK.Current().build
        check(preset .. ": a single key is there", more['Ctrl-Shift-Y'], 'reforged_one_wall')
        local lost = 0
        for k, a in before do if more[k] ~= a then lost = lost + 1 end end
        check(preset .. ": and the preset's stay", lost, 0)
        -- orders only: no layer, no note
        wipe()
        bring({ E = 'reclaim', Q = 'attack' })
        HK.Current()
        check(preset .. ": an import without build keys is left alone", flat(get('UserKeyMap')) .. tostring(get('ReforgedImportNote')), 'E=reclaim Q=attacknil')
    end
    -- the note: shown once
    wipe()
    HK.SetPreset('hotbuild')
    bring(Theirs)
    HK.Current()
    HK.GameStart()
    WaitSeconds(4)
    check("the note is on the screen", HK.ImportNoteDialog and not IsDestroyed(HK.ImportNoteDialog), true)
    check("and taken from the profile", get('ReforgedImportNote'), nil)
    pcall(function()   -- (a picture of it, when the run names a folder: the game option SHOut)
        local o = SessionGetScenarioInfo().Options
        if o.SHOut then moho64ui_CaptureForTests(o.SHOut .. '/note.png') end
    end)
    WaitSeconds(1)
    if HK.ImportNoteDialog then HK.ImportNoteDialog:Destroy() end
    HK.ImportNoteDialog = false
    HK.GameStart()
    WaitSeconds(2)
    check("a second start says nothing", HK.ImportNoteDialog, false)
    wipe()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
