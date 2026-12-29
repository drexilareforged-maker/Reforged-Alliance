-- (ours, 2026-12-29; TODO 250) A game to play again later: run it with an older program and -Fp ("Victory=sandbox;GameSpeed=adjustable",
-- -ThreeArmies). Its commander walks and is named, it is saved at 100 s as 'old250' and goes on to 180 s; LastGame.SCFAReplay beside its
-- fingerprints, and the save, are then for names_replay250.lua and names_save250.lua with the newer program.
ForkThread(function()
    local function till(s) while GetGameTimeSeconds() < s do WaitSeconds(0.1) end end
    till(8)
    local cdr = GetArmyAvatars()[1]
    local p = cdr:GetPosition()
    ConExecute("WLD_GameSpeed 5")
    moho64ui_IssueMoveForTests({ cdr }, p[1] + 20, p[2], p[3] + 20)
    till(30) cdr:SetCustomName('Boss')
    till(100)
    local saved, why = nil, nil
    local file = GetSpecialFilePath(import("/lua/user/prefs.lua").GetCurrentProfile().Name, 'old250', 'SaveGame')
    InternalSaveGame(file, 'old250', function(ok, text) saved, why = ok, text end)
    till(104)
    LOG("TEST note: saved: " .. tostring(saved) .. " " .. tostring(why) .. " " .. tostring(file))
    till(180)
    LOG("TEST done: " .. (saved and 0 or 1) .. " failed") WaitSeconds(1) ExitApplication()
end)
