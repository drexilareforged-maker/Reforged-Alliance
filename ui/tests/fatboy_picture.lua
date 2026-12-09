-- A picture of the Fatboy's new model (ours, 2026-12-08: a community-made model, data/art/units/uel0401), for a person
-- to look at: run by tools/reforged_tests.ps1 -Test fatboy_picture.lua -Frames 2400 -More '--screenshot','<file.png>',
-- '--size','1600x900'. A Fatboy is made beside the commander, told to build a tank (its factory at work: the build
-- bone, the beams, the roll-off), enemy tanks come into its guns' reach (the turrets turn and fire from the barrels),
-- and the camera looks on until the picture is taken. The view: the game option FatboyView = "heading,pitch,zoom"
-- (radians, radians, map units; reforged_tests.ps1 -Options 'FatboyView=2.4,0.45,20'), else that one. The game is
-- paused at camera step FatboyPauseAt (tenths of a second; 90), so a window's capture frame finds the same moment.
ForkThread(function()
    WaitSeconds(4)
    local cdr = GetArmyAvatars()[1]
    if not cdr then LOG("TEST FAIL: no commander") return end
    local home = cdr:GetPosition()
    local at = { home[1] + 22, home[2], home[3] + 22 }
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0401', x = at[1], z = at[3], count = 1 } })
    WaitSeconds(2)
    UISelectionByCategory("EXPERIMENTAL", false, false, false, false)
    local sel = GetSelectedUnits() or {}
    if not sel[1] then LOG("TEST FAIL: no Fatboy made") return end
    LOG("TEST ok: a Fatboy made: " .. tostring(sel[1]:GetBlueprint().BlueprintId))
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", "uel0201", 2)
    local fat = sel[1]
    WaitSeconds(1)
    SelectUnits({})
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local enemyAt = (info and info.Options and tonumber(info.Options.FatboyEnemyAt or '')) or 30
    SimCallback({ Func = 'TestSpawn', Args = { army = 3, bp = 'url0107', x = at[1] + enemyAt, z = at[3] - 6, count = 4 } })
    local view = { 2.4, 0.45, 20 }
    local env = info and info.Options and info.Options.FatboyView
    if env then
        local i = 1
        for v in string.gfind(env, "[^,]+") do view[i] = tonumber(v) i = i + 1 end
    end
    PauseAt = (info and info.Options and tonumber(info.Options.FatboyPauseAt or '')) or 90
    LOG(string.format("TEST note: the view %.2f %.2f %.0f, paused at step %d", view[1], view[2], view[3], PauseAt))
    for i = 1, 4000 do
        local ok, err = pcall(function()
            local p = fat:GetPosition()
            GetCamera('WorldCamera'):SnapTo(p, { view[1], view[2], 0 }, view[3])
        end)
        if not ok then LOG("TEST note: the camera: " .. tostring(err)) break end
        if math.mod(i, 50) == 1 then LOG("TEST note: camera on the Fatboy, step " .. i) end
        if math.mod(i, 10) == 0 and i <= PauseAt then  -- (where the tanks it builds are, from the Fatboy: the roll-off)
            local keep = GetSelectedUnits()
            UISelectionByCategory("TECH1 LAND MOBILE DIRECTFIRE", false, false, false, false)
            local fp = fat:GetPosition()
            for _, u in GetSelectedUnits() or {} do
                local q = u:GetPosition()
                LOG(string.format("TEST note: step %d tank %s at %.2f %.2f %.2f from the Fatboy", i, tostring(u:GetEntityId()), q[1] - fp[1], q[2] - fp[2], q[3] - fp[3]))
            end
            SelectUnits(keep or {})
        end
        if i == PauseAt then  -- (the picture's moment held: a window's capture frame comes when it comes)
            SessionRequestPause()
            LOG("TEST note: paused for the picture at step " .. i)
        end
        WaitSeconds(0.1)
    end
end)
