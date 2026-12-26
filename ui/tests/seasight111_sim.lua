-- (ours, 2026-12-26; TODO 111) test callback Area111: a part of the map that can be played, as a mission sets it
Callbacks.Area111 = function(data)
    local r = { x0 = data.x0, y0 = data.z0, x1 = data.x1, y1 = data.z1 }
    SetPlayableRect(r.x0, r.y0, r.x1, r.y1)
    Sync.NewPlayableArea = { r.x0, r.y0, r.x1, r.y1 }
end
