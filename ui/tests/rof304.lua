-- (ours, 2026-12-30; TODO 304) generators beside artillery and its rate of fire: the simulation half (rof304_sim.lua) builds, counts and judges.
ForkThread(function()
    WaitSeconds(3)
    local done, before = nil, _G.OnSync
    _G.OnSync = function() if Sync.Rof304Done then done = Sync.Rof304Done end return before() end
    SimCallback({ Func = 'Rof304', Args = {} }, false)
    for i = 1, 6000 do if done then break end WaitSeconds(0.1) end
    LOG('TEST done: ' .. (done and done.failed or 'not ended,') .. ' failed')
end)
