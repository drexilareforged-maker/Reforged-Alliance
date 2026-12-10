-- The program's own key actions, beside the game's (their console commands: ui/user/keymap.cpp).
-- The performance statistics over the interface (docs/performance-lessons.md 5.5 and 6).
keyActions['remaster_stats'] = {
    action = 'remaster_stats',
    category = 'ui',
}
-- The cinematic camera for replays, on or off (ui/maui/worldview.cpp: any camera input hands the
-- camera back), and a photo of the world at twice the screen's size (in any game).
keyActions['remaster_cinecam'] = {
    action = 'remaster_cinecam',
    category = 'camera',
}
keyActions['remaster_photo'] = {
    action = 'remaster_photo',
    category = 'ui',
}
-- The photo mode, open or closed (ui/maui/worldview.cpp, its panel /moho64ui/lua/photomode.lua): a free camera, the
-- picture's own time of day, weather and lens, photos up to four times the screen's size; Esc leaves it too.
keyActions['remaster_photo_mode'] = {
    action = 'remaster_photo_mode',
    category = 'ui',
}
-- The command palette, open or closed (its panel /moho64ui/lua/palette.lua, the console command remaster_palette:
-- ui/user/keymap.cpp): a search over the console's commands and variables, the key map's actions and the Options
-- dialog's options; Esc or a click outside closes it too.
keyActions['remaster_palette'] = {
    action = 'remaster_palette',
    category = 'ui',
}
-- "Report a Problem", the report by hand (/moho64ui/lua/report.lua; Chris, 2026-11-20): one line of what happened,
-- then the report's zip onto the Desktop. In the front end and in a game.
keyActions['remaster_report_ask'] = {
    action = 'UI_Lua import("/moho64ui/lua/report.lua").Ask()',
    category = 'ui',
}
-- The replay timeline, shown or hidden (ui/user/replay_timeline.cpp, its bar /moho64ui/lua/timeline.lua): the
-- replay's length, its moments and jumps to any point; only while a replay plays.
keyActions['remaster_timeline'] = {
    action = 'remaster_timeline',
    category = 'ui',
}
-- The player's own bookmarks on the replay timeline (Chris, 2026-11-07; /moho64ui/lua/timeline.lua, kept with the
-- replay in a file beside it): one where the replay is now, a jump to the next one and to the one before; only while
-- a replay plays.
keyActions['remaster_bookmark_add'] = {
    action = 'UI_Lua import("/moho64ui/lua/timeline.lua").AddBookmarkHere()',
    category = 'ui',
}
keyActions['remaster_bookmark_next'] = {
    action = 'UI_Lua import("/moho64ui/lua/timeline.lua").NextBookmark()',
    category = 'ui',
}
keyActions['remaster_bookmark_previous'] = {
    action = 'UI_Lua import("/moho64ui/lua/timeline.lua").PreviousBookmark()',
    category = 'ui',
}
-- The follow camera, open or closed (its frame /moho64ui/lua/followcam.lua, its camera ui/maui/worldview.cpp): a small
-- picture in a corner that follows the first selected unit; a left click on it jumps the main camera there.
keyActions['remaster_follow_cam'] = {
    action = 'remaster_follow_cam',
    category = 'camera',
}
-- The radial ping menu (its ring /moho64ui/lua/radialping.lua: Chris, 2026-10-28, pings our own AI understands): held,
-- the mouse's way lights a ping, letting go sends it to the allies (FAF's ping with our Intent and Target).
keyActions['remaster_radial_ping'] = {
    action = 'UI_Lua import("/moho64ui/lua/radialping.lua").Open()',
    category = 'ui',
}
-- Reforged (ours, 2026-12-01): the attack-move order mode (/moho64ui/reforged/attackmove.lua, the orders panel's button),
-- and the reclaim labels shown all the time or only while Ctrl and Shift are held (/moho64ui/reforged/reclaimlabels.lua).
-- No key is bound to them at first: the player picks one in Key Bindings.
keyActions['reforged_attack_move'] = {
    action = 'UI_Lua import("/moho64ui/reforged/attackmove.lua").Start()',
    category = 'orders',
}
keyActions['reforged_reclaim_labels'] = {
    action = 'UI_Lua import("/moho64ui/reforged/reclaimlabels.lua").ToggleAlways()',
    category = 'ui',
}
-- The re-test panel, open or closed (Chris's pick of 2026-11-09; its window /moho64ui/lua/retest.lua, the console
-- command remaster_retest: ui/user/keymap.cpp, the list and the verdicts ui/user/retest.h). Only in a program started
-- with --retest <list.md>: without it the action does not exist (nothing of the panel is in a shipped build's way).
if rawget(_G, 'moho64ui_RetestList') and moho64ui_RetestList() then
    keyActions['remaster_retest'] = {
        action = 'remaster_retest',
        category = 'ui',
    }
end

-- [supcom-fork] Reforged's hotbuild (ours, 2026-12-02; /moho64ui/reforged/hotbuild.lua): a key per family of buildings,
-- the family's lowest tier the selection can build, pressed again the next. Their keys: our keymapper.lua hook.
-- (2026-12-09) also the factories' unit families and the upgrade, under categories of their own in Key Bindings; a
-- key with a family runs /moho64ui/reforged/hotkeys.lua's Key (keymapper's GetKeyMappings), which gives the key's own
-- order when the selection cannot build the family. The command below is what the family does alone.
-- [hotbuild layout] (2026-12-10) the classic hotbuild keyboard's families (`group = 'layout'`) under headings of their
-- own, and its two orders of our own: Esc's Stop (Escape as always when nothing is selected) and Z's repeat build.
do
    local ok, hotbuild = pcall(import, '/moho64ui/reforged/hotbuild.lua')
    for i, f in (ok and hotbuild and hotbuild.Families) or {} do
        local category = (f.kind == 'unit') and 'reforged_hotunit' or 'reforged_hotbuild'
        if f.group then category = category .. '_' .. f.group end
        keyActions[f.action] = {
            action = 'UI_Lua import("/moho64ui/reforged/hotbuild.lua").Press("' .. f.action .. '")',
            category = category,
            order = i,
        }
    end
    local okCats, cats = pcall(import, '/lua/keymap/keycategories.lua')
    if okCats and cats and cats.keyCategories then
        cats.keyCategories['reforged_hotbuild'] = 'Hotbuild: buildings (engineers and commanders)'
        cats.keyCategories['reforged_hotunit'] = 'Hotbuild: units (factories)'
        cats.keyCategories['reforged_hotbuild_layout'] = 'Hotbuild preset: buildings'
        cats.keyCategories['reforged_hotunit_layout'] = 'Hotbuild preset: units (factories; the keyboard rows are tech 1, 2, 3)'
    end
end
-- [hotbuild layout] (2026-12-10) Stop: the game's own action is the console command `IssueCommand Stop`, which this
-- program's console does not have (ui/user/keymap.cpp logs "console command not built: IssueCommand"), so the Stop
-- key (S in the game's keys, Alt-S in ours) stopped nothing; the same order through the script function of that name.
for _, name in { 'stop', 'shift_stop' } do
    if keyActions[name] and keyActions[name].action == 'IssueCommand Stop' then
        keyActions[name].action = 'UI_Lua IssueCommand("Stop")'
    end
end
keyActions['reforged_stop_or_escape'] = {
    action = 'UI_Lua import("/moho64ui/reforged/hotkeys.lua").StopOrEscape()',
    category = 'orders',
}
keyActions['reforged_repeat_build'] = {
    action = 'UI_Lua import("/moho64ui/reforged/hotkeys.lua").ToggleRepeat()',
    category = 'orders',
}
