-- (TEST ONLY, TODO 305) See drag305_body.lua, put in front of this file by the runner (cat body test > one file).
ForkThread(function()
    WaitSeconds(6)
    local failed = 0
    local function check(what, got, want)
        if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
    end
    DRAG305(check, function(s) LOG("TEST note: " .. s) end)
    LOG("TEST done: " .. failed .. " failed") ExitApplication()
end)
