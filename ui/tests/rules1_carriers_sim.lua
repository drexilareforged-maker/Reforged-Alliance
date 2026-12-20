-- Carriers build every aircraft they can hold (builder rules1, 2026-12-19; players' 15.12 #26). TEST ONLY, appended
-- after ui/tests/reforged_q3_kit_sim.lua. The Aeon, Cybran and Seraphim carriers built only fighters, scouts, gunships
-- and the tech 2 torpedo bomber; in a Reforged game the T1 bombers, the tech 2 bombers and the strategic bombers join
-- them (the UEF Atlantis builds every aircraft already). What a carrier builds it must be able to hold: each one built
-- here is told to dock on its carrier and has to hang in its hangar. Vanilla keeps the original's lists.
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
local function Feed(T)
    local brain = ArmyBrains[T.army]
    brain:GiveStorage('ENERGY', 1000000)
    brain:GiveStorage('MASS', 100000)
    local feed = { on = true }
    ForkThread(function()
        while feed.on do
            brain:GiveResource('ENERGY', 20000)
            brain:GiveResource('MASS', 2000)
            WaitTicks(1)
        end
    end)
    return feed
end
local function Builder(T, car)
    local exf = T.reforged and import('/lua/defaultunits.lua').ReforgedExFacOf
    if exf and exf(car) then return exf(car) end
    return car
end
-- (per faction: the carrier, then the aircraft: T1 bomber, T2 bombers, T3 bomber, and the ones it built before)
local Lists = {
    { 'uas0303', t1 = { 'uaa0103' }, t2 = { 'uaa0204' }, t3 = { 'uaa0304' }, old = { 'uaa0101', 'uaa0102', 'uaa0203', 'uaa0302', 'uaa0303' } },
    { 'urs0303', t1 = { 'ura0103' }, t2 = { 'ura0204', 'dra0202' }, t3 = { 'ura0304' }, old = { 'ura0101', 'ura0102', 'ura0203', 'ura0302', 'ura0303', 'xra0105', 'xra0305' } },
    { 'xss0303', t1 = { 'xsa0103' }, t2 = { 'xsa0204', 'xsa0202', 'xsa0203' }, t3 = { 'xsa0304' }, old = { 'xsa0101', 'xsa0102', 'xsa0302', 'xsa0303' } },
}
Q3Tests['rc 0 safe'] = function(T)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
    T.feed = Feed(T)
end
Q3Tests['rc 1 build lists'] = function(T)
    for _, c in ipairs(Lists) do
        local car = T.spawn(c[1], 0, 80)
        WaitTicks(5)
        local b = Builder(T, car)
        for _, id in ipairs(c.old) do
            if T.reforged then T.check(c[1] .. ' still builds ' .. id, b:CanBuild(id) and true or false, true)
            else T.note(c[1] .. ' builds ' .. id .. ' (Vanilla, written down): ' .. tostring(b:CanBuild(id) and true or false)) end
        end
        for tier, list in { t1 = c.t1, t2 = c.t2, t3 = c.t3 } do
            for _, id in ipairs(list) do
                -- (the T2 torpedo bomber the original's list had; every other bomber is new in Reforged)
                if T.reforged or tier ~= 't2' then
                    T.check(c[1] .. ' ' .. tier .. ' bomber ' .. id .. (T.reforged and ' (Reforged: builds it)' or ' (Vanilla: not in the original\'s list)'),
                        b:CanBuild(id) and true or false, T.reforged and true or false)
                else
                    T.note(c[1] .. ' tier 2 bomber ' .. id .. ' (Vanilla, written down): ' .. tostring(b:CanBuild(id) and true or false))
                end
            end
        end
        T.clear({ car })
    end
    local atl = T.spawn('ues0401', 0, 80)
    WaitTicks(5)
    local b = Builder(T, atl)
    for _, id in ipairs({ 'uea0103', 'uea0204', 'dea0202', 'uea0304', 'uea0203', 'uea0305', 'uea0303', 'uea0102' }) do
        T.check('the Atlantis builds ' .. id, b:CanBuild(id) and true or false, true)
    end
    T.clear({ atl })
end
-- a carrier builds a bomber and holds it
Q3Tests['rc 2 build and dock'] = function(T)
    local cases = { { 'uas0303', 'uaa0103' }, { 'uas0303', 'uaa0304' }, { 'urs0303', 'ura0103' }, { 'urs0303', 'ura0304' },
                    { 'xss0303', 'xsa0103' }, { 'xss0303', 'xsa0304' }, { 'xss0303', 'xsa0202' }, { 'ues0401', 'uea0304' } }
    for _, cs in ipairs(cases) do
        local car = T.spawn(cs[1], 0, 80)
        WaitTicks(5)
        car:SetCanTakeDamage(false)
        local f = Builder(T, car)
        if not T.reforged and not f:CanBuild(cs[2]) then
            T.note(cs[1] .. ' cannot build ' .. cs[2] .. ' in Vanilla (the original)')
        else
            f:SetBuildRate(2000)
            IssueBuildFactory({ f }, cs[2], 1)
            local u
            T.waitFor(function()
                local b = f.UnitBeingBuilt
                if Alive(b) then u = b end
                return u ~= nil
            end, 15)
            T.check(cs[1] .. ' starts the ' .. cs[2], u ~= nil, true)
            if u then
                local done = T.waitFor(function() return Alive(u) and u:GetFractionComplete() >= 1 and not u:IsBeingBuilt() end, 120)
                T.check(cs[1] .. ': the ' .. cs[2] .. ' is finished', done, true)
                if done then
                    WaitSeconds(6)
                    local function InHold()
                        for _, o in car:GetCargo() or {} do if o == u then return true end end
                        return false
                    end
                    local alreadyIn = InHold()
                    if not alreadyIn then
                        IssueClearCommands({ u })
                        local ok, err = pcall(IssueTransportLoad, { u }, car)
                        if not ok then T.note(cs[2] .. ': IssueTransportLoad: ' .. tostring(err)) end
                    end
                    local held = T.waitFor(InHold, 90)
                    if alreadyIn then T.note(cs[1] .. ': the ' .. cs[2] .. ' went into the hangar by itself when it was finished') end
                    T.note(string.format('%s: the %s %s (cargo count %d)', cs[1], cs[2], held and 'docks in the hangar' or 'did NOT dock', table.getn(car:GetCargo() or {})))
                    T.check(cs[1] .. ': the ' .. cs[2] .. ' it built docks in its hangar', held, true)
                end
            end
        end
        T.clear({ car })
        WaitTicks(5)
    end
end
Q3Tests['rc 9 end'] = function(T) T.feed.on = false end
