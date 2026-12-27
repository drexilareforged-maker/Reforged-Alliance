-- [score151] (TODO 151, 2026-12-27) the Survival result with a score above 2,147,483,647: the log's line and the text. TEST ONLY.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(1)
    local R = import('/moho64ui/reforged/rsurv.lua')
    local lines = {}
    local LogBefore = LOG
    local env = getfenv(R.Result)
    env.LOG = function(...) table.insert(lines, tostring(arg[1])); LogBefore(unpack(arg)) end
    R.Result({ rounds = 199, round = 200, seconds = 52062, score = 5000000000, mode = 'ranked', seed = '7', ended = 'dead' })
    env.LOG = nil
    local found
    for _, l in lines do local _, _, s = string.find(l, 'Survival result: .-score=(%S+)'); found = found or s end
    check("the log's result line has the whole score", found, '5000000000')
    local shown = table.concat(R.State.endLines or {}, ' ')
    check("the text shows it", string.find(shown, '5000000000', 1, true) ~= nil, true)
    LOG("TEST done: " .. failed .. " failed (rsurv_score151)")
end)
