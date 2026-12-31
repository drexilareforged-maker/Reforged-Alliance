-- [supcom-fork] An online battle from the launcher's lobby, on this PC (SupCom 64 step 6 task E, 2026-11-30;
-- tools/online_test.ps1 -Direct). Each program is started by the launcher's online side (sc64-online host2 / join2)
-- once the host has launched the lobby on our server: no lobby screen, the games connect through the server's relay,
-- check each other (/moho64ui/lua/sc64_direct.lua) and start the battle with the host's setup.
-- ONLINE_ROLE = 'host' or 'join', ONLINE_RUN_TO (a beat), ONLINE_ARMIES and ONLINE_CLIENTS (what the setup makes),
-- ONLINE_EXPECT = 'battle' or 'cancelled' (a joiner whose version differs: the start is called off), in front of this
-- file. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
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
local ARMIES = rawget(_G, 'ONLINE_ARMIES') or 2
local CLIENTS = rawget(_G, 'ONLINE_CLIENTS') or 2
local EXPECT = rawget(_G, 'ONLINE_EXPECT') or 'battle'
ForkThread(function()  -- (a hang ends the run after four minutes of the PC's clock)
    local stop = moho64ui_WallSeconds() + (rawget(_G, 'ONLINE_HANG_SECONDS') or 240)  -- ([net1] ONLINE_HANG_SECONDS: a long game's run)
    while moho64ui_WallSeconds() < stop do WaitFrames(1) end
    LOG("TEST FAIL the run took over four minutes")
    LOG("TEST done: hung")
    ExitApplication()
end)

if GetArmiesTable and GetArmiesTable() then
    -- the battle
    ForkThread(function()
        check("the battle was expected", EXPECT, 'battle')
        check("a live game, not a replay", SessionIsReplay(), false)
        check("the launcher's link is still up", GpgNetActive(), true)
        check("a network game of " .. CLIENTS, table.getn(GetSessionClients() or {}), CLIENTS)
        local armies = GetArmiesTable()
        local names, fighting = {}, 0
        for _, a in armies.armiesTable do
            table.insert(names, tostring(a.nickname) .. (a.civilian and " (civilian)" or a.human and "" or " (AI)"))
            if not a.civilian then fighting = fighting + 1 end
        end
        check("the setup's " .. ARMIES .. " armies (the map's civilians besides)", fighting, ARMIES)
        LOG("TEST note: the armies: " .. table.concat(names, ", ") .. "; this player's army " .. tostring(armies.focusArmy))
        -- (the longest frame of the battle, by the PC's clock: a game that stands still shows here)
        local longest, longestAt, slow = 0, 0, 0
        ForkThread(function()
            local last = moho64ui_WallSeconds()
            while true do
                WaitFrames(1)
                local now = moho64ui_WallSeconds()
                local ms = (now - last) * 1000
                last = now
                if GameTick() > 60 then
                    if ms > longest then longest, longestAt = ms, GameTick() end
                    if ms > 250 then slow = slow + 1 end
                end
            end
        end)
        -- ([net1] the beats that did not come: how long the game's tick stood still, by the PC's clock; each wait of over 3 s
        -- is told when it ends, the longest at the end of the run)
        local stillMax, stillAt = 0, 0
        ForkThread(function()
            local tick, since = GameTick(), moho64ui_WallSeconds()
            while true do
                WaitFrames(1)
                local now, t = moho64ui_WallSeconds(), GameTick()
                if t ~= tick then
                    local still = now - since
                    if tick > 60 and still > 3 then LOG(string.format("TEST note: STILL %.1f s at tick %d", still, tick)) end
                    if tick > 60 and still > stillMax then stillMax, stillAt = still, tick end
                    tick, since = t, now
                end
            end
        end)
        rawset(_G, 'NET1_STILL', function() return stillMax, stillAt end)
        -- (ONLINE_SPEED: this player asks for that game speed at tick 30, as the + key does)
        local speed = rawget(_G, 'ONLINE_SPEED')
        if speed then
            WaitFor(function() return GameTick() >= 30 end, 60)
            SetGameSpeed(speed)
            LOG("TEST note: game speed +" .. speed .. " asked at tick " .. GameTick())
        end
        -- ([net1] ONLINE_SLOW_AT: from that tick on this player asks for the normal game speed again, so that a long game can be
        -- played fast to there and then goes at its own pace while a rejoining player catches up)
        local slowAt = rawget(_G, 'ONLINE_SLOW_AT')
        if slowAt then
            ForkThread(function()
                WaitFor(function() return GameTick() >= slowAt end, slowAt)
                SetGameSpeed(0)
                LOG("TEST note: game speed back to +0 asked at tick " .. GameTick())
            end)
        end
        -- (ONLINE_SAVE_AT: this player saves the online game at that tick, as Save Game does; task F)
        local saveAt = rawget(_G, 'ONLINE_SAVE_AT')
        if saveAt then
            check("tick " .. saveAt .. " comes for the save", WaitFor(function() return GameTick() >= saveAt end, saveAt / 10 * 3 + 60), true)
            local profile = import('/lua/user/prefs.lua').GetCurrentProfile().Name
            local file = GetSpecialFilePath(profile, 'online test', 'SaveGame')
            local saved, why = nil, nil
            InternalSaveGame(file, 'online test', function(worked, err) saved, why = worked, err end)
            check("the online game is saved at tick " .. GameTick(), WaitFor(function() return saved ~= nil end, 10) and saved, true)
            LOG("TEST note: saved as " .. tostring(file) .. (why and (": " .. tostring(why)) or ""))
        end
        -- (ONLINE_LEAVE_AT: this player leaves at that tick, as a player who quits; task F, the AI takes over)
        local leaveAt = rawget(_G, 'ONLINE_LEAVE_AT')
        if leaveAt then
            check("tick " .. leaveAt .. " comes before leaving", WaitFor(function() return GameTick() >= leaveAt end, leaveAt / 10 * 3 + 60), true)
            LOG("TEST note: this player leaves the battle at tick " .. GameTick())
            LOG("TEST done: " .. failed .. " failed")
            -- (as a player does: the menu's Exit, FAF's SafeQuit, which ends this player's session and then closes the
            -- program. A player's game of 2026-11-30: the other player's world stood still from that tick on.)
            -- (FAF's scripts have SafeQuit; the original game's menu ends the session, then closes the program)
            local esc = import('/lua/ui/dialogs/eschandler.lua')
            if rawget(esc, 'SafeQuit') then
                esc.SafeQuit()
            else
                SessionEndGame()
                WaitFor(function() return false end, 0.2)
                ExitApplication()
            end
            return
        end
        -- ([supcom-fork] ONLINE_ORDER_AT, a rejoining player: back in the battle, their own army takes an order again: a
        -- move to a place no AI would pick, seen in a unit's queue a few seconds later)
        local orderAt = rawget(_G, 'ONLINE_ORDER_AT')
        if orderAt then
            check("tick " .. orderAt .. " comes (back in the battle)", WaitFor(function() return GameTick() >= orderAt end, 900), true)
            UISelectionByCategory('MOBILE', false, false, false, false)
            local units = GetSelectedUnits() or {}
            check("this player's army has units to order", table.getn(units) > 0, true)
            local at = units[1] and units[1]:GetPosition()
            if at then
                local target = { at[1] + 13.5, at[2], at[3] - 9.5 }
                SimCallback({ Func = "ReforgedAttackMove", Args = { Location = target, Clear = true } }, true)
                WaitFor(function() return GameTick() >= orderAt + 40 end, 30)
                local seen = false
                for _, u in units do
                    for _, c in u:GetCommandQueue() or {} do
                        if c.position and math.abs(c.position[1] - target[1]) < 1 and math.abs(c.position[3] - target[3]) < 1 then seen = true end
                    end
                end
                check("their move order is carried out: the army is theirs again", seen, true)
            end
            SelectUnits(nil)
        end
        -- ([net1] ONLINE_EXTRA(WaitFor, check): a test's own block, defined in front of this file: ui/tests/net1_*.lua)
        local extra = rawget(_G, 'ONLINE_EXTRA')
        if extra then extra(WaitFor, check) end
        check("beat " .. RUN_TO .. " comes", WaitFor(function() return GameTick() >= RUN_TO end, RUN_TO / 10 * 3 + 60), true)
        do local m, a = NET1_STILL(); LOG(string.format("TEST note: the game's tick stood still at most %.1f s (at tick %d)", m, a)) end
        LOG("TEST note: the game ends at tick " .. GameTick())
        LOG(string.format("TEST note: the longest frame was %d ms (at tick %d); %d frames over 250 ms; game speed asked %s",
            longest, longestAt, slow, tostring(GetGameSpeed())))
        WaitFor(function() return false end, 2)
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
    end)
    return
end

-- the front end: no lobby screen, only the starting screen
ForkThread(function()
    check("the launcher's link is up", GpgNetActive(), true)
    local menu = import('/lua/ui/menus/main.lua')
    if ROLE == 'rejoin' then  -- ([supcom-fork] back into a battle under way: no lobby, straight into the catch-up)
        check("the launcher's ReforgedRejoin starts the game", WaitFor(function() return menu.SC64GpgNet and menu.SC64GpgNet.state == 'rejoining' end, 60), true)
        return
    end
    check("the battle's connection is made from the launcher's CreateLobby (no lobby screen)",
        WaitFor(function() return menu.SC64GpgNet and menu.SC64GpgNet.state == 'lobby' end, 60) and menu.SC64GpgNet.direct, true)
    local D = import('/moho64ui/lua/sc64_direct.lua').State
    if ROLE == 'host' then
        check("the host's setup came from its launcher", WaitFor(function() return D.config ~= false end, 30), true)
    else
        check("the setup came from the host's game, through the relay", WaitFor(function() return D.config ~= false end, 90), true)
    end
    if EXPECT == 'cancelled' then
        if ROLE == 'host' then
            check("the host's game finds the other version", WaitFor(function() return D.problem ~= false end, 120), true)
            LOG("TEST note: the problem: " .. tostring(D.problem))
            check("it names the player and what differs", string.find(tostring(D.problem), rawget(_G, 'ONLINE_PROBLEM') or "differs from the host's", 1, true) ~= nil, true)
        end
        -- (the launcher calls the start off and closes this game: the hang guard ends it otherwise)
        WaitFor(function() return false end, 30)
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end
    check("the battle starts", WaitFor(function() return D.launching end, 150), true)
    check("nothing stopped it", D.problem, false)
    -- (the launch makes the game's state: this front end's script ends here)
end)
