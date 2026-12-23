-- (TEST ONLY, fix-ui3, TODO 31, sheet No. 119: leaving a game showed the original game's menu, where Exit Game had to be clicked again)
-- The game asks to leave itself at 14 s, as the score screen's Continue and the game menu's exit do (ExitGame). Run it as a game test (--game-lua)
-- with MOHO64UI_EXIT_AFTER_GAME=1: the program must end by itself (exit code 0, log line "the game is left: the program ends"). Without that
-- variable a program with a test's Lua file goes back to the front end, as before (MOHO64UI_MENU_AFTER_GAME=1 does that for a launched game too).
-- A launched game with no test file (the launcher's skirmish) ends the program by itself: tested with this file's code in a scratch hook.
ForkThread(function()
    WaitSeconds(14)
    LOG("TEST note: ExitGame() asked")
    ExitGame()
end)
