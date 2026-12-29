-- (ours, 2026-12-29; TODO 119's rest) test callback Empty119: launchers of every faction with empty silos, and an engineer in the
-- selection; the missiles are given by the test, nothing builds them until the last case.
local list, eng, fails, at, want, base = {}, nil, 0, nil, 0, 0
local function Check(what, ok, got) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
local function Q(u) return table.getn(u:GetCommandQueue() or {}) end
Callbacks.Empty119 = function(data)
    local w = data.what
    if w == 'make' then
        local h = GetArmyBrain(1):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local cx, cz = GetMapSize() cx = cx / 2 cz = cz / 2
        local d = VDist2(cx, cz, h[1], h[3])
        at = { h[1] + (cx - h[1]) / d * 170, 0, h[3] + (cz - h[3]) / d * 170 } at[2] = GetSurfaceHeight(at[1], at[3])
        local ids = { at = at, tml = {}, nuke = {} }
        for i, bp in { 'ueb2108', 'uab2108', 'urb2108', 'xsb2108', 'ueb2305', 'uab2305', 'urb2305', 'xsb2305', 'uel0001', 'xsl0001' } do
            local x, z = h[1] - 30 + i * 8, h[3] + 12
            local ok, u = pcall(CreateUnitHPR, bp, 1, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            if ok and u then
                u.T = { fired = 0, nuke = i > 4 and i < 9, bp = bp }
                for n = 1, u:GetWeaponCount() do
                    local gun = u:GetWeapon(n) local own = gun.CreateProjectileAtMuzzle
                    gun.CreateProjectileAtMuzzle = function(self, m) u.T.fired = u.T.fired + 1 return own(self, m) end
                end
                if i > 8 then u:CreateEnhancement(i == 9 and 'TacticalMissile' or 'Missile') end  -- (commanders with a launcher of their own)
                u:SetAutoMode(false)
                table.insert(list, u) table.insert(u.T.nuke and ids.nuke or ids.tml, u:GetEntityId())
            end
        end
        eng = CreateUnitHPR('uel0105', 1, h[1] - 30, h[2], h[3] + 25, 0, 0, 0) table.insert(ids.tml, eng:GetEntityId())
        Sync.Empty119 = ids
    elseif w == 'vanTactical' or w == 'vanNuke' then
        local l = {} for _, u in list do if u.T.nuke == (w == 'vanNuke') then table.insert(l, u) end end
        if w == 'vanNuke' then IssueNuke(l, at) else IssueTactical(l, at) end
    elseif w == 'kept' then
        for _, u in list do Check(u.T.bp .. ' keeps the order with an empty silo', Q(u) == 1 and u.T.fired == 0, 'queue ' .. Q(u) .. ' fired ' .. u.T.fired) end
        if not data.van then Check('the engineer in the selection has no order', Q(eng) == 0, Q(eng)) end
    elseif w == 'one' or w == 'two' then
        for _, u in list do if not u.T.nuke then Check(u.T.bp .. (w == 'one' and ' a click without Shift replaces' or ' a click with Shift is added'), Q(u) == (w == 'one' and 1 or 2), Q(u)) end end
    elseif w == 'arm' then
        for _, u in list do
            u.T.before = u.T.fired u.T.want = Q(u) > 0 and Q(u) or 1
            if u.T.nuke then u:GiveNukeSiloAmmo(u.T.want) else u:GiveTacticalSiloAmmo(u.T.want) end
        end
    elseif w == 'left' or w == 'again' then
        for _, u in list do Check(u.T.bp .. (w == 'left' and ' launches when the missile is there' or ' launches the next order too'), u.T.fired - u.T.before == u.T.want and Q(u) == 0, 'fired ' .. u.T.fired - u.T.before .. ' of ' .. u.T.want .. ' queue ' .. Q(u)) end
    elseif w == 'build' then
        ForkThread(function() while true do GetArmyBrain(1):GiveResource('MASS', 5000) GetArmyBrain(1):GiveResource('ENERGY', 100000) WaitTicks(1) end end)
        for _, u in list do if u.T.nuke then IssueSiloBuildNuke({ u }) else IssueSiloBuildTactical({ u }) end end
    elseif w == 'under' then
        for _, u in list do u.T.mark = u:GetWorkProgress() end
    elseif w == 'still' then
        for _, u in list do local p = u:GetWorkProgress() Check(u.T.bp .. ' goes on with the missile under way', u.T.mark > 0 and p > u.T.mark, u.T.mark .. ' then ' .. p .. ' queue ' .. Q(u)) end
    elseif w == 'done' then
        LOG('TEST done: ' .. fails .. ' failed') Sync.Empty119Done = true
    end
end
