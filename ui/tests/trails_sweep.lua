-- [trails] Every shooting unit's shot trails measured against their blueprints (ours, 2026-12-09, after a player's pictures of
-- the live game ui-50: the Strikers' white streaks at an angle, the Seraphim T1 artillery's, the long yellow lines in a T2
-- fight). Run by work/trails/run_test.ps1 -Test trails_sweep.lua -Window -Callbacks -ThreeArmies (a live window that is never
-- shown; the test callbacks' TestSpawn). Each unit of the list gets a lane of its own, from the commander toward the map's
-- middle: SweepPerLane of it, and SweepAt map units on one target of the third army's to fire at; all are told to attack-move to the other's place, so
-- each fires (an artillery piece from where it stands). The game options say:
--   SweepUnits    the units, by blueprint, separated by commas (one faction's land units and defences, say)
--   SweepPerLane  how many of each (2), SweepGap the lanes' spacing (8), SweepAt how far the targets are (24)
--   SweepTarget   what they fire at (xrl0305, the Brick: lasts, and is no shield that takes the shots)
--   SweepView     the camera: "heading,pitch,zoom" (1.57, 0.95, 70)
--   SweepSteps    how many tenths of a second it runs (300)
--   SweepPicture  a PNG of the view at its 150th step (none: no picture; moho64ui_CaptureForTests)
-- Each tenth of a second the trails the last frame drew are read (moho64ui_TrailsForTests: render/ribbons.cpp) and each is
-- checked against its own blueprint as trails_fight.lua does: no longer than its life at its emitter's speed and a frame's
-- way, no step whose ends were laid more than a beat and a half apart, no turn over 35 degrees, no wider than its file's Size (or 3 pixels, the tracer
-- look's floor where the Size is under a pixel), not drawn on after its emitter stopped. At the end a line for each unit,
-- trail file and shell with the most of each measure beside what its file allows, one for each unit whose shots drew no
-- trail (a beam, a missile without one, or it never fired), and the count of odd trails: "TEST note: sweep: ... 0 odd".
ForkThread(function()
    WaitSeconds(4)
    local cdr = GetArmyAvatars()[1]
    if not cdr then LOG("TEST FAIL: no commander") return end
    if not moho64ui_TrailsForTests or not loadstring then LOG("TEST FAIL: no moho64ui_TrailsForTests (not a build with the trails' measures)") return end
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local o = (info and info.Options) or {}
    local units = {}
    for v in string.gfind(o.SweepUnits or "uel0201,uel0202,uel0103,xsl0103", "[^,]+") do table.insert(units, v) end
    local perLane = tonumber(o.SweepPerLane or '') or 2
    local gap = tonumber(o.SweepGap or '') or 8
    local far = tonumber(o.SweepAt or '') or 24
    local target = o.SweepTarget or 'xrl0305'
    local view = { 1.57, 0.95, 70 }
    if o.SweepView then
        local i = 1
        for v in string.gfind(o.SweepView, "[^,]+") do view[i] = tonumber(v) i = i + 1 end
    end
    local steps = tonumber(o.SweepSteps or '') or 300
    local home = cdr:GetPosition()
    -- (the lanes toward the map's middle from the commander, north to south about it and inside the map; a land map, Open
    -- Palms, by the sweep's runs: on Seton's Clutch most lanes were in the sea)
    local size = (info and info.size) or { 512, 512 }
    local east = home[1] < size[1] * 0.5 and 1 or -1
    local span = (table.getn(units) - 1) * gap
    local x0 = home[1] + 16 * east
    local z0 = math.max(20, math.min(size[2] - 20 - span, home[3] - span * 0.5))
    for n, bp in units do
        local z = z0 + (n - 1) * gap
        SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = bp, x = x0, z = z - (perLane - 1) * 1.5, count = perLane, dx = 0, dz = 3, yaw = 1.57 * east,
            tox = x0 + far * east, toz = z - (perLane - 1) * 1.5 } })
        SimCallback({ Func = 'TestSpawn', Args = { army = 3, bp = target, x = x0 + far * east, z = z, count = 1, yaw = -1.57 * east } })
    end
    LOG(string.format("TEST note: sweep of %d units, %d each, targets %s %d %s, lanes %d apart from %.0f, %.0f", table.getn(units), perLane,
        target, far, east > 0 and "east" or "west", gap, x0, z0))
    moho64ui_TrailsForTests()  -- (the measuring starts)
    local middle = { x0 + far * 0.5 * east, home[2], z0 + span * 0.5 }
    local worst = {}   -- by launcher, file and shell: the most of each measure
    local byUnit = {}  -- by launcher: trails seen
    local odd, oddSaid, seen = 0, 0, 0
    local lastAt, frameSteps = GetGameTimeSeconds(), {}  -- (the game time between the last few reads: a slow frame's)
    for i = 1, steps do
        local now = GetGameTimeSeconds()
        table.insert(frameSteps, now - lastAt) lastAt = now
        if table.getn(frameSteps) > 6 then table.remove(frameSteps, 1) end
        local slowest = 0
        for _, d in frameSteps do slowest = math.max(slowest, d) end
        GetCamera('WorldCamera'):SnapTo(middle, { view[1], view[2], 0 }, view[3])
        if o.SweepPicture and i == 150 and moho64ui_CaptureForTests then moho64ui_CaptureForTests(o.SweepPicture) end
        local text = moho64ui_TrailsForTests()
        local f = text and loadstring("return " .. text)
        local list = f and f() or {}
        for _, t in list do
            seen = seen + 1
            local _, _, shell, by = string.find(t.label or "", "^([^|]*)|([^|]*)")
            by = by or "?"
            local key = by .. " " .. (t.file or "?") .. " on " .. (shell or "?")
            local w = worst[key]
            if not w then
                w = { shown = 0, longest = 0, turn = 0, widestPx = 0, widest = 0, speed = 0, allowed = 0, hotShown = 0, life = t.life, size = t.size, n = 0, odd = 0,
                      ids = {}, hot = t.hot, hair = t.hair }
                worst[key] = w
            end
            byUnit[by] = (byUnit[by] or 0) + 1
            if not w.ids[t.id] then w.ids[t.id] = true w.n = w.n + 1 end
            local speed = math.max(t.speed, 1)
            local should = t.life * speed + speed * 0.05 + 0.3
            w.shown = math.max(w.shown, t.shown)
            w.longest = math.max(w.longest, t.longest)
            w.turn = math.max(w.turn, t.turn)
            w.widestPx = math.max(w.widestPx, t.widestPx)
            w.widest = math.max(w.widest, t.widest)
            w.speed = math.max(w.speed, t.speed)
            w.allowed = math.max(w.allowed, should)
            -- (the part drawn in a tracer's heat: a build before 2026-12-09's [trails] drew a hot trail's whole length so)
            w.hotShown = math.max(w.hotShown, t.hotShown or (t.hot and t.shown or 0))
            local why = nil
            if t.shown > should * 1.3 then why = string.format("drawn %.2f long, its life at its speed %.2f", t.shown, should) end
            -- (a step's two ends laid more than a beat and a half apart: a place missed; a long step between two frames close
            -- in time is the shell's speed at a slow frame rate, not a fault)
            local apart = math.abs((t.longestAges[1] or 0) - (t.longestAges[2] or 0)) * t.life
            -- (a beat and a half, or the slowest of the last frames and half a beat: a frame that took longer than a beat lays
            -- its places that far apart)
            if not why and t.longest > 0.3 and apart > math.max(0.15, slowest + 0.05) then why = string.format("a step %.2f long, its ends %.2f s apart", t.longest, apart) end
            if not why and t.turn > 35 then why = string.format("turns %.0f degrees", t.turn) end
            if not why and t.widest > t.size * 1.1 + 0.002 and t.widestPx > 3 then why = string.format("drawn %.3f wide (%.1f px), its file %.3f", t.widest, t.widestPx, t.size) end
            if not why and not t.stopped and t.shown > 0.05 and t.sinceMoved > 0.4 then why = string.format("drawn %.2f, not moved for %.2f s", t.shown, t.sinceMoved) end
            if why then
                odd = odd + 1
                w.odd = w.odd + 1
                if oddSaid < 40 then
                    oddSaid = oddSaid + 1
                    LOG(string.format("TEST note: odd at step %d: %s (%s): %s; size %.3f life %.2f speed %.1f, %d places, age %.2f, %s%s",
                        i, t.file or "?", t.label or "?", why, t.size, t.life, t.speed, t.points, t.age, t.stopped and "stopped" or "moving",
                        t.hot and ", hot" or (t.hair and ", hair" or "")))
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
        LOG(string.format("TEST note: sweep row %s: %d trails, %d odd; size %.3f, life %.2f s%s; at most drawn %.2f long (allowed %.2f), %.2f of it in the heat, a step %.2f, a turn %.0f deg, %.3f wide (%.1f px), speed %.1f",
            k, w.n, w.odd, w.size, w.life, w.hot and ", hot" or (w.hair and ", hair" or ""), w.shown, w.allowed * 1.3, w.hotShown, w.longest, w.turn, w.widest, w.widestPx, w.speed))
    end
    local fired = 0
    for _, bp in units do
        if byUnit[bp] then fired = fired + 1 else LOG("TEST note: sweep: no trail seen from " .. bp .. " (a beam, a missile without one, or it did not fire)") end
    end
    LOG(string.format("TEST note: sweep: %d of %d units drew trails, %d trail rows read, %d odd", fired, table.getn(units), seen, odd))
    if seen == 0 then LOG("TEST FAIL: no trail was drawn") end
    LOG("TEST done")
end)
