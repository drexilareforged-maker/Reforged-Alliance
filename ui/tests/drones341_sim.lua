-- (ours, 2027-01-01; TODO 341, Discord 1588210227235262587) test callback Drones341: Cybran engineers build an experimental, one with a next order behind it, one
-- that assists the first. The experimental walks away. Their build drones must come home and be gone, not run after it for the rest of the game.
Callbacks.Drones341 = function(data)
    ForkThread(function()
        local a, failed = data.a, 0
        local A = GetArmyBrain(a)
        local function check(what, ok, got)
            if not ok then failed = failed + 1 end
            LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got))
        end
        ForkThread(function() while true do A:GiveResource('MASS', 100000) A:GiveResource('ENERGY', 1000000) WaitTicks(5) end end)
        local home = A:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local function bots() return table.getn(A:GetListOfUnits(categories.ura0001, false) or {}) end
        local function at(dx, dz) return { home[1] + dx, GetTerrainHeight(home[1] + dx, home[3] + dz), home[3] + dz } end
        local spot
        for _, r in { 30, 40, 50, 60 } do for k = 0, 15 do
            local p = at(math.floor(r * math.cos(k * 0.3927)), math.floor(r * math.sin(k * 0.3927)))
            if not spot and A:CanBuildStructureAt('urb1301', p) then spot = p end
        end end
        local function run(name, after)
            local e = CreateUnitHPR('url0309', a, spot[1] - 9, spot[2], spot[3], 0, 0, 0)
            local h = CreateUnitHPR('url0309', a, spot[1] - 9, spot[2], spot[3] + 5, 0, 0, 0)
            local f = CreateUnitHPR('urb0101', a, spot[1] - 24, spot[2], spot[3], 0, 0, 0)
            WaitTicks(5)
            e:SetBuildRate(600) h:SetBuildRate(600)
            IssueBuildMobile({ e }, spot, 'url0402', {})
            IssueGuard({ h }, e)
            after(e, f)
            local x
            for w = 1, 900 do
                WaitTicks(1)
                x = x or (A:GetListOfUnits(categories.url0402, false) or {})[1]
                if x and x:GetFractionComplete() >= 1 then break end
            end
            check(name .. ': the experimental stands, with drones about it', x and x:GetFractionComplete() >= 1 and (bots() > 0 or not data.reforged), bots())
            if x then IssueClearCommands({ x }) IssueMove({ x }, at(0, 110)) end
            local gone
            for t = 1, 250 do if bots() == 0 then gone = t break end WaitTicks(1) end
            local far = 0
            for _, b in A:GetListOfUnits(categories.ura0001, false) or {} do
                local p, q = b:GetPosition(), e:GetPosition()
                far = math.max(far, VDist2(p[1], p[3], q[1], q[3]))
            end
            check(name .. ': 25 s later the drones are home and gone', gone ~= nil, tostring(gone) .. ' ticks, left ' .. bots() .. string.format(', up to %.0f from the engineer', far))
            for _, u in { e, h, f, x } do if u and not u:BeenDestroyed() then u:Destroy() end end
            for _, b in A:GetListOfUnits(categories.ura0001, false) or {} do b:Destroy() end
            WaitTicks(20)
        end
        run('assists a factory next', function(e, f) IssueGuard({ e }, f) end)
        run('patrols next', function(e, f) IssuePatrol({ e }, at(20, 20)) IssuePatrol({ e }, at(-20, 20)) end)
        run('nothing next', function(e, f) end)
        -- (the next job: the drones go to it, as before)
        local e = CreateUnitHPR('url0309', a, spot[1] - 7, spot[2], spot[3], 0, 0, 0)
        WaitTicks(5) e:SetBuildRate(20)
        IssueBuildMobile({ e }, spot, 'urb1101', {})
        IssueBuildMobile({ e }, { spot[1] - 4, spot[2], spot[3] + 12 }, 'urb1101', {})
        local n, second = 0, 0
        for w = 1, 600 do
            WaitTicks(1)
            local done = table.getn(A:GetListOfUnits(categories.urb1101, false) or {})
            if done == 2 and e:IsUnitState('Building') then second = math.max(second, bots()) end
            if done == 2 and not e:GetCommandQueue()[1] then break end
        end
        check('the next job has drones as well', second > 0 or not data.reforged, second)
        Sync.Drones341Done = failed
    end)
end
