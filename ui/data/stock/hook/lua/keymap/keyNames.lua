-- (TODO 220) (ours, 2026-12-28; a player: "I can't bind the commands to the mouse, only to the keyboard") This file is a hook: the program
-- reads it after the game's /lua/keymap/keyNames.lua. The game's list of keys leaves out Windows' codes 5 and 6, the mouse's side buttons:
-- they reached the game as keys, but nothing could be put on them. (Code 4, "MiddleMouse", the wheel's button, is in it.)
keyNames['05'] = keyNames['05'] or 'XButton1'
keyNames['06'] = keyNames['06'] or 'XButton2'
