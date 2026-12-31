-- (ours, 2026-12-30; TODO 304) the first Novax satellite is free: the simulation half (novax304_sim.lua) builds and judges; here only the
-- start, the construction panel's list for a centre whose satellite is out, and the end.
ForkThread(function()
    WaitSeconds(3)
    local done, look, before = false, nil, _G.OnSync
    _G.OnSync = function() if Sync.Novax304Look then look = Sync.Novax304Look end if Sync.Novax304Done then done = Sync.Novax304Done end return before() end
    SimCallback({ Func = 'Novax304', Args = {} }, false)
    local fails = 0
    for i = 1, 3000 do
        if look then
            local u = GetUnitById(look.id)
            SelectUnits({ u }) WaitSeconds(0.5)
            local _, _, build = GetUnitCommandData({ u })
            local n = table.getn(EntityCategoryGetUnitList(build))
            local ok = n == look.want
            if not ok then fails = fails + 1 end
            LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. look.what .. ': the panel offers ' .. n .. ' to build')
            look = nil SelectUnits(nil)
        end
        if done then break end
        WaitSeconds(0.1)
    end
    LOG('TEST done: ' .. (fails + (type(done) == 'table' and done.failed or 100)) .. ' failed')
end)
