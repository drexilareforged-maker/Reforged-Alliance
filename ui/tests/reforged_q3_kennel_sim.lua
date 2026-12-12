-- The UEF engineering station and its drone (builder fact, 2026-12-12; clean-room F-sim-310, 311). TEST ONLY, appended
-- after ui/tests/reforged_q3_kit_sim.lua. Three engineers assisting the drone take its job (a repair) (Reforged); a
-- killed drone leaves no wreck and the station makes a new one; a captured station's drone goes with it.
do
    local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
    local function Feed(army, ticks)
        local brain = ArmyBrains[army]
        brain:GiveStorage('ENERGY', 50000)
        brain:GiveStorage('MASS', 10000)
        ForkThread(function()
            for i = 1, ticks do
                brain:GiveResource('ENERGY', 50000)
                brain:GiveResource('MASS', 10000)
                WaitTicks(1)
            end
        end)
    end
    local function Drone(st) return st.PodData and st.PodData.PodOne and st.PodData.PodOne.PodHandle end

    Q3Tests['kennel 1 drone and its helpers'] = function(T)
        Feed(T.army, 1200)
        Feed(T.enemy, 1200)
        local st = T.spawn('xeb0104', -50, 20)
        T.waitFor(function() return Alive(Drone(st)) end, 5)
        local drone = Drone(st)
        T.check('the station has its drone', Alive(drone), true)
        if not Alive(drone) then T.clear({ st }) return end
        local engs = {}
        for i = 1, 3 do table.insert(engs, T.spawn('uel0105', -56 + 3 * i, 26)) end
        IssueGuard(engs, drone)
        WaitTicks(10)
        local tank = T.spawn('uel0201', -44, 30)
        WaitTicks(2)
        tank:SetHealth(tank, tank:GetMaxHealth() * 0.2)
        IssueRepair({ drone }, tank)
        local started = T.waitFor(function() return Alive(drone) and drone:GetFocusUnit() == tank end, 20)
        T.check('the drone starts repairing a tank', started, true)
        local n = 0
        if started then
            T.waitFor(function()
                n = 0
                for _, e in engs do if Alive(e) and e:GetFocusUnit() == tank then n = n + 1 end end
                return n == 3 or tank:GetHealth() >= tank:GetMaxHealth()
            end, 10)
        end
        T.note('engineers assisting the drone that repair its tank: ' .. n .. ' of 3')
        if T.reforged then T.check('all three assisting engineers take the job of the drone', n, 3) end
        T.clear(engs)
        T.clear({ tank })
        -- a killed drone: no wreck, and the station makes a new one
        local dp = drone:GetPosition()
        drone:Kill()
        WaitTicks(5)
        local wrecks = 0
        for _, e in GetReclaimablesInRect(dp[1] - 6, dp[3] - 6, dp[1] + 6, dp[3] + 6) or {} do
            if IsProp(e) and not e:BeenDestroyed() and e.AssociatedBP and string.lower(e.AssociatedBP) == 'xea3204' then wrecks = wrecks + 1 end
        end
        T.check('the killed drone leaves no wreck', wrecks, 0)
        local again = T.waitFor(function() local d = Drone(st) return Alive(d) and d ~= drone end, 60)
        T.check('the station makes a new drone', again, true)
        -- the station captured: its drone goes with it
        local c = T.spawn('uel0105', -45, 20, T.enemy)
        c:SetBuildRate(100)
        IssueCapture({ c }, st)
        T.waitFor(function() return st:BeenDestroyed() end, 30)
        WaitTicks(5)
        local theirs = ArmyBrains[T.enemy]:GetUnitsAroundPoint(categories.xeb0104, T.pos(-50, 20), 4, 'Ally') or {}
        local st2 = theirs[1]
        local d2 = st2 and Drone(st2)
        T.note('the captured station: ' .. tostring(st2 ~= nil) .. ', its drone army: ' .. tostring(Alive(d2) and d2:GetArmy()))
        if T.reforged then
            T.check('the captured station has a drone of the army of the captor', Alive(d2) and d2:GetArmy() == T.enemy, true)
        end
        T.clear({ c, st2, d2, st, Drone(st) })
    end
end
