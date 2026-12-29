-- (ours, 2026-12-29; TODO 256, review) Which saves go on without a question (data/same_rules.txt). The program needs a VERSION.json beside its
-- folder. Without -GameArgs it saves a game as 'ver256'; with "/verof,<file>" it says what the program thinks of that save.
ForkThread(function()
    WaitSeconds(3)
    local arg = GetCommandLineArg('/verof', 1)
    if arg then
        local v = moho64ui_SavedGameVersion(arg[1])
        LOG("TEST note: " .. (v and ("asks: the save is of " .. v.save .. ", this program is " .. v.own) or "goes on without a question"))
        LOG("TEST done: 0 failed")
    else
        local saved
        local file = GetSpecialFilePath(import("/lua/user/prefs.lua").GetCurrentProfile().Name, 'ver256', 'SaveGame')
        InternalSaveGame(file, 'ver256', function(ok) saved = ok end)
        WaitSeconds(3)
        LOG("TEST note: saved: " .. tostring(saved) .. " " .. tostring(file))
        LOG("TEST done: " .. (saved and 0 or 1) .. " failed")
    end
    WaitSeconds(1) ExitApplication()
end)
