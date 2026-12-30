-- (ours, 2026-12-30; the review of the AI of rounds 22 to 25) states of a game that no strength game had, on a map without a way by
-- land (SCMP_005), a player against Reforged Advanced: isle109_sim.lua makes and judges them. With the option SurvivalLook (an AI as
-- the player's ally in Survival) only the last one. Game options: GameSpeed adjustable, Victory domination.
ForkThread(function()
    WaitSeconds(3)
    local ended, before = false, _G.OnSync
    _G.OnSync = function() if Sync.Isle109Done then ended = true end return before() end
    local function Sim(what) SimCallback({ Func = 'Isle109', Args = { what = what } }, false) end
    local function Till(tick) while GameTick() < tick do WaitFrames(2) end end
    SetGameSpeed(10)
    Till(300) Sim('walk') Till(600) Sim('look')
    if not SessionGetScenarioInfo().Options.SurvivalLook then
        Sim('restrict') Sim('scout') Till(660) Sim('kill') Till(720) Sim('silo') Till(2400) Sim('fired')
        Sim('wait') Till(2500) Sim('waited') Sim('escort') Till(2600) Sim('escorted')
    end
    Sim('done')
    local t = 0 while not ended and t < 20 do WaitSeconds(0.2) t = t + 0.2 end
    ExitApplication()
end)
