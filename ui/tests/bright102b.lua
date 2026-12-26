-- (ours, 2026-12-26; TODO 102 again) the original look on a custom map: the whole map in the big view, the minimap beside
-- it, with the glow on, off, and at its strongest; and with the modern look for comparison
ForkThread(function()
    WaitSeconds(4)
    local items = {}
    for _, tab in import('/lua/options/options.lua').options do for _, it in tab.items or {} do if it.key then items[it.key] = it end end end
    local name = string.gsub(SessionGetScenarioInfo().map, ".*/", "")
    local function Shot(tag) WaitSeconds(1.2) moho64ui_CaptureForTests("D:/sc64-build/round96/pics/b102/" .. name .. "-" .. tag .. ".png") WaitSeconds(0.3) end
    local function Set(k, v) if items[k] then items[k].set(k, v, false) else LOG("TEST note no option " .. k) end end
    GetCamera("WorldCamera"):Reset() WaitSeconds(1.5)
    Shot("0modern")
    Set("remaster_look", "original") Shot("1orig")
    Set("bloom_render", 0) Shot("2nobloom")
    Set("bloom_render", 1) Set("bloom_intensity", 17) Shot("3bloom17")
    Set("bloom_intensity", 15)
    LOG("TEST done") ExitApplication()
end)
