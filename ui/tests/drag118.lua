-- (ours, 2026-12-26; TODO 118) a row of buildings drawn with the left button held: by an engineer, and in the debug spawn's placing mode
ForkThread(function()
    WaitSeconds(5)
    local home, army = GetArmyAvatars()[1]:GetPosition(), GetFocusArmy()
    SimCallback({ Func = 'TestSpawn', Args = { army = army, bp = 'uel0309', x = home[1] + 6, z = home[3] + 6, count = 1 } }, false)
    WaitSeconds(2)
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local cm = import('/lua/ui/game/commandmode.lua')
    GetCamera("WorldCamera"):SnapTo(home, nil, 90)
    WaitSeconds(1)
    local function drag(dx, dz, with)
        local p, q = view:Project({ home[1] - 14, home[2], home[3] + dz }), view:Project({ home[1] - 14 + dx, home[2], home[3] + dz })
        moho64ui_MouseMove(p.x, p.y) WaitSeconds(0.3)
        moho64ui_MouseButton("Left", true, p.x, p.y, with) WaitSeconds(0.1)
        for k = 1, 5 do moho64ui_MouseMove(p.x + (q.x - p.x) * k / 5, p.y + (q.y - p.y) * k / 5) WaitSeconds(0.1) end
        moho64ui_MouseButton("Left", false, q.x, q.y, with) WaitSeconds(0.8)
    end
    local function eng() UISelectionByCategory('ENGINEER * TECH3', false, false, false, false) return (GetSelectedUnits() or {})[1] end
    local dz = -22
    for _, t in { { 'ueb1101', 24 }, { 'ueb2101', 24 }, { 'ueb1106', 24 }, { 'ueb5101', 24 }, { 'ueb0101', 30 }, { 'ueb1301', 30 }, { 'ueb3101', 30 }, { 'ueb4202', 30 } } do
        local e = eng()
        IssueCommand("Stop") WaitSeconds(0.5)
        cm.StartCommandMode('build', { name = t[1] })
        drag(t[2], dz)
        local n = 0
        for _, c in e:GetCommandQueue() or {} do if c.type == 'BuildMobile' then n = n + 1 end end
        LOG("TEST drag " .. t[1] .. ": " .. n .. " ordered over " .. t[2])
        cm.EndCommandMode(true)
        IssueCommand("Stop") WaitSeconds(0.3)
    end
    local S = import('/moho64ui/reforged/spawnclick.lua')
    SelectUnits(nil)
    local taken = S.Intercept('CreateUnit ueb1101 ' .. (army - 1) .. ' 0 0 0')
    WaitSeconds(0.5)
    drag(24, 16)
    LOG("TEST spawn mode: taken " .. tostring(taken) .. ", mode " .. tostring(cm.GetCommandMode()[1]) .. ", made by a drag " .. tostring(S.Made))
    WaitSeconds(1)
    UISelectionByCategory('ENERGYPRODUCTION * STRUCTURE', false, false, false, false)
    LOG("TEST spawn mode: generators standing " .. table.getn(GetSelectedUnits() or {}))
    LOG("TEST done") ExitApplication()
end)
