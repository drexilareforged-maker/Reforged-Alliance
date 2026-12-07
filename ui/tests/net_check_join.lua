-- [supcom-fork] The lobby's version check over loopback, the joiner's part (see net_check_host.lua). It joins
-- 127.0.0.1:16131 through FAF's own lobby (lobby.lua's CreateLobby and JoinGame, as the LAN screen's Connect does),
-- with NET_CHECK_MISMATCH its game code or its copy of the map saying another identity, and checks what the host's
-- answer tells it.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function WaitFor(cond, seconds)
    local deadline = moho64ui_WallSeconds() + seconds
    while not cond() and moho64ui_WallSeconds() < deadline do WaitFrames(1) end
    return cond()
end
local function Has(list, text)
    for _, l in list or {} do if string.find(l, text, 1, true) then return true end end
    return false
end
local MISMATCH = rawget(_G, "NET_CHECK_MISMATCH")
-- NET_CHECK_SLOW = <seconds> (2026-11-30): this copy's identity is held back that long, as a slow first start's is
-- (30 s and more seen on a fresh install: no cache, every file read once). The lobby's hook asks for it through the
-- global moho64ui_GameIdentity, so a stand-in there answers nil until then.
local SLOW = rawget(_G, "NET_CHECK_SLOW") or 0
if SLOW > 0 then
    local real, from = moho64ui_GameIdentity, moho64ui_WallSeconds()
    _G.moho64ui_GameIdentity = function()
        if moho64ui_WallSeconds() - from < SLOW then return nil end
        return real()
    end
    LOG("TEST note: our identity is held back for " .. SLOW .. " s")
end
ForkThread(function()
    local stop = moho64ui_WallSeconds() + 120 + SLOW
    while moho64ui_WallSeconds() < stop do WaitFrames(1) end
    LOG("TEST FAIL the run took over two minutes")
    LOG("TEST done: hung")
    ExitApplication()
end)

if MISMATCH == 'code' then moho64ui_IdentityForTests('code', 'not-the-hosts') end
if MISMATCH == 'map' then moho64ui_IdentityForTests('content', 'not-the-hosts') end
local lobby = import('/lua/ui/lobby/lobby.lua')
ForkThread(function()
    WaitFor(function() return false end, 2)  -- (the host's program listens by then: the runner starts it 3 s first)
    lobby.CreateLobby('UDP', 0, 'Joiner', nil, nil, GetFrame(0), function() end)
    lobby.JoinGame('127.0.0.1:16131', false)
    local V = lobby.SC64VersionCheck
    check("our version check is there", type(V), 'table')
    local function Host()
        for _, p in V.peers do if p.identity then return p end end
    end
    check("the host's identity comes back", WaitFor(function() return Host() ~= nil end, 60 + SLOW), true)
    check("from the host", Host() and Host().name, "Host")
    local differs = WaitFor(function() return Has(V.said, "Host's SupCom 64 differs from yours") end, 10)
    check("we are told our copy differs", differs, MISMATCH == 'code')
    if MISMATCH == 'code' then
        check("naming the game code", Has(V.said, "Host's SupCom 64 differs from yours: the game code."), true)
    end
    WaitFor(function() return false end, 8)  -- (until the host has checked and gone)
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
