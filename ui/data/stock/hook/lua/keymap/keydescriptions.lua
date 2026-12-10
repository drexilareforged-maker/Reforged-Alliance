-- The program's own key actions' names in the game's key binding screen.
keyDescriptions['remaster_stats'] = 'Show performance statistics'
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
        if f.kind == 'unit' then
            keyDescriptions[f.action] = 'Factory: ' .. f.name .. ' (' .. again .. '; with Shift: 5)'
        elseif f.kind == 'upgrade' then
            keyDescriptions[f.action] = f.name
        elseif f.kind == 'template' then
            keyDescriptions[f.action] = f.name
        else
            keyDescriptions[f.action] = 'Build: ' .. f.name .. ' (' .. again .. ')'
        end
    end
end
keyDescriptions['reforged_stop_or_escape'] = 'Stop the selected units (nothing selected: what Escape always does)'
keyDescriptions['reforged_repeat_build'] = 'Repeat build of the selected factories, on or off'
