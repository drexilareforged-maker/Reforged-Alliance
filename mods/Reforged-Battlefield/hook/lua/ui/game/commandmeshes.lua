-- Reforged Battlefield: the small figure that shows where an order landed, in the clear colour of its kind of order.
do
    local Plain = '/mods/Reforged-Battlefield/textures/orders/plain_'
    for name, colour in { Move = 'c', Patrol = 'c', Ferry = 'c', Teleport = 'c', TransportLoadUnits = 'c', TransportReverseLoadUnits = 'c', TransportUnloadUnits = 'c',
        Attack = 'r', Nuke = 'r', Tactical = 'r', OverCharge = 'r', Guard = 'y', Repair = 'y', Capture = 'y', Reclaim = 'g', Sacrifice = 'g' } do
        if commandMeshResources[name] then commandMeshResources[name] = { commandMeshResources[name][1], Plain .. colour .. '.dds' } end
    end
end
