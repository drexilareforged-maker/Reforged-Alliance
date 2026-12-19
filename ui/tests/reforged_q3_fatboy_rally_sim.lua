-- TEST ONLY (builder gameplay4, 2026-12-19): Discord 12-16, units built inside a Fatboy ran to the spot where it was built. Appended after reforged_q3_kit_sim.lua by the test runner (-SimTest). Reforged: the default rally point follows the Fatboy, the player's own is kept; Vanilla (the original): the roll-off by the Fatboy, whatever the rally point.
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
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
    return feed
end
local function P(u) local p = u:GetPosition() return string.format('(%.1f,%.1f)', p[1], p[3]) end
local function D2(p, q) local a, b = p[1] - q[1], p[3] - q[3] return math.sqrt(a * a + b * b) end

local function Scenario(T, name, setRally, bpid, moveTo)
    local feed = Feed(T)
    local R = T.reforged
    local DU = R and import('/lua/defaultunits.lua')
    local fat = T.spawn(bpid, 0, 60)
    WaitSeconds(2)
    local f = nil
    if R then
        f = DU.ReforgedExFacOf(fat)
        if not f then DU.ReforgedExFacCreate(fat, 0) WaitSeconds(1) f = DU.ReforgedExFacOf(fat) end
    end
    local builder = f or fat
    local o0 = fat:GetPosition() local origin = { o0[1], o0[2], o0[3] }
    local custom = nil
    if setRally then
        custom = T.pos(-100, -150)
        IssueClearFactoryCommands({ builder })
        IssueFactoryRallyPoint({ builder }, custom)
        WaitTicks(5)
    end
    IssueMove({ fat }, moveTo)
    T.waitFor(function() return table.getn(fat:GetCommandQueue()) == 0 end, 200)
    WaitSeconds(3)
    local fp = fat:GetPosition()
    T.note(string.format('%s: Fatboy made at (%.0f,%.0f), now (%.0f,%.0f), rally point %s', name, origin[1], origin[3], fp[1], fp[3],
        (function() local r = builder:GetRallyPoint() if type(r) == 'table' then return string.format('(%.0f,%.0f)', r[1], r[3]) end return tostring(r) end)()))
    IssueBuildFactory({ builder }, 'uel0201', 1)
    local made = nil
    T.waitFor(function()
        made = ArmyBrains[T.army]:GetListOfUnits(categories.uel0201, false)[1]
        return made and made:GetFractionComplete() >= 1
    end, 150)
    if not made then T.check(name .. ': a tank was built', false, true) feed.on = false return end
    T.waitFor(function() return table.getn(made:GetCommandQueue() or {}) > 0 end, 25)
    WaitSeconds(1)
    local q = made:GetCommandQueue() or {}
    local g = q[table.getn(q)]
    local fpos = fat:GetPosition()
    if not g then T.check(name .. ': the tank got a rally order', false, true) else
        local goal = { g.x, 0, g.z }
        T.note(string.format('%s: tank order %s to (%.0f,%.0f); Fatboy (%.0f,%.0f); old spot (%.0f,%.0f)', name, tostring(g.commandType), g.x, g.z, fpos[1], fpos[3], origin[1], origin[3]))
        if custom and T.reforged then
            T.check(name .. ': the player\'s rally point is kept', D2(goal, custom) < 3, true)
        elseif custom then
            T.check(name .. ': (Vanilla, the original) rolls off by the Fatboy whatever the rally point', D2(goal, fpos) < 25, true)
        else
            T.check(name .. ': the tank is sent to a place by the Fatboy (not the old spot)', D2(goal, fpos) < 25, true)
        end
    end
    feed.on = false
    T.clear({ fat, f, made })
    WaitSeconds(2)
end

Q3Tests['fat 0 safe'] = function(T)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
end
Q3Tests['fat 1 default rally follows'] = function(T) Scenario(T, 'default rally', false, 'uel0401', T.pos(-50, -40)) end
Q3Tests['fat 2 own rally kept'] = function(T) Scenario(T, 'own rally', true, 'uel0401', T.pos(-50, -40)) end
