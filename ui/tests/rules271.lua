-- (ours, 2026-12-29; TODO 271, 217, 266) rules271_sim.lua's four checks, in a Reforged game, a Vanilla one and one with the original's
-- mission mod (a session whose GameMods name it); option Rules271Pics = <file's start>: pictures of the satellite being built.
ForkThread(function()
    WaitSeconds(3)
    local van = import('/moho64ui/reforged/mode.lua').Vanilla() and true or false
    local got, before = nil, _G.OnSync
    _G.OnSync = function() if Sync.Rules271 then got = Sync.Rules271 end return before() end
    SimCallback({ Func = 'Rules271', Args = { what = 'start', van = van } }, false)
    while not got do WaitSeconds(0.1) end
    local pics = SessionGetScenarioInfo().Options.Rules271Pics
    if got.at then  -- (the simulation goes on measuring meanwhile)
        for i, zoom in { 24, 60 } do
            GetCamera('WorldCamera'):SnapTo(got.at, { 0.6, 0.7, 0 }, zoom) WaitSeconds(3)
            if pics then moho64ui_CaptureForTests(pics .. '-' .. zoom .. '.png') WaitSeconds(0.5) end
        end
    end
    while not got.shot do WaitSeconds(0.1) end
    got = nil
    SimCallback({ Func = 'Rules271', Args = { what = 'fall', van = van } }, false)
    while not (got and got.ended) do WaitSeconds(0.2) end
    ExitApplication()
end)
