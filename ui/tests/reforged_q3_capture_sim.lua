-- Capturing and unfinished units (builder fact, 2026-12-12; clean-room F-sim-303, clarifications R-q4 Q17 b). TEST
-- ONLY, appended after ui/tests/reforged_q3_kit_sim.lua. An enemy factory with a half-built tank on its pad takes as
-- long to capture as an empty one in Reforged (the unfinished tank adds nothing); in Vanilla the tank's time is added.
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

    -- ticks from the order until the target changes sides (nil when it did not in 30 s)
    local function CaptureTicks(T, target, dx, dz)
        local e = T.spawn('uel0105', dx + 5, dz)
        e:SetBuildRate(100)
        WaitTicks(2)
        local t0 = GetGameTick()
        IssueCapture({ e }, target)
        local ok = T.waitFor(function() return target:BeenDestroyed() end, 30)
        local t = ok and GetGameTick() - t0 or nil
        T.clear({ e })
        return t
    end

    local function ClearAround(T, dx, dz)
        local p = T.pos(dx, dz)
        for _, a in { T.army, T.enemy } do
            for _, u in ArmyBrains[a]:GetUnitsAroundPoint(categories.ALLUNITS - categories.COMMAND, p, 12, 'Ally') or {} do
                if u:GetArmy() == a and not u:BeenDestroyed() then u:Destroy() end
            end
        end
    end

    Q3Tests['capture 1 unfinished adds nothing'] = function(T)
        Feed(T.army, 900)
        Feed(T.enemy, 900)
        local empty = T.spawn('ueb0101', 40, 60, T.enemy)
        local busy = T.spawn('ueb0101', 60, 40, T.enemy)
        busy:SetBuildRate(100)
        IssueBuildFactory({ busy }, 'uel0201', 1)
        local tank = nil
        T.waitFor(function()
            local b = busy.UnitBeingBuilt
            if Alive(b) and b:GetFractionComplete() >= 0.5 then
                tank = b
                busy:SetPaused(true)
                return true
            end
            return false
        end, 30)
        T.check('the enemy factory has a tank half built on its pad', tank ~= nil and tank:GetFractionComplete() < 1, true)
        local t1 = CaptureTicks(T, empty, 40, 60)
        local t2 = CaptureTicks(T, busy, 60, 40)
        local bpT = tank and tank:GetBlueprint().Economy.BuildTime or 0
        T.note(string.format('capture ticks: empty factory %s, factory with a half-built tank %s (the tank alone would add %d)',
            tostring(t1), tostring(t2), math.max(1, math.floor(bpT / 100 / 2 * 10))))
        T.check('the empty factory is captured', t1 ~= nil, true)
        T.check('the busy factory is captured', t2 ~= nil, true)
        if t1 and t2 then
            if T.reforged then
                T.check('the unfinished tank adds no capture time (within 2 ticks)', math.abs(t2 - t1) <= 2, true)
            else
                T.check('Vanilla: the unfinished tank adds its capture time', t2 - t1 >= 5, true)
            end
        end
        ClearAround(T, 40, 60)
        ClearAround(T, 60, 40)
    end
end
