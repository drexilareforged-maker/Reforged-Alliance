-- (ours, 2026-12-26; TODO 123 and 86) the option Show Frame Rate: off at first, the number at the top once on (pictures); 30 in the list of Frame Rate
ForkThread(function()
    WaitSeconds(4)
    local bad = 0
    local function check(what, ok, more) if not ok then bad = bad + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. (more and (': ' .. more) or '')) end
    local item, rate
    for _, tab in import('/lua/options/options.lua').options do for _, i in tab.items or {} do
        if i.key == 'remaster_fps_counter' then item = i end
        if i.key == 'remaster_frame_rate' then rate = i end
    end end
    check('the option is there, off at first', item and item.default == 0)
    local keys = {} for _, s in rate and rate.custom.states or {} do keys[s.key] = true end
    check('Frame Rate offers 30 and 45', keys[30] and keys[45])
    local dir = 'D:/sc64-build/round95/pics/'
    moho64ui_CaptureForTests(dir .. 'fps-off.png') WaitSeconds(0.5)
    item.set(item.key, 1, false) WaitSeconds(2)
    moho64ui_CaptureForTests(dir .. 'fps-on.png') WaitSeconds(0.5)
    rate.set(rate.key, 30, false) WaitSeconds(3)
    moho64ui_CaptureForTests(dir .. 'fps-30.png') WaitSeconds(0.5)
    item.set(item.key, 0, false) WaitSeconds(1)
    moho64ui_CaptureForTests(dir .. 'fps-off2.png') WaitSeconds(0.5)
    LOG('TEST done: ' .. bad .. ' failed') ExitApplication()
end)
