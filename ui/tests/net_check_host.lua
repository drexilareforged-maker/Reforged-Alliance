-- [supcom-fork] The lobby's version check over loopback (SupCom 64 step 5, 2026-11-29), the host's part, with
-- net_check_join.lua: two programs at once (tools/net_tests.ps1 -Pair check). The host opens FAF's own lobby on UDP
-- port 16131 (lobby.lua's CreateLobby and HostGame, as the LAN screen's Create does); the joiner joins it. Our hook
-- (ui/data/hook/lua/ui/lobby/lobby.lua, SC64VersionCheck) must bring the joiner's identity and its copy of the map
-- to the host, and say whether the launch may go.
-- Variants (a global in front of this file, both programs alike):
--   NET_CHECK_MISMATCH = 'code': the joiner's game code says another identity (moho64ui_IdentityForTests): the
--     launch is refused naming the game code, the host's Launch Game button launches nothing, and the joiner is
--     told that its copy differs from the host's.
--   NET_CHECK_MISMATCH = 'map': the joiner's copy of the map says another identity: refused naming the map.
--   NET_CHECK_SLOW = <seconds>: the joiner's identity is ready only that late (net_check_join.lua): it must still
--     come, and nothing then stops the launch (2026-11-30: before game fix 13 a joiner gave up after 60 s).
--   moho64ui --init <init.lua> --prefs <a copy> --stage frontend --no-world --lua ui/tests/net_check_host.lua ...
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function WaitFor(cond, seconds)  -- (the PC's clock: the other program runs at its own pace)
    local deadline = moho64ui_WallSeconds() + seconds
    while not cond() and moho64ui_WallSeconds() < deadline do WaitFrames(1) end
    return cond()
end
local function Has(list, text)
    for _, l in list or {} do if string.find(l, text, 1, true) then return true end end
    return false
end
local MISMATCH = rawget(_G, "NET_CHECK_MISMATCH")
local SLOW = rawget(_G, "NET_CHECK_SLOW") or 0
ForkThread(function()  -- (a hang ends the run after two minutes of the PC's clock, and the joiner's held-back time)
    local stop = moho64ui_WallSeconds() + 120 + SLOW
    while moho64ui_WallSeconds() < stop do WaitFrames(1) end
    LOG("TEST FAIL the run took over two minutes")
    LOG("TEST done: hung")
    ExitApplication()
end)

local lobby = import('/lua/ui/lobby/lobby.lua')
local launched = false
lobby.CreateLobby('UDP', 16131, 'Host', nil, nil, GetFrame(0), function() end)
lobby.HostGame('Version check', '/maps/scmp_009/scmp_009_scenario.lua', false)
local V = lobby.SC64VersionCheck
check("our version check is there", type(V), 'table')
ForkThread(function()
    check("our identity is made", WaitFor(function() return moho64ui_GameIdentity() ~= nil end, 60), true)
    local mine = moho64ui_GameIdentity() or {}
    LOG("TEST note: our identity: program " .. tostring(mine.program) .. ", code " .. tostring(mine.code) .. ", ours " ..
        tostring(mine.ours) .. ", " .. tostring(mine.files) .. " files in " .. tostring(mine.seconds) .. " s")
    check("it has its three parts", mine.program ~= nil and mine.code ~= nil and mine.ours ~= nil, true)
    local function Peer(field)
        for _, p in V.peers do if p[field] then return p end end
    end
    check("the joiner's identity comes", WaitFor(function() return Peer('identity') ~= nil end, 60 + SLOW), true)
    check("and its map and mods", WaitFor(function() return Peer('content') ~= nil end, 60), true)
    local peer = Peer('content') or {}
    check("for this map", peer.content and peer.content.scenario, "/maps/scmp_009/scmp_009_scenario.lua")
    -- (the joiner is in a slot once the host has taken its AddPlayer: the check then has one other player)
    check("the joiner has a slot, and the check sees it", WaitFor(function()
        local _, others = V.LaunchProblems()
        return others == 1
    end, 30), true)
    local problems = V.LaunchProblems()
    for _, p in problems do LOG("TEST note: launch problem: " .. p) end
    if not MISMATCH then
        check("nothing of ours stops the launch", table.getn(problems), 0)
    else
        local want = MISMATCH == 'code' and "Joiner's SupCom 64 differs from yours: the game code."
            or "Joiner's copy of this map differs from yours."
        check("the launch is refused, saying why", Has(problems, want), true)
        check("one problem only", table.getn(problems), 1)
        -- the host's own button: it launches nothing and says it in the chat
        local GUI
        for i = 1, 300 do
            local n, v = debug.getupvalue(lobby.AddChatText, i)
            if not n then break end
            if n == 'GUI' then GUI = v end
        end
        check("the lobby's Launch Game button is there", GUI and GUI.launchGameButton ~= nil, true)
        local said = table.getn(V.said)
        if GUI and GUI.launchGameButton then GUI.launchGameButton:OnClick() end
        check("the button says why in the chat", Has({ V.said[said + 1] }, want), true)
        WaitFor(function() return false end, 2)
        local active = rawget(_G, 'SessionIsActive')
        check("and no game was launched", active and active() or false, false)
    end
    WaitFor(function() return false end, 3)  -- (the joiner hears our answer and checks it)
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
