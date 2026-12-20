-- [wishes2, PR-61] A skirmish with no AI in it (the host alone), in the front end's lobby and then in the game it starts.
--   moho64ui --init <init.lua> --prefs <a copy> --stage frontend --lua ui/tests/wishes2_noai_lobby.lua
--            --game-lua ui/tests/wishes2_noai_lobby.lua --frames 20000 --log out.log
-- (tools: run_test60.ps1 -Frontend -More '--game-lua,<this file>'.) Every check logs "TEST ok ..." or "TEST FAIL ...";
-- the last line is "TEST done: <n> failed".
-- Reforged: the host alone, Victory Condition at its default (Assassination): Launch sets Sandbox, says so in the chat and
-- the game starts, goes on for 25 seconds (a lone army's win would come after 15) and is not over. With an AI in slot 2
-- the Victory Condition is left as it is. Vanilla (the lobby option ReforgedMode): the original's refusal stays.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

if rawget(_G, "SessionIsActive") and SessionIsActive() then
    ForkThread(function()
        WaitFrames(5)
        local wanted = GetFrontEndData('wishes2_noai') or {}
        failed = wanted.failed or 0
        if failed > 0 then LOG("TEST note: " .. failed .. " failed in the front end") end
        local info = SessionGetScenarioInfo()
        check("the game's Victory Condition is Sandbox", info.Options.Victory, 'sandbox')
        local armies = 0
        for _, a in GetArmiesTable().armiesTable do
            if not a.civilian then armies = armies + 1 end
        end
        check("one army in the game", armies, 1)
        local waited = 0
        while GetGameTimeSeconds() < 25 and waited < 120 do
            WaitSeconds(1)
            waited = waited + 1
        end
        check("the game ran 25 seconds", GetGameTimeSeconds() >= 25, true)
        check("the lone army's game is not over", SessionIsGameOver(), false)
        SetFrontEndData('wishes2_noai', nil)
        LOG("TEST done: " .. failed .. " failed")
    end)
    return
end

local function upvalue(fn, name)
    for i = 1, 200 do
        local n, v = debug.getupvalue(fn, i)
        if not n then break end
        if n == name then return v end
    end
end
local function click(x, y)
    moho64ui_MouseMove(x, y)
    WaitFrames(3)
    moho64ui_MouseButton("Left", true, x, y)
    WaitFrames(2)
    moho64ui_MouseButton("Left", false, x, y)
    WaitFrames(3)
end
local function clickOn(c)
    click(math.floor((c.Left() + c.Right()) / 2), math.floor((c.Top() + c.Bottom()) / 2))
end
local function topRow(list)
    local _, _, top = string.find(moho64ui_Describe(list), "top (%d+)")
    return tonumber(top) or 0
end
local function clickRow(list, row)
    local h = list:GetRowHeight()
    local lines = math.max(1, math.floor(list.Height() / h))
    for i = 1, list:GetItemCount() do
        local top = topRow(list)
        if row < top then moho64ui_MouseWheel(list.Left() + 20, list.Top() + 2, 1)
        elseif row >= top + lines then moho64ui_MouseWheel(list.Left() + 20, list.Top() + 2, -1)
        else break end
    end
    click(list.Left() + 20, list.Top() + (row - topRow(list)) * h + math.floor(h / 2))
end
local function pick(combo, text)
    clickOn(combo)
    local list = combo._list
    local seen = {}
    for r = 0, list:GetItemCount() - 1 do
        seen[table.getn(seen) + 1] = list:GetItem(r)
        if list:GetItem(r) == text then
            clickRow(list, r)
            return true
        end
    end
    LOG("TEST note: no '" .. text .. "' among: " .. table.concat(seen, " | "))
    clickOn(combo)
    return false
end
local function count(t)
    local n = 0
    for _, v in t do if v then n = n + 1 end end
    return n
end

ForkThread(function()
    WaitFrames(3)
    local lobby = import('/lua/ui/lobby/lobby.lua')
    lobby.CreateLobby('None', 0, 'Tester', nil, nil, GetFrame(0), function() end)
    lobby.HostGame("Tester's Skirmish", '/maps/SCMP_009/SCMP_009_scenario.lua', true)
    WaitFrames(30)
    local GUI = upvalue(lobby.AddChatText, 'GUI')
    local gameInfo = upvalue(lobby.EveryoneHasEstablishedConnections, 'gameInfo')
    check("the lobby is up", type(GUI) == 'table' and type(gameInfo) == 'table' and GUI.slots ~= nil, true)
    local slots = GUI.slots
    check("one human in one slot, the others open", count(gameInfo.PlayerOptions), 1)
    check("the Victory Condition starts as Assassination", gameInfo.GameOptions.Victory, 'demoralization')
    check("a Reforged game", gameInfo.GameOptions.ReforgedMode ~= 'vanilla', true)
    local solo = lobby.SC64VersionCheck and lobby.SC64VersionCheck.SoloLaunch

    -- Vanilla: the original's refusal (Launch does nothing, the Victory Condition is left)
    lobby.SetGameOption('ReforgedMode', 'vanilla')
    WaitFrames(3)
    GUI.launchGameButton.OnClick(GUI.launchGameButton)
    WaitSeconds(2)
    check("Vanilla: still in the lobby after Launch", GUI.launchGameButton ~= nil and not IsDestroyed(GUI.launchGameButton), true)
    check("Vanilla: the Victory Condition is left", gameInfo.GameOptions.Victory, 'demoralization')
    lobby.SetGameOption('ReforgedMode', 'reforged')
    WaitFrames(3)

    -- an AI in slot 2: the Victory Condition is left (the lobby's own check is happy with two armies)
    local me = upvalue(lobby.EveryoneHasEstablishedConnections, 'localPlayerID')
    lobby.HostTryAddPlayer(me, 2, 'Easy AI', false, 'easy', false, false, false)
    WaitFrames(10)
    check("two armies", count(gameInfo.PlayerOptions), 2)
    check("with an AI the lone-army rule is not used", solo and tostring(solo()) or "no SoloLaunch", "false")
    check("with an AI the Victory Condition is left", gameInfo.GameOptions.Victory, 'demoralization')
    -- the slot open again
    lobby.HostRemoveAI(2)
    WaitFrames(5)
    check("one army again", count(gameInfo.PlayerOptions), 1)

    -- the host alone, Reforged: Launch
    SetFrontEndData('wishes2_noai', {failed = failed})
    GUI.launchGameButton.OnClick(GUI.launchGameButton)
    WaitSeconds(12)
    -- (a launch that happened replaces this state; being here means it did not)
    check("the game starts with no AI in the slots", false, true)
    LOG("TEST done: " .. failed .. " failed")
end)
