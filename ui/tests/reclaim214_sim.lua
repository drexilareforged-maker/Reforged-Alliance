Callbacks.ReclaimClick = function(data)
    for _, d in { -6, 0, 6 } do
        local x, z = data.x + d, data.z
        local u = CreateUnitHPR('uel0201', 1, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
        local w = u:CreateWreckageProp(0)
        LOG("TEST note: wreck " .. tostring(w ~= nil) .. " height " .. GetSurfaceHeight(x, z))
        u:Destroy()
    end
    -- the ground's own scouts, so that the wrecks are seen
    local s = CreateUnitHPR('uel0101', 1, data.x, GetSurfaceHeight(data.x, data.z - 12), data.z - 12, 0, 0, 0)
    IssueStop({ s })
end
