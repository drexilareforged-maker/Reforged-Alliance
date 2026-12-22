-- [fix-camp2] (2026-12-21, Discord bug-reports 1584230212978086019: "crystals in the third mission periodically spawn another
-- flying crystal") TEST ONLY: pictures of a jammer crystal (xsc9002) and the invisible blips its script makes (xsc9010 on the
-- ground, xsc9011 in the air: both UniformScale 0). In a hidden-window game of the capture build: crystal_blips_sim.lua joined to
-- the fixes' SimCallbacks.lua makes the crystal 25 m from the commander; this file takes z40/z90/z200/z500 pictures at ticks ~70-160.
-- Before the fix of render/models.cpp (UniformScale 0 drawn at full size) a second large crystal (the blip) hangs over the
-- crystal and another flies about; after it only the crystal itself shows.
--   run: tests run.ps1 -Window -Test ui/tests/crystal_blips.lua -SimTest ui/tests/crystal_blips_sim.lua -GameArgs "/shotdir,<folder>"
-- [fix-camp2] TEST ONLY: pictures of the jammer crystal and its blips in a skirmish. Args: /cx /cz (offset from the commander), /shotdir
local W = moho64ui_WallSeconds
local function Arg(name, default)
    local a = GetCommandLineArg and GetCommandLineArg(name, 1)
    return type(a) == 'table' and a[1] or default
end
ForkThread(function()
    local t0 = W()
    repeat WaitFrames(1) until (GameTick and GameTick() >= 1) or W() - t0 > 180
    local acu
    repeat WaitFrames(1) local av = GetArmyAvatars and GetArmyAvatars() acu = av and av[1] until acu or W() - t0 > 180
    local p0 = acu:GetPosition()
    local x, z = p0[1] + tonumber(Arg('/cx', '25')), p0[3] + tonumber(Arg('/cz', '25'))
    local function wait(s) local t = W() while W() - t < s do WaitFrames(1) end end
    SimCallback({ Func = 'CrysBlip', Args = { x = x, z = z } })
    local dir = Arg('/shotdir', 'D:/sc64-build/fix-camp2/runs')
    local function snap(name, zoom, dt)
        local cam = GetCamera('WorldCamera')
        pcall(function() cam:SetMaxZoomMult(40) end)
        cam:SnapTo({x, p0[2], z}, nil, zoom)
        wait(dt)
        moho64ui_CaptureForTests(dir .. '/' .. name .. '.png')
        wait(1)
        LOG('SHOT ' .. name .. ' tick ' .. GameTick())
    end
    local tw = W()
    while GameTick() < 40 and W() - tw < 300 do WaitFrames(1) end
    snap('z40', 40, 2)
    snap('z90', 90, 2)
    snap('z200', 200, 2)
    snap('z500', 500, 2)
    LOG('SHOT done')
    ExitApplication()
end)
