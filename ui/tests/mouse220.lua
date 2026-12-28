-- (TODO 220) the side buttons and the wheel's button of the mouse in the Key Bindings window, then in the game
ForkThread(function()
    local failed = 0
    local function check(what, got, want) if got == want then LOG("TEST ok   " .. what .. ": " .. tostring(got)) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end end
    WaitSeconds(3)
    local KB, HK = import('/lua/ui/dialogs/keybindings.lua'), import('/moho64ui/reforged/hotkeys.lua')
    local look = import('/lua/keymap/keymapper.lua').GetKeyCodeLookup()
    LOG("TEST note: names 4 " .. tostring(look[4]) .. ", 5 " .. tostring(look[5]) .. ", 6 " .. tostring(look[6]))
    local function poke(what) if what == 'middle' then moho64ui_WindowPoke("mbutton", 0) else moho64ui_WindowPoke("xbutton", what) end end
    local acts = { { 'select_commander', 1, 'XButton1' }, { 'select_naval', 2, 'XButton2' }, { 'select_air', 'middle', 'MiddleMouse' } }
    KB.CreateUI() WaitSeconds(0.5)
    for _, a in acts do
        check('its line is there', KB.ReforgedKeySelect(a[1]), true) check("the window for " .. a[1], KB.ReforgedKeyAssign(), true) WaitSeconds(0.2)
        poke(a[2]) WaitSeconds(0.3)
        check("  put on the pressed button", KB.ReforgedKeyCaptureOK(), true)
        check("  its key", HK.KeysOf(a[1])[1], a[3])
    end
    KB.ReforgedKeyClose() WaitSeconds(0.5)
    SelectUnits(nil) WaitSeconds(0.3) check("nothing selected", table.getn(GetSelectedUnits() or {}), 0)
    poke(1) WaitSeconds(0.5) check("button 4 selects the commander", table.getn(GetSelectedUnits() or {}), 1)
    HK.Bind('select_commander', 'MiddleMouse') WaitSeconds(0.3)
    SelectUnits(nil) WaitSeconds(0.3) poke('middle') WaitSeconds(0.5) check("the wheel's button selects the commander", table.getn(GetSelectedUnits() or {}), 1)
    SelectUnits(nil) WaitSeconds(0.3) moho64ui_WindowPoke("mbutton", 60) WaitSeconds(0.5) check("the wheel's button dragged (the camera) selects nothing", table.getn(GetSelectedUnits() or {}), 0)
    HK.Bind('select_commander', 'Shift-XButton2')
    check("with Shift: named", HK.KeysOf('select_commander')[1], 'Shift-XButton2')
    LOG("TEST done: " .. failed .. " failed")
end)
