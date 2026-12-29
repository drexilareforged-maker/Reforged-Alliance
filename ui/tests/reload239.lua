-- (ours, 2026-12-29; TODO 240, a wish) is the reload of tier 2 and 3 artillery to be seen? The work bar's value of each, as the interface reads it.
ForkThread(function()
    WaitSeconds(3)
    local got, before = nil, OnSync
    function OnSync() before() if Sync.Reload239 then got = Sync.Reload239 end end
    SimCallback({ Func = 'Reload239', Args = {} }, false)
    for k = 1, 80 do if got then break end WaitSeconds(0.25) end
    local seen, bad = {}, 0
    for t = 1, 60 do
        for _, c in got do
            local u = GetUnitById(c.e)
            local s = seen[c.bp] or { n = 0, last = -1, most = 0 } seen[c.bp] = s
            local p = u and u:GetWorkProgress() or 0
            if p > s.last and p > 0 then s.n = s.n + 1 end
            s.last, s.most = p, math.max(s.most, p)
        end
        if t == 40 then SelectUnits({ GetUnitById(got[1].e) }) WaitSeconds(0.5) moho64ui_CaptureForTests('D:/sc64-build/r106/h/out/panel-w/reload.png') end
        WaitSeconds(0.5)
    end
    for _, c in got do local s = seen[c.bp] local ok = s.n > 5 if not ok then bad = bad + 1 end
        LOG(string.format('TEST %s %s: the bar rose %d times, up to %.2f', ok and 'ok  ' or 'FAIL', c.bp, s.n, s.most)) end
    LOG('TEST done: ' .. bad .. ' failed')
end)
