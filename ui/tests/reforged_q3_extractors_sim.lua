-- An upgrading extractor's output follows energy (builder fact, 2026-12-12; clean-room F-sim-329). TEST ONLY, appended
-- after ui/tests/reforged_q3_kit_sim.lua. A tech 1 extractor upgrades while the army's energy runs short (its upgrade
-- asks about twice the army's energy income): its output, as the engine gives it (the set output x the share of its
-- request granted), stays its start output x the energy fraction; paused, it spends no mass.
do
    local function EnergyFraction(brain)
        local need = brain:GetEconomyRequested('ENERGY') or 0
        if need <= 0 or brain:GetEconomyStored('ENERGY') >= need then return 1 end
        return math.min(1, (brain:GetEconomyIncome('ENERGY') or 0) / need)
    end

    Q3Tests['extractors 1 upgrade output follows energy'] = function(T)
        local brain = ArmyBrains[T.army]
        local mex = T.spawn('ueb1103', 70, 50)
        WaitTicks(3)
        local base = mex:GetProductionPerSecondMass()
        local income = (brain:GetEconomyIncome('ENERGY') or 0) * 10
        local e = __blueprints.ueb1202.Economy
        local rate = math.max(1, 2 * income * e.BuildTime / e.BuildCostEnergy)
        T.note(string.format('start output %.2f mass/s; army energy income %.1f/s; upgrade rate %.1f', base, income, rate))
        brain:TakeResource('ENERGY', brain:GetEconomyStored('ENERGY'))
        mex:SetBuildRate(rate)
        IssueUpgrade({ mex }, 'ueb1202')
        T.check('the upgrade starts', T.waitFor(function() return mex:IsUnitState('Upgrading') end, 5), true)
        WaitTicks(10)
        local got, want, efs, n = 0, 0, 0, 0
        for i = 1, 30 do
            if mex:BeenDestroyed() then break end
            local ef = EnergyFraction(brain)
            got = got + mex:GetProductionPerSecondMass() * mex:GetResourceConsumed()
            want = want + base * ef
            efs = efs + ef
            n = n + 1
            WaitTicks(1)
        end
        if n > 0 then got, want, efs = got / n, want / n, efs / n end
        T.note(string.format('over %d ticks: energy fraction %.2f, output %.3f mass/s (start output x fraction %.3f)', n, efs, got, want))
        if T.reforged then
            T.check('the army\'s energy runs short during the upgrade', efs < 0.95, true)
            T.near('the output follows the energy fraction', got, want, 0.1 * base)
            mex:SetPaused(true)
            WaitTicks(3)
            T.check('paused, it spends no mass on the upgrade', mex:GetConsumptionPerSecondMass(), 0)
            mex:SetPaused(false)
        end
        local shell = not mex:BeenDestroyed() and mex:GetFocusUnit()
        T.clear({ shell, mex })
    end
end
