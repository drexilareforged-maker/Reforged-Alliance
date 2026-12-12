-- Reforged's support commander presets (task AQ item 1, 2026-12-11): the blueprints the Reforged blueprint layer makes
-- (data/fixes-stock/rules/30-presets.lua: ids, cost, categories, the gateway menu's order), the plain one's picture for
-- them, and a preset made complete fitted with its enhancements a tick later. Needs an engine with the Reforged
-- blueprint layer (the rules folder beside the fix files). Run as tools/reforged_tests.ps1's game (three armies,
-- cheats on, TestSpawn), once as it is and once with ReforgedMode = 'vanilla' (no presets at all). Every check logs
-- "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function has(list, x)
    for _, v in list or {} do if v == x then return true end end
    return false
end

ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local bps = __blueprints
    local count = { uel0301 = 0, ual0301 = 0, url0301 = 0, xsl0301 = 0 }
    for id, bp in bps do
        if type(id) == 'string' and not string.find(id, '/', 1, true) and type(bp) == 'table' and bp.ReforgedPreset then
            local base = bp.ReforgedPreset.Base
            if count[base] then count[base] = count[base] + 1 end
        end
    end
    if vanilla then
        check("Vanilla: no presets", count.uel0301 + count.ual0301 + count.url0301 + count.xsl0301, 0)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    -- every preset's cost and upgrades, for a comparison with the balance table's preset rows (a run with the
    -- balance rules too)
    for id, bp in bps do
        if type(id) == 'string' and not string.find(id, '/', 1, true) and type(bp) == 'table' and bp.ReforgedPreset then
            LOG(string.format("TEST cost %s %s %d %d %d %s", id, bp.ReforgedPreset.Base, bp.Economy.BuildCostMass,
                bp.Economy.BuildCostEnergy, bp.Economy.BuildTime, table.concat(bp.ReforgedPreset.Enhancements, ";")))
        end
    end
    check("UEF presets", count.uel0301, 6)
    check("Aeon presets", count.ual0301, 6)
    check("Cybran presets", count.url0301, 7)
    check("Seraphim presets", count.xsl0301, 6)

    -- the resource preset's cost: the plain one's and the enhancement's
    local base, eco = bps['uel0301'], bps['uel0301_rf_eco']
    check("the UEF resource preset exists", eco ~= nil, true)
    if eco and base then
        local e = base.Enhancements.ResourceAllocation
        check("its mass: plain + enhancement", eco.Economy.BuildCostMass, base.Economy.BuildCostMass + e.BuildCostMass)
        check("its energy: plain + enhancement", eco.Economy.BuildCostEnergy, base.Economy.BuildCostEnergy + e.BuildCostEnergy)
        check("its build time: plain + enhancement", eco.Economy.BuildTime, base.Economy.BuildTime + e.BuildTime)
        local plainTeleport = base.Economy.BuildCostMass * (base.Economy.TeleportMassMod or 0.01) + base.Economy.BuildCostEnergy * (base.Economy.TeleportEnergyMod or 0.01)
        local presetTeleport = eco.Economy.BuildCostMass * eco.Economy.TeleportMassMod + eco.Economy.BuildCostEnergy * eco.Economy.TeleportEnergyMod
        check("its teleport costs the plain one's", math.abs(presetTeleport - plainTeleport) < 0.01, true)
        local plainMult = (base.Reforged and base.Reforged.VetMassMult) or 2
        local presetMult = eco.Reforged and eco.Reforged.VetMassMult
        LOG(string.format("TEST note: veterancy factor plain %s, preset %s", tostring(plainMult), tostring(presetMult)))
        check("it vets as the plain one with its upgrade (factor x mass the same)",
            presetMult and math.abs(presetMult * eco.Economy.BuildCostMass - plainMult * base.Economy.BuildCostMass) < 0.01, true)
        local cats = eco.Categories or {}
        check("a support commander", has(cats, 'SUBCOMMANDER'), true)
        check("built by the gateway", has(cats, 'BUILTBYQUANTUMGATE') and has(cats, 'UEF'), true)
        check("marked a preset, this preset, its enhancement", has(cats, 'REFORGEDPRESET') and has(cats, 'REFORGEDPRESET_ECO') and has(cats, 'ResourceAllocation'), true)
        check("named for its preset", eco.Description, 'Support Armored Command Unit (Resource preset)')
        check("its upgrade in its abilities", has(eco.Display.Abilities, 'Upgrade: Resource Allocation System'), true)
        check("its enhancements keep their tabs", eco.Enhancements and eco.Enhancements.Shield ~= nil, true)
    end

    -- the UEF gateway's menu: the plain one, then the six in order
    local ids = EntityCategoryGetUnitList(categories.BUILTBYQUANTUMGATE * categories.UEF)
    local items = import('/lua/ui/game/construction.lua').FormatData(ids, 'construction')
    local shown = {}
    for _, it in items do
        if it.type == 'item' and string.find(it.id, '^uel0301') then table.insert(shown, it.id) end
    end
    check("the UEF gateway's support commanders in order", table.concat(shown, " "),
        "uel0301 uel0301_rf_eco uel0301_rf_combat uel0301_rf_engineer uel0301_rf_heavy uel0301_rf_bubble uel0301_rf_intel")

    -- the plain one's picture
    local P = import('/moho64ui/reforged/presets.lua')
    check("a preset's picture path: the plain one's", P.IconPath('/textures/ui/common/icons/units/uel0301_rf_eco_icon.dds'), '/textures/ui/common/icons/units/uel0301_icon.dds')
    check("any other path as it is", P.IconPath('/textures/ui/common/icons/units/uel0105_icon.dds'), '/textures/ui/common/icons/units/uel0105_icon.dds')
    check("the interface finds the preset's picture", DiskGetFileInfo('/textures/ui/common/icons/units/uel0301_rf_eco_icon.dds') and true or false,
        DiskGetFileInfo('/textures/ui/common/icons/units/uel0301_icon.dds') and true or false)

    -- a preset made complete: fitted a tick later (the Cybran cloak preset and the UEF resource one)
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local function spawn(bp, dx)
        SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = bp, x = home[1] + dx, z = home[3] + 12, count = 1 } })
    end
    spawn('url0301_rf_cloak', 10)
    spawn('uel0301_rf_eco', 16)
    WaitSeconds(1.5)
    local EC = import('/lua/enhancementcommon.lua')
    local function find(bp)
        UISelectionByCategory('SUBCOMMANDER', false, false, false, false)
        local found = nil
        for _, u in GetSelectedUnits() or {} do
            if u:GetBlueprint().BlueprintId == bp then found = u end
        end
        SelectUnits(nil)
        return found
    end
    local cloak, ras = find('url0301_rf_cloak'), find('uel0301_rf_eco')
    check("the cloak preset made", cloak ~= nil, true)
    check("the resource preset made", ras ~= nil, true)
    if cloak then
        local e = EC.GetEnhancements(cloak:GetEntityId()) or {}
        check("the cloak preset: cloak on its back", e.Back, 'CloakingGenerator')
        check("and the amplifier on its right arm", e.RCH, 'FocusConvertor')
    end
    if ras then
        local e = EC.GetEnhancements(ras:GetEntityId()) or {}
        check("the resource preset: the resource system on its right arm", e.RCH, 'ResourceAllocation')
        local econ = ras:GetEconData() or {}
        LOG("TEST note: the resource preset makes " .. tostring(econ.massProduced) .. " mass and " .. tostring(econ.energyProduced) .. " energy a second")
        check("and makes mass", (econ.massProduced or 0) > 0, true)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
