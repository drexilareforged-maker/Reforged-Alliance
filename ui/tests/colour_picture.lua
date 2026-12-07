-- A close picture of the player's commander (ours, 2026-12-01), for a person to compare the army's colour as drawn
-- between two builds: run by tools/reforged_tests.ps1 -Test colour_picture.lua -Frames 700 -More '--screenshot,<png>,--size,1280x720'
-- (the player's army has colour 3, the original game's blue).
ForkThread(function()
    WaitSeconds(4)
    local cdr = GetArmyAvatars()[1]
    if not cdr then return end
    GetCamera('WorldCamera'):SnapTo(cdr:GetPosition(), nil, 22)
    LOG("TEST note: the camera is on the commander")
end)
