-- wishes 181, 188 (test only): pictures of the map symbols, old against new. The option MIName is the first part of the pictures' names.
ForkThread(function()
    WaitSeconds(4)
    local bad = 0
    local function check(what, ok) if not ok then bad = bad + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what) end
    local o = SessionGetScenarioInfo().Options
    local ids = { 'xel0305', 'xrl0305', 'xab2307', 'xab1401', 'xsb2401', 'ueb2401', 'url0401', 'xeb2402', 'xea0002',
        'uaa0310', 'xsa0402', 'ura0401', 'uel0401', 'url0402', 'xrl0403', 'ual0401', 'xsl0401', 'xsl0402',
        'ues0401', 'uas0401', 'xsl0303', 'uel0303', 'xsl0305', 'uab2302', 'ueb1301', 'uel0304', 'uab4302' }
    local own, seen, twice = 0, {}, 0
    for i, id in ids do
        local name = __blueprints[id].StrategicIconName
        LOG('MAPICON name ' .. id .. ' ' .. tostring(name))
        for _, s in { 'rest', 'over', 'selected', 'selectedover' } do
            if not DiskGetFileInfo('/textures/ui/common/game/strategicicons/' .. string.lower(name) .. '_' .. s .. '.dds') then check('picture ' .. name .. '_' .. s, false) end
        end
        if string.find(string.lower(name), '_reforged_') then own = own + 1 end
        if i <= 20 then if seen[name] then twice = twice + 1 end seen[name] = true end
    end
    LOG('TEST note: ' .. own .. ' of our own symbols, ' .. twice .. ' of the 20 share one')
    if o.MIWant then check('own symbols: ' .. own, own == tonumber(o.MIWant)) end
    local got, before = nil, OnSync
    function OnSync() before() if Sync.MapIcons then got = Sync.MapIcons end end
    SimCallback({ Func = 'MapIcons', Args = { ids = ids } }, false)
    for k = 1, 80 do if got then break end WaitSeconds(0.25) end
    check('the units are made', got ~= nil)
    if got then
        local cam = GetCamera('WorldCamera')
        cam:SnapTo({ got.at[1], got.at[2], got.at[3] - 4 }, { 3.14159, 1.57, 0 }, tonumber(o.MIZoom or '690'))
        WaitSeconds(2)
        local view = import('/lua/ui/game/worldview.lua').viewLeft
        local function say(shot)
            for _, e in got.list do
                local u = GetUnitById(e.e)
                local at = view:Project(u and u:GetPosition() or e.p)
                LOG(string.format('MAPICON %s %s %d %.1f %.1f', shot, e.id, e.army, at[1], at[2]))
            end
        end
        say('rest')
        moho64ui_CaptureForTests(o.MIName .. '-rest.png') WaitSeconds(1)
        local mine = {}
        for _, e in got.list do local u = e.army == 1 and GetUnitById(e.e) if u then table.insert(mine, u) end end
        SelectUnits(mine) WaitSeconds(1.5)
        say('selected')
        moho64ui_CaptureForTests(o.MIName .. '-selected.png') WaitSeconds(1)
        SelectUnits({ mine[1] }) WaitSeconds(1)
        moho64ui_CaptureForTests(o.MIName .. '-panel.png') WaitSeconds(1)
    end
    LOG('TEST done: ' .. bad .. ' failed')
end)
