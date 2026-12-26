-- (ours, 2026-12-26; TODO 126) a player leans the camera down with Space and the mouse: a gun at the place looked at is as loud as before;
-- a script's lean (SnapTo with a pitch) is still heard from its own place
ForkThread(function()
    WaitSeconds(4)
    local failed = 0
    local function check(what, ok) if not ok then failed = failed + 1 end LOG("TEST " .. (ok and "ok   " or "FAIL ") .. what) end
    local cam, at = GetCamera("WorldCamera"), GetArmyAvatars()[1]:GetPosition()
    local function loud()  -- (decibels at the place looked at, and the share of each ear)
        local ok, l, r = moho64ui_SoundAt("UELWeapon", "UEL0203_Riot_Gun", at[1], at[2], at[3])
        WaitSeconds(0.6)
        return ok and l and 20 * math.log10(l + r) or -99
    end
    local W, H = GetFrame(0).Width(), GetFrame(0).Height()
    cam:Reset() WaitSeconds(0.5)
    cam:MoveTo(at, { 3.1415927, 0.9, 0 }, 60, 0) WaitSeconds(0.5)
    cam:RevertRotation() WaitSeconds(2)
    local before, s0 = loud(), cam:SaveSettings()
    moho64ui_MouseMove(W / 2, H / 2) WaitSeconds(0.2)
    moho64ui_Key(32, "", "down") WaitSeconds(0.1)
    moho64ui_MouseMove(W / 2, H / 2 + 1) WaitSeconds(0.1)
    for _, dy in { -60, -120, -250 } do
        moho64ui_MouseMove(W / 2 + dy, H / 2 + dy) WaitSeconds(0.3)
        local s, now = cam:SaveSettings(), loud()
        check(string.format("leaned to %.2f, turned to %.2f (from %.2f, %.2f): %.1f dB, before %.1f dB", s.Pitch, s.Heading, s0.Pitch, s0.Heading, now, before), math.abs(now - before) < 0.6 and s.Pitch ~= s0.Pitch)
    end
    moho64ui_Key(32, "", "up") WaitSeconds(2)
    local back = loud()
    check(string.format("let go: %.1f dB", back), math.abs(back - before) < 0.6)
    cam:SnapTo(at, { 3.1415927, 0.15, 0 }, 60) WaitSeconds(0.5)
    local script = loud()
    check(string.format("a script's low camera: %.1f dB, softer", script), script < before - 3)
    LOG("TEST done, " .. failed .. " failed") ExitApplication()
end)
