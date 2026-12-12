-- Zoom pop (Q3-ui2, 2026-12-11; ui.md F-ui-087, keys.md 8): the key action `reforged_zoom_pop` with its words and no
-- key; with the camera fully zoomed out the key jumps to the ground under the mouse at the option's distance (80), a
-- second press resets the camera (fully out again); the option "Zoom pop distance" changes the distance (and a value
-- over 160 is held to 160); with the camera just under 40% of its farthest zoom the key resets; the options row; and a
-- Vanilla game with none of it. Run as the game of tools/reforged_tests.ps1 (three armies), once as it is and once with
-- ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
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
    WaitSeconds(6)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local ZP = import('/moho64ui/reforged/zoompop.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cam = GetCamera('WorldCamera')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
    local descriptions = import('/lua/keymap/keydescriptions.lua').keyDescriptions
    local function press() import('/moho64ui/reforged/zoompop.lua').Run('reforged_zoom_pop') end
    local function mouseOn(p)
        local s = view:Project(p)
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.4)
    end

    if vanilla then
        check("Vanilla: no zoom pop key action", actions['reforged_zoom_pop'], nil)
        cam:Reset()
        WaitSeconds(0.5)
        local z = cam:GetZoom()
        press()
        WaitSeconds(0.5)
        check("Vanilla: the key does nothing", math.abs(cam:GetZoom() - z) < 0.01, true)
        local opts = import('/lua/options/options.lua').options.gameplay.items
        local row = false
        for _, item in opts do
            if item.key == 'reforged_zoom_pop_distance' then row = true end
        end
        check("Vanilla: no zoom pop row in the options", row, false)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    check("the key action exists, in the camera category, Reforged only",
        actions['reforged_zoom_pop'] ~= nil and actions['reforged_zoom_pop'].category == 'camera' and actions['reforged_zoom_pop'].reforgedOnly == true, true)
    check("it has its words", type(descriptions['reforged_zoom_pop']) == 'string', true)
    local row = false
    for _, item in import('/lua/options/options.lua').options.gameplay.items do
        if item.key == 'reforged_zoom_pop_distance' then row = item.custom.min == 1 and item.custom.max == 160 and item.default == 80 end
    end
    check("the options row: 1 to 160, 80 at first", row, true)

    local max = cam:GetMaxZoom()
    cam:Reset()
    WaitSeconds(0.5)
    check("the camera starts fully zoomed out", math.abs(cam:GetZoom() - max) < 1, true)
    local target = { home[1] + 30, home[2], home[3] + 20 }
    mouseOn(target)
    press()
    WaitSeconds(0.5)
    check("pressed zoomed out: it jumped", ZP.Last.what, 'jump')
    check("to the option's distance, 80", math.abs(cam:GetZoom() - 80) < 0.5, true)
    local f = cam:GetFocusPosition()
    check("over the ground under the mouse", math.abs(f[1] - target[1]) < 12 and math.abs(f[3] - target[3]) < 12, true)
    press()
    WaitSeconds(0.5)
    check("pressed again (the camera near): it resets", ZP.Last.what, 'reset')
    check("fully zoomed out again", math.abs(cam:GetZoom() - max) < 1, true)

    -- the option's distance
    local prefs = import('/lua/user/prefs.lua')
    prefs.SetOption('reforged_zoom_pop_distance', 40)
    check("the option 40 is read", ZP.Distance(), 40)
    mouseOn(target)
    press()
    WaitSeconds(0.5)
    check("a jump at 40", math.abs(cam:GetZoom() - 40) < 0.5, true)
    prefs.SetOption('reforged_zoom_pop_distance', 500)
    check("an option value of 500 is held to 160", ZP.Distance(), 160)
    prefs.SetOption('reforged_zoom_pop_distance', 80)

    -- just under 40% of the farthest: reset; just over: a jump
    cam:SnapTo(home, nil, max * 0.39)
    WaitSeconds(0.3)
    press()
    WaitSeconds(0.4)
    check("at 39% of the farthest zoom the key resets", ZP.Last.what, 'reset')
    cam:SnapTo(home, nil, max * 0.45)
    WaitSeconds(0.3)
    mouseOn(target)
    press()
    WaitSeconds(0.4)
    check("at 45% of the farthest zoom the key jumps", ZP.Last.what, 'jump')
    cam:Reset()
    LOG("TEST done: " .. failed .. " failed")
end)
