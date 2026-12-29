-- (ours, 2026-12-29; TODO 239) three reports of one player, in a Reforged and in a Vanilla game: the Seraphim commander's aura beside a
-- Hive, tier 3 power generators beside artillery, the Novax centre's satellite (also from the create-unit window's own command).
-- units239_sim.lua does the work and judges. The option Only239 = aura, arty or novax runs one part.
ForkThread(function()
    WaitSeconds(4)
    local o = SessionGetScenarioInfo().Options or {}
    local at, ended, before = nil, false, _G.OnSync
    _G.OnSync = function() if Sync.Units239 then at = Sync.Units239 end if Sync.Units239Done then ended = true end return before() end
    local function Sim(what) SimCallback({ Func = 'Units239', Args = { what = what, only = o.Only239 or 'all' } }, false) end
    Sim('make') while not at do WaitSeconds(0.1) end
    if at.novax then
        -- the command of the create-unit window (Alt+F2), at the cursor
        GetCamera('WorldCamera'):SnapTo(at.novax, nil, 60) WaitSeconds(0.6)
        local s = import('/lua/ui/game/worldview.lua').viewLeft:Project(at.novax)
        moho64ui_MouseMove(s.x, s.y) WaitSeconds(0.3)
        ConExecute('CreateUnit xeb2402 0') WaitSeconds(0.5)
    end
    Sim('watch')
    ConExecute('WLD_GameSpeed 10')
    while not ended do WaitSeconds(0.5) end
end)
