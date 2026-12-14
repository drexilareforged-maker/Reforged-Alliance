-- PR-58 (sacu): the plain support commanders against their presets: health, cost, build time, upgrade texts.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    if vanilla then LOG("TEST done: 0 failed") return end
    local D = import('/lua/ui/help/unitdescription.lua').Description
    for _, base in { 'uel0301', 'ual0301', 'url0301', 'xsl0301' } do
        local b = __blueprints[base]
        local n = 0
        for id, bp in __blueprints do
            if type(id) == 'string' and type(bp) == 'table' and bp.ReforgedPreset and bp.ReforgedPreset.Base == base then
                n = n + 1
                local mass, en, bt = b.Economy.BuildCostMass, b.Economy.BuildCostEnergy, b.Economy.BuildTime
                for _, name in bp.ReforgedPreset.Enhancements do
                    local e = b.Enhancements[name]
                    mass = mass + (e.BuildCostMass or 0) en = en + (e.BuildCostEnergy or 0) bt = bt + (e.BuildTime or 0)
                    -- the upgrade's text, found under the preset's id as under the plain one's
                    local key = (e.Icon and (id .. '-' .. e.Icon))
                    check(id .. " " .. name .. " text", key and D[key] ~= nil or (D[base .. '-' .. tostring(e.Icon)] == nil), true)
                    if e.Icon and D[base .. '-' .. e.Icon] then check(id .. " " .. name .. " same text as plain", D[key], D[base .. '-' .. e.Icon]) end
                end
                check(id .. " health = plain", bp.Defense.MaxHealth, b.Defense.MaxHealth)
                check(id .. " mass = plain + upgrades", bp.Economy.BuildCostMass, mass)
                check(id .. " energy = plain + upgrades", bp.Economy.BuildCostEnergy, en)
                check(id .. " build time = plain + upgrades", bp.Economy.BuildTime, bt)
            end
        end
        check(base .. " has presets", n > 0, true)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
