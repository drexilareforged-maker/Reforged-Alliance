-- An engineer leaving its factory (builder fact, 2026-12-12; clean-room F-sim-313, its last line: engineers leave
-- facing their roll-off direction). TEST ONLY, notes only, appended after ui/tests/reforged_q3_kit_sim.lua: the
-- engineer's heading when it is finished and over its first ticks, beside the direction to its roll-off point.
do
    Q3Tests['facing 1 engineer leaving its factory'] = function(T)
        local f = T.spawn('ueb0101', 80, -80)
        WaitTicks(2)
        f:SetBuildRate(400)
        IssueBuildFactory({ f }, 'uel0105', 1)
        local eng = nil
        T.waitFor(function()
            local u = f:GetFocusUnit()
            if u and not u:BeenDestroyed() then eng = u end
            return eng ~= nil
        end, 10)
        if not eng then
            T.note('no engineer started')
            T.clear({ f })
            return
        end
        T.waitFor(function() return eng:BeenDestroyed() or not eng:IsBeingBuilt() end, 20)
        local _, x, y, z = f:CalculateRollOffPoint()
        local p = eng:GetPosition()
        local want = math.atan2(x - p[1], z - p[3])
        local seen = {}
        for i = 1, 12 do
            if eng:BeenDestroyed() then break end
            table.insert(seen, string.format('%.2f', eng:GetHeading()))
            WaitTicks(1)
        end
        T.note(string.format('engineer heading by tick: %s; direction to its roll-off point atan2(dx, dz) %.2f', table.concat(seen, ' '), want))
        T.clear({ eng, f })
    end
end
