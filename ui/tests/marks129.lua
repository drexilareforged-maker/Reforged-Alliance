-- (ours, 2026-12-26; TODO 129) runs marks129_sim.lua
ForkThread(function()
    WaitSeconds(4)
    local done, before = false, _G.OnSync
    _G.OnSync = function() if Sync.Marks129 then done = true end return before() end
    SimCallback({ Func = 'Marks129', Args = { a = GetFocusArmy(), b = 3 } }, false)
    for k = 1, 240 do if done then break end WaitSeconds(0.25) end
    ExitApplication()
end)
