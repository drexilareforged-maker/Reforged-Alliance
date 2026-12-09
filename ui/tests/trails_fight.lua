-- [trails] Shot trails in a fight, measured and pictured (ours, 2026-12-09: a player's report on the live game, ui-50: "a
-- bright whitish streak a few tank-lengths long hanging in the air at an odd angle" over a line of Strikers firing, "this
-- happens with t1 seraphim arty too", and long straight pale-yellow lines, some doubled, from Pillars to their targets and
-- beyond, like beams). Run by work/trails/run_test.ps1 -Test trails_fight.lua -Window -Callbacks -ThreeArmies (a live
-- window that is never shown; the test callbacks' TestSpawn). The game options say what fights:
--   TrailsUnit    the player's unit (uel0201, the Striker), TrailsCount how many (6), in a row north to south
--   TrailsEnemy   what they fire at (url0107), TrailsEnemyCount (4), TrailsEnemyAt map units east of them (30)
--   TrailsView    the camera: "heading,pitch,zoom" (radians, radians, map units; 1.57, 0.9, 40)
--   TrailsLookAt  where it looks, from the player's row (0) to the enemy's (1): 0.5
--   TrailsWith    more of the player's, "bp:count", a row behind (a mobile shield: "uel0307:2")
--   TrailsShots   the camera steps (tenths of a second) at which a picture is taken ("60,61,62,63,64,90")
--   TrailsPictures where the pictures go (a path and the first part of the files' names; none: no pictures)
--   TrailsSteps   how many steps it runs (150), then says what it measured and ends the run
-- Each step the trails the last frame drew are read (moho64ui_TrailsForTests: render/ribbons.cpp) and each is checked
-- against its own blueprint: the band drawn no longer than its life at its emitter's speed (and a frame's way more), no
-- single step of it whose ends were laid more than a beat and a half apart, no sharp turn in it, no wider than its file's Size (or 3 pixels, where that
-- is less than a pixel: the tracer look's floor), none drawn on after its emitter stopped moving. What
-- fails is noted (TEST note: odd ...), and at the end a line for each trail file and unit: the most of each measure.
ForkThread(function()
    WaitSeconds(4)
    local cdr = GetArmyAvatars()[1]
    if not cdr then LOG("TEST FAIL: no commander") return end
    if not moho64ui_TrailsForTests or not loadstring then LOG("TEST FAIL: no moho64ui_TrailsForTests (not a build with the trails' measures)") return end
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local o = (info and info.Options) or {}
    local unit = o.TrailsUnit or 'uel0201'
    local count = tonumber(o.TrailsCount or '') or 6
    local enemy = o.TrailsEnemy or 'url0107'
    local enemyCount = tonumber(o.TrailsEnemyCount or '') or 4
    local enemyAt = tonumber(o.TrailsEnemyAt or '') or 30
    local view = { 1.57, 0.9, 40 }
    if o.TrailsView then
        local i = 1
        for v in string.gfind(o.TrailsView, "[^,]+") do view[i] = tonumber(v) i = i + 1 end
    end
    local shots = {}
    for v in string.gfind(o.TrailsShots or "60,61,62,63,64,90", "[^,]+") do shots[tonumber(v)] = true end
    local pictures = o.TrailsPictures
    local steps = tonumber(o.TrailsSteps or '') or 150
    local home = cdr:GetPosition()
    local at = { home[1] + 16, home[2], home[3] + 20 }
    -- (each side a row north to south, 3 apart, told to attack-move to the other's place)
    local z0, ez0 = at[3] - (count - 1) * 1.5, at[3] - (enemyCount - 1) * 1.5
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = unit, x = at[1], z = z0, count = count, dx = 0, dz = 3, yaw = 1.57,
        tox = at[1] + enemyAt, toz = z0 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 3, bp = enemy, x = at[1] + enemyAt, z = ez0, count = enemyCount, dx = 0, dz = 3, yaw = -1.57,
        tox = at[1], toz = ez0 } })
    if o.TrailsWith then  -- ("bp:count": more of the player's, a row 4 behind, as the others told to attack-move)
        local _, _, bp, n = string.find(o.TrailsWith, "^([^:]+):?(%d*)")
        n = tonumber(n) or 2
        SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = bp, x = at[1] - 4, z = at[3] - (n - 1) * 3, count = n, dx = 0, dz = 6, yaw = 1.57,
            tox = at[1] + enemyAt - 4, toz = at[3] - (n - 1) * 3 } })
    end
    LOG(string.format("TEST note: %d %s at %.0f, %.0f; %d %s %d east; the view %.2f %.2f %.0f", count, unit, at[1], at[3],
        enemyCount, enemy, enemyAt, view[1], view[2], view[3]))
    moho64ui_TrailsForTests()  -- (the measuring starts)
    local middle = { at[1] + enemyAt * (tonumber(o.TrailsLookAt or '') or 0.5), home[2], at[3] }
    local worst = {}   -- by file and label: the most of each measure
    local odd, oddSaid = 0, 0
    local seen = 0
    local lastAt, frameSteps = GetGameTimeSeconds(), {}  -- (the game time between the last few reads: a slow frame's)
    for i = 1, steps do
        local now = GetGameTimeSeconds()
        table.insert(frameSteps, now - lastAt) lastAt = now
        if table.getn(frameSteps) > 6 then table.remove(frameSteps, 1) end
        local slowest = 0
        for _, d in frameSteps do slowest = math.max(slowest, d) end
        GetCamera('WorldCamera'):SnapTo(middle, { view[1], view[2], 0 }, view[3])
        if shots[i] and pictures then
            moho64ui_CaptureForTests(pictures .. "_" .. i .. ".png")
        end
        local text = moho64ui_TrailsForTests()
        local f = text and loadstring("return " .. text)
        local list = f and f() or {}
        for _, t in list do
            seen = seen + 1
            local _, _, shell, by = string.find(t.label or "", "^([^|]*)|([^|]*)")
            local key = (t.file or "?") .. " on " .. (shell or "?") .. " of " .. (by or "?")
            local w = worst[key]
            if not w then
                w = { shown = 0, longest = 0, turn = 0, widestPx = 0, widest = 0, speed = 0, life = t.life, size = t.size, n = 0, ids = {}, hot = t.hot, hair = t.hair }
                worst[key] = w
            end
            if not w.ids[t.id] then w.ids[t.id] = true w.n = w.n + 1 end
            w.shown = math.max(w.shown, t.shown)
            w.longest = math.max(w.longest, t.longest)
            w.turn = math.max(w.turn, t.turn)
            w.widestPx = math.max(w.widestPx, t.widestPx)
            w.widest = math.max(w.widest, t.widest)
            w.speed = math.max(w.speed, t.speed)
            -- its own measure: the band no longer than its life at its speed, and a frame's way (a 20th of a second)
            local speed = math.max(t.speed, 1)
            local should = t.life * speed + speed * 0.05 + 0.3
            local why = nil
            if t.shown > should * 1.3 then why = string.format("drawn %.2f long, its life at its speed %.2f", t.shown, should) end
            -- (a step's two ends laid more than a beat and a half apart: a place missed; a long step between two frames close
            -- in time is the shell's speed at a slow frame rate, not a fault)
            local apart = math.abs((t.longestAges[1] or 0) - (t.longestAges[2] or 0)) * t.life
            -- (a beat and a half, or the slowest of the last frames and half a beat: a frame that took longer than a beat lays
            -- its places that far apart)
            if not why and t.longest > 0.3 and apart > math.max(0.15, slowest + 0.05) then why = string.format("a step %.2f long, its ends %.2f s apart", t.longest, apart) end
            if not why and t.turn > 35 then why = string.format("turns %.0f degrees", t.turn) end
            -- (and no wider than its file says, or than a few pixels where that is under one: a tracer's floor at its head)
            if not why and t.widest > t.size * 1.1 + 0.002 and t.widestPx > 3 then why = string.format("drawn %.3f wide (%.1f px), its file %.3f", t.widest, t.widestPx, t.size) end
            if not why and not t.stopped and t.shown > 0.05 and t.sinceMoved > 0.4 then why = string.format("drawn %.2f, not moved for %.2f s", t.shown, t.sinceMoved) end
            if why then
                odd = odd + 1
                if oddSaid < 60 then
                    oddSaid = oddSaid + 1
                    LOG(string.format("TEST note: odd at step %d: %s (%s): %s; size %.3f life %.2f speed %.1f, %d places, age %.2f, %s%s; widest %.3f (%.1f px); longest from %.1f %.1f %.1f to %.1f %.1f %.1f, ages %.2f %.2f; frames moved %d, absent %d, hidden %d",
                        i, t.file or "?", t.label or "?", why, t.size, t.life, t.speed, t.points, t.age, t.stopped and "stopped" or "moving",
                        t.hot and ", hot" or (t.hair and ", hair" or ""), t.widest, t.widestPx,
                        t.longestFrom[1], t.longestFrom[2], t.longestFrom[3], t.longestTo[1], t.longestTo[2], t.longestTo[3],
                        t.longestAges[1], t.longestAges[2], t.moved or -1, t.notHere or -1, t.hiddenFrames or -1))
                    if t.places then
                        local s = ""
                        for _, p in t.places do s = s .. string.format(" (%.2f %.2f %.2f a%.2f)", p[1], p[2], p[3], p[4]) end
                        LOG(string.format("TEST note:   places%s head %.2f %.2f %.2f", s, t.headAt[1], t.headAt[2], t.headAt[3]))
                    end
                end
            end
        end
        WaitSeconds(0.1)
    end
    local keys = {}
    for k in worst do table.insert(keys, k) end
    table.sort(keys)
    for _, k in keys do
        local w = worst[k]
        LOG(string.format("TEST note: trail %s: %d trails; size %.3f, life %.2f s%s; at most: drawn %.2f long, a step %.2f, a turn %.0f deg, %.3f wide (%.1f px), speed %.1f",
            k, w.n, w.size, w.life, w.hot and ", hot" or (w.hair and ", hair" or ""), w.shown, w.longest, w.turn, w.widest, w.widestPx, w.speed))
    end
    LOG(string.format("TEST note: %d trail rows read, %d odd", seen, odd))
    if seen == 0 then LOG("TEST FAIL: no trail was drawn") end
    LOG("TEST done")
end)
