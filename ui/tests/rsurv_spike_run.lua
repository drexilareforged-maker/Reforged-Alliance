-- Reforged Survival, stage 1 (the spike), the interface's side: drives rsurv_spike_sim.lua (SimCallback TestRSurv) and takes the pictures
-- (the console's remaster_photo). The dome comes up, a player's click far outside is cut to the edge, the dome goes down, scouts light the
-- dark, a place seen earlier goes black again, the closing countdown, the kill outside, the dome grown. TEST ONLY.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1; LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local heard = {}
AddConsoleOutputReciever(function(text) table.insert(heard, text) end)

local function Photo(name, x, y, z, zoom, heading, pitch)
    local cam = GetCamera('WorldCamera')
    for i = 1, 30 do
        pcall(function() cam:SnapTo({ x, y, z }, { heading, pitch, 0 }, zoom) end)
        WaitFrames(2)
    end
    WaitSeconds(0.5)
    heard = {}
    ConExecute("remaster_photo")
    for i = 1, 400 do
        if heard[1] then break end
        WaitFrames(1)
    end
    LOG("TEST note: photo " .. name .. ": " .. tostring(heard[1]))
end

local function Window(name, cx, cy, cz, zoom, heading, pitch)
    local cam = GetCamera('WorldCamera')
    for i = 1, 20 do
        pcall(function() cam:SnapTo({ cx, cy, cz }, { heading, pitch, 0 }, zoom) end)
        WaitFrames(2)
    end
    local dir = SessionGetScenarioInfo().Options.RSurvCap
    if dir then
        local ok = moho64ui_CaptureForTests(dir .. '/' .. name .. '.png')
        WaitSeconds(1)
        LOG("TEST note: window picture " .. name .. ": " .. tostring(ok))
    end
end

local function Sim(step, extra)
    local args = { Step = step }
    if extra then for k, v in extra do args[k] = v end end
    SimCallback({ Func = 'TestRSurv', Args = args }, true)
end

local function ClickMove(unit, wx, wy, wz)
    local before = GetSelectedUnits()
    local at = import("/lua/ui/game/worldview.lua").viewLeft:Project({ wx, wy, wz })
    SelectUnits({ unit })
    WaitSeconds(0.5)
    moho64ui_MouseMove(at.x, at.y)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Right", true, at.x, at.y)
    moho64ui_MouseButton("Right", false, at.x, at.y)
    WaitSeconds(0.6)
    SelectUnits(before)
    LOG(string.format("TEST note: right click at the screen point %.0f, %.0f for the world point %.0f, %.0f", at.x, at.y, wx, wz))
end

ForkThread(function()
    WaitSeconds(4)
    local opts = SessionGetScenarioInfo().Options
    local R = tonumber(opts.RSurvR) or 60
    local cdr = GetArmyAvatars()[1]
    local c = cdr:GetPosition()
    Sim('start', { R = R, F = tonumber(opts.RSurvFaction) or 1 })
    WaitSeconds(3)
    local s = import('/moho64ui/reforged/rsurv.lua')
    check("the interface heard of the dome", s.State.dome ~= nil, true)
    if s.State.dome then
        local d = s.State.dome
        LOG(string.format("TEST note: the interface's dome: x %.1f z %.1f r %.1f up %s", d.x, d.z, d.r, tostring(d.up)))
    end
    -- the minimap opened (the original's way), so the window pictures show it
    local gamemain = import("/lua/ui/game/gamemain.lua")
    local minimap = import("/lua/ui/game/minimap.lua")
    local waited = 0
    while (gamemain.gameUIHidden or not minimap.controls.displayGroup) and waited < 60 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    WaitSeconds(1)
    if not import('/lua/user/prefs.lua').GetFromCurrentProfile('stratview') then minimap.ToggleMinimap() end
    LOG("TEST note: minimap opened")
    local cx, cz = s.State.dome and s.State.dome.x or c[1], s.State.dome and s.State.dome.z or c[3]
    local cy = c[2]
    -- 1. the dome up, from above and at an angle
    Photo("01_dome_up_from_above", cx, cy, cz, 330, 0, 1.45)
    Photo("02_dome_up_angle", cx, cy, cz, 190, 2.4, 0.62)
    -- 2. a click far outside is cut to the edge
    Window("ui_dome_up", cx, cy, cz, 200, 2.4, 0.7)
    Photo("00_before_click", cx, cy, cz, 330, 0, 1.45)
    ClickMove(cdr, cx + R - 30, cy, cz + 10)
    Sim('queue', { Label = 'click inside, 30 in from the edge' })
    WaitSeconds(0.5)
    Sim('stop')
    WaitSeconds(0.5)
    ClickMove(cdr, cx + R + 12, cy, cz + 10)
    Sim('queue', { Label = 'click 12 beyond the edge' })
    WaitSeconds(0.5)
    Sim('stop')
    WaitSeconds(0.5)
    ClickMove(cdr, cx + R + 30, cy, cz - 35)
    Sim('queue', { Label = 'click 30 beyond the edge' })
    WaitSeconds(0.5)
    Sim('stop')
    WaitSeconds(2)
    Sim('strays')
    WaitSeconds(3)
    -- 3. the dome goes down; scouts light the dark
    Sim('down')
    WaitSeconds(1)
    Sim('scouts')
    WaitSeconds(3)
    Photo("03_dome_down_scouts_light_the_dark", cx, cy, cz, 640, 0, 1.45)
    Photo("04_dome_down_scouts_angle", cx, cy, cz, 230, 2.0, 0.8)
    Window("ui_dome_down", cx, cy, cz, 560, 2.4, 0.9)
    -- 4. the scouts walk on: where they were is black again
    Sim('move')
    WaitSeconds(11)
    Photo("05_seen_earlier_gone_black", cx, cy, cz, 640, 0, 1.45)
    -- 5. the countdown, the kill, the grown dome
    Sim('closing')
    WaitSeconds(2)
    Photo("06_closing_countdown", cx, cy, cz, 640, 0, 1.45)
    Photo("06b_closing_countdown_angle", cx, cy, cz, 260, 2.4, 0.75)
    Sim('close')
    WaitSeconds(0.15)
    SessionRequestPause()
    WaitSeconds(0.3)
    Photo("07_closing_kill", cx, cy, cz, 640, 0, 1.45)
    Photo("07b_closing_kill_close_up", cx + R + 30, cy, cz, 110, 1.3, 0.75)
    SessionResume()
    WaitSeconds(3)
    Photo("08_dome_grown_up_from_above", cx, cy, cz, 640, 0, 1.45)
    Sim('strays')
    WaitSeconds(3)
    LOG("TEST done: " .. failed .. " failed")
end)
