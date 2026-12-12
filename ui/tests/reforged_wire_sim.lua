-- The engineer's facing out of a factory (builder wireup, 2026-12-12; clean-room Reader R-q5 Q26b (e), F-sim-313). TEST ONLY,
-- appended after ui/tests/reforged_q3_kit_sim.lua. A land factory that finishes an engineer turns it to the roll-off spin with
-- Unit:SetRotation just before the unit is let go (a spin of 0 too); a tank is not turned. The check puts a spy on the
-- finished unit's SetRotation and compares what it was given with the spin the factory works out for its rally point.
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

-- the player's storage kept full while a check runs
local rich = 0
local function Rich(T, on)
    rich = rich + 1
    if not on then return end
    local mine = rich
    local brain = ArmyBrains[T.army]
    brain:GiveStorage('ENERGY', 20000)
    brain:GiveStorage('MASS', 5000)
    ForkThread(function()
        while rich == mine do
            brain:GiveResource('ENERGY', 20000)
            brain:GiveResource('MASS', 5000)
            WaitTicks(1)
        end
    end)
end

-- a land factory at (dx, 30) with the rally point dz beyond it makes one unit; returns what the spy saw
local function Make(T, dx, dz, bp, out)
    local f = T.spawn('ueb0101', dx, 30)
    WaitTicks(2)
    IssueClearFactoryCommands({ f })
    IssueFactoryRallyPoint({ f }, T.pos(dx, 30 + dz))
    IssueBuildFactory({ f }, bp, 1)
    out.f = f
    out.calls = 0
    for i = 1, 900 do
        if not Alive(f) then break end
        local u = f.UnitBeingBuilt
        if Alive(u) and u ~= out.u then
            out.u = u
            local before = u.SetRotation
            u.SetRotation = function(self, degrees)
                out.calls = out.calls + 1
                out.given = degrees
                return before(self, degrees)
            end
        end
        if out.u and Alive(out.u) and not out.u:IsBeingBuilt() and not out.spin then
            out.spin = f:CalculateRollOffPoint()
        end
        if out.spin ~= nil then
            WaitTicks(20)
            break
        end
        WaitTicks(1)
    end
end

Q3Tests['wire 1 engineer facing'] = function(T)
    Rich(T, true)
    local a, b, c = {}, {}, {}
    local done = 0
    ForkThread(function() Make(T, -40, 40, 'uel0105', a) done = done + 1 end)
    ForkThread(function() Make(T, 0, -40, 'uel0105', b) done = done + 1 end)
    ForkThread(function() Make(T, 40, 40, 'uel0201', c) done = done + 1 end)
    T.waitFor(function() return done >= 3 end, 150)
    T.note(string.format('spins: engineer A %s given %s, engineer B %s given %s, tank %s given %s', tostring(a.spin), tostring(a.given),
        tostring(b.spin), tostring(b.given), tostring(c.spin), tostring(c.given)))
    T.check('both factories finished an engineer', a.spin ~= nil and b.spin ~= nil, true)
    if T.reforged then
        T.check('engineer A was turned once', a.calls, 1)
        T.check('engineer A was turned to the roll-off spin', a.given, a.spin)
        T.check('engineer B was turned once', b.calls, 1)
        T.check('engineer B was turned to the roll-off spin', b.given, b.spin)
        T.check('the tank was not turned', c.calls, 0)
    else
        T.check('Vanilla: the engineer is not turned', a.calls, 0)
        T.check('Vanilla: the tank is not turned', c.calls, 0)
    end
    T.clear({ a.u, b.u, c.u, a.f, b.f, c.f })
    Rich(T, false)
end
