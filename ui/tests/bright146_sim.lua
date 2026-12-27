Callbacks.Bright146 = function(data)
    local n, w, h = 0, ScenarioInfo.size[1], ScenarioInfo.size[2]
    local kinds = { "ueb1301", "uab1301", "urb1301", "xsb1301", "ueb4301", "uab4301", "urb4207", "xsb4301", "uel0303", "ual0303", "url0303", "xsl0303", "uea0302", "uaa0302", "ues0302", "uas0302", "ueb2302", "xsb2302", "uab0301", "ueb0301" }
    local groups = { shields = { "ueb4301", "uab4301", "urb4207", "xsb4301" }, power = { "ueb1301", "uab1301", "urb1301", "xsb1301" },
                     tanks = { "uel0303", "ual0303", "url0303", "xsl0303" }, rest = { "uea0302", "uaa0302", "ueb2302", "xsb2302", "uab0301", "ueb0301" } }
    kinds = groups[ScenarioInfo.Options.Bright146Kinds or ""] or kinds
    local many = table.getn(kinds)
    for i = 0, 19 do
        for j = 0, 24 do
            local id = kinds[math.mod(i * 25 + j, many) + 1]
            local x, z = w * (0.08 + 0.84 * i / 19), h * (0.08 + 0.84 * j / 24)
            local ok = pcall(CreateUnitHPR, id, math.mod(i + j, 2) + 1, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
            if ok then n = n + 1 end
        end
    end
    LOG("TEST note: units made " .. n)
end
