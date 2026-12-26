-- (ours, 2026-12-26; TODO 111) the fog of war and a mission's closed part over the sea: both looks, low and from above
ForkThread(function()
    WaitSeconds(4)
    local cam = GetCamera("WorldCamera")
    local items = {}
    for _, tab in import('/lua/options/options.lua').options do for _, it in tab.items or {} do if it.key then items[it.key] = it end end end
    local s = SessionGetScenarioInfo().size
    local x, z = s[1] * 0.62, s[2] * 0.60
    local function Views(tag)
        for n, v in { { 0.25, 60 }, { 0.7, 160 }, { 1.45, 420 } } do
            cam:SnapTo({ x, 17.5, z }, { 0.7, v[1], 0 }, v[2]) WaitSeconds(0.8)
            moho64ui_CaptureForTests("D:/sc64-build/round96/pics/sea/" .. SessionGetScenarioInfo().map:gsub('.*/', ''):sub(1, 8) .. "-" .. tag .. n .. ".png") WaitSeconds(0.2)
        end
    end
    for _, look in { 'modern', 'original' } do
        items.remaster_look.set('remaster_look', look, false) WaitSeconds(0.6)
        Views(look)
    end
    SyncPlayableRect({ x - 60, z - 60, x + 40, z + 40 }) WaitSeconds(1.0)
    for _, look in { 'original', 'modern' } do
        items.remaster_look.set('remaster_look', look, false) WaitSeconds(0.6)
        Views('area-' .. look)
    end
    LOG("TEST done") ExitApplication()
end)
