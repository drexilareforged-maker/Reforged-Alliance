-- TEST ONLY (TODO 337): a unit that dies in the middle of an enhancement. The original's task holds its unit until the unit is freed,
-- so EnhanceTask's OnDestroy (lua/sim/tasks/EnhanceTask.lua 20 to 30) still gets it: no script error, OnWorkFail once.
-- Killed by Kill(), by damage, by damage far over its health (as a nuke does it), taken away by Destroy(), and the order cancelled (it lives on).
-- Last line "TEST done: <n> failed"
Callbacks.TestEnh337 = function() ForkThread(function()
    local failed = 0
    local function check(what, got, want)
        if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
    end
    WaitSeconds(3)
    local x0, z0 = ArmyBrains[1]:GetArmyStartPos()
    local cases = {
        { 'Kill', function(u) u:Kill() end },
        { 'damage', function(u) Damage(nil, u:GetPosition(), u, u:GetHealth() + 10, 'Normal') end },
        { 'a nuke\'s damage', function(u) DamageArea(nil, u:GetPosition(), 3, 70000, 'Nuke', true, true) end },
        { 'Destroy', function(u) u:Destroy() end },
        { 'Stop', function(u) IssueStop({ u }) IssueClearCommands({ u }) end },
    }
    for _, id in { 'uel0301', 'url0301', 'ual0301', 'xsl0301' } do
        for i, c in cases do
            local name = id .. ', ' .. c[1]
            local u = CreateUnitHPR(id, 1, x0 + 14 + 6 * i, GetTerrainHeight(x0 + 14 + 6 * i, z0 + 12), z0 + 12, 0, 0, 0)
            WaitSeconds(0.5)
            local enh
            local bp = u:GetBlueprint().Enhancements
            local names = {}
            for k, v in bp do if type(v) == 'table' and v.BuildTime and v.Slot and not v.Prerequisite and not string.find(k, 'Remove') then table.insert(names, k) end end
            table.sort(names)
            enh = names[1]
            local fails, begins, args = 0, 0, nil
            local old, oldB = u.OnWorkFail, u.OnWorkBegin
            u.OnWorkFail = function(self, work) fails = fails + 1 args = work return old(self, work) end
            u.OnWorkBegin = function(self, work) begins = begins + 1 return oldB(self, work) end
            IssueScript({ u }, { TaskName = 'EnhanceTask', Enhancement = enh })
            WaitSeconds(2)
            check(name .. ': ' .. tostring(enh) .. ' begun', begins, 1)
            check(name .. ': nothing failed yet', fails, 0)
            c[2](u)
            WaitSeconds(1.5)
            LOG('TEST note ' .. name .. ': OnWorkFail ' .. fails .. ' times')
            check(name .. ': OnWorkFail once', fails, 1)
            check(name .. ': with the enhancement\'s name', args, enh)
            if c[1] == 'Stop' then check(name .. ': it lives', u:IsDead(), false) u:Destroy() end
        end
    end
    LOG("TEST done: " .. failed .. " failed")
end) end
