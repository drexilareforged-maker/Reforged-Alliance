-- The program's own key actions, beside the game's (their console commands: ui/user/keymap.cpp).
-- The performance statistics over the interface (docs/performance-lessons.md 5.5 and 6).
keyActions['remaster_stats'] = {
    action = 'remaster_stats',
    category = 'ui',
}
-- [cmd] (2026-12-11, task Q3 "Orders", F-sim-105 and F-sim-106) Best engineer leads (and its Shift twin) and Stop
-- engineer pathing (/moho64ui/reforged/engineers.lua). No key at first: the player picks one in Key Bindings.
keyActions['reforged_engineers_lead'] = {
    action = 'UI_Lua import("/moho64ui/reforged/engineers.lua").Lead(false)',
    category = 'orders',
}
keyActions['reforged_engineers_lead_queued'] = {
    action = 'UI_Lua import("/moho64ui/reforged/engineers.lua").Lead(true)',
    category = 'orders',
}
keyActions['reforged_stop_pathing'] = {
    action = 'UI_Lua import("/moho64ui/reforged/engineers.lua").StopPathing()',
    category = 'orders',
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
-- "Report a Problem", the report by hand (/moho64ui/lua/report.lua;, by request): one line of what happened,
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
-- The player's own bookmarks on the replay timeline (2026-11-07; /moho64ui/lua/timeline.lua, kept with the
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
-- The radial ping menu (its ring /moho64ui/lua/radialping.lua: 2026-10-28, pings our own AI understands): held,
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
-- The re-test panel, open or closed (the pick of 2026-11-09; its window /moho64ui/lua/retest.lua, the console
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
        -- ([Q3-ui2] 2026-12-11) the Alternative hotbuild preset's own families
        cats.keyCategories['reforged_hotbuild_altlayout'] = 'Alternative hotbuild preset: buildings'
        cats.keyCategories['reforged_hotunit_altlayout'] = 'Alternative hotbuild preset: units (factories; the highest tier first)'
        -- ([Q3-ui2] one building or one unit role each: on no key at first)
        cats.keyCategories['reforged_hotbuild_single'] = 'Hotbuild: one building each'
        cats.keyCategories['reforged_hotunit_single'] = 'Hotbuild: one unit each (factories)'
    end
end
-- [hotbuild layout] (2026-12-10) Stop: the game's own action is the console command `IssueCommand Stop`, which this
-- program's console does not have (ui/user/keymap.cpp logs "console command not built: IssueCommand"), so the Stop
-- key (S in the game's keys, Alt-S in ours) stopped nothing; the same order through the script function of that name.
-- ([Q3-ui2] 2026-12-11) through /moho64ui/reforged/orderkeys.lua Stop: missile silos with a missile part-built are
-- paused instead, their missile kept; a Vanilla game's Stop as the game's)
for _, name in { 'stop', 'shift_stop' } do
    if keyActions[name] and keyActions[name].action == 'IssueCommand Stop' then
        keyActions[name].action = 'UI_Lua import("/moho64ui/reforged/orderkeys.lua").Stop()'
    end
end
-- [Q3-ui2] (2026-12-11; ui.md F-ui-030, F-ui-032) the soft stop, dock and dock damaged (each with its Shift twin, queued)
for name, call in {
    reforged_soft_stop = 'SoftStop()',
    reforged_dock = 'Dock(false)', shift_reforged_dock = 'Dock(true)',
    reforged_dock_damaged = 'DockDamaged(false)', shift_reforged_dock_damaged = 'DockDamaged(true)',
} do
    keyActions[name] = { action = 'UI_Lua import("/moho64ui/reforged/orderkeys.lua").' .. call, category = 'orders' }
end
keyActions['reforged_stop_or_escape'] = {
    action = 'UI_Lua import("/moho64ui/reforged/hotkeys.lua").StopOrEscape()',
    category = 'orders',
}
keyActions['reforged_repeat_build'] = {
    action = 'UI_Lua import("/moho64ui/reforged/hotkeys.lua").ToggleRepeat()',
    category = 'orders',
}
-- [cmd] (2026-12-11, task AQ item 3) Self-Destruct at Once: the selected units die at once, no countdown
-- (/moho64ui/reforged/selfdestruct.lua; the game's own Self-Destruct key keeps its countdown). Its key: the hotkey
-- presets' (/moho64ui/reforged/hotkeys.lua).
keyActions['reforged_self_destruct_instant'] = {
    action = 'UI_Lua import("/moho64ui/reforged/selfdestruct.lua").Instant()',
    category = 'orders',
    reforgedOnly = true,
}
-- [cmd] (2026-12-11, task AQ item 4) The cap key and its queued twin: a ring of structures round the structure under
-- the mouse (/moho64ui/reforged/ring.lua). No key at first: the player picks one in Key Bindings.
keyActions['reforged_cap'] = {
    action = 'UI_Lua import("/moho64ui/reforged/ring.lua").CapKey(false)',
    category = 'orders',
}
keyActions['reforged_cap_queued'] = {
    action = 'UI_Lua import("/moho64ui/reforged/ring.lua").CapKey(true)',
    category = 'orders',
}
-- (the build templates that fit what is under the mouse, the next one each press: /moho64ui/reforged/contexttemplates.lua)
keyActions['reforged_cycle_templates'] = {
    action = 'UI_Lua import("/moho64ui/reforged/contexttemplates.lua").Cycle()',
    category = 'orders',
}
-- [Q3-ui2] (2026-12-11; ui.md F-ui-023 to F-ui-028) the selection keys (/moho64ui/reforged/selectkeys.lua, which lists
-- them), and the game's own commander keys through it: every commander, one in a transport by its transport
do
    local ok, keys = pcall(import, '/moho64ui/reforged/selectkeys.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do
            keyActions[a.name] = {
                action = 'UI_Lua import("/moho64ui/reforged/selectkeys.lua").Run("' .. a.name .. '")',
                category = 'selection',
            }
        end
    end
    for name, call in { goto_commander = 'GotoCommander()', select_commander = 'SelectCommander()' } do
        if keyActions[name] then
            keyActions[name].action = 'UI_Lua import("/moho64ui/reforged/selectkeys.lua").' .. call
        end
    end
end
-- [supcom-fork] Reforged's target priorities (ours, 2026-12-11; /moho64ui/reforged/targeting.lua): snipe mode on or off,
-- the type of unit under the cursor first, back to default. Reforged games only (`reforgedOnly`: our keymapper.lua
-- leaves them out of a Vanilla game's actions). Their keys: the hotkey preset's or the player's own (Key Bindings).
keyActions['reforged_target_snipe'] = {
    action = 'UI_Lua import("/moho64ui/reforged/targeting.lua").ToggleSnipe()',
    category = 'orders',
    reforgedOnly = true,
}
keyActions['reforged_target_hovered'] = {
    action = 'UI_Lua import("/moho64ui/reforged/targeting.lua").PrioritizeHovered()',
    category = 'orders',
    reforgedOnly = true,
}
-- (its Shift twin, named as the game's own twins are: a key given to the order in our hotkey presets brings Shift and
-- that key along, /moho64ui/reforged/hotkeys.lua; Shift held while aiming still works)
keyActions['shift_reforged_target_hovered'] = {
    action = 'UI_Lua import("/moho64ui/reforged/targeting.lua").PrioritizeHovered()',
    category = 'orders',
    reforgedOnly = true,
}
keyActions['reforged_target_default'] = {
    action = 'UI_Lua import("/moho64ui/reforged/targeting.lua").Default()',
    category = 'orders',
    reforgedOnly = true,
}

-- [supcom-fork] Reforged's orders spread over a selection (ours, 2026-12-11; /moho64ui/reforged/distribute.lua):
-- distribute the orders of the selected unit nearest the mouse (and its Shift twin: both clear first), or of the unit
-- under the cursor; copy the orders of the unit under the cursor; spread the support units over the selection (also a
-- right click on the Assist button). Their keys: the hotkey preset's, by these names (/moho64ui/reforged/hotkeys.lua),
-- or the player's own (Key Bindings). Reforged games only (`reforgedOnly`).
keyActions['reforged_distribute_orders'] = {
    action = 'UI_Lua import("/moho64ui/reforged/distribute.lua").DistributeNearest(false)',
    category = 'orders',
    reforgedOnly = true,
}
keyActions['reforged_distribute_orders_shift'] = {
    action = 'UI_Lua import("/moho64ui/reforged/distribute.lua").DistributeNearest(true)',
    category = 'orders',
    reforgedOnly = true,
}
keyActions['reforged_distribute_hovered'] = {
    action = 'UI_Lua import("/moho64ui/reforged/distribute.lua").DistributeHovered()',
    category = 'orders',
    reforgedOnly = true,
}
keyActions['reforged_copy_orders'] = {
    action = 'UI_Lua import("/moho64ui/reforged/distribute.lua").CopyHovered()',
    category = 'orders',
    reforgedOnly = true,
}
keyActions['reforged_distribute_assisters'] = {
    action = 'UI_Lua import("/moho64ui/reforged/distribute.lua").DistributeAssisters()',
    category = 'orders',
    reforgedOnly = true,
}
-- (the Shift twins of the last three, named as the game's own twins are; each does what its order does)
keyActions['shift_reforged_distribute_hovered'] = {
    action = 'UI_Lua import("/moho64ui/reforged/distribute.lua").DistributeHovered()',
    category = 'orders',
    reforgedOnly = true,
}
keyActions['shift_reforged_copy_orders'] = {
    action = 'UI_Lua import("/moho64ui/reforged/distribute.lua").CopyHovered()',
    category = 'orders',
    reforgedOnly = true,
}
keyActions['shift_reforged_distribute_assisters'] = {
    action = 'UI_Lua import("/moho64ui/reforged/distribute.lua").DistributeAssisters()',
    category = 'orders',
    reforgedOnly = true,
}
-- [Q3-ui2] (2026-12-11; ui.md F-ui-039, F-ui-041) the camera spots, back, the zoom lock and the interface keys
-- (/moho64ui/reforged/viewkeys.lua, which lists them), under the game's own Camera and Interface headings. Reforged
-- games only (`reforgedOnly`).
do
    local ok, keys = pcall(import, '/moho64ui/reforged/viewkeys.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do
            keyActions[a.name] = {
                action = 'UI_Lua import("/moho64ui/reforged/viewkeys.lua").Run("' .. a.name .. '")',
                category = a.category,
                reforgedOnly = true,
            }
        end
    end
end
-- [wishes2, PR-69] (2026-12-19) Move Camera Up / Down / Left / Right, on the keys the player picks (the WASD camera preset puts
-- them on W A S D): the press runs the engine's `remaster_camera_move <way>`, which does nothing by itself; the world view moves
-- the camera each frame while a key bound to it is held, as the arrow keys move it (they keep working). Under the game's own
-- Camera heading. Reforged games only (`reforgedOnly`).
for i, way in { 'up', 'down', 'left', 'right' } do
    keyActions['reforged_camera_move_' .. way] = {
        action = 'remaster_camera_move ' .. way,
        category = 'camera',
        reforgedOnly = true,
    }
end
-- [Q3-ui2] (2026-12-11; ui.md F-ui-029, F-ui-031) the ability switches, dive all and surface all, pause all and unpause
-- all, teleport and hard move (/moho64ui/reforged/unitkeys.lua, which lists them), under the game's own Orders heading.
-- Reforged games only (`reforgedOnly`); none is on a key at first.
do
    local ok, keys = pcall(import, '/moho64ui/reforged/unitkeys.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do
            keyActions[a.name] = {
                action = 'UI_Lua import("/moho64ui/reforged/unitkeys.lua").Run("' .. a.name .. '")',
                category = a.category,
                reforgedOnly = true,
            }
        end
    end
end
-- [Q3-ui2] (2026-12-11) the cycle of the build templates that fit what is under the mouse, backwards (the Community
-- preset's Shift-Tab; /moho64ui/reforged/contexttemplates.lua)
keyActions['reforged_context_template_previous'] = {
    action = 'UI_Lua import("/moho64ui/reforged/contexttemplates.lua").Cycle(true)',
    category = 'orders',
    reforgedOnly = true,
}
-- [Q3-ui2] (2026-12-11; ui.md F-ui-087) zoom pop (/moho64ui/reforged/zoompop.lua), under the game's own Camera heading.
-- Reforged games only (`reforgedOnly`); not on a key at first.
do
    local ok, keys = pcall(import, '/moho64ui/reforged/zoompop.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do
            keyActions[a.name] = {
                action = 'UI_Lua import("/moho64ui/reforged/zoompop.lua").Run("' .. a.name .. '")',
                category = a.category,
                reforgedOnly = true,
            }
        end
    end
end
-- [Q3-ui2] (2026-12-11; ui.md F-ui-077) save the selected factory's queue as a template (/moho64ui/reforged/queuetemplates.lua),
-- under the game's own Selection heading beside "create build template". Reforged games only; not on a key at first.
do
    local ok, keys = pcall(import, '/moho64ui/reforged/queuetemplates.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do
            keyActions[a.name] = {
                action = 'UI_Lua import("/moho64ui/reforged/queuetemplates.lua").Run("' .. a.name .. '")',
                category = a.category,
                reforgedOnly = true,
            }
        end
    end
end
-- (ours, 2027-01-01; TODO 350) units locked together in formation (/moho64ui/reforged/formlock.lua). Reforged games only.
do
    local ok, keys = pcall(import, '/moho64ui/reforged/formlock.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do
            keyActions[a.name] = {
                action = 'UI_Lua import("/moho64ui/reforged/formlock.lua").Run("' .. a.name .. '")',
                category = a.category,
                reforgedOnly = true,
            }
        end
    end
end
-- [ui3] (2026-12-11; ui.md F-ui-070) the Notify screen (/moho64ui/reforged/notifyscreen.lua), under the game's own
-- Interface heading. Reforged games only (`reforgedOnly`); the presets that name it put it on Ctrl-Alt-F1.
do
    local ok, keys = pcall(import, '/moho64ui/reforged/notifyscreen.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do
            keyActions[a.name] = {
                action = 'UI_Lua import("/moho64ui/reforged/notifyscreen.lua").Run("' .. a.name .. '")',
                category = a.category,
                reforgedOnly = true,
            }
        end
    end
end
-- [ui3] (2026-12-11; ui.md F-ui-062) the mass fabricator panel (/moho64ui/reforged/fabpanel.lua), under the game's own
-- Interface heading. Reforged games only (`reforgedOnly`); no key in any preset.
do
    local ok, keys = pcall(import, '/moho64ui/reforged/fabpanel.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do
            keyActions[a.name] = {
                action = 'UI_Lua import("/moho64ui/reforged/fabpanel.lua").Toggle()',
                category = a.category,
                reforgedOnly = true,
            }
        end
    end
end
-- [Q3-ui2] (2026-12-12; ui.md F-ui-134, keys.md 13) the network statistics, connection details and bandwidth windows
-- (/moho64ui/reforged/netstats.lua), under the game's own Interface heading. Reforged games only (`reforgedOnly`); F9
-- opens the first in the Hotbuild and Alternative presets, the others are on no key at first.
do
    local ok, keys = pcall(import, '/moho64ui/reforged/netstats.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do
            keyActions[a.name] = {
                action = 'UI_Lua import("/moho64ui/reforged/netstats.lua").Run("' .. a.name .. '")',
                category = a.category,
                reforgedOnly = true,
            }
        end
    end
end
-- [ui3] (2026-12-11; ui.md F-ui-088) the Scenario window (/moho64ui/reforged/scenario.lua). Reforged games only
-- (`reforgedOnly`); the presets that name it put it on F12.
do
    local ok, keys = pcall(import, '/moho64ui/reforged/scenario.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do
            keyActions[a.name] = {
                action = 'UI_Lua import("/moho64ui/reforged/scenario.lua").Run("' .. a.name .. '")',
                category = a.category,
                reforgedOnly = true,
            }
        end
    end
end
-- [ui3] (2026-12-11; ui.md F-ui-082) show all weapon ranges and show all intel ranges (multifunction.lua's hook). Reforged games
-- only (`reforgedOnly`); no key in any preset.
for name, kind in { reforged_weapon_ranges_all = 'weapon', reforged_intel_ranges_all = 'intel' } do
    keyActions[name] = {
        action = 'UI_Lua import("/lua/ui/game/multifunction.lua").ReforgedRanges("' .. kind .. '")',
        category = 'ui',
        reforgedOnly = true,
    }
end

-- [targetmenu] (2026-12-24) The Target Priority Menu's keys (/moho64ui/reforged/targetmenu/settings.lua), by the names the
-- vault's mod gave them, so keys given there stay. None has a key until the player gives one. Reforged games only.
do
    local Settings = import('/moho64ui/reforged/targetmenu/settings.lua')
    import('/moho64ui/reforged/targetmenu/opts.lua').AddKeyActions(keyActions, Settings.Keys, Settings.Module)
    for _, k in Settings.Keys do keyActions[k.name].reforgedOnly = true end
end
