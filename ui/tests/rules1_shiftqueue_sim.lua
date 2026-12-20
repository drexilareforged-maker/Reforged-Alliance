-- [rules1] (2026-12-19) TEST ONLY, the sim side of ui/tests/rules1_shiftqueue_ui.lua (added to a scratch copy of the fixes by
-- the test runner; no build has it; cheats only). Callbacks: R1Rich { army, ticks } fills the army's storage and keeps its
-- stores full for `ticks` beats; R1Rate { ids = {entity ids}, rate, ticks } sets those units' build rate every 4 beats
-- (a commander's enhancement buff sets it back now and then); R1Probe { ids } logs each unit's orders and what it can build.
do
    local DoCallbackBeforeR1 = DoCallback
    local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
    function DoCallback(name, data, units)
        if name == 'R1Rich' and CheatsEnabled() then
            local brain = ArmyBrains[data.army or 1]
            brain:GiveStorage('ENERGY', 900000)
            brain:GiveStorage('MASS', 300000)
            ForkThread(function()
                for i = 1, data.ticks or 6000 do
                    brain:GiveResource('ENERGY', 900000)
                    brain:GiveResource('MASS', 300000)
                    WaitTicks(2)
                end
            end)
            return
        elseif name == 'R1Rate' and CheatsEnabled() then
            local list = {}
            for _, id in data.ids or {} do
                local u = GetEntityById(id)
                if Alive(u) then table.insert(list, u) end
            end
            ForkThread(function()
                for i = 1, data.ticks or 3000 do
                    for _, u in list do if Alive(u) then u:SetBuildRate(data.rate or 500) end end
                    WaitTicks(4)
                end
            end)
            return
        end
        return DoCallbackBeforeR1(name, data, units)
    end
end
