version = 3
ScenarioInfo = {
    name = 'Table16', description = 'test only: Seton\'s with sixteen armies', type = 'skirmish', starts = true, preview = '',
    size = {1024, 1024}, map = '/maps/SCMP_009/SCMP_009.scmap', save = '/maps/SCMP_009/SCMP_009_save.lua', script = '/maps/SCMP_009/SCMP_009_script.lua',
    norushradius = 0.0,
    Configurations = { ['standard'] = { teams = { { name = 'FFA', armies = {'ARMY_1','ARMY_2','ARMY_3','ARMY_4','ARMY_5','ARMY_6','ARMY_7','ARMY_8','ARMY_10','ARMY_11','ARMY_12','ARMY_13','ARMY_14','ARMY_15','ARMY_16','ARMY_17',} }, },
        customprops = { ['ExtraArmies'] = STRING( 'ARMY_9 NEUTRAL_CIVILIAN' ), }, }, },
}
