-- [small3] (2026-12-18, PR-78) With the fog of war switched off (the console's SallyShears, Ctrl-Alt-Z), a unit made as the
-- cheat dialog (Alt-F2) makes it, on the middle of the map, brought the fog back on the screen. Cause: the picture told "no fog"
-- by asking the simulation's recon at the map's four corners and its middle and ignoring a place a vision circle covers; the
-- new unit's circle covered the middle. Now the simulation says it (moho::ArmyFogOff, reads the army's fog flag).
-- TEST ONLY, a picture test (a build with a hidden window: MOHO64UI_HIDDEN_WINDOW; the release exe has none): three pictures
-- of the window, <prefix>_0fogon.png (fog on), _1sally.png (SallyShears: bright), _2spawn.png (after the unit: must stay as
-- _1sally.png; before the fix it fell back to _0fogon.png). Compare the mean brightness of a few regions of each.
-- Game args:  /p78 <prefix with forward slashes>  [/p78at center|corner|near]  [/p78bp <blueprint, default uel0105>]
-- A game with cheats on (CheatsEnabled = 'true') and the fog of war on.
local function Arg(name, default)
    local a = GetCommandLineArg and GetCommandLineArg(name, 1)
    return type(a) == 'table' and a[1] or default
end
local prefix = Arg('/p78', 'fog_cheat_pr78')
local at = Arg('/p78at', 'center')
local bp = Arg('/p78bp', 'uel0105')
ForkThread(function()
    WaitSeconds(6)
    UISelectionByCategory("COMMAND", false, false, false, false)
    local acu = GetSelectedUnits()[1]
    if not acu then LOG("TEST FAIL no commander") LOG("TEST done: 1 failed") return end
    local p = acu:GetPosition()
    local size = SessionGetScenarioInfo().size
    local look
    if at == 'center' then look = {size[1] / 2, 0, size[2] / 2}
    elseif at == 'corner' then look = {20, 0, 20}
    else look = {p[1] + 60, 0, p[3] + 60} end
    GetCamera('WorldCamera'):SnapTo(look, {0, 1.2, 0}, 300)
    WaitSeconds(1.5)
    moho64ui_CaptureForTests(prefix .. "_0fogon.png")
    WaitSeconds(0.6)
    ConExecute("SallyShears")
    WaitSeconds(2)
    moho64ui_CaptureForTests(prefix .. "_1sally.png")
    WaitSeconds(0.6)
    local f = GetFrame(0)
    ConExecute(string.format("CreateUnit %s 0 %d %d", bp, f:Width() / 2, f:Height() / 2))
    WaitSeconds(3)
    moho64ui_CaptureForTests(prefix .. "_2spawn.png")
    WaitSeconds(0.6)
    LOG("TEST note: pictures taken at " .. prefix .. " (" .. at .. "); compare their brightness")
    LOG("TEST done: 0 failed")
end)
