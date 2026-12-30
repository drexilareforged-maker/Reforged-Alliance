"""rewerr281.py: records a short battle whose scripts end in errors, then jumps back in its replay twice (TODO 281).

    py -3.12 ui/tests/rewerr281.py --exe <moho64ui.exe> --game <the original game's folder> --out <a new folder>
                                   [--kind short|long|uifile|none] [--test rewerr281|rewind] [--replay <file: no battle is recorded>]

--kind: how long the error texts are; uifile: no errors, the battle reads files of the interface (rewerr281_sim.lua); none: no errors (then --test rewind, the plain jump back).
Two programs one after the other (about 20 s each), each on a scratch profile in --out, never the player's own.
The proof is both the test's lines and the program's exit code: before the repair every check passed and the program
aborted when it closed. The game's folder is only read. The last line is "PASS" or "FAIL ..."; the exit code says the same.
"""
import argparse, os, re, shutil, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
TREE = os.path.dirname(os.path.dirname(HERE))
END = 4800


def read(p): return open(p, encoding='utf-8', errors='replace').read() if os.path.exists(p) else ''
def write(p, s): open(p, 'w', encoding='utf-8', newline='').write(s)
def win(p): return os.path.abspath(p)


def start(a, name, fixes, more, script, after=()):
    """one program run on a scratch profile: (exit code, its log)"""
    d = os.path.join(a.out, name)
    if os.path.exists(d): sys.exit(d + ' is there already: --out must be a new folder')
    for sub in ('PERSONAL', 'LOCAL_APPDATA', 'APPDATA', 'reports', 'shaders'): os.makedirs(os.path.join(d, sub))
    write(d + '/Game.prefs', 'profile = { current = 1, profiles = { { Name = "Tester", options = { remaster_crash_reports = 0, remaster_first_start_check = 1 } } } }\nversion = { major = 1 }\n')
    mounts = [(a.game + '/gamedata/*.scd', '/')] + [(f'{a.game}/{x}', '/' + x) for x in ('movies', 'sounds', 'maps', 'fonts')]
    write(d + '/init.lua', 'path = {}\n' + ''.join(f"table.insert(path, {{ dir = [[{m}]], mountpoint = '{at}' }})\n" for m, at in mounts) + "hook = { '/schook' }\nprotocols = { 'http', 'https', 'mailto' }\n")
    args = [win(a.exe), '--init', win(d + '/init.lua'), '--prefs', win(d + '/Game.prefs'), '--import-prefs', 'none']
    for f in ('PERSONAL', 'LOCAL_APPDATA', 'APPDATA'): args += ['--folder', f'{f}={win(os.path.join(d, f))}' + os.sep]
    args += more + ['--no-world', '--no-sound', '--frames', '2000000000', '--own', win(TREE + '/ui/data'), '--shader-cache', win(d + '/shaders'), '--game-lua', win(script), '--log', win(d + '/game.log')]
    if after: args += ['--', *after]
    env = {k: v for k, v in os.environ.items() if not k.startswith('MOHO64') or k.startswith('MOHO64UI_SP')}  # (the save points' own test switches pass)
    env.update(MOHO64_FIXES_DIR=win(fixes), MOHO64UI_REPORT_FOLDER=win(d + '/reports'), MOHO64UI_HIDDEN_WINDOW='1')
    with open(d + '/out.txt', 'wb') as out, open(d + '/err.txt', 'wb') as err:
        p = subprocess.Popen(args, cwd=os.path.dirname(win(a.exe)), stdout=out, stderr=err, env=env)
        try: code = p.wait(a.timeout)
        except subprocess.TimeoutExpired:
            p.kill()
            code = 'none: stopped after %d s' % a.timeout
    return code, read(d + '/game.log'), read(d + '/err.txt')


