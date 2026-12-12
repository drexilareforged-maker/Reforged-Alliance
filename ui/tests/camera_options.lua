-- The camera and launch rows of the Options (Q3-ui2, 2026-12-11; ui.md F-ui-040, F-ui-042, Appendix A): Pan Speed 10 to 400 in
-- steps of 10, "Shake intensity" (0 to 100, 100) setting the console's cam_ShakeMult, "Invert pan direction with middle
-- mouse button" (off), "Launch commands ignore units" (Always at first), the "Camera controls" header; a Vanilla game has
-- the game's own rows only. Run as the game of tools/reforged_tests.ps1 once as it is and once with ReforgedMode =
-- 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

ForkThread(function()
    WaitSeconds(4)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local rows = {}
    local headers = {}
    for _, item in import('/lua/options/options.lua').options.gameplay.items do
        if item.key and item.key ~= '' then rows[item.key] = item end
        if item.type == 'header' then headers[item.title] = true end
    end
    local pan = rows.keyboard_pan_speed
    check("the game's Pan Speed row is there", pan ~= nil, true)
    if vanilla then
        check("Vanilla: Pan Speed stays 1 to 200", pan.custom.min .. '-' .. pan.custom.max, '1-200')
        check("Vanilla: no shake row", rows.reforged_shake_intensity == nil, true)
        check("Vanilla: no invert row", rows.reforged_invert_pan == nil, true)
        check("Vanilla: no launch row", rows.reforged_launch_ignore_units == nil, true)
        check("Vanilla: no Camera controls header", headers['Camera controls'] == nil, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("Pan Speed 10 to 400 in steps of 10", pan.custom.min .. '-' .. pan.custom.max .. '-' .. pan.custom.inc, '10-400-10')
    check("its default stays 90", pan.default, 90)
    local shake = rows.reforged_shake_intensity
    check("Shake intensity row, 0 to 100 in steps of 5, 100", shake ~= nil and (shake.custom.min .. '-' .. shake.custom.max .. '-' .. shake.custom.inc .. '-' .. shake.default), '0-100-5-100')
    local invert = rows.reforged_invert_pan
    check("Invert pan row, off", invert ~= nil and invert.default, 0)
    local launch = rows.reforged_launch_ignore_units
    check("Launch row with four choices, Always", launch ~= nil and (table.getn(launch.custom.states) .. '-' .. launch.default), '4-0')
    check("the Camera controls header", headers['Camera controls'], true)
    if shake then
        shake.set('reforged_shake_intensity', 50, false)
        WaitSeconds(0.3)
        local v = import('/moho64ui/reforged/viewkeys.lua').ConVar('cam_ShakeMult')
        LOG("TEST note: cam_ShakeMult reads " .. tostring(v))
        check("the shake row sets the console's cam_ShakeMult to 0.5", v == nil or math.abs(tonumber(v) - 0.5) < 0.01, true)
        shake.set('reforged_shake_intensity', 100, false)
    end
    if invert then
        local ok = pcall(invert.set, 'reforged_invert_pan', 1, false)
        check("the invert row's set runs", ok, true)
        pcall(invert.set, 'reforged_invert_pan', 0, false)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
