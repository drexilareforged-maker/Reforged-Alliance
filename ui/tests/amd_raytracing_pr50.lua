-- (TEST ONLY, builder gpuamd2, PR-50) gpuamd's play.lua plus: the card's vendor, Ray Tracing's hold on an AMD card, the
-- option's default and states as the menu would show them, the profile's values; GpuLose = 'many' (GpuLoses = N losses,
-- one after the other, each waited for).
local function looks(tag)
    local l = moho64ui_Looks and moho64ui_Looks() or {}
    local d = moho64ui_DeviceState and moho64ui_DeviceState() or {}
    LOG(string.format('TEST note %s: safeGraphics %s (device %s), rayTracing %s, cardVendor %s, rayTracingOwn %s, held %s, atmosphere %s, softShadows %s, originalLook %s; recoveries %s, lost %s',
        tag, tostring(l.safeGraphics), tostring(d.safeGraphics), tostring(l.rayTracing), tostring(l.cardVendor), tostring(l.rayTracingOwn),
        tostring(l.rayTracingHeldForCard), tostring(l.atmosphere), tostring(l.softShadows), tostring(l.originalLook), tostring(d.recoveries), tostring(d.lost)))
    return l, d
end
local function option()
    local ok, opts = pcall(import, '/lua/options/options.lua')
    if not ok then LOG('TEST note options not read: ' .. tostring(opts)) return end
    local Prefs = import('/lua/user/prefs.lua')
    local kept = Prefs.GetFromCurrentProfile('options') or {}
    local item
    for _, tab in opts.options or {} do
        for _, it in tab.items or {} do if it.key == 'remaster_ray_tracing' then item = it end end
    end
    local states = {}
    if item and item.custom then for _, s in item.custom.states or {} do table.insert(states, tostring(s.key) .. '=' .. tostring(s.text)) end end
    LOG(string.format('TEST note option: vendor %s, supported %s, held %s, default %s, states [%s], profile remaster_ray_tracing %s, remaster_ray_tracing_own %s',
        tostring(rawget(_G, 'moho64ui_GraphicsCardVendor') and moho64ui_GraphicsCardVendor()), tostring(moho64ui_RayTracingSupported()),
        tostring(opts.RayTracingHeldForCard and opts.RayTracingHeldForCard()), tostring(item and item.default),
        table.concat(states, '; '), tostring(kept.remaster_ray_tracing), tostring(Prefs.GetFromCurrentProfile('remaster_ray_tracing_own'))))
end
local drawing = true
local drawn = 0
ForkThread(function()
    while drawing do
        if moho64ui_PixelAt then moho64ui_PixelAt(1280, 720) drawn = drawn + 1 end
        WaitSeconds(0.1)
    end
end)
local function waitRecovered(before)
    for i = 1, 600 do
        local d = moho64ui_DeviceState and moho64ui_DeviceState() or {}
        if (d.recoveries or 0) > before then return true end
        WaitSeconds(0.1)
    end
    return false
end
ForkThread(function()  -- (GpuLoseAt = s: the device lost at s seconds, no frame drawn by the script after it; the end's picture finds it)
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local s = tonumber(((info and info.Options) or {}).GpuLoseAt or '')
    if not s then return end
    WaitSeconds(s)
    drawing = false
    WaitSeconds(0.3)
    LOG('TEST note lost at ' .. s .. ' s: ' .. tostring(moho64ui_RecoverDevice('lose')))
end)
ForkThread(function()
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local o = (info and info.Options) or {}
    looks('start')
    LOG('TEST note option read: ' .. tostring(pcall(option)))
    if o.GpuMenuOn == 'yes' then  -- (the menu's OK with Ray Tracing On: the option's own set, not at start)
        local opts = import('/lua/options/options.lua')
        for _, tab in opts.options or {} do
            for _, it in tab.items or {} do if it.key == 'remaster_ray_tracing' then it.set(it.key, 1, false) end end
        end
        WaitSeconds(0.5)
        looks('after the menu set On')
        option()
    end
    local n = (o.GpuLose == 'twice' and 2) or (o.GpuLose == 'early' and 1) or (o.GpuLose == 'many' and tonumber(o.GpuLoses or 10)) or 0
    local done = 0
    for i = 1, n do
        WaitSeconds(0.2)
        local ok, why = moho64ui_RecoverDevice('lose')
        local back = waitRecovered(i - 1)
        LOG('TEST note loss ' .. i .. ' asked: ' .. tostring(ok) .. ' ' .. tostring(why) .. '; recovered: ' .. tostring(back))
        if back then done = done + 1 end
        local l, d = looks('after loss ' .. i)
        if d.last then LOG('TEST note last recovery: ok ' .. tostring(d.last.ok) .. ', mode ' .. tostring(d.last.mode) .. ', reason ' .. tostring(d.last.reason)) end
    end
    if n > 0 then LOG('TEST note losses recovered: ' .. done .. ' of ' .. n) end
    if o.GpuLook == 'original' then ConExecute('remaster_look original') LOG('TEST note the Original look asked') end
    WaitSeconds(30)
    looks('later')
    LOG('TEST note frames drawn by the script: ' .. drawn)
    if o.GpuLoseAtEnd == 'yes' then  -- (lost with no frame drawn after: the end's picture finds it, as in gpuamd's lose-before)
        drawing = false
        WaitSeconds(0.3)
        local ok, why = moho64ui_RecoverDevice('lose')
        LOG('TEST note lost at the end: ' .. tostring(ok) .. ' ' .. tostring(why))
    end
end)
