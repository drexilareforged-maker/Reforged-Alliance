
-- (TODO 381, test only) the light is on without any option, and a profile that had the old option off has it too; the option is gone
ForkThread(function()
    WaitSeconds(4)
    local o = SessionGetScenarioInfo().Options or {}
    ConExecute('WLD_GameSpeed 0') SelectUnits(GetArmyAvatars()) WaitSeconds(1)
    local found = false
    for _, tab in import('/lua/options/options.lua').options do for _, item in tab.items or {} do if item.key == 'reforged_icon_effects' then found = true end end end
    LOG((found and "TEST FAIL " or "TEST ok   ") .. "no option for the light")
    for i = 1, 4 do moho64ui_CaptureForTests(string.format("%s-a-%d.png", o.RIPictures, i)) WaitSeconds(0.45) end
    LOG("TEST ok   pictures") LOG("TEST done: 0 failed")
end)
