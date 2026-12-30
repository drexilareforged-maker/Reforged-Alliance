-- TODO 281: a replay whose battle has script errors, jumped back in twice (the form and the ways of ui/tests/rewind.lua).
-- The text of a simulation thread's error was kept with the OS thread but its memory lay in the replay's simulation block
-- (src/core/sim_heap.h); a jump back puts that block back to an earlier state, so every later step of a script thread
-- wrote into memory that was not the text's any more, and the program aborted when it closed ("simheap: Free of a pointer
-- that is not a block"); leaving such a replay for the menu took the block away altogether, and the menu's next script
-- step crashed, a jump back or not. So the last check is the program's own exit code, which ui/tests/rewerr281.py reads:
-- it records the battle (rewerr281_sim.lua makes the errors, at beats 2000, 3500 and 4000), then starts this file:
--   py -3.12 ui/tests/rewerr281.py --exe <moho64ui.exe> --game <the original game's folder> --out <a new folder> --kind short
-- The way: forward to 4500 (the save point is at 3000), back to 3300, on past 3600 (the error at 3500 again), forward to
-- 4500, back to 3300 a second time (no error follows: the text left over is the one whose memory the jump took away), out
-- to the menu, the same replay once more from the menu, the end. The simulation's state lines at 3300, 3600 and 4100 must
-- each time be those of the first run.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local file = (GetCommandLineArg("/replay", 1) or {})[1]
local far, back, later, last = 4500, 3300, 3600, 4100
local key = "moho64ui_test_rewerr281"
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function WaitFor(cond, frames)
    for i = 1, frames do
        if cond() then return true end
        WaitFrames(1)
    end
    return cond() and true or false
end
local function seeking() local s = moho64ui_ReplayTimeline() return s and s.seeking end
local function lands(what, beat)
    WaitFrames(2)
    check(what .. " lands", WaitFor(function() return not seeking() end, 20000), true)
    check(what .. ": at its beat", math.abs(GameTick() - beat) <= 3, true)
end
local function note(v)
    SetPreference(key, v)
    SavePreferences()
end
local function done()
    note(nil)
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end

if not rawget(_G, "SessionIsActive") or not SessionIsActive() then
    -- (the second time here: back from the replay, SetPreference's phase "menu")
    local n = GetPreference(key)
    if n and n.phase == "menu" then
        failed = n.failed
        LOG("TEST note: back in the menu")
        n.phase = "again"
        note(n)
    else
        note(nil)
    end
    ForkThread(function()
        WaitSeconds(1)
        if not file or not LaunchReplaySession(file) then
            check("the replay starts", false, true)
            done()
        end
    end)
    return
end

local Timeline = import("/moho64ui/lua/timeline.lua")

local function jumpBack(n)
    n.phase = n.phase + 1
    n.failed = failed
    note(n)
    moho64ui_ReplayWatchForTests({ back, later, last })
    local ok, why = Timeline.Seek(back)
    if not ok then
        check("jump back " .. n.phase .. " is taken (" .. tostring(why) .. ")", false, true)
        done()
    end
end
local function same(n, what, beat)
    local lines = moho64ui_ReplayWatchedForTests() or {}
    check(what .. ": the state at " .. beat .. " is the first run's", lines[beat] ~= nil and lines[beat] == n["line" .. beat], true)
end

ForkThread(function()
    local n = GetPreference(key)
    if not n then  -- the first interface
        check("the bar is made", WaitFor(function() return Timeline.State.created end, 300), true)
        moho64ui_ReplayWatchForTests({ back, later, last })
        check("a jump forward is taken", moho64ui_ReplaySeek(far), true)
        lands("the jump forward", far)
        local lines = moho64ui_ReplayWatchedForTests() or {}
        check("the state lines are taken", lines[back] ~= nil and lines[later] ~= nil and lines[last] ~= nil, true)
        jumpBack({ phase = 0, line3300 = lines[back], line3600 = lines[later], line4100 = lines[last] })
        return
    end
    failed = n.failed or 0
    if n.phase == "again" then
        check("the replay plays again from the menu", WaitFor(function() return GameTick() > 20 end, 3000), true)
        done()
        return
    end
    local what = "jump back " .. n.phase
    lands(what, back)
    check(what .. " is counted", moho64ui_ReplayTimeline().jumpsBack, n.phase)
    if n.phase == 1 then
        check("on past the error", moho64ui_ReplaySeek(later + 10), true)
        lands("the way on", later + 10)
        same(n, what, back)
        same(n, what, later)
        check("forward again", moho64ui_ReplaySeek(far), true)
        lands("the second way forward", far)
        same(n, what, last)
        jumpBack(n)
        return
    end
    check("a little further", moho64ui_ReplaySeek(back + 50), true)
    lands("the last way on", back + 50)
    same(n, what, back)
    n.phase = "menu"
    n.failed = failed
    note(n)
    ExitGame()
end)
