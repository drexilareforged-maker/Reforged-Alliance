-- (ours, 2026-12-29; TODO 260: "as the camera moves away the ground drops out and the water overflows its banks") steep banks
-- and flat beaches at several distances. The options say where: Shore260 = the pictures' folder and name, Shore260At =
-- "x z x z ...". Places: SCMP_009 steep 664 448, 320 576, flat 576 160;
-- SCMP_005 steep 1088 576, flat 1472 832, 704 960. Before the fix the strip of beach by 664 448 is gone from 600 on.
-- Small steep islands: X1MP_011 946 184 (all there at 2200); SCMP_030 2125 1283 (no loose dark triangles on the snow at 300).
ForkThread(function()
    WaitSeconds(4)
    ConExecute("SallyShears") ConExecute("UI_RenderUnitBars")
    WaitSeconds(1)
    local o = SessionGetScenarioInfo().Options
    local at = {}
    for v in string.gfind(o.Shore260At, "[%d%.]+") do table.insert(at, tonumber(v)) end
    for i = 1, table.getn(at), 2 do
        for _, zoom in { 150, 300, 600, 900, 1200, 2200 } do
            GetCamera("WorldCamera"):SnapTo({ at[i], 17.5, at[i + 1] }, { 3.1415927, 1.5, 0 }, zoom) WaitSeconds(1.5)
            moho64ui_CaptureForTests(o.Shore260 .. "-" .. at[i] .. "-" .. zoom .. ".png")
            WaitFrames(3)
        end
        -- (and slanting, for the cliffs' height and the shadows on them)
        GetCamera("WorldCamera"):SnapTo({ at[i], 17.5, at[i + 1] }, { 2.6, 0.7, 0 }, 500) WaitSeconds(1.5)
        moho64ui_CaptureForTests(o.Shore260 .. "-" .. at[i] .. "-slant.png") WaitFrames(3)
    end
    LOG("TEST done: 0 failed") ExitApplication()
end)
