Callbacks.Dome146 = function(data)
    local at = { ueb4301 = { 90, 100 }, uab4301 = { 166, 100 }, urb4207 = { 90, 160 }, xsb4301 = { 166, 160 } }
    local many = tonumber(ScenarioInfo.Options.Dome146Many or "1")
    for id, p in at do
        for k = 1, many do
            local x, z = p[1] + 9 * math.mod(k - 1, 3), p[2] + 9 * math.floor((k - 1) / 3)
            CreateUnitHPR(id, 1, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
        end
    end
    CreateUnitHPR("ueb1301", 1, 128, GetSurfaceHeight(128, 128), 128, 0, 0, 0) CreateUnitHPR("ueb1301", 1, 128, GetSurfaceHeight(128, 200), 200, 0, 0, 0)
end
