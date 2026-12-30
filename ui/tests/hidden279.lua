-- (ours, 2026-12-29; TODO 279) the planned building over an enemy building the player does not see is not red and the click is taken; seen
-- now: red. Reforged and Vanilla the same (the original's own test: only what its army sees this moment). hidden279_sim.lua sets up, judges.
-- run.sh <key> <name> hidden279 "ReforgedMode=reforged" -Map SCMP_009 -ThreeArmies
ForkThread(function()
    WaitSeconds(3)
    local CM = import('/lua/ui/game/commandmode.lua')
    local van = import('/moho64ui/reforged/mode.lua').Vanilla()
    local got, eng, ended, fails, before = nil, nil, false, 0, _G.OnSync
    _G.OnSync = function() got = Sync.Hidden279 or got eng = Sync.Hidden279Eng or eng ended = Sync.Hidden279Done or ended return before() end
    local function Sim(what) SimCallback({ Func = 'Hidden279', Args = { what = what, van = van and true or false } }, false) end
    local function Check(what, ok, v) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(v)) end
    LOG('TEST note: vanilla ' .. tostring(van))
    Sim('make') while not got do WaitSeconds(0.1) end
    WaitSeconds(2)
    local ID = { hydro = 'ueb1102', mass = 'ueb1103', field = 'ueb1101', hard = 'ueb1101', edge = 'ueb0101', own = 'ueb1101', ally = 'ueb1101' }
    local HID = { 'hydro', 'mass', 'field', 'hard', 'edge' }
    local function Free(k) local x, y, z, free = moho64ui_BuildSiteAt(ID[k], got.at[k]) return free end
    local function All(when, want)
        for _, k in HID do local f = Free(k) Check(when .. ', ' .. k .. ' may be planned', f == want, f) end
        for _, k in { 'own', 'ally' } do local f = Free(k) Check(when .. ', over a building of the ' .. k .. ' kind may not', f == false, f) end
    end
    for k, f in got.simfree do Check('the simulation itself says taken: ' .. k, f == false, f) end
    All('never seen', true)
    -- an extended building beside a hidden one (its skirt over it), and a mobile unit's site
    local f = got.at.field
    local x, y, z, free = moho64ui_BuildSiteAt('ueb0101', { f[1] + 3, f[2], f[3] }) Check('a factory beside the hidden generator', free == true, free)
    Sim('scout') WaitSeconds(3) All('seen now', false)
    Sim('unscout') WaitSeconds(4) All('seen once, under fog again', true)
    Sim('engineers') while not eng do WaitSeconds(0.1) end WaitSeconds(1)
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    for _, k in HID do
        local at = got.at[k]
        GetCamera('WorldCamera'):SnapTo(at, { 3.1415927, 1.5, 0 }, 60) SelectUnits({ GetUnitById(eng[k]) }) WaitSeconds(0.6)
        CM.StartCommandMode('build', { name = ID[k] })
        if k == 'field' then SetActiveBuildTemplate({ 4, 2, { 'ueb1101', 1, 0, 0 }, { 'ueb1101', 2, 2, 0 } }) end
        WaitSeconds(0.2)
        local s = view:Project(at) moho64ui_MouseMove(s.x, s.y) WaitSeconds(0.4)
        moho64ui_MouseButton('Left', true, s.x, s.y) WaitSeconds(0.1) moho64ui_MouseButton('Left', false, s.x, s.y) WaitSeconds(0.5)
        CM.EndCommandMode(true) SelectUnits(nil) WaitSeconds(0.1)
    end
    Sim('orders')
    local t = 0 while not ended and t < 100 do WaitSeconds(0.5) t = t + 0.5 end
    LOG('TEST done, interface: ' .. fails .. ' failed') ExitApplication()
end)
