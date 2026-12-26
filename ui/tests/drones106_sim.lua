-- (ours, 2026-12-26; TODO 106) test callback Drones106: a Cybran engineer is taken up by a transport in the middle of building: its build
-- drones must not stay behind; nor when it is moved away while they come back to it. And an ordinary job still shows and calls them.
Callbacks.Drones106 = function(data)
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
        local function none(limit) for t = 0, limit do if bots() == 0 then return t end WaitTicks(1) end end
        local spots, i = {}, 0
        for _, r in { 24, 34, 44, 54 } do for k = 0, 15 do
            local p = at(math.floor(r * math.cos(k * 0.3927)), math.floor(r * math.sin(k * 0.3927)))
            if A:CanBuildStructureAt('urb1301', p) then table.insert(spots, p) end
        end end
        for _, tier in { 'url0105', 'url0208', 'url0309' } do
            i = i + 1
            local s = spots[i * 3]
            local e = CreateUnitHPR(tier, a, s[1] - 7, s[2], s[3], 0, 0, 0)
            local t = CreateUnitHPR('ura0104', a, s[1] - 14, s[2] + 10, s[3], 0, 0, 0)
            WaitTicks(5)
            e:SetBuildRate(0.5)
            IssueBuildMobile({ e }, s, 'urb1101', {})
            for w = 1, 200 do if bots() > 0 then break end WaitTicks(1) end
            WaitTicks(20)
            check(tier .. ' shows drones while it builds', bots() > 0 or not data.reforged, bots())
            IssueClearCommands({ e }) IssueTransportLoad({ e }, t)
            for w = 1, 400 do if e:IsUnitState('Attached') then break end WaitTicks(1) end
            check(tier .. ' is taken up', e:IsUnitState('Attached'), e:IsUnitState('Attached'))
            IssueMove({ t }, at(0, 90))
            local n = none(300)
            check(tier .. ' taken up: its drones are gone', n and n <= 20, tostring(n) .. ' ticks, left ' .. bots())
            for _, b in A:GetListOfUnits(categories.ura0001, false) or {} do b:Destroy() end
            WaitTicks(200)
            t:Destroy() if not e:BeenDestroyed() then e:Destroy() end
            for _, u in A:GetListOfUnits(categories.STRUCTURE, false) do u:Destroy() end
            WaitTicks(10)
            -- (an ordinary job, stopped: they come back and are gone; moved aside at once by a script: they follow)
            for _, aside in { 0, 25 } do
                e = CreateUnitHPR(tier, a, s[1] - 7, s[2], s[3], 0, 0, 0) WaitTicks(5) e:SetBuildRate(0.5)
                IssueBuildMobile({ e }, s, 'urb1101', {})
                for w = 1, 200 do if bots() > 0 then break end WaitTicks(1) end
                WaitTicks(20) IssueClearCommands({ e }) WaitTicks(6)
                if aside > 0 then Warp(e, { s[1] - 7 - aside, GetTerrainHeight(s[1] - 7 - aside, s[3]), s[3] }) end
                local n = none(400)
                check(tier .. ' stopped, ' .. aside .. ' away: its drones are gone', n ~= nil, tostring(n) .. ' ticks, left ' .. bots())
                for _, b in A:GetListOfUnits(categories.ura0001, false) or {} do b:Destroy() end
                e:Destroy() for _, u in A:GetListOfUnits(categories.STRUCTURE, false) do u:Destroy() end
                WaitTicks(10)
            end
        end
        Sync.Drones106Done = failed
    end)
end
