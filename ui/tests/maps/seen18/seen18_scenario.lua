version = 3
ScenarioInfo = {
    name = 'Seen18', description = 'test only: Seton\'s with eighteen armies', type = 'skirmish', starts = true, preview = '',
    size = {1024, 1024}, map = '/maps/SCMP_009/SCMP_009.scmap', save = '/maps/SCMP_009/SCMP_009_save.lua', script = '/maps/SCMP_009/SCMP_009_script.lua',
    norushradius = 0.0,
    Configurations = { ['standard'] = { teams = { { name = 'FFA', armies = {'ARMY_1','ARMY_2','ARMY_3','ARMY_4','ARMY_5','ARMY_6','ARMY_7','ARMY_8',} }, },
        customprops = { ['ExtraArmies'] = STRING( 'ARMY_9 NEUTRAL_CIVILIAN X_1 X_2 X_3 X_4 X_5 X_6 X_7 X_8' ), }, }, },
}
