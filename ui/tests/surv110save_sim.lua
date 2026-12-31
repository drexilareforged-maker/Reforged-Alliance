-- (for surv110save.lua) a commander nobody can hurt, and tanks each minute so that waves die. TEST ONLY.
Callbacks.TestSurv110Save = function()
    ArmyBrains[1]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
    ForkThread(function()
        local S = import('/moho64ui/reforged/rsurv_mode.lua').State
        while not IsGameOver() do
            WaitTicks(300)
            for _, u in S.units do if u.ReforgedWave and not u.Dead and GetGameTick() - (u.SvBorn or 0) > 700 then u:Kill() end end
        end
    end)
end