def record(a):
    fixes = a.out + '/fixes'
    shutil.copytree(TREE + '/data/fixes-stock', fixes)
    if a.kind != 'none':
        target = fixes + '/hook/lua/simInit.lua'
        os.makedirs(os.path.dirname(target), exist_ok=True)
        with open(target, 'a', encoding='utf-8', newline='') as f: f.write(f'\nlocal REWERR = "{a.kind}"\n' + read(HERE + '/rewerr281_sim.lua'))
    options = dict(AllowObservers='true', AutoTeams='none', CheatsEnabled='false', CivilianAlliance='enemy', FogOfWar='explored', GameSpeed='normal', NoRushOption='Off', PrebuiltUnits='Off',
                   RemasterSimOrder='parallel', ScenarioFile='/maps/SCMP_009/SCMP_009_scenario.lua', TeamLock='locked', TeamSpawn='fixed', Timeouts='3', UnitCap='1000', Victory='demoralization', ReforgedMode='reforged')
    players = ''
    for i, ai in enumerate(('', 'adaptive', 'adaptive'), 1):  # (a human army that stands still, and two computer players)
        players += (f"    [{i}] = {{ AIPersonality = '{ai}', ArmyColor = {i}, Civilian = false, Faction = {i}, Human = {'false' if ai else 'true'}, OwnerID = '{'' if ai else 1}', PlayerColor = {i}, "
                    f"PlayerName = 'Army {i}', Ready = true, StartSpot = {i}, Team = {i + 1} }},\n")
    write(a.out + '/session.lua', 'GameConfig = {\n  GameMods = {},\n  GameOptions = {\n' + ''.join(f"    {k} = '{v}',\n" for k, v in options.items()) + '  },\n  Observers = {},\n  PlayerOptions = {\n' + players + '  },\n}\n')
    write(a.out + '/end.lua', f"ForkThread(function() while GameTick() < {END} do WaitFrames(5) end LOG('TEST end at tick ' .. GameTick()) WaitFrames(2) ExitApplication() end)\n")
    code, log, err = start(a, 'battle', fixes, ['--stage', 'setup', '--session', win(a.out + '/session.lua'), '--seed', '777', '--fast-forward', str(END)], a.out + '/end.lua')
    replays = [os.path.join(r, f) for r, _, fs in os.walk(a.out + '/battle') for f in fs if f == 'LastGame.SCFAReplay']
    errors = log.count('Error running lua script')
    print(f'the battle: exit {code}, {re.findall(r"TEST end at tick .*", log)}, script errors {errors}, replay {bool(replays)}', flush=True)
    if code != 0 or not replays or errors != (0 if a.kind in ('none', 'uifile') else 3): sys.exit('FAIL: the battle is not what the test needs')
    return replays[0]


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--exe', required=True); p.add_argument('--game', required=True); p.add_argument('--out', required=True)
    p.add_argument('--kind', default='short', choices=('short', 'long', 'uifile', 'none')); p.add_argument('--test', default='rewerr281', choices=('rewerr281', 'rewind'))
    p.add_argument('--replay'); p.add_argument('--timeout', type=int, default=600)
    a = p.parse_args()
    a.game = a.game.replace('\\', '/').rstrip('/')
    os.makedirs(a.out, exist_ok=True)
    replay = a.replay or record(a)
    fixes = a.out + '/fixes' if not a.replay else os.path.join(os.path.dirname(os.path.abspath(a.replay)).split(os.sep + 'battle' + os.sep)[0], 'fixes')
    script = f'{HERE}/{a.test}.lua'
    after = ['/replay', win(replay)] + (['/far', '4500', '/back', '3300'] if a.test == 'rewind' else [])
    code, log, err = start(a, 'jumps', fixes, ['--stage', 'frontend', '--lua', win(script)] + (['--lua-again'] if a.test == 'rewerr281' else []), script, after)
    for l in log.splitlines():
        if 'TEST FAIL' in l: print(l)
    ok, done, puts, errors = log.count('TEST ok '), re.findall(r'TEST done: (\d+) failed', log), log.count('the block put back as it was'), len(re.findall(r'Error running lua script: .*REWERR', log))
    # (the errors: three on the first way, two after the first jump back; a scan of the replay beside may add its own)
    bad = [w for w, b in (('the exit code', code != 0), ('the checks', done != ['0']), ('a jump back did not begin from a save point', puts != (2 if a.test == 'rewerr281' else 1)),
                          ('script errors missing', a.kind in ('short', 'long') and a.test == 'rewerr281' and errors < 5),
                          ('the interface file is not said once', a.kind == 'uifile' and log.count('the battle reads an interface file: /lua/usermusic.lua') != 1)) if b]
    print(f'the jumps: exit {code}, {ok} checks ok, done {done}, jumps from a save point {puts}, script errors {errors}')
    if err.strip(): print('stderr: ' + err.strip()[:400])
    print('FAIL: ' + ', '.join(bad) if bad else 'PASS')
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
