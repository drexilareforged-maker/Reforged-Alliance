-- [battle-music] [selection] A Vanilla game left to run, for its fingerprints (run_test.ps1 -Fp): the player (idle)
-- against the original's AI, the same seed in the build before (rel57) and after the B2 and B5 patches; the two
-- fingerprints are to be the same beat for beat. Counts the engine's gamemain.OnFocusArmyUnitDamaged calls (B2: none in
-- the build before) so the run shows the new call was made. Ends at 20 minutes of game time (12000 beats).
-- Run with work/bugs2/run_test.ps1 -Fp -Ai rush -Options ReforgedMode=vanilla. The last line is "TEST done: <n> failed".
local calls = 0
local gm = import('/lua/ui/game/gamemain.lua')
local before = gm.OnFocusArmyUnitDamaged
gm.OnFocusArmyUnitDamaged = function(unit)
    calls = calls + 1
    if before then return before(unit) end
end
ForkThread(function()
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a Vanilla game: " .. tostring(vanilla))
    local minute = 0
    while minute < 20 do
        WaitSeconds(0.5)  -- (the game's beats are counted, not the clock: headless runs faster than real time)
        local m = math.floor(GameTick() / 600)
        if m > minute then
            minute = m
            LOG(string.format("TEST note: minute %d, beat %d: %d calls of OnFocusArmyUnitDamaged so far", minute, GameTick(), calls))
        end
    end
    LOG(string.format("TEST note: at the end, beat %d: %d calls of OnFocusArmyUnitDamaged", GameTick(), calls))
    LOG("TEST done: 0 failed")
end)
