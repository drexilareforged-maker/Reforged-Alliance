-- (TEST ONLY, builder gpuamd, PR-50) The interface's side of the hidden runs: what the looks and the device are as the
-- game begins; with the session option GpuLose = 'early' the device really lost right at the game's first frames
-- (moho64ui_RecoverDevice "lose"), as the players' cards lost it, and what the recovery did.
local function looks(tag)
    local l = moho64ui_Looks and moho64ui_Looks() or {}
    local d = moho64ui_DeviceState and moho64ui_DeviceState() or {}
    LOG(string.format('TEST note %s: safeGraphics %s (device %s), rayTracing %s, atmosphere %s, softShadows %s, weatherEffects %s, groundDetail %s, frameGeneration %s, originalLook %s; recoveries %s, lost %s',
        tag, tostring(l.safeGraphics), tostring(d.safeGraphics), tostring(l.rayTracing), tostring(l.atmosphere), tostring(l.softShadows),
        tostring(l.weatherEffects), tostring(l.groundDetail), tostring(l.frameGeneration), tostring(l.originalLook), tostring(d.recoveries), tostring(d.lost)))
    return l, d
end
-- (a run without a window draws the world only when asked: once each 0.1 s, as a live window would each frame)
local drawing = true
local drawn = 0
ForkThread(function()
    while drawing do
        if moho64ui_PixelAt then moho64ui_PixelAt(1280, 720) drawn = drawn + 1 end
        WaitSeconds(0.1)
    end
end)
local function waitRecovered(before)
    for i = 1, 300 do
        local d = moho64ui_DeviceState and moho64ui_DeviceState() or {}
        if (d.recoveries or 0) > before then return true end
        WaitSeconds(0.1)
    end
    return false
end
ForkThread(function()
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local o = (info and info.Options) or {}
    looks('start')
    if o.GpuLose == 'early' or o.GpuLose == 'twice' then
        WaitSeconds(0.2)
        local ok, why = moho64ui_RecoverDevice('lose')
        LOG('TEST note lose asked: ' .. tostring(ok) .. ' ' .. tostring(why))
        LOG('TEST note recovered: ' .. tostring(waitRecovered(0)))
        local l, d = looks('after the first loss')
        if d.last then LOG('TEST note last recovery: ok ' .. tostring(d.last.ok) .. ', mode ' .. tostring(d.last.mode) .. ', reason ' .. tostring(d.last.reason)) end
        if o.GpuLose == 'twice' then
            moho64ui_RecoverDevice('lose')
            LOG('TEST note recovered again: ' .. tostring(waitRecovered(1)))
            looks('after the second loss')
        end
    end
    if o.GpuLook == 'original' then ConExecute('remaster_look original') LOG('TEST note the Original look asked') end
    WaitSeconds(30)
    looks('later')
    LOG('TEST note frames drawn by the script: ' .. drawn)
end)
