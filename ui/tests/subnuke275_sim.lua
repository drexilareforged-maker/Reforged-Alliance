-- (ours, 2026-12-29; TODO 275) test callback SubNuke275. The launch order's task (combat.cpp TickFireAt) waits for the unit to turn Busy
-- and then for that to end. In the original's scripts these three weapons fire and go idle with no wait at all, so Busy is set and
-- cleared inside one pass of the script threads, and the order stays. It ends when it is replaced, or when another weapon of the unit
-- keeps it Busy: the two submarines' cruise missiles do (a salvo of 5, 70 ticks), so once an enemy in their range is
-- detected, the next launch follows late; xss0302 has no such weapon. ues0304 has rotators to wait for; Reforged's rules give the three a charge time. The Vanilla part records the original scripts' behaviour, it does not repair it.
Callbacks.SubNuke275 = function(data) ForkThread(function()
    local fails, van = 0, data.van
    local function Check(what, ok, got) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. got) end
    for _, b in ArmyBrains do for _, c in b:GetListOfUnits(categories.COMMAND, false) do c:SetCanBeKilled(false) c:SetCanTakeDamage(false) end end
    local kinds, cases, list = { 'ues0304', 'uas0304', 'urs0304', 'xss0302' }, { 'one', 'queued', 'replaced', 'three', 'control' }, {}
    for c, case in cases do for i, bp in kinds do
        local x, z = 455 + i * 14, 344 + c * 10
        local u = CreateUnitHPR(bp, 1, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
        u:SetAutoMode(false) u:SetCanTakeDamage(false) u:SetCanBeKilled(false) u:GiveNukeSiloAmmo(3)
        local T = { bp = bp, case = case, hang = van and bp ~= 'ues0304', on = 0, seen = 0, longest = 0 }
        u.T = T
        local own = u.SetBusy
        u.SetBusy = function(self, on)
            if on and not T.since then T.since = GetGameTick() T.on = T.on + 1 end
            if not on and T.since then T.longest = math.max(T.longest, GetGameTick() - T.since) T.since = nil end
            return own(self, on)
        end
        if case == 'control' then  -- the same launch, with the weapon busy for a while: is the missing time the whole cause?
            for n = 1, u:GetWeaponCount() do
                local w = u:GetWeapon(n)
                if w:GetBlueprint().NukeWeapon then
                    local fx = w.PlayFxMuzzleSequence
                    w.PlayFxMuzzleSequence = function(self, m) fx(self, m) WaitTicks(6) end
                end
            end
        end
        table.insert(list, u)
    end end
    WaitTicks(50)
    local at = { 440, 20, 500 }
    local function Q(u) return table.getn(u:GetCommandQueue() or {}) end
    local function Say(u) return 'queue ' .. Q(u) .. ', left ' .. u:GetNukeSiloAmmoCount() .. ', layer ' .. u:GetCurrentLayer() end
    local function Of(case) local l = {} for _, u in list do if u.T.case == case then table.insert(l, u) end end return l end
    local function Aside(u) local p = u:GetPosition() return { p[1] - 40, p[2], p[3] } end
    for _, u in list do u.T.from = Aside(u) IssueNuke({ u }, at) end
    for _, u in Of('queued') do IssueMove({ u }, Aside(u)) end
    for i = 1, 2 do IssueNuke(Of('three'), at) IssueNuke(Of('control'), at) end
    for i = 1, 300 do WaitTicks(1) for _, u in list do if u:IsUnitState('Busy') then u.T.seen = u.T.seen + 1 end end end
    for _, u in Of('one') do
        LOG('TEST note: ' .. u.T.bp .. ' busy set ' .. u.T.on .. ' time(s), longest ' .. u.T.longest .. ' ticks, seen between ticks ' .. u.T.seen)
        Check(u.T.bp .. ' one order: ' .. (u.T.hang and 'launched, but stays (as the original scripts have it)' or 'launched and over'),
            u:GetNukeSiloAmmoCount() == 2 and Q(u) == (u.T.hang and 1 or 0), Say(u))
    end
    local function Moved(u) local p = u:GetPosition() return VDist2(p[1], p[3], u.T.from[1] + 40, u.T.from[3]) end
    for _, u in Of('queued') do
        Check(u.T.bp .. ' a move behind it ' .. (u.T.hang and 'waits' or 'is made'), (Moved(u) > 5) == not u.T.hang, Say(u) .. ', moved ' .. Moved(u))
    end
    -- orders that replace the first one: a move, a dive, another launch
    for _, u in Of('replaced') do u.T.layer = u:GetCurrentLayer() IssueClearCommands({ u }) IssueMove({ u }, Aside(u)) end
    WaitTicks(200)
    for _, u in Of('replaced') do
        Check(u.T.bp .. ' a move instead of it is made', Moved(u) > 5, Say(u) .. ', moved ' .. Moved(u))
        IssueClearCommands({ u }) if u.T.bp ~= 'xss0302' then IssueDive({ u }) end
    end
    WaitTicks(150)
    for _, u in Of('replaced') do
        if u.T.bp ~= 'xss0302' then Check(u.T.bp .. ' then dives or surfaces', u:GetCurrentLayer() ~= u.T.layer, 'was ' .. u.T.layer .. ', ' .. Say(u)) end
        IssueClearCommands({ u }) IssueNuke({ u }, at)
    end
    WaitTicks(200)
    for _, u in Of('replaced') do Check(u.T.bp .. ' then launches again', u:GetNukeSiloAmmoCount() == 1, Say(u)) end
    for _, u in Of('three') do Check(u.T.bp .. ' three orders: ' .. (u.T.hang and 'one launch, all three stay' or 'all launched'),
        u:GetNukeSiloAmmoCount() == (u.T.hang and 2 or 0) and Q(u) == (u.T.hang and 3 or 0), Say(u)) end
    for _, u in Of('control') do Check(u.T.bp .. ' three orders with a weapon that stays busy: all launched', u:GetNukeSiloAmmoCount() == 0 and Q(u) == 0, Say(u)) end
    -- an enemy ship in range of the cruise missiles and near enough for the sonar (z 440 was not), last, because every unit here fires
    -- at it: each salvo ends one stuck order
    local e = CreateUnitHPR('uas0201', 2, 491, GetSurfaceHeight(491, 430), 430, 0, 0, 0)
    e:SetCanTakeDamage(false) e:SetCanBeKilled(false)
    WaitTicks(650)
    local b = e:GetBlip(1)
    Check('the enemy ship is detected', b and b:IsOnSonar(1), tostring(b and b:IsOnSonar(1)))
    for _, u in Of('three') do
        local stays = van and u.T.bp == 'xss0302'
        Check(u.T.bp .. ' three orders, then an enemy near: ' .. (stays and 'all three still stay' or 'all launched and over'),
            u:GetNukeSiloAmmoCount() == (stays and 2 or 0) and Q(u) == (stays and 3 or 0), Say(u))
    end
    LOG('TEST done: ' .. fails .. ' failed')
    Sync.SubNuke275Done = true
end) end
