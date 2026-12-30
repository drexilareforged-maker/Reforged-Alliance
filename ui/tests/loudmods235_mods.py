# (ours, 2026-12-30; TODO 235) writes the test mods for loudmods235.lua with broken lists into the folder given (its own, empty one):
#   py -3.12 loudmods235_mods.py <folder>
# On with all of them in this order, UEF against Cybran: the lists must hold 6 kinds, 12 entries (good1 1 kind, half 2, odd 1, good2 2);
# every broken file is named in the log with its mod, "many" with three lines and a count.
import os, sys
root = sys.argv[1]
def both(kind, uef, cybran): return "%s = { UEF = %s, Cybran = %s }" % (kind, uef, cybran)
def unit_list(*kinds): return "UnitList = { " + ", ".join(kinds) + " }\n"
scout = both('T1LandScout', "{'UEL0101', 100}", "{'URL0101', 100}")
MODS = [
    ('good1', {'a': unit_list(scout)}),
    ('syntax', {'a': "UnitList = { T1LandScout = { UEF = {'UEL0101' 100 }\n"}),
    ('empty', {'a': ""}),
    ('text', {'a': "UnitList = 'hello'\n"}),
    ('throws', {'a': "error('no')\n"}),
    ('excl', {'a': "UnitList = {}\n", '../../excludes': "a = 5\nb = { combo = 'x', key = 'y' }\nc = { mod = 'rv-good2', values = 7 }\nd = { mod = 'rv-good2', values = { 3 } }\n"}),
    # one broken file, then one with bad entries among good ones: the good ones count
    ('half', {'a': "UnitList = {\n", 'b': unit_list("T1LandArtillery = 5", both('T1LandAA', "'UEL0104'", "true"), both('T1Bomber', "{ {}, 100 }", "{ true, 100 }"),
        both('T1Gunship', "{}", "{ 7 }"), both('T2LandDFTank', "{'UEL0202', 50}", "{'URL0202', 50}"), both('T1AirFighter', "{'UEA0102', 50}", "{'URA0102', 50}"))}),
    ('many', {'a': "UnitList = {}\nfor i = 1, 200000 do UnitList['K' .. i] = { UEF = {'UEL9' .. i, 100}, Cybran = {'URL9' .. i, 100} } end\n"}),
    ('odd', {'a': unit_list(both('T1AirScout', "{'UEA0101', {}}", "{'URA0101', true}"))}),
    ('good2', {'a': unit_list(both('T1LandDFTank', "{'UEL0106', 100}", "{'URL0106', 100}"), both('T1BuildEngineer', "{'UEL0105', 50}", "{'URL0105', 50}"))}),
]
for name, files in MODS:
    os.makedirs(f'{root}/{name}/lua/CustomUnits', exist_ok=True)
    with open(f'{root}/{name}/mod_info.lua', 'w', newline='\n') as f:
        f.write(f'name = "{name}"\nversion = 1\nauthor = "test"\ncopyright = ""\ndescription = "test"\nuid = "rv-{name}"\nexclusive = false\nui_only = false\nselectable = true\n')
    for file, text in files.items():
        with open(f'{root}/{name}/lua/CustomUnits/{file}.lua', 'w', newline='\n') as f: f.write(text)
print(','.join(name for name, _ in MODS))
