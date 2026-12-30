-- [reforged-rules] (2026-12-11, builder fact) The Novax centre builds its satellite as a factory does (clean-room
-- sim.md group D: F-sim-383), the blueprint half. Run by the Reforged blueprint layer in a Reforged game only. The
-- behaviour is in the Reforged hook package "novax" (data/fixes-stock/reforged-hook/novax: the centre's and the
-- satellite's scripts, /lua/SimUtils.lua).
--   * The centre (xeb2402) is a factory whose one product is its satellite (xea0002, category SATELLITE). The balance
--     table's rows make it one (the FACTORY category and its company, build rate 300, BuildableCategory SATELLITE,
--     the Move, Patrol, Pause and Stop orders) and give the numbers; what the behaviour needs is filled in here only
--     where it is unset, so a game without those rows still has a working centre.
--   * The satellite is built on the centre's launch cradle (Display.BuildAttachBone 'Attachpoint01', the bone the
--     original's script made its free satellite on).
ReforgedBlueprintStep('novax', function(bps)
    local bp = bps.Unit.xeb2402
    if not bp or not bps.Unit.xea0002 then return end
    local function Has(list, v)
        for _, x in list or {} do
            if x == v then return true end
        end
        return false
    end
    bp.Categories = bp.Categories or {}
    for _, c in { 'FACTORY', 'CONSTRUCTION', 'SHOWQUEUE', 'RALLYPOINT' } do
        if not Has(bp.Categories, c) then table.insert(bp.Categories, c) end
    end
    bp.Economy = bp.Economy or {}
    if not bp.Economy.BuildRate or bp.Economy.BuildRate <= 0 then bp.Economy.BuildRate = 300 end
    if type(bp.Economy.BuildableCategory) ~= 'table' or not bp.Economy.BuildableCategory[1] then
        bp.Economy.BuildableCategory = { 'SATELLITE' }
    end
    bp.General = bp.General or {}
    bp.General.CommandCaps = bp.General.CommandCaps or {}
    for _, c in { 'RULEUCC_Move', 'RULEUCC_Patrol', 'RULEUCC_Pause', 'RULEUCC_Stop' } do
        if bp.General.CommandCaps[c] == nil or bp.General.CommandCaps[c] == false then bp.General.CommandCaps[c] = true end
    end
    bp.Display = bp.Display or {}
    bp.Display.BuildAttachBone = 'Attachpoint01'
    -- (TODO 271) the satellite's MeshExtents are its model's own units in the original (27, 8, 27; it is drawn at 0.05 of
    -- that): helping engineers' beams ended up to 13.5 beside it. Its real size, which only those effects read. A mission's
    -- mod sets 27, 8, 27 again: kept by the core package's Blueprints.lua (KeepFields).
    local ph = bps.Unit.xea0002.Physics
    if ph then ph.MeshExtentsX, ph.MeshExtentsY, ph.MeshExtentsZ = 1.6, 1.4, 1.4 end
end)
