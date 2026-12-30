-- For ui/tests/rewerr281.lua (TODO 281): joined to the battle's lua/simInit.lua by rewerr281.py, which sets REWERR to
-- "short" or "long" in front of it. Three simulation threads end in an error: one before the replay's save point at beat
-- 3000, two between it and the beat jumped from (4500); the first of those two also runs again after each jump back to
-- 3300. Each text is longer than the one before it, so that the buffer it is kept in is made anew each time.
-- "uifile": no errors; the battle reads a file of the interface as it starts and another at beat 3500, which the program
-- says once a file (src/script/script_state.cpp SayInterfaceRead): its list of those files lay in the block too.
if REWERR == "uifile" then
    local old = BeginSession
    function BeginSession()
        old()
        pcall(doscript, "/lua/productcode.lua", {})
        ForkThread(function()
            WaitTicks(3500)
            pcall(doscript, "/lua/usermusic.lua", {})
        end)
    end
else
    local lengths = REWERR == "long" and { 1000, 200000, 400000 } or { 10, 400, 1200 }
    local at = { 2000, 3500, 4000 }
    local old = BeginSession
    function BeginSession()
        old()
        for i = 1, 3 do
            local n, beat = lengths[i], at[i]
            ForkThread(function()
                WaitTicks(beat)
                error("REWERR " .. beat .. " " .. string.rep("x", n))
            end)
        end
    end
end
