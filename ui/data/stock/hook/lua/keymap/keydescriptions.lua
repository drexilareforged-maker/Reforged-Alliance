-- The program's own key actions' names in the game's key binding screen.
keyDescriptions['remaster_stats'] = 'Show performance statistics'
-- [cmd] (2026-12-11, task Q3 "Orders")
keyDescriptions['reforged_engineers_lead'] = 'Best engineer leads: the rest of the selection assists it, replacing orders'
keyDescriptions['reforged_engineers_lead_queued'] = 'Best engineer leads: the rest of the selection assists it, after the current orders'
keyDescriptions['reforged_stop_pathing'] = 'Stop engineer pathing: the selected engineers stop their walk and work from where they are'
keyDescriptions['remaster_cinecam'] = 'Cinematic camera in replays (on / off)'
keyDescriptions['remaster_photo'] = 'Take a photo of the world at twice the screen size'
keyDescriptions['remaster_photo_mode'] = 'Photo mode (open / close)'
keyDescriptions['remaster_palette'] = 'Command palette (search commands, key actions and options)'
keyDescriptions['remaster_report_ask'] = 'Report a problem (writes a report onto your Desktop)'
keyDescriptions['remaster_timeline'] = 'Replay timeline (show / hide)'
keyDescriptions['remaster_bookmark_add'] = 'Replay bookmark: add one at this moment'
keyDescriptions['remaster_bookmark_next'] = 'Replay bookmark: jump to the next one'
keyDescriptions['remaster_bookmark_previous'] = 'Replay bookmark: jump to the one before'
keyDescriptions['remaster_follow_cam'] = 'Follow camera on the selected unit (open / close)'
keyDescriptions['remaster_radial_ping'] = 'Radial ping menu (hold, point, let go)'
keyDescriptions['reforged_attack_move'] = 'Attack-move (click the ground: move there, attacking on the way)'
keyDescriptions['reforged_reclaim_labels'] = 'Reclaim labels: always on / only while Ctrl and Shift are held'
-- [supcom-fork] Reforged's target priorities (ours, 2026-12-11; /moho64ui/reforged/targeting.lua)
keyDescriptions['reforged_target_snipe'] = 'Target priority: snipe mode on / off (commanders, strategic weapons, extractors, power, shields first)'
keyDescriptions['reforged_target_hovered'] = 'Target priority: the type of unit under the cursor first'
keyDescriptions['shift_reforged_target_hovered'] = 'Target priority: the type of unit under the cursor first (Shift)'
keyDescriptions['reforged_target_default'] = 'Target priority: back to default'
-- [supcom-fork] Reforged's orders spread over a selection (ours, 2026-12-11; /moho64ui/reforged/distribute.lua)
keyDescriptions['reforged_distribute_orders'] = 'Distribute orders among the selected units'
keyDescriptions['reforged_distribute_orders_shift'] = 'Distribute orders among the selected units (Shift)'
keyDescriptions['reforged_distribute_hovered'] = 'Distribute orders of the unit under the cursor'
keyDescriptions['reforged_copy_orders'] = 'Copy orders of the unit under the cursor'
keyDescriptions['reforged_distribute_assisters'] = 'Shields, stealth fields and scouts guard the other selected units'
keyDescriptions['shift_reforged_distribute_hovered'] = 'Distribute orders of the unit under the cursor (Shift)'
keyDescriptions['shift_reforged_copy_orders'] = 'Copy orders of the unit under the cursor (Shift)'
keyDescriptions['shift_reforged_distribute_assisters'] = 'Shields, stealth fields and scouts guard the other selected units (Shift)'
-- (the re-test panel's: only in a program started with --retest, as its action in keyactions.lua)
if rawget(_G, 'moho64ui_RetestList') and moho64ui_RetestList() then
    keyDescriptions['remaster_retest'] = 'Re-test list (open / close)'
end
-- FAF's own camera spots (/lua/usercamera.lua's SaveCameraPosition0..9 / RestoreCameraPosition0..9: FAF 3839 and 3840
-- give them no names, so the key binding screen and the command palette showed their ids), remembered per map by
-- this program (ui/data/hook/lua/usercamera.lua); only where the game's files leave them without a name.
for remasterSpot = 0, 9 do
    if not keyDescriptions['SaveCameraPosition' .. remasterSpot] then
        keyDescriptions['SaveCameraPosition' .. remasterSpot] = 'Save camera spot ' .. remasterSpot .. ' (remembered for this map)'
    end
    if not keyDescriptions['RestoreCameraPosition' .. remasterSpot] then
        keyDescriptions['RestoreCameraPosition' .. remasterSpot] = 'Go to camera spot ' .. remasterSpot
    end
