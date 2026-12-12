-- Builders stop moving when they start to build (builder fact, 2026-12-12; clean-room F-sim-300). TEST ONLY, appended
-- after ui/tests/reforged_q3_kit_sim.lua. An engineer sent off by its navigator alone (no order) is told to repair a
-- damaged tank in reach: in Reforged it stands while it repairs.
do
    local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

    Q3Tests['armstop 1 stands to build'] = function(T)
        local e = T.spawn('uel0105', 50, 50)
        local tank = T.spawn('uel0201', 52, 50)
        WaitTicks(2)
        tank:SetHealth(tank, tank:GetMaxHealth() * 0.4)
        e:GetNavigator():SetGoal(T.pos(150, 50))
        WaitTicks(10)
        T.check('the engineer moves on its navigator goal', e:IsMoving(), true)
        IssueRepair({ e }, tank)
        T.waitFor(function() return Alive(e) and e:GetFocusUnit() == tank end, 5)
        WaitTicks(5)
        local a = e:GetPosition()
        WaitTicks(20)
        local b = e:GetPosition()
        local moved = VDist2(a[1], a[3], b[1], b[3])
        T.note(string.format('the engineer moved %.2f in 2 s of repairing; tank health %.1f of %.1f', moved,
            tank:GetHealth(), tank:GetMaxHealth()))
        if T.reforged then
            T.check('the engineer stands while it repairs (moved under 0.5)', moved < 0.5, true)
        end
        T.check('the tank is being repaired', tank:GetHealth() > tank:GetMaxHealth() * 0.4, true)
        T.clear({ e, tank })
    end
end
