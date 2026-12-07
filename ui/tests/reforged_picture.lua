-- A picture of Reforged's reclaim labels and attack-move button (ours, 2026-12-01), for a person to look at: run by
-- tools/reforged_tests.ps1 -Test reforged_picture.lua -Frames 1500 -More '--screenshot','<file.png>','--size','1600x900'.
-- Three enemy tanks are killed beside the commander for their wrecks, the labels are switched on for good, the
-- commander is selected (the orders panel shows the button) and the camera looks on until the picture is taken.
ForkThread(function()
    WaitSeconds(5)
    local cdr = GetArmyAvatars()[1]
    if not cdr then return end
    local home = cdr:GetPosition()
    SimCallback({ Func = 'TestSpawn', Args = { army = 3, bp = 'uel0201', x = home[1] + 8, z = home[3] + 8, count = 3, kill = true } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 3, bp = 'uel0303', x = home[1] - 14, z = home[3] + 14, count = 2, kill = true } })
    WaitSeconds(8)
    GetCamera('WorldCamera'):SnapTo(home, nil, 110)
    SelectUnits({ cdr })
    import('/moho64ui/reforged/reclaimlabels.lua').ToggleAlways()
    LOG("TEST note: the picture's labels and button are up")
end)