end
if not keyDescriptions['RestorePreviousCameraPosition'] then
    keyDescriptions['RestorePreviousCameraPosition'] = 'Go back to where the camera was before a camera spot'
end

-- [supcom-fork] Reforged's hotbuild keys (ours, 2026-12-02)
do
    local ok, hotbuild = pcall(import, '/moho64ui/reforged/hotbuild.lua')
    for _, f in (ok and hotbuild and hotbuild.Families) or {} do
        -- ([hotbuild layout] the layout's families: the next of the family, not the next tier)
        local again = f.group and 'press again for the next' or 'press again for the next tier'
        if f.group == 'single' then
            -- ([Q3-ui2] one role each: a factory's unit queued at once, a building placed; a role in several tiers as a
            -- family)
            if f.kind == 'unit' then
                keyDescriptions[f.action] = 'Factory: ' .. f.name .. ' (queued; with Shift 5)'
            else
                keyDescriptions[f.action] = 'Build: ' .. f.name .. (f.several and ' (press again for the next)' or '')
            end
        elseif f.kind == 'unit' and f.group then
            -- ([Q3-ui2] 2026-12-11: one unit queued at once; several chosen, then queued by clicks on the map)
            keyDescriptions[f.action] = 'Factory: ' .. f.name .. ' (one: queued, with Shift 5; several: press again to pick, click the map to queue)'
        elseif f.kind == 'unit' then
            keyDescriptions[f.action] = 'Factory: ' .. f.name .. ' (' .. again .. '; with Shift: 5)'
        elseif f.kind == 'upgrade' then
            keyDescriptions[f.action] = f.name .. ' (press again: the next step queued behind it)'
        elseif f.kind == 'template' then
            keyDescriptions[f.action] = f.name
        elseif f.kind == 'queuetemplate' then
            keyDescriptions[f.action] = 'Factory: ' .. f.name .. ' (each press gives the next one to the selected factories)'
        else
            keyDescriptions[f.action] = 'Build: ' .. f.name .. ' (' .. again .. ')'
        end
    end
end
keyDescriptions['reforged_stop_or_escape'] = 'Stop the selected units (nothing selected: what Escape always does)'
keyDescriptions['reforged_repeat_build'] = 'Repeat build of the selected factories, on or off'
-- [cmd] (2026-12-11, task AQ item 3)
keyDescriptions['reforged_self_destruct_instant'] = 'Destroy at once: self-destruct the selected units now, no countdown'
-- [cmd] (2026-12-11, task AQ item 4)
keyDescriptions['reforged_cap'] = 'Cap the structure under the mouse (storages, again: fabricators; power round radar and artillery), replacing orders'
keyDescriptions['reforged_cap_queued'] = 'Cap the structure under the mouse, after the current orders'
keyDescriptions['reforged_cycle_templates'] = 'Cycle the build templates that fit what is under the mouse (each press the next one)'
-- [Q3-ui2] (2026-12-11; /moho64ui/reforged/orderkeys.lua)
keyDescriptions['reforged_soft_stop'] = 'Soft stop (factories keep only what they are building now; missile silos keep a part-built missile, paused)'
keyDescriptions['reforged_dock'] = 'Dock: the selected aircraft go to the nearest air staging'
keyDescriptions['shift_reforged_dock'] = 'Dock, queued'
keyDescriptions['reforged_dock_damaged'] = 'Dock the damaged: only the selected aircraft below 90% health (the rest stay selected)'
keyDescriptions['shift_reforged_dock_damaged'] = 'Dock the damaged, queued'
-- [Q3-ui2] (2026-12-11) the selection keys (/moho64ui/reforged/selectkeys.lua)
do
    local ok, keys = pcall(import, '/moho64ui/reforged/selectkeys.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do keyDescriptions[a.name] = a.text end
    end
end
-- [Q3-ui2] (2026-12-11) the camera and interface keys (/moho64ui/reforged/viewkeys.lua)
do
    local ok, keys = pcall(import, '/moho64ui/reforged/viewkeys.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do keyDescriptions[a.name] = a.text end
    end
end
-- [Q3-ui2] (2026-12-11) the order keys for the whole selection (/moho64ui/reforged/unitkeys.lua)
do
    local ok, keys = pcall(import, '/moho64ui/reforged/unitkeys.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do keyDescriptions[a.name] = a.text end
    end
end
keyDescriptions['reforged_context_template_previous'] = 'Cycle the build templates that fit what is under the mouse, backwards (each press the one before)'
-- [Q3-ui2] (2026-12-11) zoom pop (/moho64ui/reforged/zoompop.lua)
do
    local ok, keys = pcall(import, '/moho64ui/reforged/zoompop.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do keyDescriptions[a.name] = a.text end
    end
end
-- [Q3-ui2] (2026-12-11) factory queue templates (/moho64ui/reforged/queuetemplates.lua)
do
    local ok, keys = pcall(import, '/moho64ui/reforged/queuetemplates.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do keyDescriptions[a.name] = a.text end
    end
end
-- (ours, 2027-01-01; TODO 350) units locked together in formation (/moho64ui/reforged/formlock.lua)
do
    local ok, keys = pcall(import, '/moho64ui/reforged/formlock.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do keyDescriptions[a.name] = a.text end
    end
end
-- [ui3] (2026-12-11) the Notify screen (/moho64ui/reforged/notifyscreen.lua)
do
    local ok, keys = pcall(import, '/moho64ui/reforged/notifyscreen.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do keyDescriptions[a.name] = a.text end
    end
end
-- [ui3] (2026-12-11) the mass fabricator panel (/moho64ui/reforged/fabpanel.lua)
do
    local ok, keys = pcall(import, '/moho64ui/reforged/fabpanel.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do keyDescriptions[a.name] = a.text end
    end
end
-- [Q3-ui2] (2026-12-12) the network windows (/moho64ui/reforged/netstats.lua)
do
    local ok, keys = pcall(import, '/moho64ui/reforged/netstats.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do keyDescriptions[a.name] = a.text end
    end
end
-- [ui3] (2026-12-11) the Scenario window (/moho64ui/reforged/scenario.lua)
do
    local ok, keys = pcall(import, '/moho64ui/reforged/scenario.lua')
    if ok and keys and keys.Actions then
        for _, a in keys.Actions do keyDescriptions[a.name] = a.text end
    end
end
-- [ui3] (2026-12-11) the range filter sets (multifunction.lua's hook)
keyDescriptions['reforged_weapon_ranges_all'] = "Show or hide every weapon range filter: countermeasure, anti-naval, build range, anti-air, direct fire and indirect fire"
keyDescriptions['reforged_intel_ranges_all'] = "Show or hide every intel range filter: counter-intelligence, omni, radar and sonar"
-- [wishes2, PR-69] (2026-12-19) the camera keys: held, they move the view as the arrow keys do
keyDescriptions['reforged_camera_move_up'] = 'Move the camera up (while the key is held, as the arrow keys do)'
keyDescriptions['reforged_camera_move_down'] = 'Move the camera down (while the key is held)'
keyDescriptions['reforged_camera_move_left'] = 'Move the camera left (while the key is held)'
keyDescriptions['reforged_camera_move_right'] = 'Move the camera right (while the key is held)'

-- [targetmenu] (2026-12-24) The Target Priority Menu's keys
do
    import('/moho64ui/reforged/targetmenu/opts.lua').AddKeyTexts(keyDescriptions, import('/moho64ui/reforged/targetmenu/settings.lua').Keys)
end
