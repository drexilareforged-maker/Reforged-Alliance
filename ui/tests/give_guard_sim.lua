

-- (TEST ONLY: work/ui3/checks/run_test_ui3.ps1 -SimTest give_guard_sim.lua joins this to a scratch copy of the fixes'
-- SimCallbacks.lua; no build has it.) [ui3] 2026-12-11, Q3-ui3: a changed interface's give, as it would reach the
-- simulation. TestAsSent { Name, Data, Take = { army, count, all } } runs the callback Name with Data and the units sent
-- with it (the sender's selection) plus `count` units of army `Take.army` that are not commanders, unless `all` (what a changed
-- interface could put in the list), through the whole DoCallback (the checks included), under this sender's command
-- source; then tells the interface in Sync.UI3Give what moved: each army's mass stored before and after, and for each
-- unit of the list its army before and whether it is still that army's.
do
    local DoCallbackBeforeAsSent = DoCallback
    function DoCallback(name, data, units)
        if name == 'TestAsSent' then
            local list = {}
            for _, u in units or {} do table.insert(list, u) end
            local take = data.Take
            if take then
                local brain = GetArmyBrain(take.army)
                local n = 0
                local cat = take.all and categories.MOBILE or (categories.MOBILE - categories.COMMAND)
                for _, u in brain:GetListOfUnits(cat, false) or {} do
                    if n >= (take.count or 1) then break end
                    if not u.Dead then
                        table.insert(list, u)
                        n = n + 1
                    end
                end
            end
            local before, armies = {}, {}
            for i, brain in ArmyBrains do before[i] = brain:GetEconomyStored('MASS') end
            for i, u in list do armies[i] = u:GetArmy() end
            DoCallback(data.Name, data.Data, list)
            local after, report = {}, { name = data.Name, units = {} }
            for i, brain in ArmyBrains do after[i] = brain:GetEconomyStored('MASS') end
            for i, u in list do
                table.insert(report.units, { was = armies[i], kept = not u:BeenDestroyed() and not u.Dead and u:GetArmy() == armies[i] })
            end
            report.before, report.after = before, after
            Sync.UI3Give = Sync.UI3Give or {}
            table.insert(Sync.UI3Give, report)
            return
        end
        return DoCallbackBeforeAsSent(name, data, units)
    end
end
