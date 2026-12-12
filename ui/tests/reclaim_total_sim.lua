-- (TEST ONLY: work/ui3/checks/run_test_ui3.ps1 -SimTest reclaim_total_sim.lua joins this to a scratch copy of the fixes'
-- SimCallbacks.lua; no build has it.) [ui3] 2026-12-11, Q3-ui3: what the unit panel's reclaimed-totals test has the armies do
-- (cheats on). UI3ReclaimTotal { army, x, z, key }: an engineer of the army at (x, z) and, a few metres off, a tank that is
-- killed at once (its wreck); the engineer reclaims the wreck. When it is gone Sync.UI3Rec[key] = { id = the engineer's entity
-- id as text, army = the mass the army's own reclaim figure rose by, mine = the mass the unit's own total reached, minE,
-- armyE likewise for energy }, or { none = true } when no wreck appeared.
do
    local DoCallbackBeforeRecTest = DoCallback
    function DoCallback(name, data, units)
        if name == 'UI3ReclaimTotal' and CheatsEnabled() and type(data) == 'table' then
            ForkThread(function()
                local y = GetTerrainHeight(data.x, data.z)
                local eng = CreateUnitHPR('uel0105', data.army, data.x, y, data.z, 0, 0, 0)
                local tank = CreateUnitHPR('uel0201', data.army, data.x + 6, GetTerrainHeight(data.x + 6, data.z), data.z, 0, 0, 0)
                if not eng or not tank then Sync.UI3Rec = Sync.UI3Rec or {} Sync.UI3Rec[data.key] = { none = true } return end
                WaitTicks(5)
                tank:Kill(tank, 'Normal', 0)
                local prop = nil
                for i = 1, 40 do
                    WaitTicks(5)
                    local there = GetReclaimablesInRect(Rect(data.x, data.z - 6, data.x + 12, data.z + 6))
                    for _, p in there or {} do
                        if p.MassReclaim and p.MassReclaim > 0 then prop = p break end
                    end
                    if prop then break end
                end
                Sync.UI3Rec = Sync.UI3Rec or {}
                if not prop then Sync.UI3Rec[data.key] = { none = true } return end
                local brain = eng:GetAIBrain()
                local function Stat(n) return brain:GetArmyStat(n, 0.0).Value end
                local m0, e0 = Stat('Economy_Reclaimed_Mass'), Stat('Economy_Reclaimed_Energy')
                IssueReclaim({ eng }, prop)
                -- (an allied army is an AI: it gives its engineers orders of its own, which push the reclaim out; so
                -- the reclaim is given again each second until the prop is gone)
                for i = 1, 200 do
                    WaitTicks(10)
                    if prop:BeenDestroyed() then break end
                    local first = eng:GetCommandQueue()[1]
                    if not first or not string.find(string.lower(tostring(first.type or first.commandType or '')), 'reclaim', 1, true) then
                        IssueClearCommands({ eng })
                        IssueReclaim({ eng }, prop)
                    end
                end
                WaitTicks(20)
                Sync.UI3Rec = Sync.UI3Rec or {}   -- (the beat's Sync is a new table by now)
                Sync.UI3Rec[data.key] = { id = tostring(eng:GetEntityId()), army = Stat('Economy_Reclaimed_Mass') - m0,
                    mine = eng.ReforgedReclaimedMass or 0, armyE = Stat('Economy_Reclaimed_Energy') - e0,
                    mineE = eng.ReforgedReclaimedEnergy or 0, done = prop:BeenDestroyed() }
            end)
            return
        end
        return DoCallbackBeforeRecTest(name, data, units)
    end
end
