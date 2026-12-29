-- (ours, 2026-12-28; TODO 232 "the graphics device was lost ... DXGI_ERROR_INVALID_CALL ... call RecoverDevice again") A running game whose
-- graphics device is lost: the picture comes back, or the program says what to do. ALWAYS with --shader-cache <a folder of the test's own>.
-- With --window: a game without one opens its map without the looks a remade world is given, so Safe Graphics cannot reach that world.
-- Game options: Recover232 = lose (the device really removed, ID3D12Device5::RemoveDevice) | wait (nothing asked: the renderer's own test switch
-- MOHO64_BAD_LIST="<the name of a drawing mark>" makes the card's command list wrong whenever that mark is drawn;
-- gfx_d3d12.cpp, BadListForTest; it begins MOHO64_BAD_LIST_AFTER seconds after the start;
-- MOHO64_BAD_LIST="the uploads" with MOHO64_BAD_LIST_TIMES=1: the list of the uploads, once).
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local mode = SessionGetScenarioInfo().Options.Recover232 or "lose"
local function state() return moho64ui_DeviceState() or {} end
ForkThread(function()
    WaitSeconds(5)
    local picture = (GetCommandLineArg("/r232_picture", 1) or {})[1]
    local s0 = state().stats or {}
    LOG(string.format("TEST note: before: %d models, %d draw calls", s0.models or -1, s0.drawCalls or -1))
    if mode == "lose" then check("the loss is asked for", moho64ui_RecoverDevice("lose"), true) end
    local tick, untilAt = GameTick(), moho64ui_WallSeconds() + 240
    -- (without a window nothing draws the world by itself: the interface drawn now, the world's picture with it)
    local function draw() if not state().pictures.window then moho64ui_PixelAt(400, 400) end end
    while (state().recoveries or 0) < 1 and not state().closing and moho64ui_WallSeconds() < untilAt do draw() WaitFrames(1) end
    local last = state().last or {}
    LOG(string.format("TEST note: lost %s (%s); %s round(s), %.1f s, error '%s'", tostring(last.wasLost), tostring(last.reason), tostring(last.tries), last.seconds or -1, tostring(last.error)))
    check("the picture was made anew after a loss", tostring(last.ok) .. " " .. tostring(last.wasLost), "true true")
    for i = 1, 20 do draw() WaitSeconds(0.5) end
    check("it stays: no further loss, not closing", tostring(state().recoveries) .. " " .. tostring(state().lost) .. " " .. tostring(state().closing), "1 false false")
    local s1 = state().stats or {}
    LOG(string.format("TEST note: after: %d models, %d draw calls", s1.models or -1, s1.drawCalls or -1))
    if picture and state().pictures.window then moho64ui_CaptureForTests(picture) WaitSeconds(1) end
    check("the world is drawn", (s1.models or 0) > 0 or (s1.drawCalls or 0) > 20, true)
    check("the game went on", GameTick() > tick + 50, true)
    local looks = moho64ui_Looks()
    LOG("TEST note: Safe Graphics " .. tostring(looks.safeGraphics) .. ", atmosphere " .. tostring(looks.atmosphere))
    LOG("TEST done: " .. failed .. " failed")
end)
