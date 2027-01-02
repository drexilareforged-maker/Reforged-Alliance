-- (TODO 354) With FSR 3: the brackets of a walking commander and the see-through building at the moving cursor, one picture each; they judge nothing by
-- themselves (ui/tests/overlayfsr.py measures): look whether dots stay behind. /marks354 <the pictures' first name>; needs -Window and
-- -Prefs "antialiasing = 0;remaster_temporal_upscale = 1;remaster_upscale = 0.5"
ForkThread(function()
    WaitSeconds(3)
    local out = (GetCommandLineArg("/marks354", 1) or {})[1]
    local CM = import("/lua/ui/game/commandmode.lua")
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local cdr = GetArmyAvatars()[1]
    local c = cdr:GetPosition()
    ConExecute("remaster_temporal_upscale 1") ConExecute("remaster_upscale 0.5")
    local dir = c[1] > 100 and -1 or 1
    GetCamera("WorldCamera"):SnapTo({ c[1] + dir * 6, c[2], c[3] }, { 3.1415927, 1.2, 0 }, 34)
    WaitSeconds(2)
    SelectUnits({ cdr })
    WaitSeconds(0.5)
    local function at(x, z) return view:Project({ x, GetCamera("WorldCamera"):GetFocusPosition()[2], z }) end
    local to = at(c[1] + dir * 14, c[3] + 2)
    moho64ui_MouseMove(to.x, to.y) WaitFrames(2)
    moho64ui_MouseButton("Right", true, to.x, to.y) moho64ui_MouseButton("Right", false, to.x, to.y)
    WaitSeconds(3)
    for i = 1, 3 do moho64ui_CaptureForTests(out .. "-brackets" .. i .. ".png") WaitSeconds(0.7) end
    local now = cdr:GetPosition()
    LOG("TEST " .. (math.abs(now[1] - c[1]) > 2 and "ok" or "FAIL") .. " the commander walked")
    WaitSeconds(3)
    SelectUnits({ cdr }) WaitFrames(5)
    local a, b = at(c[1] - dir * 3, c[3] - 8), at(c[1] + dir * 9, c[3] + 8)
    moho64ui_MouseMove(a.x, a.y) WaitFrames(2)
    CM.StartCommandMode("build", { name = "ueb0101" })
    for i = 1, 90 do
        moho64ui_MouseMove(a.x + (b.x - a.x) * i / 90, a.y + (b.y - a.y) * i / 90) WaitFrames(1)
        if i == 45 or i == 60 or i == 85 then moho64ui_CaptureForTests(out .. "-ghost" .. i .. ".png") end
    end
    local _, n = pcall(function() return table.getn((moho64ui_HandedGhosts())) end)
    LOG("TEST " .. (type(n) == "number" and n > 0 and "ok" or "FAIL") .. " a building at the cursor: " .. tostring(n))
    WaitSeconds(0.5)
    LOG("TEST done") ExitApplication()
end)
