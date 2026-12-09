-- Pictures of a big battle for people to look at (ours, 2026-12-08, for the Reddit post): a UEF army with four Fatboys
-- against a Cybran army with two Monkeylords, on Seton's Clutch between the player's start and the enemy's. Run by
--   tools/reforged_tests.ps1 -Test reddit_pictures.lua -Frames <n> -Options 'PicView=h,p,z;PicTarget=fatboys;PicUI=off'
--     -More '--screenshot,<file.png>,--size,1920x1080'
-- (one picture a run: the --screenshot is taken at the last frame). The options:
--   PicView    "heading,pitch,zoom" (radians, radians, map units) of the camera; 0.8,0.55,75 unless given
--   PicTarget  where it looks: center (the battle's middle; the default), fatboys (the Fatboys' middle), home (the
--              commander)
--   PicShift   "a,b": the target moved a along the line from our side to theirs and b across it (map units)
--   PicUI      off: the interface and the life bars hidden (Reforged's own score board and extractor strip stay, at
--              the top: take the picture 160 pixels taller and cut that off)
--   PicBig     on: about a thousand more units a side behind the lines (give UnitCap=4000)
--   PicPauseAt game seconds: the game paused then, so a later last frame still shows that moment
-- The armies are made through the test callback TestSpawn (tools/reforged_tests.ps1's scratch fixes, cheats only).
ForkThread(function()
    WaitSeconds(3)
    local cdr = GetArmyAvatars()[1]
    if not cdr then LOG("TEST FAIL: no commander") return end
    local home = cdr:GetPosition()
    -- the line from our start (672.5, 346.5) to the enemy's (357.5, 673.5), along the land between them
    local d = { -0.694, 0.720 }
    local p = { 0.720, 0.694 }
    local C = { home[1] + 70 * d[1], home[3] + 70 * d[2] }
    local yawUs, yawThem = math.atan2(d[1], d[2]), math.atan2(-d[1], -d[2])
    -- a row of count units across the line, along at a (negative: our side), step s apart, attack-moving `go` along it
    local function row(army, bp, count, at, s, go, yaw)
        local w = (count - 1) * s
        local x = C[1] + at * d[1] - w / 2 * p[1]
        local z = C[2] + at * d[2] - w / 2 * p[2]
        SimCallback({ Func = 'TestSpawn', Args = { army = army, bp = bp, x = x, z = z, count = count, dx = s * p[1], dz = s * p[2],
            yaw = yaw, tox = x + go * d[1], toz = z + go * d[2] } })
    end
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local opts = (info and info.Options) or {}
    -- power for ours, behind the commander (the Fatboys' shields: no "out of energy" notice in the pictures)
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'ueb1301', x = home[1] - 40 * d[1] - 30 * p[1], z = home[3] - 40 * d[2] - 30 * p[2],
        count = opts.PicBig == 'on' and 6 or 3, dx = 12 * p[1], dz = 12 * p[2] } })
    -- ours (UEF): Pillars and Titans in front, Percivals, then the Fatboys, gunships over them
    row(1, 'uel0202', 10, -12, 4, 40, yawUs)
    row(1, 'uel0303', 16, -18, 3.5, 40, yawUs)
    row(1, 'xel0305', 8, -26, 6, 40, yawUs)
    row(1, 'uel0401', 4, -42, 17, 30, yawUs)
    row(1, 'uea0203', 8, -50, 6, 60, yawUs)
    -- theirs (Cybran): Rhinos and Loyalists in front, Bricks, then the Monkeylords, gunships over them
    row(3, 'url0202', 14, 30, 3.5, -40, yawThem)
    row(3, 'url0303', 16, 36, 3.5, -40, yawThem)
    row(3, 'xrl0305', 10, 44, 5, -40, yawThem)
    row(3, 'url0402', 2, 58, 28, -40, yawThem)
    row(3, 'ura0203', 8, 66, 6, -70, yawThem)
    -- PicBig=on: the scale, many more rows behind both lines (about a thousand units a side; the lobby option UnitCap
    -- must allow it)
    if opts.PicBig == 'on' then
        local ours = { 'uel0303', 'uel0202', 'xel0305', 'uel0303' }
        local theirs = { 'url0303', 'url0202', 'xrl0305', 'url0303' }
        for k = 1, 24 do
            row(1, ours[math.mod(k, 4) + 1], 40, -56 - 5 * k, 3, 130, yawUs)
            row(3, theirs[math.mod(k, 4) + 1], 40, 72 + 5 * k, 3, -130, yawThem)
        end
    end
    WaitSeconds(1)
    UISelectionByCategory("EXPERIMENTAL", false, false, false, false)
    local fatboys = GetSelectedUnits() or {}
    SelectUnits({})
    LOG("TEST ok: the armies made; Fatboys: " .. table.getn(fatboys))

    local view = { 0.8, 0.55, 75 }
    if opts.PicView then
        local i = 1
        for v in string.gfind(opts.PicView, "[^,]+") do view[i] = tonumber(v) i = i + 1 end
    end
    local shift = { 0, 0 }
    if opts.PicShift then
        local i = 1
        for v in string.gfind(opts.PicShift, "[^,]+") do shift[i] = tonumber(v) i = i + 1 end
    end
    local target = opts.PicTarget or 'center'
    local pauseAt = tonumber(opts.PicPauseAt or '')
    if opts.PicUI == 'off' then
        local ok, err = pcall(function() import('/lua/ui/game/gamemain.lua').HideGameUI() end)
        LOG("TEST note: the interface hidden: " .. tostring(ok) .. " " .. tostring(err or ''))
        ConExecute('UI_RenderUnitBars false')  -- (the life bars put away; Reforged's own panels stay: crop them off)
    end
    LOG(string.format("TEST note: the view %.2f %.2f %.0f on %s, shift %.0f %.0f, pause at %s", view[1], view[2], view[3], target,
        shift[1], shift[2], tostring(pauseAt)))

    local function middle(units)
        local sx, sy, sz, n = 0, 0, 0, 0
        for _, u in units do
            local ok, q = pcall(function() return u:GetPosition() end)
            if ok and q then sx, sy, sz, n = sx + q[1], sy + q[2], sz + q[3], n + 1 end
        end
        if n > 0 then return { sx / n, sy / n, sz / n } end
    end
    local paused = false
    for i = 1, 6000 do
        local at
        if target == 'fatboys' then at = middle(fatboys)
        elseif target == 'home' then at = home
        end
        local fp = at or middle(fatboys) or home
        local look = at or { C[1], fp[2], C[2] }
        local pos = { look[1] + shift[1] * d[1] + shift[2] * p[1], look[2], look[3] + shift[1] * d[2] + shift[2] * p[2] }
        local ok, err = pcall(function() GetCamera('WorldCamera'):SnapTo(pos, { view[1], view[2], 0 }, view[3]) end)
        if not ok then LOG("TEST note: the camera: " .. tostring(err)) break end
        local t = GetGameTimeSeconds()
        if math.mod(i, 20) == 1 then LOG(string.format("TEST note: step %d, game time %.1f s, Fatboys alive %d", i, t, table.getn(fatboys))) end
        if pauseAt and not paused and t >= pauseAt then
            SessionRequestPause()
            paused = true
            LOG(string.format("TEST note: paused for the picture at game time %.1f s", t))
        end
        WaitSeconds(0.1)
    end
end)
