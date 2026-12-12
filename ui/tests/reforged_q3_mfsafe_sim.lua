-- The carriers' auto-deploy callback refuses other armies' units, and its state reaches the owner and allies alone
-- (builder fact, 2026-12-11; clean-room F-sim-377). TEST ONLY, for a game with cheats OFF (with cheats on,
-- OkayToMessWithArmy lets a player command any army, as the original's every callback):
-- work/fact/tools/fact_tests.ps1 -Options 'CheatsEnabled=false' -Test reforged_q3_safe.lua -SimTest
-- reforged_q3_mfsafe_sim.lua. Appended to a scratch copy of SimCallbacks.lua by the test runner; no build has it.
-- TestQ3Safe makes a CZAR for the player, one for its ally (army 2) and one for the enemy (army 3) and names their
-- ids (and the enemy's factory's) in Sync.TestQ3Safe; the interface then sends ReforgedAutoDeploy for the enemy's two,
-- the ally's and its own, and TestQ3SafeCheck checks that only its own changed. Then the enemy's and the ally's are
-- turned on by the simulation itself (as their own players would): the interface checks it was told the ally's and
-- not the enemy's.
do
    local DoCallbackBeforeSafe = DoCallback
    local made = nil
    function DoCallback(name, data, units)
        if name == 'TestQ3Safe' then
            ForkThread(function()
                local cdr = ArmyBrains[1]:GetListOfUnits(categories.COMMAND, false)[1]
                local p = cdr:GetPosition()
                -- (holding fire: the enemy's beam would end the game by killing the player's commander)
                local function Czar(army, dx, dz)
                    local x, z = p[1] + dx, p[3] + dz
                    local u = CreateUnitHPR('uaa0310', army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                    u:SetFireState(1)
                    return u
                end
                local own, ally, enemy = Czar(1, 20, 20), Czar(2, 20, -20), Czar(3, -20, -20)
                WaitTicks(5)
                made = { own = own, ally = ally, enemy = enemy }
                local ef = enemy.ReforgedExternalFactory
                Sync.TestQ3Safe = { own = own:GetEntityId(), ally = ally:GetEntityId(), enemy = enemy:GetEntityId(),
                    enemyf = ef and ef:GetEntityId() or '' }
                LOG('TEST note the CZARs made: own ' .. own:GetEntityId() .. ', ally ' .. ally:GetEntityId() .. ', enemy '
                    .. enemy:GetEntityId())
            end)
        elseif name == 'TestQ3SafeCheck' then
            local failed = 0
            local function check(what, got, want)
                if got == want then
                    LOG('TEST ok   ' .. what)
                else
                    failed = failed + 1
                    LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want))
                end
            end
            check('cheats are off in this game', ScenarioInfo.Options.CheatsEnabled, 'false')
            check("the player's own CZAR: auto-deploy turned on", made and made.own.ReforgedAutoDeploy, true)
            check("the ally's CZAR: left as it was", made and made.ally.ReforgedAutoDeploy, nil)
            check("the enemy's CZAR: left as it was", made and made.enemy.ReforgedAutoDeploy, nil)
            check("the enemy's CZAR: no statistic set", made and made.enemy:GetStat('ReforgedAutoDeploy', -1).Value, -1)
            LOG('TEST sim done: ' .. failed .. ' failed')
            -- their own players turn theirs on
            if made then
                local du = import('/lua/defaultunits.lua')
                du.ReforgedExFacSetAutoDeploy(made.ally, true)
                du.ReforgedExFacSetAutoDeploy(made.enemy, true)
            end
            Sync.TestQ3Safe = 'done'
        else
            return DoCallbackBeforeSafe(name, data, units)
        end
    end
end
