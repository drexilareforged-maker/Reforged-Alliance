-- [birdsgrass] The birds and the grass beside a T1 tank and a commander, measured and pictured, and the Options' Birds and
-- Grass switches (ours, 2026-12-09, a player's report on the live game ui-50: the birds and the grass drawn too big). Run by
-- work/trails/run_test.ps1 -Test birds_grass.lua -Window -Callbacks (a live window that is never shown; the test callbacks'
-- TestSpawn). A Striker (uel0201) and a UEF commander (uel0001) are put down beside the land flock nearest the player's
-- commander, and the camera looks at them from three heights in turn. The game options say:
--   BGPictures  where the pictures go (a path and the first part of the files' names; none: no pictures; they need the
--               trails fix's moho64ui_CaptureForTests, ui/user/keymap.cpp); each is
--               <prefix>_<zoom>_<n>.png
--   BGZooms     the camera's heights (7,14,32,70: the grass close up from the side, then near, middle and far),
--               BGPitch its pitch at each ("0.3,0.55,0.8,1.0" radians)
--   BGRounds    how many rounds of the three pictures, 8 seconds apart (3)
--   BGExpect    "on", "off", "birds" or "grass": what the profile and the game's mode should have made of the two
--               switches at the start ("on": both on; "birds": the birds on and the grass off; ...); none: not checked
--   BGSwitch    "1": the switches turned off and on again from the console, the world following each at once
--   BGAt        "x,z": put the units there in place of beside the nearest flock (a build without the flocks' list, the
--               earlier one: the place an earlier run found)
--   BGFlock     n: after the rounds, n rounds of pictures with the chosen flock's home in the middle, at the second and
--               third heights (<prefix>_flock_<zoom>_<n>.png); BGFlockAt "x,z" that home (a build without the list)
-- Each picture's line: the camera's height, the flock's kind, state and distance, how many birds the last frame drew, and the
-- sizes in map units: the birds' wingspans (each kind's, and the least the pixel floor gives at that height), the grass's
-- tallest blade and plant, beside the tank's (0.7 x 0.5 x 0.9) and the commander's (1 x 2 x 0.7) blueprint sizes.
-- The last line is "TEST done: <n> failed".
ForkThread(function()
    local failed = 0
    local function check(what, got, want)
        if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
    end
    WaitSeconds(4)
    local cdr = GetArmyAvatars()[1]
    if not cdr then LOG("TEST FAIL: no commander") LOG("TEST done: 1 failed") return end
    if not moho64ui_DeviceState or not moho64ui_Looks then LOG("TEST FAIL: no moho64ui_DeviceState / moho64ui_Looks") LOG("TEST done: 1 failed") return end
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local o = (info and info.Options) or {}
    local zooms = {}
    for v in string.gfind(o.BGZooms or "7,14,32,70", "[^,]+") do table.insert(zooms, tonumber(v)) end
    local pitches = {}
    for v in string.gfind(o.BGPitch or "0.3,0.55,0.8,1.0", "[^,]+") do table.insert(pitches, tonumber(v)) end
    local function Pitch(i) return pitches[i] or pitches[table.getn(pitches)] or 1.0 end
    local pitch = Pitch(3)
    local rounds = tonumber(o.BGRounds or '') or 3
    local pictures = o.BGPictures
    local function World()
        local s = moho64ui_DeviceState()
        return s and s.world or {}
    end
    local w = World()
    local looks = moho64ui_Looks()
    LOG(string.format("TEST note: at the start: Looks birds %s grass %s; the world's wildlife %s groundCover %s; the game %s",
        tostring(looks.birds), tostring(looks.grass), tostring(w.wildlife), tostring(w.groundCover), tostring(o.ReforgedMode or 'reforged')))
    if o.BGExpect then
        local wantBirds = o.BGExpect == "on" or o.BGExpect == "birds"
        local wantGrass = o.BGExpect == "on" or o.BGExpect == "grass"
        check("Birds as the profile and the game's mode say (" .. o.BGExpect .. ")", looks.birds, wantBirds)
        check("Grass likewise", looks.grass, wantGrass)
        check("the world's birds follow", w.wildlife, wantBirds)
        check("the world's grass follows", w.groundCover, wantGrass)
    end
    -- the land flock (kinds 0-2; gulls keep to the water) nearest the commander that is aloft and at least 60 from it (the
    -- commander's warp-in is a noise that sends the flocks near it off for half a minute); else the nearest
    local home = cdr:GetPosition()
    local near, nearAt, best = nil, 1e9, 1e9
    for _, f in (w.flocks or {}) do
        local d = math.sqrt((f.x - home[1]) * (f.x - home[1]) + (f.z - home[3]) * (f.z - home[3]))
        local score = d + ((f.state == 1 and d >= 60) and 0 or 1e6)
        if f.kind < 3 and score < best then near, nearAt, best = f, d, score end
    end
    local at = near and { near.x + 8, home[2], near.z } or { home[1] + 10, home[2], home[3] + 10 }
    if o.BGAt then
        local _, _, x, z = string.find(o.BGAt, "^([%d%.%-]+),([%d%.%-]+)$")
        if x then at = { tonumber(x), home[2], tonumber(z) } end
    end
    LOG(string.format("TEST note: %d flocks on the map; the land flock chosen %s, %.0f from the commander; the units at %.0f, %.0f",
        table.getn(w.flocks or {}), near and string.format("kind %d, %d birds, home %.0f %.0f %.0f", near.kind, near.birds, near.x, near.y, near.z) or "none",
        nearAt, at[1], at[3]))
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0201', x = at[1], z = at[3], count = 1, yaw = 0 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0001', x = at[1] + 2.5, z = at[3], count = 1, yaw = 0 } })
    WaitSeconds(1)
    local spans = w.birdSpans or {}
    local function Line(zoom, n)
        local s = World()
        local floor = (s.birdFloorPixels or 0) * (s.pixel or 0) * zoom  -- (the floor at the camera's height, map units)
        local f = nil
        for _, g in (s.flocks or {}) do if near and g.x == near.x and g.z == near.z then f = g end end
        LOG(string.format("TEST note: picture %s at %d, round %d: the flock %s; %d birds of %d flocks in view, %.0f%% of them drawn at this height (about %d); wingspans %s (at least %.3f at this height: %.1f px), fading from %.0f to %.0f; grass blades to %.3f, plants to %.3f (3D plants %.3f), blades drawn %d, plants %d; the tank 0.7 x 0.5 x 0.9, the commander 1 x 2 x 0.7",
            pictures and (pictures .. "_" .. zoom .. "_" .. n .. ".png") or "-", zoom, n,
            f and string.format("state %d (0 resting, 1 aloft, 2 fleeing, 3 landing)", f.state) or "-",
            s.birdsDrawn or -1, s.flocksDrawn or -1, (s.birdsShare or -1) * 100, math.floor((s.birdsDrawn or 0) * (s.birdsShare or 0) + 0.5),
            string.format("%.2f %.2f %.2f %.2f", spans[1] or 0, spans[2] or 0, spans[3] or 0, spans[4] or 0), floor, s.birdFloorPixels or 0,
            s.birdsFadeFrom or 0, s.birdsFadeTo or 0, s.bladeHeight or 0, s.plantTallest or 0, s.modelTallest or 0, s.grassBlades or -1, s.grassPlants or -1))
    end
    for n = 1, rounds do
        for z, zoom in zooms do
            GetCamera('WorldCamera'):SnapTo(at, { 0.6, Pitch(z), 0 }, zoom)
            WaitSeconds(0.6)
            if pictures and moho64ui_CaptureForTests then moho64ui_CaptureForTests(pictures .. "_" .. zoom .. "_" .. n .. ".png") end
            WaitSeconds(0.3)
            Line(zoom, n)
        end
        WaitSeconds(8)
    end
    local fh = near and { near.x, near.z }
    if o.BGFlockAt then
        local _, _, x, z = string.find(o.BGFlockAt, "^([%d%.%-]+),([%d%.%-]+)$")
        if x then fh = { tonumber(x), tonumber(z) } end
    end
    if o.BGFlock and fh and pictures and moho64ui_CaptureForTests then
        -- the chosen flock's home in the middle (an aloft flock wanders within about 30 of it; the units 8 east of it;
        -- BGFlockAt "x,z": that home, for a build without the flocks' list): BGFlock rounds of pictures at the second and
        -- third heights, 3 seconds apart, <prefix>_flock_<zoom>_<n>.png
        for n = 1, tonumber(o.BGFlock) or 4 do
            for z = 2, 3 do
                local zoom = zooms[z] or zooms[1]
                GetCamera('WorldCamera'):SnapTo({ fh[1], home[2], fh[2] }, { 0.6, Pitch(z), 0 }, zoom)
                WaitSeconds(0.6)
                moho64ui_CaptureForTests(pictures .. "_flock_" .. zoom .. "_" .. n .. ".png")
                WaitSeconds(0.3)
                LOG(string.format("TEST note: flock picture %s_flock_%d_%d.png: %d birds of %d flocks in the camera's boxes",
                    pictures, zoom, n, World().birdsDrawn or -1, World().flocksDrawn or -1))
            end
            WaitSeconds(3)
        end
    end
    if o.BGSwitch == "1" then
        -- the switches from the console (as the Options' rows send them): the world follows at once, each alone
        local function Now() local s = World() return s.wildlife, s.groundCover end
        -- (first both on, as the rows turn them on: in a Vanilla game they start off)
        ConExecute("remaster_birds 1")
        ConExecute("remaster_grass 1")
        WaitSeconds(0.5)
        local b0, g0 = Now()
        check("the rows turn both on: the world's birds", b0, true)
        check("... and its grass", g0, true)
        ConExecute("remaster_birds 0")
        WaitSeconds(0.5)
        local b, g = Now()
        check("Birds off: the world's birds off", b, false)
        check("... and its grass as it was", g, true)
        check("... and Looks says so", moho64ui_Looks().birds, false)
        GetCamera('WorldCamera'):SnapTo(at, { 0.6, pitch, 0 }, zooms[3] or zooms[1])
        WaitSeconds(0.6)
        if pictures and moho64ui_CaptureForTests then moho64ui_CaptureForTests(pictures .. "_birdsoff.png") end
        WaitSeconds(0.3)
        check("... no bird drawn", World().birdsDrawn or 0, 0)
        ConExecute("remaster_grass 0")
        WaitSeconds(0.5)
        b, g = Now()
        check("Grass off too: the world's grass off", g, false)
        if pictures and moho64ui_CaptureForTests then moho64ui_CaptureForTests(pictures .. "_bothoff.png") end
        WaitSeconds(0.3)
        check("... no blade drawn", World().grassBlades or 0, 0)
        ConExecute("remaster_birds 1")
        ConExecute("remaster_grass 1")
        WaitSeconds(0.5)
        b, g = Now()
        check("both on again: the world's birds", b, true)
        check("... and grass", g, true)
        ConExecute("remaster_ground_detail 0")
        WaitSeconds(0.5)
        b, g = Now()
        check("Ground Detail off: no birds", b, false)
        check("... and no grass, whatever Birds and Grass say", g, false)
        ConExecute("remaster_grass 0")
        ConExecute("remaster_ground_detail 1")
        WaitSeconds(0.5)
        b, g = Now()
        check("Ground Detail on again with Grass off: the birds back", b, true)
        check("... the grass not", g, false)
        ConExecute("remaster_grass 1")
        WaitSeconds(0.5)
        b, g = Now()
        check("and Grass on: the grass back", g, true)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
