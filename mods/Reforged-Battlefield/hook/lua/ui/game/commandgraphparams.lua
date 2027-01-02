-- Reforged Battlefield: the signs on the ground where orders lead, and their colours: blue for going somewhere, red for fighting, yellow for building,
-- green for taking in, the same as on the order buttons of Reforged Interface. The program draws the lines (ui_BattlefieldLook).
do
    local Pictures = '/mods/Reforged-Battlefield/textures/orders/'
    local function Colours(entry, rgb)
        entry.orderline_color, entry.orderline_selected_color, entry.orderline_highlight_color = '55' .. rgb, 'e8' .. rgb, 'ffffffff'
        entry.waypoint_color, entry.waypoint_selected_color, entry.waypoint_highlight_color = '70' .. rgb, 'f0' .. rgb, 'ffffffff'
    end
    local P = CommandGraphParams
    local Blue, Red, Yellow, Green = '74ceff', 'ff5c54', 'ffd05a', '6eeb96'
    for name, rgb in { default = Blue, default_MoveColors = Blue, default_AttackColors = Red, default_TransportColors = Blue, default_EngineeringColors = Yellow, default_SpecialColors = Green } do
        if P[name] then Colours(P[name], rgb) end
    end
    for name, picture in { Attack = 'attack', AggressiveMove = 'attackmove', Nuke = 'nuke', Move = 'move', Patrol = 'patrol', TransportLoadUnits = 'load',
        TransportUnloadUnits = 'unload', Ferry = 'ferry', Teleport = 'teleport', BuildMobile = 'build', Guard = 'guard', Reclaim = 'reclaim', Repair = 'repair',
        Dock = 'repair', Capture = 'capture', Sacrifice = 'sacrifice', OverCharge = 'attack' } do
        local entry = P['UNITCOMMAND_' .. name]
        if entry then entry.waypoint_texture = Pictures .. picture .. '.dds' end
    end
    if P.UNITCOMMAND_Reclaim then Colours(P.UNITCOMMAND_Reclaim, Green) end
    if P.UNITCOMMAND_OverCharge then Colours(P.UNITCOMMAND_OverCharge, Red) end
end
