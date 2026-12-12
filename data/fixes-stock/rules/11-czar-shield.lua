-- [reforged-rules] (2026-12-11, builder bal) The flying Aeon experimental's (UAA0310) personal shield, Reforged games
-- only (clean-room balance-p1.md section 2, F-bal-002). Its numbers (30000 health, 240 a second from 2 s after a hit,
-- 100 s to come back, 500 energy a second while on, size 26) are balance rows; this step adds what makes the original
-- game's scripts treat it as a personal shield the player switches on and off, as they do the Obsidian's (UAL0202):
-- PersonalShield with an owner-shield mesh, the Aeon shield hit, and the shield toggle. The owner-shield mesh is our
-- own mesh blueprint: the unit's own model and textures, from the player's install, drawn with the game's phase-shield
-- shader (nothing copied).
ReforgedBlueprintStep('czar shield', function(bps)
    local bp = bps.Unit['uaa0310']
    if not bp then return end
    local dir = '/units/uaa0310/'
    MeshBlueprint {
        BlueprintId = dir .. 'uaa0310_personalshield_mesh',
        Source = dir .. 'uaa0310_personalshield_mesh.bp',
        IconFadeInZoom = 130,
        LODs = {
            {
                MeshName = dir .. 'uaa0310_lod0.scm',
                AlbedoName = dir .. 'uaa0310_albedo.dds',
                NormalsName = dir .. 'uaa0310_normalsts.dds',
                SpecularName = dir .. 'uaa0310_specteam.dds',
                LookupName = '/effects/entities/PhaseShield/PhaseShieldLookup.dds',
                LODCutoff = 500,
                Scrolling = true,
                ShaderName = 'PhaseShield',
            },
        },
    }
    bp.Defense = bp.Defense or {}
    local sh = bp.Defense.Shield or {}
    bp.Defense.Shield = sh
    sh.PersonalShield = true
    sh.OwnerShieldMesh = dir .. 'uaa0310_personalshield_mesh'
    sh.ImpactEffects = sh.ImpactEffects or 'AeonShieldHit01'
    bp.General = bp.General or {}
    bp.General.ToggleCaps = bp.General.ToggleCaps or {}
    bp.General.ToggleCaps.RULEUTC_ShieldToggle = true
    bp.General.OrderOverrides = bp.General.OrderOverrides or {}
    bp.General.OrderOverrides.RULEUTC_ShieldToggle = { bitmapId = 'shield-personal', helpText = 'toggle_shield_personal' }
    bp.Display = bp.Display or {}
    bp.Display.Abilities = bp.Display.Abilities or {}
    local have = false
    for _, a in ipairs(bp.Display.Abilities) do
        if a == '<LOC ability_personalshield>Personal Shield' then have = true end
    end
    if not have then table.insert(bp.Display.Abilities, '<LOC ability_personalshield>Personal Shield') end
end)
