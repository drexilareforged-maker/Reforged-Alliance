-- (ours, 2026-12-29; found with TODO 277) test callback Armies277: a unit that the 17th or the 18th army sees keeps its orders and
-- its weapons, and that army knows it. Run on a map with 18 armies (16 players and the two civilian ones).
Callbacks.Armies277 = function()
    ForkThread(function()
        local fails = 0
        local function Check(what, ok, got) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
        local function Make(bp, army, x, z) return CreateUnitHPR(bp, army, x, GetSurfaceHeight(x, z), z, 0, 0, 0) end
        local x, z = GetArmyBrain(1):GetArmyStartPos()
        local mx, mz = GetMapSize()
        local dx, dz = x < mx / 2 and 1 or -1, z < mz / 2 and 1 or -1
        LOG('TEST note: armies ' .. table.getn(ArmyBrains))
        for i, a in { 16, 17, 18, 17, 18 } do
            local cx, cz = x + dx * 60, z + dz * 30
            local r = i > 3 and Make('ueb3101', a, cx + dx * 20, cz + 20)  -- (sees with radar too)
            local w = Make('ueb1101', a, cx + dx * 12, cz + 6)
            local t = Make('uel0201', 1, cx, cz) t:SetFireState(1)
            WaitTicks(3) IssueMove({ t }, { cx + dx * 40, 0, cz })
            local p = t:GetPosition() local px, pz = p[1], p[3]
            WaitTicks(60) p = t:GetPosition()
            local b = t:GetBlip(a)
            Check('army ' .. a .. (r and ' (radar)' or '') .. ' sees a walking tank: it keeps its order', table.getn(t:GetCommandQueue()) == 1, 'orders ' .. table.getn(t:GetCommandQueue()) .. ', walked ' .. string.format('%.1f', VDist2(px, pz, p[1], p[3])))
            Check('army ' .. a .. (r and ' (radar)' or '') .. ' knows it', b and b:IsSeenNow(a), b and b:IsSeenNow(a))
            t:SetFireState(0) IssueClearCommands({ t }) local h = w:GetHealth() IssueAttack({ t }, w) WaitTicks(80 + 40)
            Check('army ' .. a .. (r and ' (radar)' or '') .. ': the tank shoots', w:BeenDestroyed() or w:GetHealth() < h, w:BeenDestroyed() and 'destroyed' or w:GetHealth())
            if not t:BeenDestroyed() then t:Destroy() end if not w:BeenDestroyed() then w:Destroy() end if r then r:Destroy() end WaitTicks(25)
        end
        LOG('TEST done: ' .. fails .. ' failed') Sync.Armies277Done = true
    end)
end
