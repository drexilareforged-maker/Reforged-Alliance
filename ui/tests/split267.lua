-- (ours, 2026-12-29; TODO 267) The split screen and the follow camera at odd Interface Scales: the views reach the window's own last
-- column and row, and the reclaim labels follow the world view made anew without an error (the log is to have no "reclaimlabels").
-- Options: P267 the pictures' path and first part, S267 the scales ("1.5,1.75"). At 2560x1440 (run.sh ... -Size 2560x1440).
ForkThread(function()
    local failed = 0
    local function check(what, ok, more)
        if ok then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": " .. tostring(more)) end
    end
    WaitSeconds(4)
    local o = SessionGetScenarioInfo().Options
    local cdr = GetArmyAvatars()[1]
    local pos = cdr:GetPosition()
    local labels = import('/moho64ui/reforged/reclaimlabels.lua')
    local wv = import('/lua/ui/game/worldview.lua')
    local split = import('/lua/ui/game/borders.lua').SplitMapGroup
    local function picture(tag, s)
        if o.P267 then moho64ui_CaptureForTests(string.format('%s_%s_%s.png', o.P267, tag, s)) WaitSeconds(0.8) end
        for i, v in moho64ui_Views() do LOG(string.format('TEST note: %s %s view %d %s x %s w %s y %s h %s', s, tag, i, tostring(v.kind), v.x, v.width, v.y, v.height)) end
    end
    for s in string.gfind(o.S267 or '1.5,1.75', '[^,]+') do
        moho64ui_SetInterfaceScale(tonumber(s)) WaitSeconds(1.5)
        GetCamera('WorldCamera'):SnapTo(pos, { 3.14159, 1.2, 0 }, 90) WaitSeconds(0.5)
        SelectUnits({ cdr }) WaitSeconds(0.3)
        ConExecute('remaster_follow_cam on') WaitSeconds(1)
        picture('follow', s)
        ConExecute('remaster_follow_cam off') WaitSeconds(0.3)
        -- the labels on (always) while the view is taken away, and off
        for _, on in { true, false } do
            if on then labels.ToggleAlways() WaitSeconds(0.6) check(s .. ' labels shown before', labels.Showing(), 'not showing') end
            local before = wv.viewLeft
            split(true) WaitSeconds(1.2)
            check(s .. ' the split screen makes the view anew', wv.viewLeft ~= before, 'the same view')
            check(s .. ' labels as they were' .. (on and ' (on)' or ' (off)'), labels.Showing() == on, labels.Showing())
            if not on then picture('split', s) end
            split(false) WaitSeconds(1.2)
            check(s .. ' and after it' .. (on and ' (on)' or ' (off)'), labels.Showing() == on, labels.Showing())
            if on then labels.ToggleAlways() WaitSeconds(0.4) end
        end
    end
    LOG('TEST done: ' .. failed .. ' failed')
end)
