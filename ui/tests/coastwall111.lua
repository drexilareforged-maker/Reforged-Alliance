-- (ours, 2026-12-26; TODO 111) the water at coasts that fall steeply into deep water, seen from low over it, from four sides
-- (Haven Reef, X1MP_004: the map of the player's picture): no wall of water with waves drawn out down it. Pictures to be
-- looked at.
ForkThread(function()
    WaitSeconds(4)
    local to = "D:/sc64-build/round96/pics/r96-"
    local cam = GetCamera("WorldCamera")
    pcall(ConExecute, "UI_RenderUnitBars false")
    pcall(ConExecute, "ui_RenderIcons false")
    local n = 0
    for p, at in { {192, 189}, {321, 324} } do
        for h, heading in { 0, 1.5708, 3.14159, -1.5708 } do
            for z, zoom in { 22 } do
                cam:SnapTo(Vector(at[1], 17.5, at[2]), { heading, 0.2, 0 }, zoom)
                WaitSeconds(1.2)
                moho64ui_CaptureForTests(to .. p .. h .. ".png")
                WaitSeconds(0.3)
                n = n + 1
                if n == 1 then local s = cam:SaveSettings() LOG("TEST note: pitch " .. tostring(s.Pitch) .. " zoom " .. tostring(s.Zoom)) end
            end
        end
    end
    LOG("TEST note: " .. n .. " pictures") LOG("TEST done") ExitApplication()
end)
