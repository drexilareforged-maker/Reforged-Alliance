-- (TODO 363) The mod "Reforged Icons" in a real game: the set goes on with the mod and stays off without it, each kind shows a symbol of the
-- set, a selected unit too, and off / on again by the console. Needs the test callbacks (TestSpawn). Options: RIPictures (a path and the
-- first part of the pictures' names; none: no pictures), RIWant ("on" unless given, "off": the game runs without the mod), RIZoom.
ForkThread(function()
    local failed = 0
    local function check(what, ok, more) if not ok then failed = failed + 1 end LOG("TEST " .. (ok and "ok   " or "FAIL ") .. what .. (more and (": " .. tostring(more)) or "")) end
    WaitSeconds(4)
    local o = SessionGetScenarioInfo().Options or {}
    local on, pictures, zoom = (o.RIWant or "on") == "on", o.RIPictures, tonumber(o.RIZoom or "") or 300
    local function World() return moho64ui_DeviceState().world or {} end
    local function shot(name) if pictures then moho64ui_CaptureForTests(pictures .. "-" .. name .. ".png") WaitSeconds(0.6) end end
    local home = GetArmyAvatars()[1]:GetPosition()
    local d, p = { -0.694, 0.720 }, { 0.720, 0.694 }
    local kinds = { 'uel0105', 'uel0208', 'uel0309', 'uel0201', 'uel0202', 'uel0303', 'uel0104', 'uel0205', 'uel0103', 'uel0304', 'uel0111', 'uel0307', 'uel0101',
        'ueb1103', 'ueb1202', 'ueb1302', 'ueb1104', 'ueb1303', 'ueb1101', 'ueb1301', 'ueb2101', 'ueb2104', 'ueb2303', 'ueb2108', 'ueb4201', 'ueb4202',
        'ueb0101', 'ueb0202', 'ueb3101', 'ueb3201', 'ueb5202', 'ueb2302', 'ueb2305', 'ueb4302', 'ueb2401', 'xab1401', 'uel0301', 'uel0401', 'url0402',
        'uea0101', 'uea0102', 'uea0303', 'uea0103', 'uea0304', 'uea0203', 'uea0104', 'uaa0310', 'xsl0401', 'ual0401', 'xrl0403', 'xel0305', 'xrl0305' }
    local C = { home[1] + 95 * d[1], home[3] + 95 * d[2] }
    for i, bp in kinds do
        local col, row = math.mod(i - 1, 13) - 6, math.floor((i - 1) / 13) - 1.5
        SimCallback({ Func = 'TestSpawn', Args = { army = math.mod(i, 4) == 0 and 2 or 1, bp = bp, x = C[1] + col * 15 * p[1] + row * 22 * d[1], z = C[2] + col * 15 * p[2] + row * 22 * d[2], count = 1 } })
    end
    WaitSeconds(2)
    ConExecute("SallyShears")
    GetCamera('WorldCamera'):SnapTo({ C[1], home[2], C[2] }, { 2.34, 1.57, 0 }, zoom)
    WaitSeconds(3)
    SelectUnits(nil) WaitSeconds(0.5)
    local w = World()
    check("symbols in the picture", (w.iconsDrawn or 0) > 30, w.iconsDrawn)
    if on then check("all of them from the set", w.setIconsDrawn == w.iconsDrawn, tostring(w.setIconsDrawn) .. " of " .. tostring(w.iconsDrawn))
    else check("none from the set without the mod", w.setIconsDrawn == 0, w.setIconsDrawn) end
    shot("rest")
    UISelectionByCategory("ALLUNITS", false, true, false, false) WaitSeconds(0.5)
    local n = table.getn(GetSelectedUnits() or {})
    check("units selected", n > 20, n)
    for i = 1, 4 do shot("selected" .. i) end
    w = World()
    if on then
        ConExecute("ui_IconEffects 0") WaitSeconds(0.3) shot("still")
        ConExecute("ui_IconEffects 1")
        ConExecute("ui_IconSet 0") WaitSeconds(0.3) w = World()
        check("off by the console: none from the set", w.setIconsDrawn == 0, w.setIconsDrawn) shot("original")
        ConExecute("ui_IconSet /mods/Reforged-Icons/icons") WaitSeconds(0.3) w = World()
        check("on again: all from the set", w.iconsDrawn > 30 and w.setIconsDrawn == w.iconsDrawn, w.setIconsDrawn)
        ConExecute("ui_IconSet /mods/no-such-folder") WaitSeconds(0.3) w = World()
        check("a folder that is not there: the game's own", w.iconsDrawn > 30 and w.setIconsDrawn == 0, w.setIconsDrawn)
        ConExecute("ui_IconSet /mods/Reforged-Icons/icons")
        for _, s in { 1.5, 3, 1 } do
            ConExecute("ui_StrategicIconScale " .. s) WaitSeconds(0.3) w = World()
            check("size " .. s, w.iconsDrawn > 30 and w.setIconsDrawn == w.iconsDrawn, w.setIconsDrawn) shot("size" .. s)
        end
    end
    LOG("TEST done: " .. failed .. " failed")
end)
