-- (ours, 2026-12-27; TODO 148: "zoomed out, the shore line shows stairs; zoomed in it is smooth") one shore at several distances
ForkThread(function()
    WaitSeconds(4)
    ConExecute("SallyShears") ConExecute("UI_RenderUnitBars")
    WaitSeconds(1)
    local o = SessionGetScenarioInfo()
    local out, x, z = o.Options.Shore148, tonumber(o.Options.Shore148X), tonumber(o.Options.Shore148Z)
    for _, zoom in { 1100, 1600, 2200 } do
        GetCamera("WorldCamera"):SnapTo({ x, 20, z }, { 3.1415927, 1.5, 0 }, zoom) WaitSeconds(1.5)
        moho64ui_CaptureForTests("D:/sc64-build/round100/out/shore148/" .. out .. "-" .. zoom .. ".png")
        WaitFrames(3)
    end
    LOG("TEST done: 0 failed") ExitApplication()
end)
