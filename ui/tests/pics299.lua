-- (ours, 2026-12-30; TODO 299 "the seam is clearly visible on the White Fire map") pictures of a whole map from above. The options say
-- where: Pics299 = the pictures' folder and name, Pics299At = "x z zoom x z zoom ...", Pics299Heading (radians). It judges nothing.
ForkThread(function()
    WaitSeconds(5)
    ConExecute("SallyShears") ConExecute("UI_RenderUnitBars")
    local o = SessionGetScenarioInfo().Options
    local at = {}
    for v in string.gfind(o.Pics299At, "[%d%.]+") do table.insert(at, tonumber(v)) end
    for i = 1, table.getn(at), 3 do
        GetCamera("WorldCamera"):SnapTo({ at[i], 17.5, at[i + 1] }, { tonumber(o.Pics299Heading or "3.1415927"), 1.5, 0 }, at[i + 2]) WaitSeconds(2)
        moho64ui_CaptureForTests(o.Pics299 .. "-" .. at[i] .. "-" .. at[i + 1] .. "-" .. at[i + 2] .. ".png")
        WaitFrames(3)
    end
    LOG("TEST done: 0 failed") ExitApplication()
end)
