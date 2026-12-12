-- Silos: a missile build takes a gained or lost adjacency bonus at once (builder fact, 2026-12-11; clean-room F-sim-327,
-- its silo part). TEST ONLY, appended after ui/tests/reforged_q3_kit_sim.lua.
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
local function Building(u) return Alive(u) and u:IsUnitState('SiloBuildingAmmo') end

-- the army's energy and mass storage filled every tick while `feed.on`
local function Feed(T)
    local brain = ArmyBrains[T.army]
    brain:GiveStorage('ENERGY', 1000000)
    brain:GiveStorage('MASS', 100000)
    local feed = { on = true }
    ForkThread(function()
        while feed.on do
            brain:GiveResource('ENERGY', 5000)
            brain:GiveResource('MASS', 500)
            WaitTicks(1)
        end
    end)
    return feed, brain
end

-- the army's energy request a tick, read a few ticks after the build runs again
local function Request(brain, silo)
    WaitTicks(1)
    for i = 1, 30 do
        if Building(silo) then break end
        WaitTicks(1)
    end
    WaitTicks(3)
    return brain:GetEconomyRequested('ENERGY'), brain:GetEconomyRequested('MASS')
end

Q3Tests['silos 1 a strategic missile build takes the bonus at once, auto mode kept'] = function(T)
    local feed, brain = Feed(T)
    local sml = T.spawn('ueb2305', -20, 44)
    WaitTicks(2)
    sml:SetAutoMode(true)
    T.waitFor(function() return Building(sml) and (sml:GetWorkProgress() or 0) > 0.02 end, 20)
    T.check('the launcher builds a strategic missile in auto mode', Building(sml), true)
    local e0, m0 = Request(brain, sml)
    local p0 = sml:GetWorkProgress() or 0
    T.note(string.format('before: energy %.2f, mass %.3f a tick, progress %.4f', e0, m0, p0))
    -- a tech 3 generator finished beside it
    local pg = T.spawn('ueb1301', -13, 44)
    local e1, m1 = Request(brain, sml)
    local p1 = sml:GetWorkProgress() or 0
    T.note(string.format('a generator beside it: energy %.2f, mass %.3f a tick, progress %.4f', e1, m1, p1))
    if T.reforged then
        T.check('gained: the energy a tick falls at once', e1 < e0 * 0.999, true)
        T.check('gained: it still builds', Building(sml), true)
        T.check('gained: its progress is kept', p1 >= p0 - 0.002, true)
        T.check('gained: auto mode is kept', sml.ReforgedAutoMode, true)
    else
        T.near('Vanilla: the energy a tick stays until the next missile', e1, e0, e0 * 0.001)
    end
    -- the generator lost (removed: its death blast would hit the launcher)
    pg:Destroy()
    local e2, m2 = Request(brain, sml)
    local p2 = sml:GetWorkProgress() or 0
    T.note(string.format('the generator lost: energy %.2f, mass %.3f a tick, progress %.4f', e2, m2, p2))
    if T.reforged then
        T.near('lost: the energy a tick is back at once', e2, e0, e0 * 0.001)
        T.check('lost: it still builds a strategic missile', Building(sml) and sml.ReforgedSiloWork and sml.ReforgedSiloWork.nuke, true)
        T.check('lost: its progress is kept', p2 >= p1 - 0.002, true)
        T.check('lost: auto mode is kept', sml.ReforgedAutoMode, true)
    end
    feed.on = false
    T.clear({ sml, pg })
end

Q3Tests['silos 2 a tactical missile build takes the bonus at once and is finished'] = function(T)
    local feed, brain = Feed(T)
    local tml = T.spawn('ueb2108', 10, 44)
    WaitTicks(2)
    tml:StopSiloBuild()
    WaitTicks(1)
    IssueSiloBuildTactical({ tml })
    T.waitFor(function() return Building(tml) and (tml:GetWorkProgress() or 0) > 0.3 end, 20)
    local e0 = Request(brain, tml)
    local p0 = tml:GetWorkProgress() or 0
    T.note(string.format('before: energy %.3f a tick, progress %.4f', e0, p0))
    local pg = T.spawn('ueb1101', 12, 44)
    local e1 = Request(brain, tml)
    local p1 = tml:GetWorkProgress() or 0
    T.note(string.format('a generator beside it: energy %.3f a tick, progress %.4f', e1, p1))
    if T.reforged then
        T.check('gained: the energy a tick falls at once', e1 < e0 * 0.999, true)
        T.check('gained: its progress is kept', p1 >= p0 - 0.01, true)
        T.check('gained: auto mode stays off', tml.ReforgedAutoMode == true, false)
    else
        T.near('Vanilla: the energy a tick stays until the next missile', e1, e0, e0 * 0.001)
    end
    T.waitFor(function() return tml:GetTacticalSiloAmmoCount() >= 1 end, 30)
    T.check('the missile is finished and stored as a tactical one', tml:GetTacticalSiloAmmoCount(), 1)
    WaitTicks(5)
    T.check('no second missile follows (one was ordered)', Building(tml), false)
    feed.on = false
    T.clear({ tml, pg })
end

Q3Tests['silos 3 nearly done or not building: nothing restarts'] = function(T)
    local feed, brain = Feed(T)
    local tml = T.spawn('ueb2108', 10, 44)
    WaitTicks(2)
    tml:StopSiloBuild()
    WaitTicks(1)
    -- a bonus while it builds nothing
    local pg = T.spawn('ueb1101', 12, 44)
    WaitTicks(3)
    T.check('a bonus with no missile in work starts none', Building(tml), false)
    IssueSiloBuildTactical({ tml })
    T.waitFor(function() return Building(tml) and (tml:GetWorkProgress() or 0) >= 0.993 end, 40)
    local p0 = tml:GetWorkProgress() or 0
    local before = tml.ReforgedSiloWork
    pg:Destroy()
    local same = tml.ReforgedSiloWork == before and Building(tml)
    if T.reforged then
        T.check(string.format('at %.3f done a lost bonus does not restart it', p0), same, true)
    end
    T.waitFor(function() return tml:GetTacticalSiloAmmoCount() >= 1 end, 5)
    T.check('the missile is finished', tml:GetTacticalSiloAmmoCount(), 1)
    feed.on = false
    T.clear({ tml, pg })
end
