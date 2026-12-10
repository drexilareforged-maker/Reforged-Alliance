-- [iconsize] (ours, 2026-12-10, a player's report on the live game ui-53: the icons too small, worst on large
-- monitors) The strategic icons' size at each step of the Options' Strategic Icon Size, pictured on the screen
-- size the run was given. Run by work/rep1210/icons/run_icons.ps1 (a hidden window, a scratch profile, the test
-- callbacks' TestSpawn). A row of UEF units (T1, T2 and T3 tanks, an engineer, a T1 point defence) and a group of twelve
-- T1 tanks are put down on the land in front of the commander (Seton's Clutch), and the camera looks straight down on
-- them from far up. Then, for each size: the size set as the Options dialog's OK sets it (optionslogic.SetCurrent: the
-- row's `set`, ui_StrategicIconScale), a picture with the icons, one without (UI_NisRenderIcons 0), and a line with the
-- world's size and the renderer's scale. The game options say:
--   ISPictures  where the pictures go (a path and the first part of the files' names): <prefix>_<size>_on.png, _off.png
--   ISScales    the sizes, "1,1.5,2" unless given
--   ISZoom      the camera's distance (260)
--   ISStart     the size the profile starts with (the run's -Prefs reforged_icon_scale): checked against the world's
-- The last line is "TEST done: <n> failed".
ForkThread(function()
    local failed = 0
    local function check(what, got, want)
        if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
    end
    WaitSeconds(4)
    local cdr = GetArmyAvatars()[1]
    if not cdr then LOG("TEST FAIL: no commander") LOG("TEST done: 1 failed") return end
    if not moho64ui_DeviceState then LOG("TEST FAIL: no moho64ui_DeviceState") LOG("TEST done: 1 failed") return end
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local o = (info and info.Options) or {}
    local function World()
        local s = moho64ui_DeviceState()
        return s and s.world or {}
    end
    local scales = {}
    for v in string.gfind(o.ISScales or "1,1.5,2", "[^,]+") do table.insert(scales, tonumber(v)) end
    local zoom = tonumber(o.ISZoom or '') or 260
    local pictures = o.ISPictures
    if o.ISStart then check("the profile's Strategic Icon Size is the world's at the start", World().iconScale, tonumber(o.ISStart)) end
    -- the land between the start and the enemy's (Seton's Clutch: ours 672.5, 346.5; theirs 357.5, 673.5)
    local home = cdr:GetPosition()
    local d = { -0.694, 0.720 }
    local p = { 0.720, 0.694 }
    local C = { home[1] + 60 * d[1], home[3] + 60 * d[2] }
    local kinds = { 'uel0201', 'uel0202', 'uel0303', 'uel0105', 'ueb2101' }
    for i, bp in kinds do
        local s = (i - 3) * 30
        SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = bp, x = C[1] + s * p[1], z = C[2] + s * p[2], count = 1 } })
    end
    -- a group of twelve T1 tanks, 2 apart, 35 behind the row
    for r = 0, 2 do
        local x = C[1] - 35 * d[1] - 3 * p[1] + r * 2 * d[1]
        local z = C[2] - 35 * d[2] - 3 * p[2] + r * 2 * d[2]
        SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0201', x = x, z = z, count = 4, dx = 2 * p[1], dz = 2 * p[2] } })
    end
    WaitSeconds(2)
    local look = { C[1] - 15 * d[1], home[2], C[2] - 15 * d[2] }
    local heading = math.atan2(p[1], p[2])
    local OL = import('/lua/options/optionslogic.lua')
    local function SetSize(v)
        -- as the dialog's OK: the options now, this one changed, SetCurrent (each changed row's `set`, then saved)
        local now = OL.GetCurrent()
        now.reforged_icon_scale = v
        OL.SetCurrent(now)
    end
    for _, v in scales do
        SetSize(v)
        GetCamera('WorldCamera'):SnapTo(look, { heading, 1.5, 0 }, zoom)
        WaitSeconds(0.8)
        local w = World()
        check(string.format("size %g: the world's Strategic Icon Size follows the option", v), w.iconScale, v)
        local name = pictures and string.format("%s_%g", pictures, v)
        if name and moho64ui_CaptureForTests then moho64ui_CaptureForTests(name .. "_on.png") end
        WaitSeconds(0.4)
        ConExecute("UI_NisRenderIcons 0")
        WaitSeconds(0.4)
        if name and moho64ui_CaptureForTests then moho64ui_CaptureForTests(name .. "_off.png") end
        WaitSeconds(0.4)
        ConExecute("UI_NisRenderIcons 1")
        LOG(string.format("TEST note: size %g: picture %s; the world's iconScale %s, iconPixel %s, icons drawn %s; the screen %dx%d",
            v, name or "-", tostring(w.iconScale), tostring(w.iconPixel), tostring(w.iconsDrawn), GetFrame(0):Width(), GetFrame(0):Height()))
    end
    -- ISPan n: at the size ISPanSize (1.25), the camera moved n times by ISPanStep (0.07) map units along the row, a
    -- picture with and without the icons at each place (<prefix>_pan<i>_on.png / _off.png): a symbol must keep its
    -- shape wherever it falls between the screen's pixels (no shimmering as the camera moves)
    local pan = tonumber(o.ISPan or '') or 0
    if pan > 0 and pictures and moho64ui_CaptureForTests then
        local size, step = tonumber(o.ISPanSize or '') or 1.25, tonumber(o.ISPanStep or '') or 0.07
        SetSize(size)
        for i = 0, pan - 1 do
            local at = { look[1] + i * step * p[1], look[2], look[3] + i * step * p[2] }
            GetCamera('WorldCamera'):SnapTo(at, { heading, 1.5, 0 }, zoom)
            WaitSeconds(0.5)
            moho64ui_CaptureForTests(string.format("%s_pan%d_on.png", pictures, i))
            WaitSeconds(0.3)
            ConExecute("UI_NisRenderIcons 0")
            WaitSeconds(0.3)
            moho64ui_CaptureForTests(string.format("%s_pan%d_off.png", pictures, i))
            WaitSeconds(0.3)
            ConExecute("UI_NisRenderIcons 1")
        end
        LOG(string.format("TEST note: %d pan pictures at size %g, %g map units apart", pan, size, step))
    end
    SetSize(1)
    LOG("TEST done: " .. failed .. " failed")
end)
