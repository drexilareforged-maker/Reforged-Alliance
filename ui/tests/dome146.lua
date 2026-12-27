-- (ours, 2026-12-27; TODO 146) the four factions' shields in the original look, glow on and off: one of each, then six over each other
ForkThread(function()
    WaitSeconds(3)
    local items = {}
    for g, group in import("/lua/options/options.lua").options do
        for _, item in group.items or {} do if item.key and item.set then items[item.key] = item end end
    end
    local out = SessionGetScenarioInfo().Options.Dome146
    items.remaster_look.set("remaster_look", "original", false)
    SimCallback({ Func = "Dome146", Args = {} }) WaitSeconds(9)
    for _, zoom in { 110, 400 } do
        GetCamera("WorldCamera"):SnapTo({ 128, 20, 128 }, { 3.1415927, 1.1, 0 }, zoom) WaitSeconds(1)
        for _, glow in { 1, 0 } do
            items.bloom_render.set("bloom_render", glow, false) WaitSeconds(0.5)
            moho64ui_CaptureForTests("D:/sc64-build/round100/out/bright146/" .. out .. "-" .. zoom .. "-glow" .. glow .. ".png") WaitFrames(3)
        end
    end
    LOG("TEST done: 0 failed") ExitApplication()
end)
