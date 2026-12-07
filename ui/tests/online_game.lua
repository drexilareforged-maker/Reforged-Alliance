-- [supcom-fork] An online game over our server, on this PC (SupCom 64 step 6, 2026-11-30; tools/online_test.ps1). Two
-- programs, each started by the launcher's online side (sc64-online host / join) with --gpgnet: the launcher made the
-- lobby on our server, and its GPGNet commands make FAF's own lobby here (our menu hook, SC64GpgNet). Every packet
-- between the two goes through the server's relay. ONLINE_ROLE = 'host' or 'join' (a line in front of this file).
--   The front end: the lobby comes by itself; the joiner reaches the host, both checks of ours pass, the joiner is
--   ready, the host launches through the lobby's own Launch Game button.
--   The game: a network game of two clients; it runs to beat 300 and the program closes (its replay is then put in
--   the vault by the launcher's side).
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
local function WaitFor(cond, seconds)
    local deadline = moho64ui_WallSeconds() + seconds
    while not cond() and moho64ui_WallSeconds() < deadline do WaitFrames(1) end
    return cond()
end
local ROLE = rawget(_G, 'ONLINE_ROLE') or 'host'
local RUN_TO = rawget(_G, 'ONLINE_RUN_TO') or 300
ForkThread(function()  -- (a hang ends the run after four minutes of the PC's clock)
    local stop = moho64ui_WallSeconds() + 240
    while moho64ui_WallSeconds() < stop do WaitFrames(1) end
    LOG("TEST FAIL the run took over four minutes")
    LOG("TEST done: hung")
    ExitApplication()
end)

local function Upvalue(fn, name)
    for i = 1, 300 do
        local n, v = debug.getupvalue(fn, i)
        if not n then return nil end
        if n == name then return v end
    end
end

if GetArmiesTable and GetArmiesTable() then
    -- the game
    ForkThread(function()
        check("a live game, not a replay", SessionIsReplay(), false)
        check("the launcher's link is still up", GpgNetActive(), true)
        local clients = GetSessionClients() or {}
        check("a network game of two", table.getn(clients), 2)
        check("beat " .. RUN_TO .. " comes", WaitFor(function() return GameTick() >= RUN_TO end, RUN_TO / 10 * 3 + 60), true)
        LOG("TEST note: the game ends at tick " .. GameTick())
        WaitFor(function() return false end, 2)
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
    end)
    return
end

-- the front end
ForkThread(function()
    check("the launcher's link is up", GpgNetActive(), true)
    check("the command line says /gpgnet", HasCommandLineArg('/gpgnet'), true)
    local menu = import('/lua/ui/menus/main.lua')
    check("the lobby is made from the launcher's CreateLobby", WaitFor(function() return menu.SC64GpgNet and menu.SC64GpgNet.state == 'lobby' end, 60), true)
    local lobby = import('/lua/ui/lobby/lobby.lua')
    local V = lobby.SC64VersionCheck
    local GUI = Upvalue(lobby.AddChatText, 'GUI')
    check("the lobby's screen is up", GUI ~= nil and GUI ~= false, true)
    local function Peer(field)
        for _, p in V.peers do if p[field] then return p end end
    end
    if ROLE == 'host' then
        check("the host's HostGame came", WaitFor(function() return table.getn(menu.SC64GpgNet.done) >= 2 end, 30), true)
        check("the joiner's identity comes, through the relay", WaitFor(function() return Peer('identity') ~= nil end, 90), true)
        check("the joiner has a slot", WaitFor(function()
            local _, others = V.LaunchProblems()
            return others == 1
        end, 60), true)
        check("nothing of ours stops the launch", WaitFor(function() return table.getn((V.LaunchProblems())) == 0 end, 30), true)
        local me = Upvalue(lobby.EveryoneHasEstablishedConnections, 'localPlayerID')
        local function JoinerReady()
            local info = Upvalue(lobby.EveryoneHasEstablishedConnections, 'gameInfo')
            if not info then return false end
            for _, p in info.PlayerOptions:pairs() do
                if p.Human and p.OwnerID ~= me and p.Ready then return true end
            end
            return false
        end
        check("the joiner is ready", WaitFor(JoinerReady, 60), true)
        -- (FAF's launch wants every human player ready, the host too: its own Ready box)
        local slot = lobby.FindSlotForID(me)
        check("the host has a slot", slot ~= nil, true)
        if slot and GUI.slots[slot] and GUI.slots[slot].ready then GUI.slots[slot].ready:SetCheck(true) end
        WaitFor(function() return false end, 1)
        LOG("TEST note: the host presses Launch Game")
        GUI.launchGameButton:OnClick()
    else
        check("the joiner's JoinGame came", WaitFor(function() return table.getn(menu.SC64GpgNet.done) >= 2 end, 30), true)
        check("the host's identity comes back, through the relay", WaitFor(function() return Peer('identity') ~= nil end, 90), true)
        local slot
        check("we have a slot", WaitFor(function()
            local id = Upvalue(lobby.EveryoneHasEstablishedConnections, 'localPlayerID')
            slot = id and lobby.FindSlotForID(id)
            return slot ~= nil
        end, 60), true)
        WaitFor(function() return false end, 1)
        if slot and GUI.slots[slot] and GUI.slots[slot].ready then
            GUI.slots[slot].ready:SetCheck(true)
            LOG("TEST note: the joiner is ready, slot " .. tostring(slot))
        end
    end
    -- (the launch makes the game's state: this front end's script ends here)
end)
