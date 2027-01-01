-- Reforged AI: our own skirmish AI (SupCom 64 step 7, 2026-11-30; requested: an AI of our own, the Reforged AI).
-- Written from nothing for this project: no line of it comes from the game's AI, FAF's, M28AI or FA Remastered's.
--
-- It runs in the simulation, the same on every player's PC and in every replay: nothing here reads a clock, the
-- interface, or the order of a table keyed by objects; every list it goes through is an array or is sorted first.
-- It asks only the engine (the brain's, the units' and the global functions), so it plays on the original game's
-- scripts and on FAF's alike. A small piece per kind of scripts hands it an army (Start).
--
-- Five levels (Novice, Apprentice, Intermediate, Advanced and Extreme, as requested), chosen by the lobby's
-- AI key: reforged_novice, reforged_apprentice, reforged (intermediate), reforged_advanced, reforged_extreme. A level
-- is how often it thinks, how far it builds up and what it builds. Novice to Advanced play fair: nothing a player
-- isn't given, and they know only what their army has seen (the engine gives a brain the enemy units it has intel of).
-- Extreme plays as Advanced, a little quicker, with a quarter more income on top (`bonus`), as the original game's own
-- cheating AIs (AIx) get theirs: on the AIs' ladder (2026-11-30) no fair setting beat Advanced from both sides of a map.
--
-- What it does, each step:
--   Census     counts what the army has and what it earns.
--   Engineers  every idle engineer and the commander get one job: power when it runs short, the nearest free mass
--              point, another factory when the income carries it, defences and radar at home (shields, and up to
--              four experimentals at once with free engineers helping, from Advanced on), else help a factory.
--   Factories  every idle factory builds: scouts and engineers as needed, then the army (tanks, artillery and
--              anti-air on land; fighters and bombers or gunships in the air), the best tech it can.
--   Upgrades   mass extractors and factories go up a tier when the economy has room, as far as the level goes.
--   Army       new units gather at home and defend it; a wave leaves when it is big enough and fights its way from the
--              nearest known enemy building to the next. From Advanced on: once what is in the field is twice the
--              enemy's known army, every wave goes for its commander; bombers raid the least defended economy; the
--              commander steps out of a fight it is losing. Scouts fly over the enemy's side; fighters guard the base.
--
-- Also in it now (2026-12-09): reclaim (rocks, trees and wrecks, field crews), the navy (the lower levels' yards and
-- waves; the top levels' yard and submarines), tactical missile defence and the missile volley, shields and land
-- experimentals. The top levels' economy is eco/ and their land army command.lua. Not in it yet: transports, nukes and
-- strategic missile defence, mass fabricators, air and naval experimentals.

local Version = 3

local kBaseRadius = 70         -- the commander builds within this of the start
local kDefendRadius = 95       -- enemies this near the start call the army home

-- The levels. step: ticks between two thoughts (ten a second); armyEvery / upgradeEvery: in steps. engineerRate: the
-- engineers kept per mass a second of income (engineerCap at most); landPerMass / airPerMass: one more factory per
-- this much income (the caps after); maxTech / mexTech: the highest tier of factories / extractors; t2At / t3At: the
-- income at which factories go up; defences: point defences and anti-air at home, at most each; mexRange: how far
-- from home extractors are built (nil: anywhere on its side); firstWave: the tick before which no attack leaves;
-- wave / waveGrow / waveMax: the units a wave leaves with; scouts: air scouts kept flying; smart: Advanced's ways (the
-- kill, raids, shields, experimentals, the commander's care; attackRatio: the strength raids want against the
-- anti-air at a target); bonus: income given on top, a share of what it earns (Extreme only).
local Levels = {
    novice = {
        name = 'Novice', step = 60, armyEvery = 1, upgradeEvery = 3, earlyEngineers = 3,
        engineerRate = 0.12, engineerCap = 6, landPerMass = 8, landCap = 3, airPerMass = 0, airCap = 0,
        maxTech = 1, mexTech = 1, t2At = 999, t3At = 999, defences = 0,
        mexRange = 160, firstWave = 6000, wave = 12, waveGrow = 4, waveMax = 30, airWave = 6, scouts = 0,
        -- (2026-12-06, the AI matrix: the lower levels never reclaimed, 0 s by 10:00 in all 36 games. lightReclaim: the
        -- reach within which an engineer reclaims rocks and trees when the mass is short, see Job)
        lightReclaim = 60,
        -- (2026-12-06, the AI matrix: no level built ships; on a water map the classic AIs' navies shelled our bases.
        -- navalCap: naval factories at most, from navalAt (ticks), with navalUnits ships at most, sent in waves of
        -- navalWave; PlainNavalBuild, PlainNavalOrder, Army)
        navalCap = 1, navalAt = 6000, navalUnits = 6, navalWave = 3,
    },
    apprentice = {
        name = 'Apprentice', step = 40, armyEvery = 1, upgradeEvery = 4, earlyEngineers = 4,
        engineerRate = 0.18, engineerCap = 12, landPerMass = 6, landCap = 6, airPerMass = 14, airCap = 1,
        maxTech = 2, mexTech = 2, t2At = 14, t3At = 999, defences = 2,
        mexRange = 320, firstWave = 4200, wave = 10, waveGrow = 3, waveMax = 40, airWave = 5, scouts = 1,
        lightReclaim = 90,
        navalCap = 1, navalAt = 4200, navalUnits = 10, navalWave = 4,
    },
    intermediate = {
        name = 'Intermediate', step = 20, armyEvery = 2, upgradeEvery = 5, earlyEngineers = 5,
        engineerRate = 0.25, engineerCap = 24, landPerMass = 4, landCap = 12, airPerMass = 8, airCap = 5,
        maxTech = 3, mexTech = 3, t2At = 10, t3At = 30, defences = 6,
        firstWave = 0, wave = 6, waveGrow = 3, waveMax = 60, airWave = 4, scouts = 1,
        lightReclaim = 120,
        navalCap = 2, navalAt = 3000, navalUnits = 16, navalWave = 5,
    },
    -- (v3, 2026-12-01: Advanced and Extreme play the economy as the strongest AIs do, measured against M28 on Seton's
    -- Clutch: many engineers, most of them reclaiming the map's rocks and trees (M28 had reclaimed 5,000 mass by ten
    -- minutes to our 100, with 109 engineers to our 26), extractors upgraded early with engineers helping, factories
    -- held to what the income feeds, and the stored mass spent when it piles up. `reclaim`: those ways on.)
    advanced = {
        name = 'Advanced', step = 12, armyEvery = 1, upgradeEvery = 2, earlyEngineers = 12,
        engineerRate = 0.8, engineerCap = 120, landPerMass = 6, landCap = 20, airPerMass = 30, airCap = 1, airAt = 1800,
        maxTech = 3, mexTech = 3, t2At = 10, t3At = 40, t3MexAt = 70, mexUpAt = 3600, defences = 12, shields = true, experimentals = true,
        firstWave = 0, wave = 6, waveGrow = 3, waveMax = 60, airWave = 5, scouts = 3, landScout = true,
        smart = true, attackRatio = 1.3, reclaim = true, radarAt = 1500, hold = true,
        -- (the plan, 2026-12-01 evening: M28's engineer count; the T1 engineers in crews on whole fields of
        -- reclaim and a few on the big rocks (`fields`); the commander forward after three factories against the
        -- engineers and extractors it can reach, never its base (`hunt`); bombers following the scouts over the
        -- enemy's side, both kept off its main base, else over the richest fields there (`strike`))
        fields = true, hunt = true, huntAt = 2400, huntReach = 220, strike = true, strikeAt = 2700, strikeSize = 3,
        -- (the core; requested: choices scored against a threat map, and orders for each unit on
        -- its own: the land army by command.lua, its jobs scored from the threat map and each unit given its own
        -- orders five times a second. The waves, the hold and the hunt are left out; their code stays for the others.
        -- scoredJobs: the engineers' extractor, field and rock weighed by mass a second of their time, ScoredJob)
        core = true, scoredJobs = true,
        -- (fortify, the defences before everything from seven minutes: tried 2026-12-01 against M28, no win, and the
        -- game against the Rush AI went from a win at 13:41 to even at twenty minutes: off; the code stays)
        fortify = false,
        -- (raiders: tried 2026-12-01, eight groups of four lost for 2,800 mass killed: off; the code stays)
        raid = false, raidAt = 2400, raidSize = 4, raidPerMass = 40, raidFlee = 1.2,
    },
    extreme = {
        name = 'Extreme', step = 8, armyEvery = 1, upgradeEvery = 2, earlyEngineers = 12,
        engineerRate = 0.8, engineerCap = 120, landPerMass = 6, landCap = 20, airPerMass = 30, airCap = 1, airAt = 1800,
        maxTech = 3, mexTech = 3, t2At = 10, t3At = 40, t3MexAt = 70, mexUpAt = 3600, defences = 12, shields = true, experimentals = true,
        firstWave = 0, wave = 6, waveGrow = 3, waveMax = 60, airWave = 5, scouts = 3, landScout = true,
        smart = true, attackRatio = 1.2, bonus = 0.25, reclaim = true, radarAt = 1500, hold = true, fortify = false,
        fields = true, hunt = true, huntAt = 2400, huntReach = 220, strike = true, strikeAt = 2700, strikeSize = 3,
        core = true, scoredJobs = true,
        raid = false, raidAt = 2400, raidSize = 4, raidPerMass = 40, raidFlee = 1.2,
    },
}

-- (the automatic tuning's best for the core's levels, run core-20261201 of 2026-12-01/02: 93 tries of four games
-- against M28 on seeds 777 and 4242, 35.60 to the defaults' 31.11; on the held-out seeds 1 to 3 from both starts
-- 29.05 to 25.89, better in 4 of 6 games, still no win. A land factory per 7.1 of income, not 6; extractors upgraded
-- with a little less to spare; the rest small. Its "no air factory" (airCap 0) is left out: on the original scripts,
-- what ships, Advanced without one did not beat the Rush AI in 40 minutes (seed 777), with one it won at 14:44 (the
-- old values: 15:45). A test game's ReforgedTuning still goes on top)
local Tuned = { landPerMass = 7.1277, mexEdge = 0.9361, upgradeSeconds = 38, fieldMassPerEngineer = 78,
    steep = 3.0634, risk = 0.3072, travel = 417 }
for _, name in { 'advanced', 'extreme' } do
    for k, v in Tuned do Levels[name][k] = v end
end
-- (round 1 against M28, 2026-12-02, plan step 1a: an extractor weighed over ten minutes of its flow, not
-- four; at 240 an extractor 300 away scored 0.6 to a field's 1.6, and the engineers dug while the points stood free)
for _, name in { 'advanced', 'extreme' } do Levels[name].horizon = 600 end
-- (round 2: the army's command v2, one body and fights chosen by the battle predictor: command.lua ThinkV2)
-- (the arena, twelve matchups against attack-move: the body meeting them, no unit orders, 1.1 times attack-move's
-- exchange on average; focus fire hurt T2 tanks against faster Aurora, kiting hurt T2 against T2, standing still
-- hurt whenever outranged: v2micro off, v2stand off)
for _, name in { 'advanced', 'extreme' } do
    Levels[name].commandV2 = true
    Levels[name].v2micro = false
    -- (round 3: v3, the predictor that counts what reaches us, hold foretold, the assault, the shelled reflex, the snipe:
    -- tried on seed 777 from both starts and with each part off in turn; every variant lost sooner than v2 (v2 24:07 and
    -- 30:54; v3 16:42 and 27:48; without the snipe 22:04 and 27:32): off, the code kept)
    Levels[name].commandV3 = false
    -- (round 3's eyes, the pickets, the radar by the hold point and the air scouts over their groups: six games each
    -- way, mean defeat 23:34 with them and 25:28 without (round 2's build 25:34), within the noise: off, the code kept)
    Levels[name].v3eyes = false
    -- (round 4, "Spearhead", the bundle: the commander fights (commander.lua), tier 2 on a clock, their
    -- commander the objective; the AA by their armed aircraft, armed transports counted)
    -- (panel A, paired with the build before it: better in 3 of 10 by defeat time and 5 of 10 by the exchange at 15:00,
    -- the army's mass at 15:00 a third of before; our commander killed in every game, five times by their tactical
    -- missile launchers. By the plan's rule: off, the code kept)
    Levels[name].spearhead = false
    -- (round 4, the verdict: the keep. Seven of ten games ended by a snipe of our commander, the army
    -- standing: commander.lua KeepStep, KeepBuilds below, and their missile launchers the army's first target)
    Levels[name].keep = true
    -- (and the volley at their commander, step 2: tried on seed 777 from both starts, it never fired: their commander
    -- stood 254 to 321 from our start, unseen, under one to three shields and later three missile defences; the six
    -- launchers' mass only made the games shorter (23:52 and 25:28 to the keep's 25:41 and 27:28): off, the code kept)
    Levels[name].volley = false
    -- (round 5, the bet after the keep: the economy race behind it. At 21:00 M28 had 56 of 60 extractors at
    -- tier 2 and about +516; we had about 45, at most 11 at tier 2, and +83 to +120)
    -- (panel A, paired with the keep: later in 0 of 10 pairs (19:35 to 26:01 against 25:27 to 27:54); the exchange better
    -- in 8 of 10 but the army's mass at 15:00 a third of the keep's, income at 21:00 no higher (0.10 to 0.30 of M28's)
    -- and fewer tier-2 extractors (2 to 8): off, the code kept)
    Levels[name].econ = false
    -- (2026-12-03: the blueprint, goals/ai-blueprint.md: the plan from here; scouts and raids on with it)
    Levels[name].blueprint = true
    Levels[name].v3eyes = true
    Levels[name].raid = true
    -- (bp6, the blueprint's "energy is calculated to support it all": engineers near home spend what the reclaim brings)
    Levels[name].bpSpend = true
    -- (bp7, the blueprint's strong points and its counter to the tier-2 missile push: missile defences, a shield and
    -- tier-2 guns where the army holds, then a missile defence at the outer posts)
    Levels[name].bpStrong = true
    -- (bp8, the blueprint's "energy is calculated to support it all": the factories by the energy that runs them, the
    -- piling mass into power first, more generators under way while the mass is there)
    Levels[name].bpEnergy = true
    -- (bp8, the blueprint's "the extractors are upgraded whenever we can": a 35% share of the budget for the upgrades
    -- (20%), and up to 90 s of income under way in them (40): "upgrades: its share" was refused 74 times in a minute
    -- with the energy store at 100%)
    -- (one game, seed 777 start 1, with this and "power first" below: factories 6 at 9:00 and 10 at 13:00 (bp7 9 and
    -- 16), the land army 15 at 13:00 (67), lost at 23:02 (29:52): off for bp8's panel, to be tried alone)
    Levels[name].bpUp = false
    -- (bp8, power first for the piling mass: off with bpUp, the same game)
    Levels[name].bpPowerFirst = false
    -- (bp10, the army shelled: a charge at their artillery, or back out of reach; command.lua ThinkV2)
    Levels[name].bpShelled = true
    -- (bp10, their commander shot by every unit of ours near it; command.lua, Spearhead's rule)
    Levels[name].bpKill = true
    -- (bp11, the blueprint's "copy M28" on tier 2: the land factories up on M28's clock, ten land factories at most from
    -- 8:00, and a third of a tier-2 factory's units artillery (its missile launchers))
    Levels[name].bpT2 = false
    -- (bp12, "join them" on the army's make-up: M28's 13:00 mix by count, its land scouts in the army; command.lua's
    -- Army takes the scouts and mobile shields in)
    Levels[name].bpMix = false
    -- (bp13, the blueprint's "a great many tier-1 engineers" in the first ten minutes: the engineers on M28's pace, more
    -- of them to the extractors while free points wait, and the posts "when viable")
    Levels[name].bpEco = false
    -- (bp14, the snipe holds: the units sent at their commander keep at it for 3 s, Fight's own targets left alone;
    -- command.lua)
    Levels[name].bpSnipe = true
    -- (bp15, the blueprint's "the extractors are upgraded whenever we can" and "energy is calculated to support it all",
    -- from 12:00: the upgrades' share 45%, one more under way per 15 of income, the power to 18 times the mass income,
    -- four big generators under way)
    Levels[name].bpLate = false
    -- (bp16, the strong points anchored: topped up where one stands within 80 of the hold point, three at most)
    Levels[name].bpAnchor = false
    -- (bp17, the dive: in a fight, the units their artillery outranges run at it past the screen; command.lua MicroV2)
    Levels[name].bpDive = false
    -- (bp18, the shore: tier-2 guns on the shore facing their ships near home)
    Levels[name].bpShore = false
    -- (bp19, the navy, by request: some tier-one engineers sent out to build naval bases: a naval factory on the
    -- water nearest home from 6:00, submarines, and their ships near home hunted where nothing of theirs can hit a
    -- submarine. Their frigate (uas0103) and anti-air boat (uas0102) have no weapon that reaches one)
    -- (bp22's panel: naval factories ordered 8 to 54 times a game and lost 3 to 10 times, mostly to their air; 6 to 33
    -- submarines a game. Off until it has anti-air by the naval factory; the code stays)
    Levels[name].bpNavy = true
    -- (bp20, the army first, by design: the many tier-one engineers reclaim while the army is built in
    -- numbers, the strong points no longer a rule. Seed 777, start 1, at 11:00: of 61,001 mass ordered the army had
    -- 6%, strong points and posts 31%; owned at 10:59 our army 2,934 to M28's 9,504 on incomes of +122 to +188. The
    -- strong points and posts held to 8% of the spend, the factories' share 20%, one land factory per 6 of income)
    Levels[name].bpArmy = true
    -- (bp21, by request: tier-one reclaimers spread out, not sent in groups, which is far more
    -- effective: one engineer to a reclaim field (two on one of 1,500 mass or more), one to a big rock, and a field
    -- with crews round it weighs less)
    Levels[name].bpSpread = true
    -- (bp21, by request: the engineers' factory need not make tier-one engineers forever: the engineers' factory makes
    -- them while there is work for one more (a free extractor point or an uncrewed field on our side, and no engineer
    -- waiting in the last 30 s), thirty at least and to 5:00 whatever; then the army, and it may go up a tier)
    Levels[name].bpEngStop = true
    -- (bp22, a firm design rule, many tier-one engineers with many of them reclaiming: the reclaimers reclaim. In bp14's games
    -- (seeds 777 and 4242, start 1) 0 of 18 field engineers reclaimed at 5:00 and 0 to 3 of 34 at 6:00, 12 to 16 of them
    -- on power: the piling-mass rule (bp6) pulled every reclaimer within 200 of home onto generators while the energy
    -- ran short. The reclaimers now leave the base's builds to the base crew (one per six engineers, three to twelve),
    -- and take a factory or a hand on one only when the store is over 85%, where the mass would be lost)
    Levels[name].bpReclaimers = true
    -- (bp23, the extractors: bp22's panel, at 6:59 our half held 36 to 38 free points (ours 16 to 17), M28 28 on its
    -- half; at 6:00 its 28 extractors to our 14, its income 67 to 84 to our 28 to 29, though we had reclaimed more
    -- (2,682 to 1,634). While ten or more points are free on our side, 5 in 10 new engineers to the extractors (3) and
    -- 4 to reclaim; the builders stay builders while more than three are free (one refusal made one a reclaimer for
    -- good); a reclaimer takes a free point within 50; the engineer count from 4:00, 24 and 6 a minute more; a base crew
    -- of one per five engineers, four to twelve, and the reclaimers within 80 on power under 30% of store)
    -- (bp23's panel, ten games: extractors no more (14 at 6:00, 36 at 10:00 as before), reclaim to a third (1,017 at
    -- 6:00 to bp22's 2,682), the engineers moved off reclaim went to power: the role split, the curve from 4:00, the
    -- bigger base crew and the reclaimers on power at 30% are taken out again. Kept: the builders stay builders while
    -- more than three points are free; new: an extractor builder queues up to three more free points within 40)
    Levels[name].bpExpand = true
    -- (bp24, power hands by the shortfall: at 6:00 the rule allowed two or three generators under way (hands by the
    -- shortfall over 250, or the income over 8), our energy +290 to M28's +785 with 62% of the mass in store. One
    -- small generator under way per 40 of shortfall, twelve at most)
    Levels[name].bpPowerHands = true
    -- (bp25, the power ahead: bp24's panel, seed 777, start 1: the target 485 at about 4:00 with +400, then five
    -- factories under way came in and it rose to 685 and 855 with the energy at +300 and +520; M28 +785 at 6:00. The
    -- rule's factories counted from the moment they are begun or ordered, and the target a fifth over the rule)
    Levels[name].bpPowerAhead = true
    -- (bp26, by request: no more taking away naval, air or land play; M28's play matched as
    -- measured, then bettered. M28's opening, read off its game (the spy's builds line, seed 777, start 2):
    -- a land factory at 0:05, the three extractors at its start by 0:49, engineers from the factory every 15 s; the
    -- commander to the hydrocarbon point 64 away at 1:14, generators round it and an air factory there by 2:30; a second
    -- land factory at 2:54, a second air factory at 3:55; extractors 113 to 228 out from 3:00. Ours spent the first 2:30
    -- on generators at home. The commander's opening now in M28's order (the push after the three factories stays)
    -- (off after four single games, seeds 777 and 4242, start 1: reclaimed 130 by 4:59 to the blueprint opening's
    -- 1,279, the mass store at 99 to 100% at 6:59, 2 to 3 factories to 7:00: without the commander's generators the
    -- energy ran short and the reclaimers went to power. M28's opening suits M28, which reclaims little early; the code
    -- stays, the hydrocarbon by the first engineer among it)
    Levels[name].bpM28Open = false
    -- (bp26: M28's forward land factories, at 181 from its start at 4:10, 490 (on our half) at 4:58 and 216 at 5:23,
    -- making scouts, light bots and tanks where the fighting is. From 4:00 an engineer builds a land factory by our
    -- commander's front, two at most out there)
    Levels[name].bpForward = true
    -- (bp27, the navy made to work, M28's way and better: bp22's panel lost 3 to 10 naval factories a game, mostly to
    -- their gunships, interceptors and torpedo bombers, one to a lone frigate while 65% built. M28 builds its naval
    -- factory at 5:11 and a submarine at 6:03, frigates and anti-air boats with its submarines. So: the naval factory
    -- from 5:00; two anti-air turrets on the land beside it; a frigate (anti-air, and its gun on the shore) for every
    -- three submarines; the navy by its own yard when it has no target, as before)
    Levels[name].bpNavyAA = true
    -- (round 6, the plan, step 1: the energy opening. The first engineer builds the hydrocarbon at about 1:15 (M28's
    -- 1:14) while the commander keeps his generators (the copy that dropped them failed); later generators touch the
    -- factories (the adjacency bonus); the power target at least 15% over the energy asked. Step 0, seed 777: energy
    -- +300 of 296 asked at 4 to 8 min, 21 s stalled by 8:00; at 6:00 our +375 to M28's +785)
    -- (step 1's panel against r6base: energy at 6:00 better in 5 of 10 (median +350 to +380, the aim +700), reclaimed by
    -- 5:00 worse in 9 of 10 (2,583 to 1,528: the first engineer walking to the hydrocarbon), extractors at 6:00 14 to 11;
    -- energy stalls before 8:00 0 s in both medians. Under the keep rule (8 of 10): off, the code kept)
    Levels[name].r6Energy = false
    -- (round 6, the plan, step 2: expansion factories and the extractor rate. M28: 2 to 3 land factories 173 to 240
    -- out by 4:05 to 5:45 and 1 to 2 on the flanks from 5:00, extractors round each. Step 0: our extractor orders
    -- about 4 to 5 a minute, the builders walking most of the time. Three expansion factories by 5:30 at the largest
    -- clusters of points on our half, the flanks first, five by 8:00; each makes 2 engineers, 2 scouts and 4 guards
    -- first; each extractor builder owns a cluster and chains its points; engineers bought against the work: while the
    -- free points on our side are over two per extractor builder, new engineers build extractors)
    -- (step 2's panel against r6base: extractors at 8:00 better in 9 of 10 (25 to 29), but army at 10:00 better in 1 of 10
    -- (3,921 to 3,320), energy at 6:00 1 of 10, reclaimed at 12:00 3 of 10, defeat 5 of 10; army at 14:00 ahead in 7 of
    -- 10. the review: off, the code kept; step 2b (sites cut down) comes later)
    Levels[name].r6Expand = false
    -- (round 6, review 1, step A: the extractor jobs, at no mass. Step 0: 1 to 11 extractor jobs walking and 0 to
    -- 3 building at a time, the jobs 18 to 140 s old, orders about 4 to 5 a minute; refusals "danger" and "taken". Each
    -- step the free extractor builders are paired with the free points by the shortest distance (ties by id); a walking
    -- job is handed to a free builder under half its distance; danger counts armed units only (no scouts, nothing
    -- unarmed), and what caused each refusal is logged; a refused point is tried again after 30 s)
    Levels[name].r6Jobs = true
    -- (round 6, review 2, step E: the first six minutes. We add about 6 extractors a minute from 6:00 to 10:00,
    -- near M28's rate, but stand 14 to its 28 to 33 at 6:00; M28 has 10 engineers by 3:00 and 27 by 5:00. Three
    -- variants, tuned in single games stopped at 8:00 (the opening does not depend on M28), then one panel on the pick:
    --   r6OpenSplit  engineers 5 to 12 build extractors (the first four still reclaim, the set opening), the normal
    --                split from 5:00 or once no free point is left within 150 of home
    --   r6OpenEng    engineers earlier: every land factory makes them while fewer than 10 by 3:00, 24 by 5:00 stand
    --   r6OpenNoFort no fortify role, no posts and no bombers before 6:00)
    Levels[name].r6OpenSplit = false
    Levels[name].r6OpenEng = false
    -- (step E's two rounds of stopped games: no variant reached 20 extractors at 6:00; the outbound builders (v34) gave
    -- 19 and 13 at 6:00 and 36 and 28 at 8:00 (base 13 / 11 and 21 / 16) but reclaimed 1,644 and 636 by 8:00 (base
    -- 3,309 / 3,593): with no base crew before engineer 11 the reclaimers near home went to power. By the fallback,
    -- variant 3 alone is banked (on: a ten-game panel, kept on mass at 12:00))
    -- (the panel r6sE3b against r6sA: mass at 12:00 better in 5 of 10, defeat later in 3 of 10 (29.1 to 27.2): off)
    Levels[name].r6OpenNoFort = false
    -- (round 6 step E, round 2, review 3: outbound extractor builders. At 3:00 we had 0 to 2 extractor builders
    -- (engineers 5 to 8 went to the base crew) and extractors follow their builders by about 2 minutes; M28 sends its
    -- builders 113 to 228 out from 3:00. r6Outbound picks the variant (nil: off):
    --   'v34'   engineers 5 to 10 go out from the factory, each to its own cluster of points on our half (nearest first,
    --           one builder a cluster, out to about 230), build every point there and take the next unowned cluster
    --           outward, never walking home; the base crew from engineer 11; from engineer 11 to 5:00 every second one
    --           a builder too, ten builders at most
    --   'v34b'  the same, the base crew keeping engineers 5 and 6, the builders 7 to 12
    --   'v34p2' 'v34' with 24 engineers by 5:00 (r6OpenEng), from engineer 11 to 5:00 every one a builder, 16 at most
    -- (review 4) numbered as each engineer first takes a job, from the factory, not at 2:30:
    --   'v35'   engineers 1 to 4 reclaim (the design rule); 5, 7, 9 and 11 out at once; 6, 8 and 10 the base crew as they
    --           come; from 12 to 5:00 every second one out, ten at most; the power target 20 a builder (10 an engineer)
    --   'v35b'  'v35' with 30 a builder
    --   'v35x'  (information only, it bends the first four) 2, 4, 7, 9 and 11 out, 1, 3, 5 and 6 reclaiming,
    --           8 and 10 the base crew)
    Levels[name].r6Outbound = nil
    -- (round 6, the plan, step B: reclaim by value. Our reclaimers bring about 1 mass a second each at 8 to 12 min,
    -- M28's about 2.5; M28 reclaims what we lose in the fights at 69 to 97 from our home. Fields within 60 of a fight
    -- ended in the last 2 minutes weigh double (fresh wrecks first); a reclaimer whose best field brings under 0.8 a
    -- second takes an extractor point while points are free; still one engineer a field)
    Levels[name].r6Reclaim = false
    -- (round 6, review 1, step C: the expansion sites cut down. Step 2's sites added five factories to the
    -- budget, took new engineers off reclaiming and built the factory before the points: army at 10:00 worse in 9 of 10.
    -- Now a site's factory takes one of the land factories the budget wants (not one more); the two flank sites first,
    -- the third at +60 mass and the fourth and later at +90; one extractor builder a site (from those the blueprint
    -- already makes, so the reclaimers stay as they were) builds 4 of the site's points and then the factory; the factory
    -- makes 1 engineer and 1 land scout, then the army for the body; no guards; the power counts it when ordered)
    Levels[name].r6Site2 = false
    -- (round 6, the side check: one log at 12:00 of every mass point on our half, whose it is and whether our
    -- engineer can reach it; logging only)
    Levels[name].r6PathLog = false
    -- (round 6, review 6, step D1: the upgrades. Step C showed every reachable point on our half taken by 10:00
    -- to 12:00 (47 of 54; the other 5 refused as "no path" by CanPathTo, which a walk test showed wrong), so the
    -- extractors' upgrades are the mass left to add. From 8:00, or once fewer than 10 reachable points are free:
    -- exactly one tier-2 extractor upgrade under way (two from +100 mass), nearest home first, with 3 base-crew
    -- engineers helping each; mass storage round each finished tier-2 extractor once four stand)
    Levels[name].r6Up = false
    -- (round 6, task R, plan item 5a (archive/ai-plans/round-6-review-8.md): the afford gate. The economy forecast (the
    -- engine's ReforgedFast.EcoForecast, the calculator's measured rules) in place of the store-ratio rules only: an
    -- upgrade begins only if the 90 s ahead with it shows no energy shortage and no build under way finishing over 5 s
    -- later (or mass would reach its cap without it); a reclaimer takes up power when the forecast shows the energy short
    -- within 60 s, not at 15% stored; a shortage ahead lets one more generator begin. Already short of energy, the old
    -- rules. Each gated upgrade's predicted and actual finish logged (R6PRED), and every decision (R6GATE))
    Levels[name].r6Gate = false
    Levels[name].r6GateLog = false
    -- (round 11, the plan, archive/ai-plans/round-11-plan.md, "Fight": two targeted answers, each its own flag, off.
    -- Round 10's free-damage log (seed 777, both starts, H0 and H1): their ships killed 17 to 32% of our losses, 85 to
    -- 87% free; their missiles (launchers, missile structures) 98 to 100% free. The R11 block before Army)
    --   r11Navy (N1)  submarines only until their first destroyer is seen; anti-air by each naval yard and fighters
    --                 patrolling it; a torpedo launcher where their ships were seen standing twice; our navy to the
    --                 nearest ship it can sail to; and the land army out of the reach of seen ships nothing of ours can
    --                 hit (command.lua, H1's rule for ships alone)
    --   r11Tmd (M1)   from the first missile of theirs seen, a missile defence by each cluster of 4+ of our structures
    --                 and at the commander's seat
    Levels[name].r11Navy = false
    Levels[name].r11Tmd = false
end

-- The development line (requested: every planned feature that is certain to be
-- part of the AI added now, so that it is fixed and improved along the
-- way). On by default for the core's levels: round 7's economy (m28eco, eco_e1c) with the calculator's opening
-- followed in the game (eco_plan, eco_plan10) and the board after it (eco_r12board), round 12's army and commander
-- (r12Army, r12Acu) and missile defence (r12Tml), round 13's defences (r13Def), and adjacency (adj): what the panel
-- r14base played (median 27:32 against M28), plus adjacency. Each new feature joins this list once it runs without
-- errors, and is fixed here. ui-40's AI (the playable build) is this list switched off:
-- tools/ai_ladder/dev_off.lua, with which a game is identical to ui-40's (the identity check).
-- (round 15 M, P2: r15Small joined 2026-12-04 night, no errors in 15 test games on both lines: the army at 1.2 times
-- the enemy army seen, the 2:00 land scout, and the small maps' rules; ai.lua R15M)
-- (round 15 E, P4: ecoLive joined 2026-12-05, no errors in its test games: the live economy calculator, eco/live.lua:
-- the class budgets with the units' floor, the forecast's "can this job be paid for now", extractor upgrades with
-- helpers, the factories' tier steps, energy ahead of the upgrades)
-- (2026-12-05, P1: planData, the calculator's plan to 10:00 with the wider reclaim reach, eco/plan_data10r.lua (UEF
-- 260, Aeon 280 from our start): reclaimed by 10:00 median 6.6k against 3.8k on the same snapshot, p1rx / p1rxb;
-- a test game's planData = 'plan_data10' plays the old plan)
-- (round 16 section 2, P4: r16Split joined 2026-12-05 on the design rule (features we keep go in now and are fixed there):
-- the army and defence sized to the threat, upgrades only on the safe set; eco/live.lua R16)
local DevLine = { m28eco = true, eco_e1c = true, eco_plan = true, eco_plan10 = true, eco_r12board = true, r12Army = true,
    r12Acu = true, r12Tml = true, r13Def = true, adj = true, r15Small = true, ecoLive = true,
    r15Spot = true, r15Siege = true, reclaim15 = true, planData = 'plan_data10r', r16Split = true }
for _, name in { 'advanced', 'extreme' } do
    for k, v in DevLine do Levels[name][k] = v end
end
-- (round 17: the smoothness shifts; in the development line, each one switch
-- away from what it was before)
--   r17Timing      command.lua's loop at its designed clock: micro every 0.2 s, a thought every 0.4 s (it ran at 0.1 and 0.2)
--   r17Large       command.lua: a large war thinks less widely (R17L)
--   r17Quiet       command.lua: a thought every 0.8 s while no enemy that fights is near the body or home
--   r17NavalReach  the lower levels' ships' waves go for what a ship can reach (NavalTarget)
-- (TEST ONLY: a test game's global ReforgedR17Off, set in a scratch copy of the engine's script fixes, plays them all
-- off: the identity checks of the ports beside them)
local R17Shifts = { r17Timing = true, r17Large = true, r17Quiet = true }
if not rawget(_G, 'ReforgedR17Off') then
    for _, name in { 'advanced', 'extreme' } do
        for k, v in R17Shifts do Levels[name][k] = v end
    end
    for _, name in { 'novice', 'apprentice', 'intermediate' } do Levels[name].r17NavalReach = true end
end
-- [r17-2a] (round 17 step 2a; each one switch away from what it was before;
-- off with the others under ReforgedR17Off, and alone under the test global ReforgedR17aOff)
--   r17Picks   every level: a unit of a kind is picked by its role, not as the dearest of the highest tier (Choices):
--              the engineer is the cheapest full engineer of the tier (a field engineer builds no extractor, power or
--              factory: UEF's Sparky was its "T2 engineer", so it never built T2 power); the tank is the toughest for its
--              mass (health and its own shield), never a unit whose weapon is its own death (Cybran's Fire Beetle bomb
--              was its "T2 tank"); the striker a bomber before a gunship (the Jester stood in for the Zeus) and never a
--              guided missile (Aeon's Mercy); the experimental the cheapest (Cybran's Scathis is 299,700 mass); power is
--              no experimental (the Paragon), a submarine no missile submarine or diving destroyer, a mobile shield a
--              shield generator (not the Obsidian or Titan, whose shields are their own). The siege's raiders the
--              fastest tier-2 tank of the army's own faction (eco/siege.lua: Riptide, Wagner, Yenzyne)
--   r17Raid    Advanced, Extreme: a raid group picks its target again only every R17Raid.steps of its steps (Raiders), or
--              at once when its target is gone, it got there or it was hurt; the 1v1's slow beats were Raiders'
--              BestTarget calls, every group every step (archive/ai-plans/round-17-perf.md "Left over")
if not (rawget(_G, 'ReforgedR17Off') or rawget(_G, 'ReforgedR17aOff')) then
    for _, name in { 'novice', 'apprentice', 'intermediate', 'advanced', 'extreme' } do Levels[name].r17Picks = true end
    for _, name in { 'advanced', 'extreme' } do Levels[name].r17Raid = true end
end
-- [r17-2a] (step 2a, items 3 and 4: what was built and never switched on, on in the development line, Advanced and
-- Extreme; everything planned is switched on now, to be fixed and improved along the
-- way. Off with the rest of step 2a under ReforgedR17Off / ReforgedR17aOff, and alone under the test global
-- ReforgedR17a2Off. Each one's evidence that it acts is in archive/ai-plans/round-17-2a.md)
--   ecoPowerAway  eco/power.lua: generators at home on the side away from the attack
--   r16Chain      eco/expand.lua: on maps other than Seton's Clutch, a chain of the free points inside the army's cover
--   planSweep     eco/plan.lua: the commander reclaims what lies in its reach on its way to the plan's builds
--   eco_e2        eco/factories.lua, upgrades.lua, stall.lua: tech in place of width (the T1 factory cap per income from
--                 8:00, a quarter of the income for the extractor upgrades from 6:00, the first T2 land factory by 6:30)
--   eco_e3        eco/board.lua: the engineer cap by game time (45 to 6:00, 120 at 12:00)
--   r17EngCap     eco/factories.lua Hand, eco/board.lua EngineerCap: from 3:00 that cap (at most 150) holds for every
--                 rule that hands engineers, not only the board's wants (T2/T3 builders 12 over it): the reference line
--                 had handed 559 to the unit cap
--   r17Early      eco/live.lua MayStart, eco/factories.lua Decide: from 7:30 the live calculator's income floor for
--                 extractor and factory steps (35 / 30 a second) holds no more, and from 6:30 E2's first T2 land factory
--                 comes before the live calculator's say: a poor map's T1 income never reached the floor (SCMP_013);
--                 and (eco/stall.lua) that first T2 land factory going up pauses after the T1 land factories
--   bpAnchor      ai.lua StrongBuilds (the defence board's 'strong' jobs): a strong point topped up where one stands
--                 within 80 of the hold point, a new one only while fewer than six tier-2 guns stand
--   bpDive        command.lua: in a fight, our units their artillery outranges run at it past the screen
--   r17Navy       eco/live.lua: the naval yard on the board by bp19's / bp27's rules (from 5:00, or 3:00 with no land
--                 way, or at once when their ships are seen), and two anti-air turrets by each finished yard; with
--                 bpNavy / bpNavyAA (on) the yard's units and the navy's command are ai.lua's, as before. The old
--                 r16Yard (from 10:00 with +60 ahead) is its first form
--   volley        the volley (round 4): six tactical missile launchers at the hold point from 11:00 (eco/defence.lua's
--                 'volley' jobs, VolleyBuilds) and their fire at their commander standing still (EcoStep, Volley); the
--                 launchers' own auto fire between
--   r17Exp        the land experimentals (TryExperimental's rules, R17Experimental): eco/defence.lua's 'exp' and
--                 'exphelp' jobs, from +150 of income with a tier-3 engineer, one at a time under +250
if not (rawget(_G, 'ReforgedR17Off') or rawget(_G, 'ReforgedR17aOff') or rawget(_G, 'ReforgedR17a2Off')) then
    local R17a2 = { ecoPowerAway = true, r16Chain = true, planSweep = true, eco_e2 = true, eco_e3 = true, bpAnchor = true,
        bpDive = true, r17Navy = true, volley = true, r17Exp = true, r17EngCap = true,
        r17Early = true }
    for _, name in { 'advanced', 'extreme' } do
        for k, v in R17a2 do Levels[name][k] = v end
    end
end
-- [r17-2a] (step 2a, items 4 and 5, wave 3: off with the rest of step 2a, and alone under the test global ReforgedR17a3Off)
--   r17Tech       the level's own tech timing, which only the old Upgrades read, in the development line: t2At / mexUpAt /
--                 t3MexAt in eco/upgrades.lua MaxFrom (T1 extractors up from 6:00 with 10 a second, T2 ones from 70,
--                 whatever our best factory), t3At in eco/live.lua TechWant (the T3 land HQ from 13:00 on 40 a second,
--                 not 110) and eco/factories.lua's own rules (the HQ at 2 x t2At, T3 land on 2 T2 land factories)
--   r11Navy       round 11's N1, judged worse once on the old line and judged again here: submarines until their first
--                 destroyer, fighters over the yards, torpedo launchers where their ships stood twice (eco/defence.lua's
--                 'r11' jobs), our navy to a ship it can sail to, the land army out of ships' reach
--   r11Tmd        round 11's M1, judged again: missile defences by each cluster of 4+ structures from their first missile
--                 seen (the 'r11' jobs), beside r12Tml's at the seat
--   r17Radar      the level's radarAt (2:30) as the defence board's 'radar' job: one radar at home while none stands
--   r17Sink       the full mass store's sinks: no new air factory while one of ours stands idle (eco/factories.lua
--                 NextKind; the air rule caps the aircraft, so a 23rd T1 air factory stood idle like the 22 before it),
--                 and one experimental more at once with the store over 80% (R17ExperimentalWanted); no new factory for
--                 the full store while 3 of ours stand idle (MoreTarget), and on a store over 80% the idle tier-1 land
--                 factories up to support factories, one step more than stand, to 24 (eco/live.lua TechWant): eco/siege
--                 .lua's tier-1 army cap idles them once a tier-2 land factory stands
if not (rawget(_G, 'ReforgedR17Off') or rawget(_G, 'ReforgedR17aOff') or rawget(_G, 'ReforgedR17a3Off')) then
    local R17a3 = { r17Tech = true, r11Navy = true, r11Tmd = true, r17Radar = true, r17Sink = true }
    for _, name in { 'advanced', 'extreme' } do
        for k, v in R17a3 do Levels[name][k] = v end
    end
end
-- [r17-2a] (step 2a, item 4's FEW_MEX, wave 4: off with the rest of step 2a, and alone under ReforgedR17a4Off)
--   r17Wet        eco/board.lua R12Wet: the extractor points our engineers reach only over water (all four factions'
--                 engineers hover or are amphibious) are taken (round 12's kR12Wet, off since it made the sim four times
--                 slower by the raiders' CanPathTo searches, before step 1's fast CanPathTo and item 0's Raiders shift):
--                 X1MP_004 Extreme had 8 extractors to their 17, 16 of its 32 points reached on dry land only
if not (rawget(_G, 'ReforgedR17Off') or rawget(_G, 'ReforgedR17aOff') or rawget(_G, 'ReforgedR17a4Off')) then
    for _, name in { 'advanced', 'extreme' } do
        Levels[name].r17Wet = true
    end
end
-- [r17-2b] (round 17 step 2b, wave 1: the levels below Advanced placed nothing
-- for adjacency bonuses; adjacency for every structure when reasonable, never
-- at the cost of a priority build. Off with the rest of round 17 under ReforgedR17Off, and alone under
-- the test global ReforgedR17bOff; the storages alone under ReforgedR17bStoreOff)
--   r17AdjAll    Novice, Apprentice, Intermediate: adjacency (`adj`, the development line's since 2026-12-04) on their own
--                engineer stage. Every place FindPlace finds (factories, the generators it places, radars and defences) is
--                first the one within its reach that earns the most by touching our buildings, by the game's own buffs
--                (AdjBest); tier-2 and tier-3 generators beside the factories (AdjPower); and every generator AdjPower did
--                not place beside our factories, radars and missile defences in the development line's order (eco/power.lua
--                PlaceGen's anchors: R17AdjPower)
--   r17AdjStore  the same levels: the storages the development line builds, by an engineer with no extractor, factory or
--                defence to build (Job, R17Storages): mass storage on the side of a tier-2 or tier-3 extractor that touches
--                the most (eco/upgrades.lua's storage, from the first such extractor), energy storage by the development
--                line's count beside our generator of the most output (eco/power.lua's Storage, AdjEStorage). Upgrades'
--                R6Storage (whose builders are the core's base crew, which these levels do not have) is not called with it
if not (rawget(_G, 'ReforgedR17Off') or rawget(_G, 'ReforgedR17bOff')) then
    for _, name in { 'novice', 'apprentice', 'intermediate' } do
        Levels[name].adj = true
        Levels[name].r17AdjAll = true
        if not rawget(_G, 'ReforgedR17bStoreOff') then Levels[name].r17AdjStore = true end
    end
end
-- [r17-2b] (wave 1b: Advanced and Extreme. Off with the rest of round 17 under ReforgedR17Off, with step 2b
-- under ReforgedR17bOff, and alone under the test global ReforgedR17bGuardOff)
--   r17AdjGuard  the lower levels' two guards on the development line's adjacency (its `adj`): FindPlace takes its rings'
--                place first and the best touching place only within that place's distance and a step (AdjBest over
--                the whole reach began factories and generators far out); and a touching place is taken only with none
--                of our land units on it or within a step of it (R17Clear: AdjBest, AdjPower, AdjEStorage, and the
--                eco modules' generators and energy storages beside a building, eco/power.lua NextTo, and mass storages
--                beside the extractors, eco/upgrades.lua Fits): buildings packed round an engineer walled it in
if not (rawget(_G, 'ReforgedR17Off') or rawget(_G, 'ReforgedR17bOff') or rawget(_G, 'ReforgedR17bGuardOff')) then
    for _, name in { 'advanced', 'extreme' } do Levels[name].r17AdjGuard = true end
end

local Command = import('/moho64ui/reforged/command.lua')
local Threat = import('/moho64ui/reforged/threat.lua')
local Commander = import('/moho64ui/reforged/commander.lua')
-- (round 7, 2026-12-03 night: the economy built from the plain-words description of M28's, eco/; on with the level's
-- m28eco only. Loaded guarded: a fault in it leaves the rest of the AI as it was)
local EcoOk, Eco = pcall(import, '/moho64ui/reforged/eco/eco.lua')
if not EcoOk then
    WARN('Reforged AI: the round-7 economy (eco/eco.lua) did not load: ' .. tostring(Eco))
    Eco = nil
end

-- what the threat map (the core's: command.lua) says of the enemy's ground forces near a place: 0 without the core
local function Danger(st, x, z, r)
    if not st.cmd then return 0 end
    return Threat.Sum(st.cmd.T, { 'land', 'guns' }, x, z, r or 40)
end
local kDanger = 80   -- (an engineer's job is left where more than this stands: a tank and a half)

local Spots                    -- every mass and hydrocarbon point of the map (made once, shared by the armies)

-- ---------------------------------------------------------------------------------------------------------------
-- small helpers

-- (round 6 step A) the danger at a place from what the threat map remembers of their armed units (not scouts, not the
-- unarmed): mass times health, halved per 30 s unseen; and the unit type that weighs most there
local function R6Danger(st, x, z, r)
    if not st.cmd or not st.cmd.T then return 0 end
    local T = st.cmd.T
    local tick = GetGameTick()
    local sum, top, topV = 0, nil, 0
    for _, id in T.order do
        local m = T.mem[id]
        local v = m.land or m.guns
        if v and not m.scout and m.stats and m.stats.dps > 0 then
            local dx, dz = m.x - x, m.z - z
            if dx * dx + dz * dz <= r * r then
                local w = v * (m.hp or 1)
                if m.mobile and m.tick < tick then w = w * math.pow(0.5, (tick - m.tick) / 300) end
                sum = sum + w
                if w > topV then top, topV = m.uid or '?', w end
            end
        end
    end
    return sum, top
end

local function Gone(u)
    return (not u) or u:BeenDestroyed() or u.Dead
end

-- [r17-perf] (round 17 fix 7: the engine's VDist2 itself, not a Lua function around it: the same numbers, one call less)
local Dist = VDist2

local function PosOf(u)
    local p = u:GetPosition()
    return p[1], p[3]
end

local function Ground(x, z)
    return { x, GetTerrainHeight(x, z), z }
end

local function Key(x, z)
    return string.format('%d:%d', math.floor(x + 0.5), math.floor(z + 0.5))
end

local function Count(t)
    return table.getn(t)
end

-- a blueprint's facts, read once: its tier, its mass cost, the square it stands on, what it upgrades to
local Facts = {}
local function Fact(id)
    local f = Facts[id]
    if f then return f end
    local bp = GetUnitBlueprintByName(id) or {}
    f = { tech = 1, mass = 0, size = 2, up = false, command = false, field = false, bomber = false, suicide = false }
    for _, c in (bp.Categories or {}) do
        if c == 'TECH2' then f.tech = 2 elseif c == 'TECH3' then f.tech = 3 elseif c == 'EXPERIMENTAL' then f.tech = 4
        elseif c == 'COMMAND' then f.command = true
        elseif c == 'AIR' then f.air = true
        elseif c == 'FIELDENGINEER' then f.field = true   -- [r17-2a] (the picking by role: builds no extractor, power, factory)
        elseif c == 'BOMBER' then f.bomber = true end
    end
    local eco, phys, foot, gen = bp.Economy or {}, bp.Physics or {}, bp.Footprint or {}, bp.General or {}
    f.mass = eco.BuildCostMass or 0
    -- [r17-2a] (the picking by role: a weapon that is its own death, a mobile bomb or a guided missile; health and the
    -- unit's own shield per mass; top speed)
    for _, wp in (bp.Weapon or {}) do
        if wp.WeaponCategory == 'Kamikaze' then f.suicide = true end
    end
    local def = bp.Defense or {}
    f.tough = ((def.MaxHealth or 0) + ((def.Shield or {}).ShieldMaxHealth or 0)) / math.max(1, f.mass)
    f.speed = phys.MaxSpeed or 0
    f.energy = eco.ProductionPerSecondEnergy or 0   -- (a generator's output)
    -- (a commander's cost is a number for the game's rules, not its strength: it fights like a small army)
    if f.command then f.mass = 1500 end
    f.size = math.max(phys.SkirtSizeX or 0, phys.SkirtSizeZ or 0, foot.SizeX or 1, foot.SizeZ or 1)
    local up = gen.UpgradesTo
    if type(up) == 'string' and up ~= '' then f.up = up end
    Facts[id] = f
    return f
end

-- What a builder can build of a kind, the best first: the highest tier, then the dearest, then by name. Asked of
-- the engine (CanBuild), so a faction's own units, mods' units and the lobby's restrictions are all taken care of.
-- [r17-2a] (r17Picks, the picking by role) after the tier: an order of the kind's own in place of "the dearest" (true:
-- a first, false: b first, nil: equal here, by name), and the kinds that leave out a unit whose weapon is its own death
local R17Role = {
    -- (the cheapest full engineer: a field engineer last)
    engineer = function(fa, fb)
        if fa.field ~= fb.field then return fb.field end
        if fa.mass ~= fb.mass then return fa.mass < fb.mass end
    end,
    -- (the line unit: the toughest for its mass)
    tank = function(fa, fb)
        if fa.tough ~= fb.tough then return fa.tough > fb.tough end
    end,
    -- (a bomber before a gunship, the dearer first)
    striker = function(fa, fb)
        if fa.bomber ~= fb.bomber then return fa.bomber end
        if fa.mass ~= fb.mass then return fa.mass > fb.mass end
    end,
    -- (the cheapest: the one that comes soonest)
    experimental = function(fa, fb)
        if fa.mass ~= fb.mass then return fa.mass < fb.mass end
    end,
}
local R17NoSuicide = { tank = true, striker = true, artillery = true, mobileAA = true, fighter = true, experimental = true }

local function Choices(st, builder, kind)
    local cacheKey = builder:GetUnitId() .. kind
    local c = st.choices[cacheKey]
    if c and c.untilTick > GetGameTick() then return c.list end
    local list = {}
    local roles = st.L.r17Picks
    local skip = roles and R17NoSuicide[kind]
    for _, id in EntityCategoryGetUnitList(st.cats[kind]) do
        if builder:CanBuild(id) and not (skip and Fact(id).suicide) then table.insert(list, id) end
    end
    local role = roles and R17Role[kind]
    table.sort(list, function(a, b)
        local fa, fb = Fact(a), Fact(b)
        if fa.tech ~= fb.tech then return fa.tech > fb.tech end
        if role then
            local r = role(fa, fb)
            if r ~= nil then return r end
        elseif fa.mass ~= fb.mass then
            return fa.mass > fb.mass
        end
        return a < b
    end)
    -- (2026-12-03: an empty answer is not kept: asked of a commander in its warp-in, every kind was empty for a minute)
    if list[1] then st.choices[cacheKey] = { list = list, untilTick = GetGameTick() + 600 } end
    return list
end

local function Best(st, builder, kind)
    return Choices(st, builder, kind)[1]
end

-- what a list of units is worth in a fight: their cost, as much of it as their health has left
local function Strength(list)
    local s = 0
    for _, u in list do
        if not Gone(u) then
            local f = Fact(u:GetUnitId())
            s = s + math.max(10, f.mass) * (u:GetHealth() / math.max(1, u:GetMaxHealth()))
        end
    end
    return s
end

local function Alive(list)
    local out = {}
    for _, u in list do
        if not Gone(u) then table.insert(out, u) end
    end
    return out
end

local function Center(units)
    local sx, sz, n = 0, 0, 0
    for _, u in units do
        if not Gone(u) then
            local x, z = PosOf(u)
            sx, sz, n = sx + x, sz + z, n + 1
        end
    end
    if n == 0 then return nil end
    return sx / n, sz / n
end

-- (rounds 18 to 20, 2026-12-28, the update after ui-105: the owner's order of that day, "self-adaption to scale as high as
-- possible" and "the army needs to be the fortress"; measured in archive/ai-plans/round-19-findings.md. Off, as ui-105
-- played, under the test global ReforgedR18Off)
--   r18Grow, r18Look   the economy by its own forecast in place of the fixed plan (eco/grow.lua): eco_plan and the small
--                      maps' fixed clock (r15Small) give way to it (r18Small)
--                      r18Look only writes the lab's REC, BET and GROW lines, 400 a game for each AI: off for players
--   r19Push            the campaign: the body goes to their base when the forecast says it wins (campaign.lua)
--   r19Outlet          a full store goes into more factories, tier-3 steps and units (eco/grow.lua Out)
--   r19OutCap          own old units given up at the unit cap: off, 5 of 6 games won with and without it
--   r19AntiAir, r19Fighters   anti-air by a budget of its own, the fighters as one wing (ai.lua R19)
--   r22Mend            no engineer mends the commander where that gives nothing, and one count of those who help it (commander.lua)
--   r22Dead            what is remembered of a defeated enemy is forgotten, or is his ally's who has his units (threat.lua, campaign.lua, commander.lua)
--   r22Isle, r22IsleAir, r22IsleNuke   no land way to any enemy: the income into the air, one force of bombers, a strategic
--                      missile (isle.lua, round 22)
--   r22Dry             there the commander stays on dry ground while ships of theirs are near (isle.lua Dry)
-- (they stand on engine functions that ui-105's program does not have. On such a program eco/grow.lua turned itself off
-- without a word while the plan it replaces was off as well, and nothing ran the economy, 546 s short of mass in twenty
-- minutes on SCMP_007: there all of it stays off, as ui-105 played, and the log says so)
R18Engine = (function()
    local fast = rawget(_G, 'ReforgedFast')
    return (fast and fast.EcoUnits and fast.Reclaimers and fast.ReclaimAhead) and true or false
end)()
if not R18Engine then WARN('Reforged AI: this program lacks ReforgedFast.EcoUnits, Reclaimers or ReclaimAhead: Advanced and Extreme play as in ui-105') end
if R18Engine and not rawget(_G, 'ReforgedR18Off') then
    local R18 = { eco_plan = false, r18Grow = true, r18Look = false, r15Small = false, r18Small = true,
        r19Push = true, r19Outlet = true, r19OutCap = false, r19AntiAir = true, r19Fighters = true,
        r22Mend = true, r22Dead = true,
        r22Isle = true, r22IsleAir = true, r22IsleNuke = true, r22Dry = true }
    for _, name in { 'advanced', 'extreme' } do
        for k, v in R18 do Levels[name][k] = v end
    end
    -- (round 22, 2026-12-29: small maps, several enemies, limits. Each a fault seen in a log, each its own switch)
    --   r22Cap     room under the unit limit: spare engineers and scouts let go, places kept for generators
    --              (eco/cap.lua)
    --   r22Roster  the roster of their army less what is known to be dead of that army, not less everything we ever
    --              destroyed (campaign.lua)
    --   r22Types   the unit types the game's options forbid: no aircraft, no tier-1 army (types.lua)
    --   r22First   small maps: the second factory waits for the first power while the store is dry (R15MFactories)
    --   r22Stay    starts close together: the commander fights no farther from home than a third of the way (early.lua Stay)
    local R22 = { r22First = false, r22Stay = false, r22Cap = true, r22Roster = true, r22Types = true }
    for _, name in { 'advanced', 'extreme' } do
        for k, v in R22 do Levels[name][k] = v end
    end
end
-- (round 23, 2026-12-29: the economy from 0:00 to 15:00. A neighbour with the same start had made 1.6 times our mass by 10:00
-- with nobody fighting, 39,430 against 24,256 on SCMP_009. One flag a step, each off until its own games show a gain
-- (r23Hop and r23Place did); the numbers that go with them are in eco/grow.lua's K23. Not there at all under the test global ReforgedR23Off)
--   r23Hop     the engineer whose extractor stands takes the next free point nearby (eco/expand.lua)
--   r23T1      a tier-1 factory at the tank cap makes engineers (eco/siege.lua, eco/factories.lua)
--   r23Energy  energy ahead by a floor, and hands that stay on the big generators (eco/grow.lua, eco/power.lua)
--   r23Hands   extractors first in the shares of the engineers (eco/board.lua)
--   r23Hydro   two engineers at the first hydro (eco/board.lua)
--   r23Open    what waits for the first hydro, and the commander after it (eco/opening.lua and others)
--   r23Share   what the units do not use goes into growth (eco/grow.lua)
--   r23Fac     tier-2 land factories in numbers before tier 3 (eco/grow.lua)
--   r23Place   a generator whose builder cannot come to its place is given up, and small ones on the way hold no big one (eco/power.lua)
--   r23Turn    engineers far under what is wanted take every other turn of a factory from the units (eco/factories.lua)
--   r23Field   a standing job for a field of wrecks (eco/reclaim.lua, eco/board.lua)
if R18Engine and not (rawget(_G, 'ReforgedR18Off') or rawget(_G, 'ReforgedR23Off')) then
    local R23 = { r23Hop = true, r23T1 = false, r23Energy = false, r23Hands = false, r23Hydro = false, r23Open = false,
        r23Share = false, r23Fac = false, r23Field = false, r23Place = true, r23Turn = false }
    for _, name in { 'advanced', 'extreme' } do
        for k, v in R23 do Levels[name][k] = v end
    end
end

-- [r25] (round 25, 2026-12-30: small and poor maps with one enemy; eco/grow.lua On25 says where. Off until judged; its numbers are in
-- grow.lua's K25. Not there at all under the test global ReforgedR25Off)
--   r25Loan    the units' share of the income lent to one upgrade at a time, priced by what the enemy can have at its end
--   r25Pause   upgrades paused, never cancelled, when he comes or the store runs out
--   r25Near    an extractor near home is judged by its own place, not its whole zone (eco/upgrades.lua)
--   r25Tech    the loan for the first tier-2 land factory, after the first tier-2 extractor
--   r25Hands   no more engineers beside those without work; the small things at home cleared (eco/reclaim.lua, eco/board.lua)
--   r25Threat  the threat to home is what is really near home (eco/live.lua)
if R18Engine and not (rawget(_G, 'ReforgedR18Off') or rawget(_G, 'ReforgedR25Off')) then
    local R25 = { r25Loan = true, r25Pause = true, r25Near = false, r25Tech = false, r25Hands = false, r25Threat = false }
    for _, name in { 'advanced', 'extreme' } do
        for k, v in R25 do Levels[name][k] = v end
    end
end

-- [r35] (rounds 28 to 36, 2026-12-30: the first ten minutes against M28AI, which had more engineers and more factories. Each step was tried
-- by itself; these three won together: against M28AI our share of both armies at 20:00 from 0.20 to 0.28 and at 25:00 from 0.13 to 0.21
-- (48 games, 9 pairs still running at 20:00), against the AI of ui-109 14 games better, 5 worse, 5 even (24 games to 40:00, both seats).
-- What lost or did nothing stays in the files, off: r30*, r31*, r32Hunt, r35Mex, r36*. Not there at all under the test global ReforgedR35Off)
--   r29Hands   while engineers are fewer than the work there is, nothing goes up a tier; not over 95 % of the mass store (eco/hands.lua)
--   r33Walk    an engineer that walks a way round, out of a base on a hill, is not stuck (eco/expand.lua)
--   r34Fac     the commander builds the second to fourth factory himself while the mass lies unused (eco/opening.lua)
if R18Engine and not (rawget(_G, 'ReforgedR18Off') or rawget(_G, 'ReforgedR35Off')) then
    local R35 = { r29Hands = true, r29_store = 0.95, r33Walk = true, r34Fac = true }
    for _, name in { 'advanced', 'extreme' } do
        for k, v in R35 do Levels[name][k] = v end
    end
end

-- [r40] (rounds 39 to 52, 2026-12-31: what an upgrade pays back, the economy's gaps against M28AI. The rules won together: against M28AI
-- our share of both armies at 15:00 from 0.26 to 0.35 (7 of 7 pairs) and the mass we own at 21:00 from 88 to 108 thousand; on small maps the
-- share at 10:00 from 0.278 to 0.310. What lost or did nothing stays in the files, off: r40Dry, r41*, r45*, r46*, r49Escort, r50Hands,
-- r53*, r54Full. Not there at all under the test global ReforgedR40Off)
--   r40Store   mass storages where they pay back (eco/payback.lua)
--   r40Pay     an extractor's next tier when it pays back sooner than what else the mass could be (eco/payback.lua, eco/upgrades.lua)
--   r43Way     the land way to the enemy known from the map at the start (isle.lua, ways.lua)
--   r43Few     air factories by income (isle.lua)
--   r15_facEvery, r15_facMax   small maps: how soon the next land factory, and how many
--   r44Ring    a wreck's job stays listed while an engineer is on it (eco/reclaim.lua)
--   r44Stay    those who gather are not called off at every turn (eco/board.lua)
--   r44Rocks   the first engineers at the best field of rocks (eco/reclaim.lua, eco/board.lua)
--   r30Posts   small maps: posts at the outer extractors (eco/posts.lua; r30_* its numbers)
--   r39Go, r39Near   the commander goes to the first hydro by its distance, and builds what is near it (eco/opening.lua)
--   r52Scout   one or two passing scouts are no danger to a place (eco/foes.lua)
--   r52Near    an engineer this near its place is not called away (eco/board.lua)
--   r57Sky     tier-3 fighters against their tier-3 aircraft, and the wing over the army (eco/sky.lua; round 57)
--   r56Exp     the first experimental begun by income, with the hands it needs (eco/exper.lua; round 56)
if R18Engine and not (rawget(_G, 'ReforgedR18Off') or rawget(_G, 'ReforgedR40Off')) then
    local R40 = { r40Store = true, r40Pay = true, r43Way = true, r43Few = true, r15_facEvery = 1200, r15_facMax = 4,
        r44Ring = true, r44Stay = true, r44Rocks = true,
        r30Posts = true, r30_small = true, r30_onlySmall = true, r30_make = true, r30_turn = 4, r30_near = true,
        r39Go = true, r39Near = true, r52Scout = true, r52Near = 45, r57Sky = true, r56Exp = true }
    for _, name in { 'advanced', 'extreme' } do
        for k, v in R40 do Levels[name][k] = v end
    end
end

-- [r60] (rounds 59 and 60: the moving fortress. Against the same AI without it, 24 games to 35:00 on six maps from both sides: 2 won, 7
-- ahead, 9 even, 4 behind, 2 lost; it is as strong, and the army goes forward from line to line with fortified points behind it.
-- r20Shape, the engine's formation on the march, stays off. Not there at all under the test global ReforgedR60Off)
--   r20Hold    the army goes forward in bounds and stands on a line, each step foretold first (fortress.lua)
--   r20Point   engineers behind it build radar, guns, anti-air, missile defence, a shield and a forward factory (eco/front.lua)
--   r20Art     and tier-2 artillery (eco/front.lua)
--   r20Scout   the scouts go ahead in waves with an escort (scoutwaves.lua)
if R18Engine and not (rawget(_G, 'ReforgedR18Off') or rawget(_G, 'ReforgedR40Off') or rawget(_G, 'ReforgedR60Off')) then
    for _, name in { 'advanced', 'extreme' } do
        for _, k in { 'r20Hold', 'r20Point', 'r20Art', 'r20Scout' } do Levels[name][k] = true end
    end
end

-- [r62] (rounds 61 and 62, 2026-12-31: why we stand at 16 extractors at 8:00 where M28AI has 26. The three rules together: extractors at
-- 8:00 from 16.3 to 18.4 and, on new seeds and other factions, from 18.3 to 19.5; our share of both armies at 12:00 from 0.24 to 0.27 and
-- from 0.24 to 0.30 (24 starts); against LOUD's AI 21.3 to 25.3 extractors, 10 of 12 won in 40 minutes, 9 without them. What lost or did
-- nothing stays in the files, off: r61Float, r61Wing, r62Rich. Not there at all under the test global ReforgedR62Off)
--   r62Air     nobody runs from an aircraft or two, no place is given up for them (eco/safety.lua, eco/expand.lua)
--   r62First   free engineers go to the extractors before the gatherers' floor is filled (eco/board.lua)
--   r62Power   with the energy store nearly full few engineers stay on generators (eco/board.lua)
if R18Engine and not (rawget(_G, 'ReforgedR18Off') or rawget(_G, 'ReforgedR40Off') or rawget(_G, 'ReforgedR62Off')) then
    for _, name in { 'advanced', 'extreme' } do
        for _, k in { 'r62Air', 'r62First', 'r62Power' } do Levels[name][k] = true end
    end
end

-- [r64] (round 64, 2026-12-31: the army stood 50 to 70 from home from 8:00 to 14:00, M28AI's 210 to 300. With it, 24 starts against M28AI:
-- army mass at 22:00 from 7,143 to 8,627 and, on new seeds, from 6,315 to 8,500; against LOUD's AI 4 of 12 won by 22:00, 2 without it;
-- against the same AI without it 0.52 of both armies at 22:00. Not there at all under the test global ReforgedR64Off)
--   r64Early   the army goes forward with 600 mass and not with 2,500, and takes an even fight (fortress.lua, K64)
if R18Engine and not (rawget(_G, 'ReforgedR18Off') or rawget(_G, 'ReforgedR40Off') or rawget(_G, 'ReforgedR64Off')) then
    for _, name in { 'advanced', 'extreme' } do Levels[name].r64Early = true end
end

-- [r66] (round 66, 2026-12-31, pairs of games of the same start against M28AI to 15:00. r66Way in 310 pairs: 15 to 25 % more mass reclaimed
-- by 6:00, our share of both armies at 15:00 up by 0.02 (t 4.0). r66Born: a fault, no effect on the strength). Not there at all under the
-- test global ReforgedR66Off
--   r66Way     an engineer picks up what lies beside its way (eco/reclaim.lua Way66)
--   r66Born    a unit still being built is no threat to an engineer or a place (eco/safety.lua)
if R18Engine and not (rawget(_G, 'ReforgedR18Off') or rawget(_G, 'ReforgedR40Off') or rawget(_G, 'ReforgedR66Off')) then
    for _, name in { 'advanced', 'extreme' } do Levels[name].r66Way, Levels[name].r66Born = true, true end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the map's resource points

local function MakeSpots()
    local mass, hydro = {}, {}
    local markers = import('/lua/sim/ScenarioUtilities.lua').GetMarkers() or {}
    local names = {}
    for name, m in markers do
        if type(m) == 'table' and m.position and (m.type == 'Mass' or m.type == 'Hydrocarbon') then
            table.insert(names, name)
        end
    end
    table.sort(names)
    for _, name in names do
        local m = markers[name]
        local spot = { x = m.position[1], z = m.position[3] }
        if m.type == 'Mass' then table.insert(mass, spot) else table.insert(hydro, spot) end
    end
    return { mass = mass, hydro = hydro }
end

-- ---------------------------------------------------------------------------------------------------------------
-- an army's state

local function LevelOf(brain)
    local setup = ScenarioInfo.ArmySetup and ScenarioInfo.ArmySetup[brain.Name]
    local key = setup and setup.AIPersonality
    if type(key) == 'string' then
        local name = string.gsub(string.lower(key), '^reforged_?', '')
        if Levels[name] then return name end
    end
    return 'intermediate'
end

local function Setup(brain, level)
    local none = categories.ALLUNITS - categories.ALLUNITS
    -- (a category by name; one this game doesn't have is empty)
    local c = setmetatable({}, { __index = function(_, name) return categories[name] or none end })
    local x, z = brain:GetArmyStartPos()
    local w, h = GetMapSize()
    local L = Levels[level] or Levels.intermediate
    -- (round 18: eco/grow.lua sets r15Small by this army's own enemy, so each army has its level's table for itself. With one
    -- table for all of a level, two Advanced AIs of three played by another's value on SCMP_009)
    if L.r18Small then
        local own = {}
        for k, v in L do own[k] = v end
        L = own
    end
    -- (the automatic tuning's settings, in its test games only: tools/ai_tune.py writes the global ReforgedTuning into a
    -- scratch copy of the engine's script fixes; no build sets it. A copy of the level with them on top)
    local tune = rawget(_G, 'ReforgedTuning')
    -- (onlyArmy: the settings are one army's alone, a table { [1] = true, [3] = true } or armies: of those named in it, for a new AI
    -- against the released one in the same test game)
    if type(tune) == 'table' and L.core and (tune.onlyArmy == nil or tune.onlyArmy == brain:GetArmyIndex()
        or (type(tune.onlyArmy) == 'table' and tune.onlyArmy[brain:GetArmyIndex()]))
        and (tune.armies == nil or tune.armies[brain:GetArmyIndex()]) then
        local copy = {}
        for k, v in L do copy[k] = v end
        local n = 0
        for k, v in tune do copy[k] = v n = n + 1 end
        -- (round 18: the shares of eco/grow.lua in place of the small maps' fixed clock)
        if L.r18Grow == nil and copy.r18Grow and tune.r15Small == nil then copy.r15Small, copy.r18Small = false, true end
        L = copy
        LOG("Reforged AI: army " .. brain:GetArmyIndex() .. ": " .. n .. " tuning settings in force (a test game)")
    end
    local engineer = c.ENGINEER * c.MOBILE - c.COMMAND - c.SUBCOMMANDER - c.POD
    local army = c.MOBILE - c.ENGINEER - c.COMMAND
    local st = {
        brain = brain, index = brain:GetArmyIndex(), L = L, level = level,
        fast = rawget(_G, 'ReforgedFast'),   -- (the AI's slow parts in C++, sim/reforged_ai.cpp; nil: its Lua does them)
        x = x, z = z, mapW = w, mapH = h,
        choices = {}, reserved = {}, bad = {}, claims = {}, propClaims = {}, cellCrews = {}, bigCrews = {}, spent = {},
        pool = {}, groups = {}, airPool = {}, airGroups = {}, reinf = {},
        wave = L.wave, airWave = L.airWave, nextGroup = 1,
        navalPool = {}, navalGroups = {}, navalWave = L.navalWave or 4,
        enemyAir = false, landPath = true, pathChecked = false,
        errors = 0, steps = 0, retreats = 0, launches = 0,
        cats = {
            engineer = engineer,
            mex = c.STRUCTURE * c.MASSEXTRACTION,
            -- [r17-2a] (r17Picks: power is no experimental; the Paragon was the highest tier's dearest)
            power = c.STRUCTURE * c.ENERGYPRODUCTION - c.HYDROCARBON - (L.r17Picks and c.EXPERIMENTAL or none),
            hydro = c.STRUCTURE * c.HYDROCARBON,
            storage = c.STRUCTURE * c.MASSSTORAGE,
            landFactory = c.STRUCTURE * c.FACTORY * c.LAND,
            navalFactory = c.STRUCTURE * c.FACTORY * c.NAVAL,
            -- [r17-2a] (r17Picks: no strategic missile submarine (the tier-3 yard's dearest), no destroyer that dives)
            sub = c.NAVAL * c.MOBILE * c.SUBMERSIBLE - c.ENGINEER - c.EXPERIMENTAL - (L.r17Picks and (c.NUKE + c.DESTROYER) or none),
            frigate = c.NAVAL * c.MOBILE * c.FRIGATE,
            navy = c.NAVAL * c.MOBILE - c.ENGINEER,
            airFactory = c.STRUCTURE * c.FACTORY * c.AIR,
            pointDefence = c.STRUCTURE * c.DEFENSE * c.DIRECTFIRE,
            antiAir = c.STRUCTURE * c.DEFENSE * c.ANTIAIR,
            shield = c.STRUCTURE * c.SHIELD - c.WALL,
            radar = c.STRUCTURE * c.RADAR,
            estorage = c.STRUCTURE * c.ENERGYSTORAGE,
            tmd = c.STRUCTURE * c.ANTIMISSILE * c.TECH2,
            tml = c.STRUCTURE * c.TACTICALMISSILEPLATFORM,
            -- [r17-2a] (r17Picks: a shield generator; the Obsidian and the Titan carry shields of their own)
            mobileShield = c.LAND * c.MOBILE * c.SHIELD * (L.r17Picks and c.DEFENSE or c.ALLUNITS) - c.ENGINEER - c.COMMAND - c.EXPERIMENTAL,
            experimental = c.EXPERIMENTAL * c.MOBILE * c.LAND,
            tank = c.LAND * c.MOBILE * c.DIRECTFIRE - c.ENGINEER - c.COMMAND - c.SCOUT - c.EXPERIMENTAL,
            artillery = c.LAND * c.MOBILE * (c.ARTILLERY + c.INDIRECTFIRE) - c.ENGINEER - c.COMMAND - c.EXPERIMENTAL,
            mobileAA = c.LAND * c.MOBILE * c.ANTIAIR - c.ENGINEER - c.COMMAND - c.EXPERIMENTAL,
            fighter = c.AIR * c.MOBILE * c.ANTIAIR - c.BOMBER - c.GROUNDATTACK - c.TRANSPORTATION - c.EXPERIMENTAL,
            striker = c.AIR * c.MOBILE * (c.BOMBER + c.GROUNDATTACK) - c.ANTINAVY - c.TRANSPORTATION - c.EXPERIMENTAL,
            landArmy = army * c.LAND - c.SCOUT,
            airScout = c.AIR * c.MOBILE * c.SCOUT,
            landScout = c.LAND * c.MOBILE * c.SCOUT,
            strikeAir = army * c.AIR * (c.BOMBER + c.GROUNDATTACK) - c.TRANSPORTATION,
            fightAir = army * c.AIR * c.ANTIAIR - c.BOMBER - c.GROUNDATTACK - c.TRANSPORTATION,
            factory = c.STRUCTURE * c.FACTORY,
            commander = c.COMMAND,
            enemyGround = c.ALLUNITS - c.AIR - c.WALL,
            enemyBuilding = c.STRUCTURE - c.WALL,
            -- (what fights a land army: units on the ground and in the water but engineers, and defences)
            enemyFighting = (c.MOBILE * (c.LAND + c.NAVAL) - c.ENGINEER) + c.COMMAND + (c.STRUCTURE * c.DEFENSE - c.WALL),
            enemyAntiAir = c.ANTIAIR - c.WALL,
            enemyEconomy = (c.STRUCTURE * c.ECONOMIC) + (c.MOBILE * c.ENGINEER - c.COMMAND),
            -- (round 11, N1 / M1: their destroyers (what sinks a submarine); a torpedo launcher of ours; what of theirs
            -- fires tactical missiles: mobile missile launchers, the launcher buildings, missile ships)
            destroyer = c.NAVAL * c.MOBILE * c.DESTROYER,
            cruiser = c.NAVAL * c.MOBILE * c.CRUISER,
            antiNavy = c.STRUCTURE * c.DEFENSE * c.ANTINAVY,
            missileFoe = (c.LAND * c.MOBILE * c.SILO * c.INDIRECTFIRE) + (c.STRUCTURE * c.TACTICALMISSILEPLATFORM)
                + (c.NAVAL * c.MOBILE * c.SILO * c.INDIRECTFIRE) - c.NUKE,
        },
    }
    -- where new units gather: a little way from the start towards the middle of the map
    local mx, mz = w / 2 - x, h / 2 - z
    local len = math.max(1, math.sqrt(mx * mx + mz * mz))
    st.gx, st.gz = x + mx / len * 28, z + mz / len * 28
    return st
end

local function Enemies(st)
    local out = {}
    for i, b in ipairs(ArmyBrains) do
        if i ~= st.index and IsEnemy(st.index, i) and not ArmyIsCivilian(i) and not b:IsDefeated() then
            local ex, ez = b:GetArmyStartPos()
            table.insert(out, { index = i, x = ex, z = ez })
        end
    end
    return out
end

-- the strength of the enemy near a place: what would fight a land army there (air: what shoots at aircraft)
local function EnemyNear(st, x, z, r, air)
    local found = st.brain:GetUnitsAroundPoint(air and st.cats.enemyAntiAir or st.cats.enemyFighting, Ground(x, z), r, 'Enemy') or {}
    return Strength(found)
end

-- ---------------------------------------------------------------------------------------------------------------
-- Census

local function Census(st)
    local brain, cats = st.brain, st.cats
    local tick = GetGameTick()
    st.tick = tick
    st.massIn = brain:GetEconomyIncome('MASS') * 10
    st.energyIn = brain:GetEconomyIncome('ENERGY') * 10
    st.massAsk = brain:GetEconomyRequested('MASS') * 10
    st.energyAsk = brain:GetEconomyRequested('ENERGY') * 10
    st.massRatio = brain:GetEconomyStoredRatio('MASS')
    st.energyRatio = brain:GetEconomyStoredRatio('ENERGY')
    -- (the demands averaged over the last dozen seconds or so: a build's own request comes and goes)
    st.energyAskAvg = (st.energyAskAvg or st.energyAsk) * 0.85 + st.energyAsk * 0.15
    st.massAskAvg = (st.massAskAvg or st.massAsk) * 0.85 + st.massAsk * 0.15
    -- (the mass income smoothed over about half a minute: a rock reclaimed reads as +106 for a second and the rules
    -- keyed on the income began thirteen generators on it; the next reading was +16)
    st.massInAvg = (st.massInAvg or st.massIn) * 0.95 + st.massIn * 0.05
    -- (round 1: the income over about a minute, which sizes the core's factories)
    st.massInSlow = (st.massInSlow or st.massIn) * 0.98 + st.massIn * 0.02
    st.engineers = brain:GetListOfUnits(cats.engineer, false) or {}
    st.factories = brain:GetListOfUnits(cats.factory, false) or {}
    st.spreading = 0   -- (the engineers sent to extractors this step while the mass is short)
    st.mexes = brain:GetListOfUnits(cats.mex, false) or {}
    local acu = brain:GetListOfUnits(cats.commander, false) or {}
    st.acu = acu[1]
    st.landFactories, st.airFactories, st.landTech, st.airTech = 0, 0, 0, 0
    st.navalFactories = 0
    st.topEngineer = 0
    st.t2Factories = 0
    for _, e in st.engineers do
        if not Gone(e) and e:GetFractionComplete() == 1 then st.topEngineer = math.max(st.topEngineer, Fact(e:GetUnitId()).tech) end
    end
    for _, f in st.factories do
        if not Gone(f) then
            local fact = Fact(f:GetUnitId())
            if EntityCategoryContains(categories.AIR, f) then
                st.airFactories = st.airFactories + 1
                if f:GetFractionComplete() == 1 then st.airTech = math.max(st.airTech, fact.tech) end
            elseif EntityCategoryContains(categories.LAND, f) then
                st.landFactories = st.landFactories + 1
                if f:GetFractionComplete() == 1 then st.landTech = math.max(st.landTech, fact.tech) end
                if fact.tech >= 2 or f:IsUnitState('Upgrading') then st.t2Factories = st.t2Factories + 1 end
            elseif EntityCategoryContains(categories.NAVAL, f) then
                st.navalFactories = st.navalFactories + 1
            end
        end
    end
    st.airScouts = brain:GetCurrentUnits(cats.airScout)
    st.enemies = Enemies(st)
    -- (v3) the mass points on our side (nearer us than any enemy) with no extractor on them, counted every few steps
    if cats.mex and (not st.freeSpotsTick or tick - st.freeSpotsTick > 60) then
        st.freeSpotsTick = tick
        local free = 0
        for _, s in Spots.mass do
            local home = Dist(s.x, s.z, st.x, st.z)
            local ours = true
            for _, e in st.enemies do
                if Dist(s.x, s.z, e.x, e.z) < home then ours = false break end
            end
            if ours and (brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(s.x, s.z), 2, 'Ally') or 0) == 0
                and (brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(s.x, s.z), 2, 'Enemy') or 0) == 0 then
                free = free + 1
            end
        end
        st.freeSpots = free
    end
    -- (v3) the energy the base draws with every builder and factory at work: 60 for the commander, 30 / 60 / 90 an
    -- engineer by tier, 25 / 50 / 90 a factory by tier, the extractors' upkeep (9 / 54), 60 a shield, 25 a radar;
    -- half of it is the power to have, since the builders walk and wait
    -- (read off M28's power curve, which the builders' part matches at 0.45, since they walk and wait; an upgrade
    -- under way draws about 90 the whole time, counted whole: that is what ran the store dry at ten minutes)
    do
        local d = 60
        for _, e in st.engineers do
            if not Gone(e) then d = d + 30 * Fact(e:GetUnitId()).tech end
        end
        local upgrading = 0
        local factories = 0
        for _, f in st.factories do
            if not Gone(f) then
                local t = Fact(f:GetUnitId()).tech
                if st.L.fields then
                    -- (a factory making a first-tier unit draws forty a second, 260 energy in six and a half seconds,
                    -- and it makes units all the time: twelve of them at 7.5 each in the model ran the store at 0%
                    -- for two minutes with +390 coming in)
                    factories = factories + (t == 1 and 32 or t == 2 and 64 or 128)
                else
                    d = d + (t == 1 and 25 or t == 2 and 50 or 90)
                end
                if f:IsUnitState('Upgrading') then upgrading = upgrading + 1 end
            end
        end
        d = d * 0.3   -- (0.45 fit M28's curve; half of ours reclaim or walk and draw nothing: at 0.45 the store sat
                      -- at 100% with twenty-five engineers on generators)
        d = d + factories
        for _, m in st.mexes do
            if not Gone(m) then
                local t = Fact(m:GetUnitId()).tech
                d = d + (t == 2 and 9 or t == 3 and 54 or 0)
                if m:IsUnitState('Upgrading') then upgrading = upgrading + 1 end
            end
        end
        d = d + 90 * upgrading + 60 * brain:GetCurrentUnits(cats.shield) + 25 * brain:GetCurrentUnits(cats.radar)
        st.energyDemand = d
    end
    if not st.enemyAir and (brain:GetNumUnitsAroundPoint(categories.AIR * categories.MOBILE, Ground(st.x, st.z), 130, 'Enemy') or 0) > 0 then
        st.enemyAir = true
    end
    -- can the army walk to an enemy? (asked once the commander stands: an island start plays through the air)
    if not st.pathChecked and st.acu and not Gone(st.acu) and st.enemies[1] then
        st.pathChecked = true
        st.landPath = false
        for _, e in st.enemies do
            if st.acu:CanPathTo(Ground(e.x, e.z)) then st.landPath = true break end
        end
        if st.L.r22Types then R22Types.Read(st) end   -- (round 22: what the options forbid)
    end
    -- forget what is out of date
    local kept = {}
    for _, r in st.reserved do
        if r.untilTick > tick then table.insert(kept, r) end
    end
    st.reserved = kept
end

-- (why a build was not begun, counted for the status line)
local function Why(st, what)
    st.why = st.why or {}
    st.why[what] = (st.why[what] or 0) + 1
    return false
end

-- how many jobs of a kind are on their way: given, their builder still on them (a reservation whose builder has
-- moved on, or is gone, holds its place against other builders but counts for nothing: before, a finished factory's
-- reservation refused the next one for fifty seconds)
local function Pending(st, kind)
    local n = 0
    for _, r in st.reserved do
        if r.kind == kind and ((not r.eng) or (not Gone(r.eng) and r.eng.ReforgedJob == r.job)) then n = n + 1 end
    end
    return n
end

-- ---------------------------------------------------------------------------------------------------------------
-- where to build

local function Free(st, id, x, z, size)
    if x < 8 or z < 8 or x > st.mapW - 8 or z > st.mapH - 8 then return false end
    if st.bad[Key(x, z)] and st.bad[Key(x, z)] > st.tick then return false end
    for _, r in st.reserved do
        local gap = (size + r.size) / 2 + 1
        if math.abs(x - r.x) < gap and math.abs(z - r.z) < gap then return false end
    end
    -- (not on a mass point: those are for extractors)
    for _, s in Spots.mass do
        if math.abs(x - s.x) < size / 2 + 2 and math.abs(z - s.z) < size / 2 + 2 then return false end
    end
    return st.brain:CanBuildStructureAt(id, Ground(x, z))
end

-- (adjacency for every structure, flag `adj`: the place within reach that earns the most by touching our buildings;
-- defined with the other Adj* functions below)
local AdjBest

-- [r17-2b] (r17AdjAll, the lower levels) a touching place is taken only with none of our land units on it or within a
-- step of it. Touching buildings leave no lane: a generator begun where its own engineer stood, in a block of them round
-- an energy storage, walled the engineer in for the rest of the game (SCMP_011, Apprentice: one engineer refused 37
-- orders in a row from 22:30 on, standing inside the generator's footprint); and the army's units waiting by an
-- extractor kept every storage there from being begun (orders dropped at once, or after a minute). Used by AdjBest
-- (from FindPlace), AdjPower and AdjEStorage with r17AdjAll or r17AdjGuard only, always by R17AdjPower and the storages'
-- R17StoreFits, and by the eco modules with r17AdjGuard (EcoApi.R17Clear). The rings' places keep a lane, so FindPlace's
-- own rings need no such test
local kR17Walkers = false
local function R17Clear(st, x, z, size)
    kR17Walkers = kR17Walkers or (categories.MOBILE * categories.LAND)
    return (st.brain:GetNumUnitsAroundPoint(kR17Walkers, Ground(x, z), size / 2 + 1.5, 'Ally') or 0) == 0
end

-- the nearest free place for a building round (cx, cz): squares of the building's size and a lane, ring by ring
-- (with `adj`: first the best touching place within the same reach, when touching earns something real)
-- ([r17-2b] with r17AdjAll, the lower levels: the rings' place first, then the best touching place no farther from
-- (cx, cz) than it and one step more. With the whole reach (rings to 8: 90 for a factory) the touching place was the
-- best by worth anywhere in it: factories went up 45 to 88 from the start beside buildings far out (SCMP_007,
-- SCMP_009, X1MP_017, every lower level; a5 never put one 40 out), their engineers walked out, the second factory came
-- a minute late and the base was split. With no ring place free, the whole reach as before. No new local at the
-- file's top: Lua 5.0 allows 200 there and this file has 194)
local function FindPlace(st, id, cx, cz, firstRing, lastRing, plain)
    -- ([r17-2b] `plain`: the rings only, no touching place; r17AdjAll's early commander generators, TryPower)
    local size = Fact(id).size
    local step = size + 2
    local L = st.L
    local guard = L.r17AdjAll or L.r17AdjGuard
    if AdjBest and L.adj and not guard and not plain then
        local ax, az = AdjBest(st, id, cx, cz, (lastRing + 1) * step)
        if ax then return ax, az end
    end
    local gx, gz = math.floor(cx / 2) * 2, math.floor(cz / 2) * 2
    local px, pz
    for ring = firstRing, lastRing do
        for dx = -ring, ring do
            for dz = -ring, ring do
                if math.abs(dx) == ring or math.abs(dz) == ring then
                    local x, z = gx + dx * step, gz + dz * step
                    if Free(st, id, x, z, size) then px, pz = x, z break end
                end
            end
            if px then break end
        end
        if px then break end
    end
    if AdjBest and L.adj and guard and not plain then
        local reach = px and (Dist(px, pz, cx, cz) + step) or ((lastRing + 1) * step)
        -- ([r17-2b] TEST ONLY: a test game's global ReforgedR17GuardCount counts, on r17AdjGuard, the places the guards
        -- moved: the place AdjBest gives over the whole reach without R17Clear, as before the guards (its own counts
        -- kept), farther than this reach, or with our units on it. It reads, it orders nothing)
        local ox, oz
        if L.r17AdjGuard and rawget(_G, 'ReforgedR17GuardCount') then
            local n, w = st.adjPlaced, st.adjWorth
            ox, oz = AdjBest(st, id, cx, cz, (lastRing + 1) * step)
            st.adjPlaced, st.adjWorth = n, w
        end
        local ax, az = AdjBest(st, id, cx, cz, reach, R17Clear)
        if ox then
            if Dist(ox, oz, cx, cz) > reach then
                st.r17GReach = (st.r17GReach or 0) + 1
                if Dist(ox, oz, st.x, st.z) >= 40 then st.r17GReachFar = (st.r17GReachFar or 0) + 1 end
            elseif not R17Clear(st, ox, oz, size) then st.r17GClear = (st.r17GClear or 0) + 1 end
        end
        if ax then return ax, az end
    end
    return px, pz
end

local Trace = false   -- (the opening's jobs in the log, for working on it)

-- ---------------------------------------------------------------------------------------------------------------
-- (round 15, track M, P2, 2026-12-04: small maps against the Rush AI, on the playable base, behind `r15Small`; the
-- test games' tools/ai_ladder/r15_small.lua. Always: our land army's mass kept at 1.2 times the enemy army seen (the
-- threat map's memory, what the engine handed us and nothing else: the factories make the army, not engineers, while
-- it is short), and one land scout to the nearest enemy start at 2:00. On a small map (the nearest enemy start under
-- about 350, here 380, or under 40 mass points), from the map alone, before anything is seen: the commander's opening
-- three land factories and no air factory, two tanks per engineer from the second factory to 6:00, no air factory
-- until three land factories stand and before 6:00 none unless their aircraft were seen; the commander kept with the
-- army at a hold by home, and extractors only within its cover. A test game may set any of these as r15_<name>)
R15M = { dist = 380, points = 40, ratio = 1.2, minEng = 6, engOpen = 4, engMax = 8, engTurn = 3, scoutAt = 1200, upto = 3600, hold = 45,
    cover = 150, fight = 60, leash = 100, hurt = 0.5, every = 10, pile = 0.4, ecoHp = 0.8, engLate = 14, eLow = 0.25,
    facEvery = 600, facMax = 5, eBase = 40, ePer = 40, coverGrow = 30, coverMax = 320, firstUntil = 6000,
    shelled = 0.03, shellTicks = 50, shellLook = 90, homeFight = 70, coverFrom = 2400, engLateMax = 24,
    open = { 'land', 'power', 'power', 'power', 'mex', 'mex', 'land', 'power', 'power', 'land', 'power', 'power', 'mex', 'mex', 'power', 'power' } }

function R15MP(st, k)
    local v = st.L['r15_' .. k]
    if v == nil then v = R15M[k] end
    return v
end

-- the hold by home: R15M.hold from the start towards the nearest enemy start (made once)
function R15MHold(st)
    local S = st.r15m
    if S.hx then return S.hx, S.hz end
    local ex, ez, best
    for _, e in (st.enemies or {}) do
        local d = Dist(e.x, e.z, st.x, st.z)
        if (not best) or d < best then ex, ez, best = e.x, e.z, d end
    end
    local x, z = st.x, st.z
    if ex then
        local k = R15MP(st, 'hold') / math.max(1, best)
        x, z = st.x + (ex - st.x) * k, st.z + (ez - st.z) * k
    end
    S.hx, S.hz = x, z
    return x, z
end

-- the cover's reach: R15M.cover, and from R15M.coverFrom (4:00) R15M.coverGrow more a minute while the army is not short of 1.2 times
-- theirs, to R15M.coverMax (r15k: alive at 40:00 on 7 to 11 extractors and +40 against the Rush AI's 42 and +152,
-- the exchange 18,458 to 10,965 ours). Kept as reached: a point once covered stays so
function R15MCoverR(st)
    local S = st.r15m
    local r = R15MP(st, 'cover')
    if not S then return r end
    if st.tick >= R15MP(st, 'coverFrom') and not S.behind and st.tick ~= S.coverTick then
        S.coverTick = st.tick
        local grown = r + (st.tick - R15MP(st, 'coverFrom')) / 600 * R15MP(st, 'coverGrow')
        S.coverR = math.min(R15MP(st, 'coverMax'), math.max(S.coverR or r, grown))
    end
    return S.coverR or r
end

-- a point within the commander's cover: within R15MCoverR of the hold or the start, and nearer us than any enemy start
function R15MCovered(st, x, z)
    local hx, hz = R15MHold(st)
    local home = Dist(x, z, st.x, st.z)
    local r = R15MCoverR(st)
    if home > r and Dist(x, z, hx, hz) > r then return false end
    for _, e in (st.enemies or {}) do
        if Dist(x, z, e.x, e.z) < home then return false end
    end
    return true
end

-- the map's size, read once from the map alone; the state's table
function R15MSmall(st)
    local S = st.r15m
    if not S then
        -- (covered: the cover's test for the eco modules, eco/expand.lua; noAir and facWant, R15MStep's, for
        -- eco/factories.lua and eco/opening.lua on the development line)
        S = { seen = 0, ours = 0, behind = false, air = false, said = -9999, landDone = 0, covered = R15MCovered,
            homeFight = R15MP(st, 'homeFight') }
        st.r15m = S
        local best
        for _, e in (st.enemies or {}) do
            local d = Dist(e.x, e.z, st.x, st.z)
            if (not best) or d < best then best = d end
        end
        S.dist = best or 9999
        S.points = Count(Spots.mass)
        S.small = (S.dist < R15MP(st, 'dist')) or (S.points < R15MP(st, 'points'))
        local hx, hz = R15MHold(st)
        local ds, n = {}, 0
        for _, s in Spots.mass do
            local home = Dist(s.x, s.z, st.x, st.z)
            local mine = true
            for _, e in (st.enemies or {}) do
                if Dist(s.x, s.z, e.x, e.z) < home then mine = false end
            end
            if mine then table.insert(ds, math.floor(home)) end
            if R15MCovered(st, s.x, s.z) then n = n + 1 end
        end
        table.sort(ds)
        local parts = {}
        for _, d in ds do table.insert(parts, tostring(d)) end
        LOG(string.format('Reforged r15 army %d: nearest enemy start %.0f, %d mass points: %s; the hold at %.0f,%.0f; %d points in the cover of %d; our side\'s from the start: %s',
            st.index, S.dist, S.points, S.small and 'a small map' or 'not a small map', hx, hz, n, R15MP(st, 'cover'), table.concat(parts, ' ')))
    end
    return S.small
end

-- extractors only within the cover (a small map)
function R15MMexOk(st, x, z)
    if not st.L.r15Small then return true end
    if not R15MSmall(st) then return true end
    return R15MCovered(st, x, z)
end

-- a small map's land factories to 6:00 on the Rush AI's clock (its second begun at 1:38, third 2:32, fourth about 3:30,
-- fifth 4:40): one more each R15M.facEvery from 0:30, R15M.facMax at most; 0 elsewhere and after 6:00
function R15MFactories(st)
    local S = st.r15m
    if not (S and S.small) or st.tick >= R15MP(st, 'upto') then return 0 end
    -- (round 22, r22First: no second one on a dry store before the first power stands, the floor eco/grow.lua FactoryWant keeps
    -- too. On SCMP_015, start 1, the hydro is 47 away and stands at 2:10: the clock's factory at 1:40 took the last of the energy,
    -- 133 asked of 20 with the store at 0, mass at +2 for half a minute, half the others' army at 4:00 in four seeds of four;
    -- the commander fell at 7:32 in two, xc19_1201o to 1204o)
    if st.L.r22First and st.tick < 2400 and (st.energyIn or 0) < 100 and (st.energyRatio or 0) < 0.5 then return 1 end
    return math.min(R15MP(st, 'facMax'), 1 + math.floor(math.max(0, st.tick - 300) / R15MP(st, 'facEvery')))
end

-- no air factory: until three land factories stand, and before 6:00 unless their aircraft were seen (a small map)
function R15MNoAir(st)
    local S = st.r15m
    if not (S and S.small) then return false end
    if (S.landDone or 0) < 3 then return true end
    return st.tick < R15MP(st, 'upto') and not (S.air or st.enemyAir)
end

-- the one land scout to the nearest enemy start, from 2:00
function R15MScout(st, S)
    if st.tick < R15MP(st, 'scoutAt') or S.scoutDone then return end
    local u = S.scout
    if u then
        if Gone(u) then
            S.scout, S.scoutDone = nil, st.tick
            LOG(string.format('Reforged r15 army %d: %d:%02d: the scout is lost', st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
            return
        end
        local x, z = PosOf(u)
        if Dist(x, z, S.sx, S.sz) < 20 or (u:IsIdleState() and st.tick - S.scoutSent > 50) then
            u.R15MScout = nil
            S.scout, S.scoutDone = nil, st.tick
            LOG(string.format('Reforged r15 army %d: %d:%02d: the scout at their start', st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
        end
        return
    end
    local pick, pid
    for _, v in (st.brain:GetListOfUnits(st.cats.landScout, false) or {}) do
        if not Gone(v) and v:GetFractionComplete() == 1 then
            local id = tonumber(v:GetEntityId()) or 0
            if (not pid) or id < pid then pick, pid = v, id end
        end
    end
    if not pick then
        S.scoutWant = true
        return
    end
    S.scoutWant = nil
    local ex, ez, best
    for _, e in (st.enemies or {}) do
        local d = Dist(e.x, e.z, st.x, st.z)
        if (not best) or d < best then ex, ez, best = e.x, e.z, d end
    end
    if not ex then
        S.scoutDone = st.tick
        return
    end
    pick.R15MScout = true
    S.scout, S.sx, S.sz, S.scoutSent = pick, ex, ez, st.tick
    IssueClearCommands({ pick })
    IssueMove({ pick }, Ground(ex, ez))
    LOG(string.format('Reforged r15 army %d: %d:%02d: a land scout to their start at %.0f,%.0f', st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), ex, ez))
end

-- each step from the factories: our land army against the enemy army seen, their aircraft seen, the scout
function R15MStep(st)
    R15MSmall(st)
    local S = st.r15m
    -- (round 26, r26Water, 2026-12-30: a small map with no land way to any enemy, isle.lua Look at about 1:40, has nobody to hurry
    -- tanks against. On SCMP_032 against M28AI we had 34 to 52 land units at 5:00 to its 0 to 8, none of them ever at an enemy, and
    -- stayed at 8 engineers and 5 to 9 extractors; it had 13 to 26 engineers then and 23 extractors at 9:00. The usual game there)
    if st.L.r26Water and st.isle and (S.small and st.isle.on or S.water and not st.isle.on) then
        S.water = st.isle.on and true or false
        S.small, S.behind = not S.water, false
        LOG(string.format('Reforged r15 army %d: %d:%02d: %s', st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60),
            S.water and 'no way by land: the small map rules go off' or 'a way by land: the small map rules again'))
    end
    if st.tick - (S.at or -9999) >= R15MP(st, 'every') then
        S.at = st.tick
        local ours = 0
        for _, u in (st.brain:GetListOfUnits(st.cats.landArmy, false) or {}) do
            if not Gone(u) and u:GetFractionComplete() == 1 then ours = ours + Fact(u:GetUnitId()).mass end
        end
        local seen, air = 0, S.air
        local T = st.cmd and st.cmd.T
        if T then
            local airFactory = categories.AIR * categories.FACTORY * categories.STRUCTURE
            S.roster = S.roster or {}
            for _, id in T.order do
                local m = T.mem[id]
                if m.mobile and m.land and not m.command then
                    seen = seen + m.land * (m.hp or 1) * math.pow(0.5, math.max(0, T.tick - (m.tick or T.tick)) / 300)
                    -- (the roster: each unit of their land army once, at its cost, the first time it is seen)
                    if not S.roster[id] then
                        S.roster[id] = true
                        S.rosterMass = (S.rosterMass or 0) + m.land
                    end
                end
                if m.air then air = true end
                if (not air) and m.tick == T.tick and m.unit and not m.unit.Dead and EntityCategoryContains(airFactory, m.unit) then air = true end
            end
        end
        local done = 0
        for _, f in st.factories do
            if not Gone(f) and f:GetFractionComplete() == 1 and EntityCategoryContains(categories.LAND, f) then done = done + 1 end
        end
        -- (the points in the cover with no extractor on them, a small map's engineers' first job)
        local free = 0
        if S.small then
            for _, s in Spots.mass do
                if R15MCovered(st, s.x, s.z) and (st.brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(s.x, s.z), 2, 'Ally') or 0) == 0
                    and (st.brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(s.x, s.z), 2, 'Enemy') or 0) == 0 then free = free + 1 end
            end
        end
        S.freeCover = free
        if (not S.air) and air then
            LOG(string.format('Reforged r15 army %d: %d:%02d: their aircraft seen', st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
        end
        S.ours, S.seen, S.air, S.landDone = ours, seen, air, done
        S.noAir, S.facWant = R15MNoAir(st), R15MFactories(st)
        -- (first: a small map's rules before the economy's own, to 6:00 and while the army is short of 1.2 times theirs
        -- seen, to R15M.firstUntil at the latest: no factory or extractor goes up and the factory clock passes the
        -- calculator's brake (eco/factories.lua, eco/upgrades.lua); dev2 with ecoLive took its only factory up at 3:15)
        S.first = S.small and (st.tick < R15MP(st, 'upto') or (S.behind and st.tick < R15MP(st, 'firstUntil'))) or false
        local was = S.behind
        -- (on a small map their army is what the roster holds less what we have destroyed, our own count (all kinds,
        -- so it errs low), when that is more than the map's memory: r15n SCMP_007 777 read 804 seen at 11:06 against
        -- the 5,504 that met our 3,623 at 11:24 and killed it all)
        local known = seen
        if S.small then
            local killed = st.brain:GetArmyStat('Enemies_MassValue_Destroyed', 0).Value or 0
            known = math.max(seen, (S.rosterMass or 0) - killed)
        end
        S.known = known
        S.behind = ours < R15MP(st, 'ratio') * known
        if S.behind and not was then S.behindTimes = (S.behindTimes or 0) + 1 end
        if st.tick - S.said >= 600 then
            S.said = st.tick
            LOG(string.format('Reforged r15 army %d: %d:%02d: land army %.0f, the enemy army seen %.0f, known %.0f (roster %.0f)%s; land factories %d; engineers %d; short of 1.2x %d times; the scout %s; the cover %.0f, %d points free in it; r12 gates refused for it %d',
                st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), ours, seen, known, S.rosterMass or 0, S.behind and ' (short)' or '', done,
                Count(st.engineers), S.behindTimes or 0, S.scoutDone and 'done' or (S.scout and 'out' or 'not yet'), R15MCoverR(st), S.freeCover or 0, S.gateRefused or 0))
        end
    end
    R15MScout(st, S)
    return S
end

-- [r25] once the small map's rules are off, the two armies' numbers kept fresh for eco/grow.lua's loan. 'behind' is put
-- back: command.lua R12Gate reads it without asking r15Small, and would hold the army within 70 of home
function R25MStep(st)
    local S, L = st.r15m, st.L
    if not (S and S.small) then return end
    if S.behind and not S.stuckLog then
        -- (an old fault, only logged: 'behind' stays true from here on, and with it the army near home)
        S.stuckLog = true
        LOG(string.format('Reforged r15 army %d: %d:%02d: the small map rules go off with the army short: it stays held near home', st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
    end
    if not (L.r25Loan or L.r25Tech or L.r25Pause) or not (st.eco and st.eco.grow) then return end
    local on = rawget(import('/moho64ui/reforged/eco/grow.lua'), 'On25')
    if not (on and on(st)) then return end
    local was = S.behind
    R15MStep(st)
    S.behind, S.first = was, false
end

-- a land factory's turn: no engineer while the army is short (but the first R15M.minEng), and on a small map from the
-- second factory to 6:00 two tanks per engineer
function R15MTurn(st, f, orders, engineers, early, engineerTurn)
    local S = st.r15m
    if not S then return early, engineerTurn end
    -- (round 50, r50Hands, eco/grow.lua: so many by the clock, the army short or not; every other turn a unit's from r50_tanks on)
    if st.L.r50Hands and S.small and engineers < import('/moho64ui/reforged/eco/grow.lua').HandsLeast(st) then
        return false, f == st.bpEngF or math.mod(orders, 2) == 0 or engineers < R15MP(st, 'engOpen')
    end
    if S.behind and engineers >= R15MP(st, 'minEng') then return false, false end
    -- (r15c: the first tanks at 2:30 to the Rush AI's at 1:30, its army 744 at 3:59 to our 435: on a small map the
    -- first factory too makes the tanks once R15M.engOpen engineers stand, the second factory or not)
    if S.small and st.tick < R15MP(st, 'upto') and ((S.landDone or 0) >= 2 or engineers >= R15MP(st, 'engOpen')) then
        -- (the engineers' factory keeps on to R15M.engOpen engineers, the extractors' builders)
        if f == st.bpEngF and engineers < R15MP(st, 'engOpen') then return false, true end
        -- (and to 6:00 no more than R15M.engMax: r15b, seed 777, had 15 at 5:59 to the Rush AI's 5, the energy at 0%
        -- to 4:00 with the engineers' builds drawing it and the mass store full)
        local turn = R15MP(st, 'engTurn')
        return false, math.mod(orders, turn) == turn - 1 and engineers < R15MP(st, 'engMax')
    end
    -- (after 6:00 on a small map at most R15M.engLate: r15d seed 4242 had 30 from 9:00 with no point free to build on)
    -- (one more for each free point in the cover, to R15M.engLateMax: r15o SCMP_007 had 8 to 19 extractors of 23 points
    -- in the cover at 150 and more as it grew, the Rush AI 40 to 56)
    if S.small and engineers >= math.min(R15MP(st, 'engLateMax'), R15MP(st, 'engLate') + (S.freeCover or 0)) then return false, false end
    return early, engineerTurn
end

local Allow
local function Build(st, eng, kind, id, x, z, holdTicks)
    -- (round 1, the core's levels: the budget's shares, defence and guard together)
    if (kind == 'defence' or kind == 'guard') and not Allow(st, 'defence', Fact(id).mass) then return false end
    if kind == 'power' and not Allow(st, 'power', Fact(id).mass) then return false end
    if st.L.bpArmy and (kind == 'strong' or kind == 'post' or kind == 'shore') and not Allow(st, 'fortified', Fact(id).mass) then return false end
    -- (round 15 M, r15Small: on a small map, extractors only within the commander's cover)
    if st.L.r15Small and kind == 'mex' and not R15MMexOk(st, x, z) then return false end
    IssueClearCommands({ eng })
    if st.L.r66Way then import('/moho64ui/reforged/eco/reclaim.lua').Way66(st, eng, x, z) end   -- (round 66: what lies beside the way)
    IssueBuildMobile({ eng }, Ground(x, z), id, {})
    if Trace and (st.tick < 2400 or (st.tick < 4200 and Fact(eng:GetUnitId()).command)) then
        LOG(string.format("Reforged AI trace %d: %s %s builds %s %s at %.0f,%.0f; mass %.0f%% +%.1f ask %.1f, energy %.0f%% +%.0f ask %.0f", st.tick,
            tostring(eng:GetEntityId()), eng:GetUnitId(), kind, id, x, z, st.massRatio * 100, st.massIn, st.massAsk, st.energyRatio * 100, st.energyIn, st.energyAsk))
    end
    local job = { kind = kind, id = id, x = x, z = z, tick = st.tick }
    table.insert(st.reserved, { kind = kind, x = x, z = z, size = Fact(id).size, untilTick = st.tick + holdTicks, eng = eng, job = job, cost = Fact(id).mass, energy = Fact(id).energy })
    eng.ReforgedJob = job
    if kind == 'power' and Fact(eng:GetUnitId()).command then st.acuPower = (st.acuPower or 0) + 1 end
    -- (the mass each kind of build has taken, for the status line's shares against M28's)
    st.spent[kind] = (st.spent[kind] or 0) + Fact(id).mass
    return true
end

-- (v3) the mass the builds under way still want: the cost of every reservation whose builder is still on it, less
-- what is already built where the structure stands (its fraction, read from the unit on the spot when there is one)
local function Outstanding(st)
    if st.outstandingTick == st.tick then return st.outstanding end
    local sum = 0
    for _, r in st.reserved do
        if r.cost and r.eng and not Gone(r.eng) and r.eng.ReforgedJob == r.job then
            local left = r.cost
            local there = st.brain:GetUnitsAroundPoint(categories.STRUCTURE, Ground(r.x, r.z), 1, 'Ally') or {}
            if there[1] and not Gone(there[1]) then left = r.cost * (1 - there[1]:GetFractionComplete()) end
            sum = sum + left
        end
    end
    -- (the upgrades under way too, what is left of each: they were never reservations, and two factory upgrades on a
    -- +27 income froze the extractors for three minutes)
    for _, list in { st.mexes, st.factories } do
        for _, u in list do
            if not Gone(u) and u:IsUnitState('Upgrading') then
                local up = Fact(u:GetUnitId()).up
                if up then
                    local progress = u.GetWorkProgress and u:GetWorkProgress() or 0
                    if type(progress) ~= 'number' then progress = 0 end
                    sum = sum + Fact(up).mass * (1 - progress)
                end
            end
        end
    end
    st.outstanding, st.outstandingTick = sum, st.tick
    return sum
end

-- whether the store and the next fifteen seconds of income cover the builds under way plus one more of `cost`
local function Affordable(st, cost)
    if not st.L.reclaim then return true end
    -- (the fields' levels go by the store, as M28 in effect plays and as the engine shares the income out: fifteen
    -- extractor upgrades under way put 13,500 mass in the budget's "outstanding", and with the store at 100% for
    -- three minutes no factory or generator could begin. Over half a store: anything. Over a fifth: what the store
    -- and twenty seconds of income cover. Under that: the cheap builds that pay back fastest, or when the income
    -- is not all spoken for)
    if st.L.fields then
        local stored = st.brain:GetEconomyStored('MASS')
        if st.massRatio >= 0.5 then return true end
        if st.massRatio >= 0.2 then return cost <= stored + st.massIn * 20 end
        return cost <= 100 or st.massIn > st.massAsk * 1.1
    end
    local budget = st.brain:GetEconomyStored('MASS') + st.massIn * 15
    return Outstanding(st) + cost <= budget
end

-- Round 1 against M28 (2026-12-02, plan step 2; the core's levels): one budget from our own income, in
-- place of schedules on M28's clock. A kind of build may take its share of all that was spent (st.spent, as the
-- status line prints it); extractors and the army are never refused, so the army takes the rest. Free in the first
-- four minutes and while the store is over 60%. Measured before: at 12:50 the army had 13% of the spend, defence and
-- guard 15%, upgrades 31%; between 11:00 and 11:55 defence and guard took 3,400 of 8,456, the army 1,124.
-- (round 2: the upgrades' share 20%, and the float's pass for them only over 85% of store: of 27,000 committed from
-- 5:30 to 10:05 the upgrades took 46% on the pass at 60%, the army 11%)
local kShares = { defence = 0.10, upgrades = 0.20, factory = 0.12, power = 0.22, engineers = 0.25, fortified = 0.08 }
Allow = function(st, kind, cost)
    if not st.L.scoredJobs then return true end
    -- (round 7: the economy built from M28's description sets its own pace; the old shares don't gate it)
    if st.L.m28eco then return true end
    if st.tick < 2400 or st.massRatio > (kind == 'upgrades' and (st.tick < 5400 and 2 or 0.85) or 0.6) then return true end
    if kind == 'power' and st.energyRatio < 0.3 then return true end
    local share = kShares[kind]
    if not share then return true end
    if kind == 'upgrades' and st.L.econ and st.tick >= 4800 then share = 0.45 end
    if kind == 'upgrades' and st.L.bpUp then share = 0.35 end
    -- (bp15: from 12:00, 45%. bp14's game (seed 777, start 1): "upgrades: its share" refused 5 to 48 times a minute from
    -- 14:00 to 18:00, our tier-2 extractors 10 to 13 while M28's went 14 to 40; the share counts the whole game's
    -- spending, and the first twelve minutes put next to nothing in upgrades)
    if kind == 'upgrades' and st.L.bpLate and st.tick >= 7200 then share = 0.45 end
    if kind == 'defence' and st.L.econ then share = 0.12 end
    local total = 0
    for _, v in st.spent do total = total + v end
    local mine, slack = st.spent[kind] or 0, 0
    if kind == 'defence' then mine, slack = (st.spent.defence or 0) + (st.spent.guard or 0), 250 end
    if kind == 'fortified' then mine, slack = (st.spent.strong or 0) + (st.spent.post or 0) + (st.spent.shore or 0), 300 end
    if kind == 'factory' and st.L.bpArmy then share = 0.2 end
    if mine + cost <= share * (total + cost) + slack then return true end
    return Why(st, kind .. ': its share')
end

-- ---------------------------------------------------------------------------------------------------------------
-- Engineers

local function NeedPower(st)
    -- (v3: the store is the buffer, as players use it: a generator when the store is draining against the demand
    -- averaged over the last seconds, or at once when it is nearly empty. Every build asks energy for itself, so a
    -- rule on the bare request chased its own tail: a traced opening built fourteen generators in four minutes with
    -- the mass at 0% and five extractors standing.)
    -- M28's own curve, read off its games: energy seven to twelve times its mass income, the store let fall to 4% at
    -- two minutes while generators go up fast, and the mass store never at 0%. So: power to the larger of the
    -- demand and seven times the mass income, never while the mass is stalled unless the energy is nearly gone.
    if st.L.reclaim then
        -- (the engine's request is what gets through, understated in a stall: the demand is modelled instead, from
        -- what the builders and factories draw when all work, halved, which is where M28's curve runs)
        -- Hysteresis on the store (2026-12-01, after a day of rules that fit one run and broke the next, since a
        -- generator begun in a stall is itself slow): building begins when the store falls under half and goes on
        -- until it is over 85% with the income at the target. The target: the engine's own request, smoothed, a
        -- fifth over, outside a stall (inside one the request is throttled and the modelled demand stands in).
        local demand = st.energyRatio < 0.1 and (st.energyDemand or st.energyAsk) or (st.energyAskAvg or st.energyAsk)
        -- (and a floor on M28's clock, scaled to our base: +350 at five minutes rising 120 a minute to 1,600; the
        -- draw of the first upgrades and forty engineers arrives faster than small generators go up in a stall)
        local floor = 0
        if st.tick >= 3000 then floor = math.min(1600, (st.tick / 600) * 120 - 250) * math.min(1, Count(st.engineers) / 40) end
        local target = math.max(demand * 1.2 + 20, st.massIn * 6, floor)
        -- (the fields' levels: M28's own energy, read off a game: +580 at six minutes, +900 at seven, +1,400 at nine,
        -- +2,050 at ten, +3,000 at eleven, twelve to eighteen times its mass income; ours ran at 0% from minute seven
        -- to thirteen on a third of that, and every build, unit and upgrade crawled. The floor is 25 x minute², the
        -- target twelve times the mass income at least)
        if st.L.fields then
            local minute = st.tick / 600
            -- (the floor follows M28's curve only as far as the modelled demand goes: a floor of 2,500 at ten minutes
            -- against a demand of 1,300 was chased with sixty small generators, 4,500 mass, and no army)
            -- (M28's own: +600 at six minutes, +940 at eight, +1,990 at ten: 15 x minute² to eight minutes, 20 after)
            if minute >= 3 then floor = math.min(4000, (minute < 8 and 15 or 20) * minute * minute) end
            target = math.max(demand * 1.3 + 20, st.massIn * 10, floor)
            st.energyTarget = target
            -- (the first three minutes: a generator at a time, when the store is under half; the hydrocarbon plant
            -- 82 away is the first. Four small generators begun at 1:50 on +5 of mass put the store at 0% until 3:30
            -- and the second factory off to 4:30; M28 has two factories and seven extractors at three minutes)
            if st.tick < 1800 then
                -- (what the opening draws: forty a factory, ten an engineer, sixty the commander)
                local draw = 60 + 40 * (st.landFactories + st.airFactories) + 10 * Count(st.engineers)
                return st.energyRatio < 0.3 or st.energyIn < draw
            end
            -- (then by the store and the engine's own request, as M28 in effect plays, its energy store held at 55 to
            -- 77% all game: generators while the store is under 70%, until it is over 90% with the income a fifth
            -- over the request; and always up to the floor. The modelled demand gated the factories and upgrades for
            -- ten minutes with the energy store at 100%)
            -- (M28 holds +880 energy at seven minutes to our +460 with the same base, +2,000 at ten: twelve times its
            -- mass income, and never waits for the store to dip. Built towards the target whenever the mass store
            -- has a tenth in it)
            -- (round 1, plan step 3, the core's levels: power by need, the engine's request a quarter over and
            -- 50; begun under 60% of store with the income short, stopped over 85%. The floor and ten times the mass
            -- income had power at 24 to 26% of the spend at 5:30 to 7:20, the store full, our energy 17 times our
            -- mass income to M28's 7)
            if st.L.scoredJobs then
                -- (the plan's rule "a line under 10%: raise the factor first": the store sat at 0% at 10:05 and 12:50 on
                -- 1.25; and in a stall the engine's request is what gets through, understated, so the modelled demand
                -- stands in under 30%)
                local ask = st.energyAskAvg or st.energyAsk
                if st.energyRatio < 0.3 then ask = math.max(ask, (st.energyDemand or 0) * 0.8) end
                target = ask * 1.5 + 100
                -- (round 2, plan step 7 brought forward: power ahead, to nine tenths of the modelled draw of
                -- every builder and factory at work, built while the income is under it and the store under 90%. By
                -- need alone the store stood at 0% at 9:10 with +880 against a draw of 1,793)
                target = math.max(target, (st.energyDemand or 0) * 0.9)
                -- (round 3, plan step 4: twelve times the mass income over a minute, or 0.8 of the modelled draw)
                target = math.max(12 * (st.massInSlow or st.massIn), 0.8 * (st.energyDemand or 0))
                -- (bp15: from 12:00, 18 times the mass income: M28 runs 12 times at 17:00 and 19 to 20 from 20:00, its
                -- tier-2 and tier-3 extractors and upgrades drawing; ours stood at +1,800 to +2,250 from 14:00 to 18:00
                -- with the store at 0% in two minutes of four, on twelve times)
                if st.L.bpLate and st.tick >= 7200 then target = math.max(target, 18 * (st.massInSlow or st.massIn)) end
                -- (bp22 v3, the design rule: two power generators per land factory and three per air factory, 40 and 60
                -- a factory of tier 1, twice that at tier 2, four times at 3; and what else draws: 90 an upgrade under
                -- way, 10 an engineer, the shields', radars' and extractors' upkeep. Seed 4242, start 1: 22 factories on
                -- +1,340 at 14:58 (M28 19 on +3,040), the mass store at 58 to 75% from 10:59 to 14:58 for want of energy)
                if st.L.bpReclaimers then
                    local need = 60
                    for _, f in st.factories do
                        if not Gone(f) and (f:GetFractionComplete() == 1 or st.L.bpPowerAhead) then
                            local t = Fact(f:GetUnitId()).tech
                            local per = EntityCategoryContains(categories.AIR, f) and 60 or 40
                            need = need + per * (t == 3 and 4 or t == 2 and 2 or 1)
                            if f:IsUnitState('Upgrading') then need = need + 90 end
                        end
                    end
                    for _, m in st.mexes do
                        if not Gone(m) then
                            local t = Fact(m:GetUnitId()).tech
                            need = need + (t == 2 and 9 or t == 3 and 54 or 0)
                            if m:IsUnitState('Upgrading') then need = need + 90 end
                        end
                    end
                    need = need + 10 * Count(st.engineers) + 60 * st.brain:GetCurrentUnits(st.cats.shield) + 25 * st.brain:GetCurrentUnits(st.cats.radar)
                    -- (round 6 step E, v35: an outbound builder at work draws about 30 a second: 20 or 30 a builder)
                    if st.L.r6Outbound and string.sub(st.L.r6Outbound, 1, 3) == 'v35' then
                        local per = (st.L.r6Outbound == 'v35b') and 30 or 20
                        for _, e in st.engineers do
                            if not Gone(e) and e.ReforgedBP == 'out' then need = need + per - 10 end
                        end
                    end
                    if st.L.bpPowerAhead then
                        -- (the factories ordered and not yet begun: 40 each, 60 an air factory)
                        for _, r in st.reserved do
                            if (r.kind == 'factory' or (st.L.r6Site2 and r.kind == 'expand')) and r.eng and not Gone(r.eng) and r.eng.ReforgedJob == r.job then
                                local there = st.brain:GetUnitsAroundPoint(categories.FACTORY, Ground(r.x, r.z), 1, 'Ally') or {}
                                if not there[1] then need = need + ((r.job.id and Fact(r.job.id).air) and 60 or 40) end
                            end
                        end
                        need = need * 1.2
                    end
                    st.gensNeed = need
                    target = math.max(target, need)
                end
                -- (round 6 step 1: at least 15% over what is asked, smoothed)
                if st.L.r6Energy then target = math.max(target, 1.15 * (st.energyAskAvg or st.energyAsk)) end
                st.energyTarget = target
                if st.energyRatio < 0.3 then return true end
                if st.energyRatio >= 0.9 then return false end
                return st.energyIn < target
            end
            local income = st.massInAvg or st.massIn
            target = math.max((st.energyAskAvg or st.energyAsk) * 1.3 + 50, income * 10, floor)
            st.energyTarget = target
            if st.energyRatio < 0.3 then return true end
            if st.energyIn < target * 0.9 then return st.massRatio > 0.1 end
            return false
        end
        st.energyTarget = target
        if st.energyRatio < 0.15 then return true end
        if st.energyRatio > 0.85 and st.energyIn >= target then
            st.powerOn = false
            return false
        end
        if st.energyRatio < 0.5 or (st.energyRatio < 0.85 and st.powerOn) then
            st.powerOn = true
            return st.massRatio > 0.08 or st.energyRatio < 0.3
        end
        return false
    end
    -- (2026-12-06, the AI matrix: Intermediate built no extractor in 6 games of 10, the live game's too. With the mass
    -- at nothing, every build half done asks energy, so "the income under the request" held with the store full, and
    -- the commander and every engineer built generators all game. A mass stall with energy in store wants extractors,
    -- not more power. (A rule "no generator over 90% of store" was tried with it and taken out: the store starts
    -- full, so the opening built no generator and the energy stood at 0% from 1:30 to 5:00))
    if st.massRatio < 0.05 and st.energyRatio >= 0.3 then return false end
    return st.energyIn < st.energyAsk * 1.25 + 20 or st.energyRatio < 0.3 or st.energyIn < st.massIn * 10 + 20
end

-- (round 6 step 1) a place touching one of our land or air factories within 120 of home (the adjacency bonus: a
-- generator beside a factory lowers its energy use), the oldest factory first; nil when none is free
local function Adjacent(st, id)
    local size = Fact(id).size
    local list = {}
    for _, f in st.factories do
        if not Gone(f) and f:GetFractionComplete() == 1 and not EntityCategoryContains(categories.NAVAL, f) then
            local fx, fz = PosOf(f)
            if Dist(fx, fz, st.x, st.z) < 120 then table.insert(list, { x = fx, z = fz, s = Fact(f:GetUnitId()).size, id = tostring(f:GetEntityId()) }) end
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    for _, t in list do
        local h = (t.s + size) / 2
        local half = math.floor(t.s / 2)
        for k = -half, half, size do
            for _, off in { { h, k }, { -h, k }, { k, h }, { k, -h } } do
                local x, z = t.x + off[1], t.z + off[2]
                if Free(st, id, x, z, size) then return x, z end
            end
        end
    end
    return nil
end

-- ---------------------------------------------------------------------------------------------------------------
-- Adjacency (flag `adj`, 2026-12-04; reported: the AI used no adjacency bonuses at all, to be
-- fixed first). The game gives a bonus to a building that touches another of the right kind (its scripts'
-- OnAdjacentTo, the blueprint's Adjacency list; the engine calls it when two finished structures' skirts touch).
-- The ones worth the AI's while, by the game's own buffs: mass storage beside an extractor (+12.5% of its mass each,
-- four sides), a tier-2 or tier-3 generator beside a factory (its build energy -12.5% or -18.75% each; a tier-1 one
-- only about -2%), an energy storage beside a generator (its output up). Nothing is read from the buff tables here:
-- only where to stand. An air factory's units lift off, so it may be ringed. A land factory's units leave by its
-- roll-off points: only the sides they are not on take a building, and nothing stands in any land factory's way out
-- (the strip in front of each such side). The first panel (adj, 2026-12-04) put generators on every side but the
-- exit: they filled the 2-wide lanes the base is laid out with and stood in the next factory's way out; at 10:05 in
-- seed 3 start 1, 33 engineers against 45, 6 land factories against 9, 13 land units against 33.

-- the sides ('e', 'w', 's', 'n') a factory's units leave by (its blueprint's roll-off points, in its own frame: the
-- AI's buildings are never turned)
local function AdjExits(f)
    local sides = {}
    if EntityCategoryContains(categories.AIR, f) then return sides end
    local phys = f:GetBlueprint().Physics or {}
    for _, p in (phys.RollOffPoints or {}) do
        local px, pz = p.X or 0, p.Z or 0
        if math.abs(px) >= math.abs(pz) then
            if px > 0 then sides.e = true else sides.w = true end
        else
            if pz > 0 then sides.s = true else sides.n = true end
        end
    end
    return sides
end

-- the sides of factory f a building may not touch: none of an air factory's; a land factory's ways out (the UEF land
-- factory leaves by east and west, so north and south take buildings; all four when its blueprint names none)
local function AdjSkip(f)
    if EntityCategoryContains(categories.AIR, f) then return {} end
    local exits = AdjExits(f)
    for side in exits do return exits end
    return { e = true, w = true, s = true, n = true }
end

-- whether a building of `size` at (x, z) would stand in the way out of one of our land factories: the strip in
-- front of each side its units leave by, 10 deep and 2 wider than the factory on each hand
local function AdjInExit(st, x, z, size)
    local half = size / 2
    for _, f in st.factories do
        if not Gone(f) and not EntityCategoryContains(categories.AIR, f) then
            local fx, fz = PosOf(f)
            local fh = Fact(f:GetUnitId()).size / 2
            for side in AdjExits(f) do
                local x0, x1, z0, z1
                if side == 'e' then x0, x1, z0, z1 = fx + fh, fx + fh + 10, fz - fh - 2, fz + fh + 2
                elseif side == 'w' then x0, x1, z0, z1 = fx - fh - 10, fx - fh, fz - fh - 2, fz + fh + 2
                elseif side == 's' then x0, x1, z0, z1 = fx - fh - 2, fx + fh + 2, fz + fh, fz + fh + 10
                else x0, x1, z0, z1 = fx - fh - 2, fx + fh + 2, fz - fh - 10, fz - fh end
                if x + half > x0 and x - half < x1 and z + half > z0 and z - half < z1 then return true end
            end
        end
    end
    return false
end

-- the places where a building of blueprint `id` touches unit `u` on its free sides, in a fixed order: each side's
-- middle first, then along it. `skip` names sides to leave out
local function AdjSpots(u, id, skip)
    local ux, uz = PosOf(u)
    local us, size = Fact(u:GetUnitId()).size, Fact(id).size
    local h = (us + size) / 2
    local reach = math.max(0, (us - size) / 2)
    local along = { 0 }
    local k = size
    while k <= reach do
        table.insert(along, k)
        table.insert(along, -k)
        k = k + size
    end
    local out = {}
    for _, a in along do
        if not skip.e then table.insert(out, { x = ux + h, z = uz + a }) end
        if not skip.w then table.insert(out, { x = ux - h, z = uz + a }) end
        if not skip.s then table.insert(out, { x = ux + a, z = uz + h }) end
        if not skip.n then table.insert(out, { x = ux + a, z = uz - h }) end
    end
    return out
end

-- a place for generator `id` touching one of our finished land or air factories within 150 of home: air factories
-- first (their units ask the most energy), then the highest tier, then the oldest; nil when none is free
local function AdjPower(st, id)
    local list = {}
    for _, f in st.factories do
        if not Gone(f) and f:GetFractionComplete() == 1 and not EntityCategoryContains(categories.NAVAL, f) then
            local fx, fz = PosOf(f)
            if Dist(fx, fz, st.x, st.z) < 150 then
                table.insert(list, { f = f, air = EntityCategoryContains(categories.AIR, f) and 1 or 0,
                    tech = Fact(f:GetUnitId()).tech, id = f:GetEntityId() })
            end
        end
    end
    table.sort(list, function(a, b)
        if a.air ~= b.air then return a.air > b.air end
        if a.tech ~= b.tech then return a.tech > b.tech end
        return a.id < b.id
    end)
    local size = Fact(id).size
    local guard, counted = st.L.r17AdjAll or st.L.r17AdjGuard, false
    for _, t in list do
        for _, p in AdjSpots(t.f, id, AdjSkip(t.f)) do
            if Free(st, id, p.x, p.z, size) and not AdjInExit(st, p.x, p.z, size) then
                if (not guard) or R17Clear(st, p.x, p.z, size) then return p.x, p.z end
                -- ([r17-2b] r17AdjGuard's count: a place refused for our units on it, the first of a call)
                if st.L.r17AdjGuard and not counted then st.r17GPow = (st.r17GPow or 0) + 1 counted = true end
            end
        end
    end
    return nil
end

-- a place for energy storage `id` touching our generator of the most output within 150 of home (not the
-- hydrocarbon's, which stands on its marker in the open); nil when none is free
local function AdjEStorage(st, id)
    local list = {}
    for _, g in (st.brain:GetListOfUnits(categories.STRUCTURE * categories.ENERGYPRODUCTION - categories.HYDROCARBON, false) or {}) do
        if not Gone(g) and g:GetFractionComplete() == 1 then
            local gx, gz = PosOf(g)
            if Dist(gx, gz, st.x, st.z) < 150 then
                table.insert(list, { g = g, e = Fact(g:GetUnitId()).energy, id = g:GetEntityId() })
            end
        end
    end
    table.sort(list, function(a, b)
        if a.e ~= b.e then return a.e > b.e end
        return a.id < b.id
    end)
    local size = Fact(id).size
    local guard, counted = st.L.r17AdjAll or st.L.r17AdjGuard, false
    for _, t in list do
        for _, p in AdjSpots(t.g, id, {}) do
            if Free(st, id, p.x, p.z, size) and not AdjInExit(st, p.x, p.z, size) then
                if (not guard) or R17Clear(st, p.x, p.z, size) then return p.x, p.z end
                -- ([r17-2b] r17AdjGuard's count: a place refused for our units on it, the first of a call)
                if st.L.r17AdjGuard and not counted then st.r17GPow = (st.r17GPow or 0) + 1 counted = true end
            end
        end
    end
    return nil
end

-- [r17-2b] (r17AdjAll, the lower levels) a place for generator `id` beside our buildings, as the development line's
-- eco/power.lua places every generator (PlaceGen's anchors): the commander's beside the land factories, then the air
-- ones; an engineer's beside the air factories, the radars and the missile defences, then the land factories; each
-- list oldest first, the first six buildings within 150 of home; on the sides where the game gives the bonus (AdjSpots),
-- never on or in front of a land factory's way out (AdjSkip, AdjInExit). nil when none is free
local function R17AdjPower(st, eng, id)
    local cmd = Fact(eng:GetUnitId()).command
    local land, air, other = {}, {}, {}
    local function eid(u) return tonumber(tostring(u:GetEntityId())) or 0 end
    for _, f in st.factories do
        if not Gone(f) and f:GetFractionComplete() == 1 and not EntityCategoryContains(categories.NAVAL, f) then
            local fx, fz = PosOf(f)
            if Dist(fx, fz, st.x, st.z) < 150 then
                table.insert(EntityCategoryContains(categories.AIR, f) and air or land, { u = f, eid = eid(f) })
            end
        end
    end
    if not cmd then
        for _, cat in { st.cats.radar, st.cats.tmd } do
            for _, u in (st.brain:GetListOfUnits(cat, false) or {}) do
                if not Gone(u) and u:GetFractionComplete() == 1 then
                    local ux, uz = PosOf(u)
                    if Dist(ux, uz, st.x, st.z) < 150 then table.insert(other, { u = u, eid = eid(u) }) end
                end
            end
        end
    end
    local function byEid(a, b) return a.eid < b.eid end
    table.sort(land, byEid)
    table.sort(air, byEid)
    table.sort(other, byEid)
    local size = Fact(id).size
    local n = 0
    for _, list in (cmd and { land, air } or { air, other, land }) do
        for _, r in list do
            n = n + 1
            if n > 6 then return nil end
            local skip = EntityCategoryContains(categories.FACTORY, r.u) and AdjSkip(r.u) or {}
            for _, p in AdjSpots(r.u, id, skip) do
                if Free(st, id, p.x, p.z, size) and not AdjInExit(st, p.x, p.z, size) and R17Clear(st, p.x, p.z, size) then return p.x, p.z end
            end
        end
    end
    return nil
end

-- Adjacency for every structure (requested: every structure placed with adjacency
-- in mind, wherever reasonable, and done with care). What touching earns is
-- read from the game's own tables while it runs: a blueprint's Adjacency names a list in /lua/sim/AdjacencyBuffs.lua,
-- each buff there (the global Buffs) names the categories it reaches ('STRUCTURE SIZE16') and what it changes
-- (Affects: EnergyActive, MassActive, EnergyMaintenance, EnergyProduction, MassProduction; weapon energy and rate of
-- fire are left out). The worth of a pair is what the giver's buffs change of the taker's flows a second, in mass
-- (energy at 20 to 1): a factory's flows while it builds are its build rate times what units ask a second of build
-- (energy 1.2, an air factory's 3.5; mass 0.2, the units' costs over their build times), the rest its blueprint's
-- upkeep and production. A place is worth the sum over every finished building of ours it touches (the engine's
-- rule: the skirts' edges within 1, the shorter side within the longer), both ways.
local kAdjEnergyPerMass = 20
local kAdjMin = 0.05            -- mass a second: below it touching is not worth a step (a tier-1 generator by a land factory)
local AdjListsMod               -- the module of /lua/sim/AdjacencyBuffs.lua (false when it cannot be read)
local AdjGives = {}             -- blueprint -> the buffs it gives: { cats = { tokens }, aff = { name = Add } }
local AdjCats = {}              -- blueprint -> its categories as a set
local AdjFlow = {}              -- blueprint -> its flows a second (the affected names)
local AdjPair = {}              -- giver .. '>' .. taker -> worth in mass a second

local function AdjCatSet(id)
    local c = AdjCats[id]
    if c then return c end
    c = {}
    local bp = GetUnitBlueprintByName(id) or {}
    for _, k in (bp.Categories or {}) do c[k] = true end
    AdjCats[id] = c
    return c
end

local function AdjGivesOf(id)
    local g = AdjGives[id]
    if g then return g end
    g = {}
    local bp = GetUnitBlueprintByName(id) or {}
    local listName = bp.Adjacency
    if type(listName) == 'string' and listName ~= '' then
        if AdjListsMod == nil then
            local ok, m = pcall(import, '/lua/sim/AdjacencyBuffs.lua')
            AdjListsMod = ok and type(m) == 'table' and m or false
        end
        -- (rawget: a mod's building may name a list that is not there, and asking the module for it is an error: BlackOps
        -- Unleashed's storages stopped every search for a building place near them, 803 times in 25 minutes)
        local names = AdjListsMod and rawget(AdjListsMod, listName)
        local buffs = rawget(_G, 'Buffs')
        if type(names) == 'table' and type(buffs) == 'table' then
            for _, name in names do
                local def = buffs[name]
                if type(def) == 'table' and type(def.EntityCategory) == 'string' and type(def.Affects) == 'table' then
                    local cats = {}
                    for tok in string.gfind(def.EntityCategory, '[%w_]+') do table.insert(cats, tok) end
                    local aff = {}
                    for k, v in def.Affects do
                        if type(v) == 'table' and type(v.Add) == 'number' then aff[k] = v.Add end
                    end
                    table.insert(g, { cats = cats, aff = aff })
                end
            end
        end
    end
    AdjGives[id] = g
    return g
end

local function AdjFlowOf(id)
    local f = AdjFlow[id]
    if f then return f end
    local bp = GetUnitBlueprintByName(id) or {}
    local e = bp.Economy or {}
    local c = AdjCatSet(id)
    local rate = (c.FACTORY and e.BuildRate) or 0
    f = {
        EnergyActive = rate * (c.AIR and 3.5 or 1.2),
        MassActive = rate * 0.2,
        EnergyMaintenance = e.MaintenanceConsumptionPerSecondEnergy or 0,
        EnergyProduction = e.ProductionPerSecondEnergy or 0,
        MassProduction = e.ProductionPerSecondMass or 0,
    }
    AdjFlow[id] = f
    return f
end

-- what giver's buffs are worth to taker, mass a second
local function AdjWorth(giver, taker)
    local key = giver .. '>' .. taker
    local w = AdjPair[key]
    if w then return w end
    w = 0
    local cats, flow = AdjCatSet(taker), AdjFlowOf(taker)
    for _, b in AdjGivesOf(giver) do
        local all = true
        for _, tok in b.cats do if not cats[tok] then all = false end end
        if all then
            for k, add in b.aff do
                local v = flow[k]
                if v and v > 0 then
                    local gain = math.abs(add) * v
                    if k == 'MassActive' or k == 'MassProduction' then w = w + gain else w = w + gain / kAdjEnergyPerMass end
                end
            end
        end
    end
    AdjPair[key] = w
    return w
end

-- two squares touching by the engine's rule
local function AdjTouch(ax, az, as, bx, bz, bs)
    local ah, bh = as / 2, bs / 2
    if math.abs((ax - ah) - (bx + bh)) < 1 or math.abs((ax + ah) - (bx - bh)) < 1 then
        return (bz - bh <= az - ah and az + ah <= bz + bh) or (az - ah <= bz - bh and bz + bh <= az + ah)
    end
    if math.abs((az - ah) - (bz + bh)) < 1 or math.abs((az + ah) - (bz - bh)) < 1 then
        return (bx - bh <= ax - ah and ax + ah <= bx + bh) or (ax - ah <= bx - bh and bx + bh <= ax + ah)
    end
    return false
end

-- the sides a land factory of blueprint id leaves by (its roll-off points), before it stands
local function AdjExitsBp(id)
    local sides = {}
    if AdjCatSet(id).AIR then return sides end
    local bp = GetUnitBlueprintByName(id) or {}
    for _, p in ((bp.Physics or {}).RollOffPoints or {}) do
        local px, pz = p.X or 0, p.Z or 0
        if math.abs(px) >= math.abs(pz) then
            if px > 0 then sides.e = true else sides.w = true end
        else
            if pz > 0 then sides.s = true else sides.n = true end
        end
    end
    return sides
end

-- our finished structures, with their places, once a tick
local function AdjStructures(st)
    if st.adjListTick == st.tick and st.adjList then return st.adjList end
    local list = {}
    for _, u in (st.brain:GetListOfUnits(categories.STRUCTURE, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() == 1 then
            local x, z = PosOf(u)
            local uid = u:GetUnitId()
            table.insert(list, { u = u, id = uid, x = x, z = z, s = Fact(uid).size, eid = u:GetEntityId() })
        end
    end
    st.adjList, st.adjListTick = list, st.tick
    return list
end

AdjBest = function(st, id, cx, cz, reach, clear)
    -- ([r17-2b] `clear`: a test of the place that must pass too, given by r17AdjAll's FindPlace only, R17Clear)
    local size = Fact(id).size
    local mine = AdjCatSet(id)
    if not mine.STRUCTURE then return nil end
    local all = AdjStructures(st)
    -- the buildings worth touching within reach (both ways), and every building near enough to touch a place
    local near, hosts = {}, {}
    for _, t in all do
        if math.abs(t.x - cx) <= reach + t.s and math.abs(t.z - cz) <= reach + t.s then
            table.insert(near, t)
            if AdjWorth(id, t.id) + AdjWorth(t.id, id) > 0 then table.insert(hosts, t) end
        end
    end
    if not hosts[1] then return nil end
    local isLandFactory = mine.FACTORY and not mine.AIR
    local myExits = isLandFactory and AdjExitsBp(id) or nil
    local best, bestW, bestD, bx, bz
    for _, t in hosts do
        local skip = AdjCatSet(t.id).FACTORY and AdjSkip(t.u) or {}
        for _, p in AdjSpots(t.u, id, skip) do
            local d = Dist(p.x, p.z, cx, cz)
            if d <= reach then
                local w = 0
                local blocked = false
                for _, o in near do
                    if AdjTouch(p.x, p.z, size, o.x, o.z, o.s) then
                        w = w + AdjWorth(id, o.id) + AdjWorth(o.id, id)
                        -- (a land factory placed here keeps its own ways out free of buildings)
                        if myExits then
                            local dx, dz = o.x - p.x, o.z - p.z
                            local side
                            if math.abs(dx) >= math.abs(dz) then side = dx > 0 and 'e' or 'w' else side = dz > 0 and 's' or 'n' end
                            if myExits[side] then blocked = true end
                        end
                    end
                end
                -- (and nothing of ours stands in the strip in front of its ways out, 10 deep)
                if myExits and not blocked then
                    local fh = size / 2
                    for side in myExits do
                        local x0, x1, z0, z1
                        if side == 'e' then x0, x1, z0, z1 = p.x + fh, p.x + fh + 10, p.z - fh - 2, p.z + fh + 2
                        elseif side == 'w' then x0, x1, z0, z1 = p.x - fh - 10, p.x - fh, p.z - fh - 2, p.z + fh + 2
                        elseif side == 's' then x0, x1, z0, z1 = p.x - fh - 2, p.x + fh + 2, p.z + fh, p.z + fh + 10
                        else x0, x1, z0, z1 = p.x - fh - 2, p.x + fh + 2, p.z - fh - 10, p.z - fh end
                        for _, o in near do
                            local oh = o.s / 2
                            if o.x + oh > x0 and o.x - oh < x1 and o.z + oh > z0 and o.z - oh < z1 then blocked = true end
                        end
                    end
                end
                if not blocked and w >= kAdjMin and ((not bestW) or w > bestW + 0.001 or (math.abs(w - bestW) <= 0.001 and d < bestD)) then
                    if Free(st, id, p.x, p.z, size) and not AdjInExit(st, p.x, p.z, size) and ((not clear) or clear(st, p.x, p.z, size)) then
                        best, bestW, bestD, bx, bz = true, w, d, p.x, p.z
                    end
                end
            end
        end
    end
    if not best then return nil end
    st.adjPlaced = (st.adjPlaced or 0) + 1
    st.adjWorth = (st.adjWorth or 0) + bestW
    return bx, bz
end

-- ---------------------------------------------------------------------------------------------------------------
-- (round 6, task R, plan item 5a: the economy forecast. The army's economy now (stored, capacities, production, upkeep,
-- the reclaim of the last 30 s) and every build under way (its builders' rates, what it asks a second, what is left,
-- what it adds when it stands) run forward by ReforgedFast.EcoForecast, the engine's C++ of the rules the calculator
-- measured (tools/eco_calc), or the same loop in Lua on an engine without it)
local function R6Num(u, m)
    local f = u[m]
    if not f then return 0 end
    local ok, v = pcall(f, u)
    if ok and type(v) == 'number' then return v end
    return 0
end
function R6EcoState(st)
    if st.r6EcoTick == st.tick and st.r6Eco then return st.r6Eco end
    local brain = st.brain
    local s = { m = brain:GetEconomyStored('MASS'), e = brain:GetEconomyStored('ENERGY'), pm = 0, pmu = 0, pe = 0, up = 0, jobs = {} }
    local rm, re = brain:GetEconomyStoredRatio('MASS'), brain:GetEconomyStoredRatio('ENERGY')
    s.cm = (rm > 0.01) and s.m / rm or (st.r6Cm or 650)
    s.ce = (re > 0.01) and s.e / re or (st.r6Ce or 4000)
    st.r6Cm, st.r6Ce = s.cm, s.ce
    local groups, order = {}, {}
    for _, u in (brain:GetListOfUnits(categories.ALLUNITS - categories.WALL, false) or {}) do
        if not Gone(u) then
            local bp = u:GetBlueprint()
            local eco = bp.Economy or {}
            if u:GetFractionComplete() >= 1 then
                local upgrading = u:IsUnitState('Upgrading')
                local pm = upgrading and (eco.ProductionPerSecondMass or 0) or R6Num(u, 'GetProductionPerSecondMass')
                local pe = upgrading and (eco.ProductionPerSecondEnergy or 0) or R6Num(u, 'GetProductionPerSecondEnergy')
                local upk = (u.IsPaused and u:IsPaused()) and 0 or (eco.MaintenanceConsumptionPerSecondEnergy or 0)
                if upk > 0 and pm > 0 then s.pmu = s.pmu + pm else s.pm = s.pm + pm end
                s.pe = s.pe + pe
                s.up = s.up + upk
                local fu = u.GetFocusUnit and u:GetFocusUnit()
                if fu and not fu.Dead and fu ~= u and fu:GetFractionComplete() < 1 and not (u.IsPaused and u:IsPaused()) then
                    local id = fu:GetEntityId()
                    local g = groups[id]
                    if not g then
                        g = { u = fu, br = 0, from = upgrading and u or nil, factory = EntityCategoryContains(categories.FACTORY, u) and not upgrading, mobile = EntityCategoryContains(categories.MOBILE, u) }
                        groups[id] = g
                        table.insert(order, id)
                    end
                    g.br = g.br + R6Num(u, 'GetBuildRate')
                end
            end
        end
    end
    table.sort(order, function(a, b) return tostring(a) < tostring(b) end)
    for _, id in order do
        local g = groups[id]
        local bp = g.u:GetBlueprint()
        local e = bp.Economy or {}
        local t = math.max(1, e.BuildTime or 1)
        local job = { m = (e.BuildCostMass or 0) * g.br / t, e = (e.BuildCostEnergy or 0) * g.br / t, dF = g.br / t / 10,
            left = 1 - g.u:GetFractionComplete(), at = 0, ym = e.ProductionPerSecondMass or 0, ye = e.ProductionPerSecondEnergy or 0,
            yu = e.MaintenanceConsumptionPerSecondEnergy or 0, ycm = e.StorageMass or 0, yce = e.StorageEnergy or 0, bp = bp.BlueprintId,
            again = g.factory and 20 or (g.mobile and 60 or 0) }
        if g.from then
            local f = g.from:GetBlueprint().Economy or {}
            job.ym = job.ym - (f.ProductionPerSecondMass or 0)
            job.ye = job.ye - (f.ProductionPerSecondEnergy or 0)
            job.yu = job.yu - (f.MaintenanceConsumptionPerSecondEnergy or 0)
            job.ycm, job.yce = job.ycm - (f.StorageMass or 0), job.yce - (f.StorageEnergy or 0)
        end
        table.insert(s.jobs, job)
    end
    -- (the reclaim of the last 30 s, as mass coming in that no producer makes)
    st.r6RecHist = st.r6RecHist or {}
    local rec = brain:GetArmyStat('Economy_Reclaimed_Mass', 0.0).Value or 0
    table.insert(st.r6RecHist, { st.tick, rec })
    while table.getn(st.r6RecHist) > 1 and st.tick - st.r6RecHist[1][1] > 300 do table.remove(st.r6RecHist, 1) end
    local h0 = st.r6RecHist[1]
    if h0 and st.tick > h0[1] then s.pm = s.pm + (rec - h0[2]) / ((st.tick - h0[1]) / 10) end
    st.r6Eco, st.r6EcoTick = s, st.tick
    return s
end
-- the same loop as the engine's, for an engine without it
local function R6ForecastLua(s, ticks)
    local m, e, cm, ce, pm, pmu, pe, up = s.m, s.e, s.cm, s.ce, s.pm, s.pmu, s.pe, s.up
    local jobs = {}
    for i, j in s.jobs do jobs[i] = { m = j.m, e = j.e, dF = j.dF, left = j.left, at = j.at or 0, ym = j.ym, ye = j.ye, yu = j.yu, ycm = j.ycm, yce = j.yce, finish = -1, again = j.again or 0 } end
    local out = { finish = {}, stallE = 0, firstE = -1, stallM = 0, firstM = -1, capM = 0 }
    local sPrev = 1
    for t = 1, ticks do
        local reqM, reqE = 0, up * 0.1
        for _, b in jobs do if not b.over and t >= b.at then reqM = reqM + b.m * 0.1 reqE = reqE + b.e * 0.1 end end
        local inE = pe * 0.1
        local effE = reqE > 0 and math.min(1, (e + inE) / reqE) or 1
        local inM = pm * 0.1 + pmu * effE * 0.1
        local effM = reqM > 0 and math.min(1, (m + inM) / reqM) or 1
        local sh = math.min(effM, effE)
        local spendM, spendE = 0, up * 0.1 * effE
        for _, b in jobs do
            if not b.over and t >= b.at then
                spendM = spendM + b.m * 0.1 * sh
                spendE = spendE + b.e * 0.1 * sh
                b.left = b.left - b.dF * ((t == b.at) and 1 or sPrev)
                if b.left <= 0 then
                    if b.finish < 0 then
                        b.finish = t
                        pe = pe + b.ye
                        if b.yu > 0 then pmu = pmu + b.ym up = up + b.yu else pm = pm + b.ym end
                        cm, ce = cm + b.ycm, ce + b.yce
                    end
                    if b.again > 0 then b.left = 1 b.at = t + b.again else b.over = true end
                end
            end
        end
        sPrev = sh
        if effE < 0.999 then out.stallE = out.stallE + 1 if out.firstE < 0 then out.firstE = t end end
        if effM < 0.999 then out.stallM = out.stallM + 1 if out.firstM < 0 then out.firstM = t end end
        m, e = m + inM - spendM, e + inE - spendE
        if m >= cm then if inM > spendM then out.capM = out.capM + 1 end m = cm end
        if e > ce then e = ce end
        if m < 0 then m = 0 end
        if e < 0 then e = 0 end
    end
    for i, b in jobs do out.finish[i] = b.finish end
    out.m, out.e = m, e
    return out
end
function R6Forecast(s, ticks)
    if ReforgedFast and ReforgedFast.EcoForecast then return ReforgedFast.EcoForecast(s, ticks) end
    return R6ForecastLua(s, ticks)
end
-- the forecast with the builds as they are, 90 s (cached for the tick)
function R6Base(st)
    if st.r6BaseTick == st.tick and st.r6BaseF then return st.r6BaseF end
    st.r6BaseF, st.r6BaseTick = R6Forecast(R6EcoState(st), 900), st.tick
    return st.r6BaseF
end
-- a build to be begun: its builder's rate, the blueprint, begun 'at' ticks from now; what it asks and adds
function R6Job(bpId, br, at, from)
    local bp = __blueprints[bpId]
    local e = (bp and bp.Economy) or {}
    local t = math.max(1, e.BuildTime or 1)
    local job = { m = (e.BuildCostMass or 0) * br / t, e = (e.BuildCostEnergy or 0) * br / t, dF = br / t / 10, left = 1, at = at or 0,
        ym = e.ProductionPerSecondMass or 0, ye = e.ProductionPerSecondEnergy or 0, yu = e.MaintenanceConsumptionPerSecondEnergy or 0,
        ycm = e.StorageMass or 0, yce = e.StorageEnergy or 0, bp = bpId }
    if from then
        local f = (__blueprints[from] or {}).Economy or {}
        job.ym = job.ym - (f.ProductionPerSecondMass or 0)
        job.ye = job.ye - (f.ProductionPerSecondEnergy or 0)
        job.yu = job.yu - (f.MaintenanceConsumptionPerSecondEnergy or 0)
    end
    return job
end
-- the gate: begin this build now only if the 90 s ahead with it shows no energy shortage and no build under way finishing
-- over 5 s later; or when mass would reach its cap without it (let the best held build go). nil: already short of
-- energy, the old rule decides (the review: inside a shortage the forecast is not trusted)
function R6Gate(st, job, what)
    if st.energyRatio < 0.05 and (st.energyIn or 0) < (st.energyAsk or 0) then
        st.r6GateOld = (st.r6GateOld or 0) + 1
        return nil
    end
    local s = R6EcoState(st)
    local base = R6Base(st)
    local with = { m = s.m, e = s.e, cm = s.cm, ce = s.ce, pm = s.pm, pmu = s.pmu, pe = s.pe, up = s.up, jobs = {} }
    for i, j in s.jobs do with.jobs[i] = j end
    table.insert(with.jobs, job)
    local f = R6Forecast(with, 900)
    local delay = 0
    for i = 1, table.getn(s.jobs) do
        local a, b = base.finish[i], f.finish[i]
        if a >= 0 then delay = math.max(delay, (b >= 0) and (b - a) or (900 - a)) end
    end
    local pred = f.finish[table.getn(with.jobs)]
    -- (for the log only: past the 90 s, how long it takes, up to 5 minutes)
    if pred < 0 then
        local long = R6Forecast(with, 3000)
        pred = long.finish[table.getn(with.jobs)]
    end
    local ok = f.stallE == 0 and delay <= 50
    local why = ok and 'ok' or (f.stallE > 0 and 'energy short' or 'delays others')
    if not ok and base.capM > 0 and f.stallE == 0 then ok, why = true, 'mass to its cap' end
    st.r6Gate = st.r6Gate or {}
    st.r6Gate[why] = (st.r6Gate[why] or 0) + 1
    if Trace or st.L.r6GateLog then
        LOG(string.format("Reforged AI: army %d at %d:%02d: R6GATE %s %s: %s (energy short %d ticks, others %d ticks later, done in %s s)", st.index,
            math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), what or '', job.bp or '', why, f.stallE, delay, (pred and pred >= 0) and string.format('%.1f', pred / 10) or '-'))
    end
    return ok, pred
end

local function TryPower(st, eng, nearBase)
    -- (the fields' levels: power short of the target comes before the budget's other claims; upgrades and factories
    -- filled the budget to three times the store for ten minutes and no generator could begin)
    if st.L.fields and st.energyIn < (st.energyTarget or 0) * 0.9 then
        if st.brain:GetEconomyStored('MASS') + st.massIn * 10 < 75 then return Why(st, 'power: budget') end
    elseif st.L.reclaim and st.energyRatio > 0.15 and not Affordable(st, 75) then
        return Why(st, 'power: budget')
    end
    local atOnce = 2 + math.floor(Count(st.engineers) / 3)
    -- (v3: the generators under way are capped by the energy they will add against the shortfall, not by their
    -- number: a cap of one per 25 of shortfall let second-tier engineers queue twenty-two big ones, 11,000 energy
    -- for a shortfall of 500, and the mass of twenty factories went into them)
    if st.L.reclaim then
        local target = st.energyTarget or math.max((st.energyDemand or 0) * 1.15, st.massIn * 7)
        local shortfall = math.max(60, target - st.energyIn)   -- (at least a few small ones while the store falls)
        if st.energyRatio < 0.15 then shortfall = shortfall + 200 end
        local coming = 0
        for _, r in st.reserved do
            if r.kind == 'power' and r.eng and not Gone(r.eng) and r.eng.ReforgedJob == r.job then coming = coming + (r.energy or 20) end
        end
        -- (round 6, 5a: an energy shortage in the 90 s forecast lets one more generator begin, whatever is coming)
        local r6Short = false
        if st.L.r6Gate then
            local f = R6Base(st)
            r6Short = f.firstE >= 0
            if r6Short then st.r6PowerAhead = (st.r6PowerAhead or 0) + 1 end
        end
        if coming >= shortfall + 40 and not r6Short then return Why(st, 'power: enough coming') end
        -- (and never more under way than one engineer in eight can build: at an empty store every idle engineer of
        -- sixty-six took a generator, twenty-four at once, and the mass went to 0% for the rest of the game)
        -- (with mass in store and the energy gone, sixteen hands; else one engineer in five, four to twelve)
        local hands = math.max(4, math.min(12, math.floor(Count(st.engineers) / 5)))
        -- (the fields' levels: by the mass income, one small generator under way per twelve of it; fifteen at once
        -- on +37 took the mass the factories needed at seven minutes)
        if st.L.fields then hands = math.max(3, math.min(12, math.floor((st.massInAvg or st.massIn) / 8))) end
        if st.energyRatio < 0.15 and st.massRatio > 0.1 then hands = st.L.fields and 10 or 16 end
        if st.L.fields and st.tick < 1800 then hands = 2 elseif st.L.fields and st.tick < 3000 then hands = 3 end
        -- (round 3: hands by the shortfall for the core's levels, two to six under way; no cap at all began nine big
        -- generators at 9:10 in one game, 5,700 mass, and their building took the energy to 0% for minutes)
        if st.L.scoredJobs and coming < shortfall then hands = math.max(hands, math.max(2, math.min(6, math.ceil((shortfall - coming) / 250)))) end
        -- (bp8: with a third of the mass store and the energy under 30%, twenty under way; "power: hands" was refused 84
        -- times in a minute at 14:40 with the store at 0% and 29% of the mass in store)
        if st.L.bpEnergy and st.massRatio > 0.3 and st.energyRatio < 0.3 then hands = math.max(hands, 20) end
        if st.L.bpPowerHands and coming < shortfall then hands = math.max(hands, math.min(12, math.ceil((shortfall - coming) / 40))) end
        if r6Short then hands = math.max(hands, Pending(st, 'power') + 1) end
        if st.L.fields and Pending(st, 'power') >= hands then return Why(st, 'power: hands') end
    elseif Pending(st, 'power') >= atOnce then
        return Why(st, 'power pending')
    end
    -- a hydrocarbon point close to home first: the cheapest power there is
    local hydroId = Best(st, eng, 'hydro')
    if hydroId then
        -- (a hundred energy for 160 mass, against twenty for 75: within 150 of home for the fields' levels)
        for _, s in Spots.hydro do
            local d = Dist(s.x, s.z, st.x, st.z)
            -- (round 1, the core's levels: within 260, where no danger stands: two more at 172 and 239 from start 1,
            -- a hundred energy each for 160 mass, where five small generators cost 375)
            if d < (st.L.scoredJobs and 260 or (st.L.fields and 150 or 90)) and not (st.L.scoredJobs and d >= 150 and Danger(st, s.x, s.z, 40) > (st.L.engineerDanger or kDanger)) then
                local free = Free(st, hydroId, s.x, s.z, 1)
                if Trace and st.tick < 2400 then
                    LOG(string.format("Reforged AI trace %d: %s hydro %s at %.1f,%.1f (%.0f away): free %s, can build there %s", st.tick, tostring(eng:GetEntityId()), hydroId, s.x, s.z, d, tostring(free), tostring(st.brain:CanBuildStructureAt(hydroId, Ground(s.x, s.z)))))
                end
                if free and (st.brain:GetNumUnitsAroundPoint(st.cats.enemyGround, Ground(s.x, s.z), 30, 'Enemy') or 0) == 0 then
                    return Build(st, eng, 'power', hydroId, s.x, s.z, 600)
                end
            end
        end
    elseif Trace and st.tick < 2400 then
        LOG(string.format("Reforged AI trace %d: %s (%s) can build no hydrocarbon plant", st.tick, tostring(eng:GetEntityId()), eng:GetUnitId()))
    end
    -- (the fields' levels: the commander, the fast builder, puts up the first generators, four at most in the first
    -- three minutes, as M28's does; then its time goes to factories and extractors unless the energy is nearly gone.
    -- A traced commander built nine of them by 2:36, 675 mass; barred from them altogether, nothing finished for
    -- four minutes: the factory took the hydrocarbon plant's energy and the plant never came)
    if st.L.fields and nearBase and st.tick < 3000 and st.energyRatio >= 0.15 and (st.tick >= 1800 or (st.acuPower or 0) >= 4) then
        return Why(st, 'power: not the commander')
    end
    -- (and once a second-tier engineer stands, the big generators are its work: 500 energy for 1,200 mass against 20
    -- for 75; the first-tier engineers build small ones only when the store is nearly gone)
    if st.L.fields and (st.topEngineer or 0) >= 2 and Fact(eng:GetUnitId()).tech < 2 and st.energyRatio >= 0.15
        and not (st.L.scoredJobs and (st.energyTarget or 0) - st.energyIn > 150) then
        return Why(st, 'power: the big ones')
    end
    local id = Best(st, eng, 'power')
    if not id then return false end
    -- (v3: mass short: the cheapest generator, which is built in seconds; a second-tier one begun at a mass stall
    -- took the store to 0% for minutes. With mass to spend, the best: a base of twenty factories has no room for the
    -- seventy small generators its demand would take, and an energy stall of eight minutes followed)
    if st.L.reclaim and st.massRatio < 0.3 then
        local list = Choices(st, eng, 'power')
        id = list[Count(list)]
    end
    -- (a big generator takes a second-tier engineer three minutes alone: two under way at most, the helpers do the
    -- rest; thirteen at once held 15,000 mass and stalled the base from minute twelve. A small one when the
    -- shortfall is small)
    if st.L.reclaim and Fact(id).mass >= 1000 then
        local big = 0
        for _, r in st.reserved do
            if r.kind == 'power' and (r.cost or 0) >= 1000 and r.eng and not Gone(r.eng) and r.eng.ReforgedJob == r.job then big = big + 1 end
        end
        local shortfall = math.max(0, (st.energyTarget or 0) - st.energyIn)
        if big >= (((st.L.bpEnergy and st.massRatio > 0.2) or (st.L.bpLate and st.tick >= 7200)) and 4 or 2) or shortfall < Fact(id).energy * 0.6 then
            local list = Choices(st, eng, 'power')
            id = list[Count(list)]
            if Fact(id).mass >= 1000 then return Why(st, 'power: two big ones under way') end
        end
    end
    local x, z
    -- (adjacency: a tier-2 or tier-3 generator touches a factory, -12.5% or -18.75% of its build energy each. Not a
    -- tier-1 one (-1.6%): placed by the factories in the opening (adj6-3-A), the energy fell behind from 4:35 (+140 at
    -- 55% against +180 at 72%) and stood at 2 to 30% to 7:20; at 10:05, 7 land + 1 air factories against 9 + 2 and 14
    -- land units against 33)
    if st.L.adj and Fact(id).tech >= 2 then
        x, z = AdjPower(st, id)
        if x then st.adjPower = (st.adjPower or 0) + 1 end
    end
    -- [r17-2b] (r17AdjAll, the lower levels: the generators AdjPower did not place go beside our factories, radars and
    -- missile defences, as the development line's eco/power.lua places them; then FindPlace, whose AdjBest still looks
    -- for a touching place worth having)
    -- [r17-2b] (wave 1b: r17AdjAll's commander, its tier-1 generators to 5:00 in the rings, as before step 2b, with no
    -- touching place: beside the factory they began a minute later and further out, and on SCMP_007 the commander's
    -- second factory went to generators: one land factory to 5:17 against a5's two at 4:20 (seed spread, Apprentice:
    -- 75 units at 10:00 against 120, the win at 22:17 against 14:50))
    local early = st.L.r17AdjAll and st.tick < 3000 and Fact(id).tech <= 1 and Fact(eng:GetUnitId()).command
    if (not x) and st.L.r17AdjAll and not early then
        x, z = R17AdjPower(st, eng, id)
        if x then
            st.adjPower = (st.adjPower or 0) + 1
            st.r17AdjGens = (st.r17AdjGens or 0) + 1
        end
    end
    if (not x) and st.L.r6Energy and Fact(id).mass < 1000 then
        x, z = Adjacent(st, id)
        if x then st.r6Adjacent = (st.r6Adjacent or 0) + 1 end
    end
    if not x then x, z = FindPlace(st, id, st.x, st.z, 2, 14, early) end
    if not x and st.L.reclaim then x, z = FindPlace(st, id, st.x, st.z, 15, 26) end
    if not x then return Why(st, 'power: no place') end
    return Build(st, eng, 'power', id, x, z, 400)
end

-- (round 3, plan step 4: a claim on a mass point holds while its engineer lives and is on that job, as
-- Pending does; a number is a bar until that tick. The 90 s claims lapsed on walks of 130 s: 22 to 28 engineers were
-- on "mex" at 10:05 with 43 to 49 of our half's 54 points built)
local function Claimed(st, key)
    local c = st.claims[key]
    if not c then return false end
    if type(c) == 'number' then return c >= st.tick end
    if c.eng and not Gone(c.eng) and c.eng.ReforgedJob == c.job then return true end
    st.claims[key] = nil
    return false
end

local function ClaimFor(st, key, eng)
    if st.L.scoredJobs then st.claims[key] = { eng = eng, job = eng.ReforgedJob }
    else st.claims[key] = st.tick + 900 end
end

-- (round 6 step A) whether a point is too dangerous for an extractor builder, by armed units only; the cause counted
function R6DangerOver(st, x, z)
    local d, top = R6Danger(st, x, z, 40)
    if d > (st.L.engineerDanger or kDanger) then
        st.r6DangerBy = st.r6DangerBy or {}
        st.r6DangerBy[top or '?'] = (st.r6DangerBy[top or '?'] or 0) + 1
        return true
    end
    return false
end

local function TryMex(st, eng, nearBase, within, cx, cz, cr)
    local id = Best(st, eng, 'mex')
    if not id then return false end
    -- (a T1 extractor on a free point: upgrades come from Upgrades)
    local list = Choices(st, eng, 'mex')
    id = list[Count(list)]
    local ex, ez = PosOf(eng)
    local range = st.L.mexRange
    local best, bestD
    local nClaimed, nSide, nDanger, nCant, nFar = 0, 0, 0, 0, 0   -- (round 6 step 0: why no point, for the log)
    for _, s in Spots.mass do
        if Claimed(st, Key(s.x, s.z)) then nClaimed = nClaimed + 1 end
        if not Claimed(st, Key(s.x, s.z)) then
            local home = Dist(s.x, s.z, st.x, st.z)
            local ok = ((not nearBase) or home < kBaseRadius) and ((not range) or home < range)
            if ok and within and Dist(s.x, s.z, ex, ez) > within then ok = false nFar = nFar + 1 end
            if ok and cx and Dist(s.x, s.z, cx, cz) > cr then ok = false end
            if ok and st.L.r15Small and not R15MMexOk(st, s.x, s.z) then ok = false nFar = nFar + 1 end
            if ok and not nearBase then
                -- not deeper into an enemy's ground than into ours
                -- (the fields' levels, the strategy of 2026-12-01, our half first: nothing past the middle before
                -- fifteen minutes; twenty-three engineers walking to the middle's points died there to M28's sweeps)
                local edge = (st.L.fields and st.tick < (st.L.mexEdgeUntil or 9000)) and (st.L.mexEdge or 1.0) or 0.7
                for _, e in st.enemies do
                    if Dist(s.x, s.z, e.x, e.z) < home * edge then ok = false nSide = nSide + 1 break end
                end
            end
            if ok then
                local d = Dist(s.x, s.z, ex, ez)
                -- (the core: not where the threat map remembers enemy forces)
                if (not bestD or d < bestD) then
                    if not st.brain:CanBuildStructureAt(id, Ground(s.x, s.z)) then nCant = nCant + 1
                    elseif (st.L.r6Jobs and R6DangerOver(st, s.x, s.z)) or ((not st.L.r6Jobs) and Danger(st, s.x, s.z, 40) > (st.L.engineerDanger or kDanger)) then nDanger = nDanger + 1
                    else best, bestD = s, d end
                end
            end
        end
    end
    if not best then
        if not nearBase then
            local why = (nDanger > 0 and 'danger') or (nCant > 0 and 'cannot build (taken)') or (nFar > 0 and 'out of reach') or (nSide > 0 and 'enemy side') or 'all claimed'
            Why(st, 'extractor: none, ' .. why)
        end
        return false
    end
    if not eng:CanPathTo(Ground(best.x, best.z)) then
        st.r6NoPath = st.r6NoPath or {}
        st.r6NoPath[Key(best.x, best.z)] = true
        st.claims[Key(best.x, best.z)] = st.tick + (st.L.r6Jobs and 300 or 3000)   -- (out of reach on foot: left for a long while; round 6 step A: 30 s)
        Why(st, 'extractor: no path')
        return false
    end
    if (st.brain:GetNumUnitsAroundPoint(st.cats.enemyGround, Ground(best.x, best.z), 28, 'Enemy') or 0) > 0 then
        st.claims[Key(best.x, best.z)] = st.tick + (st.L.r6Jobs and 300 or 600)    -- (enemies there: later)
        Why(st, 'extractor: enemies there')
        return false
    end
    if not nearBase then st.mexOrders = (st.mexOrders or 0) + 1 end
    local built = Build(st, eng, 'mex', id, best.x, best.z, 200)
    if built then ClaimFor(st, Key(best.x, best.z), eng) end
    -- (bp23: up to three more free points within 40 of it, queued, nearest first: walking back for each was most of
    -- an extractor builder's time)
    if built and st.L.bpExpand and not nearBase then
        local more = {}
        for _, s in Spots.mass do
            if s ~= best and not Claimed(st, Key(s.x, s.z)) then
                local d = Dist(s.x, s.z, best.x, best.z)
                local ours = true
                local home = Dist(s.x, s.z, st.x, st.z)
                for _, e in st.enemies do
                    if Dist(s.x, s.z, e.x, e.z) < home then ours = false break end
                end
                if d < 40 and ours and st.brain:CanBuildStructureAt(id, Ground(s.x, s.z))
                    and (st.brain:GetNumUnitsAroundPoint(st.cats.enemyGround, Ground(s.x, s.z), 28, 'Enemy') or 0) == 0
                    and not (st.L.r15Small and not R15MMexOk(st, s.x, s.z)) then
                    table.insert(more, { s = s, d = d, key = Key(s.x, s.z) })
                end
            end
        end
        table.sort(more, function(a, b)
            if a.d ~= b.d then return a.d < b.d end
            return a.key < b.key
        end)
        local w6 = best   -- (round 66: what lies beside the way from point to point)
        for i = 1, math.min(3, table.getn(more)) do
            local s = more[i].s
            if st.L.r66Way then import('/moho64ui/reforged/eco/reclaim.lua').Way66(st, eng, s.x, s.z, w6.x, w6.z) w6 = s end
            IssueBuildMobile({ eng }, Ground(s.x, s.z), id, {})
            ClaimFor(st, more[i].key, eng)
            st.spent.mex = (st.spent.mex or 0) + Fact(id).mass
            st.mexQueued = (st.mexQueued or 0) + 1
        end
    end
    return built
end

local function WantedFactories(st)
    local L = st.L
    -- (round 1, plan step 2, the core's levels: two, and one per ten of the income over a minute, to
    -- sixteen; a second-tier factory counts as two (so the count wanted is less one per such factory standing); one
    -- air factory from five minutes at +40)
    if L.scoredJobs then
        local slow = st.massInSlow or st.massIn
        local land = math.max(2, math.min(16, 2 + math.floor(slow / 10)))
        -- (the worker's change on the plan, 2026-12-02: the minute's average lagged a rising income, "factory: enough"
        -- with the store at 100% from 6:25 to 10:05 on +51 to +123 with 4 to 10 factories; M28 had 8 to 19. The income
        -- now as well, one per eight, and two more while the store is over 80%)
        land = math.max(land, math.min(20, 2 + math.floor(math.max(slow, st.massIn * 0.8) / 8)))
        if st.massRatio > 0.8 then land = land + 2 end
        if st.massRatio > 0.6 then land = math.max(land, st.landFactories + 1) end
        -- (round 4, Spearhead: eight land factories to 12:00; the mass goes into their tier 2)
        if L.spearhead and st.tick < 7200 then land = math.min(land, 8) end
        if L.econ and st.tick < 9000 then land = math.min(land, 6) end
        -- (the blueprint: two land factories and the air factory in the opening; three land factories to 6:00)
        -- (bp6: to the commander's push only; the store sat at 100% at 5:00 and 7:00 in all ten bp5 games on 4 factories)
        -- (bp26: five before the push, M28's count at 5:00; with three the store stood at 78 to 100% from 4:59 to 6:59)
        if L.blueprint and (st.tick < 3600 and not (L.bpSpend and st.bpPushed)) then land = math.min(land, (L.bpM28Open or L.bpForward) and 5 or 3) end
        -- (bp8, tried and taken out: one land factory per 150 of energy income cut the land army to 10 to 17 from 9:00 to
        -- 17:00 (bp7 40 to 126) and the store stayed at 0%; the drain was the shields, not the factories)
        -- (bp11: ten land factories at most from 8:00; the mass goes into their tier 2)
        if L.bpT2 and st.tick >= 4800 then land = math.min(land, 10) end
        -- (bp20: one land factory per 6 of income, after the commander's push; M28 has 8 at 6:00, 11 at 8:00, 14 at
        -- 10:00, 17 at 12:00, ours 7, 8, 9 and 13)
        if L.bpArmy and (st.tick >= 3600 or st.bpPushed) then land = math.max(land, math.min(24, 2 + math.floor(math.max(slow, st.massIn * 0.8) / 6))) end
        -- (round 15 M, r15Small: a small map's land factories on the Rush AI's clock to 6:00, R15MFactories)
        if L.r15Small then land = math.max(land, R15MFactories(st)) end
        for _, f in st.factories do
            if not Gone(f) and f:GetFractionComplete() == 1 and not EntityCategoryContains(categories.AIR, f) and Fact(f:GetUnitId()).tech >= 2 then land = land - 1 end
        end
        land = math.max(1, land)
        local air = (GetGameTick() >= 3000 and st.massIn >= 40) and 1 or 0
        if L.r15Small and R15MNoAir(st) then air = 0 end   -- (round 15 M: a small map's air factory waits)
        if not st.landPath then
            land, air = math.min(land, 1), math.max(2, 1 + math.floor(st.massIn / 5))
        end
        return land, air
    end
    -- (v3: the extractors' own income sizes the factories, not the total with its reclaim bursts: a run that read
    -- +46 at four minutes, of which 21 was a rock, built five factories on it and stalled at 0% for five minutes)
    local steady = st.massIn
    if L.reclaim then
        steady = 1
        for _, m in st.mexes do
            if not Gone(m) and m:GetFractionComplete() == 1 then
                local t = Fact(m:GetUnitId()).tech
                steady = steady + (t == 3 and 18 or t == 2 and 6 or 2)
            end
        end
        steady = math.min(st.massIn, steady)
        st.steadyIn = steady
    else
        -- (2026-12-06, the AI matrix: the lower levels too. Intermediate read +5 for a moment at 0:47 with no extractor,
        -- wanted a second factory on it and began one on the opening's store; at +1 after it nothing finished for
        -- minutes, the engineers held on their builds, and no extractor went up in 6 games of 10, the live game's too)
        local mexIn = 1
        for _, m in st.mexes do
            if not Gone(m) and m:GetFractionComplete() == 1 then
                local t = Fact(m:GetUnitId()).tech
                mexIn = mexIn + (t == 3 and 18 or t == 2 and 6 or 2)
            end
        end
        steady = math.min(st.massIn, mexIn)
    end
    local land = math.min(L.landCap + math.min(10, math.floor(steady / 100)), 1 + math.floor(steady / L.landPerMass))
    local air = L.airPerMass > 0 and math.min(L.airCap, math.floor((L.reclaim and st.massIn or steady) / L.airPerMass)) or 0
    if L.airCap > 0 and GetGameTick() > (L.airAt or 3000) then air = math.max(air, 1) end
    if L.airAt and GetGameTick() < L.airAt then air = 0 end
    -- (v3: factories early, for the engineers, as the strongest AIs open: two by 1:30, three by 3:00; one more
    -- while the mass piles up)
    if L.reclaim then
        if GetGameTick() > 1200 and st.massIn >= 10 then land = math.max(land, 2) end
        if GetGameTick() > 2400 and st.massIn >= 16 then land = math.max(land, 3) end
        if GetGameTick() > 3600 and st.massIn >= 24 then land = math.max(land, 4) end
        if st.massRatio > 0.6 then land = land + 1 end
        if st.massRatio > 0.9 then land = land + 1 end
    end
    -- (the fields' levels: M28's six factories by five minutes, as far as the income carries them; and one more per
    -- five of steady income, where six held us at eight factories against its 21 at ten minutes)
    if L.fields then
        land = math.max(land, math.min(L.landCap + 10, 1 + math.floor(steady / 5)))
        if GetGameTick() > 1800 and st.massIn >= 12 then land = math.max(land, 3) end
        if GetGameTick() > 2400 and st.massIn >= 18 then land = math.max(land, 4) end
        if GetGameTick() > 3000 and st.massIn >= 26 then land = math.max(land, 5) end
        if GetGameTick() > 3600 and st.massIn >= 34 then land = math.max(land, 6) end
    end
    if not st.landPath then
        land, air = math.min(land, 1), math.min(math.max(L.airCap, 2), 1 + math.floor(st.massIn / 5))
    end
    return land, air
end

local function TryFactory(st, eng)
    local L = st.L
    local atOnce = st.massRatio > 0.7 and 3 or 1
    -- (the store holds 650 to 1,000 mass all game: "97% stored" is a few hundred, and eight factories begun on it at
    -- 3:59 starved minutes four to eight every time. One start per 300 in store, eight at most, with the energy to
    -- build them)
    if L.reclaim then
        local stored = st.brain:GetEconomyStored('MASS')
        atOnce = math.max(1, math.min(8, math.floor(stored / (L.fields and 200 or 300))))
        if st.energyRatio < 0.3 then atOnce = math.min(atOnce, 2) end
    end
    if Pending(st, 'factory') >= atOnce then return Why(st, 'factory pending') end
    local land, air = WantedFactories(st)
    local kind
    local stored = st.brain:GetEconomyStored('MASS')
    -- (round 1, the core's levels: the budget's share in place of the schedule and the store gates; and the factories
    -- under way counted by kind, land or air: three air factories stood at 6:25 with one wanted)
    if L.scoredJobs and st.landFactories + st.airFactories > 0 then
        if st.massRatio < 0.05 and st.massIn < st.massAsk then return Why(st, 'factory: mass spent') end
        if st.landFactories >= 2 and not Allow(st, 'factory', 240) then return false end
        if st.landFactories >= 6 and st.energyRatio < 0.2 and st.energyIn < (st.energyAskAvg or st.energyAsk) then return Why(st, 'factory: energy') end
        local pl, pa = 0, 0
        for _, r in st.reserved do
            if (r.kind == 'factory' or (L.r6Site2 and r.kind == 'expand')) and r.eng and not Gone(r.eng) and r.eng.ReforgedJob == r.job then
                if r.job.id and Fact(r.job.id).air then pa = pa + 1 else pl = pl + 1 end
            end
        end
        if st.landPath and st.landFactories + pl < land then kind = 'landFactory'
        elseif st.airFactories + pa < air then kind = 'airFactory'
        else return Why(st, 'factory: enough') end
    elseif st.landFactories + st.airFactories == 0 then
        kind = st.landPath and 'landFactory' or 'airFactory'
    elseif st.massRatio < 0.05 and st.massIn < st.massAsk then
        return Why(st, 'factory: mass spent')   -- (the income is spent already)
    elseif L.reclaim and st.landFactories >= 2 and not Affordable(st, 240) and not (L.fields and Fact(eng:GetUnitId()).command and st.tick < 8400) then
        return Why(st, 'factory: budget')   -- (v3: a factory the budget does not cover stalls the whole base; the commander's scheduled ones go ahead)
    elseif L.fields and st.landFactories >= 3 and Pending(st, 'mex') >= 6 and st.massRatio < 0.5 then
        return Why(st, 'factory: the extractors first')   -- (four factories begun at 4:30 starved ten extractors under way)
    elseif L.fields and st.landFactories >= 6 and st.energyRatio < 0.2 and st.energyIn < (st.energyAskAvg or st.energyAsk) then
        return Why(st, 'factory: energy')   -- (twenty-four factories on power for twelve: the power first)
    -- (the fields' levels follow M28's clock: first-tier factories by the score to ten minutes, 9 at six, 13 at
    -- eight, 21 at ten, its first second-tier one at eight; the two gates below held ours at seven and eight)
    elseif L.reclaim and not L.fields and st.landFactories >= 3 and st.landTech < 2 and st.tick >= 3600 and not st.firstT2Begun then
        return Why(st, 'factory: the first upgrade first')   -- (its mass goes to the first second-tier factory)
    elseif L.reclaim and not L.fields and st.landFactories >= 6 and st.t2Factories < 2 and st.massRatio < 0.5 and st.tick < 4800 then
        return Why(st, 'factory: upgrades first')   -- (a second-tier factory builds twice as fast: upgrade before adding)
    elseif st.landPath and st.landFactories < math.min(land, 3) then
        kind = 'landFactory'
    elseif st.landFactories < land and (st.landFactories <= st.airFactories * 2 or st.airFactories >= air) then
        kind = 'landFactory'
    elseif st.airFactories < air then
        kind = 'airFactory'
    else
        return Why(st, 'factory: enough')
    end
    local list = Choices(st, eng, kind)
    local id = list[Count(list)]   -- (a T1 factory: its tiers come from Upgrades)
    if not id then return Why(st, 'factory: no blueprint') end
    local x, z = FindPlace(st, id, st.x, st.z, 1, 8)
    if not x and L.reclaim then x, z = FindPlace(st, id, st.x, st.z, 9, 16) end
    if not x then return Why(st, 'factory: no place') end
    return Build(st, eng, 'factory', id, x, z, 500)
end

-- (round 3) our radars within 80 of a place
function RadarsNear(st, x, z)
    local n = 0
    for _, u in (st.brain:GetListOfUnits(st.cats.radar, false) or {}) do
        if not Gone(u) then
            local ux, uz = PosOf(u)
            if Dist(ux, uz, x, z) < 80 then n = n + 1 end
        end
    end
    return n
end

local function TryDefence(st, eng, radarOnly)
    local L = st.L
    if L.defences <= 0 then return false end
    local minutes = GetGameTick() / 600
    -- (the fields' levels: a gun short of half the count wanted goes ahead on a store over 2%; at 0% store, where the
    -- base lives from ten minutes, the budget let two guns stand against M28's tier-2 attack at thirteen)
    local short = L.fields and minutes >= 7 and st.brain:GetCurrentUnits(st.cats.pointDefence) * 2 < math.floor((minutes - (L.defenceFrom or 6.5)) * (L.defencePerMinute or 3)) and st.massRatio > 0.02
    if L.reclaim and not short and not Affordable(st, 250) then return false end
    -- (v3: the first two point defences by five minutes whatever the store, for the raids that come then)
    local firstTwo = L.reclaim and not L.fields and minutes >= 3.5 and st.brain:GetCurrentUnits(st.cats.pointDefence) < 2 and st.massRatio > 0.2
    local gate = st.massRatio < 0.15 and not radarOnly and not firstTwo and not short
    if L.fortify and st.tick >= L.fortify then gate = false end   -- (the budget governs; the gate left a base at three guns)
    if minutes < (L.radarAt and L.radarAt / 600 or 4) or gate then return false end
    local defAtOnce = 1
    if L.fortify and st.tick >= L.fortify then defAtOnce = math.max(1, math.min(4, math.floor(st.brain:GetEconomyStored('MASS') / 250))) end
    if L.fields and not radarOnly then defAtOnce = math.max(1, math.min(4, 2 + math.floor(st.brain:GetEconomyStored('MASS') / 300))) end
    if Pending(st, 'defence') >= defAtOnce then return Why(st, 'defence pending') end
    if radarOnly and st.brain:GetCurrentUnits(st.cats.radar) >= 1 and not (L.scoredJobs and L.v3eyes ~= false and st.cmd and st.cmd.hx and RadarsNear(st, st.cmd.hx, st.cmd.hz) == 0) then return false end
    local brain = st.brain
    local want = math.min(L.defences, math.floor(minutes / 4))
    -- (the fields' levels, the strategy of 2026-12-01: hold our half behind guns; M28 stands 34 defences by
    -- the mid-game, we stood three. One a minute from the fourth)
    -- (M28 has none at seven minutes, 13 at nine and 16 at eleven, once its income is +150; ours at four to six
    -- minutes took 16% of everything spent. Three a minute from 7:30)
    if L.fields then want = math.min(L.defenceMax or 24, math.max(0, math.floor((minutes - (L.defenceFrom or 6.5)) * (L.defencePerMinute or 3)))) end
    if firstTwo then want = math.max(want, 2) end
    -- (v3, `fortify`: from eight minutes the base fortifies as the mass allows, a defence per ten of income: the
    -- strongest AIs' attacks break on point defences and shields where our army in the open trades one for five)
    if L.fortify and st.tick >= L.fortify then want = math.min(L.defences, math.max(want, 2 + math.floor((st.steadyIn or st.massIn) / 8))) end
    local kind, nearHome
    if brain:GetCurrentUnits(st.cats.radar) < 1 or (L.scoredJobs and L.v3eyes ~= false and radarOnly and st.cmd and st.cmd.hx and RadarsNear(st, st.cmd.hx, st.cmd.hz) == 0) then
        kind = 'radar'
    elseif L.fields and not L.bpEnergy and st.landTech >= 2 and brain:GetCurrentUnits(st.cats.shield) < math.min(4, math.floor(minutes / 4)) then
        kind = 'shield'   -- (over the gun cluster, with the guns: two at eight minutes, three at twelve, four at sixteen)
        -- (bp8: none for the blueprint; a tier-2 shield draws 200 energy a second, and with the keep's two these held
        -- the store at 0% from 15:00 (the spy's energy line: 5 shields 1,000 of +1,880 at 20:58))
    elseif L.shields and st.landTech >= 2 and brain:GetCurrentUnits(st.cats.shield) < math.min(L.fortify and 6 or 4, 1 + math.floor(minutes / (L.fortify and 5 or 10))) then
        kind, nearHome = 'shield', true
    elseif brain:GetCurrentUnits(st.cats.pointDefence) < want then
        kind = 'pointDefence'
    elseif brain:GetCurrentUnits(st.cats.antiAir) < math.max(2, math.floor(want / 3)) and not (L.fields and minutes < 7 and not st.enemyAir) then
        kind = 'antiAir'
    else
        return false
    end
    local id = Best(st, eng, kind)
    if not id then return false end
    -- on the side the enemy comes from (a shield: over the factories)
    local cx, cz = (st.x + st.gx) / 2, (st.z + st.gz) / 2
    if nearHome then cx, cz = st.x, st.z end
    -- (round 3, step 2: the core's radar by the hold point, where the army stands and is shelled)
    if kind == 'radar' and L.scoredJobs and L.v3eyes ~= false and st.cmd and st.cmd.hx then
        local x, z = FindPlace(st, id, st.cmd.hx, st.cmd.hz, 1, 6)
        if x then return Build(st, eng, 'defence', id, x, z, 400) end
    end
    -- (the fields' levels: one cluster seventy out on the side the enemy comes from, the guns covering each other and
    -- the army under them; placed fourteen out they stood among the factories and the attack was at the factories
    -- before it met a gun)
    if L.fields and not nearHome then
        cx, cz = st.x + (st.gx - st.x) * 2.5, st.z + (st.gz - st.z) * 2.5
        local x, z = FindPlace(st, id, cx, cz, 0, 6)
        if x then return Build(st, eng, 'defence', id, x, z, 400) end
    end
    -- (v3, `fortify`: one cluster where the army stands, the gather point, guns and flak round it and the shields on
    -- it, so that they cover each other and the army fights under them)
    if L.fortify then
        cx, cz = st.gx, st.gz
        if nearHome then
            local x, z = FindPlace(st, id, cx, cz, 0, 3)
            if x then return Build(st, eng, 'defence', id, x, z, 400) end
        end
    end
    local x, z = FindPlace(st, id, cx, cz, 1, 8)
    if not x then return false end
    return Build(st, eng, 'defence', id, x, z, 400)
end

-- An experimental (Advanced and Extreme): one at a time, begun by an engineer that can build one; every engineer
-- with nothing better to do helps it (Help).
-- A gun beside an outer extractor (the fields' levels; the strategy asked for: hold the chokepoints
-- with defences): our extractors more than sixty from home that have no point defence within twelve get one, the
-- nearest such extractor to the engineer first. M28's raids of five to ten tanks took ours as fast as they went up,
-- two or three a minute from minute six; M28 itself stands 22 defences by nine minutes.
local function TryGuard(st, eng)
    if not st.L.fields or st.tick < 2400 then return false end
    if not Affordable(st, 200) then return false end
    if st.massRatio < 0.1 then return false end
    local id = Best(st, eng, 'pointDefence')
    if not id then return false end
    -- (the first-tier gun: the second tier costs five times as much)
    local list = Choices(st, eng, 'pointDefence')
    id = list[Count(list)]
    local ex, ez = PosOf(eng)
    local best, bestD
    for _, m in st.mexes do
        if not Gone(m) and m:GetFractionComplete() == 1 then
            local mx, mz = PosOf(m)
            -- (on our side: nearer our start than any enemy's; OurSide is defined further down the file)
            local home = Dist(mx, mz, st.x, st.z)
            local ours = true
            for _, e in st.enemies do
                if Dist(mx, mz, e.x, e.z) < home then ours = false break end
            end
            if home > 60 and ours
                and (st.brain:GetNumUnitsAroundPoint(st.cats.pointDefence, Ground(mx, mz), 12, 'Ally') or 0) == 0 then
                local reserved = false
                for _, r in st.reserved do
                    if r.kind == 'guard' and Dist(r.x, r.z, mx, mz) < 14 and r.eng and not Gone(r.eng) and r.eng.ReforgedJob == r.job then reserved = true break end
                end
                if not reserved and (st.brain:GetNumUnitsAroundPoint(st.cats.enemyFighting, Ground(mx, mz), 40, 'Enemy') or 0) == 0 then
                    local d = Dist(ex, ez, mx, mz)
                    if not bestD or d < bestD then best, bestD = m, d end
                end
            end
        end
    end
    if not best then return false end
    local mx, mz = PosOf(best)
    local x, z = FindPlace(st, id, mx, mz, 1, 2)
    if not x then return false end
    return Build(st, eng, 'guard', id, x, z, 400)
end

local function TryExperimental(st, eng)
    -- (the fields' levels: not under +250 of income; two begun at +110 held 56,000 mass of the budget from minute
    -- eighteen and the base starved to its end)
    if st.L.fields and st.massIn < 250 then return false end
    local L = st.L
    if not L.experimentals or st.massIn < 45 or st.topEngineer < 3 then return false end
    if st.massRatio < 0.1 and st.massIn < st.massAsk and not L.r56Exp then return false end
    local busy = {}
    for _, p in (st.exps or {}) do
        if not Gone(p.builder) and st.tick - p.tick < 6000 then table.insert(busy, p) end
    end
    st.exps = busy
    if Count(busy) >= math.min(4, 1 + math.floor(st.massIn / 120)) then return false end
    local id = Best(st, eng, 'experimental')
    if not id then return false end
    local x, z = FindPlace(st, id, st.gx, st.gz, 1, 12)
    if not x then return false end
    table.insert(st.exps, { builder = eng, tick = st.tick })
    LOG(string.format("Reforged AI: army %d begins an experimental (%s) at %d:%02d", st.index, id,
        math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
    return Build(st, eng, 'experimental', id, x, z, 3000)
end

-- [r17-2a] (step 2a, items 3 and 4: the experimentals in the development line, st.L.r17Exp; eco/defence.lua lists the
-- jobs, outside the defence share). TryExperimental's own rules, with the fields' income floor at R17Exp.minIncome in
-- place of 250 (the r17-perf matrix's top incomes were +92 to +268 at 30:00: at 250 none would ever begin) and one
-- under way at a time below 250; an engineer helps the one under way (R17Exp.helpers at most) before another begins
R17Exp = { minIncome = 150, helpers = 6, rich = 250, full = 0.8 }

local function R17ExpBusy(st)
    local busy = {}
    for _, p in (st.exps or {}) do
        if not Gone(p.builder) and st.tick - p.tick < 6000 then
            p.helpers = 0
            table.insert(busy, p)
        end
    end
    st.exps = busy
    -- (the helpers now: engineers whose job is to help that builder)
    if busy[1] then
        for _, e in (st.engineers or {}) do
            local j = not Gone(e) and e.ReforgedJob
            if j and j.kind == 'experimental' and j.help then
                for _, p in busy do
                    if p.builder == j.help then p.helpers = p.helpers + 1 end
                end
            end
        end
    end
    return busy
end

-- our experimentals standing unfinished that no builder of st.exps is building now (its builder dead or taken for
-- other work), each with the engineers whose job is to carry it on (job.on)
local function R17ExpOrphans(st, busy)
    local out = {}
    local owned = {}
    for _, p in busy do
        if p.builder:IsUnitState('Building') then
            local fu = p.builder:GetFocusUnit()
            if fu then owned[fu] = true end
        end
    end
    for _, u in (st.brain:GetListOfUnits(categories.EXPERIMENTAL * categories.MOBILE, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() < 1 and not owned[u] then table.insert(out, { u = u, on = 0 }) end
    end
    if out[1] then
        for _, e in (st.engineers or {}) do
            local j = not Gone(e) and e.ReforgedJob
            if j and j.kind == 'experimental' and j.on then
                for _, q in out do
                    if q.u == j.on then q.on = q.on + 1 end
                end
            end
        end
    end
    return out
end

-- what the experimental jobs want now: helpers for one under way, and whether one may begin
function R17ExperimentalWanted(st)
    local L = st.L
    if not (L.experimentals and L.r17Exp) then return 0, false end
    local busy = R17ExpBusy(st)
    local help = 0
    for _, p in busy do
        if L.r56Exp then help = help + import('/moho64ui/reforged/eco/exper.lua').More(st, p.builder)
        elseif p.builder:IsUnitState('Building') then help = help + math.max(0, R17Exp.helpers - (p.helpers or 0)) end
    end
    -- ([r17-2a] an unfinished one nobody builds: carried on before any new one begins (matrix r17-2a2: 22 begun in
    -- 10 games, none finished by 30:00; SCMP_009 Extreme began three GCs at 16:08, 17:18 and 17:57, each one's builder
    -- lost, and nobody went back to the part-built ones)
    local orphans = R17ExpOrphans(st, busy)
    for _, q in orphans do help = help + math.max(0, R17Exp.helpers + 1 - q.on) end
    local cap = ((st.massIn or 0) >= R17Exp.rich) and math.min(4, 1 + math.floor(st.massIn / 120)) or 1
    -- ([r17-2a] r17Sink: the mass store over R17Exp.full, one more at once: SCMP_028 Extreme stood at 99% from 22:00
    -- on +184 with one experimental under way, half the income lost to the full store)
    if L.r17Sink and (st.massRatio or 0) >= R17Exp.full then cap = math.min(4, cap + 1) end
    local may = (st.massIn or 0) >= R17Exp.minIncome and (st.topEngineer or 0) >= 3
        and (L.r56Exp or not ((st.massRatio or 0) < 0.1 and (st.massIn or 0) < (st.massAsk or 0)))
        and Count(busy) + table.getn(orphans) < cap
    return help, may
end

function R17Experimental(st, eng)
    -- (an unfinished one nobody builds, first: repair carries its build on)
    for _, q in R17ExpOrphans(st, R17ExpBusy(st)) do
        if q.on < R17Exp.helpers + 1 then
            IssueClearCommands({ eng })
            IssueRepair({ eng }, q.u)
            eng.ReforgedJob = { kind = 'experimental', tick = st.tick, on = q.u }
            st.r17ExpResumes = (st.r17ExpResumes or 0) + 1
            return true
        end
    end
    for _, p in R17ExpBusy(st) do
        local room = (p.helpers or 0) < R17Exp.helpers
        if st.L.r56Exp then room = import('/moho64ui/reforged/eco/exper.lua').More(st, p.builder) > 0 end
        if p.builder ~= eng and room and p.builder:IsUnitState('Building') then
            IssueClearCommands({ eng })
            IssueGuard({ eng }, p.builder)
            eng.ReforgedJob = { kind = 'experimental', tick = st.tick, help = p.builder }
            st.r17ExpHelps = (st.r17ExpHelps or 0) + 1
            return true
        end
    end
    local help, may = R17ExperimentalWanted(st)
    if not may or Fact(eng:GetUnitId()).tech < 3 then return false end
    -- (TryExperimental's fields floor of 250 stands in for R17Exp.minIncome here)
    local L = st.L
    local fields = L.fields
    L.fields = false
    local ok, res = pcall(TryExperimental, st, eng)
    L.fields = fields
    if ok and res then st.r17ExpBegun = (st.r17ExpBegun or 0) + 1 end
    return ok and res or false
end

-- ---------------------------------------------------------------------------------------------------------------
-- Reclaim (v3, the levels with `reclaim`): the engineer takes the richest rock, tree or wreck near it, nearer ones
-- first, that fewer than one engineer per hundred mass has taken. Nothing is reclaimed deeper into an enemy's ground
-- than into ours, and nothing near enemy fighting units. (The props' mass: the engine's fraction left of what the
-- scripts set, so the same on the original's scripts and on FAF's.)

local function PropMass(p)
    local m = p.MaxMassReclaim or p.MassReclaim or 0
    if type(m) ~= 'number' or m <= 0 then return 0 end
    local left = p:GetFractionComplete()
    if type(p.ReclaimLeft) == 'number' then left = math.min(left, p.ReclaimLeft) end
    return m * left
end

local function TryReclaim(st, eng, reach, minMass)
    if not (st.L.reclaim or st.L.lightReclaim) then return false end
    local ex, ez = PosOf(eng)
    local best, bestScore
    local rings = { 40, 90, reach or 160 }
    if reach and reach <= 90 then rings = { reach } end
    -- (one prop of mass m at px, pz weighed; sided: the C++ has already left out those on the enemy's side)
    local function consider(p, m, px, pz, sided)
        local id = p.EntityId or p:GetEntityId()
        local taken = st.propClaims[id]
        if (not taken) or taken.untilTick < st.tick or taken.n * 100 < m then
            local ok = true
            if not sided then
                local home = Dist(px, pz, st.x, st.z)
                for _, e in st.enemies do
                    if Dist(px, pz, e.x, e.z) < home * 0.8 then ok = false break end
                end
            end
            if ok then
                local d = Dist(ex, ez, px, pz)
                local score = m / (d + 15)
                if not bestScore or score > bestScore then best, bestScore = p, score end
            end
        end
    end
    -- (the engine's ReforgedFast.Props, sim/reforged_ai.cpp, when it has it: the props worth the trip with their mass
    -- and place, found and weighed in C++, the same ones in the same order as the Lua below; 2026-12-02, the search
    -- had been 61% of the AI's time in a long game)
    local fast = st.fast
    for _, r in rings do
        if fast then
            local found, n = fast.Props(ex - r, ez - r, ex + r, ez + r, minMass or 8, st.x, st.z, st.enemies)
            for j = 1, n or 0, 4 do consider(found[j], found[j + 1], found[j + 2], found[j + 3], true) end
        else
            local found = GetReclaimablesInRect(ex - r, ez - r, ex + r, ez + r) or {}
            for _, p in found do
                if IsProp(p) and not p:BeenDestroyed() then
                    local m = PropMass(p)
                    if m >= (minMass or 8) then
                        local px, _, pz = p:GetPositionXYZ()
                        consider(p, m, px, pz)
                    end
                end
            end
        end
        if best then break end
    end
    if not best then return false end
    local px, _, pz = best:GetPositionXYZ()
    if (st.brain:GetNumUnitsAroundPoint(st.cats.enemyFighting, Ground(px, pz), 30, 'Enemy') or 0) > 0 then return false end
    if Danger(st, px, pz, 40) > (st.L.engineerDanger or kDanger) then return false end
    local id = best.EntityId or best:GetEntityId()
    local c = st.propClaims[id]
    if c and c.untilTick >= st.tick then c.n = c.n + 1 else st.propClaims[id] = { n = 1, untilTick = st.tick + 900 } end
    IssueClearCommands({ eng })
    IssueReclaim({ eng }, best)
    -- (the cluster round it, up to seven more within twenty, nearest first, trees included: most of this ground is
    -- small props, and an engineer that walks to each one alone reclaims a third of what one that works a field does)
    local more = {}
    local function near(p, qx, qz)
        local qid = p.EntityId or p:GetEntityId()
        local taken = st.propClaims[qid]
        if (not taken) or taken.untilTick < st.tick then
            table.insert(more, { p = p, d = Dist(px, pz, qx, qz), id = tostring(qid) })
        end
    end
    if fast then
        local found, n = fast.Props(px - 20, pz - 20, px + 20, pz + 20, 3)
        for j = 1, n or 0, 4 do
            if found[j] ~= best then near(found[j], found[j + 2], found[j + 3]) end
        end
    else
        local around = GetReclaimablesInRect(px - 20, pz - 20, px + 20, pz + 20) or {}
        for _, p in around do
            if p ~= best and IsProp(p) and not p:BeenDestroyed() and PropMass(p) >= 3 then
                local qx, _, qz = p:GetPositionXYZ()
                near(p, qx, qz)
            end
        end
    end
    table.sort(more, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    local claimed = { id }
    for i = 1, math.min(7, Count(more)) do
        local p = more[i].p
        local pid = p.EntityId or p:GetEntityId()
        st.propClaims[pid] = { n = 1, untilTick = st.tick + 900 }
        table.insert(claimed, pid)
        IssueReclaim({ eng }, p)
    end
    eng.ReforgedClaims = claimed   -- (released when the job ends: claims that outlived their jobs locked the fields)
    if Trace and (st.tick < 2400 or (st.tick < 4200 and Fact(eng:GetUnitId()).command)) then
        LOG(string.format("Reforged AI trace %d: %s reclaims %.0f mass at %.0f,%.0f; mass %.0f%% +%.1f", st.tick, tostring(eng:GetEntityId()), PropMass(best), px, pz, st.massRatio * 100, st.massIn))
    end
    eng.ReforgedJob = { kind = 'reclaim', tick = st.tick, prop = best }
    st.reclaimJobs = (st.reclaimJobs or 0) + 1
    return true
end

-- ---------------------------------------------------------------------------------------------------------------
-- The reclaim fields (the plan: tier-one engineers sent out in numbers to reclaim whole areas, and a
-- few engineers with set targets for the larger items). The map's props summed by cell of 32, once for
-- every army (the props stand still; a cell is counted again when a crew is sent there). A crew: one engineer per
-- 250 mass of a cell, each given every prop of the cell in its own order of distance, so that it works the field
-- without a thought between props. The big rocks (120 mass and more) get two engineers each, before the fields.

local Fields   -- (shared by the armies, as Spots)
local kCell = 32

local function FieldKey(cx, cz) return cx * 1000 + cz end

-- (bp21) how many engineers a field of this mass takes, and the crews in the eight fields round one
local function CrewCap(st, mass)
    if st.L.bpSpread then return mass >= 1500 and 2 or 1 end
    return math.ceil(mass / 250)
end
local function Crowd(st, c)
    if not st.L.bpSpread then return 0 end
    local n = 0
    for i = -1, 1 do
        for j = -1, 1 do
            if i ~= 0 or j ~= 0 then n = n + (st.cellCrews[FieldKey(c.cx + i, c.cz + j)] or 0) end
        end
    end
    return n
end

local function CountCell(cx, cz)
    local x0, z0 = cx * kCell, cz * kCell
    local mass, n, big = 0, 0, {}
    -- (round 2: by ReforgedFast.Props when the engine has it, the same props in the same order)
    local fast = rawget(_G, 'ReforgedFast')
    if fast and fast.Props then
        local found, count = fast.Props(x0, z0, x0 + kCell, z0 + kCell, 3)
        for j = 1, count or 0, 4 do
            local p, m, px, pz = found[j], found[j + 1], found[j + 2], found[j + 3]
            if px >= x0 and px < x0 + kCell and pz >= z0 and pz < z0 + kCell then
                mass, n = mass + m, n + 1
                if m >= 120 then table.insert(big, { x = px, z = pz, mass = m, id = tostring(p.EntityId or p:GetEntityId()) }) end
            end
        end
        return { cx = cx, cz = cz, x = x0 + kCell / 2, z = z0 + kCell / 2, mass = mass, n = n, big = big, tick = GetGameTick() }
    end
    for _, p in (GetReclaimablesInRect(x0, z0, x0 + kCell, z0 + kCell) or {}) do
        if IsProp(p) and not p:BeenDestroyed() then
            local px, _, pz = p:GetPositionXYZ()
            if px >= x0 and px < x0 + kCell and pz >= z0 and pz < z0 + kCell then
                local m = PropMass(p)
                if m >= 3 then
                    mass, n = mass + m, n + 1
                    if m >= 120 then table.insert(big, { x = px, z = pz, mass = m, id = tostring(p.EntityId or p:GetEntityId()) }) end
                end
            end
        end
    end
    return { cx = cx, cz = cz, x = x0 + kCell / 2, z = z0 + kCell / 2, mass = mass, n = n, big = big, tick = GetGameTick() }
end

local function MakeFields()
    local w, h = GetMapSize()
    local cells = {}
    local total = 0
    for cx = 0, math.floor(w / kCell) do
        for cz = 0, math.floor(h / kCell) do
            local c = CountCell(cx, cz)
            if c.mass >= 20 then
                cells[FieldKey(cx, cz)] = c
                total = total + c.mass
            end
        end
    end
    LOG(string.format("Reforged AI: the map holds %.0f mass of reclaim in %d cells of %d", total, (function() local n = 0 for _ in cells do n = n + 1 end return n end)(), kCell))
    return { cells = cells }
end

-- a cell's count, fresh within half a minute (`prev`: the count before, so that a field being worked shows)
local function Cell(key)
    local c = Fields.cells[key]
    if c and GetGameTick() - c.tick > 300 then
        local fresh = CountCell(c.cx, c.cz)
        if fresh.mass < 20 then Fields.cells[key] = nil return nil end
        fresh.prev, fresh.prevTick = c.mass, c.tick
        Fields.cells[key] = fresh
        return fresh
    end
    return c
end

-- (round 2, plan step 6: the wrecks. Cells counted again, those within 60 of a fight ended in the last
-- two minutes first, then ten a step within 250 of home in turn (a cycle in about 25 s). Only the map's first count
-- was known: the wrecks of the fights near home were never crewed, 2,732 reclaimed from 13 to 21 minutes to M28's
-- 15,228)
local function Recount(st)
    if not Fields then return end
    if not st.recountList then
        local list, r = {}, 250
        local maxX, maxZ = math.floor(st.mapW / kCell), math.floor(st.mapH / kCell)
        for cx = math.max(0, math.floor((st.x - r) / kCell)), math.min(maxX, math.floor((st.x + r) / kCell)) do
            for cz = math.max(0, math.floor((st.z - r) / kCell)), math.min(maxZ, math.floor((st.z + r) / kCell)) do
                if Dist(cx * kCell + kCell / 2, cz * kCell + kCell / 2, st.x, st.z) <= r then table.insert(list, { cx, cz }) end
            end
        end
        st.recountList, st.recountAt = list, 1
    end
    local todo = {}
    for _, f in (st.recentFights or {}) do
        if not f.counted and st.tick - f.tick < 1200 then
            f.counted = true
            for cx = math.max(0, math.floor((f.x - 60) / kCell)), math.floor((f.x + 60) / kCell) do
                for cz = math.max(0, math.floor((f.z - 60) / kCell)), math.floor((f.z + 60) / kCell) do
                    table.insert(todo, { cx, cz })
                end
            end
        end
    end
    local n = table.getn(st.recountList)
    for i = 1, math.min(10, n) do
        table.insert(todo, st.recountList[st.recountAt])
        st.recountAt = math.mod(st.recountAt, n) + 1
    end
    for _, c in todo do
        local fresh = CountCell(c[1], c[2])
        local key = FieldKey(c[1], c[2])
        local old = Fields.cells[key]
        if fresh.mass >= 20 then
            if old then fresh.prev, fresh.prevTick = old.mass, old.tick end
            Fields.cells[key] = fresh
        elseif old then
            Fields.cells[key] = nil
        end
    end
end

-- whether a place is on our side: nearer our start than any enemy's by the margin at least
local function OurSide(st, x, z, margin)
    local home = Dist(x, z, st.x, st.z)
    for _, e in st.enemies do
        if Dist(x, z, e.x, e.z) < home + (margin or 0) then return false end
    end
    return true
end

-- the engineer takes a cell: every prop of it in its order of distance, claimed, up to 24
local function WorkCell(st, eng, c)
    local ex, ez = PosOf(eng)
    local x0, z0 = c.cx * kCell, c.cz * kCell
    local list = {}
    for _, p in (GetReclaimablesInRect(x0, z0, x0 + kCell, z0 + kCell) or {}) do
        if IsProp(p) and not p:BeenDestroyed() and PropMass(p) >= 3 then
            local pid = p.EntityId or p:GetEntityId()
            local taken = st.propClaims[pid]
            if (not taken) or taken.untilTick < st.tick then
                local px, _, pz = p:GetPositionXYZ()
                table.insert(list, { p = p, d = Dist(ex, ez, px, pz), id = tostring(pid), pid = pid })
            end
        end
    end
    if not list[1] then return false end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    IssueClearCommands({ eng })
    local claimed = {}
    for i = 1, math.min(24, Count(list)) do
        st.propClaims[list[i].pid] = { n = 1, untilTick = st.tick + 1200 }
        table.insert(claimed, list[i].pid)
        IssueReclaim({ eng }, list[i].p)
    end
    eng.ReforgedClaims = claimed
    local key = FieldKey(c.cx, c.cz)
    st.cellCrews[key] = (st.cellCrews[key] or 0) + 1
    eng.ReforgedCell = key
    eng.ReforgedJob = { kind = 'reclaim', tick = st.tick, prop = list[1].p, cell = key }
    st.reclaimJobs = (st.reclaimJobs or 0) + 1
    if Trace and st.tick < 4200 then
        LOG(string.format("Reforged AI trace %d: %s works the cell at %.0f,%.0f (%.0f away, %.0f mass in %d props, %d given, crew %d); reclaimed so far %.0f",
            st.tick, tostring(eng:GetEntityId()), c.x, c.z, Dist(ex, ez, c.x, c.z), c.mass, c.n, Count(claimed), st.cellCrews[key], st.brain:GetArmyStat('Economy_Reclaimed_Mass', 0).Value or 0))
    end
    return true
end

-- the big rocks on our side within reach: two engineers each, the nearest rock first
local function TryBig(st, eng, reach, fromHome)
    if not st.L.fields then return false end
    local ex, ez = PosOf(eng)
    -- (`fromHome`: the reach is measured from our start, not from the engineer: measured from an engineer at a far
    -- extractor, "within 150" was a rock at the map's middle, 180 from home, where six engineers in turn died to
    -- M28's raiders)
    local rx, rz = ex, ez
    if fromHome then rx, rz = st.x, st.z end
    local best, bestScore, bestCell
    for key, c in Fields.cells do
        if c.big[1] and Dist(rx, rz, c.x, c.z) < (reach or 350) + 24 and OurSide(st, c.x, c.z, fromHome and 60 or 40) then
            for _, b in c.big do
                local crews = st.bigCrews[b.id] or 0
                if crews < (st.L.bpSpread and 1 or 2) and Danger(st, b.x, b.z, 40) <= (st.L.engineerDanger or kDanger) then
                    local d = Dist(ex, ez, b.x, b.z)
                    local score = b.mass / (d + 30)
                    if not bestScore or score > bestScore then best, bestScore, bestCell = b, score, c end
                end
            end
        end
    end
    if not best then return false end
    -- (the rock itself, by its id; gone already: its cell is counted again)
    local x0, z0 = bestCell.cx * kCell, bestCell.cz * kCell
    local rock
    for _, p in (GetReclaimablesInRect(x0, z0, x0 + kCell, z0 + kCell) or {}) do
        if IsProp(p) and not p:BeenDestroyed() and tostring(p.EntityId or p:GetEntityId()) == best.id then rock = p end
    end
    if not rock or PropMass(rock) < 60 then
        Fields.cells[FieldKey(bestCell.cx, bestCell.cz)] = CountCell(bestCell.cx, bestCell.cz)
        return false
    end
    if (st.brain:GetNumUnitsAroundPoint(st.cats.enemyFighting, Ground(best.x, best.z), 30, 'Enemy') or 0) > 0 then return false end
    IssueClearCommands({ eng })
    IssueReclaim({ eng }, rock)
    local pid = rock.EntityId or rock:GetEntityId()
    local c = st.propClaims[pid]
    if c and c.untilTick >= st.tick then c.n = c.n + 1 else st.propClaims[pid] = { n = 1, untilTick = st.tick + 1200 } end
    eng.ReforgedClaims = { pid }
    st.bigCrews[best.id] = (st.bigCrews[best.id] or 0) + 1
    eng.ReforgedBig = best.id
    eng.ReforgedJob = { kind = 'reclaim', tick = st.tick, prop = rock, big = best.id }
    st.reclaimJobs = (st.reclaimJobs or 0) + 1
    if Trace and st.tick < 4200 then
        LOG(string.format("Reforged AI trace %d: %s takes the rock of %.0f at %.0f,%.0f (%.0f away, crew %d)", st.tick, tostring(eng:GetEntityId()), best.mass, best.x, best.z, Dist(ex, ez, best.x, best.z), st.bigCrews[best.id]))
    end
    return true
end

-- the richest field within reach on our side that has room for one more of its crew
-- (the cells are ranked by their last count, and only the best few are counted again: counting every cell in reach
-- for every engineer would be hundreds of searches a step)
local function TryField(st, eng, reach, margin, fromHome)
    if not st.L.fields then return false end
    local ex, ez = PosOf(eng)
    local list = {}
    local guard = (margin and margin < 0) and 60 or 36
    for key, c in Fields.cells do
        local d = Dist(ex, ez, c.x, c.z)
        local within = d
        if fromHome then within = Dist(st.x, st.z, c.x, c.z) end
        if within < (reach or 300) and c.mass >= 40 and OurSide(st, c.x, c.z, margin or 40) then
            local crews = st.cellCrews[key] or 0
            if crews < CrewCap(st, c.mass) and Danger(st, c.x, c.z, 40) <= (st.L.engineerDanger or kDanger) then
                table.insert(list, { key = key, d = d, score = c.mass / (d + 40) / (1 + Crowd(st, c)) })
            end
        end
    end
    if not list[1] then return false end
    table.sort(list, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.key < b.key
    end)
    for i = 1, math.min(5, Count(list)) do
        local key = list[i].key
        local fresh = Cell(key)
        if fresh and fresh.mass >= 40 and (st.cellCrews[key] or 0) < CrewCap(st, fresh.mass) then
            if (st.brain:GetNumUnitsAroundPoint(st.cats.enemyFighting, Ground(fresh.x, fresh.z), guard, 'Enemy') or 0) == 0 then
                return WorkCell(st, eng, fresh)
            end
        end
    end
    return false
end

-- ---------------------------------------------------------------------------------------------------------------
-- The engineers' scored choice (the core's levels, `scoredJobs`; requested: choices scored against a
-- threat map). An engineer free for the economy's ordinary work weighs, by the mass each second of its time brings:
--   the free extractor points nearest it    two a second for the horizon left after it gets there and builds, less
--                                           the extractor's cost, over that time
--   the reclaim fields and big rocks in reach   their mass, shared with the crew already there, over the walk and the
--                                           reclaiming (its build rate times reclaimRate a second)
-- each times exp(-danger / dangerScale), the danger being the enemy the threat map remembers there and half of what it
-- remembers on the way, and takes the best. The numbers are the automatic tuning's to set (horizon, reclaimRate,
-- dangerScale, mexCost).

local function BuildRate(eng)
    local r = eng.GetBuildRate and eng:GetBuildRate()
    return math.max(1, type(r) == 'number' and r or 5)
end

local function Speed(eng)
    local bp = eng:GetBlueprint()
    return math.max(0.5, (bp and bp.Physics and bp.Physics.MaxSpeed) or 1.9)
end

-- (round 6 step B) a field's weight from fresh wrecks: double within 60 of a fight ended in the last 2 minutes
local function R6Fresh(st, x, z)
    if not st.L.r6Reclaim then return 1 end
    for _, f in (st.recentFights or {}) do
        if st.tick - (f.tick or 0) < 1200 and Dist(f.x, f.z, x, z) < 60 then return 2 end
    end
    return 1
end

local function ScoredJob(st, eng, fieldsOn, mexReach, reach, minV)
    local L = st.L
    local H = L.horizon or 240
    local rate = (L.reclaimRate or 0.5) * BuildRate(eng)
    local scale = L.dangerScale or 150
    local ex, ez = PosOf(eng)
    local speed = Speed(eng)
    local function risk(x, z)
        if not st.cmd then return 1 end
        local T = st.cmd.T
        local d = Threat.Sum(T, { 'land', 'guns' }, x, z, 40) + 0.5 * Threat.Along(T, { 'land', 'guns' }, ex, ez, x, z, 30)
        return math.exp(-d / scale)
    end
    local best, bestV
    local function consider(v, kind, data)
        if v > 0 and (not bestV or v > bestV) then best, bestV = { kind = kind, data = data }, v end
    end
    -- extractor points: the four nearest that are free, on our side
    local list = Choices(st, eng, 'mex')
    local mexId = list[Count(list)]
    if mexId then
        local spots = {}
        local edge = st.tick < (L.mexEdgeUntil or 9000) and (L.mexEdge or 1.0) or 0.7
        for _, s in Spots.mass do
            local d = Dist(s.x, s.z, ex, ez)
            if (not Claimed(st, Key(s.x, s.z))) and d <= mexReach then
                local home = Dist(s.x, s.z, st.x, st.z)
                local ok = true
                for _, e in st.enemies do
                    if Dist(s.x, s.z, e.x, e.z) < home * edge then ok = false break end
                end
                if ok and L.r15Small and not R15MMexOk(st, s.x, s.z) then ok = false end
                if ok then table.insert(spots, { s = s, d = d, key = Key(s.x, s.z) }) end
            end
        end
        table.sort(spots, function(a, b)
            if a.d ~= b.d then return a.d < b.d end
            return a.key < b.key
        end)
        local build = math.max(1, (GetUnitBlueprintByName(mexId) or {}).Economy and GetUnitBlueprintByName(mexId).Economy.BuildTime or 60) / BuildRate(eng)
        local n = 0
        for _, sp in spots do
            if n >= 4 then break end
            if st.brain:CanBuildStructureAt(mexId, Ground(sp.s.x, sp.s.z)) then
                n = n + 1
                local t = sp.d / speed + build
                local v = (2 * math.max(0, H - t) - Fact(mexId).mass * (L.mexCost or 1)) / t
                consider(v * risk(sp.s.x, sp.s.z), 'mex', sp.s)
            end
        end
    end
    if fieldsOn and Fields then
        -- reclaim fields: the twelve best by mass over distance, then weighed in full
        local cand = {}
        for key, c in Fields.cells do
            if c.mass >= 40 and Dist(st.x, st.z, c.x, c.z) < reach and OurSide(st, c.x, c.z, 40) then
                local crews = st.cellCrews[key] or 0
                if crews < CrewCap(st, c.mass) then
                    local d = Dist(ex, ez, c.x, c.z)
                    local crowd = Crowd(st, c)
                    local fresh = R6Fresh(st, c.x, c.z)
                    table.insert(cand, { key = key, c = c, d = d, crews = crews, crowd = crowd, fresh = fresh, pre = fresh * c.mass / (crews + 1) / (d + 40) / (1 + crowd) })
                end
            end
        end
        table.sort(cand, function(a, b)
            if a.pre ~= b.pre then return a.pre > b.pre end
            return a.key < b.key
        end)
        for i = 1, math.min(12, Count(cand)) do
            local f = cand[i]
            local m = f.c.mass / (f.crews + 1)
            consider((f.fresh or 1) * m / (f.d / speed + m / rate) * risk(f.c.x, f.c.z) / (1 + (f.crowd or 0) * 0.5), 'field', f.key)
        end
        -- big rocks
        for key, c in Fields.cells do
            if c.big[1] and Dist(st.x, st.z, c.x, c.z) < reach + 24 and OurSide(st, c.x, c.z, 60) then
                for _, b in c.big do
                    local crews = st.bigCrews[b.id] or 0
                    if crews < (st.L.bpSpread and 1 or 2) then
                        local m = b.mass / (crews + 1)
                        local d = Dist(ex, ez, b.x, b.z)
                        consider(R6Fresh(st, b.x, b.z) * m / (d / speed + m / rate) * risk(b.x, b.z), 'big', { b = b, c = c })
                    end
                end
            end
        end
    end
    if not best then return false end
    -- (round 6 step B: asked for at least minV a second, a poorer best is left; the caller tries an extractor)
    if minV and bestV < minV then
        st.r6LastBest = bestV
        return false
    end
    if best.kind == 'mex' then
        local s = best.data
        if not eng:CanPathTo(Ground(s.x, s.z)) then
            st.claims[Key(s.x, s.z)] = st.tick + 3000
            return false
        end
        if (st.brain:GetNumUnitsAroundPoint(st.cats.enemyGround, Ground(s.x, s.z), 28, 'Enemy') or 0) > 0 then
            st.claims[Key(s.x, s.z)] = st.tick + 600
            return false
        end
        st.spreading = (st.spreading or 0) + 1
        local built = Build(st, eng, 'mex', mexId, s.x, s.z, 200)
        if built then ClaimFor(st, Key(s.x, s.z), eng) end
        return built
    elseif best.kind == 'field' then
        local fresh = Cell(best.data)
        if not fresh or fresh.mass < 40 then return false end
        if (st.brain:GetNumUnitsAroundPoint(st.cats.enemyFighting, Ground(fresh.x, fresh.z), 36, 'Enemy') or 0) > 0 then return false end
        return WorkCell(st, eng, fresh)
    else
        local b, c = best.data.b, best.data.c
        local x0, z0 = c.cx * kCell, c.cz * kCell
        local rock
        for _, p in (GetReclaimablesInRect(x0, z0, x0 + kCell, z0 + kCell) or {}) do
            if IsProp(p) and not p:BeenDestroyed() and tostring(p.EntityId or p:GetEntityId()) == b.id then rock = p end
        end
        if not rock or PropMass(rock) < 60 then
            Fields.cells[FieldKey(c.cx, c.cz)] = CountCell(c.cx, c.cz)
            return false
        end
        if (st.brain:GetNumUnitsAroundPoint(st.cats.enemyFighting, Ground(b.x, b.z), 30, 'Enemy') or 0) > 0 then return false end
        IssueClearCommands({ eng })
        IssueReclaim({ eng }, rock)
        local pid = rock.EntityId or rock:GetEntityId()
        local claim = st.propClaims[pid]
        if claim and claim.untilTick >= st.tick then claim.n = claim.n + 1 else st.propClaims[pid] = { n = 1, untilTick = st.tick + 1200 } end
        eng.ReforgedClaims = { pid }
        st.bigCrews[b.id] = (st.bigCrews[b.id] or 0) + 1
        eng.ReforgedBig = b.id
        eng.ReforgedJob = { kind = 'reclaim', tick = st.tick, prop = rock, big = b.id }
        st.reclaimJobs = (st.reclaimJobs or 0) + 1
        return true
    end
end

-- the nearest extractor on its way up a tier, for an engineer to help (v3)
local function TryHelpUpgrade(st, eng)
    local ex, ez = PosOf(eng)
    local best, bestD
    -- (a factory on its way up a tier first: four helpers cut its three minutes to one, and its units are the army)
    for _, f in st.factories do
        if not Gone(f) and f:IsUnitState('Upgrading') then
            local fx, fz = PosOf(f)
            local d = Dist(ex, ez, fx, fz)
            local helpers = f.ReforgedUpHelpers or 0
            local hands = (st.L.spearhead and st.t2Factories <= 1) and 6 or 4
            if d < 120 and helpers < hands and (not bestD or d - 200 < bestD) then best, bestD = f, d - 200 end
        end
    end
    for _, m in st.mexes do
        if not Gone(m) and m:IsUnitState('Upgrading') then
            local mx, mz = PosOf(m)
            local d = Dist(ex, ez, mx, mz)
            local helpers = m.ReforgedHelpers or 0
            if d < 120 and helpers < 4 and (not bestD or d < bestD) then best, bestD = m, d end
        end
    end
    if not best then return false end
    if EntityCategoryContains(categories.FACTORY, best) then best.ReforgedUpHelpers = (best.ReforgedUpHelpers or 0) + 1
    else best.ReforgedHelpers = (best.ReforgedHelpers or 0) + 1 end
    IssueClearCommands({ eng })
    IssueGuard({ eng }, best)
    eng.ReforgedJob = { kind = 'help', tick = st.tick, target = best }
    return true
end

local function Help(st, eng)
    -- an experimental under way first (the oldest)
    for _, p in (st.exps or {}) do
        if p.builder ~= eng and not Gone(p.builder) and p.builder:IsUnitState('Building') then
            IssueClearCommands({ eng })
            IssueGuard({ eng }, p.builder)
            eng.ReforgedJob = { kind = 'help', tick = st.tick }
            return true
        end
    end
    local ex, ez = PosOf(eng)
    -- (v3) then a builder at work on a factory, a generator or a defence, the nearest: a helping hand there finishes
    -- it sooner (the commander's triples an engineer's rate), where a traced commander stood by a factory's unit
    -- production while an engineer built the base's second factory alone for three minutes
    if st.L.reclaim then
        local bestB, bestBD
        for _, e in st.engineers do
            local job = e.ReforgedJob
            if e ~= eng and not Gone(e) and job and (job.kind == 'factory' or job.kind == 'power' or job.kind == 'defence' or job.kind == 'naval' or job.kind == 'forward') and e:IsUnitState('Building') then
                local bx, bz = PosOf(e)
                local d = Dist(ex, ez, bx, bz)
                local helpers = job.helpers or 0
                if d < 100 and helpers < 3 and (not bestBD or d < bestBD) then bestB, bestBD = e, d end
            end
        end
        if bestB then
            bestB.ReforgedJob.helpers = (bestB.ReforgedJob.helpers or 0) + 1
            IssueClearCommands({ eng })
            IssueGuard({ eng }, bestB)
            eng.ReforgedJob = { kind = 'help', tick = st.tick, builder = bestB }
            return true
        end
    end
    local best, bestD
    -- (v3: the factory with the fewest helpers, four at most each: four engineers double a factory, twenty on one add
    -- nothing; the count is of this step)
    for _, f in st.factories do
        if not Gone(f) and (not st.L.reclaim or f:GetFractionComplete() == 1) then
            local fx, fz = PosOf(f)
            if f.ReforgedHelpersTick ~= st.tick then f.ReforgedHelpersTick, f.ReforgedFacHelpers = st.tick, 0 end
            local helpers = f.ReforgedFacHelpers or 0
            local d = Dist(ex, ez, fx, fz) + helpers * 60
            if (not st.L.reclaim or helpers < 4) and (not bestD or d < bestD) then best, bestD = f, d end
        end
    end
    if not best then return false end
    best.ReforgedFacHelpers = (best.ReforgedFacHelpers or 0) + 1
    IssueClearCommands({ eng })
    IssueGuard({ eng }, best)
    if Trace and (st.tick < 2400 or (st.tick < 4200 and Fact(eng:GetUnitId()).command)) then LOG(string.format("Reforged AI trace %d: %s helps a factory; mass %.0f%% +%.1f", st.tick, tostring(eng:GetEntityId()), st.massRatio * 100, st.massIn)) end
    eng.ReforgedJob = { kind = 'help', tick = st.tick }
    return true
end

-- the props an engineer's last reclaim job claimed are free again, and its place in a field's crew
local function Release(st, eng)
    if eng.ReforgedClaims then
        for _, pid in eng.ReforgedClaims do
            local c = st.propClaims[pid]
            if c then
                c.n = c.n - 1
                if c.n <= 0 then st.propClaims[pid] = nil end
            end
        end
        eng.ReforgedClaims = nil
    end
    if eng.ReforgedCell then
        st.cellCrews[eng.ReforgedCell] = math.max(0, (st.cellCrews[eng.ReforgedCell] or 1) - 1)
        eng.ReforgedCell = nil
    end
    if eng.ReforgedBig then
        st.bigCrews[eng.ReforgedBig] = math.max(0, (st.bigCrews[eng.ReforgedBig] or 1) - 1)
        eng.ReforgedBig = nil
    end
end

-- Round 1 against M28 (2026-12-02, plan step 1b; the core's levels from 2:30): each engineer has a role for
-- life (AssignRoles, in Engineers). The base crew (2 + one per ten engineers, 2 to 8, and every engineer of tier 2 or
-- more) and the commander build what the base needs; the field engineers take extractors and reclaim only. The old
-- ladder below had the idle engineer take the first rule that fired: at 5:30 seven of 24 stood on factories and six on
-- power, at 6:25 "0 crews on 0 cells" with 16,400 mass of fields within 320.
-- (round 2, plan step 7: four hands on each big generator under way: one takes a second-tier engineer three
-- minutes alone)
local function HelpBig(st, eng)
    local counts = {}
    for _, e in st.engineers do
        local j = e.ReforgedJob
        if j and j.kind == 'help' and j.builder and not Gone(e) and not Gone(j.builder) then
            local id = j.builder:GetEntityId()
            counts[id] = (counts[id] or 0) + 1
        end
    end
    local ex, ez = PosOf(eng)
    local best, bestD
    for _, e in st.engineers do
        local j = e.ReforgedJob
        if e ~= eng and not Gone(e) and j and j.kind == 'power' and j.id and Fact(j.id).tech >= 2 and e:IsUnitState('Building')
            and (counts[e:GetEntityId()] or 0) < 4 then
            local bx, bz = PosOf(e)
            local d = Dist(ex, ez, bx, bz)
            if d < 150 and (not bestD or d < bestD) then best, bestD = e, d end
        end
    end
    if not best then return false end
    IssueClearCommands({ eng })
    IssueGuard({ eng }, best)
    eng.ReforgedJob = { kind = 'help', tick = st.tick, builder = best }
    return true
end

-- (round 2, plan step 1: a land factory gets six hands at most, the highest tier first, counted from the
-- engineers on it now, not from this step's: Help's count of this step let them pile up on one)
local function HelpLand(st, eng)
    local counts = {}
    for _, e in st.engineers do
        local j = e.ReforgedJob
        if j and j.kind == 'help' and j.factory and not Gone(e) and not Gone(j.factory) then
            local id = j.factory:GetEntityId()
            counts[id] = (counts[id] or 0) + 1
        end
    end
    local ex, ez = PosOf(eng)
    local best, bestTech, bestD
    for _, f in st.factories do
        if not Gone(f) and f:GetFractionComplete() == 1 and not EntityCategoryContains(categories.AIR, f) then
            if (counts[f:GetEntityId()] or 0) < 6 then
                local tech = Fact(f:GetUnitId()).tech
                local fx, fz = PosOf(f)
                local d = Dist(ex, ez, fx, fz)
                if not best or tech > bestTech or (tech == bestTech and d < bestD) then best, bestTech, bestD = f, tech, d end
            end
        end
    end
    if not best then return false end
    IssueClearCommands({ eng })
    IssueGuard({ eng }, best)
    eng.ReforgedJob = { kind = 'help', tick = st.tick, factory = best }
    return true
end

-- (round 6 step E2) whether the n-th engineer goes out as an extractor builder, by the variant
local function R6IsOut(st, n)
    local v = st.L.r6Outbound
    if not v then return false end
    local count = st.r6OutCount or 0
    local yes = false
    if v == 'v34' then
        yes = (n >= 5 and n <= 10) or (n >= 11 and st.tick < 3000 and count < 10 and math.mod(n, 2) == 1)
    elseif v == 'v34b' then
        yes = (n >= 7 and n <= 12) or (n >= 13 and st.tick < 3000 and count < 10 and math.mod(n, 2) == 1)
    elseif v == 'v34p2' then
        yes = (n >= 5 and n <= 10) or (n >= 11 and st.tick < 3000 and count < 16)
    end
    if yes then st.r6OutCount = count + 1 end
    return yes
end

-- (round 6 step E2) whether the n-th engineer may join the base crew: from engineer 11 ('v34', 'v34p2'), 5 and 6 or
-- from 13 ('v34b')
local function R6MayBase(st, n)
    local v = st.L.r6Outbound
    if not v then return true end
    if v == 'v34b' then return n == 5 or n == 6 or n >= 13 end
    return n >= 11
end

local function AssignRoles(st)
    local n, baseT1, free = 0, 0, {}
    for _, e in st.engineers do
        if not Gone(e) and e:GetFractionComplete() == 1 then
            n = n + 1
            if Fact(e:GetUnitId()).tech >= 2 then
                e.ReforgedRole = 'base'
            elseif e.ReforgedRole == 'base' then
                baseT1 = baseT1 + 1
            elseif not e.ReforgedRole then
                local ex, ez = PosOf(e)
                table.insert(free, { e = e, d = Dist(ex, ez, st.x, st.z), id = tostring(e:GetEntityId()) })
            end
        end
    end
    local want = math.max(2, math.min(8, 2 + math.floor(n / 10)))
    if st.L.bpReclaimers then want = math.max(3, math.min(12, math.floor(n / 6))) end
    if st.L.bpExpandRoles then want = math.max(4, math.min(12, math.floor(n / 5))) end
    table.sort(free, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    for _, f in free do
        -- (round 6 step E2: each new engineer numbered here, in order; the first four reclaim (the set opening), the
        -- outbound builders go out, the base crew only from the variant's number)
        local n
        if st.L.r6Outbound and string.sub(st.L.r6Outbound, 1, 3) == 'v34' then
            st.bpEng = (st.bpEng or 0) + 1
            n = st.bpEng
            f.e.R6N = n
            if n <= 4 then
                f.e.ReforgedBP = 'reclaim'
            elseif R6IsOut(st, n) then
                f.e.ReforgedBP = 'out'
                f.e.R6Left = st.tick
            end
        end
        -- (the outbound variants only: with them off the base crew is taken as before, whatever role an engineer had)
        local v34 = st.L.r6Outbound and string.sub(st.L.r6Outbound, 1, 3) == 'v34'
        if baseT1 < want and f.e.ReforgedBP ~= 'out' and ((not v34) or (not f.e.ReforgedBP and R6MayBase(st, n))) then
            f.e.ReforgedRole = 'base'
            baseT1 = baseT1 + 1
        else
            f.e.ReforgedRole = 'field'
        end
    end
end

-- (round 4, Spearhead) the base crew's builds for the commander and the hold point: two energy stores by 7:00 (the
-- overcharge's), from 9:00 two tier-2 guns at the hold point (the trap for their commander), from 10:00 two missile
-- defences there (their TML killed 900 of ours in both pairings)
local function Near(st, cat, x, z, r)
    local n = 0
    for _, u in (st.brain:GetListOfUnits(cat, false) or {}) do
        if not Gone(u) then
            local ux, uz = PosOf(u)
            if Dist(ux, uz, x, z) < r then n = n + 1 end
        end
    end
    return n
end

local function BuildNear(st, eng, kind, x, z)
    local id = Best(st, eng, kind)
    if not id then return false end
    local px, pz
    -- (adjacency: an energy storage touches our biggest generator, its output up)
    if kind == 'estorage' and st.L.adj then
        px, pz = AdjEStorage(st, id)
        if px then st.adjEStorage = (st.adjEStorage or 0) + 1 end
    end
    if not px then px, pz = FindPlace(st, id, x, z, 1, 8) end
    if not px then return false end
    return Build(st, eng, kind == 'estorage' and 'estorage' or 'defence', id, px, pz, 400)
end

-- ([r17-2a] step 2a, item 4, st.L.r17Radar: the level's radarAt, which only the old engineer stage read, as the
-- defence board's 'radar' job: from radarAt (2:30) one radar while none of ours stands, the best the engineer builds
-- (a T1 engineer the T1 radar), by the hold point as the old stage's core radar (round 3: where the army stands and is
-- shelled), else at home; the DevLine had built only the T2 radars of the keep, from 9:00)
function R17Radar(st, eng)
    local at = st.L.radarAt
    if not at or st.tick < at or not st.cats.radar then return false end
    if st.brain:GetCurrentUnits(st.cats.radar) >= 1 then return false end
    local x, z = st.rx or st.x, st.rz or st.z
    if st.cmd and st.cmd.hx then x, z = st.cmd.hx, st.cmd.hz end
    return BuildNear(st, eng, 'radar', x, z)
end

-- (the keep: round the seat, within 45, from 9:00, two at a time and outside the budget's shares: four missile
-- defences, two tier-2 shields, three anti-air and a tier-2 radar; the tier-1 engineers only the anti-air and radar
-- they can)
function KeepBuilds(st, eng)
    if st.tick < 5400 or Pending(st, 'keep') >= 2 then return false end
    local sx, sz = Commander.SeatOf(st)
    local tech = Fact(eng:GetUnitId()).tech
    local function want(kind, cat, n, minTech)
        if Near(st, cat, sx, sz, 45) >= n then return false end
        local id = Best(st, eng, kind)
        if not id or Fact(id).tech < minTech or not R19Old(st, kind, id) then return false end
        local px, pz = FindPlace(st, id, sx, sz, 1, 7)
        if not px then return false end
        return Build(st, eng, 'keep', id, px, pz, 500)
    end
    if tech >= 2 then
        if want('tmd', st.cats.tmd, 4, 2) then return true end
        if want('shield', st.cats.shield * categories.TECH2, 2, 2) then return true end
        if want('radar', st.cats.radar * (categories.TECH2 + categories.TECH3), 1, 2) then return true end
    end
    if want('antiAir', st.cats.antiAir, 3, 1) then return true end
    return false
end

-- (round 4, plan step 2, the volley: six tactical missile launchers at the hold point from 11:00, outside the
-- budget, building their missiles on their own)
function VolleyBuilds(st, eng)
    if st.tick < 6600 or Fact(eng:GetUnitId()).tech < 2 or Pending(st, 'volley') >= 2 then return false end
    local hx, hz = st.cmd and st.cmd.hx or st.rx, st.cmd and st.cmd.hz or st.rz
    if not hx or Near(st, st.cats.tml, hx, hz, 60) >= 6 then return false end
    local id = Best(st, eng, 'tml')
    if not id then return false end
    local px, pz = FindPlace(st, id, hx, hz, 1, 8)
    if not px then return false end
    return Build(st, eng, 'volley', id, px, pz, 600)
end

-- (and the firing: their commander remembered, seen in the last 30 s, standing still 20 s and in reach (256): every
-- launcher with a missile fires at it together)
function Volley(st)
    local tmls = {}
    for _, u in (st.brain:GetListOfUnits(st.cats.tml, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() == 1 then
            if not u.ReforgedAuto then
                u.ReforgedAuto = true
                pcall(u.SetAutoMode, u, true)
            end
            table.insert(tmls, u)
        end
    end
    if not tmls[1] or not st.cmd then return end
    if st.volleyTick and st.tick - st.volleyTick < 150 then return end
    local T = st.cmd.T
    local target
    for _, id in T.order do
        local m = T.mem[id]
        if m.command and st.tick - m.tick <= 300 and st.tick - (m.moved or st.tick) >= 200 then target = m break end
    end
    if not target then return end
    local ready = {}
    for _, u in tmls do
        local ok, n = pcall(u.GetTacticalSiloAmmoCount, u)
        local x, z = PosOf(u)
        if ok and (n or 0) >= 1 and Dist(x, z, target.x, target.z) < 250 then table.insert(ready, u) end
    end
    if table.getn(ready) < math.min(3, table.getn(tmls)) then return end
    st.volleyTick = st.tick
    st.volleys = (st.volleys or 0) + 1
    local aim = (target.unit and not target.unit.Dead and not target.unit:BeenDestroyed() and st.tick - target.tick <= 10) and target.unit or Ground(target.x, target.z)
    IssueTactical(ready, aim)
    LOG(string.format("Reforged AI: army %d: a volley of %d missiles at their commander at %.0f,%.0f (%d:%02d)", st.index, table.getn(ready), target.x, target.z, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
end

-- (round 5: by 12:00 a cluster at the hold point, from 9:00: two tier-2 guns, a tier-2 shield, two missile defences)
function EconBuilds(st, eng)
    if st.tick < 5400 or Fact(eng:GetUnitId()).tech < 2 or Pending(st, 'defence') >= 2 then return false end
    local hx, hz = st.cmd and st.cmd.hx or st.rx, st.cmd and st.cmd.hz or st.rz
    if not hx then return false end
    if Near(st, st.cats.pointDefence * categories.TECH2, hx, hz, 60) < 2 then
        local id = Best(st, eng, 'pointDefence')
        if id and Fact(id).tech >= 2 and BuildNear(st, eng, 'pointDefence', hx, hz) then return true end
    end
    if Near(st, st.cats.shield * categories.TECH2, hx, hz, 60) < 1 then
        local id = Best(st, eng, 'shield')
        if id and Fact(id).tech >= 2 and BuildNear(st, eng, 'shield', hx, hz) then return true end
    end
    if Near(st, st.cats.tmd, hx, hz, 60) < 2 and BuildNear(st, eng, 'tmd', hx, hz) then return true end
    return false
end

function SpearheadBuilds(st, eng)
    if st.tick >= 2700 and st.brain:GetCurrentUnits(st.cats.estorage) + Pending(st, 'estorage') < 2 and BuildNear(st, eng, 'estorage', st.x, st.z) then return true end
    local hx, hz = st.cmd and st.cmd.hx or st.rx, st.cmd and st.cmd.hz or st.rz
    if not hx then return false end
    if st.tick >= 5400 and Fact(eng:GetUnitId()).tech >= 2 and Near(st, st.cats.pointDefence * categories.TECH2, hx, hz, 60) < 2 and Pending(st, 'defence') < 1 then
        local id = Best(st, eng, 'pointDefence')
        if id and Fact(id).tech >= 2 and BuildNear(st, eng, 'pointDefence', hx, hz) then return true end
    end
    if st.tick >= 6000 and Fact(eng:GetUnitId()).tech >= 2 and Near(st, st.cats.tmd, hx, hz, 60) < 2 and Pending(st, 'defence') < 1 and BuildNear(st, eng, 'tmd', hx, hz) then return true end
    return false
end

-- (bp7) the blueprint: "hold the strong points, building them as the commander goes forward" and "counter its tier-2
-- mobile artillery push". bp5's killers to 17:00, ten games: gatling bots 22,137, tactical missile launchers 22,389
-- (ueb2108, uab2108), mobile missile launchers 17,994 (ual0111, uel0111), their tier-1 artillery 11,528: missiles and
-- shells into an army that holds still. Missile defences stop both kinds of missile. A second-tier engineer of the base
-- crew, from 8:00: where the army holds (the commander's front while it is up), 2 missile defences, a tier-2 shield and
-- 2 tier-2 guns; then a missile defence at each of the 4 outermost posts (a gun within 30 of one of our extractors more
-- than 60 from home). Outside the budget's shares, two under way at most
local function StrongBuilds(st, eng)
    if not st.L.bpStrong or st.tick < 4800 or Fact(eng:GetUnitId()).tech < 2 or Pending(st, 'strong') >= 2 then return false end
    local function want(kind, cat, x, z, r, n)
        if Near(st, cat, x, z, r) >= n then return false end
        local id = Best(st, eng, kind)
        if not id or Fact(id).tech < 2 then return false end
        local px, pz = FindPlace(st, id, x, z, 1, 7)
        if not px then return false end
        if Build(st, eng, 'strong', id, px, pz, 500) then
            st.bpStrong = (st.bpStrong or 0) + 1
            return true
        end
        return false
    end
    local hx, hz = st.cmd and st.cmd.hx or st.rx, st.cmd and st.cmd.hz or st.rz
    -- (bp16: the strong point that stands within 80 of the hold point is topped up there; a new one only while fewer
    -- than six of our tier-2 guns stand, three strong points. The hold point moves with the commander's front, and
    -- every place it stood got its own: 39 strong-point builds by 11:00 and 65 by 15:00 (seed 777, start 1), 18,200
    -- mass ordered by 17:00, our standing defences 10,894 mass at 16:58 to M28's 1,470, its army 26,998 to our 16,419)
    if st.L.bpAnchor and hx then
        local nx, nz, nd
        local total = 0
        for _, u in (st.brain:GetListOfUnits(st.cats.pointDefence * (categories.TECH2 + categories.TECH3), false) or {}) do
            if not Gone(u) then
                total = total + 1
                local ux, uz = PosOf(u)
                local d = Dist(ux, uz, hx, hz)
                if d < 80 and ((not nd) or d < nd) then nx, nz, nd = ux, uz, d end
            end
        end
        if nx then hx, hz = nx, nz
        elseif total >= 6 then hx = nil end
        -- ([r17-2a] counted for the defence line: topped up at a standing one, or held at six)
        if nx then st.bpAnchorAt = (st.bpAnchorAt or 0) + 1 elseif not hx then st.bpAnchorCap = (st.bpAnchorCap or 0) + 1 end
    end
    if hx and Danger(st, hx, hz, 40) <= (st.L.engineerDanger or kDanger) then
        if want('tmd', st.cats.tmd, hx, hz, 50, 2) then return true end
        -- (bp8: no shield. The hold point moves with the commander and each place got one: 7 shields drew 1,400 of our
        -- +1,800 energy at 13:58 and the store stood at 0% from 15:00, every upgrade refused (the spy's energy line))
        if not st.L.bpEnergy and want('shield', st.cats.shield * categories.TECH2, hx, hz, 50, 1) then return true end
        if want('pointDefence', st.cats.pointDefence * (categories.TECH2 + categories.TECH3), hx, hz, 50, 2) then return true end
    end
    local list = {}
    for _, m in st.mexes do
        if not Gone(m) and m:GetFractionComplete() == 1 then
            local mx, mz = PosOf(m)
            local d = Dist(mx, mz, st.x, st.z)
            if d > 60 and Near(st, st.cats.pointDefence, mx, mz, 30) > 0 then table.insert(list, { x = mx, z = mz, d = d }) end
        end
    end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d > b.d end
        return a.x < b.x
    end)
    for i = 1, math.min(4, table.getn(list)) do
        local m = list[i]
        if Danger(st, m.x, m.z, 40) <= (st.L.engineerDanger or kDanger) and want('tmd', st.cats.tmd, m.x, m.z, 30, 1) then return true end
    end
    return false
end

-- (bp18) the shore. A spy line of their units within 130 of our start (seed 4242, start 1): 4 on water at 11:58 and
-- 12:58 that no tank of ours can path to, 6 at 13:58, 17 at 15:58 (14 frigates); the long fights beside our base lost
-- 4 to 15 times what they killed. Their frigate (uas0103): 290 mass, 59 a second at 33; our tier-2 gun (ueb2301): 540,
-- 123 at 50, firing on the water. A second-tier engineer of the base crew: where their nearest ship remembered within
-- 160 of home stands, the land point nearest it on the way home, and tier-2 guns there, two and one more per three
-- ships remembered, six at most; two under way at most
local function ShoreBuilds(st, eng)
    if not st.L.bpShore or st.tick < 4800 or Fact(eng:GetUnitId()).tech < 2 or Pending(st, 'shore') >= 2 then return false end
    local ships = st.cmd and st.cmd.ships
    if not ships or not ships[1] then return false end
    Why(st, 'shore: ships seen')
    local best, bestD
    for _, m in ships do
        local d = Dist(m.x, m.z, st.x, st.z)
        if d < 160 and ((not bestD) or d < bestD or (d == bestD and m.id < best.id)) then best, bestD = m, d end
    end
    if not best then return Why(st, 'shore: none within 160') end
    local dx, dz = st.x - best.x, st.z - best.z
    local d = math.max(1, math.sqrt(dx * dx + dz * dz))
    local lx, lz
    local step = 0
    while step < d do
        local x, z = best.x + dx / d * step, best.z + dz / d * step
        if GetSurfaceHeight(x, z) <= GetTerrainHeight(x, z) + 0.1 then
            lx, lz = x + dx / d * 6, z + dz / d * 6
            break
        end
        step = step + 4
    end
    if not lx or Dist(lx, lz, best.x, best.z) > 45 then return Why(st, 'shore: no land within 45') end
    local want = math.min(6, 2 + math.floor(table.getn(ships) / 3))
    if Near(st, st.cats.pointDefence * (categories.TECH2 + categories.TECH3), lx, lz, 40) >= want then return Why(st, 'shore: enough') end
    if Danger(st, lx, lz, 30) > (st.L.engineerDanger or kDanger) then return Why(st, 'shore: danger') end
    local id = Best(st, eng, 'pointDefence')
    if not id or Fact(id).tech < 2 then return false end
    local px, pz = FindPlace(st, id, lx, lz, 1, 8)
    if not px then return Why(st, 'shore: no place') end
    if Build(st, eng, 'shore', id, px, pz, 500) then
        st.bpShore = (st.bpShore or 0) + 1
        return true
    end
    return false
end

-- (bp19) the water nearest home: rings of 8 out to 220, points with 2 or more of water over the ground, the nearest
-- first (found once, in a fixed order)
local function NavalSpots(st)
    if st.navalSpots then return st.navalSpots end
    local out = {}
    for r = 16, 220, 8 do
        local n = math.max(8, math.floor(2 * math.pi * r / 8))
        for k = 0, n - 1 do
            local a = 2 * math.pi * k / n
            local x, z = st.x + r * math.cos(a), st.z + r * math.sin(a)
            if x > 12 and z > 12 and x < st.mapW - 12 and z < st.mapH - 12 and GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) >= 2 then
                table.insert(out, { x = x, z = z, d = r })
                if table.getn(out) >= 60 then break end
            end
        end
        if table.getn(out) >= 60 then break end
    end
    st.navalSpots = out
    local first = out[1]
    LOG(string.format("Reforged AI: army %d: %d water points within 220 of home%s", st.index, table.getn(out),
        first and string.format(", the nearest at %.0f, %.0f (%.0f away)", first.x, first.z, first.d) or ""))
    return out
end

-- (bp19) a naval factory: from 6:00 (or once a ship of theirs is remembered), on the water nearest home, by a
-- first-tier engineer within 200 of it; a second once they have eight ships remembered and the store has a third
local function NavalBuilds(st, eng)
    if not st.L.bpNavy or Fact(eng:GetUnitId()).command or Pending(st, 'naval') >= 1 then return false end
    local ships = st.cmd and st.cmd.ships
    local nShips = ships and table.getn(ships) or 0
    if st.tick < (st.L.bpNavyAA and 3000 or 3600) and nShips == 0 then return false end
    -- (bp27: anti-air by each finished naval factory, two turrets on the land nearest it)
    if st.L.bpNavyAA and Pending(st, 'navalAA') < 1 then
        for _, f in st.factories do
            if not Gone(f) and EntityCategoryContains(categories.NAVAL, f) and f:GetFractionComplete() == 1 then
                local fx, fz = PosOf(f)
                local ex1, ez1 = PosOf(eng)
                if Dist(fx, fz, ex1, ez1) < 150 and (f.ReforgedAA or 0) < 2 and Near(st, st.cats.antiAir, fx, fz, 70) < 2 then
                    -- (the land nearest the factory, on the way home)
                    local dx, dz = st.x - fx, st.z - fz
                    local d = math.max(1, math.sqrt(dx * dx + dz * dz))
                    local lx, lz
                    for step = 4, math.min(60, d), 4 do
                        local x, z = fx + dx / d * step, fz + dz / d * step
                        if GetSurfaceHeight(x, z) <= GetTerrainHeight(x, z) + 0.1 then lx, lz = x, z break end
                    end
                    local aaList = Choices(st, eng, 'antiAir')
                    local id = aaList[Count(aaList)]
                    if lx and id then
                        local px, pz = FindPlace(st, id, lx, lz, 0, 3)
                        if px and Build(st, eng, 'navalAA', id, px, pz, 400) then
                            st.navalAA = (st.navalAA or 0) + 1
                            f.ReforgedAA = (f.ReforgedAA or 0) + 1
                            return true
                        end
                    end
                end
            end
        end
    end
    local want = (nShips >= 8 and st.massRatio > 0.3) and 2 or 1
    -- (bp21: two from the first, three on ten ships remembered; six submarines at least, four hands on each factory
    -- while short. One naval factory made six submarines in thirteen minutes, never two alive, against 17 ships at 12:00)
    want = (nShips >= 10 and st.massRatio > 0.3) and 3 or 2
    local ex0, ez0 = PosOf(eng)
    if st.navyCount and st.navyWant and st.navyCount < st.navyWant then
        local counts = {}
        for _, e in st.engineers do
            local j = e.ReforgedJob
            if j and j.kind == 'help' and j.factory and j.naval and not Gone(e) and not Gone(j.factory) then
                local fid = j.factory:GetEntityId()
                counts[fid] = (counts[fid] or 0) + 1
            end
        end
        for _, f in st.factories do
            if not Gone(f) and f:GetFractionComplete() == 1 and EntityCategoryContains(categories.NAVAL, f) and (counts[f:GetEntityId()] or 0) < 4 then
                local fx, fz = PosOf(f)
                if Dist(fx, fz, ex0, ez0) < 150 then
                    IssueClearCommands({ eng })
                    IssueGuard({ eng }, f)
                    eng.ReforgedJob = { kind = 'help', tick = st.tick, factory = f, naval = true }
                    st.navyHelps = (st.navyHelps or 0) + 1
                    return true
                end
            end
        end
    end
    if st.navalFactories >= want then return false end
    local spots = NavalSpots(st)
    if not spots[1] then return false end
    local list = Choices(st, eng, 'navalFactory')
    local id = list[Count(list)]
    if not id then return false end
    local ex, ez = PosOf(eng)
    for i, s in spots do
        if i > 30 then break end
        if Dist(s.x, s.z, ex, ez) < 200 and Danger(st, s.x, s.z, 40) <= (st.L.engineerDanger or kDanger) then
            local px, pz = FindPlace(st, id, s.x, s.z, 0, 2)
            if px then
                if Build(st, eng, 'naval', id, px, pz, 900) then
                    st.navalSpot = { x = px, z = pz }
                    st.bpNaval = (st.bpNaval or 0) + 1
                    LOG(string.format("Reforged AI: army %d at %d:%02d: a naval factory (%s) at %.0f, %.0f, %.0f from home", st.index,
                        math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), id, px, pz, Dist(px, pz, st.x, st.z)))
                    return true
                end
                return false
            end
        end
    end
    return Why(st, 'naval: no place')
end

-- (2026-12-06, the AI matrix: the lower levels' navy) a naval map: water within reach of home, and a third of the map
-- water or no land way to an enemy
local function PlainNavalMap(st)
    if st.navalMap ~= nil then return st.navalMap end
    if not st.pathChecked then return false end
    local water, total = 0, 0
    for i = 0, 31 do
        for j = 0, 31 do
            local x, z = (i + 0.5) * st.mapW / 32, (j + 0.5) * st.mapH / 32
            total = total + 1
            if GetTerrainHeight(x, z) < GetSurfaceHeight(x, z) - 0.1 then water = water + 1 end
        end
    end
    local share = water / total
    local spots = NavalSpots(st)
    st.navalMap = (spots[1] ~= nil) and (share >= 0.3 or not st.landPath)
    LOG(string.format("Reforged AI: army %d: the map is %.0f%% water, %s land way to an enemy: %s", st.index, share * 100,
        st.landPath and 'a' or 'no', st.navalMap and 'a navy' or 'no navy'))
    return st.navalMap
end

-- an engineer's naval factory, at the water nearest it within 200 (one more beyond the first only on +25 of mass)
local function PlainNavalBuild(st, eng)
    local L = st.L
    if st.tick < L.navalAt or st.navalFactories >= L.navalCap or Pending(st, 'naval') >= 1 then return false end
    if st.navalFactories >= 1 and st.massIn < 25 then return false end
    if st.massIn < 8 or not PlainNavalMap(st) then return false end
    local list = Choices(st, eng, 'navalFactory')
    local id = list[Count(list)]
    if not id then return false end
    local ex, ez = PosOf(eng)
    for i, s in NavalSpots(st) do
        if i > 30 then break end
        if Dist(s.x, s.z, ex, ez) < 200 then
            local px, pz = FindPlace(st, id, s.x, s.z, 0, 2)
            if px then
                if Build(st, eng, 'naval', id, px, pz, 900) then
                    LOG(string.format("Reforged AI: army %d at %d:%02d: a naval factory (%s) at %.0f, %.0f, %.0f from home", st.index,
                        math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), id, px, pz, Dist(px, pz, st.x, st.z)))
                    return true
                end
                return false
            end
        end
    end
    return Why(st, 'naval: no place')
end

local function JobCore(st, eng, isCommander, needPower)
    if not isCommander and eng.ReforgedRole ~= 'base' then
        -- (the worker's change on the plan: at a full store the mass is lost; a field engineer then builds a factory
        -- short of the count, else helps one, before it looks for more mass)
        if st.massRatio > 0.85 then
            if st.landFactories < WantedFactories(st) and TryFactory(st, eng) then return end
            if Help(st, eng) then return end
        end
        -- (round 2, plan step 1: one field engineer in three, by id, digs only, within 150 of home, until
        -- 7:00: we had reclaimed 176 at 7:00 to M28's 2,021, with 3,622 mass lying within 150 of the start)
        -- (tried and taken out, 2026-12-02: with a third of the field engineers barred from extractors to 7:00 we had
        -- 15 to 20 extractors at 7:00 to round 1's 25 to 28 in four games, and lost two minutes sooner on average)
        local digger = false
        if digger then
            if ScoredJob(st, eng, true, 0, 150) then return end
            if TryReclaim(st, eng, 120, 8) then return end
        else
            -- the field: an extractor, a field or a rock by the mass a second of its time, then the rocks at hand
            if ScoredJob(st, eng, true, 600, math.min(350, 60 + st.tick / 15)) then return end
            if TryReclaim(st, eng, 120, 12) then return end
        end
        -- (round 2: the last rung a land factory's helping hand with a fifth of the store, six to a factory; a wait only
        -- below that. 70 of 103 engineers stood on "wait" at 12:50 with the store at 54%)
        if st.massRatio > 0.2 and HelpLand(st, eng) then return end
        eng.ReforgedJob = { kind = 'wait', tick = st.tick }
        st.lastWait = st.tick
        return
    end
    -- the base crew and the commander
    if isCommander and TryMex(st, eng, true, 40) then return end
    if st.landFactories + st.airFactories == 0 and TryFactory(st, eng) then return end
    if needPower and TryPower(st, eng, isCommander) then return end
    if needPower and not isCommander and HelpBig(st, eng) then return end
    if st.landFactories < WantedFactories(st) and st.massRatio > ((st.L.bpArmy and st.tick >= 3600) and 0.1 or 0.25) and TryFactory(st, eng) then return end
    if st.L.spearhead and SpearheadBuilds(st, eng) then return end
    if st.L.bpShore and ShoreBuilds(st, eng) then return end
    -- (round 11, N1 / M1: missile defences, the naval yards' anti-air, torpedo launchers; R11Builds, before the naval
    -- factory's own helping hands take the base crew)
    if (st.L.r11Navy or st.L.r11Tmd) and not isCommander and R11Builds(st, eng) then return end
    if st.L.bpNavy and not isCommander and NavalBuilds(st, eng) then return end
    if st.L.bpStrong and not st.bpBack and StrongBuilds(st, eng) then return end
    if st.L.keep and KeepBuilds(st, eng) then return end
    if st.L.bpStrong and StrongBuilds(st, eng) then return end
    if st.L.volley and VolleyBuilds(st, eng) then return end
    if st.L.econ and EconBuilds(st, eng) then return end
    if (st.brain:GetCurrentUnits(st.cats.radar) < 1 or (st.L.v3eyes ~= false and st.cmd and st.cmd.hx and RadarsNear(st, st.cmd.hx, st.cmd.hz) == 0)) and Pending(st, 'defence') < 1 and TryDefence(st, eng, true) then return end
    if not isCommander and TryHelpUpgrade(st, eng) then return end
    if TryDefence(st, eng) then return end
    if st.massRatio > 0.15 and Help(st, eng) then return end
    if TryReclaim(st, eng, 90, 10) then return end
    -- (the base crew waits whenever the base needs nothing: that is no sign of too many engineers, and counted it
    -- stopped every engineer from 5:00, 15 extractors at 7:00 to round 1's 28)
    if not isCommander then eng.ReforgedJob = { kind = 'wait', tick = st.tick } end
end

-- =================================================================================================================
-- The blueprint to beat M28 (goals/ai-blueprint.md, 2026-12-03; the levels with `blueprint`). The plan, built
-- as written and to be made better until it wins:
--   the opening   the commander drops a land factory beside the first extractor; the factory makes tier-1
--                 engineers, the first four out reclaiming; the commander builds 2 power, 2 extractors, 2 power,
--                 2 extractors, 2 power, a second land factory (it makes the fighting units) with an anti-air
--                 turret between the two, 2 more power, an air factory: three factories
--   the push      then the commander goes up to the front line to fight their army and slow it, reclaiming the big
--                 things there; kept alive (back when hurt or shelled), pulled back once everything is built
--   the engineers a great many tier 1: most reclaiming in bulk, some building the other extractors and then
--                 reclaiming, some following the commander (the extractors behind it, posts with defences along the
--                 way), some going back to the extractors to build strong points round them

local kOpen = { 'land', 'power', 'power', 'mex', 'mex', 'power', 'power', 'mex', 'mex', 'power', 'power', 'land', 'aa', 'power', 'power', 'air' }
-- (bp26, M28's order: the start's extractors, the hydrocarbon point with generators and the air factory by it, then a
-- second land factory and an anti-air turret at home)
local kOpenM28 = { 'land', 'mex', 'mex', 'mex', 'mex', 'power', 'power', 'power', 'power', 'air', 'land', 'aa' }

local function Cheapest(st, eng, kind)
    local list = Choices(st, eng, kind)
    return list[Count(list)]
end

-- the commander's opening, one build each time it stands idle; true while the opening holds it
local function OpeningStep(st, acu)
    st.bpAt = st.bpAt or 1
    local kOpen = st.L.bpM28Open and kOpenM28 or kOpen
    -- (round 15 M, r15Small: on a small map the commander's three land factories, no air factory, no anti-air turret)
    if st.L.r15Small and R15MSmall(st) then kOpen = R15M.open end
    if st.bpAt > table.getn(kOpen) then
        -- (the last, the air factory, finished before it goes up: it left an air factory begun and never built)
        if not st.bpPushed then
            if not acu:IsIdleState() then return true end
            st.bpPushed = st.tick
            LOG(string.format("Reforged AI: army %d: three factories; the commander goes up at %d:%02d", st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
        end
        return false
    end
    -- (bp26: M28's first engineer goes to the hydrocarbon point at once; the commander's own list goes on meanwhile)
    if (st.L.bpM28Open or st.L.r6Energy) and not st.bpHydroOrdered then
        local best, bestD
        for _, s in Spots.hydro do
            local d = Dist(s.x, s.z, st.x, st.z)
            if d < 130 and ((not bestD) or d < bestD) then best, bestD = s, d end
        end
        if not best then st.bpHydroOrdered = true end
        local eng
        for _, e in st.engineers do
            if best and not eng and not Gone(e) and e:GetFractionComplete() == 1 and Fact(e:GetUnitId()).tech == 1 then eng = e end
        end
        if best and eng then
            local id
            for _, h in EntityCategoryGetUnitList(st.cats.hydro) do
                if eng:CanBuild(h) then id = h break end
            end
            if id and Free(st, id, best.x, best.z, 1) then
                Release(st, eng)
                if Build(st, eng, 'power', id, best.x, best.z, 900) then
                    st.bpHydro = { best.x, best.z }
                    LOG(string.format("Reforged AI: army %d: the first engineer to the hydrocarbon point %.0f away at %d:%02d", st.index, bestD, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
                end
            end
            st.bpHydroOrdered = true
        end
    end
    -- (bp26: the commander helping the hydrocarbon's engineer: until the plant stands (the engineer idle again) or 90 s)
    local job = acu.ReforgedJob
    if job and job.kind == 'help' and job.builder then
        local b = job.builder
        if Gone(b) or b:IsIdleState() or not b:IsUnitState('Building') or st.tick - job.tick > 900 then
            IssueClearCommands({ acu })
            acu.ReforgedJob = nil
        else
            return true
        end
    end
    if not acu:IsIdleState() then return true end
    local item = kOpen[st.bpAt]
    local ok = false
    if item == 'land' then
        local id = Cheapest(st, acu, 'landFactory')
        local cx, cz = st.x, st.z
        if not st.bpF1 then
            -- (the first beside the mass point nearest the start)
            local best, bestD
            for _, s in Spots.mass do
                local d = Dist(s.x, s.z, st.x, st.z)
                if not bestD or d < bestD then best, bestD = s, d end
            end
            if best then cx, cz = best.x, best.z end
        else
            cx, cz = st.bpF1[1], st.bpF1[2]
        end
        local x, z
        if id then x, z = FindPlace(st, id, cx, cz, 1, 5) end
        if x then
            ok = Build(st, acu, 'factory', id, x, z, 500)
            if ok then
                if not st.bpF1 then st.bpF1 = { x, z } else st.bpF2 = { x, z } end
            end
        end
    elseif item == 'hydro' then
        -- (bp26: the nearest hydrocarbon point within 130 of the start, as M28's: built by an engineer (a commander
        -- can't build one), the commander walking out to help it, then building the generators and the air factory there)
        local eng, id
        local best, bestD
        for _, s in Spots.hydro do
            local d = Dist(s.x, s.z, st.x, st.z)
            if d < 130 and ((not bestD) or d < bestD) then best, bestD = s, d end
        end
        if best then
            local ed
            for _, e in st.engineers do
                if not Gone(e) and e:GetFractionComplete() == 1 and Fact(e:GetUnitId()).tech == 1 then
                    local ex, ez = PosOf(e)
                    local d = Dist(ex, ez, best.x, best.z)
                    if (not ed) or d < ed then eng, ed = e, d end
                end
            end
        end
        if eng then
            for _, h in EntityCategoryGetUnitList(st.cats.hydro) do
                if eng:CanBuild(h) then id = h break end
            end
        end
        if best and eng and id and Free(st, id, best.x, best.z, 1) then
            Release(st, eng)
            if Build(st, eng, 'power', id, best.x, best.z, 900) then
                st.bpHydro = { best.x, best.z }
                IssueClearCommands({ acu })
                IssueGuard({ acu }, eng)
                acu.ReforgedJob = { kind = 'help', tick = st.tick, builder = eng }
                ok = true
            end
        elseif best and not eng and st.tick < 900 then
            return true   -- (no engineer yet: the step waits for one)
        else
            st.bpTries = 2   -- (none to be had: passed over)
        end
    elseif item == 'power' then
        local id = Cheapest(st, acu, 'power')
        local x, z
        -- (bp26: by the hydrocarbon plant, as M28's, while the commander is out there; else at home)
        local cx, cz = st.x, st.z
        if st.L.bpM28Open and st.bpHydro and st.bpAt >= 6 and st.bpAt <= 9 then cx, cz = st.bpHydro[1], st.bpHydro[2] end
        -- (round 6 step 1: touching a factory where there is room)
        if id and st.L.r6Energy then
            x, z = Adjacent(st, id)
            if x then st.r6Adjacent = (st.r6Adjacent or 0) + 1 end
        end
        if id and not x then x, z = FindPlace(st, id, cx, cz, 1, 7) end
        if x then ok = Build(st, acu, 'opening', id, x, z, 300) end
    elseif item == 'mex' then
        ok = TryMex(st, acu, true, st.L.bpM28Open and 60 or 150)
    elseif item == 'aa' then
        local id = Cheapest(st, acu, 'antiAir')
        local cx, cz = st.x, st.z
        if st.bpF1 and st.bpF2 then cx, cz = (st.bpF1[1] + st.bpF2[1]) / 2, (st.bpF1[2] + st.bpF2[2]) / 2 end
        local x, z
        if id then x, z = FindPlace(st, id, cx, cz, 0, 4) end
        if x then ok = Build(st, acu, 'opening', id, x, z, 300) end
    elseif item == 'air' then
        local id = Cheapest(st, acu, 'airFactory')
        local x, z
        local cx, cz = st.x, st.z
        if st.L.bpM28Open and st.bpHydro then cx, cz = st.bpHydro[1], st.bpHydro[2] end
        if id then x, z = FindPlace(st, id, cx, cz, 2, 8) end
        if x then ok = Build(st, acu, 'factory', id, x, z, 500) end
    end
    if ok then
        st.bpTries = 0
        LOG(string.format("Reforged AI: army %d: the opening's %d, %s, at %d:%02d", st.index, st.bpAt, item, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
        st.bpAt = st.bpAt + 1
    else
        -- (a build that cannot be placed is passed over after three tries)
        st.bpTries = (st.bpTries or 0) + 1
        if st.bpTries >= 3 then
            LOG(string.format("Reforged AI: army %d: the opening's %d, %s, passed over", st.index, st.bpAt, item))
            st.bpTries = 0
            st.bpAt = st.bpAt + 1
        end
    end
    return true
end

-- the front: 45% of the way to the nearest enemy start, never nearer it than 150
function FrontPoint(st)
    local ex, ez, best
    for _, e in st.enemies do
        local d = Dist(e.x, e.z, st.x, st.z)
        if not best or d < best then ex, ez, best = e.x, e.z, d end
    end
    if not ex then return st.x, st.z end
    local f = math.max(0.15, math.min(0.35, (best - 150) / math.max(1, best)))
    local x, z = st.x + (ex - st.x) * f, st.z + (ez - st.z) * f
    -- (out of the reach of their guns, launchers and ships remembered there: towards home, 20 at a time; it walked
    -- into their forward point defence at 45% of the way and died at 7:28)
    for i = 1, 10 do
        if not Commander.IsUnsafe(st, x, z) and Danger(st, x, z, 30) <= 0 then break end
        local dx, dz = st.x - x, st.z - z
        local d = math.sqrt(dx * dx + dz * dz)
        if d < 25 then return st.x, st.z end
        x, z = x + dx / d * 20, z + dz / d * 20
    end
    return x, z
end

-- the commander up at the front: true while it is up (false once pulled back: the keep has it)
local function PushStep(st, acu)
    if st.bpBack then return false end
    -- (pulled back once everything is built: 13:00)
    if st.tick >= (st.L.bpBackAt or 7800) then
        st.bpBack = st.tick
        LOG(string.format("Reforged AI: army %d: the commander comes back at %d:%02d", st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
        return false
    end
    Commander.Fire(st, acu)
    local ax, az = PosOf(acu)
    local hp = acu:GetHealth() / math.max(1, acu:GetMaxHealth())
    local tick = st.tick
    local function go(x, z, aggressive)
        if Dist(ax, az, x, z) > 12 and ((not acu.ReforgedGo) or tick - acu.ReforgedGo > 30) then
            acu.ReforgedGo = tick
            IssueClearCommands({ acu })
            if aggressive then IssueAggressiveMove({ acu }, Ground(x, z)) else IssueMove({ acu }, Ground(x, z)) end
            return true
        end
        return false
    end
    -- hurt: home under 40%, back to the strongpoint under 60%
    -- (its health over the last 5 s: losing over 6% of it so fast, to anything, it falls back to be mended; four of
    -- ten died on the push at 11 to 14 minutes, at 27 to 39%, to their commander, a missile and their artillery)
    acu.ReforgedHp = acu.ReforgedHp or {}
    table.insert(acu.ReforgedHp, { tick = tick, hp = hp })
    while acu.ReforgedHp[2] and tick - acu.ReforgedHp[2].tick >= 50 do table.remove(acu.ReforgedHp, 1) end
    local old = acu.ReforgedHp[1]
    local bleeding = old and tick - old.tick >= 30 and old.hp - hp > 0.06
    if hp < 0.75 or bleeding or (acu.ReforgedMending and hp < 0.95) then
        -- (home to be mended, under 60%, until 90%: one at 35% sat at the strongpoint and a missile finished it)
        acu.ReforgedMending = true
        local sx, sz = Commander.SeatOf(st)
        go(sx, sz, false)
        Commander.Mend(st, acu)
        return true
    end
    acu.ReforgedMending = nil
    local fx, fz = FrontPoint(st)
    -- (the army holds where the commander goes: it fights beside it; and the commander waits for six of it there)
    st.rx, st.rz = fx, fz
    if st.cmd then st.cmd.hx, st.cmd.hz = fx, fz end
    local escort = 0
    for _, u in (st.brain:GetUnitsAroundPoint(st.cats.landArmy, Ground(ax, az), 50, 'Ally') or {}) do
        if u:GetArmy() == st.index then escort = escort + 1 end
    end
    if escort < 6 and Dist(ax, az, st.x, st.z) > 60 then
        local sx, sz = st.x + (fx - st.x) * 0.5, st.z + (fz - st.z) * 0.5
        if Dist(ax, az, sx, sz) > 30 then
            go(sx, sz, true)
            return true
        end
    end
    -- (bp7) a leash: never more than 45 past its front point nor 110 from it. Its attack-moves at what came near chased
    -- their raiders across the map: one stood 54 from M28's start at 11:58 with 5 of ours by it and died at 13:01 on
    -- the way back, at 9%, to their gunships (bp6, seed 2, start 1)
    if st.L.bpStrong and (Dist(ax, az, st.x, st.z) - Dist(fx, fz, st.x, st.z) > 45 or Dist(ax, az, fx, fz) > 110) then
        acu.ReforgedGo = nil
        go(fx, fz, false)
        st.bpLeash = (st.bpLeash or 0) + 1
        return true
    end
    -- shelled (over 4% of its health in 5 s with nothing of theirs in its reach): a step back, out of their reach
    local reach = 30
    local near = st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(ax, az), reach, 'Enemy') or {}
    if old and tick - old.tick >= 50 and old.hp - hp > 0.04 and not near[1] then
        local dx, dz = st.x - ax, st.z - az
        local d = math.max(1, math.sqrt(dx * dx + dz * dz))
        acu.ReforgedGo = nil
        go(ax + dx / d * 40, az + dz / d * 40, false)
        st.bpShelled = (st.bpShelled or 0) + 1
        return true
    end
    -- their commander within 40 and fewer than 15 of ours by ours: a step back (it killed one at 13:28)
    for _, f in (st.brain:GetUnitsAroundPoint(categories.COMMAND, Ground(ax, az), 40, 'Enemy') or {}) do
        if not f.Dead and escort < 15 then
            local dx, dz = st.x - ax, st.z - az
            local d = math.max(1, math.sqrt(dx * dx + dz * dz))
            acu.ReforgedGo = nil
            go(ax + dx / d * 40, az + dz / d * 40, false)
            return true
        end
    end
    -- enemies at hand: it fights (attack-move at them)
    local foes = st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(ax, az), 45, 'Enemy') or {}
    if foes[1] then
        if acu:IsIdleState() or not acu:IsUnitState('Attacking') then
            local x, _, z = foes[1]:GetPositionXYZ()
            acu.ReforgedGo = nil
            go(x, z, true)
        end
        return true
    end
    -- else the big things to reclaim near it, then on to the front
    if acu:IsIdleState() and Dist(ax, az, fx, fz) < 60 then
        if TryReclaim(st, acu, 50, 30) then return true end
    end
    if not (acu.ReforgedJob and acu.ReforgedJob.kind == 'reclaim' and not acu:IsIdleState()) then go(fx, fz, true) end
    return true
end

-- the engineers' parts, given in the order they come out: the first four reclaim, the next four build extractors
-- (then reclaim); after that of every ten six reclaim, two build extractors, one follows the commander, one goes
-- back to fortify the extractors
local function BPRole(st, eng)
    if eng.ReforgedBP then return eng.ReforgedBP end
    local n
    if eng.R6N then n = eng.R6N else
        st.bpEng = (st.bpEng or 0) + 1
        n = st.bpEng
    end
    local r
    -- (round 6 step E, review 4: the v35 variants, by number as the engineer first takes a job)
    local v35 = st.L.r6Outbound and string.sub(st.L.r6Outbound, 1, 3) == 'v35'
    if v35 then
        local x = st.L.r6Outbound == 'v35x'
        local out = x and { [2] = true, [4] = true, [7] = true, [9] = true, [11] = true } or { [5] = true, [7] = true, [9] = true, [11] = true }
        local base = { [6] = true, [8] = true, [10] = true }
        if x then base = { [8] = true, [10] = true } end
        local rec = x and { [1] = true, [3] = true, [5] = true, [6] = true } or { [1] = true, [2] = true, [3] = true, [4] = true }
        local r35
        if out[n] then r35 = 'out'
        elseif base[n] then r35 = 'base'
        elseif rec[n] then r35 = 'reclaim'
        elseif n >= 12 and st.tick < 3000 and (st.r6OutCount or 0) < 10 and math.mod(n, 2) == 0 then r35 = 'out' end
        if r35 == 'out' then
            st.r6OutCount = (st.r6OutCount or 0) + 1
            eng.R6Left = st.tick
            eng.R6N = n
        elseif r35 == 'base' then
            eng.ReforgedRole = 'base'
        end
        if r35 then
            eng.ReforgedBP = (r35 == 'base') and 'basecrew' or r35
            return eng.ReforgedBP
        end
    end
    -- (round 6 step E, variant 1: free points within 150 of home)
    local nearFree = 0
    if st.L.r6OpenSplit and st.tick < 3000 and n > 4 and n <= 12 then
        for _, sp in Spots.mass do
            if Dist(sp.x, sp.z, st.x, st.z) < 150 and not Claimed(st, Key(sp.x, sp.z))
                and (st.brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(sp.x, sp.z), 2, 'Ally') or 0) == 0 then nearFree = nearFree + 1 end
        end
    end
    if n <= 4 then r = 'reclaim'
    elseif st.L.r6OpenSplit and st.tick < 3000 and n <= 12 and nearFree > 0 then r = 'mex'
    elseif n <= 8 then r = 'mex'
    else
        local k = math.mod(n, 10)
        r = (k <= 4 and 'reclaim') or (k <= 7 and 'mex') or (k == 8 and 'follow') or 'fortify'
        -- (bp13: while six free points or more wait on our side, five in ten to the extractors and three to reclaim;
        -- bp10, seed 777, start 1: 6 of 18 field engineers on extractors at 5:30, 16 extractors at 6:00 to M28's 24)
        if st.L.bpEco and (st.freeSpots or 0) >= 6 then
            r = (k <= 2 and 'reclaim') or (k <= 7 and 'mex') or (k == 8 and 'follow') or 'fortify'
        end
        if st.L.bpExpandRoles and (st.freeSpots or 0) >= 10 then
            r = (k <= 3 and 'reclaim') or (k <= 8 and 'mex') or (math.mod(n, 20) == 9 and 'follow') or 'fortify'
        end
    end
    -- (round 6 step E, variant 3: no fortify role before 6:00)
    if st.L.r6OpenNoFort and r == 'fortify' and st.tick < 3600 then r = 'reclaim' end
    -- (round 6 step 2: while the free points on our side are over two per extractor builder, the new one builds them)
    if st.L.r6Expand and n > 4 then
        local builders = 0
        for _, e in st.engineers do
            if not Gone(e) and e.ReforgedBP == 'mex' then builders = builders + 1 end
        end
        -- (and never over 45% of the engineers: a test game put nearly every new one on extractors and reclaimed 1,268
        -- by 6:59 to the base's 2,913; the design rule is a great many reclaiming)
        if (st.freeSpots or 0) > 2 * builders and builders < math.max(4, 0.45 * n) then r = 'mex' end
        if r == 'mex' and Spots then eng.ReforgedSector = R6Sector(st) end
    end
    eng.ReforgedBP = r
    return r
end

-- a defence of the kind wanted near (x, z) unless one stands within r: tier 2 where the engineer can, else tier 1
local function PostAt(st, eng, kind, x, z, r)
    if Near(st, st.cats[kind], x, z, r) > 0 then return false end
    local id = Best(st, eng, kind)
    if not id or not R19Old(st, kind, id) then return false end
    local px, pz = FindPlace(st, id, x, z, 0, 4)
    if not px then return false end
    return Build(st, eng, 'post', id, px, pz, 400)
end

local function BPReclaim(st, eng)
    -- (round 6 step B: while points are free, a field under 0.8 a second gives way to an extractor)
    if st.L.r6Reclaim and (st.freeSpots or 0) > 0 then
        if ScoredJob(st, eng, true, 0, math.min(450, 90 + st.tick / 10), 0.8) then return true end
        if TryMex(st, eng, false, 400) then
            st.r6PoorToMex = (st.r6PoorToMex or 0) + 1
            return true
        end
    end
    if ScoredJob(st, eng, true, 0, math.min(450, 90 + st.tick / 10)) then return true end
    if TryReclaim(st, eng, 150, 5) then return true end
    if TryReclaim(st, eng, 300, 3) then return true end
    return false
end

-- (bp6) spend what the reclaim brings. The base crew of 2 to 8 could not: in all ten bp5 games the mass store stood at
-- 100% at 5:00 and 7:00 (the reclaim beyond it lost), and in seven the energy at 0% from 8:00 to 13:00 with 20 to 90% of
-- the mass in store, every build and upgrade crawling. An engineer within 200 of home, when the store fills or the
-- energy runs short: power short of the target, then (store filling) a factory short of the count, a hand on an
-- upgrade or a land factory; then back to its role
local function BPSpend(st, eng, needPower)
    if not st.L.bpSpend or st.tick < 1500 then return false end
    local ex, ez = PosOf(eng)
    if Dist(ex, ez, st.x, st.z) > 200 then return false end
    local piling = st.massRatio > 0.6
    local short = needPower and st.energyRatio < 0.5 and st.massRatio > 0.15
    -- (bp8: with mass piling, power whenever the store is under 60% or the income under a tenth over the target, not
    -- only on the power rule's turn: mass is what the generators need, and the energy is what the base lacks)
    if st.L.bpPowerFirst and piling and (st.energyRatio < 0.6 or st.energyIn < (st.energyTarget or 0) * 1.1) then needPower = true end
    if not piling and not short then return false end
    if needPower and TryPower(st, eng, false) then
        st.bpSpent = (st.bpSpent or 0) + 1
        return true
    end
    if not piling then return false end
    if st.landFactories < WantedFactories(st) and TryFactory(st, eng) then
        st.bpSpent = (st.bpSpent or 0) + 1
        return true
    end
    if TryHelpUpgrade(st, eng) or HelpLand(st, eng) then
        st.bpSpent = (st.bpSpent or 0) + 1
        return true
    end
    return false
end

-- (bp26) a land factory by the commander's front, M28's way: from 4:00, while fewer than two of ours stand over 120
-- from home and the store has a tenth in it; 30 behind the commander towards home, where nothing of theirs stands
function ForwardFactory(st, eng)
    -- (six in a game at most: bp26's panel had one game build 39, each lost in the fighting round it)
    if Pending(st, 'forward') >= 1 or st.massRatio < 0.1 or (st.bpForwardN or 0) >= 6 then return false end
    if not st.bpPushed or st.bpBack or not st.acu or Gone(st.acu) then return false end
    local far = 0
    for _, f in st.factories do
        if not Gone(f) and EntityCategoryContains(categories.LAND, f) then
            local fx, fz = PosOf(f)
            if Dist(fx, fz, st.x, st.z) > 120 then far = far + 1 end
        end
    end
    if far >= 2 then return false end
    local ax, az = PosOf(st.acu)
    if Dist(ax, az, st.x, st.z) < 130 then return false end
    local dx, dz = st.x - ax, st.z - az
    local d = math.max(1, math.sqrt(dx * dx + dz * dz))
    local px, pz = ax + dx / d * 30, az + dz / d * 30
    if Danger(st, px, pz, 40) > (st.L.engineerDanger or kDanger) then return false end
    local list = Choices(st, eng, 'landFactory')
    local id = list[Count(list)]
    if not id then return false end
    local x, z = FindPlace(st, id, px, pz, 0, 5)
    if not x then return false end
    if Build(st, eng, 'forward', id, x, z, 900) then
        st.bpForwardN = (st.bpForwardN or 0) + 1
        LOG(string.format("Reforged AI: army %d at %d:%02d: a forward land factory at %.0f, %.0f, %.0f from home", st.index,
            math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), x, z, Dist(x, z, st.x, st.z)))
        return true
    end
    return false
end

-- (round 6 step 2) the expansion sites: the mass points on our half over 80 from home, in clusters of 45; the five
-- largest of three or more points, the flanks (farthest from the line home to the enemy) first
function R6Sites(st)
    if st.r6Sites then return st.r6Sites end
    local ex, ez
    for _, e in st.enemies do
        if not ex then ex, ez = e.x, e.z end
    end
    ex, ez = ex or (st.mapW - st.x), ez or (st.mapH - st.z)
    local pts = {}
    for _, sp in Spots.mass do
        local home = Dist(sp.x, sp.z, st.x, st.z)
        local ours = true
        for _, e in st.enemies do
            if Dist(sp.x, sp.z, e.x, e.z) < home then ours = false break end
        end
        if ours and home > 80 then table.insert(pts, { x = sp.x, z = sp.z, d = home }) end
    end
    table.sort(pts, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.x < b.x
    end)
    local cl = {}
    for _, pt in pts do
        local c
        for _, k in cl do
            if not c and Dist(k.sx, k.sz, pt.x, pt.z) < 45 then c = k end
        end
        if not c then
            c = { sx = pt.x, sz = pt.z, pts = {} }
            table.insert(cl, c)
        end
        table.insert(c.pts, pt)
    end
    local lx, lz = ex - st.x, ez - st.z
    local ll = math.max(1, math.sqrt(lx * lx + lz * lz))
    for _, c in cl do
        local sx, sz = 0, 0
        for _, pt in c.pts do sx, sz = sx + pt.x, sz + pt.z end
        c.n = table.getn(c.pts)
        c.x, c.z = sx / c.n, sz / c.n
        c.perp = math.abs(((c.x - st.x) * lz - (c.z - st.z) * lx) / ll)
        c.d = Dist(c.x, c.z, st.x, st.z)
    end
    table.sort(cl, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.perp > b.perp
    end)
    local sites = {}
    for i = 1, math.min(5, table.getn(cl)) do
        if cl[i].n >= 3 then table.insert(sites, cl[i]) end
    end
    table.sort(sites, function(a, b)
        if a.perp ~= b.perp then return a.perp > b.perp end
        return a.x < b.x
    end)
    local parts = {}
    for i, c in sites do
        c.index = i
        table.insert(parts, string.format("%d points at %.0f, %.0f (%.0f from home, %.0f off the line)", c.n, c.x, c.z, c.d, c.perp))
    end
    st.r6Sites = sites
    st.r6SectorCount = {}
    LOG(string.format("Reforged AI: army %d: expansion sites: %s", st.index, table.concat(parts, '; ')))
    return sites
end

-- (round 6 step 2) the free points of a site
local function SiteFree(st, c)
    local n = 0
    for _, pt in c.pts do
        if (st.brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(pt.x, pt.z), 2, 'Ally') or 0) == 0
            and (st.brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(pt.x, pt.z), 2, 'Enemy') or 0) == 0 then n = n + 1 end
    end
    return n
end

-- (round 6 step 2) an expansion factory: three by 5:30, five by 8:00, one a site, by an extractor builder within 300
-- of it, where nothing of theirs stands; then the site's free points queued after it
function ExpandFactory(st, eng)
    if st.tick < 2100 or Pending(st, 'expand') >= 2 then return false end
    local want = (st.tick < 3300 and 3) or (st.tick < 4800 and 5) or 0
    if want == 0 then return false end
    local sites = R6Sites(st)
    local have = 0
    local ex, ez = PosOf(eng)
    local target
    for _, c in sites do
        if c.factory and Gone(c.factory) then c.factory = nil end
        local pend = false
        for _, r in st.reserved do
            if r.kind == 'expand' and r.site == c.index and r.eng and not Gone(r.eng) and r.eng.ReforgedJob == r.job then pend = true end
        end
        if c.factory or pend then
            have = have + 1
        elseif not target and Dist(ex, ez, c.x, c.z) < 300 and Danger(st, c.x, c.z, 50) <= (st.L.engineerDanger or kDanger) then
            target = c
        end
    end
    if have >= want or not target then return false end
    local list = Choices(st, eng, 'landFactory')
    local id = list[Count(list)]
    if not id then return false end
    local x, z = FindPlace(st, id, target.x, target.z, 1, 5)
    if not x then return false end
    if not Build(st, eng, 'expand', id, x, z, 1200) then return false end
    st.reserved[table.getn(st.reserved)].site = target.index
    target.fx, target.fz = x, z
    st.r6Expands = (st.r6Expands or 0) + 1
    local mexList = Choices(st, eng, 'mex')
    local mexId = mexList[Count(mexList)]
    local queued = 0
    for _, pt in target.pts do
        if mexId and queued < 4 and not Claimed(st, Key(pt.x, pt.z)) and st.brain:CanBuildStructureAt(mexId, Ground(pt.x, pt.z)) then
            IssueBuildMobile({ eng }, Ground(pt.x, pt.z), mexId, {})
            ClaimFor(st, Key(pt.x, pt.z), eng)
            st.spent.mex = (st.spent.mex or 0) + Fact(mexId).mass
            queued = queued + 1
        end
    end
    LOG(string.format("Reforged AI: army %d at %d:%02d: an expansion factory at site %d (%.0f, %.0f, %.0f from home), %d extractors queued", st.index,
        math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), target.index, x, z, Dist(x, z, st.x, st.z), queued))
    return true
end

-- (round 6 step 2) the sector an extractor builder owns: the site with the most free points over two per builder there
function R6Sector(st)
    local best, bestV
    for _, c in R6Sites(st) do
        local v = SiteFree(st, c) - 2 * (st.r6SectorCount[c.index] or 0)
        if v > 0 and ((not bestV) or v > bestV) then best, bestV = c, v end
    end
    if best then st.r6SectorCount[best.index] = (st.r6SectorCount[best.index] or 0) + 1 return best.index end
    return nil
end

-- (round 6 step C) whether a site is open: the two flank sites, the third at +60 mass, the fourth and later at +90
function R6SiteOpen(st, i)
    local inc = st.massInSlow or st.massIn
    -- (its place among the sites not dropped)
    local k = 0
    for j, c in st.r6Sites do
        if j <= i and not c.dropped then k = k + 1 end
    end
    return k <= 2 or (k == 3 and inc >= 60) or (k >= 4 and inc >= 90)
end

-- (round 6 step C) once a step from 3:00: each open site without a builder takes the nearest extractor builder (ties
-- by id) that is not on a site; it finishes what it does and then goes there
function R6SiteBuilders(st)
    if st.r6SiteTick == st.tick then return end
    st.r6SiteTick = st.tick
    if st.tick < 1800 or not Spots then return end
    for i, c in R6Sites(st) do
        if c.builder and Gone(c.builder) then c.builder = nil end
        if not c.builder and not c.done and R6SiteOpen(st, i) then
            local best, bestD, bestId
            for _, e in st.engineers do
                -- (field engineers only: a base crew member marked for extractors works on the base and never came)
                if not Gone(e) and e:GetFractionComplete() == 1 and e.ReforgedBP == 'mex' and e.ReforgedRole == 'field' and not e.R6Site and Fact(e:GetUnitId()).tech == 1 then
                    local x, z = PosOf(e)
                    local d = Dist(x, z, c.x, c.z)
                    local id = tostring(e:GetEntityId())
                    if (not bestD) or d < bestD or (d == bestD and id < bestId) then best, bestD, bestId = e, d, id end
                end
            end
            if best then
                c.builder = best
                c.given = c.given or st.tick
                best.R6Site = c.index
                st.r6SiteBuilders = (st.r6SiteBuilders or 0) + 1
                LOG(string.format("Reforged AI: army %d at %d:%02d: site %d (%d points, %.0f from home) gets a builder %.0f away", st.index,
                    math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), c.index, c.n, c.d, bestD))
            end
        end
    end
end

-- (round 6 step C) our extractors (begun or standing) on a site's points
function R6SiteMexes(st, c, complete)
    local n = 0
    for _, pt in c.pts do
        for _, m in (st.brain:GetUnitsAroundPoint(categories.MASSEXTRACTION, Ground(pt.x, pt.z), 2, 'Ally') or {}) do
            if m:GetArmy() == st.index and ((not complete) or m:GetFractionComplete() == 1) then n = n + 1 break end
        end
    end
    return n
end

-- (round 6 step C, the check) each site's times: builder given, arrived (within 30 of its middle), first extractor
-- standing, factory begun, factory standing; a log line at each
local function R6T(k) return k and string.format('%d:%02d', math.floor(k / 600), math.mod(math.floor(k / 10), 60)) or '-' end
function R6SiteTrack(st)
    if not st.L.r6Site2 or not st.r6Sites then return end
    for _, c in st.r6Sites do
        local ev
        if c.builder and not Gone(c.builder) and c.given and not c.arrived then
            local x, z = PosOf(c.builder)
            if Dist(x, z, c.x, c.z) < 30 then c.arrived = st.tick ev = 'arrived' end
        end
        if c.given and not c.first and R6SiteMexes(st, c, true) > 0 then c.first = st.tick ev = 'first extractor' end
        if c.fStart and not c.fDone and c.factory and not Gone(c.factory) and c.factory:GetFractionComplete() == 1 then c.fDone = st.tick ev = 'factory up' end
        -- (every 30 s while it has a builder and free points: each point's state and where the builder is; logging only)
        if c.builder and not Gone(c.builder) and not c.done and math.mod(st.tick, 300) < 10 and st.tick ~= c.whyTick then
            c.whyTick = st.tick
            local ps = {}
            for _, pt in c.pts do
                local k = Key(pt.x, pt.z)
                local state = 'free'
                local mine = false
                for _, m in (st.brain:GetUnitsAroundPoint(categories.MASSEXTRACTION, Ground(pt.x, pt.z), 2, 'Ally') or {}) do
                    if m:GetArmy() == st.index then mine = true end
                end
                local cl = st.claims[k]
                if mine then state = 'ours'
                elseif (st.brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(pt.x, pt.z), 2, 'Enemy') or 0) > 0 then state = 'theirs'
                elseif Claimed(st, k) then
                    if type(cl) == 'table' then state = (cl.eng == c.builder) and 'claimed by it' or 'claimed by another' else state = 'held till ' .. R6T(cl) end
                elseif R6DangerOver(st, pt.x, pt.z) then state = 'danger'
                else
                    for _, e in st.enemies do
                        if Dist(pt.x, pt.z, e.x, e.z) < Dist(pt.x, pt.z, st.x, st.z) then state = 'enemy side' end
                    end
                end
                table.insert(ps, state)
            end
            local bx, bz = PosOf(c.builder)
            local j = c.builder.ReforgedJob
            local jx = (j and j.x) and string.format(' at %.0f from the site', Dist(j.x, j.z, c.x, c.z)) or ''
            LOG(string.format("Reforged AI: army %d: R6SITEWHY %d at %s: points %s; factory: %s; builder %.0f from it, job %s%s, %s", st.index, c.index, R6T(st.tick),
                table.concat(ps, ', '), (c.factory and not Gone(c.factory)) and 'standing' or (c.fWhy or '-'), Dist(bx, bz, c.x, c.z), j and tostring(j.kind) or 'none', jx,
                c.builder:IsUnitState('Building') and 'building' or (c.builder:IsUnitState('Moving') and 'moving' or (c.builder:IsIdleState() and 'idle' or 'other'))))
        end
        if ev then
            LOG(string.format("Reforged AI: army %d: R6SITE %d %s at %s (given %s, arrived %s, first extractor %s, factory begun %s, up %s; ours %d of %d points)", st.index, c.index, ev, R6T(st.tick),
                R6T(c.given), R6T(c.arrived), R6T(c.first), R6T(c.fStart), R6T(c.fDone), R6SiteMexes(st, c), c.n))
        end
    end
end

-- (round 6 step C) the site's factory, by its builder, once 4 of its points (or all, if fewer) are ours and the budget
-- wants one more land factory than stand or are ordered; where nothing of theirs stands
function R6SiteFactory(st, eng, c)
    if c.factory and not Gone(c.factory) then return false end
    for _, r in st.reserved do
        if r.kind == 'expand' and r.site == c.index and r.eng and not Gone(r.eng) and r.eng.ReforgedJob == r.job then return false end
    end
    if R6SiteMexes(st, c) < math.min(4, c.n) then return false end
    local land = WantedFactories(st)
    local pl = 0
    for _, r in st.reserved do
        if (r.kind == 'factory' or r.kind == 'expand') and r.eng and not Gone(r.eng) and r.eng.ReforgedJob == r.job and not (r.job.id and Fact(r.job.id).air) then pl = pl + 1 end
    end
    if st.landFactories + pl >= land then
        st.r6SiteBudget = (st.r6SiteBudget or 0) + 1
        c.fWhy = string.format('budget %d+%d of %d', st.landFactories, pl, land)
        return false
    end
    if Danger(st, c.x, c.z, 50) > (st.L.engineerDanger or kDanger) then c.fWhy = 'danger' return false end
    local list = Choices(st, eng, 'landFactory')
    local id = list[Count(list)]
    if not id then c.fWhy = 'no blueprint' return false end
    local x, z = FindPlace(st, id, c.x, c.z, 1, 5)
    if not x then c.fWhy = 'no place' return false end
    if not Build(st, eng, 'expand', id, x, z, 1200) then c.fWhy = 'build refused' return false end
    c.fWhy = nil
    st.reserved[table.getn(st.reserved)].site = c.index
    c.fx, c.fz = x, z
    c.fStart = c.fStart or st.tick
    st.r6Expands = (st.r6Expands or 0) + 1
    LOG(string.format("Reforged AI: army %d at %d:%02d: a site factory at site %d (%.0f, %.0f, %.0f from home), %d of its points ours, %d land factories of %d wanted", st.index,
        math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), c.index, x, z, Dist(x, z, st.x, st.z), R6SiteMexes(st, c), st.landFactories, land))
    return true
end

-- (round 6 step A) once a step: the free extractor builders (idle, or on no job or a wait) paired with the free points
-- on our side by the shortest distance, ties by id; then a walking extractor job handed to a free builder under half
-- its distance (the walker is let go and takes the next job)
function R6Assign(st)
    if st.r6AssignTick == st.tick then return end
    st.r6AssignTick = st.tick
    local free, walkers = {}, {}
    for _, e in st.engineers do
        if not Gone(e) and e:GetFractionComplete() == 1 and e.ReforgedBP == 'mex' and Fact(e:GetUnitId()).tech == 1 and not e.R6Site then
            local j = e.ReforgedJob
            e.R6Point = nil
            if (not j) or j.kind == 'wait' or e:IsIdleState() then
                local x, z = PosOf(e)
                table.insert(free, { e = e, x = x, z = z, id = tostring(e:GetEntityId()) })
            elseif j.kind == 'mex' and j.x and e:IsUnitState('Moving') and not e:IsUnitState('Building') then
                local x, z = PosOf(e)
                table.insert(walkers, { e = e, x = x, z = z, px = j.x, pz = j.z, id = tostring(e:GetEntityId()) })
            end
        end
    end
    if not free[1] then return end
    local list = Choices(st, free[1].e, 'mex')
    local id = list[Count(list)]
    if not id then return end
    local points = {}
    local edge = (st.L.fields and st.tick < (st.L.mexEdgeUntil or 9000)) and (st.L.mexEdge or 1.0) or 0.7
    for _, sp in Spots.mass do
        local key = Key(sp.x, sp.z)
        if not Claimed(st, key) then
            local home = Dist(sp.x, sp.z, st.x, st.z)
            local ok = true
            for _, en in st.enemies do
                if Dist(sp.x, sp.z, en.x, en.z) < home * edge then ok = false break end
            end
            if ok and st.brain:CanBuildStructureAt(id, Ground(sp.x, sp.z)) and not R6DangerOver(st, sp.x, sp.z) then
                table.insert(points, { x = sp.x, z = sp.z, key = key })
            end
        end
    end
    local pairs = {}
    for _, f in free do
        for _, pt in points do
            local d = Dist(f.x, f.z, pt.x, pt.z)
            if d < 600 then table.insert(pairs, { f = f, pt = pt, d = d }) end
        end
    end
    table.sort(pairs, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        if a.f.id ~= b.f.id then return a.f.id < b.f.id end
        return a.pt.key < b.pt.key
    end)
    local takenE, takenP = {}, {}
    for _, pr in pairs do
        if not takenE[pr.f.id] and not takenP[pr.pt.key] then
            takenE[pr.f.id], takenP[pr.pt.key] = true, true
            pr.f.e.R6Point = pr.pt
        end
    end
    -- the hand-offs
    table.sort(walkers, function(a, b) return a.id < b.id end)
    for _, w in walkers do
        local dw = Dist(w.x, w.z, w.px, w.pz)
        local best, bestD
        for _, f in free do
            if not takenE[f.id] then
                local d = Dist(f.x, f.z, w.px, w.pz)
                if d < dw * 0.5 and ((not bestD) or d < bestD) then best, bestD = f, d end
            end
        end
        if best then
            takenE[best.id] = true
            best.e.R6Point = { x = w.px, z = w.pz, key = Key(w.px, w.pz) }
            IssueClearCommands({ w.e })
            w.e.ReforgedJob = nil
            st.r6Handoffs = (st.r6Handoffs or 0) + 1
        end
    end
end

-- (round 6 step E2) the clusters of points on our half 40 to 230 from home (45 across), nearest home first
function R6Clusters(st)
    if st.r6Clusters then return st.r6Clusters end
    local pts = {}
    for _, sp in Spots.mass do
        local home = Dist(sp.x, sp.z, st.x, st.z)
        local ours = true
        for _, e in st.enemies do
            if Dist(sp.x, sp.z, e.x, e.z) < home then ours = false break end
        end
        if ours and home > 40 and home < 230 then table.insert(pts, { x = sp.x, z = sp.z, d = home }) end
    end
    table.sort(pts, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.x < b.x
    end)
    local cl = {}
    for _, pt in pts do
        local c
        for _, k in cl do
            if not c and Dist(k.sx, k.sz, pt.x, pt.z) < 45 then c = k end
        end
        if not c then
            c = { sx = pt.x, sz = pt.z, pts = {} }
            table.insert(cl, c)
        end
        table.insert(c.pts, pt)
    end
    for _, c in cl do
        local sx, sz = 0, 0
        for _, pt in c.pts do sx, sz = sx + pt.x, sz + pt.z end
        c.x, c.z = sx / table.getn(c.pts), sz / table.getn(c.pts)
        c.d = Dist(c.x, c.z, st.x, st.z)
    end
    table.sort(cl, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.x < b.x
    end)
    st.r6Clusters = cl
    return cl
end

local function R6ClusterPoints(st, c, eng, id)
    local out = {}
    local ex, ez = PosOf(eng)
    for _, pt in c.pts do
        if (st.brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(pt.x, pt.z), 2, 'Ally') or 0) == 0
            and (st.brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(pt.x, pt.z), 2, 'Enemy') or 0) == 0
            and not Claimed(st, Key(pt.x, pt.z)) and st.brain:CanBuildStructureAt(id, Ground(pt.x, pt.z)) and not R6DangerOver(st, pt.x, pt.z) then
            table.insert(out, { x = pt.x, z = pt.z, d = Dist(ex, ez, pt.x, pt.z), key = Key(pt.x, pt.z) })
        end
    end
    table.sort(out, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.key < b.key
    end)
    return out
end

-- (round 6 step E2) an outbound builder's job: every free point of its cluster, queued nearest first; its cluster done,
-- the nearest unowned cluster with free points; false when none is left (it becomes an ordinary extractor builder)
function R6Out(st, eng)
    local cl = R6Clusters(st)
    local list = Choices(st, eng, 'mex')
    local id = list[Count(list)]
    if not id then return false end
    local c = eng.R6Cluster and cl[eng.R6Cluster]
    -- (the log's first extractor: checked here too, before the next cluster's points replace the last; checked only
    -- in the army step it was missed when a builder finished and took its next cluster in the same step)
    if eng.R6Target and not eng.R6First then
        for _, pt in eng.R6Target.pts do
            for _, m in (st.brain:GetUnitsAroundPoint(categories.MASSEXTRACTION, Ground(pt.x, pt.z), 2, 'Ally') or {}) do
                if not eng.R6First and m:GetArmy() == st.index and m:GetFractionComplete() == 1 then eng.R6First = st.tick end
            end
        end
    end
    local pts = c and R6ClusterPoints(st, c, eng, id) or {}
    if not pts[1] then
        eng.R6Cluster = nil
        local ex, ez = PosOf(eng)
        local best, bestD
        for i, k in cl do
            if ((not k.owner) or Gone(k.owner) or k.owner == eng) and not (c and k == c) then
                local d = Dist(ex, ez, k.x, k.z)
                if ((not bestD) or d < bestD) and R6ClusterPoints(st, k, eng, id)[1] then best, bestD = i, d end
            end
        end
        if not best then return false end
        eng.R6Cluster = best
        cl[best].owner = eng
        c = cl[best]
        pts = R6ClusterPoints(st, c, eng, id)
    end
    if not pts[1] then return false end
    if not eng:CanPathTo(Ground(pts[1].x, pts[1].z)) then
        st.claims[pts[1].key] = st.tick + 300
        return false
    end
    if not Build(st, eng, 'mex', id, pts[1].x, pts[1].z, 600) then return false end
    ClaimFor(st, pts[1].key, eng)
    st.mexOrders = (st.mexOrders or 0) + 1
    for i = 2, table.getn(pts) do
        if st.L.r66Way then import('/moho64ui/reforged/eco/reclaim.lua').Way66(st, eng, pts[i].x, pts[i].z, pts[i - 1].x, pts[i - 1].z) end
        IssueBuildMobile({ eng }, Ground(pts[i].x, pts[i].z), id, {})
        ClaimFor(st, pts[i].key, eng)
        st.spent.mex = (st.spent.mex or 0) + Fact(id).mass
        st.mexOrders = (st.mexOrders or 0) + 1
    end
    eng.R6Target = { x = c.x, z = c.z, pts = c.pts }
    return true
end

local function JobBP(st, eng, needPower)
    if eng.R6PathTest then return end
    -- (round 15 M, r15Small: on a small map, power first while the energy runs short (r15f seed 4242: the store at 0%
    -- from 1:59 to 4:35, +60 to +160 to the Rush AI's +100 to +200, ten extractors giving +10); then while a point in
    -- the commander's cover is free, any engineer's first job)
    -- (to R15M.ePer of income a land factory and R15M.eBase more: r15i built 12 generators from 3:00 to 5:00, +440 at
    -- 5:59 to the Rush AI's +240 with four factories, 900 mass of them)
    if st.L.r15Small and st.r15m and st.r15m.small and st.energyRatio < R15MP(st, 'eLow') and st.energyIn < (st.energyAskAvg or st.energyAsk)
        and st.energyIn < R15MP(st, 'eBase') + R15MP(st, 'ePer') * st.landFactories and TryPower(st, eng, false) then return end
    -- (the land factories on the clock: r15g's store at 80 to 100% by 5:59 with three, the Rush AI with four or five)
    if st.L.r15Small and st.landFactories < R15MFactories(st) and st.massRatio > 0.02 and TryFactory(st, eng) then return end
    if st.L.r15Small and st.r15m and st.r15m.small and (st.r15m.freeCover or 0) > 0 and TryMex(st, eng, false, 600) then
        eng.ReforgedMexes = (eng.ReforgedMexes or 0) + 1
        return
    end
    -- (and a land factory while the mass piles: r15b's store was full at 5:59 with three factories)
    if st.L.r15Small and st.r15m and st.r15m.small and st.massRatio > R15MP(st, 'pile') and st.landFactories < WantedFactories(st) and TryFactory(st, eng) then return end
    -- (else a hand on a land factory: r15h's store 58 to 97% at 5:59, the new factories refused by their share)
    if st.L.r15Small and st.r15m and st.r15m.small and st.massRatio > R15MP(st, 'pile') and HelpLand(st, eng) then return end
    if eng.ReforgedRole == 'base' then return JobCore(st, eng, false, needPower) end
    -- (round 11, N1 / M1: as in JobCore)
    if (st.L.r11Navy or st.L.r11Tmd) and R11Builds(st, eng) then return end
    if st.L.bpNavy and NavalBuilds(st, eng) then return end
    local role = BPRole(st, eng)
    if role == 'basecrew' then return JobCore(st, eng, false, needPower) end
    -- (round 6 step E2: an outbound builder goes on from cluster to cluster; with none left, an extractor builder)
    if role == 'out' then
        if R6Out(st, eng) then return end
        eng.ReforgedBP = 'mex'
        role = 'mex'
    end
    if role == 'reclaim' and not st.L.bpReclaimers and BPSpend(st, eng, needPower) then return end
    -- (bp22: and power when the energy is nearly gone, within 80 of home only: the store at 15% and 0% at 6:59 and
    -- 7:59 with the base crew alone on generators)
    -- (round 6, 5a: with the gate, when the forecast shows the energy short within 60 s, not by the store)
    local r6PowerNow = false
    if st.L.r6Gate and needPower and st.tick >= 1500 then
        local f = R6Base(st)
        r6PowerNow = f.firstE >= 0 and f.firstE < 600
    end
    if role == 'reclaim' and st.L.bpReclaimers and needPower and ((st.L.r6Gate and r6PowerNow) or ((not st.L.r6Gate) and st.energyRatio < (st.L.bpExpandRoles and 0.3 or 0.15))) and st.tick >= 1500 then
        local ex, ez = PosOf(eng)
        if Dist(ex, ez, st.x, st.z) < 80 and TryPower(st, eng, false) then
            st.bpSpent = (st.bpSpent or 0) + 1
            return
        end
    end
    if role == 'reclaim' and st.L.bpReclaimers and st.massRatio > 0.85 and st.tick >= 1500 then
        if st.landFactories < WantedFactories(st) and TryFactory(st, eng) then
            st.bpSpent = (st.bpSpent or 0) + 1
            return
        end
        if HelpLand(st, eng) then
            st.bpSpent = (st.bpSpent or 0) + 1
            return
        end
    end
    -- (by extractor builders only: the base crew on it left the power short, +280 at 6:59 to the base's +460)
    if st.L.r6Expand and role == 'mex' and ExpandFactory(st, eng) then return end
    -- (round 6 step C: a site's builder: its points to 4, then the factory, then the rest of its points; with the
    -- factory up and no point left it is an ordinary extractor builder again)
    if role == 'mex' and st.L.r6Site2 then
        R6SiteBuilders(st)
        local c = eng.R6Site and st.r6Sites and st.r6Sites[eng.R6Site]
        if c then
            if R6SiteFactory(st, eng, c) then return end
            if TryMex(st, eng, false, 600, c.x, c.z, 50) then
                eng.ReforgedMexes = (eng.ReforgedMexes or 0) + 1
                st.r6SitePoints = (st.r6SitePoints or 0) + 1
                return
            end
            if c.factory and not Gone(c.factory) then
                c.done = true
                c.builder = nil
                eng.R6Site = nil
            elseif R6SiteMexes(st, c) == 0 then
                -- (a site none of whose free points it can reach on foot is dropped; the next site opens in its place)
                local reach = false
                for _, pt in c.pts do
                    if not reach and eng:CanPathTo(Ground(pt.x, pt.z)) then reach = true end
                end
                if not reach then
                    c.done = true
                    c.dropped = true
                    c.builder = nil
                    eng.R6Site = nil
                    LOG(string.format("Reforged AI: army %d at %s: R6SITE %d dropped: no path to its points", st.index, R6T(st.tick), c.index))
                end
            end
        end
    end
    -- (round 6 step A: the point the pairing gave it, first)
    if role == 'mex' and st.L.r6Jobs then
        R6Assign(st)
        local pt = eng.R6Point
        eng.R6Point = nil
        if pt and TryMex(st, eng, false, 600, pt.x, pt.z, 1) then
            eng.ReforgedMexes = (eng.ReforgedMexes or 0) + 1
            st.r6Paired = (st.r6Paired or 0) + 1
            return
        end
    end
    if role == 'mex' then
        -- (round 6 step 2: its sector's points first)
        local c = st.L.r6Expand and eng.ReforgedSector and st.r6Sites and st.r6Sites[eng.ReforgedSector]
        if c and TryMex(st, eng, false, 600, c.x, c.z, 70) then
            eng.ReforgedMexes = (eng.ReforgedMexes or 0) + 1
            return
        end
        -- (every free point it can reach, then into reclaiming: two each left extractors at 11 with points free)
        if TryMex(st, eng, false, 600) then
            eng.ReforgedMexes = (eng.ReforgedMexes or 0) + 1
            return
        end
        -- (bp13: while more than three free points wait, a reclaim job this time and the extractors again on the next;
        -- one refusal, a point in danger or claimed for a moment, made every builder a reclaimer for good)
        if not ((st.L.bpEco or st.L.bpExpand) and (st.freeSpots or 0) > 3 and st.tick < 9000) then eng.ReforgedBP = 'reclaim' end
        role = 'reclaim'
    end
    -- (bp13: a reclaimer takes a free point within 40 of it first)
    if (st.L.bpEco or st.L.bpExpandRoles) and role == 'reclaim' and (st.freeSpots or 0) > 0 and TryMex(st, eng, false, st.L.bpExpandRoles and 50 or 40) then
        eng.ReforgedMexes = (eng.ReforgedMexes or 0) + 1
        return
    end
    if st.L.bpForward and (role == 'follow' or role == 'mex') and st.tick >= 2400 and ForwardFactory(st, eng) then return end
    if role == 'follow' and st.bpPushed and not st.bpBack and st.acu and not Gone(st.acu) then
        local ax, az = PosOf(st.acu)
        -- the extractors behind the commander, then a post 25 behind it: a gun and an anti-air
        local ex, ez = PosOf(eng)
        local best, bestD
        for _, s in Spots.mass do
            if Dist(s.x, s.z, ax, az) < 140 and Dist(s.x, s.z, st.x, st.z) < Dist(ax, az, st.x, st.z) + 20 and not Claimed(st, Key(s.x, s.z)) then
                local id = Cheapest(st, eng, 'mex')
                if id and st.brain:CanBuildStructureAt(id, Ground(s.x, s.z)) then
                    local d = Dist(s.x, s.z, ex, ez)
                    if not bestD or d < bestD then best, bestD = s, d end
                end
            end
        end
        if best then
            local id = Cheapest(st, eng, 'mex')
            if Build(st, eng, 'mex', id, best.x, best.z, 200) then
                ClaimFor(st, Key(best.x, best.z), eng)
                return
            end
        end
        local dx, dz = st.x - ax, st.z - az
        local d = math.max(1, math.sqrt(dx * dx + dz * dz))
        local px, pz = ax + dx / d * 25, az + dz / d * 25
        -- (bp13: the posts "when viable": with 15% of the mass in store, or from 12:00)
        local viable = not st.L.bpEco or st.massRatio > 0.15 or st.tick >= 7200
        if st.L.r6OpenNoFort and st.tick < 3600 then viable = false end
        if viable and PostAt(st, eng, 'pointDefence', px, pz, 35) then return end
        if viable and PostAt(st, eng, 'antiAir', px, pz, 35) then return end
        if TryReclaim(st, eng, 80, 5) then return end
    elseif role == 'fortify' and st.tick >= 3600 and (not st.L.bpEco or st.massRatio > 0.15 or st.tick >= 7200) then
        -- our extractors without a gun within 30, the farthest from home first: a gun, then an anti-air
        local list = {}
        for _, m in st.mexes do
            if not Gone(m) and m:GetFractionComplete() == 1 then
                local mx, mz = PosOf(m)
                table.insert(list, { x = mx, z = mz, d = Dist(mx, mz, st.x, st.z) })
            end
        end
        table.sort(list, function(a, b)
            if a.d ~= b.d then return a.d > b.d end
            return a.x < b.x
        end)
        for _, m in list do
            if m.d > 60 and Danger(st, m.x, m.z, 40) <= (st.L.engineerDanger or kDanger) then
                if PostAt(st, eng, 'pointDefence', m.x, m.z, 30) then return end
                if st.tick >= 5400 and PostAt(st, eng, 'antiAir', m.x, m.z, 30) then return end
            end
        end
    end
    if role ~= 'reclaim' and BPSpend(st, eng, needPower) then return end
    if BPReclaim(st, eng) then return end
    if st.massRatio > 0.2 and HelpLand(st, eng) then return end
    eng.ReforgedJob = { kind = 'wait', tick = st.tick }
    st.lastWait = st.tick
end

-- [r17-2b] (r17AdjStore, the lower levels' engineer stage) the storages the development line builds for their
-- adjacency, by an engineer that has no extractor, factory or defence to build (Job calls this after those):
--   mass storage (eco/upgrades.lua's, priority 90): on a side of one of our finished tier-2 or tier-3 extractors (not one
--     going up) within kR17StoreReach of the engineer, the place whose touching earns the most by the game's own buffs
--     (AdjWorth both ways, over every finished building of ours it touches by the engine's rule, AdjTouch: a place
--     between two extractors counts both), ties nearer home; from the first such extractor (as the development line
--     with r13Spend / ecoLive); none in a mass stall, none with an enemy that fights within 40 of the place; one under
--     way, two with the store over half; a part-built one nobody builds is finished first
--   energy storage (eco/power.lua's Storage, priority 110): its count (one from 6:00 once a tier-2 extractor stands; from
--     10:00 one more at 800, 2,500 and 6,000 energy a second; four at most; none with the mass store under 10%), a
--     part-built one finished first, beside our generator of the most output (AdjEStorage), else near home
local kR17StoreReach = 250
local kR17StoreGross = { 800, 2500, 6000 }

-- (can a mass storage stand exactly there: on the map, not over a mass point (Free keeps every building 3 off them, just
-- where storage belongs), not on a place reserved or refused, not in a land factory's way out, no land unit of ours on
-- it (R17Clear), and the engine agrees)
local function R17StoreFits(st, sid, x, z, ssize)
    if x < 8 or z < 8 or x > st.mapW - 8 or z > st.mapH - 8 then return false end
    if st.bad[Key(x, z)] and st.bad[Key(x, z)] > st.tick then return false end
    local half = (ssize + 2) / 2 - 0.01
    for _, s in Spots.mass do
        if math.abs(s.x - x) < half and math.abs(s.z - z) < half then return false end
    end
    for _, r in st.reserved do
        local gap = (ssize + r.size) / 2 - 0.01
        if math.abs(x - r.x) < gap and math.abs(z - r.z) < gap then return false end
    end
    if AdjInExit(st, x, z, ssize) then return false end
    if not R17Clear(st, x, z, ssize) then return false end
    return st.brain:CanBuildStructureAt(sid, Ground(x, z))
end

-- (a part-built one of ours of the category within reach of the engineer, while no build of that kind is under way: the
-- engineer finishes it; true when it was sent)
local function R17FinishPart(st, eng, cat, kind)
    if Pending(st, kind) > 0 then return false end
    local ex, ez = PosOf(eng)
    local best, bestD, bestId
    for _, u in (st.brain:GetListOfUnits(cat, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() < 1 then
            local ux, uz = PosOf(u)
            local d = Dist(ux, uz, ex, ez)
            local id = tonumber(tostring(u:GetEntityId())) or 0
            if d < kR17StoreReach and ((not bestD) or d < bestD or (d == bestD and id < bestId)) then best, bestD, bestId = u, d, id end
        end
    end
    if not best then return false end
    IssueClearCommands({ eng })
    IssueRepair({ eng }, best)
    eng.ReforgedJob = { kind = 'repair', tick = st.tick }
    st.r17StoreFinish = (st.r17StoreFinish or 0) + 1
    return true
end

local function R17MassStorage(st, eng)
    if st.massRatio < 0.05 and st.massIn < st.massAsk then return false end   -- (a mass stall)
    if Pending(st, 'storage') >= (st.massRatio > 0.5 and 2 or 1) then return false end
    local ex, ez = PosOf(eng)
    local anchors = {}
    for _, m in st.mexes do
        if not Gone(m) and m:GetFractionComplete() == 1 and Fact(m:GetUnitId()).tech >= 2 and not m:IsUnitState('Upgrading') then
            local mx, mz = PosOf(m)
            if Dist(mx, mz, ex, ez) < kR17StoreReach then table.insert(anchors, { u = m, x = mx, z = mz }) end
        end
    end
    if not anchors[1] then return false end
    if R17FinishPart(st, eng, st.cats.storage, 'storage') then return true end
    local list = Choices(st, eng, 'storage')
    local sid = list[Count(list)]
    if not sid then return false end
    local ssize = Fact(sid).size
    -- (our finished buildings near enough to touch a place within reach)
    local near = {}
    for _, o in AdjStructures(st) do
        if Dist(o.x, o.z, ex, ez) < kR17StoreReach + o.s + ssize then table.insert(near, o) end
    end
    local bestW, bestD, bestKey, bx, bz
    for _, a in anchors do
        for _, p in AdjSpots(a.u, sid, {}) do
            local w = 0
            for _, o in near do
                if math.abs(o.x - p.x) <= (o.s + ssize) / 2 + 1 and math.abs(o.z - p.z) <= (o.s + ssize) / 2 + 1
                    and AdjTouch(p.x, p.z, ssize, o.x, o.z, o.s) then
                    w = w + AdjWorth(sid, o.id) + AdjWorth(o.id, sid)
                end
            end
            if w >= kAdjMin then
                local d = Dist(p.x, p.z, st.x, st.z)
                local key = Key(p.x, p.z)
                if (not bestW) or w > bestW + 0.001 or (math.abs(w - bestW) <= 0.001 and (d < bestD or (d == bestD and key < bestKey))) then
                    if R17StoreFits(st, sid, p.x, p.z, ssize)
                        and (st.brain:GetNumUnitsAroundPoint(st.cats.enemyFighting, Ground(p.x, p.z), 40, 'Enemy') or 0) == 0 then
                        bestW, bestD, bestKey, bx, bz = w, d, key, p.x, p.z
                    end
                end
            end
        end
    end
    if not bx then return false end
    if not Build(st, eng, 'storage', sid, bx, bz, 600) then return false end
    st.r6Storages = (st.r6Storages or 0) + 1
    st.r17StoreWorth = (st.r17StoreWorth or 0) + bestW
    return true
end

local function R17EnergyStorage(st, eng)
    if st.tick < 3600 or st.massRatio < 0.1 then return false end
    local t2 = false
    for _, m in st.mexes do
        if not Gone(m) and m:GetFractionComplete() == 1 and Fact(m:GetUnitId()).tech >= 2 then t2 = true break end
    end
    if not t2 then return false end
    local want = 1
    if st.tick >= 6000 then
        for i, g in kR17StoreGross do
            if st.energyIn >= g then want = 1 + i end
        end
    end
    want = math.min(4, want)
    if st.brain:GetCurrentUnits(st.cats.estorage) + Pending(st, 'estorage') >= want then
        -- (all wanted stand or are under way: a part-built one nobody builds is still finished)
        return R17FinishPart(st, eng, st.cats.estorage, 'estorage')
    end
    if R17FinishPart(st, eng, st.cats.estorage, 'estorage') then return true end
    local id = Best(st, eng, 'estorage')
    if not id then return false end
    local x, z = AdjEStorage(st, id)
    if x then
        st.adjEStorage = (st.adjEStorage or 0) + 1
    else
        x, z = FindPlace(st, id, st.x, st.z, 1, 8)
    end
    if not x then return false end
    return Build(st, eng, 'estorage', id, x, z, 400)
end

local function R17Storages(st, eng)
    if R17MassStorage(st, eng) then return true end
    return R17EnergyStorage(st, eng)
end

local function Job(st, eng, isCommander)
    Release(st, eng)
    -- a job that came to nothing (the place was no good after all): not there again for a minute
    local job = eng.ReforgedJob
    if job and job.id and st.tick - job.tick < 300 and st.brain:CanBuildStructureAt(job.id, Ground(job.x, job.z)) then
        st.bad[Key(job.x, job.z)] = st.tick + 600
    end
    eng.ReforgedJob = nil
    local needPower = NeedPower(st)
    if st.L.blueprint and not isCommander then return JobBP(st, eng, needPower) end
    if st.L.scoredJobs and st.tick >= 1500 then return JobCore(st, eng, isCommander, needPower) end
    local piling = st.massRatio > 0.4
    if st.L.reclaim then
        -- (v3) the mass makes the pace. Piling up (the store filling, or more coming in than is asked for): what
        -- spends it first, factories, upgrades, defences and helping hands, then extractors. Short: the nearest rich
        -- rock first, then an extractor, then any reclaim. In between: extractors, then reclaim near at hand, then
        -- the rest. A radar early whatever the mass, so that the army knows what it faces.
        -- (the store starts full and holds under a thousand: piling means 500 mass in it, and nothing in the first
        -- three minutes)
        local stored = st.brain:GetEconomyStored('MASS')
        local piling = st.tick > 1800 and stored >= 500 and (st.massRatio > 0.5 or (st.massRatio > 0.2 and st.massIn > st.massAsk * 1.1))
        local short = st.massRatio < 0.1
        if st.landFactories + st.airFactories == 0 and TryFactory(st, eng) then return end
        -- (the commander's first minute and a half: three extractors at home before any generator, as the strongest
        -- AIs open; the store carries the start)
        if isCommander and st.tick < 900 and Count(st.mexes) < (st.L.fields and 2 or 3) and st.energyRatio > 0.2 and TryMex(st, eng, true) then return end
        if needPower and TryPower(st, eng, isCommander) then return end
        if st.tick >= (st.L.radarAt or 1500) and st.brain:GetCurrentUnits(st.cats.radar) < 1 and Pending(st, 'defence') < 1 and TryDefence(st, eng, true) then return end
        if st.tick >= 2100 and st.brain:GetCurrentUnits(st.cats.pointDefence) < 2 and TryDefence(st, eng) then return end
        -- (v3, `fortify`: from seven minutes the defences come before the rest, as the mass allows: the first big attack
        -- comes at eleven to fourteen minutes and meets them or nothing)
        if st.L.fortify and st.tick >= st.L.fortify and not isCommander and st.massRatio > 0.2 and TryDefence(st, eng) then return end
        -- The opening, the first eight minutes: the commander (it builds twice as fast as an engineer) makes the
        -- factories as the mass allows; an engineer takes an extractor within easy reach, else reclaims what is near,
        -- else walks to an extractor; factories only when nothing of that is left.
        if st.tick < 4800 then
            local carries = st.massRatio > 0.3 and st.massIn >= 6 * (st.landFactories + 1)
            if isCommander then
                -- (the extractors at home first; then the factories on M28's clock, the second at two minutes and the
                -- third at three and a half, as soon as a fifth of the store is there; a factory begun on the opening's
                -- full store stalled the whole base at 0% for four minutes)
                if piling and TryFactory(st, eng) then return end
                if TryMex(st, eng, true, 40) then return end
                local due = (st.tick >= 1200 and st.landFactories < 2) or (st.tick >= 2100 and st.landFactories < 3 and st.massRatio > 0.1)
                    or (st.tick >= 3000 and st.landFactories < 4 and st.massRatio > 0.2)
                -- (the fields' levels, on M28's clock: two factories at 1:30, three at 2:30, four at 3:30, five at 4:30,
                -- as soon as the income and a little of the store are there; it had five at four minutes, we had two)
                if st.L.fields then
                    -- (on M28's clock, not on the income: 2 at 1:30, 3 at 2:30, 4 at 3:30, 5 at 4:30, 6 at 5:15, 7 at
                    -- 6:00, 8 at 6:45, 9 at 7:30, 11 at 8:30, whenever a hundred is in store. A schedule gated on the
                    -- income never reached its count, since the income is lower for the want of the factories)
                    local scheduled = 1
                    for _, step in { { 900, 2 }, { 1500, 3 }, { 2100, 4 }, { 2700, 5 }, { 3150, 6 }, { 3600, 7 }, { 4050, 8 }, { 4500, 9 }, { 5100, 11 }, { 5700, 13 }, { 6300, 15 }, { 6900, 17 }, { 7500, 19 }, { 8100, 21 } } do
                        if st.tick >= step[1] then scheduled = step[2] end
                    end
                    due = st.landFactories < scheduled and st.brain:GetEconomyStored('MASS') >= 100 and Pending(st, 'factory') < 2
                end
                if (carries or due) and TryFactory(st, eng) then return end
                -- (the rocks round the start next: the commander reclaims ten a second, five extractors' worth, and
                -- that is what pays for the factories of minutes four to six; a factory it helps has nothing to spend)
                if TryReclaim(st, eng, 60, 25) then return end
                if st.massRatio < 0.3 and TryReclaim(st, eng, 90, 15) then return end
                if Help(st, eng) then return end
                TryReclaim(st, eng, 90, 10)
                return
            end
            -- (a free mass point first, wherever it is within a short walk: 36 mass for two a second pays back in
            -- twenty seconds, ten times what an upgrade does; then the rocks near at hand. At a mass stall every
            -- other engineer reclaims first: income that costs nothing, while the other half spreads)
            if piling and TryFactory(st, eng) then return end
            -- (a factory on its way up a tier gets four hands: the first second-tier factory is the whole mid-game)
            if st.tick >= 3000 and TryHelpUpgrade(st, eng) then return end
            -- (half the engineers, by their id, take the rocks before the extractors: reclaim is income that costs
            -- nothing. Beyond the budget, every engineer reclaims: a build begun then only waits, and strands its
            -- builder at the site. With `fields`: the big rocks, then a crew on the richest field in reach)
            local reclaimer = math.mod(eng:GetEntityId() or 0, 2) == 1
            local broke = not Affordable(st, 36)
            -- (the fields from three minutes, as M28 begins its reclaim in earnest, and their reach grows with the
            -- game: 180 at three minutes, 220 at four, 300 from six. Before that the extractors: M28 has sixteen at
            -- four minutes and thirty-one at six, every point of its side; we stood at twelve, those within 120, until
            -- the opening's rule ended at eight minutes)
            -- (the fields from two minutes: the base's own trees first, within a hundred, then 150; M28 has 563
            -- reclaimed at four minutes and we had 21)
            local fieldsOn = st.L.fields and st.tick >= 1200
            local near = st.tick < 1800 and 100 or 150
            local reach = math.min(300, 60 + st.tick / 15)
            -- (the extractors within 150 to six minutes, 250 to eight, then any: a tier-1 engineer walks at 1.7, so a
            -- point 300 out costs it three minutes each way while the fields within 150 hold 3,600 mass untouched;
            -- M28 reclaims 2,500 a minute at seven to nine minutes, we reclaimed 600)
            local mexReach = (st.tick < 3600) and 150 or ((st.tick < 4800) and 250 or 600)
            -- (round 1, 2026-12-02, the core's levels: out from 2:30. The gate above held our extractors at 13 to 14
            -- from five minutes to seven while M28 went from 16 to 33; at 7:00 our income was +29 to its +121)
            if st.L.scoredJobs then mexReach = (st.tick < 1500) and 150 or 600 end
            if st.L.fields then
                -- (M28's order, read off its games: the extractors first, sixteen at four minutes and every point of
                -- its side at six, and 3,800 reclaimed by then with 52 engineers. One engineer in three digs before
                -- it builds, two in three take the extractors first: with every one on the extractors first we had
                -- reclaimed 466 mass by ten minutes; with every other one digging first, 2,369 at four minutes and
                -- thirteen extractors)
                -- (one engineer in three digs; two in three once our half's points are all but taken: M28 reclaims
                -- three times what we do by twelve minutes with twice the hands on it)
                local digger = math.mod(eng:GetEntityId() or 0, 3) == 0 or ((st.freeSpots or 99) <= 4 and math.mod(eng:GetEntityId() or 0, 3) ~= 1)
                if piling and TryMex(st, eng, false) then return end
                if piling and Help(st, eng) then return end
                if broke and TryReclaim(st, eng, 120, 12) then return end
                -- (the core's levels: the factories on their count first, then the scored choice of extractor, field or
                -- rock, then a gun, a helping hand at a full store, the rocks at hand)
                if st.L.scoredJobs then
                    local wantedLand = WantedFactories(st)
                    if st.landFactories < wantedLand and st.massRatio > 0.25 and TryFactory(st, eng) then return end
                    if ScoredJob(st, eng, fieldsOn, mexReach, fieldsOn and reach or near) then return end
                    if not digger and TryGuard(st, eng) then return end
                    if st.massRatio > 0.3 and st.landFactories >= 3 and Help(st, eng) then return end
                    if TryReclaim(st, eng, fieldsOn and 120 or 60, fieldsOn and 12 or 15) then return end
                    return
                end
                -- (the extractors first for two engineers in three, as far as the reach goes: 36 mass for two a
                -- second pays back in eighteen seconds, and M28's 22 at six minutes against our 12 were the whole of
                -- its lead then (our engineers stood on factories, helping and guns: six of 23 on extractors). The
                -- third engineer digs the fields within 150 of home, the 3,600 mass M28 takes between four and six)
                if digger and fieldsOn and TryBig(st, eng, near, true) then return end
                if digger and fieldsOn and TryField(st, eng, near, nil, true) then return end
                if TryMex(st, eng, false, mexReach) then
                    st.spreading = (st.spreading or 0) + 1
                    return
                end
                -- (then a factory short of the count wanted, with a quarter of the store)
                local wantedLand = WantedFactories(st)
                if st.landFactories < wantedLand and st.massRatio > 0.25 and TryFactory(st, eng) then return end
                if fieldsOn and TryBig(st, eng, near, true) then return end
                if fieldsOn and TryField(st, eng, near, nil, true) then return end
                -- (a gun for the outer extractors once the points are taken)
                if not digger and TryGuard(st, eng) then return end
                -- (a store over 30% goes into units: hands on the factories, three each. M28's factories put out 5.4
                -- units a minute each at four to six minutes against our 2.2 with the stores alike; the difference is
                -- the engineers assisting them)
                if st.massRatio > 0.3 and st.landFactories >= 3 and Help(st, eng) then return end
                if fieldsOn and TryBig(st, eng, reach, true) then return end
                if fieldsOn and TryField(st, eng, reach, nil, true) then return end
                -- (the first three minutes: the rocks at hand only; an engineer walked 170 to a rock at 1:15)
                if TryReclaim(st, eng, fieldsOn and 120 or 60, fieldsOn and 12 or 15) then return end
            else
                if (reclaimer or broke) and TryReclaim(st, eng, 120, 12) then return end
                if broke and TryReclaim(st, eng, 220, 8) then return end
                if TryMex(st, eng, false, 120) then
                    st.spreading = (st.spreading or 0) + 1
                    return
                end
            end
            if carries and TryFactory(st, eng) then return end
            if TryReclaim(st, eng, 90, 10) then return end
            if piling and Help(st, eng) then return end
            if TryMex(st, eng) then return end
            if TryFactory(st, eng) then return end
            if TryReclaim(st, eng, 220) then return end
            Help(st, eng)
            return
        end
        if piling then
            if TryFactory(st, eng) then return end
            if not isCommander and TryHelpUpgrade(st, eng) then return end
            if not isCommander and TryExperimental(st, eng) then return end
            if TryDefence(st, eng) then return end
            if TryMex(st, eng, isCommander) then return end
            if not isCommander and Help(st, eng) then return end
            if not isCommander and TryReclaim(st, eng, 220) then return end
            return
        end
        if short and not isCommander and TryReclaim(st, eng, 60, 30) then return end
        -- (the fields' levels: the factories wanted come before the fields when a quarter of the store is there)
        if st.L.fields and st.massRatio > 0.25 then
            local wantedLand = WantedFactories(st)
            if st.landFactories < wantedLand and TryFactory(st, eng) then return end
        end
        -- (after the opening as in it: half the engineers by id reclaim before they walk to an extractor; a run had
        -- two engineers of fifty reclaiming from minute eight, the rest on their way to far points)
        local reclaimer = math.mod(eng:GetEntityId() or 0, 2) == 1
        -- (the fields' levels: two in three dig first once the opening is over; the points are taken by then. And the
        -- second-tier engineers build the guns and shields at the cluster first: M28's tier-2 army comes at fourteen)
        if st.L.fields then reclaimer = math.mod(eng:GetEntityId() or 0, 3) ~= 0 end
        if st.L.fields and not isCommander and Fact(eng:GetUnitId()).tech >= 2 and TryDefence(st, eng) then return end
        -- (the core's levels: the scored choice of extractor, field or rock in place of the fixed order below)
        if st.L.scoredJobs and not isCommander then
            if TryHelpUpgrade(st, eng) then return end
            if ScoredJob(st, eng, true, 600, 350) then return end
            if not reclaimer and TryGuard(st, eng) then return end
            if TryReclaim(st, eng, 90, 20) then return end
        end
        if not isCommander and reclaimer and TryBig(st, eng, 350) then return end
        if not isCommander and reclaimer and TryField(st, eng, 300) then return end
        if not isCommander and reclaimer and TryReclaim(st, eng, 120, 12) then return end
        if not isCommander and TryHelpUpgrade(st, eng) then return end
        if TryMex(st, eng, isCommander) then return end
        if not isCommander and not reclaimer and TryGuard(st, eng) then return end
        if not isCommander and TryField(st, eng, 320) then return end
        if not isCommander and TryReclaim(st, eng, 90, 20) then return end
        if short and not isCommander and TryReclaim(st, eng, 220) then return end
        if TryFactory(st, eng) then return end
        if not isCommander and TryExperimental(st, eng) then return end
        if TryDefence(st, eng) then return end
        -- (reclaim before helping: on a map with rocks and trees it is income, helping only spends)
        if not isCommander and TryReclaim(st, eng, 220) then return end
        if st.L.fields and not isCommander then
            -- (requested: hold our half. Our side bare: the fields up to sixty past the middle, where the
            -- enemy's engineers reclaim, with no fighting unit of theirs within sixty; a helping hand only with mass to
            -- spend, else the engineer waits ten seconds. Seventy-one of 119 stood helping factories at 0% mass)
            if TryField(st, eng, 420, -60) then return end
            if st.massRatio > 0.2 and Help(st, eng) then return end
            eng.ReforgedJob = { kind = 'wait', tick = st.tick }
            return
        end
        Help(st, eng)
        return
    end
    if st.landFactories + st.airFactories == 0 and TryFactory(st, eng) then return end
    -- (2026-12-06, the matrix: the commander's four extractors at home before any generator were tried here and taken
    -- out: the opening's energy fell to 0% from 1:30 to 5:00 at all three levels, where its generator first had
    -- Novice and Apprentice at seven to nine extractors and +280 energy by 5:00)
    if needPower and st.energyRatio < 0.15 and TryPower(st, eng, isCommander) then return end
    if piling and TryFactory(st, eng) then return end
    if needPower and TryPower(st, eng, isCommander) then return end
    -- (the naval factory before the extractors: on a 20 km water map the points never ran out by 7:35, and the yard
    -- behind them was never begun; one engineer at a time, Pending)
    if st.L.navalCap and not isCommander and PlainNavalBuild(st, eng) then return end
    if TryMex(st, eng, isCommander) then return end
    -- (2026-12-06, the matrix: the lower levels' engineers reclaim, as players do: when the mass is short (under a fifth
    -- of the store) and no extractor is free, and in place of helping a factory that has no mass to spend)
    local lr = st.L.lightReclaim
    if lr and not isCommander and st.massRatio < 0.2 and TryReclaim(st, eng, lr, 10) then return end
    if TryFactory(st, eng) then return end
    if not isCommander and TryExperimental(st, eng) then return end
    if TryDefence(st, eng) then return end
    -- [r17-2b] (r17AdjStore: the storages, after every priority build above: power, extractors, factories, defences)
    if st.L.r17AdjStore and not isCommander and R17Storages(st, eng) then return end
    if piling and TryPower(st, eng, isCommander) then return end
    if lr and not isCommander and st.massRatio < 0.4 and TryReclaim(st, eng, lr, 5) then return end
    Help(st, eng)
end

-- (round 15 M, r15Small, P2: on a small map, after the opening, the commander stays with the army at the hold by home
-- (the army's rally and hold, st.rx / st.rz, put there): mended at home when hurt, at what of theirs comes within
-- R15M.fight of the hold or of him (never past R15M.leash from the start), else the base's builds as before the
-- blueprint and back to the hold. Gives false on a map that is not small: the blueprint's push goes on)
-- (round 15 M, r15Small: on a small map the commander under fire it cannot answer (dev2, both lost Rush games: it died
-- standing at home to tier-1 artillery): losing over R15M.shelled of its health in R15M.shellTicks with nothing of
-- theirs within its reach, it goes at the nearest that fights within R15M.shellLook while it has over R15M.hurt of its
-- health, else it steps 40 back from it. Before every other commander rule on the development line (EcoStep) and in
-- R15MHome on the playable base. True: it acted)
function R15MShelled(st, acu)
    local S = st.r15m
    if not (S and S.small) or Gone(acu) then return false end
    local tick = st.tick
    local hp = acu:GetHealth() / math.max(1, acu:GetMaxHealth())
    S.acuHp = S.acuHp or {}
    table.insert(S.acuHp, { tick = tick, hp = hp })
    while S.acuHp[2] and tick - S.acuHp[2].tick >= R15MP(st, 'shellTicks') do table.remove(S.acuHp, 1) end
    local old = S.acuHp[1]
    if S.shellUntil and tick < S.shellUntil then return true end
    if not (old and tick - old.tick >= 20 and old.hp - hp > R15MP(st, 'shelled')) then return false end
    local ax, az = PosOf(acu)
    if (st.brain:GetNumUnitsAroundPoint(st.cats.enemyFighting, Ground(ax, az), 26, 'Enemy') or 0) > 0 then return false end
    local foe, fd
    for _, u in (st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(ax, az), R15MP(st, 'shellLook'), 'Enemy') or {}) do
        if not u.Dead then
            local x, _, z = u:GetPositionXYZ()
            local d = Dist(x, z, ax, az)
            if (not fd) or d < fd or (d == fd and u:GetEntityId() < foe:GetEntityId()) then foe, fd = u, d end
        end
    end
    local x, z
    if foe then x, _, z = foe:GetPositionXYZ() end
    acu.ReforgedJob = nil
    IssueClearCommands({ acu })
    local what
    if foe and hp > R15MP(st, 'hurt') then
        IssueAttack({ acu }, foe)
        what = string.format('goes at their %s %.0f away', foe:GetUnitId(), fd)
    else
        -- (back 40: from what fires, or towards the start's far side when nothing is seen)
        local fx, fz = x or (st.x + (ax - st.x) * 2), z or (st.z + (az - st.z) * 2)
        local dx, dz = ax - fx, az - fz
        local d = math.max(1, math.sqrt(dx * dx + dz * dz))
        local px = math.max(10, math.min(st.mapW - 10, ax + dx / d * 40))
        local pz = math.max(10, math.min(st.mapH - 10, az + dz / d * 40))
        IssueMove({ acu }, Ground(px, pz))
        what = 'steps back 40'
    end
    S.shellUntil = tick + 30
    S.shellN = (S.shellN or 0) + 1
    if tick - (S.shellSaid or -9999) >= 300 then
        S.shellSaid = tick
        LOG(string.format('Reforged r15 army %d: %d:%02d: the commander under fire it cannot answer (%.0f%% to %.0f%% in %.0f s) %s; %d times',
            st.index, math.floor(tick / 600), math.mod(math.floor(tick / 10), 60), old.hp * 100, hp * 100, (tick - old.tick) / 10, what, S.shellN))
    end
    return true
end

-- (round 45, r45Leash; off) the commander does not run after one of theirs alone. An attack order given at something near home holds on
-- to it wherever it goes: SCMP_016, 2026-12-31: he followed one from 6:05 to 7:50, 198 from home, and died on the way back at 9:01,
-- eleven of theirs about him, 46 of ours at home. Farther than r45_leash from home (90) with fewer than r45_with (4) of ours within
-- 40 of him an attack ends, and he walks back to the hold until he is within 50 of it or home
function Leash45(st, acu)
    local S = st.leash45
    if not S then S = { n = 0 } st.leash45 = S end
    local ax, az = PosOf(acu)
    local d = Dist(ax, az, st.x, st.z)
    if S.back then
        if d < 50 or st.tick - S.back > 1200 then S.back = nil return false end
        if st.tick - S.go >= 50 or acu:IsIdleState() then
            S.go = st.tick
            IssueClearCommands({ acu })
            IssueMove({ acu }, Ground(st.x, st.z))
        end
        Commander.Fire(st, acu)
        return true
    end
    if d <= (st.L.r45_leash or 90) or not acu:IsUnitState('Attacking') then return false end
    local with = 0
    for _, u in (st.brain:GetUnitsAroundPoint(categories.MOBILE * categories.LAND - categories.ENGINEER - categories.COMMAND, Ground(ax, az), 40, 'Ally') or {}) do
        if not u.Dead and u:GetFractionComplete() >= 1 then with = with + 1 end
    end
    if with >= (st.L.r45_with or 4) then return false end
    S.n, S.back, S.go = S.n + 1, st.tick, st.tick
    acu.ReforgedJob = nil
    IssueClearCommands({ acu })
    IssueMove({ acu }, Ground(st.x, st.z))
    LOG(string.format('Reforged leash army %d: %d:%02d the commander turns back, %.0f from home with %d of ours; %d times', st.index,
        math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), d, with, S.n))
    return true
end

function R15MHome(st, acu)
    local S = st.r15m
    if not (S and S.small) then return false end
    if R15MShelled(st, acu) then return true end
    local hx, hz = R15MHold(st)
    st.rx, st.rz = hx, hz
    Commander.Fire(st, acu)
    local ax, az = PosOf(acu)
    local tick = st.tick
    local hp = acu:GetHealth() / math.max(1, acu:GetMaxHealth())
    if hp < R15MP(st, 'hurt') then
        if Dist(ax, az, st.x, st.z) > 15 and ((not acu.ReforgedGo) or tick - acu.ReforgedGo > 30) then
            acu.ReforgedGo = tick
            acu.ReforgedJob = nil
            IssueClearCommands({ acu })
            IssueMove({ acu }, Ground(st.x, st.z))
        end
        Commander.Mend(st, acu)
        return true
    end
    local leash = R15MP(st, 'leash')
    if st.L.r22Stay then leash = import('/moho64ui/reforged/early.lua').Stay(st, leash) end
    local foe, fd
    for _, list in { st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(hx, hz), R15MP(st, 'fight'), 'Enemy') or {},
        st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(ax, az), 40, 'Enemy') or {} } do
        for _, u in list do
            if not u.Dead then
                local x, _, z = u:GetPositionXYZ()
                local d = Dist(x, z, ax, az)
                if Dist(x, z, st.x, st.z) <= leash and ((not fd) or d < fd or (d == fd and u:GetEntityId() < foe:GetEntityId())) then foe, fd = u, d end
            end
        end
    end
    if foe then
        if (not acu:IsUnitState('Attacking')) and ((not acu.ReforgedGo) or tick - acu.ReforgedGo > 30) then
            local x, _, z = foe:GetPositionXYZ()
            acu.ReforgedGo = tick
            acu.ReforgedJob = nil
            IssueClearCommands({ acu })
            IssueAggressiveMove({ acu }, Ground(x, z))
            if tick - (S.fightSaid or -9999) >= 300 then
                S.fightSaid = tick
                LOG(string.format('Reforged r15 army %d: %d:%02d: the commander at theirs %.0f from home', st.index, math.floor(tick / 600), math.mod(math.floor(tick / 10), 60), Dist(x, z, st.x, st.z)))
            end
        end
        S.acuFight = tick
        return true
    end
    -- (their extractors and engineers inside the cover: r15d seed 4242 lost 5 of 12 extractors to raids, the Rush AI
    -- built on the points, and from 8:00 the engineers met "cannot build (taken)" up to 95 times a minute, our income
    -- +15 to its +70)
    if hp >= R15MP(st, 'ecoHp') then
        local best, bd
        for _, u in (st.brain:GetUnitsAroundPoint(categories.MASSEXTRACTION + (categories.ENGINEER - categories.COMMAND), Ground(st.x, st.z), R15MP(st, 'cover') + 20, 'Enemy') or {}) do
            if not u.Dead then
                local x, _, z = u:GetPositionXYZ()
                if R15MCovered(st, x, z) then
                    local d = Dist(x, z, ax, az)
                    if (not bd) or d < bd or (d == bd and u:GetEntityId() < best:GetEntityId()) then best, bd = u, d end
                end
            end
        end
        if best then
            if (not acu:IsUnitState('Attacking')) and ((not acu.ReforgedGo) or tick - acu.ReforgedGo > 30) then
                local x, _, z = best:GetPositionXYZ()
                acu.ReforgedGo = tick
                acu.ReforgedJob = nil
                IssueClearCommands({ acu })
                IssueAttack({ acu }, best)
                if tick - (S.ecoSaid or -9999) >= 300 then
                    S.ecoSaid = tick
                    LOG(string.format('Reforged r15 army %d: %d:%02d: the commander at their %s in the cover, %.0f from home', st.index, math.floor(tick / 600), math.mod(math.floor(tick / 10), 60), best:GetUnitId(), Dist(x, z, st.x, st.z)))
                end
            end
            S.acuFight = tick
            return true
        end
    end
    if S.acuFight then
        S.acuFight = nil
        acu.ReforgedGo = tick
        acu.ReforgedJob = nil
        IssueClearCommands({ acu })
        IssueMove({ acu }, Ground(hx, hz))
        return true
    end
    if Dist(ax, az, st.x, st.z) > kBaseRadius + 25 and Dist(ax, az, hx, hz) > 30 then
        if (not acu.ReforgedGo) or tick - acu.ReforgedGo > 30 then
            acu.ReforgedGo = tick
            acu.ReforgedJob = nil
            IssueClearCommands({ acu })
            IssueMove({ acu }, Ground(hx, hz))
        end
        return true
    end
    local job = acu.ReforgedJob
    if job and job.kind == 'help' and (tick - job.tick > 100 or (job.builder and (Gone(job.builder) or not job.builder:IsUnitState('Building')))) then
        IssueClearCommands({ acu })
        acu.ReforgedJob = nil
        Job(st, acu, true)
    elseif acu:IsIdleState() then
        -- (a land factory first while the mass piles: r15c's store 52 to 100% from 4:59 with three factories)
        -- (the development line: the economy's board has the builds; the commander only lends a hand while the mass
        -- piles, else waits at the hold)
        if (not st.L.m28eco) and st.massRatio > R15MP(st, 'pile') and st.landFactories < WantedFactories(st) and TryFactory(st, acu) then return true end
        if st.massRatio > R15MP(st, 'pile') and HelpLand(st, acu) then return true end
        if not st.L.m28eco then Job(st, acu, true) end
        if acu:IsIdleState() and Dist(ax, az, hx, hz) > 15 then IssueMove({ acu }, Ground(hx, hz)) end
    end
    return true
end

local function Engineers(st)
    if st.L.scoredJobs and st.tick >= 1500 then AssignRoles(st) end
    if st.L.volley then Volley(st) end
    -- (round 3: the field engineers with nothing better, on "wait" or the last rung's help; while any is, no engineer
    -- is ordered: 70 to 93 engineers from 10:05 to 12:50 with 37 waiting)
    if st.L.scoredJobs then
        local idle = 0
        for _, e in st.engineers do
            local j = e.ReforgedJob
            if not Gone(e) and e.ReforgedRole == 'field' and j and (j.kind == 'wait' or (j.kind == 'help' and j.factory)) then idle = idle + 1 end
        end
        st.fieldIdle = idle
    end
    if st.L.scoredJobs and st.L.fields and st.tick >= 1800 then Recount(st) end
    -- (the fields' crews counted from the living each step: an engineer killed in the field, or taken off its job by
    -- the power or repair rules, left its place in a crew taken for good, and the fields filled up with ghosts)
    if st.L.fields then
        local cells, bigs = {}, {}
        local units = { st.acu }
        for _, e in st.engineers do table.insert(units, e) end
        for _, e in units do
            if e and not Gone(e) then
                local job = e.ReforgedJob
                if job and job.kind == 'reclaim' then
                    if e.ReforgedCell then cells[e.ReforgedCell] = (cells[e.ReforgedCell] or 0) + 1 end
                    if e.ReforgedBig then bigs[e.ReforgedBig] = (bigs[e.ReforgedBig] or 0) + 1 end
                else
                    e.ReforgedCell, e.ReforgedBig = nil, nil
                end
            end
        end
        st.cellCrews, st.bigCrews = cells, bigs
    end
    -- (v3) an energy emergency: the store nearly empty and the income under the demand. The six engineers nearest home
    -- that reclaim or help drop that and build generators now; the others' jobs never bring them to the power rule
    if st.L.reclaim and st.energyRatio < 0.1 and st.energyIn < (st.L.fields and (st.energyAskAvg or st.energyAsk) or (st.energyDemand or 0)) and Pending(st, 'power') < 6 and not (st.L.fields and st.tick < 1800) then
        local pulled = 0
        local list = {}
        for _, e in st.engineers do
            local job = e.ReforgedJob
            if not Gone(e) and e:GetFractionComplete() == 1 and job and (job.kind == 'reclaim' or job.kind == 'help') then
                local ex, ez = PosOf(e)
                table.insert(list, { e = e, d = Dist(ex, ez, st.x, st.z), id = tostring(e:GetEntityId()) })
            end
        end
        table.sort(list, function(a, b)
            if a.d ~= b.d then return a.d < b.d end
            return a.id < b.id
        end)
        for i = 1, math.min(6, Count(list)) do
            local e = list[i].e
            -- (an engineer the power rule refuses keeps its job: twenty "none" engineers reclaimed on with no job on
            -- record, and the fields' crews were counted at nothing)
            local job = e.ReforgedJob
            e.ReforgedJob = nil
            if TryPower(st, e, false) then
                pulled = pulled + 1
                Release(st, e)
            else
                e.ReforgedJob = job
            end
        end
        if pulled > 0 then st.pulled = (st.pulled or 0) + pulled end
    end
    for _, eng in st.engineers do
        if not Gone(eng) and eng:GetFractionComplete() == 1 then
            local job = eng.ReforgedJob
            -- (v3) an enemy that fights within thirty of an engineer away from home: the engineer runs for home and
            -- takes its job up again twenty seconds later. An extractor is 36 mass; the engineer is the base's growth.
            if st.L.reclaim and (not job or job.kind ~= 'flee') then
                local ex, ez = PosOf(eng)
                if Dist(ex, ez, st.x, st.z) > 45 and (st.brain:GetNumUnitsAroundPoint(st.cats.enemyFighting, Ground(ex, ez), 30, 'Enemy') or 0) > 0 then
                    IssueClearCommands({ eng })
                    IssueMove({ eng }, Ground(st.x, st.z))
                    eng.ReforgedJob = { kind = 'flee', tick = st.tick }
                    st.flights = (st.flights or 0) + 1
                    job = eng.ReforgedJob
                end
            end
            if job and job.kind == 'flee' then
                if st.tick - job.tick > 200 or eng:IsIdleState() then
                    eng.ReforgedJob = nil
                    Job(st, eng, false)
                end
            elseif job and job.kind == 'help' and (st.tick - job.tick > 300 or (job.target and (Gone(job.target) or not job.target:IsUnitState('Upgrading')))
                or (job.builder and (Gone(job.builder) or not job.builder:IsUnitState('Building')))) then
                IssueClearCommands({ eng })   -- (helping is looked at again every half minute, or when the upgrade is done)
                if job.target and not Gone(job.target) then job.target.ReforgedHelpers = math.max(0, (job.target.ReforgedHelpers or 1) - 1) end
                eng.ReforgedJob = nil
                Job(st, eng, false)
            -- (a field crew's job holds through its whole queue of props: it ends idle or after two minutes)
            elseif job and job.kind == 'reclaim' and (eng:IsIdleState() or ((not job.cell) and Gone(job.prop)) or st.tick - job.tick > 1200) then
                if Trace and st.tick < 4200 and job.cell then
                    LOG(string.format("Reforged AI trace %d: %s ends its cell after %d ticks (%s); reclaimed so far %.0f", st.tick, tostring(eng:GetEntityId()), st.tick - job.tick,
                        eng:IsIdleState() and "idle" or "time", st.brain:GetArmyStat('Economy_Reclaimed_Mass', 0).Value or 0))
                end
                eng.ReforgedJob = nil
                Job(st, eng, false)
            elseif job and job.kind == 'acu' and (st.tick - job.tick > 600 or Gone(job.acu) or eng:IsIdleState()) then
                eng.ReforgedJob = nil
                Job(st, eng, false)
            elseif job and job.kind == 'repair' and (eng:IsIdleState() or st.tick - job.tick > 600) then
                eng.ReforgedJob = nil
                Job(st, eng, false)
            elseif job and job.kind == 'wait' then
                if st.tick - job.tick > 100 then
                    eng.ReforgedJob = nil
                    Job(st, eng, false)
                end
            elseif eng:IsIdleState() then
                Job(st, eng, false)
            end
        end
    end
    local acu = st.acu
    -- (the blueprint: the opening, then up to the front, then back to the keep)
    if st.L.blueprint and acu and not Gone(acu) then
        if OpeningStep(st, acu) then return end
        -- (round 15 M, r15Small: on a small map the commander stays with the army at the hold by home)
        if st.L.r15Small and R15MHome(st, acu) then return end
        -- (round 12, r12Acu: as in EcoStep)
        if st.L.r12Acu and st.tick >= Commander.R12A.from then
            Commander.R12Step(st)
            return
        end
        if PushStep(st, acu) then return end
        Commander.KeepStep(st)
        return
    end
    -- (round 4: from 6:30 the commander fights, commander.lua)
    if st.L.spearhead and st.tick >= 3900 and acu and not Gone(acu) then
        Commander.Step(st)
        return
    end
    if st.L.keep and st.tick >= 6000 and acu and not Gone(acu) then
        Commander.KeepStep(st)
        return
    end
    if acu and not Gone(acu) and st.L.smart then
        local ax, az = PosOf(acu)
        local enemies = st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(ax, az), 32, 'Enemy') or {}
        if enemies[1] and acu:GetHealth() < acu:GetMaxHealth() * 0.75 then
            local friends = st.brain:GetUnitsAroundPoint(st.cats.landArmy + st.cats.pointDefence, Ground(ax, az), 32, 'Ally') or {}
            if Strength(enemies) > (Strength(friends) + 1500) * 1.2 then
                local ex, ez = Center(enemies)
                local d = math.max(1, Dist(ax, az, ex, ez))
                local fx, fz = st.x + (st.x - ex) / math.max(1, Dist(st.x, st.z, ex, ez)) * 45, st.z + (st.z - ez) / math.max(1, Dist(st.x, st.z, ex, ez)) * 45
                if d < 40 and (not acu.ReforgedFled or st.tick - acu.ReforgedFled > 50) then
                    acu.ReforgedFled = st.tick
                    acu.ReforgedJob = nil
                    IssueClearCommands({ acu })
                    IssueMove({ acu }, Ground(math.max(10, math.min(st.mapW - 10, fx)), math.max(10, math.min(st.mapH - 10, fz))))
                    return
                end
            end
        end
    end
    -- (the push or the hunt has the commander: nothing here moves it)
    if acu and not Gone(acu) and ((st.push and st.push.active) or (st.hunt and st.hunt.active)) then return end
    -- (v3) the commander hurt at home: every idle engineer near it repairs it
    if acu and not Gone(acu) and st.L.reclaim and acu:GetHealth() < acu:GetMaxHealth() * 0.9 and Dist(st.x, st.z, PosOf(acu)) < 40
        and not (st.L.r22Mend and not Commander.Mendable(acu)) then
        local ax, az = PosOf(acu)
        -- (six in all, those already at it counted: six more every step put forty-one engineers on the commander)
        local n = 0
        for _, e in st.engineers do
            if not Gone(e) and e.ReforgedJob and e.ReforgedJob.kind == 'repair' then n = n + 1 end
        end
        for _, e in st.engineers do
            if not Gone(e) and e:GetFractionComplete() == 1 and n < 6 then
                local exx, ezz = PosOf(e)
                if Dist(exx, ezz, ax, az) < 60 and (e:IsIdleState() or (e.ReforgedJob and e.ReforgedJob.kind == 'reclaim')) then
                    Release(st, e)
                    IssueClearCommands({ e })
                    IssueRepair({ e }, acu)
                    e.ReforgedJob = { kind = 'repair', tick = st.tick }
                    n = n + 1
                end
            end
        end
    end
    -- (v3) a raid near home that the commander can take (a few tanks: its gun and its armour beat twenty of them):
    -- the commander goes for it, with whatever army is at home
    -- (the fields' levels: only to seven minutes; after that the commander stays among the factories, where a raid
    -- of three it went out to meet at ten minutes had M28's hundred tanks behind it)
    if acu and not Gone(acu) and st.L.reclaim and acu:GetHealth() > acu:GetMaxHealth() * 0.55 and not (st.L.fields and st.tick >= 4200) then
        local threat = st.brain:GetUnitsAroundPoint(st.cats.enemyGround, Ground(st.x, st.z), 160, 'Enemy') or {}
        local strength = Strength(threat)
        -- (twenty tanks put out 500 damage a second: the commander's 12,000 last twenty seconds against them; it
        -- meets a dozen at most, and the rest is the guns')
        if threat[1] and strength > 0 and strength < 1500 then
            local tx, tz = Center(threat)
            if (not acu.ReforgedFight or st.tick - acu.ReforgedFight > 60) then
                acu.ReforgedFight = st.tick
                acu.ReforgedJob = nil
                IssueClearCommands({ acu })
                IssueAggressiveMove({ acu }, Ground(tx, tz))
                if not st.fightSaid or st.tick - st.fightSaid > 600 then
                    st.fightSaid = st.tick
                    LOG(string.format("Reforged AI: army %d: the commander meets a raid of %d near home (%.0f)", st.index, Count(threat), strength))
                end
            end
            return
        elseif acu.ReforgedFight and st.tick - acu.ReforgedFight < 300 and not threat[1] then
            acu.ReforgedFight = nil
            IssueClearCommands({ acu })
            IssueMove({ acu }, Ground(st.x, st.z))
        end
    end
    -- (v3) an attack near home that outweighs 4,000: the commander stands at the base's middle, behind the defences,
    -- while it lasts (the demoralization rule makes the commander the game)
    if acu and not Gone(acu) and st.L.reclaim then
        local big = st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(st.x, st.z), 130, 'Enemy') or {}
        if big[1] and Strength(big) > 4000 then
            if not acu.ReforgedShelter or st.tick - acu.ReforgedShelter > 100 then
                acu.ReforgedShelter = st.tick
                acu.ReforgedJob = nil
                local bx, bz = st.x + (st.x - st.gx) * 0.6, st.z + (st.z - st.gz) * 0.6
                IssueClearCommands({ acu })
                IssueMove({ acu }, Ground(math.max(10, math.min(st.mapW - 10, bx)), math.max(10, math.min(st.mapH - 10, bz))))
            end
            return
        end
    end
    if acu and not Gone(acu) then
        local ax, az = PosOf(acu)
        local hurt = acu:GetHealth() < acu:GetMaxHealth() * 0.6
        if (hurt or Dist(ax, az, st.x, st.z) > kBaseRadius + 25) and Dist(ax, az, st.x, st.z) > 20 then
            if not acu.ReforgedHome or st.tick - acu.ReforgedHome > 100 then
                acu.ReforgedHome = st.tick
                IssueClearCommands({ acu })
                IssueMove({ acu }, Ground(st.x, st.z))
            end
        else
            local job = acu.ReforgedJob
            if job and job.kind == 'help' and (st.tick - job.tick > (st.L.reclaim and 100 or 300)
                or (job.builder and (Gone(job.builder) or not job.builder:IsUnitState('Building')))) then
                IssueClearCommands({ acu })
                acu.ReforgedJob = nil
                Job(st, acu, true)
            elseif acu:IsIdleState() then
                Job(st, acu, true)
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Factories

local function Order(st, factory, kind)
    local id = Best(st, factory, kind)
    if not id then return false end
    IssueBuildFactory({ factory }, id, 1)
    local group = (kind == 'engineer') and 'engineers' or 'army'
    st.spent[group] = (st.spent[group] or 0) + Fact(id).mass
    return true
end

-- (bp13) M28's engineer count over the first twelve minutes: 13 a minute less 40, thirty at least, to the cap
local function BPPace(st)
    if st.tick >= 7200 then return 0 end
    return math.min(st.L.engineerCap, math.max(30, math.floor(13 * st.tick / 600 - 40)))
end

-- (round 7: what the economy's modules may use, archive/ai-plans/round-7-build-contract.md)
local EcoApi = {
    Fact = Fact, Best = Best, Choices = Choices, FindPlace = FindPlace, Build = Build, Free = Free,
    Gone = Gone, Dist = Dist, PosOf = PosOf, Ground = Ground, Spots = function() return Spots end,
    -- (adjacency, flag adj: the sides of a factory not to build on, whether a place blocks a land factory's way out,
    -- the places touching a building, the best touching place within reach)
    AdjSkip = AdjSkip, AdjInExit = AdjInExit, AdjSpots = AdjSpots, AdjBest = AdjBest,
    -- ([r17-2b] r17AdjGuard: none of our land units on a place or within a step of it)
    R17Clear = R17Clear, Key = Key,
    -- (round 22, isle.lua)
    AirSee = function(st) local S = R19See(st) R19Budget(st, S) return S end, MayUnit = function(st) return R18MayUnit(st) end,
    Danger = Danger, R6Danger = R6Danger, EnemyNear = EnemyNear, Pending = Pending, Strength = Strength,
    BuildRate = BuildRate, Speed = Speed, PropMass = PropMass, Order = Order, Threat = Threat,
    Log = function(st, module, text) LOG(string.format('Reforged eco %s army %d: %s', module, st.index, text)) end,
    -- (round 13 A, r13Def: the current AI's own defence placement for eco/defence.lua's board jobs)
    R13 = {
        Keep = function(st, eng) return KeepBuilds(st, eng) end,
        Strong = function(st, eng) return StrongBuilds(st, eng) end,
        Approach = function(st, eng) return R13Approach(st, eng) end,
        Post = function(st, eng) return R13Post(st, eng) end,
        Ring = function(st, eng) return R13Ring(st, eng) end,
        Share = function(st) return R13Share(st) end,
        ApproachPoint = function(st) return R13ApproachPoint(st) end,
        Seat = function(st) return Commander.SeatOf(st) end,
        Kinds = function() return R13K.defKinds end,
        -- ([r17-2a] step 2a, items 3 and 4: the volley's launchers (VolleyBuilds) and the experimentals (TryExperimental),
        -- which only the old engineer stage ran, as jobs of eco/defence.lua: st.L.volley, st.L.r17Exp)
        Volley = function(st, eng) return VolleyBuilds(st, eng) end,
        -- ([r17-2a] item 5: round 11's builds (the yards' anti-air, torpedo launchers, missile defences), R11Builds)
        R11 = function(st, eng) return R11Builds(st, eng) end,
        Radar = function(st, eng) return R17Radar(st, eng) end,
        -- (round 19, r19AntiAir: the anti-air turrets under way and the next, and its start)
        AirJobs = function(st) return R19Jobs(st) end,
        Air = function(st, eng, j) return R19Turret(st, eng, j) end,
        Experimental = function(st, eng) return R17Experimental(st, eng) end,
        ExperimentalWanted = function(st) return R17ExperimentalWanted(st) end,
    },
}

-- (round 22: eco/cap.lua, types.lua)
R22Cap = import('/moho64ui/reforged/eco/cap.lua')
R22Types = import('/moho64ui/reforged/types.lua')

-- (round 15 S, P3: eco/siege.lua, the siege answer and spotters first (r15Siege, r15Spot); loaded at the first ask,
-- nil when it did not load)
R15SState = { tried = false }
function R15S()
    if not R15SState.tried then
        R15SState.tried = true
        local ok, m = pcall(import, '/moho64ui/reforged/eco/siege.lua')
        if ok then R15SState.mod = m else WARN('Reforged AI: eco/siege.lua did not load: ' .. tostring(m)) end
    end
    return R15SState.mod
end

-- (round 7) the economy's step in place of Engineers: the modules, then the commander once the opening has handed it
-- back: the push, then the keep, as before
local function EcoStep(st)
    if not Eco then return Engineers(st) end
    -- (round 19, r19Early: the commander in a fight at home takes no orders from the opening and the seat)
    if st.L.r22Isle then import('/moho64ui/reforged/isle.lua').Look(st) end   -- (round 22: the way by land, asked of who walks on it)
    st.r19Fight = st.L.r19Early and st.L.r19EarlyAcu ~= false and import('/moho64ui/reforged/early.lua').Acu(st) or nil
    Eco.Step(st, EcoApi)
    if st.L.r22Cap then R22Cap.Step(st, EcoApi) end   -- (round 22: the unit limit)
    -- (round 12 follow-up, r12Tml: the missile defence, after the board's step)
    if st.L.r12Tml and st.tick >= 4800 then R12Tmd(st) end
    -- ([r17-2a] step 2a, item 3: the volley's launchers fire, as Engineers did; their builds are eco/defence.lua's)
    if st.L.volley then Volley(st) end
    -- (round 15 S, P3: spotters first, the siege's count, the duel group; eco/siege.lua's own loop)
    if st.L.r15Spot or st.L.r15Siege then
        local m = R15S()
        if m then m.Step(st, EcoApi) end
    end
    local acu = st.acu
    -- (round 15 M, r15Small: on a small map the commander under fire it cannot answer goes at the shooter or steps back,
    -- in the opening too)
    if st.r19Fight then return end
    if st.L.r55Kill and import('/moho64ui/reforged/eco/kill.lua').Acu(st) then return end   -- (round 55)
    if acu and not Gone(acu) and st.L.r45Leash and Leash45(st, acu) then return end
    if acu and not Gone(acu) and st.L.r15Small and R15MShelled(st, acu) then return end
    if acu and not Gone(acu) and Eco.OpeningDone(st) then
        -- (round 12, r12Acu: from 8:00 home and out of free damage, commander.lua R12Step, in place of the push)
        if st.L.r12Acu and st.tick >= Commander.R12A.from then
            Commander.R12Step(st)
            -- (round 13 A, r13Def: its tier-2 engineering, and the seat's tier-2 builds by its hand)
            if st.L.r13Def then
                R13Acu(st)
                R13Say(st)
            end
            return
        end
        -- (round 14 addendum, P2, eco_r12board only: before 6:00 the commander onto an armed raider near home)
        if st.L.eco_r12board and Commander.EarlyDefend(st) then return end
        -- (round 15 M, r15Small: on a small map the commander stays with the army at the hold by home, not the push)
        if st.L.r15Small and R15MHome(st, acu) then return end
        if PushStep(st, acu) then return end
        Commander.KeepStep(st)
    end
end

-- (round 7) an idle land factory asks the economy whether an engineer is due (the job board's unmet build power, the
-- opening's first engineers); true when one was ordered
local function EcoEngineer(st, f)
    if not Eco then return false end
    local tier = Eco.WantEngineer(st, EcoApi, f)
    if not tier then return false end
    -- (the tier it chose: the factories module leaves that engineer's blueprint on the factory)
    local bp = f.EcoEngineerBp
    if bp and f:CanBuild(bp) then
        IssueBuildFactory({ f }, bp, 1)
        st.spent.engineers = (st.spent.engineers or 0) + Fact(bp).mass
    elseif not Order(st, f, 'engineer') then
        return false
    end
    Eco.NoteOrdered(st, tier)
    return true
end

-- (2026-12-06, the AI matrix: the lower levels' navy) a naval factory's next ship, up to navalUnits: a submarine in three,
-- else a destroyer where the factory makes one, else a frigate
local function PlainNavalOrder(st, f)
    local L = st.L
    if (st.brain:GetCurrentUnits(st.cats.navy) or 0) >= L.navalUnits then return false end
    st.navalOrdered = (st.navalOrdered or 0) + 1
    if math.mod(st.navalOrdered, 3) == 0 and Order(st, f, 'sub') then return true end
    if Order(st, f, 'destroyer') then return true end
    if Order(st, f, 'frigate') then return true end
    return Order(st, f, 'sub')
end

-- (round 18, r18Grow: eco/grow.lua's word on a new unit)
-- (... and on an upgrade of the commander's: only when mass and energy carry it to its end)
function R18MayWork(st, u, name)
    local G = Eco and Eco.Module and Eco.Module('grow')
    if not G then return true end
    return G.MayWork(st, u, name)
end

function R18MayUnit(st)
    local G = Eco and Eco.Module and Eco.Module('grow')
    if not G then return true end
    return G.MayUnit(st)
end

-- (round 26, r26Flak, 2026-12-30) mobile anti-air at home on a small map before their first aircraft comes, not after: two at 4:30,
-- three at 6:00, four at 7:30. Until now it was ordered with the first bomber over the base and stood half a minute later: one
-- bomber of M28AI killed 5 to 9 engineers from 5:30 on in four games of six on SCMP_013 and 016
R26F = { from = 2700, every = 900, least = 2, most = 4, upto = 9000, wait = 300 }
function R26Flak(st, f)
    local S = st.r15m
    if not (S and S.small) or st.tick < R26F.from or st.tick > R26F.upto then return false end
    local n, orders = st.brain:GetCurrentUnits(st.cats.mobileAA), {}
    for _, t in (S.flak or {}) do
        if st.tick - t < R26F.wait then
            table.insert(orders, t)
            n = n + 1
        end
    end
    S.flak = orders
    if n >= math.min(R26F.most, R26F.least + math.floor((st.tick - R26F.from) / R26F.every)) then return false end
    if not Order(st, f, 'mobileAA') then return false end
    table.insert(S.flak, st.tick)
    return true
end

local function Factories(st)
    local brain, cats, L = st.brain, st.cats, st.L
    if L.r15Small then R15MStep(st) else R25MStep(st) end   -- (round 15 M: the army against theirs seen, their air, the 2:00 scout)
    local engineers = Count(st.engineers)
    local wantEngineers = math.max(3, math.min(L.engineerCap, math.floor(4 + st.massIn * L.engineerRate)))
    -- (v3: engineers in the strongest AIs' numbers, and as long as they find mass to reclaim)
    if L.reclaim then
        -- (M28 runs about one engineer per mass of income, a hundred at +190; each reclaims as much as one of ours.
        -- Past fifty the stream thins to one unit in four: the rest is the army)
        wantEngineers = math.max(L.earlyEngineers, math.min(L.engineerCap, math.floor(10 + st.massIn * L.engineerRate)))
        if (st.reclaimJobs or 0) > 0 and st.massRatio < 0.5 then wantEngineers = math.min(L.engineerCap, wantEngineers + 6) end
    end
    -- (the fields' levels: nine engineers a minute as long as the fields on our side within 320 hold mass, M28's
    -- count: 36 at four minutes, 54 at six, 90 at ten)
    if L.fields and Fields then
        if (not st.fieldMassTick) or st.tick - st.fieldMassTick > 120 then
            st.fieldMassTick = st.tick
            local sum, slots = 0, 0
            for key, c in Fields.cells do
                if Dist(c.x, c.z, st.x, st.z) < 320 and OurSide(st, c.x, c.z, 40) then
                    sum = sum + c.mass
                    if c.mass >= 40 then slots = slots + math.max(0, CrewCap(st, c.mass) - (st.cellCrews[key] or 0)) end
                end
            end
            st.fieldMass = sum
            st.fieldSlots = slots
        end
        -- (six a minute: 24 at four minutes, 36 at six, 60 at ten, as long as the fields carry them, one per eighty
        -- mass left in reach; M28's nine a minute ran on an income we don't have yet, and sixty-three engineers on
        -- +50 starved everything else, while 119 at sixteen minutes with 2,800 mass of fields left stood helping)
        wantEngineers = math.max(wantEngineers, math.min(L.engineerCap, math.floor(st.tick / 600 * (L.engineersPerMinute or 6)), math.floor((st.fieldMass or 0) / (L.fieldMassPerEngineer or 80))))
    end
    -- (round 2, the core's levels from 5:00: no count wanted; the turn rule below decides, the cap holds)
    if L.scoredJobs and st.tick >= 3000 then wantEngineers = L.engineerCap end
    local tanks = brain:GetCurrentUnits(cats.tank)
    local artillery = brain:GetCurrentUnits(cats.artillery)
    -- (the tier-2 land factories standing, for Spearhead's rule)
    st.landT2 = 0
    for _, f in st.factories do
        if not Gone(f) and f:GetFractionComplete() == 1 and not EntityCategoryContains(categories.AIR, f) and Fact(f:GetUnitId()).tech >= 2 then st.landT2 = st.landT2 + 1 end
    end
    local mobileAA = brain:GetCurrentUnits(cats.mobileAA)
    local fighters = brain:GetCurrentUnits(cats.fighter)
    local strikers = brain:GetCurrentUnits(cats.striker)
    local stalled = st.massRatio < 0.03 and st.massIn < st.massAsk * 0.6
    -- (v3: at a stall the factories wait, so that the extractors and generators under way finish at full speed; a
    -- stalled base builds everything at a crawl and compounds nothing)
    if L.reclaim and st.massRatio < 0.08 and st.massIn < st.massAsk then stalled = true end
    -- (the fields' levels: the factories order on through a stall, as M28's do at 2% of store: ours stood idle at
    -- 0% while the engineers spent the income on buildings, and the army stayed under twenty tanks for twelve minutes)
    if L.fields then stalled = st.massRatio < 0.02 and st.massIn < st.massAsk * 0.5 end
    -- (the fields' levels: with the energy gone and next to none coming in, no orders at all, engineers included: a
    -- factory's units took the energy of the generators that would have ended the stall, for four minutes)
    local hardStall = L.fields and st.energyRatio < 0.03 and st.energyIn < 100
    if hardStall then stalled = true end
    -- (round 1, the core's levels: the factories always order; the army is what the budget leaves)
    if L.scoredJobs then stalled = false end
    -- (round 6 step 2: the expansion factories found by their sites; the unit an expansion factory has begun tagged:
    -- an engineer to build the site's extractors, a guard to stay there)
    if L.r6Expand or L.r6Site2 then
        for _, c in (st.r6Sites or {}) do
            if c.fx and ((not c.factory) or Gone(c.factory)) then
                c.factory = nil
                for _, f in (brain:GetUnitsAroundPoint(categories.FACTORY * categories.LAND, Ground(c.fx, c.fz), 4, 'Ally') or {}) do
                    if not c.factory and f:GetArmy() == st.index then
                        c.factory = f
                        f.ReforgedSite = c.index
                    end
                end
            end
        end
        for _, f in st.factories do
            if not Gone(f) and f.ReforgedNextTag then
                local fu = f:GetFocusUnit()
                if fu and not fu.Dead and not fu.ReforgedTagged then
                    fu.ReforgedTagged = true
                    if f.ReforgedNextTag == 'eng' then
                        fu.ReforgedBP = 'mex'
                        fu.ReforgedSector = f.ReforgedSite
                        st.r6SectorCount[f.ReforgedSite] = (st.r6SectorCount[f.ReforgedSite] or 0) + 1
                    elseif f.ReforgedNextTag == 'guard' then
                        fu.ReforgedGuard = f.ReforgedSite
                    end
                    f.ReforgedNextTag = nil
                end
            end
        end
    end
    for _, f in st.factories do
        -- (round 7: a factory the economy has just told to upgrade may not show it until the next tick: left alone 3 s)
        if not Gone(f) and f:GetFractionComplete() == 1 and f:IsIdleState() and not f:IsUnitState('Upgrading')
            and not (L.m28eco and f.EcoUpgradeIssued and st.tick - f.EcoUpgradeIssued < 30) then
            local isNaval = EntityCategoryContains(categories.NAVAL, f)
            if not f.ReforgedRally and not isNaval then
                f.ReforgedRally = true
                IssueFactoryRallyPoint({ f }, Ground(st.gx, st.gz))
            end
            local isAir = EntityCategoryContains(categories.AIR, f)
            local tech = Fact(f:GetUnitId()).tech
            -- (round 6 step 2: an expansion factory's first eight: 2 engineers, 2 land scouts, 4 guards)
            local handled = false
            -- (round 6 step C: a site factory's first two: 1 engineer (an extractor builder) and 1 land scout)
            if L.r6Site2 and f.ReforgedSite and (f.ReforgedSiteMade or 0) < 2 then
                local k = (f.ReforgedSiteMade or 0) + 1
                local kind, tag = 'landScout', nil
                if k == 1 then kind, tag = 'engineer', 'eng' end
                if Order(st, f, kind) then
                    f.ReforgedSiteMade = k
                    f.ReforgedNextTag = tag
                    handled = true
                    if kind == 'engineer' then engineers = engineers + 1 end
                end
            end
            if L.r6Expand and f.ReforgedSite and (f.ReforgedSiteMade or 0) < 8 then
                local k = (f.ReforgedSiteMade or 0) + 1
                local kind, tag = 'tank', 'guard'
                if k <= 2 then kind, tag = 'engineer', 'eng' elseif k <= 4 then kind, tag = 'landScout', nil end
                if Order(st, f, kind) then
                    f.ReforgedSiteMade = k
                    f.ReforgedNextTag = tag
                    handled = true
                    if kind == 'engineer' then engineers = engineers + 1 end
                end
            end
            if handled then
                -- (ordered above)
            elseif not isAir and EntityCategoryContains(categories.LAND, f) then
                -- engineers first (and one of each new tier as soon as a factory can make it)
                local topEngineers = 0
                for _, e in st.engineers do
                    if not Gone(e) and Fact(e:GetUnitId()).tech >= tech then topEngineers = topEngineers + 1 end
                end
                -- (the first few at once; later every third unit of a factory while more are wanted)
                local orders = f.ReforgedOrders or 0
                f.ReforgedOrders = orders + 1
                local early = st.tick < 1500 and engineers < L.earlyEngineers
                -- (v3: in the first five minutes, and while engineers are far short of what is wanted, two of every
                -- three units are engineers)
                local engineerTurn = engineers < wantEngineers and (math.mod(orders, 3) == 0 or
                    (L.reclaim and (st.tick < 3600 or engineers * 1.5 < wantEngineers) and math.mod(orders, 3) ~= 2))
                -- (v3: the first three minutes all engineers, to six minutes two of three until there are thirty: on a
                -- map with rocks and trees each pays for itself in half a minute of reclaim; the third unit a tank,
                -- for the raids that come at five minutes)
                if L.reclaim and engineers < 30 and ((st.tick < 1500 and math.mod(orders, 4) ~= 3) or (st.tick < 3600 and math.mod(orders, 3) ~= 2)) then engineerTurn = true end
                -- (by request, matching its engineer count: three of four until sixty, then two of three
                -- to the want; M28 runs a hundred and ten by minute ten)
                -- (three of four until twenty-four, then every other unit to the want: M28 stands at 55 engineers
                -- and 39 tanks at six minutes; three of four to sixty left us one tank against its first sweep)
                -- (M28's own split, read off its games: 9 engineers and 1 tank at two minutes, 23 and 14 at four, 49
                -- and 34 at six. Ours was 24 and 3 at four minutes, and its raiders took our extractors as fast as
                -- they went up: twelve at four minutes, ten at six)
                -- (and the split over the game: three of four engineers to six minutes, 23 to 52 of them from four to
                -- six, then one to one and the army grows 20 to 37 to 80 by ten. One to one from the sixth engineer
                -- gave 28 engineers and 13 extractors at six minutes against its 52 and 28)
                if L.fields then
                    if engineers < 6 then engineerTurn = true
                    elseif engineers < 40 and engineers < wantEngineers and math.mod(orders, 4) ~= 3 then engineerTurn = true
                    elseif engineers < wantEngineers and math.mod(orders, 2) == 0 then engineerTurn = true
                    else engineerTurn = false end
                elseif L.reclaim and engineers >= 50 then
                    engineerTurn = engineers < wantEngineers and math.mod(orders, 4) == 0
                end
                -- (round 2, plan step 1, the core's levels from 5:00: an engineer only when none has stood waiting
                -- for half a minute and a free point or an open place in a field crew is there, one turn in three at
                -- most. Engineers took half the factories' turns from 7 to 11 minutes: 1 to 1.8 tanks a factory a minute)
                -- (the worker's change: two turns in three from 5:00 to 7:00, while there is work for them; one in three
                -- from 5:00 left 15 extractors at 7:00 to round 1's 28, the points between five and seven untaken)
                if L.scoredJobs and st.tick >= 3000 then
                    local work = (st.freeSpots or 0) > 0 or (st.fieldSlots or 0) > 0
                    if st.tick < 4200 then
                        engineerTurn = engineers < 60 and work and math.mod(orders, 3) ~= 2
                    else
                        -- (round 3's "none while any field engineer waits" tried: 44 to 50 engineers to M28's 100 and more, the
                        -- store full; back to round 2's: no field engineer waiting in the last 30 s)
                        engineerTurn = engineers < L.engineerCap and math.mod(orders, 3) == 0 and st.tick - (st.lastWait or -9999) > 300 and work
                    end
                end
                -- (round 1, the core's levels: an engineer only within the budget's share; else the unit is the army's)
                if L.scoredJobs and engineerTurn and not Allow(st, 'engineers', 50) then engineerTurn = false end
                -- (the push's levels: from 2:30, every other unit a tank, so that the commander has its escort)
                if L.push and st.tick >= 1500 and st.tick < (L.pushAt or 2400) + 900 and math.mod(orders, 2) == 1 then engineerTurn = false end
                -- (round 3, plan step 2: pickets, land scouts outside the army, 8 by 7:00, 16 by 11:00, 24 by
                -- 15:00, one factory turn in eight while short; M28 runs 33 to 88 scouts, we ran none, and its
                -- artillery and launchers shelled our army from beyond what it saw)
                if L.blueprint then
                    if not st.bpEngF or Gone(st.bpEngF) then st.bpEngF = f end
                    if (not st.bpArmyF or Gone(st.bpArmyF)) and f ~= st.bpEngF then st.bpArmyF = f end
                    -- (the extra factories make engineers on a half-full store only up to 30 and 6 a minute: past that
                    -- they made nothing else, and the store stood at 99% with 7 land units at 11:00)
                    local target = math.min(L.engineerCap, 30 + 6 * st.tick / 600)
                    engineerTurn = (f == st.bpEngF and engineers < L.engineerCap) or (st.massRatio > 0.5 and f ~= st.bpArmyF and engineers < target)
                    if L.bpEngStop then
                        local work = st.tick < 3000 or engineers < 30 or (((st.freeSpots or 0) > 0 or (st.fieldSlots or 0) > 0) and st.tick - (st.lastWait or -9999) > 300)
                        st.bpEngWork = work
                        if not work then
                            engineerTurn = false
                            st.bpEngStopped = (st.bpEngStopped or 0) + 1
                        end
                        -- (bp22: the other factories make the army; engineers only while fewer than 30 stand. With the
                        -- reclaimers off the base's builds the store stood over half and they made engineers: 43 to 64
                        -- from 6:59 to 7:59, 10 land units at 7:59 to bp14's 35, seed 4242, start 1)
                        -- (bp22 v3: tried, the other factories on the army alone from 30: 42 engineers at 10:59 to bp14's
                        -- 73 and M28's 98, reclaimed 5,645 to 8,611. They make engineers on a half-full store again, every
                        -- other unit, so that the army keeps coming)
                        if L.bpReclaimers and f ~= st.bpEngF and engineerTurn and math.mod(orders, 2) == 1 then engineerTurn = false end
                        -- (bp22 v4: a count to keep, "lots of tier 1's": 30 at 5:00 and 5 a minute more, to the cap; below
                        -- it the other factories but the army's make every other unit an engineer on any store, while
                        -- there is work. One engineers' factory alone gave 36 at 10:59 (M28 95))
                        if L.bpReclaimers and f ~= st.bpEngF and f ~= st.bpArmyF and st.tick >= (L.bpExpandRoles and 2400 or 3000) and work then
                            local curve = math.min(L.engineerCap, math.floor(30 + 5 * (st.tick - 3000) / 600))
                            if L.bpExpandRoles then curve = math.min(L.engineerCap, math.floor(24 + 6 * (st.tick - 2400) / 600)) end
                            if engineers < curve and math.mod(orders, 2) == 0 then engineerTurn = true end
                        end
                    end
                    -- (bp13: M28's pace, 13 a minute less 40 from 5:00 (25 at 5:00, 51 at 7:00, 77 at 9:00, 90 at
                    -- 10:00), by every land factory but the army's, on any store, to 12:00. bp10, seed 777, start 1:
                    -- 42 engineers at 7:00, 43 at 8:00, 46 at 9:00 (M28 45, 58, 71) with the store at 0 to 12%: the
                    -- half-full rule held the other factories and the stall held the engineers' own)
                    if L.bpEco and st.tick < 7200 and f ~= st.bpArmyF and engineers < BPPace(st) then engineerTurn = true end
                    -- (round 6 step E, variant 2: 10 by 3:00, 24 by 5:00, by every land factory)
                    if L.r6OpenEng and st.tick < 3000 then
                        local want = (st.tick < 1800) and math.max(4, math.floor(10 * st.tick / 1800)) or math.floor(10 + 14 * (st.tick - 1800) / 1200)
                        if engineers < want then engineerTurn = true end
                    end
                    if f ~= st.bpEngF then early = false end
                end
                -- (round 15 M, r15Small: no engineer while the army is short of 1.2 times theirs seen; two tanks per
                -- engineer from the second factory on a small map)
                if L.r15Small then early, engineerTurn = R15MTurn(st, f, orders, engineers, early, engineerTurn) end
                local pickets = L.scoredJobs and L.v3eyes ~= false and st.tick >= 1500 and brain:GetCurrentUnits(cats.landScout) < (L.r22Cap and R22Cap.Scouts(st, st.tick >= 9000 and 24 or (st.tick >= 6600 and 16 or 8)) or (st.tick >= 9000 and 24 or (st.tick >= 6600 and 16 or 8)))
                -- (round 7: with the economy on, it alone says when an engineer is due; the old rules make none)
                if L.m28eco and Eco then
                    early, engineerTurn = false, false
                end
                -- (round 15 M, r15Small on the development line: the same rules hold the economy's engineers back; not
                -- while the calculator's plan runs, nor while it rebuilds the engineer count after an early hand-over)
                local r15Block = false
                if L.r15Small and L.m28eco and Eco and not (st.eco and st.eco.plan and (st.eco.plan.active or st.eco.plan.rebuildHard)) then
                    local _, ok = R15MTurn(st, f, orders, engineers, true, true)
                    r15Block = not ok
                end
                if L.r26Flak and R26Flak(st, f) then
                    mobileAA = mobileAA + 1   -- (round 26: two at home before their first bomber)
                elseif L.r30Posts and import('/moho64ui/reforged/eco/posts.lua').Make(st, f, orders) then
                    tanks = tanks + 1   -- (round 30: a light unit for the posts at the outer extractors)
                elseif L.r32Hunt and import('/moho64ui/reforged/eco/hunt.lua').Make(st, f, orders) then
                    tanks = tanks + 1   -- (round 32: a light unit for the hunt)
                elseif L.m28eco and Eco and not r15Block and EcoEngineer(st, f) then
                    engineers = engineers + 1
                elseif pickets and math.mod(orders, 8) == 4 and Order(st, f, 'landScout') then
                    -- (a picket ordered)
                elseif L.r15Small and st.r15m and st.r15m.scoutWant and not st.r15m.scoutOrdered and Order(st, f, 'landScout') then
                    st.r15m.scoutOrdered = st.tick   -- (round 15 M: the 2:00 scout, none standing)
                elseif L.landScout and not st.landScoutOrdered and engineers >= 2 and Order(st, f, 'landScout') then
                    st.landScoutOrdered = true
                elseif not (L.m28eco and Eco) and (early or (tech > 1 and topEngineers < (L.fields and 4 or 2)) or engineerTurn or not st.landPath) then
                    -- (at a stall only while engineers are few: they are the reclaim)
                    if (not stalled or engineers * 2 < wantEngineers or (L.bpEco and engineers < BPPace(st))) and not hardStall and (engineers < wantEngineers + 2 or (L.bpEco and engineers < BPPace(st))) and Order(st, f, 'engineer') then engineers = engineers + 1 end
                elseif L.r19AntiAir and R19MobileAA(st, f, tech, orders) then
                    -- (round 19: anti-air by what they fly, before the units' share, the siege's groups and its tier-1 cap: 17
                    -- against 31 aircraft)
                    mobileAA = mobileAA + 1
                elseif st.isle and st.isle.air and not import('/moho64ui/reforged/isle.lua').LandTurn(st, EcoApi) then
                    -- (round 22: no land way to any enemy, a wide water: a land army for what comes ashore, no more)
                elseif L.r18Grow and not R18MayUnit(st) then
                    -- (round 18: the units' share of the income is spent, eco/grow.lua: the factory waits its turn)
                elseif L.r15Siege and R15S() and R15S().Land(st, f) then
                    -- (round 15 S, P3, eco/siege.lua: Aeon's duel group from tier 2; once a tier-2 land factory stands, the
                    -- tier-1 factories make no army over 3,000 mass of tier 1)
                elseif L.spearhead and tech == 1 and (st.landT2 or 0) >= 3 then
                    -- (the blueprint: the first land factory makes the engineers, a great many; the others fight)
                -- (round 4, Spearhead: from three tier-2 land factories the tier-1 ones build no army)
                elseif L.spearhead and tech >= 2 and brain:GetCurrentUnits(cats.mobileShield) < math.floor((tanks + artillery) / 10) and Order(st, f, 'mobileShield') then
                    -- (one mobile shield per ten of the army)
                elseif L.bpMix and not stalled then
                    -- (bp12, the arena, M28's land army at 13:00 (bp5 seed 777: 36 scouts, 10 artillery, 13 AA, 8 light bots,
                    -- 13 missile launchers, 8 tanks, 2 mobile AA of tier 2, 2 mobile shields, 6 hover tanks; 6,383 mass):
                    -- against it at equal mass our tier-1 mixes traded 0.2 to 0.7, the same mix in UEF units 1.17, 1.27 and
                    -- 0.66 at three gaps, and that mix without its scouts 0.38, 0.58 and 0.65. By count: scouts 36%,
                    -- artillery 20% (tier 2: missile launchers), AA 13%, mobile shields 3% from tier 2, the rest tanks)
                    local scouts = brain:GetCurrentUnits(cats.landScout)
                    local shields = brain:GetCurrentUnits(cats.mobileShield)
                    local total = tanks + artillery + mobileAA + scouts + shields + 1
                    local list = { { 'landScout', 0.36 - scouts / total }, { 'artillery', 0.20 - artillery / total }, { 'mobileAA', 0.13 - mobileAA / total } }
                    if tech >= 2 then table.insert(list, { 'mobileShield', 0.03 - shields / total }) end
                    table.sort(list, function(a, b) return a[2] > b[2] end)
                    local done = false
                    for _, k in list do
                        if k[2] > 0 and Order(st, f, k[1]) then done = true break end
                    end
                    if not done and Order(st, f, 'tank') then tanks = tanks + 1 end
                elseif not stalled then
                    local total = tanks + artillery + mobileAA + 1
                    local aaShare = st.enemyAir and 0.2 or 0.08
                    -- (round 3, plan step 5: the core's AA by their air remembered, 0.6 of its mass in AA of
                    -- ~50 each, two at least; a share gave 25 AA at 17:00 against three bombers)
                    local aaShort = mobileAA / total < aaShare
                    -- (tried 2026-12-02 and off: the threat map's air layer leaves out aircraft that carry units, and
                    -- the UEF's tier-2 gunship (uea0203) is one: 17 of them at 17:00 met 6 AA and killed 3,272)
                    if L.scoredJobs and st.cmd and L.v3aa then
                        local airMass = 0
                        for _, id in st.cmd.T.order do
                            local m = st.cmd.T.mem[id]
                            if m.air and GetGameTick() - m.tick <= 900 then airMass = airMass + m.air end
                        end
                        aaShort = mobileAA < math.max(2, math.floor(airMass * 0.6 / 50))
                    end
                    -- (round 15 M, r15Small: on a small map no anti-air until their aircraft are seen)
                    if L.r15Small and st.r15m and st.r15m.small and not (st.r15m.air or st.enemyAir) then aaShort = false end
                    if L.r19AntiAir then aaShort = false end   -- (round 19: R19MobileAA above has said it)
                    if aaShort and Order(st, f, 'mobileAA') then
                        mobileAA = mobileAA + 1
                    elseif artillery / total < (L.spearhead and 0.1 or ((L.bpT2 and tech >= 2) and 0.3 or 0.2)) and Order(st, f, 'artillery') then
                        artillery = artillery + 1
                    elseif Order(st, f, 'tank') then
                        tanks = tanks + 1
                    end
                end
            elseif isNaval then
                if L.navalCap and not L.bpNavy then PlainNavalOrder(st, f) end
                -- (bp19: submarines, as many as their ships remembered call for: 1.2 times their mass, three at least
                -- as pickets, thirty at most)
                if L.r41Fleet then
                    -- (round 41, eco/fleet.lua: frigates, submarines, a yard up a tier, destroyers and cruisers)
                    local ok, err = pcall(import('/moho64ui/reforged/eco/fleet.lua').Order, st, EcoApi, f, (st.eco and st.eco.live and st.eco.live.inc) or st.massIn or 0)
                    if not ok then WARN('Reforged fleet army ' .. tostring(st.index) .. ': ' .. tostring(err)) end
                elseif L.bpNavy then
                    local subs = brain:GetCurrentUnits(cats.sub)
                    local theirs = 0
                    if st.cmd and st.cmd.T then
                        for _, id in st.cmd.T.order do
                            local m = st.cmd.T.mem[id]
                            if m.naval and m.mobile and st.tick - m.tick <= 900 then theirs = theirs + ((m.stats and m.stats.mass) or 300) end
                        end
                    end
                    local want = math.max(6, math.min(30, math.ceil(theirs * 1.3 / 360)))
                    st.navyWant = want
                    local frigates = brain:GetCurrentUnits(cats.frigate)
                    -- (round 11, N1: submarines only until their first destroyer is seen, R11NavalOrder)
                    if L.r11Navy and R11NavalOrder(st, f, subs, want) then
                        -- (ordered there, or nothing: submarines only)
                    elseif L.bpNavyAA and subs + frigates < want and frigates * 3 < subs and Order(st, f, 'frigate') then
                        st.navyOrders = (st.navyOrders or 0) + 1
                    elseif ((L.bpNavyAA and (subs + frigates)) or subs) < want and Order(st, f, 'sub') then
                        st.navyOrders = (st.navyOrders or 0) + 1
                    elseif subs < want then
                        Why(st, 'naval: no submarine')
                    end
                end
            elseif isAir then
                -- (round 22, isle.lua Eyes: more scouts for a missile)
                local eyes, pause = L.scouts, 300
                if st.isle and st.isle.on then eyes, pause = import('/moho64ui/reforged/isle.lua').Eyes(st, eyes) end
                if st.airScouts < eyes and st.tick - (st.scoutOrdered or -9999) > pause and Order(st, f, 'airScout') then
                    st.scoutOrdered = st.tick
                elseif engineers < 2 then
                    if Order(st, f, 'engineer') then engineers = engineers + 1 end
                elseif L.r22Cap and R22Cap.NoOldAir(st, tech) then
                    -- (round 22: at the unit limit the places are the better units')
                elseif st.isle and st.isle.air and EcoEngineer(st, f) then
                    engineers = engineers + 1   -- (round 22: two land factories made 8 engineers by 9:00, not 33, xb_aN32)
                elseif st.isle and st.isle.air and import('/moho64ui/reforged/isle.lua').AirOrder(st, EcoApi, f) then
                    -- (round 22: the income goes into the air)
                elseif L.r19Fighters and R19AirOrder(st, f) then
                    -- (round 19: the fighters by what they fly)
                -- (the strike's levels: the first two groups of bombers before any fighter, unless the enemy flies)
                elseif L.r6OpenNoFort and st.tick < 3600 then
                    -- (round 6 step E, variant 3: the air factory makes no bombers before 6:00)
                elseif L.strike and not st.enemyAir and strikers < (L.strikeSize or 3) * 2 and Order(st, f, 'striker') then
                    strikers = strikers + 1
                -- (the fields' levels: eight fighters and six bombers at most in the air; twenty-six aircraft at
                -- twelve minutes were a fifth of the mass, and the bombers died within two minutes of leaving)
                elseif L.fields and fighters >= 4 and strikers >= (L.strikeSize or 3) * 2 then
                    -- (nothing: the air factory waits; M28 flies six aircraft at ten minutes, our twelve were a tenth of the spend)
                elseif L.fields and strikers >= (L.strikeSize or 3) * 2 and fighters < 4 and Order(st, f, 'fighter') then
                    fighters = fighters + 1
                elseif L.fields and fighters >= 4 and Order(st, f, 'striker') then
                    strikers = strikers + 1
                elseif not stalled then
                    local fighterShare = st.enemyAir and 0.6 or 0.35
                    if fighters / (fighters + strikers + 1) < fighterShare and Order(st, f, 'fighter') then
                        fighters = fighters + 1
                    elseif Order(st, f, 'striker') then
                        strikers = strikers + 1
                    elseif Order(st, f, 'fighter') then
                        fighters = fighters + 1
                    end
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Upgrades: extractors and factories up a tier when the economy has room for it, as far as the level goes

-- (round 3, plan step 4: the energy store under 15%: the upgrades under way paused, then the air factories;
-- on again over 40%. Tanks and generators never pause. The store stood at 0% at 7:20, 10:05 and 12:50)
local function Shed(st)
    if not st.L.scoredJobs then return end
    if st.energyRatio < 0.15 and not st.shedding then
        st.shedding = true
        local n = 0
        for _, list in { st.mexes, st.factories } do
            for _, u in list do
                if not Gone(u) and u:IsUnitState('Upgrading') then u:SetPaused(true) u.ReforgedShed = true n = n + 1 end
            end
        end
        for _, f in st.factories do
            if not Gone(f) and EntityCategoryContains(categories.AIR, f) and not f.ReforgedShed and not (st.isle and st.isle.air) then f:SetPaused(true) f.ReforgedShed = true n = n + 1 end
        end
        st.shedCount = (st.shedCount or 0) + 1
    elseif st.shedding and st.energyRatio > 0.4 then
        st.shedding = false
        for _, list in { st.mexes, st.factories } do
            for _, u in list do
                if not Gone(u) and u.ReforgedShed then u:SetPaused(false) u.ReforgedShed = nil end
            end
        end
    end
end

-- (round 6 step D1) the free points on our half less those refused as "no path", counted every 6 s
local function R6FreeReach(st)
    if st.r6FreeTick and st.tick - st.r6FreeTick < 60 then return st.r6Free end
    st.r6FreeTick = st.tick
    local free = 0
    for _, s in Spots.mass do
        local home = Dist(s.x, s.z, st.x, st.z)
        local ours = true
        for _, e in st.enemies do
            if Dist(s.x, s.z, e.x, e.z) < home then ours = false break end
        end
        if ours and not (st.r6NoPath and st.r6NoPath[Key(s.x, s.z)])
            and (st.brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(s.x, s.z), 2, 'Ally') or 0) == 0
            and (st.brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(s.x, s.z), 2, 'Enemy') or 0) == 0 then
            free = free + 1
        end
    end
    st.r6Free = free
    return free
end

-- (round 6 step D1) each extractor going up gets 3 base-crew engineers helping: the nearest within 250 that are not
-- building, on no help or flight; their help holds until the upgrade is done
local function R6UpHelp(st)
    for _, m in st.mexes do
        if not Gone(m) and m:IsUnitState('Upgrading') then
            local helpers = 0
            for _, e in st.engineers do
                local j = e.ReforgedJob
                if not Gone(e) and j and j.kind == 'help' and j.target == m then helpers = helpers + 1 end
            end
            local mx, mz = PosOf(m)
            while helpers < 3 do
                local best, bestD, bestId
                for _, e in st.engineers do
                    local j = e.ReforgedJob
                    if not Gone(e) and e:GetFractionComplete() == 1 and e.ReforgedRole == 'base' and Fact(e:GetUnitId()).tech == 1
                        and not e:IsUnitState('Building') and not (j and (j.kind == 'help' or j.kind == 'flee')) then
                        local ex, ez = PosOf(e)
                        local d = Dist(ex, ez, mx, mz)
                        local id = tostring(e:GetEntityId())
                        if d < 250 and ((not bestD) or d < bestD or (d == bestD and id < bestId)) then best, bestD, bestId = e, d, id end
                    end
                end
                if not best then break end
                IssueClearCommands({ best })
                IssueGuard({ best }, m)
                best.ReforgedJob = { kind = 'help', tick = st.tick + 3000, target = m, r6 = true }
                m.ReforgedHelpers = (m.ReforgedHelpers or 0) + 1
                helpers = helpers + 1
                st.r6UpHelpers = (st.r6UpHelpers or 0) + 1
            end
        end
    end
end

-- (round 6 step D1) once four tier-2 (or higher) extractors stand: mass storage on the four sides of each, nearest home
-- first, one order at a time, by the nearest base-crew engineer that is not building
local function R6Storage(st)
    local t2 = {}
    for _, m in st.mexes do
        if not Gone(m) and m:GetFractionComplete() == 1 and Fact(m:GetUnitId()).tech >= 2 and not m:IsUnitState('Upgrading') then
            local mx, mz = PosOf(m)
            table.insert(t2, { m = m, x = mx, z = mz, d = Dist(mx, mz, st.x, st.z), id = tostring(m:GetEntityId()) })
        end
    end
    st.r6T2 = table.getn(t2)
    -- (adjacency, flag `adj`: from the first such extractor, +12.5% of its mass for each storage (200 mass: back in
    -- 4.5 min round a tier-2, 1.5 min round a tier-3); two orders at a time, three with mass in store (one at a time,
    -- 4 storages on 1 of 7 tier-2 extractors at 14:40). Round 6's D1: from the fourth, one at a time)
    local first, atOnce = 4, 1
    if st.L.adj and not st.L.r6Up then
        first = 1
        atOnce = st.massRatio > 0.3 and 3 or 2
    end
    if table.getn(t2) < first or Pending(st, 'storage') >= atOnce or st.massRatio < 0.05 then return end
    table.sort(t2, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    local eng, id
    for _, t in t2 do
        if not eng then
            local msize = Fact(t.m:GetUnitId()).size
            for _, off in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
                if not eng then
                    -- the builder: the nearest base-crew engineer not building, within 250
                    local best, bestD, bestId
                    for _, e in st.engineers do
                        local j = e.ReforgedJob
                        if not Gone(e) and e:GetFractionComplete() == 1 and e.ReforgedRole == 'base' and not e:IsUnitState('Building')
                            and not (j and (j.kind == 'help' or j.kind == 'flee')) then
                            local ex, ez = PosOf(e)
                            local d = Dist(ex, ez, t.x, t.z)
                            local eid = tostring(e:GetEntityId())
                            if d < 250 and ((not bestD) or d < bestD or (d == bestD and eid < bestId)) then best, bestD, bestId = e, d, eid end
                        end
                    end
                    if not best then return end
                    local list = Choices(st, best, 'storage')
                    local sid = list[Count(list)]
                    if not sid then return end
                    local ssize = Fact(sid).size
                    local h = (msize + ssize) / 2
                    local x, z = t.x + off[1] * h, t.z + off[2] * h
                    local clear = st.brain:CanBuildStructureAt(sid, Ground(x, z))
                    if clear then
                        for _, r in st.reserved do
                            if r.eng and not Gone(r.eng) and r.eng.ReforgedJob == r.job and math.abs(x - r.x) < (ssize + r.size) / 2 and math.abs(z - r.z) < (ssize + r.size) / 2 then clear = false end
                        end
                    end
                    if clear and Build(st, best, 'storage', sid, x, z, 600) then
                        eng, id = best, sid
                        st.r6Storages = (st.r6Storages or 0) + 1
                    end
                end
            end
        end
    end
end

local function Upgrades(st)
    local L = st.L
    Shed(st)
    -- (adjacency: mass storage round the tier-2 and tier-3 extractors)
    -- [r17-2b] (not with r17AdjAll: R6Storage's builders are the core's base crew, which the lower levels have none of;
    -- their storages are R17Storages', in Job)
    if L.adj and not L.r6Up and not L.r17AdjAll then R6Storage(st) end
    if L.r6Up then
        R6UpHelp(st)
        R6Storage(st)
    end
    -- (v3: the energy store alone decides; the power rule's margin held every upgrade back. The store runs low by
    -- design now, since generators come as it drains: only an empty store, or an income under the demand, holds an
    -- upgrade back)
    if L.reclaim then
        -- (round 6, 5a: with the gate, only while already short of energy; else the forecast decides each upgrade)
        if (L.r6Gate and st.energyRatio < 0.05 and st.energyIn < (st.energyAsk or 0)) or ((not L.r6Gate) and (st.energyRatio < 0.12 or ((not L.r6Up) and st.energyRatio < 0.5 and st.energyIn < (st.energyAskAvg or 0) * 0.9))) then
            Why(st, 'upgrades: energy')
            return
        end
    elseif st.energyRatio < 0.4 or NeedPower(st) then
        return
    end
    local upgradingMex, upgradingFactory = 0, 0
    for _, m in st.mexes do
        if not Gone(m) and m:IsUnitState('Upgrading') then upgradingMex = upgradingMex + 1 end
    end
    for _, f in st.factories do
        if not Gone(f) and (f:IsUnitState('Upgrading') or (f.ReforgedUpgrade and st.tick - f.ReforgedUpgrade < 900)) then
            upgradingFactory = upgradingFactory + 1
        end
    end
    -- mass extractors: the lowest tier nearest home first
    -- (v3: an extractor's upgrade is the best buy in the game, 900 mass for four more a second: from the third extractor
    -- on, one more upgrading per twenty of income, and the third tier once the income carries it)
    local allowed = 1 + math.floor(st.massIn / 25) + (st.massRatio > 0.8 and 2 or 0)
    local room = (st.massRatio > 0.25 or st.massIn >= st.massAsk) and Count(st.mexes) >= 4
    if L.reclaim then
        allowed = 1 + math.floor(st.massIn / 20) + (st.brain:GetEconomyStored('MASS') > 800 and 3 or 0)
        -- (each upgrade under way draws about 90 energy: no more of them than the energy income has room for, over
        -- the rest of the demand; seven at once took the store to 0% for five minutes)
        local headroom = st.energyIn + 200 - ((st.energyDemand or 0) - 90 * upgradingMex)
        -- (the fields' levels: the generators under way count as income, else the upgrades wait on the power and the
        -- power's budget waited on the upgrades, for ten minutes)
        if L.fields then
            for _, r in st.reserved do
                if r.kind == 'power' and r.eng and not Gone(r.eng) and r.eng.ReforgedJob == r.job then headroom = headroom + (r.energy or 20) end
            end
        end
        allowed = math.min(allowed, math.max(0, math.floor(headroom / 90)))
        if allowed <= upgradingMex then Why(st, 'upgrades: energy room') end
        room = (st.massRatio > 0.12 or st.massIn >= st.massAsk * 0.9) and Count(st.mexes) >= 3
        -- (not before the factories and engineers that compound faster: six minutes, unless the income carries it;
        -- and never while free mass points on our side wait for an extractor, which pays back ten times faster)
        if st.tick < (L.mexUpAt or 0) and st.massIn < 40 then room = false end
        -- (from six to fourteen minutes only from a half-full store: the factories, their upgrades and the guns come
        -- first in the window the first big attack decides; ten upgrades then, 9,000 mass, left six factories)
        if L.fortify and st.tick < 8400 and st.massRatio < 0.5 then
            room = false
            Why(st, 'upgrades: the guns first')
        end
        -- (unless the base is big and the store a third full: then the extractors at home go up while the engineers
        -- still spread)
        if (st.freeSpots or 0) > 3 and Count(st.mexes) < 20 then
            room = false
            Why(st, 'upgrades: free points')
        end
        -- (the fields' levels: M28's second-tier extractors are its mid-game, 13 at twelve minutes and 26 at
        -- fourteen, +6 each, 23,000 mass in by then; ours stood at four, held back by a store that the factories and
        -- generators kept at 0%. From seven minutes, one more going up per fifteen of income, on the energy's room,
        -- unless the store is empty with the income short)
        if L.fields then
            -- (one more under way per 25 of mass income, and one per 150 of energy income: fifteen at once at +142
            -- drew 1,350 energy of +950 and the base crawled at 0% energy for two minutes)
            -- (M28's pace: 2 second-tier extractors at nine minutes, 5 at ten, 12 at twelve, 23 at fourteen; thirteen
            -- of ours begun by eleven took 37% of everything spent, and the factories got 6%)
            -- (and M28 upgrades its factories first: nine second-tier factories at ten minutes to four extractors,
            -- sixteen to nineteen at fourteen; its tier-2 army at fourteen minutes is what breaks the base. One
            -- extractor at a time to twelve minutes, then one more per sixty of income)
            local minute = st.tick / 600
            allowed = (minute < 12) and 1 or (1 + math.floor((st.massInAvg or st.massIn) / 60))
            -- (round 1, the core's levels: no clock; one more under way per thirty of income, the budget's 15% and the
            -- energy's room hold them)
            if L.scoredJobs then allowed = 1 + math.floor((st.massInAvg or st.massIn) / 30) end
            -- (round 5: the extractors' upgrades the main spend from 8:00, one under way per 20 of income)
            if L.econ and st.tick >= 4800 then allowed = 1 + math.floor((st.massInAvg or st.massIn) / 20) end
            -- (bp15: from 12:00, one more per 15 of income: M28 upgrades about six a minute from 14:00 to 20:00)
            if L.bpLate and st.tick >= 7200 then allowed = 1 + math.floor((st.massInAvg or st.massIn) / 15) end
            allowed = math.min(allowed, math.floor(st.energyIn / 150))
            -- (the energy by the store, not the model: an upgrade when the store is over 30%, or the income covers
            -- the request; the modelled headroom refused every upgrade for ten minutes at a store of 100%)
            if st.energyRatio < 0.3 and st.energyIn < (st.energyAskAvg or st.energyAsk) then
                allowed = math.min(allowed, upgradingMex)
                Why(st, 'upgrades: energy room')
            end
            room = st.tick >= 4200 and Count(st.mexes) >= 8 and (st.massRatio > 0.05 or st.massIn >= st.massAsk * 0.8)
            if (st.freeSpots or 0) > 3 and Count(st.mexes) < 15 then
                room = false
                Why(st, 'upgrades: free points')
            end
        end
    end
    -- (the fields' levels: what the upgrades under way still want, held to forty seconds of income: tier-3 upgrades
    -- begun at thirteen minutes took 44% of everything spent by fourteen, and the factories stood idle at 0%)
    local upgradeLeft = 0
    if L.fields then
        for _, list in { st.mexes, st.factories } do
            for _, u in list do
                if not Gone(u) and u:IsUnitState('Upgrading') then
                    local up = Fact(u:GetUnitId()).up
                    local progress = u.GetWorkProgress and u:GetWorkProgress() or 0
                    if type(progress) ~= 'number' then progress = 0 end
                    if up then upgradeLeft = upgradeLeft + Fact(up).mass * (1 - progress) end
                end
            end
        end
        if upgradeLeft > (st.massInAvg or st.massIn) * ((L.bpUp and 90) or L.upgradeSeconds or 40) then
            room = false
            Why(st, 'upgrades: forty seconds of income under way')
        end
    end
    local minuteNow = st.tick / 600
    -- (round 5: the eight extractors nearest home may go to tier 3 from 17:00)
    local inner = {}
    if L.econ then
        local byD = {}
        for _, m in st.mexes do
            if not Gone(m) then
                local mx, mz = PosOf(m)
                table.insert(byD, { m = m, d = Dist(mx, mz, st.x, st.z), id = tonumber(m:GetEntityId()) or 0 })
            end
        end
        table.sort(byD, function(a, b)
            if a.d ~= b.d then return a.d < b.d end
            return a.id < b.id
        end)
        for i = 1, math.min(8, table.getn(byD)) do inner[byD[i].m] = true end
    end
    -- (round 6 step D1: from 8:00 or under 10 reachable free points, exactly one under way, two from +100; none before)
    if L.r6Up then
        local active = st.tick >= 4800 or R6FreeReach(st) < 10
        if active and not st.r6UpFrom then
            st.r6UpFrom = st.tick
            LOG(string.format("Reforged AI: army %d at %d:%02d: R6UP on (%d reachable points free, mass +%.0f)", st.index,
                math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), R6FreeReach(st), st.massIn))
        end
        allowed = active and (((st.massInSlow or st.massIn) >= 100) and 2 or 1) or 0
        room = active
    end
    if upgradingMex < allowed and room then
        local best, bestTech, bestD
        for _, m in st.mexes do
            if not Gone(m) and m:GetFractionComplete() == 1 and not m:IsUnitState('Upgrading') then
                local fact = Fact(m:GetUnitId())
                local top = L.mexTech
                if L.reclaim and L.t3MexAt and st.massIn < L.t3MexAt then top = math.min(top, 2) end
                -- (the fields' levels: tier 3 from eighteen minutes on +200, as M28 goes up: none before twenty)
                if L.fields and not (minuteNow >= 18 and (st.massInAvg or st.massIn) >= 200) then top = math.min(top, 2) end
                if L.econ then top = (minuteNow >= 17 and inner[m]) and 3 or 2 end
                if fact.up and fact.tech < top and m:CanBuild(fact.up) then
                    local mx, mz = PosOf(m)
                    local d = Dist(mx, mz, st.x, st.z)
                    -- (the fields' levels: the extractors within 150 of home only; the outer ones went up and died to
                    -- M28's sweeps, 27,000 mass of upgrades by nineteen minutes for six second-tier extractors standing)
                    -- (round 2, plan step 7, the core's levels: by safety, not 150: no farther than the
                    -- strongpoint and 100, and no danger near it for a minute. 11 points lie within 150; our
                    -- second-tier extractors went 9 to 4 from 13 to 21 minutes while M28's went 16 to 56)
                    local far = L.fields and d > 150
                    if L.scoredJobs then
                        if Danger(st, mx, mz, 40) > 0 then m.ReforgedUnsafe = st.tick end
                        far = d > Dist(st.rx or st.x, st.rz or st.z, st.x, st.z) + 100 or st.tick - (m.ReforgedUnsafe or -9999) < 600
                    end
                    if (not best or fact.tech < bestTech or (fact.tech == bestTech and d < bestD)) and not far then
                        best, bestTech, bestD = m, fact.tech, d
                    end
                end
            end
        end
        -- (round 6, 5a: the gate on each upgrade; a refusal leaves it for a later step)
        local gateOk, gatePred = true, nil
        if best and L.r6Gate then
            local okG, pred = R6Gate(st, R6Job(Fact(best:GetUnitId()).up, R6Num(best, 'GetBuildRate'), 0, best:GetUnitId()), 'upgrade')
            if okG == false then gateOk = false Why(st, 'upgrades: the forecast') end
            gatePred = pred
        end
        if best and gateOk and (L.r6Up or Allow(st, 'upgrades', Fact(Fact(best:GetUnitId()).up).mass)) then
            if L.r6Gate and gatePred then
                st.r6Watch = st.r6Watch or {}
                table.insert(st.r6Watch, { u = best, bp = Fact(best:GetUnitId()).up, t0 = st.tick, pred = gatePred })
            end
            if L.r6Up then st.r6UpBegun = (st.r6UpBegun or 0) + 1 end
            IssueUpgrade({ best }, Fact(best:GetUnitId()).up)
            st.spent.upgrades = (st.spent.upgrades or 0) + Fact(Fact(best:GetUnitId()).up).mass
            st.upMex = (st.upMex or 0) + Fact(Fact(best:GetUnitId()).up).mass
            st.upMexN = (st.upMexN or 0) + 1
        end
    end
    -- factories: land first, then air
    local factoryRoom = st.massRatio > 0.7 and 2 or 1
    if L.reclaim and st.brain:GetEconomyStored('MASS') > 800 then factoryRoom = 3 end
    -- (v3: a factory's upgrade, 800 then 3,150 mass, only on a third of the store and an income that carries it: three
    -- went through at +23 and starved the extractors)
    local upgradeRoom = st.massRatio > 0.1
    local steady = st.steadyIn or st.massIn
    if L.reclaim then
        upgradeRoom = st.massRatio > 0.3 and steady >= 40 and Affordable(st, 800)
        -- (the first two second-tier factories from six minutes on 25 of steady income, whatever the store: their
        -- engineers build the big generators, their units are the army, and a gate on the store deadlocked them
        -- against the factory count for nine minutes)
        if st.t2Factories < 2 and st.tick >= 3600 and steady >= 25 then upgradeRoom = true end
        -- (and only as the energy income has room: each draws about 90 while it goes up; four at once emptied the store)
        local headroom = st.energyIn + 150 - (st.energyDemand or 0)
        if L.fields then
            for _, r in st.reserved do
                if r.kind == 'power' and r.eng and not Gone(r.eng) and r.eng.ReforgedJob == r.job then headroom = headroom + (r.energy or 20) end
            end
        end
        if headroom < 90 and upgradingFactory >= 1 then
            upgradeRoom = false
            Why(st, 'factory upgrade: energy room')
        end
        -- (the fields' levels: by the store, as the extractors; and the first second-tier factory at six minutes
        -- whatever the energy, since its engineers are the big generators; M28 has one at eight minutes and six at
        -- ten, with +2,000 energy from them)
        if L.fields then
            -- (M28's second-tier factories: 2 at nine minutes, 6 at ten, 8 to 11 at eleven, 6,400 mass of its first
            -- ten minutes; its second-tier army and the engineers for the big generators)
            local minute = st.tick / 600
            factoryRoom = (minute < 8) and 1 or ((minute < 10) and 2 or (((st.massInAvg or st.massIn) > 100) and 3 or 2))
            if L.scoredJobs then factoryRoom = 1 + math.floor((st.massInAvg or st.massIn) / 50) end
            if L.spearhead and st.tick >= 3600 then factoryRoom = math.max(2, 1 + math.floor((st.massInAvg or st.massIn) / 30)) end
            upgradeRoom = (st.massRatio > 0.05 and steady >= 25) or (st.t2Factories < 2 and st.tick >= 3600 and steady >= 25)
            if st.energyRatio < 0.3 and st.energyIn < (st.energyAskAvg or st.energyAsk) and upgradingFactory >= 1 then
                upgradeRoom = false
                Why(st, 'factory upgrade: energy room')
            end
            -- (at six minutes it took 1,410 mass of a +25 income, 56 seconds of everything; M28's first comes at nine
            -- on +89: from eight minutes, or sooner on +40 of steady income)
            if st.t2Factories < 1 and st.landFactories >= 3 and (st.tick >= 4800 or (st.tick >= 3600 and steady >= 60)) then upgradeRoom = true end
            if st.tick < 4800 and steady < 60 then upgradeRoom = false end
            -- (round 3, plan step 4: the first tier-2 land factory begun by 6:30, four helping)
            if L.scoredJobs and st.t2Factories < 1 and st.landFactories >= 2 and st.tick >= 3600 then upgradeRoom = true end
            if upgradeLeft > (st.massInAvg or st.massIn) * ((L.econ and st.tick >= 4800) and 120 or (L.upgradeSeconds or 40)) then upgradeRoom = false end
            -- (bp11, "join them": M28's tier-2 land factories 2 at 9:00, 6 at 10:00, 9 to 14 at 13:00; ours 1 to 4 at 13:00
            -- on 15 to 20 of tier 1, its tier-2 army trading ours at 0.1 to 0.3. One and a half more a minute from 7:00,
            -- ten at most, outside the budget's share, while there is mass in store and the energy is not stalled)
            st.bpT2Push = false
            if L.bpT2 and st.tick >= 4800 then
                local want = math.min(10, math.floor((st.tick / 600 - 7) * 1.5))
                local upLand = 0
                for _, f in st.factories do
                    if not Gone(f) and f:IsUnitState('Upgrading') and not EntityCategoryContains(categories.AIR, f) then upLand = upLand + 1 end
                end
                if (st.landT2 or 0) + upLand < want and st.massRatio > 0.03 and not (st.energyRatio < 0.1 and st.energyIn < (st.energyAskAvg or st.energyAsk)) then
                    upgradeRoom = true
                    factoryRoom = math.max(factoryRoom, 3)
                    st.bpT2Push = true
                end
            end
        end
    end
    if upgradingFactory < factoryRoom and upgradeRoom then
        local function Raise(isAir, count)
            local wantTech = math.min(L.maxTech, (st.massIn >= L.t3At and 3) or (st.massIn >= L.t2At and 2) or 1)
            if L.reclaim then wantTech = math.min(L.maxTech, (steady >= 120 and 3) or (steady >= 25 and 2) or 1) end
            -- (the fields' levels: tier 3 from eighteen minutes on +200 of steady income, M28's pace)
            if L.fields and wantTech >= 3 and not (minuteNow >= 18 and steady >= 200) then wantTech = 2 end
            -- (round 4, Spearhead: tier 2 from 6:00 whatever the income; one tier-3 factory at 14:00 on +150)
            if L.econ and not L.spearhead then
                local t3 = 0
                for _, f in st.factories do
                    if not Gone(f) and Fact(f:GetUnitId()).tech >= 3 then t3 = t3 + 1 end
                end
                if wantTech >= 3 and not (minuteNow >= 17 and t3 < 1) then wantTech = 2 end
                if minuteNow >= 17 and t3 < 1 then wantTech = 3 end
            end
            if L.spearhead then
                wantTech = minuteNow >= 6 and 2 or 1
                local t3 = 0
                for _, f in st.factories do
                    if not Gone(f) and Fact(f:GetUnitId()).tech >= 3 then t3 = t3 + 1 end
                end
                if minuteNow >= 14 and steady >= 150 and t3 < 1 then wantTech = 3 end
            end
            if L.bpT2 and st.bpT2Push and not isAir then wantTech = math.max(wantTech, math.min(2, L.maxTech)) end
            if count < (isAir and 1 or 3) then return false end
            local best, bestTech
            for _, f in st.factories do
                if not Gone(f) and f:GetFractionComplete() == 1 and not f:IsUnitState('Upgrading') and
                    not (f.ReforgedUpgrade and st.tick - f.ReforgedUpgrade < 900) and
                    EntityCategoryContains(isAir and categories.AIR or categories.LAND, f) then
                    local fact = Fact(f:GetUnitId())
                    -- (the highest tier first, or for the fields' levels the lowest: every factory to tier 2 before any
                    -- goes to 3, as M28 has thirteen tier-2 and one tier-3 at fourteen minutes)
                    local better = (not best) or (L.fields and fact.tech < bestTech) or ((not L.fields) and fact.tech > bestTech)
                    if fact.up and fact.tech < wantTech and f:CanBuild(fact.up) and better and not (L.blueprint and f == st.bpEngF and not (L.bpEngStop and st.bpEngWork == false)) then
                        best, bestTech = f, fact.tech
                    end
                end
            end
            -- (asked after the unit it is building)
            if not best then return false end
            if not (L.bpT2 and st.bpT2Push and not isAir and Fact(best:GetUnitId()).tech < 2) and not Allow(st, 'upgrades', Fact(Fact(best:GetUnitId()).up).mass) then return false end
            if L.bpT2 and st.bpT2Push and not isAir then st.bpT2Ups = (st.bpT2Ups or 0) + 1 end
            IssueUpgrade({ best }, Fact(best:GetUnitId()).up)
            st.spent.upgrades = (st.spent.upgrades or 0) + Fact(Fact(best:GetUnitId()).up).mass
            st.upFac = (st.upFac or 0) + Fact(Fact(best:GetUnitId()).up).mass
            st.upFacN = (st.upFacN or 0) + 1
            best.ReforgedUpgrade = st.tick
            if not isAir then st.firstT2Begun = true end
            return true
        end
        if not Raise(false, st.landFactories) then Raise(true, st.airFactories) end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Army: targets

-- Where `probe` can stand at or next to (x, z), coming from (fx, fz): the point itself, else a point 10, 18 or 28 short
-- of it on the way from (fx, fz). nil when none is reachable. (A structure fills its footprint: its middle is never
-- reachable on foot, the ground beside it is.) No probe (aircraft): the point itself.
--
-- [fix-lag3] (2026-12-22) Unit:CanPathTo is the dearest call the AI makes: a search of up to 400,000 steps, 0.1 to 1.2 s a
-- call, and Reach asked it up to four times for every target, again at every step of every wave from the same place
-- (Shards, where no enemy start can be walked to: 16,000 answers in 15 minutes, nearly all for the same few goals, 6 s of
-- the game and single beats of 0.8 s). What Reach found is now kept: the same kind of unit asking for the same goal (an 8
-- cell) from the same place (a 24 cell) gets the same answer for 5 minutes (no) or one minute (yes); and an army asks at
-- most four new questions a beat, all armies together eight: a Reach that finds no room left answers nil at once and keeps
-- nothing, so the next step asks it again (the questions are spread over the steps). Off with the test global ReforgedFL3Off.
local FL3 = { noFor = 3000, yesFor = 600, goalCell = 8, fromCell = 24, perArmy = 4, perBeat = 8, most = 4000 }
local FL3Backs = { 10, 18, 28 }
local FL3Beat = { tick = -1, n = 0 }
local function Reach(probe, x, z, fx, fz, st)
    if not probe then return x, z end
    local memo, tick, key
    if st and not rawget(_G, 'ReforgedFL3Off') then
        tick = GetGameTick()
        memo = st.reachMemo
        if not memo then memo = { n = 0 } st.reachMemo = memo end
        key = probe:GetUnitId() .. ' ' .. math.floor(x / FL3.goalCell) .. ' ' .. math.floor(z / FL3.goalCell) .. ' ' ..
            math.floor(fx / FL3.fromCell) .. ' ' .. math.floor(fz / FL3.fromCell)
        local m = memo[key]
        if m and tick - m.tick < (m.k and FL3.yesFor or FL3.noFor) then
            if not m.k then return nil end
            if m.k == 0 then return x, z end
            local d = math.max(1, Dist(x, z, fx, fz))
            local back = FL3Backs[m.k]
            if back < d then return x + (fx - x) / d * back, z + (fz - z) / d * back end
            -- (nearer than that now: asked again)
        end
        if FL3Beat.tick ~= tick then FL3Beat.tick, FL3Beat.n = tick, 0 end
        if st.reachTick ~= tick then st.reachTick, st.reachN = tick, 0 end
        if st.reachN >= FL3.perArmy or FL3Beat.n >= FL3.perBeat then return nil end
        st.reachN, FL3Beat.n = st.reachN + 1, FL3Beat.n + 1
    end
    local found
    if probe:CanPathTo(Ground(x, z)) then
        found = 0
    else
        local d = math.max(1, Dist(x, z, fx, fz))
        for i = 1, 3 do
            local back = FL3Backs[i]
            if back < d then
                if memo then st.reachN, FL3Beat.n = st.reachN + 1, FL3Beat.n + 1 end
                local px, pz = x + (fx - x) / d * back, z + (fz - z) / d * back
                if probe:CanPathTo(Ground(px, pz)) then found = i break end
            end
        end
    end
    if memo then
        if memo.n >= FL3.most then memo = { n = 0 } st.reachMemo = memo end
        memo[key] = { tick = tick, k = found }
        memo.n = memo.n + 1
    end
    if not found then return nil end
    if found == 0 then return x, z end
    local d = math.max(1, Dist(x, z, fx, fz))
    local back = FL3Backs[found]
    return x + (fx - x) / d * back, z + (fz - z) / d * back
end

-- the nearest enemy thing of a kind to (x, z) that `probe` can reach (probe: a land unit, or nil for the air)
local function Target(st, cat, x, z, probe)
    local found = st.brain:GetUnitsAroundPoint(cat, Ground(x, z), 2048, 'Enemy') or {}
    local list = {}
    for _, u in found do
        if not Gone(u) then
            local ux, uz = PosOf(u)
            table.insert(list, { x = ux, z = uz, d = Dist(x, z, ux, uz), id = tostring(u:GetEntityId()) })
        end
    end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    for i = 1, math.min(5, Count(list)) do
        local rx, rz = Reach(probe, list[i].x, list[i].z, x, z, st)
        if rx then return rx, rz end
    end
    return nil
end

-- (round 17, r17NavalReach: the ships' waves (the lower levels' navalCap) took the land army's targets, the nearest five
-- enemy buildings and units, each by CanPathTo, which a ship never passes on land: 8 x Intermediate on Seton's Clutch
-- asked 14,572 such questions to 18:20, every answer "no", up to 1.3 s a step, and the waves stood at home. Now a ship's
-- wave looks for what a ship can reach: the nearest enemy ships and naval buildings, else the water within its guns'
-- reach of the nearest enemy buildings (a point up to that reach short of each, on the way from the wave); else nothing
-- new. archive/ai-plans/round-17-perf.md)
local R17Naval = { look = 12, backs = { 10, 18, 28, 40, 55, 75 } }
local ShipRanges = {}
local function ShipRange(u)
    local id = u:GetUnitId()
    local r = ShipRanges[id]
    if r then return r end
    r = 0
    local bp = u:GetBlueprint() or {}
    for _, wp in (bp.Weapon or {}) do
        if (wp.Damage or 0) > 0 and wp.RangeCategory ~= 'UWRC_AntiAir' and wp.RangeCategory ~= 'UWRC_Countermeasure' then
            r = math.max(r, wp.MaxRadius or 0)
        end
    end
    ShipRanges[id] = r
    return r
end

local function NavalTarget(st, x, z, probe)
    if not probe then return nil end
    local range = ShipRange(probe)
    for _, cat in { categories.NAVAL - categories.WALL, st.cats.enemyBuilding } do
        local found = st.brain:GetUnitsAroundPoint(cat, Ground(x, z), 2048, 'Enemy') or {}
        local list = {}
        for _, u in found do
            if not Gone(u) then
                local ux, uz = PosOf(u)
                table.insert(list, { x = ux, z = uz, d = Dist(x, z, ux, uz), id = tostring(u:GetEntityId()) })
            end
        end
        table.sort(list, function(a, b)
            if a.d ~= b.d then return a.d < b.d end
            return a.id < b.id
        end)
        for i = 1, math.min(R17Naval.look, Count(list)) do
            local c = list[i]
            if probe:CanPathTo(Ground(c.x, c.z)) then return c.x, c.z end
            local d = math.max(1, c.d)
            for _, back in R17Naval.backs do
                if back < d and back <= range then
                    local px, pz = c.x + (x - c.x) / d * back, c.z + (z - c.z) / d * back
                    if probe:CanPathTo(Ground(px, pz)) then return px, pz end
                end
            end
        end
    end
    return nil
end

local function NextTarget(st, x, z, probe)
    local tx, tz = Target(st, st.cats.enemyBuilding, x, z, probe)
    if tx then return tx, tz end
    tx, tz = Target(st, st.cats.enemyGround, x, z, probe)
    if tx then return tx, tz end
    -- nothing known: the nearest enemy start that can be reached ([fix-lag3] the starts nearest first, asked until one
    -- answers: the same start as asking them all (the first of equals), without the questions of the farther ones and the
    -- second question of the chosen one)
    local starts = {}
    for k, e in st.enemies do table.insert(starts, { e = e, d = Dist(x, z, e.x, e.z), k = k }) end
    table.sort(starts, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.k < b.k
    end)
    for _, s in starts do
        local rx, rz = Reach(probe, s.e.x, s.e.z, x, z, st)
        if rx then return rx, rz end
    end
    return nil
end

-- The target worth the most against how well it is defended (Advanced and Extreme): of the enemy's nearest
-- buildings of a kind, the one with the best value / (defence x distance) that `ours` can take (defence x the
-- level's attackRatio at most; with ours nil, any). Economy counts double. Returns x, z and the defence there.
local function BestTarget(st, cat, x, z, probe, ours, air)
    local found = st.brain:GetUnitsAroundPoint(cat, Ground(x, z), 4096, 'Enemy') or {}
    local list = {}
    for _, u in found do
        if not Gone(u) then
            local ux, uz = PosOf(u)
            table.insert(list, { u = u, x = ux, z = uz, d = Dist(x, z, ux, uz), id = tostring(u:GetEntityId()) })
        end
    end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    local scored = {}
    for i = 1, math.min(20, Count(list)) do
        local c = list[i]
        local def = EnemyNear(st, c.x, c.z, air and 30 or 40, air)
        local value = math.max(20, Fact(c.u:GetUnitId()).mass)
        if EntityCategoryContains(categories.ECONOMIC, c.u) then value = value * 2 end
        c.def, c.score = def, value / ((def + 100) * (c.d + 200))
        if (not ours) or def * st.L.attackRatio <= ours then table.insert(scored, c) end
    end
    table.sort(scored, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.id < b.id
    end)
    for i = 1, math.min(4, Count(scored)) do
        local c = scored[i]
        local rx, rz = Reach(probe, c.x, c.z, x, z, st)
        -- [r17-2a] (the unit chosen, 4th: r17Raid keeps it while it stands)
        if rx then return rx, rz, c.def, c.u end
    end
    return nil
end

-- ---------------------------------------------------------------------------------------------------------------
-- Army: Novice to Intermediate, waves

local function Collect(st, cat, poolName)
    local pool = Alive(st[poolName])
    for _, u in (st.brain:GetListOfUnits(cat, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() == 1 and not u.ReforgedGroup then
            u.ReforgedGroup = 'pool'
            table.insert(pool, u)
        end
    end
    st[poolName] = pool
    return pool
end

-- enemies at home: everyone at home goes to the nearest of them; returns it (or nil), and all of them. The order is
-- given again only when that enemy is another one or has moved on, or every ten seconds; units that are idle get it
-- at once. (Given every step, the units kept turning from one enemy to the next instead of fighting.)
local function DefendHome(st, pool, flag)
    local threat = st.brain:GetUnitsAroundPoint(st.cats.enemyGround, Ground(st.x, st.z), kDefendRadius, 'Enemy') or {}
    local danger, dd
    for _, u in threat do
        if not Gone(u) then
            local ux, uz = PosOf(u)
            local d = Dist(ux, uz, st.x, st.z)
            if not dd or d < dd then danger, dd = u, d end
        end
    end
    -- (v3, the levels with `hold`) nothing at home: a raid on one of our extractors anywhere on our side that the
    -- army at home outweighs, the nearest, is met too; else our outer extractors fall one by one while the army waits
    -- (the fields' levels leave the raids to the commander and its escort, the hunt: the pool sent out at eight tanks'
    -- worth met M28's main force behind the raid and died, 15 tanks to 4 in two minutes)
    if not danger and st.L.hold and Count(pool) > 0 and Strength(pool) >= (st.L.fields and 1200 or 1500) then
        local ours = Strength(pool)
        local bestD
        for _, m in st.mexes do
            if not Gone(m) then
                local mx, mz = PosOf(m)
                local d = Dist(mx, mz, st.x, st.z)
                -- (the fields' levels: the ring to 220, where M28's groups take seventeen extractors in two minutes)
                if d > kDefendRadius and d < (st.L.fields and 220 or 150) and (not bestD or d < bestD) then
                    -- (what stands within sixty of the extractor is the raid; what stands within 120 is the sweep it
                    -- belongs to, and that is what the army would meet)
                    local raid = st.brain:GetUnitsAroundPoint(st.cats.enemyGround, Ground(mx, mz), 60, 'Enemy') or {}
                    local sweep = st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(mx, mz), 120, 'Enemy') or {}
                    if raid[1] and Strength(sweep) * (st.L.fields and 1.3 or 1.5) < ours then
                        local rx, rz = Center(raid)
                        local near, nd
                        for _, u in raid do
                            if not Gone(u) then
                                local ux, uz = PosOf(u)
                                local du = Dist(ux, uz, rx, rz)
                                if not nd or du < nd then near, nd = u, du end
                            end
                        end
                        danger, dd, bestD, threat = near, d, d, raid
                    end
                end
            end
        end
    end
    local at = flag .. 'At'
    -- (v3, `hold`: an attack that outweighs the army at home is met at the defences, not in the open: the army stands
    -- at the gather point under the guns and shields and shoots what comes into range)
    if danger and st.L.hold and Count(pool) > 0 and Strength(threat) > Strength(pool) * 0.9 then
        local last = st[at]
        if (not last) or not last.held or st.tick - last.tick > 150 then
            IssueClearCommands(pool)
            -- (among the factories, beside the commander: in the open at the gather point the pool died to every
            -- sweep; an attacker that wants it must come under the guns. The fields' levels stand at their gun
            -- cluster, seventy out on the enemy's side, so that the guns and the army fight together)
            if st.L.fields then
                IssueMove(pool, Ground(st.x + (st.gx - st.x) * 2.5, st.z + (st.gz - st.z) * 2.5))
            else
                IssueMove(pool, Ground(st.x, st.z))
            end
            st[at] = { u = danger, held = true, tick = st.tick }
            if not st.heldAtHomeSaid or st.tick - st.heldAtHomeSaid > 600 then
                st.heldAtHomeSaid = st.tick
                LOG(string.format("Reforged AI: army %d stands at its defences: %d units against an attack of %d (%.0f)", st.index, Count(pool), Count(threat), Strength(threat)))
            end
        end
        st[flag] = true
        return danger, threat
    end
    if danger and Count(pool) > 0 then
        local dx, dz = PosOf(danger)
        local last = st[at]
        if (not last) or last.held or last.u ~= danger or Dist(dx, dz, last.x, last.z) > 20 or st.tick - last.tick > 100 then
            IssueClearCommands(pool)
            IssueAggressiveMove(pool, Ground(dx, dz))
            st[at] = { u = danger, x = dx, z = dz, tick = st.tick }
        else
            local idle = {}
            for _, u in pool do
                if u:IsIdleState() then table.insert(idle, u) end
            end
            if idle[1] then IssueAggressiveMove(idle, Ground(dx, dz)) end
        end
        st[flag] = true
    elseif st[flag] and not danger then
        st[flag], st[at] = false, nil
        if Count(pool) > 0 then
            IssueClearCommands(pool)
            IssueMove(pool, Ground(st.gx, st.gz))
        end
    end
    return danger, threat
end

-- the strength of the enemy's land army as far as it is known (seen), and the nearest known enemy commander to (x, z)
-- that `probe` can reach
local function EnemyArmy(st, x, z, probe)
    local known = st.brain:GetUnitsAroundPoint(categories.MOBILE * categories.LAND - categories.ENGINEER, Ground(x, z), 4096, 'Enemy') or {}
    local best, bestD
    for _, c in known do
        if not Gone(c) and EntityCategoryContains(categories.COMMAND, c) then
            local cx, cz = PosOf(c)
            local d = Dist(x, z, cx, cz)
            if (not bestD or d < bestD) and Reach(probe, cx, cz, x, z, st) then best, bestD = c, d end
        end
    end
    return Strength(known), best
end

-- Waves, every level: new units gather at home; a wave leaves when it is big enough and fights its way from the
-- nearest known enemy building to the next. From Advanced on: once what is in the field is twice the enemy's known
-- army, every wave goes for its commander; bombers raid the least defended economy.
local function Waves(st, cat, poolName, groupsName, waveName, isAir)
    local L = st.L
    local pool = Collect(st, cat, poolName)
    local danger, threat = DefendHome(st, pool, poolName .. 'Defending')
    -- (from Advanced on: a threat at home worth less than a third of what is there doesn't hold a wave back)
    if danger and L.smart and Strength(threat) * 3 < Strength(pool) then danger = nil end
    -- a wave leaves
    -- (v3, the levels with `hold`: a land wave leaves only when what it has, with what is in the field, outweighs the
    -- enemy's land army as far as it has been seen: a run against M28 lost 68,000 mass of waves at a trade of one for
    -- five, walking into an army many times their size)
    local held = false
    if L.hold and not isAir and not danger and Count(pool) >= st[waveName] then
        local field = {}
        for _, g in st[groupsName] do
            for _, u in Alive(g.units) do table.insert(field, u) end
        end
        local theirs = EnemyArmy(st, st.x, st.z, nil)
        local ours = Strength(pool) + Strength(field)
        -- (the fields' levels: an enemy army unseen is not an enemy army of nothing; counted at M28's size, a hundred
        -- mass a minute, and no land wave before fifteen minutes and forty units. Waves of nine to twenty-four left
        -- against "the enemy's known 0" from six minutes and seventy tanks died at the map's middle by twelve)
        if L.fields then
            -- (M28's army by the clock: 9,400 at ten minutes, 15,700 at twelve, 20,400 at fourteen, 27,500 at
            -- sixteen, about a hundred times the minute squared; a wave of 81 units left at fifteen minutes against
            -- "the enemy's known 1,360" and met 27,000)
            -- (after fifteen minutes, by the largest enemy army ever seen, half again: M28's attacks on the base show
            -- fifty to a hundred units and hold the waves; the game's Rush AI shows thirty and is attacked. A clock
            -- (sixty times the minute squared) held 552 tanks at home against Rush for 35 minutes)
            st.seenMax = math.max(st.seenMax or 0, theirs)
            theirs = math.max(theirs, st.seenMax) * 1.5
            if st.tick < 9000 or Count(pool) < 40 then held = true end
        end
        if ours < theirs * 1.2 + 400 then held = true end
        if held and st.tick - (st.heldSaid or -9999) > 1200 then
            st.heldSaid = st.tick
            LOG(string.format("Reforged AI: army %d holds its %d units at home: %d against the enemy's known %d", st.index, Count(pool), ours, theirs))
        end
    end
    if not danger and not held and st.tick >= L.firstWave and Count(pool) >= st[waveName] then
        local group = { units = pool, id = st.nextGroup, first = Count(pool) }
        st.nextGroup = st.nextGroup + 1
        for _, u in pool do u.ReforgedGroup = group.id end
        table.insert(st[groupsName], group)
        st[poolName] = {}
        st.launches = st.launches + 1
        if not isAir then st[waveName] = math.min(L.waveMax, st[waveName] + L.waveGrow) end
    end
    -- (from Advanced on: what is in the field twice the enemy's known army: its commander)
    local killing
    if L.smart and not isAir then
        local field = {}
        for _, g in st[groupsName] do
            for _, u in Alive(g.units) do table.insert(field, u) end
        end
        local fx, fz = Center(field)
        if fx then
            local ours = Strength(field)
            local theirs, c = EnemyArmy(st, fx, fz, field[1])
            if c and ours >= 2 * theirs + 1500 then
                killing = c
                if not st.killing then
                    LOG(string.format("Reforged AI: army %d goes for the kill: %d in the field against the enemy's known %d", st.index, ours, theirs))
                end
            end
        end
        st.killing = killing and true or nil
    end
    -- the waves in the field
    local groups = {}
    for _, g in st[groupsName] do
        g.units = Alive(g.units)
        local n = Count(g.units)
        if n > 0 and n < g.first * 0.3 and n < 4 then
            -- too few left: home, to join the next wave
            for _, u in g.units do u.ReforgedGroup = nil end
            IssueClearCommands(g.units)
            IssueMove(g.units, Ground(st.gx, st.gz))
        elseif n > 0 then
            local idle = 0
            for _, u in g.units do
                if u:IsIdleState() then idle = idle + 1 end
            end
            local x, z = PosOf(g.units[1])
            local tx, tz
            if killing then
                local kx, kz = PosOf(killing)
                if (not g.tx) or Dist(kx, kz, g.tx, g.tz) > 25 or idle * 2 >= n then
                    tx, tz = Reach(g.units[1], kx, kz, x, z, st)
                end
            elseif (not g.tx) or idle * 2 >= n then
                -- (bombers of the smart levels raid the least defended economy)
                if isAir and L.smart then tx, tz = BestTarget(st, st.cats.enemyEconomy, x, z, nil, Strength(g.units), true) end
                if not tx then
                    if L.r17NavalReach and poolName == 'navalPool' then tx, tz = NavalTarget(st, x, z, g.units[1])
                    else tx, tz = NextTarget(st, x, z, (not isAir) and g.units[1] or nil) end
                end
            end
            -- (the same target again within ten seconds: left as it is. Given every step, the units stopped shooting to
            -- take the order again and again)
            if tx and g.tx and Dist(tx, tz, g.tx, g.tz) < 15 and st.tick - (g.issued or 0) < 100 then tx = nil end
            if tx then
                if not g.tx then
                    LOG(string.format("Reforged AI: army %d sends %s wave %d: %d units to %.0f, %.0f (%.0f away)", st.index,
                        isAir and "air" or "land", g.id, n, tx, tz, Dist(x, z, tx, tz)))
                end
                g.tx, g.tz, g.issued = tx, tz, st.tick
                IssueClearCommands(g.units)
                IssueAggressiveMove(g.units, Ground(tx, tz))
            end
            table.insert(groups, g)
        end
    end
    st[groupsName] = groups
end

-- Scouts: each idle one flies (or walks) a round over the enemy's side: an enemy start and three mass points nearer
-- the enemy than us, in turn, then home. What they see stays known (the game's own fog: buildings once seen).
local function EnemyPoints(st)
    if not st.enemyPoints then
        local pts = {}
        for _, s in Spots.mass do
            local home = Dist(s.x, s.z, st.x, st.z)
            for _, e in st.enemies do
                if Dist(s.x, s.z, e.x, e.z) < home then table.insert(pts, s) break end
            end
        end
        st.enemyPoints = pts
    end
    return st.enemyPoints
end

-- (round 3, plan step 2: the pickets' posts: eight on a ring of 75 round the hold point, then our outlying
-- extractors (over 150 from home, the farthest first, 40 apart), then three points 200 out towards each enemy; each
-- scout, in id order, to its post, again when it is idle away from it)
function Pickets(st)
    -- (round 20, r20Scout: the scouts in waves, scoutwaves.lua)
    if st.L.r20Scout and import('/moho64ui/reforged/scoutwaves.lua').Step(st) then return end   -- (nil before 8:00: the posts below)
    local hx, hz = st.rx or st.x, st.rz or st.z
    if st.cmd and st.cmd.hx then hx, hz = st.cmd.hx, st.cmd.hz end
    local posts = {}
    for k = 0, 7 do
        local a = k * math.pi / 4
        table.insert(posts, { hx + math.cos(a) * 75, hz + math.sin(a) * 75 })
    end
    local far = {}
    for _, m in st.mexes do
        if not Gone(m) then
            local x, z = PosOf(m)
            local d = Dist(x, z, st.x, st.z)
            if d > 150 then table.insert(far, { x = x, z = z, d = d }) end
        end
    end
    table.sort(far, function(a, b)
        if a.d ~= b.d then return a.d > b.d end
        return a.x < b.x
    end)
    for _, f in far do
        local ok = true
        for _, p in posts do
            if Dist(p[1], p[2], f.x, f.z) < 40 then ok = false break end
        end
        if ok then table.insert(posts, { f.x, f.z }) end
    end
    for _, e in st.enemies do
        local dx, dz = e.x - hx, e.z - hz
        local d = math.max(1, math.sqrt(dx * dx + dz * dz))
        for _, side in { -0.5, 0, 0.5 } do
            local px, pz = hx + (dx / d) * 200 - (dz / d) * 200 * side, hz + (dz / d) * 200 + (dx / d) * 200 * side
            table.insert(posts, { math.max(8, math.min(st.mapW - 8, px)), math.max(8, math.min(st.mapH - 8, pz)) })
        end
    end
    local scouts = {}
    for _, u in (st.brain:GetListOfUnits(st.cats.landScout, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() == 1 and not u.R15MScout then table.insert(scouts, u) end   -- (round 15 M: not the 2:00 scout)
    end
    table.sort(scouts, function(a, b) return (tonumber(a:GetEntityId()) or 0) < (tonumber(b:GetEntityId()) or 0) end)
    -- (bp12: 8 pickets, 12 from 11:00; the other scouts go with the army, as M28's do)
    if st.L.bpMix then
        local n = st.tick >= 6600 and 12 or 8
        local kept = {}
        for i, u in scouts do
            if i <= n then
                u.ReforgedArmyScout = nil
                table.insert(kept, u)
            else
                u.ReforgedArmyScout = true
            end
        end
        scouts = kept
    end
    for i, u in scouts do
        local p = posts[math.mod(i - 1, table.getn(posts)) + 1]
        local x, z = PosOf(u)
        if Dist(x, z, p[1], p[2]) > 15 and (u:IsIdleState() or (u.ReforgedPost and Dist(u.ReforgedPost[1], u.ReforgedPost[2], p[1], p[2]) > 30)) then
            u.ReforgedPost = p
            IssueClearCommands({ u })
            IssueMove({ u }, Ground(p[1], p[2]))
        end
    end
end

local function Scouts(st)
    EnemyPoints(st)
    if not st.enemyPoints then
        local pts = {}
        for _, s in Spots.mass do
            local home = Dist(s.x, s.z, st.x, st.z)
            for _, e in st.enemies do
                if Dist(s.x, s.z, e.x, e.z) < home then table.insert(pts, s) break end
            end
        end
        st.enemyPoints = pts
    end
    local pts = st.enemyPoints
    -- (the strike's levels, by request: the bombers follow the scouts, and both keep away from the enemy's main
    -- base. The air scouts' round is the outer points of the enemy's side, those 130 and more from its start, four
    -- in turn and home, and never its start; what they fly over, the bombers behind them bomb)
    if st.L.strike and not st.outerPoints then
        local outer = {}
        for _, s in pts do
            local ok = true
            for _, e in st.enemies do
                if Dist(s.x, s.z, e.x, e.z) < 130 then ok = false break end
            end
            if ok then table.insert(outer, s) end
        end
        st.outerPoints = outer
    end
    local eyes = st.L.scoredJobs and st.L.v3eyes ~= false
    if eyes then Pickets(st) end
    for _, cat in (eyes and { st.cats.airScout } or { st.cats.airScout, st.cats.landScout }) do
        for _, u in (st.brain:GetListOfUnits(cat, false) or {}) do
            -- (round 3, step 2: the core's air scouts over their groups' last places in turn, then home)
            local groups = eyes and st.cmd and st.cmd.groups
            if groups and groups[1] and not Gone(u) and u:GetFractionComplete() == 1 and u:IsIdleState() then
                st.scoutRound = (st.scoutRound or 0) + 1
                IssueClearCommands({ u })
                for k = 0, 2 do
                    local g = groups[math.mod(st.scoutRound + k, Count(groups)) + 1]
                    if g then IssueMove({ u }, Ground(g.x, g.z)) end
                end
                IssueMove({ u }, Ground(st.x, st.z))
            elseif not Gone(u) and u:GetFractionComplete() == 1 and u:IsIdleState() then
                st.scoutRound = (st.scoutRound or 0) + 1
                local n = st.scoutRound
                IssueClearCommands({ u })
                local outer = st.L.strike and cat == st.cats.airScout and st.outerPoints
                if outer and outer[1] then
                    for k = 0, 3 do
                        local s = outer[math.mod(n * 4 + k * 5, Count(outer)) + 1]
                        if s then IssueMove({ u }, Ground(s.x, s.z)) end
                    end
                else
                    local e = st.enemies[math.mod(n, math.max(1, Count(st.enemies))) + 1]
                    if e then IssueMove({ u }, Ground(e.x, e.z)) end
                    for k = 0, 2 do
                        local s = pts[math.mod(n * 3 + k * 7, math.max(1, Count(pts))) + 1]
                        if s then IssueMove({ u }, Ground(s.x, s.z)) end
                    end
                end
                IssueMove({ u }, Ground(st.gx, st.gz))
            end
        end
    end
end

local function Fighters(st)
    if st.L.r19Fighters then return R19Wing(st) end   -- (round 19: one wing, onto what flies over our ground)
    -- fighters fly a round over the base, each given it once
    local r = 55
    for _, u in (st.brain:GetListOfUnits(st.cats.fightAir, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() == 1 and not u.ReforgedPatrol then
            u.ReforgedPatrol = true
            IssueClearCommands({ u })
            IssuePatrol({ u }, Ground(st.x + r, st.z + r))
            IssuePatrol({ u }, Ground(st.x - r, st.z + r))
            IssuePatrol({ u }, Ground(st.x - r, st.z - r))
            IssuePatrol({ u }, Ground(st.x + r, st.z - r))
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- The push (v3, the levels with `push`): from four minutes the commander leads every land unit at the enemy's
-- engineers and extractors, the nearest first and never into a defence stronger than the group, on to its base;
-- it comes home at half health to be repaired and goes again once whole. The strongest AIs live on a swarm of
-- engineers reclaiming in the open, guarded by a handful of tanks at four minutes: the commander at that minute is
-- the strongest thing on the map. The economy runs on behind it.

local function Push(st)
    local L = st.L
    local acu = st.acu
    local push = st.push or { active = false, restAt = 0 }
    st.push = push
    if not acu or Gone(acu) then push.active = false return end
    local hp = acu:GetHealth() / math.max(1, acu:GetMaxHealth())
    local ax, az = PosOf(acu)
    local army = {}
    for _, u in (st.brain:GetListOfUnits(st.cats.landArmy, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() == 1 then table.insert(army, u) end
    end
    -- the push ends: the commander hurt, or nothing left to lead
    if push.active and (hp < (L.pushRetreatAt or 0.5) or (Count(army) < 3 and Dist(ax, az, st.x, st.z) > 60)) then
        push.active, push.restAt = false, st.tick
        LOG(string.format("Reforged AI: army %d: the push comes home at %d:%02d (the commander at %d%%, %d units)", st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), math.floor(hp * 100), Count(army)))
        IssueClearCommands({ acu })
        IssueMove({ acu }, Ground(st.x, st.z))
        if army[1] then
            IssueClearCommands(army)
            IssueMove(army, Ground(st.gx, st.gz))
        end
        for _, u in army do u.ReforgedGroup = nil end
        return
    end
    -- the push begins: the commander whole, enough tanks, and rested
    if not push.active then
        if st.tick >= (L.pushAt or 2400) and hp > 0.85 and Count(army) >= (L.pushWith or 6) and st.tick - push.restAt > 600 and st.enemies[1] then
            push.active, push.since, push.tx = true, st.tick, nil
            LOG(string.format("Reforged AI: army %d: the push begins at %d:%02d with %d units", st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), Count(army)))
        else
            return
        end
    end
    -- the target: the enemy's engineers and economy nearest the commander that the group outweighs, else its
    -- fighting units, else its start
    for _, u in army do u.ReforgedGroup = 'push' end
    local ours = Strength(army) + 2500
    local tx, tz = BestTarget(st, st.cats.enemyEconomy, ax, az, acu, ours * (L.attackRatio or 1.3))
    if not tx then tx, tz = BestTarget(st, st.cats.enemyBuilding, ax, az, acu, ours * (L.attackRatio or 1.3)) end
    if not tx then tx, tz = NextTarget(st, ax, az, acu) end
    if not tx then return end
    -- (given again when the target moves, or every ten seconds; the units gather on the commander first)
    if (not push.tx) or Dist(tx, tz, push.tx, push.tz) > 12 or st.tick - (push.issued or 0) > 100 then
        if (not push.tx) or Dist(tx, tz, push.tx, push.tz) > 12 then
            LOG(string.format("Reforged AI: army %d: the push goes for %.0f, %.0f (%.0f away) with %d units, the commander at %d%%; killed %.0f so far", st.index,
                tx, tz, Dist(ax, az, tx, tz), Count(army), math.floor(hp * 100), st.brain:GetArmyStat('Enemies_MassValue_Destroyed', 0).Value or 0))
        end
        push.tx, push.tz, push.issued = tx, tz, st.tick
        IssueClearCommands({ acu })
        IssueAggressiveMove({ acu }, Ground(tx, tz))
        local far, near = {}, {}
        for _, u in army do
            local ux, uz = PosOf(u)
            if Dist(ux, uz, ax, az) > 45 then table.insert(far, u) else table.insert(near, u) end
        end
        if near[1] then
            IssueClearCommands(near)
            IssueAggressiveMove(near, Ground(tx, tz))
        end
        if far[1] then
            IssueClearCommands(far)
            IssueAggressiveMove(far, Ground(ax, az))
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Raiders (v3, the levels with `raid`): small fast groups that hunt the enemy's engineers and extractors across its
-- side of the map, go round anything that outweighs them, and patrol the enemy side's mass points when nothing is
-- known. The strongest AIs live on a hundred engineers reclaiming in the open; every one killed is its income.

-- [r17-2a] (r17Raid) a group's pick (BestTarget's unit, a mass point to patrol, or nothing found) is held for `steps` of
-- the army's steps while the group stays whole (`hurt`: its strength over that share of what it was at the pick), its
-- unit stands and it has not got there; then, or at once otherwise, it picks again. At most `perStep` groups with a
-- target pick again in one step; the others hold theirs a step more: the groups picked together and fell due together,
-- 14 BestTarget scans of the whole map in one step (the 1v1 timing run ta4-1v1, 30-35 min: 31 beats over 100 ms, the
-- AI's thread 92-109 ms in them)
R17Raid = { steps = 4, hurt = 0.97, perStep = 3 }

local function Raiders(st)
    local L = st.L
    local raids = st.raids or {}
    st.raids = raids
    -- the pool's newest units form a group when enough stand there, up to the groups the income carries
    local pool = Alive(st.pool or {})
    local size = L.raidSize or 5
    local groups = 1 + math.floor(st.massIn / (L.raidPerMass or 40))
    if st.tick >= (L.raidAt or 2100) and Count(raids) < groups and Count(pool) >= size then
        local taken = {}
        local kept = {}
        for _, u in pool do
            if Count(taken) < size and EntityCategoryContains(st.cats.tank, u) then
                u.ReforgedGroup = 'raid'
                table.insert(taken, u)
            else
                table.insert(kept, u)
            end
        end
        if Count(taken) >= size then
            st.pool = kept
            table.insert(raids, { units = taken, id = st.nextGroup, visited = {} })
            st.nextGroup = st.nextGroup + 1
            LOG(string.format("Reforged AI: army %d sends raiders (%d) at %d:%02d", st.index, Count(taken), math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
        end
    end
    local alive = {}
    for _, g in raids do
        g.units = Alive(g.units)
        local n = Count(g.units)
        if n < 2 then
            for _, u in g.units do u.ReforgedGroup = nil end
            if g.units[1] then
                IssueClearCommands(g.units)
                IssueMove(g.units, Ground(st.gx, st.gz))
            end
        else
            table.insert(alive, g)
            local x, z = Center(g.units)
            local ours = Strength(g.units)
            -- threatened: what fights near the group outweighs it: away, towards home
            local near = EnemyNear(st, x, z, 40, false)
            -- [r17-2a] (r17Raid: the pick held since the last one, while it holds; see R17Raid)
            local p = L.r17Raid and g.pick
            local held = false
            if p and near <= ours * (L.raidFlee or 1.2) and st.tick - p.tick < R17Raid.steps * L.step and ours >= p.ours * R17Raid.hurt then
                if p.kind == 'none' then held = true
                elseif g.tx and Dist(x, z, g.tx, g.tz) >= 20 then held = (p.kind == 'point') or not Gone(p.u) end
            end
            -- (the step's budget of picks: a group with an order and not threatened waits a step past it)
            if L.r17Raid then
                if st.r17RaidTick ~= st.tick then st.r17RaidTick, st.r17RaidN = st.tick, 0 end
                if not held and p and g.tx and near <= ours * (L.raidFlee or 1.2) and st.r17RaidN >= R17Raid.perStep then
                    held = true
                    st.r17RaidLate = (st.r17RaidLate or 0) + 1
                end
            end
            if near > ours * (L.raidFlee or 1.2) then
                g.pick = nil
                if (not g.fled) or st.tick - g.fled > 50 then
                    g.fled, g.tx = st.tick, nil
                    local d = math.max(1, Dist(x, z, st.x, st.z))
                    local fx, fz = x + (st.x - x) / d * 70, z + (st.z - z) / d * 70
                    IssueClearCommands(g.units)
                    IssueMove(g.units, Ground(fx, fz))
                end
            elseif held then
                -- (the same order stands, renewed after 150 ticks as before)
                if p.kind ~= 'none' and g.tx and st.tick - (g.issued or 0) > 150 then
                    g.issued = st.tick
                    IssueClearCommands(g.units)
                    IssueAggressiveMove(g.units, Ground(g.tx, g.tz))
                end
            else
                local tx, tz, _, tu = BestTarget(st, st.cats.enemyEconomy, x, z, g.units[1], ours, false)
                local pickKind = tx and 'unit' or 'none'
                if not tx then
                    -- nothing known: the enemy side's mass points in turn, those not seen lately first
                    local pts = EnemyPoints(st)
                    -- [r17-perf] (round 17: the points nearest first (equals in the list's order) and Reach asked until one
                    -- answers: the point it was before (the nearest one Reach answers, the first of equals), without the
                    -- searches of the nearer ones a later point beat and of the chosen one twice; the same answers)
                    local cand, k = {}, 0
                    for i, s in pts do
                        k = k + 1
                        local last = g.visited[i] or -9999
                        if st.tick - last > 1800 then table.insert(cand, { i = i, d = Dist(x, z, s.x, s.z), k = k }) end
                    end
                    table.sort(cand, function(a, b)
                        if a.d ~= b.d then return a.d < b.d end
                        return a.k < b.k
                    end)
                    local best
                    for _, c in cand do
                        local rx, rz = Reach(g.units[1], pts[c.i].x, pts[c.i].z, x, z, st)
                        if rx then best, tx, tz = c.i, rx, rz break end
                    end
                    if best then
                        -- [r17-2a] (r17Raid: a point got to is no pick to hold; the next is looked for next step)
                        pickKind = 'point'
                        if tx and Dist(x, z, tx, tz) < 20 then g.visited[best] = st.tick tx = nil pickKind = nil end
                        g.point = best
                    end
                end
                if tx and ((not g.tx) or Dist(tx, tz, g.tx, g.tz) > 10 or st.tick - (g.issued or 0) > 150) then
                    g.tx, g.tz, g.issued = tx, tz, st.tick
                    IssueClearCommands(g.units)
                    IssueAggressiveMove(g.units, Ground(tx, tz))
                elseif g.point and g.tx and Dist(x, z, g.tx, g.tz) < 20 then
                    g.visited[g.point] = st.tick
                    g.tx = nil
                end
                if L.r17Raid then
                    g.pick = pickKind and { tick = st.tick, ours = ours, kind = pickKind, u = tu } or nil
                    st.r17RaidPicks = (st.r17RaidPicks or 0) + 1
                    st.r17RaidN = (st.r17RaidN or 0) + 1
                end
            end
            if L.r17Raid and held then st.r17RaidHeld = (st.r17RaidHeld or 0) + 1 end
        end
    end
    st.raids = alive
end

-- ---------------------------------------------------------------------------------------------------------------
-- The hunt (the plan, the levels with `hunt`): once three factories stand, the commander goes
-- forward and targets the enemy's engineers, to stop its reclaim, and its mass generators, without
-- long chases. Once three land factories stand, the commander and an escort of up to eight tanks go for the
-- enemy's engineers and extractors known within reach of our start and no deeper than half way to the enemy, the
-- engineers first and shot one by one; with nothing known the commander works the richest field on the far edge of
-- our side, where the enemy's engineers come to reclaim. It comes home hurt, when more than it can fight stands
-- close, or when home is attacked, rests a minute under repair and goes again.

local function Hunt(st)
    local L = st.L
    local acu = st.acu
    local hunt = st.hunt or { active = false, restAt = -9999, escort = {} }
    st.hunt = hunt
    if not acu or Gone(acu) then hunt.active = false return end
    local hp = acu:GetHealth() / math.max(1, acu:GetMaxHealth())
    local ax, az = PosOf(acu)
    local reach = L.huntReach or 220
    hunt.escort = Alive(hunt.escort)
    local escortStrength = Strength(hunt.escort)
    local homeThreat = Strength(st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(st.x, st.z), 130, 'Enemy') or {})
    local function Home(why)
        hunt.active, hunt.restAt, hunt.tx, hunt.post = false, st.tick, nil, nil
        LOG(string.format("Reforged AI: army %d: the hunt comes home at %d:%02d (%s; the commander at %d%%, %d escorts; killed %.0f so far)", st.index,
            math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), why, math.floor(hp * 100), Count(hunt.escort), st.brain:GetArmyStat('Enemies_MassValue_Destroyed', 0).Value or 0))
        Release(st, acu)
        acu.ReforgedJob = nil
        IssueClearCommands({ acu })
        IssueMove({ acu }, Ground(st.x, st.z))
        if hunt.escort[1] then
            IssueClearCommands(hunt.escort)
            IssueMove(hunt.escort, Ground(st.gx, st.gz))
            for _, u in hunt.escort do u.ReforgedGroup = nil end
        end
        hunt.escort = {}
    end
    -- (the enemy's land army as far as it is known, anywhere: once it outweighs 3,000 the hunt is over for good; a
    -- commander that went 183 out at six minutes with five tanks came home at 64% and died at the base's edge to a
    -- fifty-tank army that followed it)
    local theirArmy = EnemyArmy(st, st.x, st.z, nil)
    if hunt.active then
        -- what ends it: the commander hurt, more than it can fight within sixty, an army within 220 that outweighs the
        -- escort twice over, or home under attack
        -- (the group's worth counts the commander at 2,500: it came home from 1,500 of the enemy within 220 with
        -- six tanks, a fight it would have won under its own gun)
        local near = Strength(st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(ax, az), 60, 'Enemy') or {})
        local around = Strength(st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(ax, az), 220, 'Enemy') or {})
        local group = 2500 + escortStrength
        if hp < 0.75 then return Home("hurt") end
        if near > group * 0.5 then return Home(string.format("%.0f of the enemy close", near)) end
        if around > group * 0.8 then return Home(string.format("%.0f of the enemy within 220", around)) end
        if homeThreat > 2500 then return Home("home attacked") end
    else
        -- (with six tanks at least to go with it: alone it met M28's first sweep and came home at 62% having killed
        -- one engineer. The hunt is the army's work on our side now: the pool sent out alone to a raid met the main
        -- force behind it and died, and the commander is the one unit M28's twenty tanks cannot trade with)
        local tanksHome = 0
        for _, u in st.pool do
            if not Gone(u) and EntityCategoryContains(st.cats.tank, u) then tanksHome = tanksHome + 1 end
        end
        if theirArmy > 3000 + tanksHome * 120 then
            if not hunt.overSaid or st.tick - hunt.overSaid > 3000 then
                hunt.overSaid = st.tick
                LOG(string.format("Reforged AI: army %d: no hunt, the enemy's known army is %.0f against %d tanks at home", st.index, theirArmy, tanksHome))
            end
            return
        end
        -- (fifteen tanks at home at least: with six to eight the group met M28's thirty and lost them, 3,000 mass of
        -- army by eleven minutes)
        -- (and only to seven minutes: M28's army is forty tanks at six and seventy at eight; a hunt that began at 8:29
        -- with twenty tanks came home at 73% and M28 followed it in and killed the commander at 9:42)
        -- (eight tanks in minutes four to seven, when M28's army is ten to twenty in raiding groups and its engineers
        -- walk alone: a hunt at 7:10 with six killed 815 of them in seven seconds)
        if not (st.tick >= (L.huntAt or 2400) and st.tick < (L.huntUntil or 4200) and st.landFactories >= 3 and hp > 0.85 and st.tick - hunt.restAt > 600 and st.enemies[1] and homeThreat < 1000 and tanksHome >= 8) then return end
        hunt.active, hunt.since, hunt.tx, hunt.post, hunt.issued = true, st.tick, nil, nil, 0
        Release(st, acu)
        acu.ReforgedJob = nil
        LOG(string.format("Reforged AI: army %d: the hunt begins at %d:%02d", st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
    end
    -- the escort fills from the pool: every tank there (the rest of the pool, artillery and anti-air, stays home)
    if st.pool[1] then
        local rest = {}
        for _, u in st.pool do
            if not Gone(u) and EntityCategoryContains(st.cats.tank, u) then
                u.ReforgedGroup = 'hunt'
                table.insert(hunt.escort, u)
            else
                table.insert(rest, u)
            end
        end
        st.pool = rest
        escortStrength = Strength(hunt.escort)
    end
    -- the first target: a raid on our extractors, the enemy's fighting units within 150 of one of ours on our side,
    -- when the commander (worth 2,500 in a fight) and its escort outweigh what stands within 120 of it half again
    local best, bestScore, bestEng, bestRaid
    for _, m in st.mexes do
        if not Gone(m) then
            local mx, mz = PosOf(m)
            local raid = st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(mx, mz), 60, 'Enemy') or {}
            if raid[1] then
                local sweep = Strength(st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(mx, mz), 120, 'Enemy') or {})
                if sweep * 1.5 < 2500 + escortStrength then
                    local d = Dist(ax, az, mx, mz)
                    local score = 3 / (d + 20)
                    if not bestScore or score > bestScore then best, bestScore, bestEng, bestRaid = raid[1], score, false, true end
                end
            end
        end
    end
    -- then the enemy's engineers and economy known within reach of our start and on our side, not under more guns
    -- than the group can take; the nearest best
    local found = st.brain:GetUnitsAroundPoint(st.cats.enemyEconomy, Ground(st.x, st.z), reach, 'Enemy') or {}
    for _, u in found do
        if not Gone(u) then
            local ux, uz = PosOf(u)
            local home = Dist(ux, uz, st.x, st.z)
            local theirs
            for _, e in st.enemies do
                local d = Dist(ux, uz, e.x, e.z)
                if not theirs or d < theirs then theirs = d end
            end
            -- (on our side of the map only: what comes over to reclaim and to take our points)
            if theirs and home < theirs * 0.85 then
                local isEng = EntityCategoryContains(categories.ENGINEER, u)
                local def = EnemyNear(st, ux, uz, 40)
                if def * 1.5 < 1500 + escortStrength then
                    local d = Dist(ax, az, ux, uz)
                    local score = (isEng and 2 or 1) / (d + 20)
                    if not bestScore or score > bestScore then best, bestScore, bestEng, bestRaid = u, score, isEng, false end
                end
            end
        end
    end
    if best then
        local tx, tz = PosOf(best)
        local d = Dist(ax, az, tx, tz)
        -- (an engineer within forty: shot by name; else a fighting walk to its place. Given again when the target has
        -- moved, or every ten seconds)
        if hunt.target ~= best or Dist(tx, tz, hunt.tx or -999, hunt.tz or -999) > 10 or st.tick - hunt.issued > 100 then
            if hunt.target ~= best then
                LOG(string.format("Reforged AI: army %d: the hunt goes for %s at %.0f, %.0f (%.0f away; %d escorts)", st.index,
                    bestRaid and "a raid on our extractors" or (bestEng and "an engineer" or tostring(best:GetUnitId())), tx, tz, d, Count(hunt.escort)))
            end
            hunt.target, hunt.tx, hunt.tz, hunt.issued, hunt.post = best, tx, tz, st.tick, nil
            Release(st, acu)
            acu.ReforgedJob = nil
            IssueClearCommands({ acu })
            if bestEng and d < 40 then IssueAttack({ acu }, best) else IssueAggressiveMove({ acu }, Ground(tx, tz)) end
            if hunt.escort[1] then
                IssueClearCommands(hunt.escort)
                IssueAggressiveMove(hunt.escort, Ground(tx, tz))
            end
        end
        return
    end
    hunt.target = nil
    -- nothing known: the post, the field cell nearest our most exposed extractor (the one farthest from home within
    -- reach), where the raids come first; the commander reclaims there with the army about it
    if not hunt.post or st.tick - (hunt.postTick or 0) > 1200 then
        local far, farD
        for _, m in st.mexes do
            if not Gone(m) then
                local mx, mz = PosOf(m)
                local dh = Dist(mx, mz, st.x, st.z)
                if dh < reach and (not farD or dh > farD) then far, farD = m, dh end
            end
        end
        local bestKey, bestScore
        if far then
            local fx, fz = PosOf(far)
            for key, c in Fields.cells do
                local d = Dist(c.x, c.z, fx, fz)
                if d < 80 and c.mass >= 60 and OurSide(st, c.x, c.z, 40) then
                    local score = c.mass / (d + 20)
                    if not bestScore or score > bestScore then bestKey, bestScore = key, score end
                end
            end
        end
        if not bestKey then
            for key, c in Fields.cells do
                local dh = Dist(c.x, c.z, st.x, st.z)
                if dh > 60 and dh < reach and c.mass >= 150 and OurSide(st, c.x, c.z, 60) then
                    local score = c.mass * (dh / reach)
                    if not bestScore or score > bestScore then bestKey, bestScore = key, score end
                end
            end
        end
        hunt.post, hunt.postTick = bestKey, st.tick
    end
    local post = hunt.post and Fields.cells[hunt.post]
    if not post then
        -- (no field either: the commander stands at the gather point)
        if Dist(ax, az, st.gx, st.gz) > 15 and st.tick - hunt.issued > 100 then
            hunt.issued = st.tick
            IssueClearCommands({ acu })
            IssueMove({ acu }, Ground(st.gx, st.gz))
        end
        return
    end
    if acu:IsIdleState() or (acu.ReforgedJob and acu.ReforgedJob.kind == 'reclaim' and st.tick - acu.ReforgedJob.tick > 1200) then
        Release(st, acu)
        acu.ReforgedJob = nil
        if Dist(ax, az, post.x, post.z) > 30 then
            if st.tick - hunt.issued > 100 then
                hunt.issued = st.tick
                IssueClearCommands({ acu })
                IssueAggressiveMove({ acu }, Ground(post.x, post.z))
                if hunt.escort[1] then
                    IssueClearCommands(hunt.escort)
                    IssueAggressiveMove(hunt.escort, Ground(post.x, post.z))
                end
            end
        else
            local fresh = Cell(hunt.post)
            if not fresh or fresh.mass < 40 or not WorkCell(st, acu, fresh) then hunt.post = nil end
        end
    end
    -- (the escort stands with the commander)
    if hunt.escort[1] and st.tick - (hunt.escortIssued or 0) > 200 then
        hunt.escortIssued = st.tick
        local idle = {}
        for _, u in hunt.escort do
            if u:IsIdleState() then
                local ux, uz = PosOf(u)
                if Dist(ux, uz, ax, az) > 25 then table.insert(idle, u) end
            end
        end
        if idle[1] then IssueAggressiveMove(idle, Ground(ax, az)) end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- The strike (the plan, the levels with `strike`): bombers or other units sent to the large pieces of
-- reclaim on the enemy's side that it would reclaim first. Bombers in groups of three patrol over the richest
-- field of reclaim on the enemy's side nearest its start, where its engineers must come, and bomb what they find;
-- a field going down between two counts is being worked and counts double. A field that grows guns, or is bare, is
-- left for the next.

local function StrikeField(st, strike, x, z)
    local list = {}
    for key, c in Fields.cells do
        if c.mass >= 100 and not OurSide(st, c.x, c.z, 0) and (not strike.bad[key] or strike.bad[key] < st.tick) then
            local theirs
            for _, e in st.enemies do
                local d = Dist(c.x, c.z, e.x, e.z)
                if not theirs or d < theirs then theirs = d end
            end
            -- (never within 130 of its start: the main base's guns)
            if theirs and theirs >= 130 then table.insert(list, { key = key, score = c.mass / (theirs + 60) }) end
        end
    end
    if not list[1] then return nil end
    table.sort(list, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.key < b.key
    end)
    -- (the best eight counted again, and ranked by what they hold now; one being worked counts double)
    local fresh = {}
    for i = 1, math.min(8, Count(list)) do
        local c = Cell(list[i].key)
        if c and c.mass >= 100 then
            local theirs
            for _, e in st.enemies do
                local d = Dist(c.x, c.z, e.x, e.z)
                if not theirs or d < theirs then theirs = d end
            end
            local score = c.mass / ((theirs or 1) + 60)
            if c.prev and c.prev > c.mass + 20 then score = score * 2 end
            -- (not into guns: the anti-air known within forty)
            if EnemyNear(st, c.x, c.z, 40, true) > 300 then
                strike.bad[list[i].key] = st.tick + 2400
            else
                table.insert(fresh, { key = list[i].key, c = c, score = score })
            end
        end
    end
    if not fresh[1] then return nil end
    table.sort(fresh, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.key < b.key
    end)
    return fresh[1].key, fresh[1].c
end

local function Strike(st)
    local L = st.L
    local strike = st.strike or { groups = {}, bad = {} }
    st.strike = strike
    local pool = Collect(st, st.cats.strikeAir, 'airPool')
    if (L.strikeSize or 3) > 0 and Count(pool) >= (L.strikeSize or 3) then   -- (strikeSize 0: no bombers, no groups)
        local g = { units = pool, id = st.nextGroup }
        st.nextGroup = st.nextGroup + 1
        for _, u in pool do u.ReforgedGroup = g.id end
        table.insert(strike.groups, g)
        st.airPool = {}
        st.launches = st.launches + 1
    end
    -- the scouts in the air, each with the groups that follow it
    local scouts = {}
    for _, u in (st.brain:GetListOfUnits(st.cats.airScout, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() == 1 then table.insert(scouts, { u = u, id = tostring(u:GetEntityId()), n = 0 }) end
    end
    table.sort(scouts, function(a, b) return a.id < b.id end)
    for _, g in strike.groups do
        if g.scout and not Gone(g.scout) then
            for _, s in scouts do
                if s.u == g.scout then s.n = s.n + 1 end
            end
        else
            g.scout = nil
        end
    end
    local function NearAStart(x, z, r)
        for _, e in st.enemies do
            if Dist(x, z, e.x, e.z) < r then return e end
        end
        return nil
    end
    local kept = {}
    for _, g in strike.groups do
        g.units = Alive(g.units)
        if not g.units[1] then
            LOG(string.format("Reforged AI: army %d: strike %d is lost at %d:%02d", st.index, g.id, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
        else
            local x, z = PosOf(g.units[1])
            -- (guns under them: away towards home for half a minute, and the place is marked)
            if EnemyNear(st, x, z, 40, true) > 300 and (not g.flee or st.tick - g.flee > 300) then
                g.flee, g.tx, g.cell = st.tick, nil, nil
                local key = FieldKey(math.floor(x / kCell), math.floor(z / kCell))
                strike.bad[key] = st.tick + 2400
                IssueClearCommands(g.units)
                IssueMove(g.units, Ground(st.gx, st.gz))
                LOG(string.format("Reforged AI: army %d: strike %d flies off from the guns at %.0f, %.0f", st.index, g.id, x, z))
            end
            if g.flee and st.tick - g.flee < 300 then
                table.insert(kept, g)
            else
                g.flee = nil
                -- a scout to follow: the one with the fewest followers
                if not g.scout and scouts[1] then
                    local best
                    for _, s in scouts do
                        if not best or s.n < best.n then best = s end
                    end
                    best.n = best.n + 1
                    g.scout, g.cell = best.u, nil
                    LOG(string.format("Reforged AI: army %d: strike %d (%d bombers) follows scout %s", st.index, g.id, Count(g.units), best.id))
                end
                if g.scout then
                    local sx, sz = PosOf(g.scout)
                    local base = NearAStart(sx, sz, 150)
                    if base then
                        -- (the scout is over the main base: the bombers wait 170 out from it on our side of it)
                        local d = math.max(1, Dist(base.x, base.z, st.x, st.z))
                        local wx, wz = base.x + (st.x - base.x) / d * 170, base.z + (st.z - base.z) / d * 170
                        if (not g.tx) or Dist(wx, wz, g.tx, g.tz) > 10 or st.tick - (g.issued or 0) > 200 then
                            g.tx, g.tz, g.issued = wx, wz, st.tick
                            IssueClearCommands(g.units)
                            IssueMove(g.units, Ground(wx, wz))
                        end
                    elseif (not g.tx) or Dist(sx, sz, g.tx, g.tz) > 30 or st.tick - (g.issued or 0) > 100 then
                        -- (a fighting flight to where the scout is, given again as it moves on)
                        g.tx, g.tz, g.issued = sx, sz, st.tick
                        IssueClearCommands(g.units)
                        IssueAggressiveMove(g.units, Ground(sx, sz))
                    end
                else
                    -- no scout in the air: the richest field of the enemy's side, patrolled
                    local again = (not g.cell) or st.tick - (g.issued or 0) > 1500
                    if g.cell and not again then
                        local c = Fields.cells[g.cell]
                        if not c then
                            again = true
                        elseif st.tick - c.tick > 300 then
                            c = Cell(g.cell)
                            if not c or c.mass < 60 then again = true end
                        end
                    end
                    if again then
                        local key, c = StrikeField(st, strike, x, z)
                        if key then
                            if g.cell ~= key then
                                LOG(string.format("Reforged AI: army %d sends strike %d (%d bombers) over the field at %.0f, %.0f holding %.0f mass (%.0f away)", st.index, g.id, Count(g.units), c.x, c.z, c.mass, Dist(x, z, c.x, c.z)))
                            end
                            g.cell, g.issued, g.tx = key, st.tick, nil
                            IssueClearCommands(g.units)
                            IssuePatrol(g.units, Ground(c.x - 12, c.z - 12))
                            IssuePatrol(g.units, Ground(c.x + 12, c.z + 12))
                        elseif (not g.tx) or st.tick - (g.issued or 0) > 600 then
                            -- (no field either: home, until a scout flies)
                            g.cell, g.issued, g.tx, g.tz = nil, st.tick, st.gx, st.gz
                            IssueClearCommands(g.units)
                            IssueMove(g.units, Ground(st.gx, st.gz))
                        end
                    end
                end
                table.insert(kept, g)
            end
        end
    end
    strike.groups = kept
end

-- (bp19) the navy: our ships against theirs remembered within 260 of home, nearest home first, where what of theirs
-- can hit a submarine near it (subs, destroyers, torpedo boats and bombers, depth charges) weighs under our navy;
-- else home on the water by the naval factory. Orders anew when the target changes or every 10 s
local function Navy(st)
    if not st.L.bpNavy or not st.cmd or not st.cmd.T then return end
    local T = st.cmd.T
    local tick = st.tick
    local units = {}
    for _, u in (st.brain:GetListOfUnits(st.cats.navy, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() == 1 then table.insert(units, u) end
    end
    st.navyCount = table.getn(units)
    -- (the naval factories lost: where, how far built, and what of theirs the threat map holds within 60)
    do
        local now, list = {}, {}
        for _, f in st.factories do
            if not Gone(f) and EntityCategoryContains(categories.NAVAL, f) then
                local fx, fz = PosOf(f)
                now[f:GetEntityId()] = { x = fx, z = fz, frac = f:GetFractionComplete() }
            end
        end
        for id, old in (st.navalSeen or {}) do
            if not now[id] then
                local near = {}
                for _, mid in T.order do
                    local m = T.mem[mid]
                    if Dist(m.x, m.z, old.x, old.z) < 60 and tick - m.tick <= 100 then
                        local ok, uid = pcall(function() return m.unit:GetUnitId() end)
                        if not ok or type(uid) ~= 'string' then uid = '?' end
                        near[uid] = (near[uid] or 0) + 1
                    end
                end
                local parts = {}
                for k, n in near do table.insert(parts, k .. ' ' .. n) end
                table.sort(parts)
                table.insert(list, string.format("at %.0f, %.0f, %.0f%% built, theirs near: %s", old.x, old.z, old.frac * 100, table.concat(parts, ', ')))
            end
        end
        table.sort(list)
        for _, l in list do
            LOG(string.format("Reforged AI: army %d at %d:%02d lost a naval factory %s", st.index, math.floor(tick / 600), math.mod(math.floor(tick / 10), 60), l))
        end
        st.navalSeen = now
    end
    if not units[1] then return end
    local ours = Strength(units)
    local cx, cz = Center(units)
    local anti = {}
    for _, id in T.order do
        local m = T.mem[id]
        if m.antiSub and tick - m.tick <= 600 then table.insert(anti, m) end
    end
    local function antiNear(x, z, r)
        local s = 0
        for _, m in anti do
            if Dist(m.x, m.z, x, z) < r then s = s + m.antiSub * (m.hp or 1) end
        end
        return s
    end
    local best, bestD
    for _, id in T.order do
        local m = T.mem[id]
        if m.naval and m.mobile and tick - m.tick <= 300 then
            local d = Dist(m.x, m.z, st.x, st.z)
            if d < (st.L.navyReach or 260) and ((not bestD) or d < bestD) and antiNear(m.x, m.z, 60) < ours * 0.8 then best, bestD = m, d end
        end
    end
    -- (round 11, N1: the nearest our navy can sail to, when it cannot sail to the nearest; R11Target)
    if best and st.L.r11Navy then best = R11Target(st, T, best, ours, antiNear) end
    st.navyTargets = (st.navyTargets or 0)
    if best then
        if st.navyTarget ~= best.id or tick - (st.navyOrder or -9999) >= 100 then
            if st.navyTarget ~= best.id then st.navyTargets = st.navyTargets + 1 end
            st.navyTarget, st.navyOrder = best.id, tick
            IssueClearCommands(units)
            IssueAggressiveMove(units, { best.x, GetSurfaceHeight(best.x, best.z), best.z })
        end
        return
    end
    st.navyTarget = nil
    local home = st.navalSpot
    if home and tick - (st.navyOrder or -9999) >= 100 then
        st.navyOrder = tick
        local hx, hz = home.x, home.z
        if Dist(cx, cz, hx, hz) > 25 or antiNear(cx, cz, 60) >= ours * 0.8 then
            IssueClearCommands(units)
            IssueMove(units, { hx, GetSurfaceHeight(hx, hz), hz })
        end
    end
end

-- (round 6 step 2) an expansion's guards: left out of the land army's body, they patrol between the factory and the
-- middle of its points, given again when idle
local function R6Guards(st)
    if not st.L.r6Expand or not st.r6Sites then return end
    for _, u in (st.brain:GetListOfUnits(st.cats.landArmy, false) or {}) do
        if not Gone(u) and u.ReforgedGuard and u:GetFractionComplete() == 1 and u:IsIdleState() then
            local c = st.r6Sites[u.ReforgedGuard]
            if c then
                local fx, fz = c.fx or c.x, c.fz or c.z
                IssuePatrol({ u }, Ground(c.x, c.z))
                IssuePatrol({ u }, Ground(fx, fz))
            end
        end
    end
end

-- (round 6 step E, review 5: the stall from arrival to the first extractor) every 5 s, for each outbound
-- builder whose first extractor is not up: its order, the AI's job behind it, moving or building, how far its point
-- is, the point's state, what it works on and how far, and the mass stored and coming in. Logging only
local kCmd = { [2] = 'move', [8] = 'build', [9] = 'assist', [15] = 'guard', [19] = 'reclaim', [20] = 'repair', [35] = 'attackmove', [7] = 'factorybuild', [1] = 'stop' }
local function R6OutWhy(st)
    if not st.L.r6Outbound or st.tick > 4800 then return end
    if st.r6WhyTick and st.tick - st.r6WhyTick < 50 then return end
    st.r6WhyTick = st.tick
    for _, e in st.engineers do
        if not Gone(e) and e.R6Left and not e.R6First then
            local ok, q = pcall(function() return e:GetCommandQueue() end)
            local head = (ok and q and q[1]) and (kCmd[q[1].commandType] or tostring(q[1].commandType)) or 'none'
            local hb = (ok and q and q[1] and q[1].blueprintId and q[1].blueprintId ~= '') and (' ' .. q[1].blueprintId) or ''
            local n = (ok and q) and table.getn(q) or 0
            local j = e.ReforgedJob
            local state = e:IsUnitState('Building') and 'building' or (e:IsUnitState('Moving') and 'moving' or (e:IsIdleState() and 'idle' or 'other'))
            local x, z = PosOf(e)
            local dist, pstate = -1, '-'
            if j and j.x then
                dist = Dist(x, z, j.x, j.z)
                local ours = st.brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(j.x, j.z), 2, 'Ally') or 0
                local theirs = st.brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(j.x, j.z), 2, 'Enemy') or 0
                pstate = (theirs > 0 and 'theirs') or (ours > 0 and 'ours') or 'free'
            end
            local f = e:GetFocusUnit()
            local fs = (f and not f.Dead) and string.format('%s %.0f%%', f:GetUnitId(), 100 * f:GetFractionComplete()) or '-'
            LOG(string.format("R6OUT %d:%02d army %d #%s job %s, order %s%s (%d queued), %s, %.0f from the point (%s), working on %s, mass %.0f stored +%.1f, energy %.0f%%",
                math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), st.index, tostring(e.R6N), j and j.kind or 'none', head, hb, n, state, dist, pstate, fs,
                st.brain:GetEconomyStored('MASS'), st.massIn, 100 * st.energyRatio))
        end
    end
end

-- (round 6 step E2) each outbound builder: when it reached its first cluster, and when its first extractor there stood
-- (round 6, the side check) at 12:00, once: each mass point nearer our home than any enemy's: ours, theirs,
-- claimed or free; whether a T1 engineer of ours can path to it; under water or not; the engineer's motion type
local function R6PathCheck(st)
    if not st.L.r6PathLog or st.r6PathDone or st.tick < 7150 then return end
    local eng
    for _, e in st.engineers do
        if not eng and not Gone(e) and e:GetFractionComplete() == 1 and Fact(e:GetUnitId()).tech == 1 then eng = e end
    end
    if not eng then return end
    st.r6PathDone = true
    local bp = __blueprints[eng:GetUnitId()]
    local motion = bp and bp.Physics and bp.Physics.MotionType or '?'
    local n, ours, theirs, freeReach, freeNo, wet = 0, 0, 0, 0, 0, 0
    local lines = {}
    for _, sp in Spots.mass do
        local home = Dist(sp.x, sp.z, st.x, st.z)
        local side = true
        for _, e in st.enemies do
            if Dist(sp.x, sp.z, e.x, e.z) < home then side = false end
        end
        if side then
            n = n + 1
            local state = 'free'
            for _, m in (st.brain:GetUnitsAroundPoint(categories.MASSEXTRACTION, Ground(sp.x, sp.z), 2, 'Ally') or {}) do
                if m:GetArmy() == st.index then state = 'ours' end
            end
            if state == 'free' and (st.brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION, Ground(sp.x, sp.z), 2, 'Enemy') or 0) > 0 then state = 'theirs' end
            local under = GetSurfaceHeight(sp.x, sp.z) > GetTerrainHeight(sp.x, sp.z) + 0.1
            if under then wet = wet + 1 end
            if state == 'ours' then ours = ours + 1
            elseif state == 'theirs' then theirs = theirs + 1
            else
                local reach = eng:CanPathTo(Ground(sp.x, sp.z))
                if reach then freeReach = freeReach + 1 else freeNo = freeNo + 1 end
                table.insert(lines, string.format('%.0f,%.0f (%.0f from home%s%s%s)', sp.x, sp.z, home, reach and '' or ', no path', under and ', under water' or '',
                    Claimed(st, Key(sp.x, sp.z)) and ', claimed' or ''))
            end
        end
    end
    -- (and the enemy's half: how many points their extractors hold there, and which of those our engineer cannot reach)
    local en, held, heldNo = 0, 0, {}
    for _, sp in Spots.mass do
        local home = Dist(sp.x, sp.z, st.x, st.z)
        local side = true
        for _, e in st.enemies do
            if Dist(sp.x, sp.z, e.x, e.z) < home then side = false end
        end
        if not side then
            en = en + 1
            local theirs = false
            for _, m in (st.brain:GetUnitsAroundPoint(categories.MASSEXTRACTION, Ground(sp.x, sp.z), 2, 'Enemy') or {}) do theirs = true end
            if theirs then
                held = held + 1
                if not eng:CanPathTo(Ground(sp.x, sp.z)) then table.insert(heldNo, string.format('%.0f,%.0f', sp.x, sp.z)) end
            end
        end
    end
    LOG(string.format("Reforged AI: army %d: R6PATH their half: %d points, their extractors on %d (seen or not), of which our engineer cannot reach %d: %s", st.index, en, held, table.getn(heldNo), table.concat(heldNo, '; ')))
    LOG(string.format("Reforged AI: army %d: R6PATH at %s: engineer %s moves %s; %d points on our half (%d under water): ours %d, theirs %d, free and reachable %d, free with no path %d; the free: %s",
        st.index, R6T(st.tick), eng:GetUnitId(), tostring(motion), n, wet, ours, theirs, freeReach, freeNo, table.concat(lines, '; ')))
end

-- (round 6, the side check's test: at 3:00 one field engineer walks to the far flank cluster (the farthest point on
-- our half); its distance and CanPathTo from where it stands every 30 s; logging only)
local function R6PathTest(st)
    if not st.L.r6PathLog then return end
    if not st.r6PT and st.tick >= 1800 then
        local far, farD
        for _, sp in Spots.mass do
            local home = Dist(sp.x, sp.z, st.x, st.z)
            local side = true
            for _, e in st.enemies do
                if Dist(sp.x, sp.z, e.x, e.z) < home then side = false end
            end
            if side and ((not farD) or home > farD) then far, farD = sp, home end
        end
        for _, e in st.engineers do
            if not st.r6PT and not Gone(e) and e:GetFractionComplete() == 1 and e.ReforgedRole == 'field' and Fact(e:GetUnitId()).tech == 1 then
                st.r6PT = { e = e, x = far.x, z = far.z, t0 = st.tick }
                e.R6PathTest = true
                IssueClearCommands({ e })
                IssueMove({ e }, Ground(far.x, far.z))
            end
        end
    end
    local t = st.r6PT
    if t and not t.done and math.mod(st.tick - t.t0, 300) < 10 and st.tick ~= t.last then
        t.last = st.tick
        if Gone(t.e) then
            t.done = true
            LOG(string.format("Reforged AI: army %d: R6PATHTEST at %s: the walker died", st.index, R6T(st.tick)))
            return
        end
        local x, z = PosOf(t.e)
        local d = Dist(x, z, t.x, t.z)
        LOG(string.format("Reforged AI: army %d: R6PATHTEST at %s: walker at %.0f, %.0f, %.0f from %.0f, %.0f; CanPathTo from here %s; %s", st.index, R6T(st.tick), x, z, d, t.x, t.z,
            tostring(t.e:CanPathTo(Ground(t.x, t.z))), t.e:IsUnitState('Moving') and 'moving' or 'not moving'))
        if d < 10 then t.done = true end
    end
end

-- (round 6, 5a) the gate's decisions so far, for the status line
function R6GateText(st)
    local parts = {}
    for k, n in (st.r6Gate or {}) do table.insert(parts, k .. ' ' .. n) end
    table.sort(parts)
    return table.getn(parts) > 0 and table.concat(parts, ', ') or 'none'
end
-- (round 6, 5a) each gated upgrade: its finish as the forecast said and as it came (the old unit gone, the new standing)
local function R6WatchCheck(st)
    if not st.r6Watch then return end
    local keep = {}
    for _, w in st.r6Watch do
        if Gone(w.u) then
            st.r6PredN = (st.r6PredN or 0) + 1
            st.r6PredErr = (st.r6PredErr or 0) + math.abs((st.tick - w.t0) - w.pred)
            LOG(string.format("Reforged AI: army %d at %d:%02d: R6PRED %s predicted %s s actual %.1f s", st.index,
                math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), w.bp, w.pred >= 0 and string.format('%.1f', w.pred / 10) or 'over 300', (st.tick - w.t0) / 10))
            if w.pred < 0 then st.r6PredN = st.r6PredN - 1 st.r6PredErr = st.r6PredErr - math.abs((st.tick - w.t0) - w.pred) end
        elseif st.tick - w.t0 < 3000 then
            table.insert(keep, w)
        end
    end
    st.r6Watch = keep
end

local function R6OutTrack(st)
    R6WatchCheck(st)
    R6PathTest(st)
    R6PathCheck(st)
    R6OutWhy(st)
    R6SiteTrack(st)
    if not st.L.r6Outbound then return end
    for _, e in st.engineers do
        if not Gone(e) and e.R6Left then
            local t = e.R6Target
            if t and not e.R6Arrived then
                local x, z = PosOf(e)
                if Dist(x, z, t.x, t.z) < 30 then e.R6Arrived = st.tick end
            end
            if t and not e.R6First then
                for _, pt in t.pts do
                    for _, m in (st.brain:GetUnitsAroundPoint(categories.MASSEXTRACTION, Ground(pt.x, pt.z), 2, 'Ally') or {}) do
                        if not e.R6First and m:GetArmy() == st.index and m:GetFractionComplete() == 1 then e.R6First = st.tick end
                    end
                end
            end
        end
    end
end

-- =================================================================================================================
-- Round 11 (the plan, archive/ai-plans/round-11-plan.md, "Fight", 2026-12-04): N1, the navy (st.L.r11Navy), and
-- M1, the missile defence (st.L.r11Tmd), each its own flag, both off. Module functions, not locals (Factories, JobBP
-- and JobCore are near Lua 5.0's 32 upvalues), their numbers in R11K. With both flags off none of it runs.
-- The step-1 reading, from round 10's logs (seed 777, both starts, H0 and H1; r6shadow's ten games):
--   their ships killed 9,694 of 43,797 mass of our losses to 16:00 (17 to 32% a game): T2 extractors by our start to
--   their UEF cruisers (4,105, 100% free: missiles from 150), engineers (2,159, 98% free) and land units (2,156, 70%
--   free) 60 to 240 out, and the naval yards (706, 100% free); 95% of it from 12:00, their cruisers and destroyers come
--   at 12:00 to 18:30, frigates and submarines from 7:00.
--   Our naval yard: ordered at 5:00, again every 90 s (17 to 25 orders in some games), finished about 9:00, its first
--   units killed in the yard while building, the yard itself at 9:20 to 10:30 by two frigates and a submarine standing
--   off it, nothing of ours in reach; later yards from 22:00 to their torpedo bombers and gunships. Our navy 0 to 3
--   ships at 12:00 (M28 10 to 17), its first ship seen at 9:58 to 13:27; on the economy of round 7 (m28eco) no yard is
--   ordered at all (the board has the engineers).
--   Their missiles (launchers ual0111 / uel0111, buildings ueb2108 / uab2108) from 11:38 to 13:56: 7,345 mass, 99% free,
--   buildings 60 to 130 out and our land army.
local R11K = {
    every = 30,          -- ticks between two looks at what the threat map holds
    cell = 20,           -- the cells their ships are seen standing in
    still = 4,           -- moved less than this between two looks: standing
    again = 600,         -- the same ship in the same cell counts again after this
    twice = 2,           -- occasions in a cell that call for a torpedo launcher
    torpHome = 220,      -- standing counted this near our start only
    torpCover = 30,      -- a torpedo launcher of ours this near a cell's middle covers it
    torpMax = 6,         -- torpedo launchers begun by this rule, at most
    reach = 150,         -- an engineer takes one of these builds this near it only
    aaShore = 36,        -- the yard's anti-air on the land this near the yard on the way home ...
    aaNear = 50,         -- ... and counted within this
    yardFighters = 2,    -- fighters patrolling each yard (half the fighters at most)
    patrol = 30,         -- the patrol's square round the yard
    reachTicks = 300,    -- a sailing check kept this long
    pathsPerStep = 4,    -- sailing checks a step, at most
    cluster = 24,        -- our structures within this of a cluster's first (by id) are in its cluster
    clusterMin = 4,      -- a cluster of this many structures or more gets a missile defence
    clusterTicks = 300,  -- the clusters worked out again after this
    tmdCover = 18,       -- a missile defence this near a cluster's middle (or the seat) covers it
    tmdAtOnce = 2,       -- missile defences of this rule under way at once
    tmdMax = 12,         -- begun by this rule, at most
    noPlace = 600,       -- a place with no room is left this long
    say = 600,           -- the summary lines, each minute
    logs = 8,            -- event lines a minute of each kind, at most
}

-- (round 11) the state, made on first use
function R11State(st)
    local S = st.r11
    if S then return S end
    S = { cells = {}, cellList = {}, reach = {}, noPlace = {}, look = -9999, prevLook = -9999, said = -9999,
        stands = 0, twiceN = 0, torpBegun = 0, aaBegun = 0, fightersSent = 0, subsOrdered = 0, reachable = 0,
        unreachable = 0, retargets = 0, tmdBegun = 0, tmdSeat = 0, paths = 0, pathTick = -1,
        logMinute = {}, logCount = {}, clusters = {}, clustersTick = -9999 }
    st.r11 = S
    return S
end

-- (round 11) an event line 'Reforged navy army N: ...' or 'Reforged tmd army N: ...', R11K.logs a minute of each at most
function R11Log(st, which, text)
    local S = R11State(st)
    local tick = st.tick or GetGameTick()
    if tick - (S.logMinute[which] or -9999) >= 600 then S.logMinute[which], S.logCount[which] = tick, 0 end
    if S.logCount[which] >= R11K.logs then return end
    S.logCount[which] = S.logCount[which] + 1
    LOG(string.format('Reforged %s army %d: %s: %s', which, st.index, R6T(tick), text))
end

-- (round 11) the cell of a place
function R11Cell(x, z)
    return math.floor(x / R11K.cell) * 4096 + math.floor(z / R11K.cell)
end

-- (round 11) an entity's id as a number, for the sorts
function R11Id(u)
    return tonumber(u:GetEntityId()) or 0
end

-- (round 11) what one of theirs on the threat map is to these rules, read once while it is seen (on the memory's own
-- table, m.r11k): a destroyer, a thrower of tactical missiles
function R11Kind(st, m)
    local k = m.r11k
    if k then return k end
    local u = m.unit
    if (not u) or u:BeenDestroyed() then return nil end
    k = { destroyer = EntityCategoryContains(st.cats.destroyer, u) and true or false,
        missile = EntityCategoryContains(st.cats.missileFoe, u) and true or false }
    m.r11k = k
    return k
end

-- (round 11, N1) one of their armed ships seen at this look: standing (seen at the look before too, within R11K.still
-- of where it was) within R11K.torpHome of our start counts an occasion in its cell, once a minute for the same ship
-- and cell
function R11Stand(st, S, m)
    local p = m.r11p
    if not p then
        p = {}
        m.r11p = p
    end
    if p.t == S.prevLook and math.abs(m.x - p.x) + math.abs(m.z - p.z) < R11K.still
        and m.stats and (m.stats.dps or 0) > 0 and Dist(m.x, m.z, st.x, st.z) < R11K.torpHome then
        local key = R11Cell(m.x, m.z)
        if p.ckey ~= key or S.look - p.ctick >= R11K.again then
            p.ckey, p.ctick = key, S.look
            local c = S.cells[key]
            if not c then
                c = { n = 0, sx = 0, sz = 0, k = 0 }
                S.cells[key] = c
                table.insert(S.cellList, key)
            end
            c.n = c.n + 1
            c.sx, c.sz, c.k = c.sx + m.x, c.sz + m.z, c.k + 1
            S.stands = S.stands + 1
            if c.n == R11K.twice then
                S.twiceN = S.twiceN + 1
                R11Log(st, 'navy', string.format('their ships seen standing twice at %.0f, %.0f, %.0f from home (the last %s): a place for a torpedo launcher',
                    c.sx / c.k, c.sz / c.k, Dist(c.sx / c.k, c.sz / c.k, st.x, st.z), m.uid or '?'))
            end
        end
    end
    p.x, p.z, p.t = m.x, m.z, S.look
end

-- (round 11) a look at the threat map every R11K.every ticks, once it has been brought up to date since the last:
-- their first destroyer, their first missile thrower, where their ships stand. What is seen now only (fair play: the
-- map holds only the units our army had intel of)
function R11See(st)
    local S = R11State(st)
    local T = st.cmd and st.cmd.T
    if (not T) or st.tick - S.look < R11K.every or T.tick == S.seenT then return end
    S.seenT = T.tick
    S.prevLook, S.look = S.look, st.tick
    local navy, tmd = st.L.r11Navy, st.L.r11Tmd
    for _, id in T.order do
        local m = T.mem[id]
        if m.tick == T.tick and m.unit and not m.unit:BeenDestroyed() then
            local k = R11Kind(st, m)
            if k and navy and m.naval and m.mobile then
                if k.destroyer and not S.destroyer then
                    S.destroyer = st.tick
                    R11Log(st, 'navy', string.format('their first destroyer seen (%s at %.0f, %.0f, %.0f from home): submarines only no longer',
                        m.uid or '?', m.x, m.z, Dist(m.x, m.z, st.x, st.z)))
                end
                R11Stand(st, S, m)
            end
            if k and tmd and k.missile and not S.missile then
                S.missile, S.missileBy = st.tick, m.uid or '?'
                R11Log(st, 'tmd', string.format('their first missile thrower seen (%s at %.0f, %.0f, %.0f from home): missile defences from now',
                    m.uid or '?', m.x, m.z, Dist(m.x, m.z, st.x, st.z)))
            end
        end
    end
end

-- (round 11, N1) our finished naval factories, by id
function R11Yards(st)
    local out = {}
    for _, f in st.factories do
        if not Gone(f) and f:GetFractionComplete() == 1 and EntityCategoryContains(categories.NAVAL, f) then table.insert(out, f) end
    end
    table.sort(out, function(a, b) return R11Id(a) < R11Id(b) end)
    return out
end

-- (round 11, N1) the fighters on the yards: R11K.yardFighters patrolling each finished yard, half our fighters at most,
-- the lowest ids first; one whose yard is gone is let go (Fighters gives it the base's round again)
function R11Air(st, S)
    if st.L.r19Fighters then return end   -- (round 19: one wing, none on the yards)
    local yards = R11Yards(st)
    local list = {}
    for _, u in (st.brain:GetListOfUnits(st.cats.fightAir, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() == 1 then table.insert(list, u) end
    end
    table.sort(list, function(a, b) return R11Id(a) < R11Id(b) end)
    local live, on, used = {}, {}, 0
    for _, y in yards do live[y:GetEntityId()] = true end
    for _, u in list do
        local y = u.R11Yard
        if y and live[y] then
            on[y] = (on[y] or 0) + 1
            used = used + 1
        elseif y then
            u.R11Yard, u.ReforgedPatrol = nil, nil
        end
    end
    local n = table.getn(list)
    S.onYards, S.fighters = used, n
    local cap = math.floor(n / 2)
    local i = 1
    for _, y in yards do
        local yid = y:GetEntityId()
        while (on[yid] or 0) < R11K.yardFighters and used < cap do
            local pick
            while i <= n and not pick do
                if not list[i].R11Yard then pick = list[i] end
                i = i + 1
            end
            if not pick then return end
            local fx, fz = PosOf(y)
            local r = R11K.patrol
            pick.R11Yard, pick.ReforgedPatrol = yid, true
            IssueClearCommands({ pick })
            for _, c in { { r, r }, { -r, r }, { -r, -r }, { r, -r } } do
                IssuePatrol({ pick }, Ground(math.max(8, math.min(st.mapW - 8, fx + c[1])), math.max(8, math.min(st.mapH - 8, fz + c[2]))))
            end
            on[yid] = (on[yid] or 0) + 1
            used = used + 1
            S.onYards = used
            S.fightersSent = S.fightersSent + 1
            R11Log(st, 'navy', string.format('a fighter (%s) to patrol the naval yard at %.0f, %.0f (%d of %d fighters on the yards)',
                pick:GetUnitId(), fx, fz, used, n))
        end
    end
end

-- (round 11, N1) the naval factory's order while no destroyer of theirs has been seen: submarines only (their frigates
-- and anti-air boats have no weapon that reaches one), up to the count wanted. True: handled (ordered, or nothing);
-- false: the old mix (a destroyer seen, or no submarine to make)
function R11NavalOrder(st, f, subs, want)
    local S = R11State(st)
    if S.destroyer or not Best(st, f, 'sub') then return false end
    if subs < want and Order(st, f, 'sub') then
        st.navyOrders = (st.navyOrders or 0) + 1
        S.subsOrdered = S.subsOrdered + 1
    end
    return true
end

-- (round 11, N1) whether our navy (its lowest id, R11Step's S.lead) can sail to where one of theirs was seen: true,
-- false, or nil (no ship of ours, or this step's R11K.pathsPerStep checks used); kept per cell for R11K.reachTicks
function R11Reach(st, m)
    local S = R11State(st)
    local u = S.lead
    if (not u) or Gone(u) then return nil end
    local key = R11Cell(m.x, m.z)
    local c = S.reach[key]
    if c and st.tick - c.t < R11K.reachTicks then return c.ok end
    if S.pathTick ~= st.tick then S.pathTick, S.paths = st.tick, 0 end
    if S.paths >= R11K.pathsPerStep then return nil end
    S.paths = S.paths + 1
    local ok, can = pcall(u.CanPathTo, u, { m.x, GetSurfaceHeight(m.x, m.z), m.z })
    local r = (ok and can) and true or false
    S.reach[key] = { ok = r, t = st.tick }
    if r then S.reachable = S.reachable + 1 else S.unreachable = S.unreachable + 1 end
    return r
end

-- (round 11, N1) the navy's target: Navy's pick (the nearest home) when our navy can sail there, or that is not known;
-- else the nearest of the others under Navy's own rules it can sail to; else Navy's pick still (a check that says no
-- for all of them leaves the navy as it was)
function R11Target(st, T, best, ours, antiNear)
    if R11Reach(st, best) ~= false then return best end
    local S = R11State(st)
    local list = {}
    for _, id in T.order do
        local m = T.mem[id]
        if m ~= best and m.naval and m.mobile and st.tick - m.tick <= 300 then
            local d = Dist(m.x, m.z, st.x, st.z)
            if d < (st.L.navyReach or 260) and antiNear(m.x, m.z, 60) < ours * 0.8 then table.insert(list, { m = m, d = d, i = table.getn(list) }) end
        end
    end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.i < b.i
    end)
    for _, e in list do
        if R11Reach(st, e.m) == true then
            S.retargets = S.retargets + 1
            return e.m
        end
    end
    return best
end

-- (round 11, N1) the land nearest a yard on the way home, within R11K.aaShore, or nil
function R11Shore(st, fx, fz)
    local dx, dz = st.x - fx, st.z - fz
    local d = math.max(1, math.sqrt(dx * dx + dz * dz))
    for step = 4, math.min(R11K.aaShore, d), 4 do
        local x, z = fx + dx / d * step, fz + dz / d * step
        if GetSurfaceHeight(x, z) <= GetTerrainHeight(x, z) + 0.1 then return x, z end
    end
    return nil
end

-- (round 11, N1) anti-air by each finished naval yard within R11K.reach of the engineer, on the land nearest it on the
-- way home: a tier-2 turret by a tier-2 engineer while none of tier 2 or more stands within R11K.aaNear (bp27's pair
-- of first-tier turrets stays); with bpNavyAA off, two first-tier ones by a first-tier engineer. One under way at once
function R11YardAA(st, eng, S)
    local tech = Fact(eng:GetUnitId()).tech
    if (tech < 2 and st.L.bpNavyAA) or Pending(st, 'navalAA') >= 1 then return false end
    local yards = R11Yards(st)
    if not yards[1] then return false end
    local cat, n, tier = st.cats.antiAir, 2, 1
    if tech >= 2 then cat, n, tier = st.cats.antiAir * (categories.TECH2 + categories.TECH3), 1, 2 end
    local id
    for _, c in Choices(st, eng, 'antiAir') do
        if not id and Fact(c).tech <= tier then id = c end
    end
    if (not id) or Fact(id).tech < tier then return false end
    local ex, ez = PosOf(eng)
    for _, f in yards do
        local fx, fz = PosOf(f)
        local key = 'a' .. R11Cell(fx, fz)
        if Dist(fx, fz, ex, ez) < R11K.reach and Near(st, cat, fx, fz, R11K.aaNear) < n and st.tick - (S.noPlace[key] or -9999) >= R11K.noPlace then
            local lx, lz = R11Shore(st, fx, fz)
            local px, pz
            if lx then px, pz = FindPlace(st, id, lx, lz, 0, 2) end
            if not px then S.noPlace[key] = st.tick end
            if px and Build(st, eng, 'navalAA', id, px, pz, 400) then
                st.navalAA = (st.navalAA or 0) + 1
                S.aaBegun = S.aaBegun + 1
                R11Log(st, 'navy', string.format('anti-air (%s) begun at %.0f, %.0f by the naval yard at %.0f, %.0f (%d begun by this rule)', id, px, pz, fx, fz, S.aaBegun))
                return true
            end
        end
    end
    return false
end

-- (round 11, N1) a torpedo launcher (the cheapest) where their ships were seen standing twice, none of ours within
-- R11K.torpCover, the nearest such place to the engineer within R11K.reach and out of danger (it waits for the ships
-- to go); a little towards home while still on the water; one under way at once, R11K.torpMax in all
function R11Torpedo(st, eng, S)
    if (not S.cellList[1]) or S.torpBegun >= R11K.torpMax or Pending(st, 'torpedo') >= 1 then return false end
    local id = Cheapest(st, eng, 'antiNavy')
    if not id then return false end
    local ex, ez = PosOf(eng)
    local best, bx, bz, bestD
    for _, key in S.cellList do
        local c = S.cells[key]
        if c.n >= R11K.twice and st.tick - (S.noPlace[key] or -9999) >= R11K.noPlace then
            local cx, cz = c.sx / c.k, c.sz / c.k
            local d = Dist(cx, cz, ex, ez)
            if d < R11K.reach and ((not bestD) or d < bestD) and Near(st, st.cats.antiNavy, cx, cz, R11K.torpCover) == 0
                and Danger(st, cx, cz, 40) <= (st.L.engineerDanger or kDanger) then
                best, bx, bz, bestD = key, cx, cz, d
            end
        end
    end
    if not best then return false end
    local dx, dz = st.x - bx, st.z - bz
    local d = math.max(1, math.sqrt(dx * dx + dz * dz))
    local wx, wz = bx, bz
    for step = 4, 16, 4 do
        local x, z = bx + dx / d * step, bz + dz / d * step
        if GetSurfaceHeight(x, z) > GetTerrainHeight(x, z) + 1 then wx, wz = x, z else break end
    end
    local px, pz = FindPlace(st, id, wx, wz, 0, 3)
    if (not px) or Dist(px, pz, bx, bz) > R11K.torpCover then
        S.noPlace[best] = st.tick
        return false
    end
    if not Build(st, eng, 'torpedo', id, px, pz, 500) then return false end
    S.torpBegun = S.torpBegun + 1
    R11Log(st, 'navy', string.format('a torpedo launcher (%s) begun at %.0f, %.0f, %.0f from home, where their ships stood %d times (%d begun by this rule)',
        id, px, pz, Dist(px, pz, st.x, st.z), S.cells[best].n, S.torpBegun))
    return true
end

-- (round 11, M1) our structures in clusters, worked out every R11K.clusterTicks: in id order, each one not yet in a
-- cluster begins one with every other within R11K.cluster of it (walls and missile defences left out, finished
-- ones only); those of R11K.clusterMin or more, the biggest first, then the nearest home
function R11Clusters(st)
    local S = R11State(st)
    if st.tick - S.clustersTick < R11K.clusterTicks then return S.clusters end
    S.clustersTick = st.tick
    local rows = {}
    for _, u in (st.brain:GetListOfUnits(categories.STRUCTURE - categories.WALL - st.cats.tmd, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() == 1 then
            local x, z = PosOf(u)
            table.insert(rows, { id = R11Id(u), x = x, z = z })
        end
    end
    table.sort(rows, function(a, b) return a.id < b.id end)
    local out, taken = {}, {}
    local r = R11K.cluster
    local count = table.getn(rows)
    for i = 1, count do
        if not taken[i] then
            local a = rows[i]
            local n, sx, sz = 0, 0, 0
            for j = i, count do
                local b = rows[j]
                if not taken[j] and math.abs(b.x - a.x) <= r and math.abs(b.z - a.z) <= r and Dist(a.x, a.z, b.x, b.z) <= r then
                    taken[j] = true
                    n, sx, sz = n + 1, sx + b.x, sz + b.z
                end
            end
            if n >= R11K.clusterMin then
                local cx, cz = sx / n, sz / n
                table.insert(out, { x = cx, z = cz, n = n, d = Dist(cx, cz, st.x, st.z) })
            end
        end
    end
    table.sort(out, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        if a.d ~= b.d then return a.d < b.d end
        if a.x ~= b.x then return a.x < b.x end
        return a.z < b.z
    end)
    S.clusters = out
    return out
end

-- (round 11, M1) a missile defence of this rule on its way near a place (its builder still on it)
function R11Under(st, x, z)
    for _, r in st.reserved do
        if r.kind == 'r11tmd' and Dist(r.x, r.z, x, z) < R11K.tmdCover and r.eng and not Gone(r.eng) and r.eng.ReforgedJob == r.job then return true end
    end
    return false
end

-- (round 11, M1) from the first missile thrower of theirs seen: a missile defence at the commander's seat, then by each
-- cluster of R11K.clusterMin or more of our structures, the biggest first, where none stands within R11K.tmdCover; by
-- an engineer of tier 2 or more within R11K.reach, out of danger, R11K.tmdAtOnce under way at most, R11K.tmdMax in all,
-- outside the budget's shares (as the keep's)
function R11Tmd(st, eng, S)
    if (not S.missile) or S.tmdBegun >= R11K.tmdMax or Fact(eng:GetUnitId()).tech < 2 then return false end
    if Pending(st, 'r11tmd') >= R11K.tmdAtOnce then return false end
    local id = Best(st, eng, 'tmd')
    if not id then return false end
    local ex, ez = PosOf(eng)
    local sx, sz = Commander.SeatOf(st)
    local places = { { x = sx, z = sz, n = 0, seat = true } }
    for _, c in R11Clusters(st) do table.insert(places, c) end
    for _, c in places do
        local key = 't' .. R11Cell(c.x, c.z)
        if Dist(c.x, c.z, ex, ez) < R11K.reach and st.tick - (S.noPlace[key] or -9999) >= R11K.noPlace
            and Near(st, st.cats.tmd, c.x, c.z, R11K.tmdCover) == 0 and not R11Under(st, c.x, c.z)
            and Danger(st, c.x, c.z, 40) <= (st.L.engineerDanger or kDanger) then
            -- (rings 0 to 2: within 12 of the middle, under R11K.tmdCover on the diagonal)
            local px, pz = FindPlace(st, id, c.x, c.z, 0, 2)
            if (not px) or Dist(px, pz, c.x, c.z) > R11K.tmdCover then
                S.noPlace[key] = st.tick
            elseif Build(st, eng, 'r11tmd', id, px, pz, 500) then
                S.tmdBegun = S.tmdBegun + 1
                if c.seat then S.tmdSeat = S.tmdSeat + 1 end
                R11Log(st, 'tmd', string.format('a missile defence (%s) begun at %.0f, %.0f for %s, %.0f from home (%d begun by this rule)', id, px, pz,
                    c.seat and "the commander's seat" or string.format('a cluster of %d structures', c.n), Dist(px, pz, st.x, st.z), S.tmdBegun))
                return true
            end
        end
    end
    return false
end

-- (round 11) the engineers' builds of N1 and M1, asked first by JobCore and JobBP: true when one was given
function R11Builds(st, eng)
    if Fact(eng:GetUnitId()).command then return false end
    local S = R11State(st)
    if st.L.r11Tmd and R11Tmd(st, eng, S) then return true end
    if st.L.r11Navy then
        if R11YardAA(st, eng, S) then return true end
        if R11Torpedo(st, eng, S) then return true end
    end
    return false
end

-- (round 11) the summary lines, a minute apart
function R11Say(st, S)
    if st.L.r11Navy then
        local navy = 0
        for _, u in (st.brain:GetListOfUnits(st.cats.navy, false) or {}) do
            if not Gone(u) and u:GetFractionComplete() == 1 then navy = navy + 1 end
        end
        local twice, covered = 0, 0
        for _, key in S.cellList do
            local c = S.cells[key]
            if c.n >= R11K.twice then
                twice = twice + 1
                if Near(st, st.cats.antiNavy, c.sx / c.k, c.sz / c.k, R11K.torpCover) > 0 then covered = covered + 1 end
            end
        end
        LOG(string.format('Reforged navy army %d: %s: %s; naval yards %d finished of %d, ships %d (submarines %d) of %d wanted, submarines ordered by this rule %d; standing seen %d times in %d cells, %d of them twice, %d covered by a torpedo launcher; torpedo launchers begun %d (ours standing %d); yard anti-air begun %d; fighters on the yards %d of %d (sent %d); sailing checks: yes %d, no %d; a reachable ship taken for the unreachable nearest %d times',
            st.index, R6T(st.tick), S.destroyer and ('their first destroyer seen at ' .. R6T(S.destroyer)) or 'submarines only (no destroyer of theirs seen)',
            table.getn(R11Yards(st)), st.navalFactories or 0, navy, st.brain:GetCurrentUnits(st.cats.sub), st.navyWant or 0, S.subsOrdered,
            S.stands, table.getn(S.cellList), twice, covered, S.torpBegun, st.brain:GetCurrentUnits(st.cats.antiNavy), S.aaBegun,
            S.onYards or 0, S.fighters or 0, S.fightersSent, S.reachable, S.unreachable, S.retargets))
    end
    if st.L.r11Tmd then
        local clusters = R11Clusters(st)
        local covered = 0
        for _, c in clusters do
            if Near(st, st.cats.tmd, c.x, c.z, R11K.tmdCover) > 0 then covered = covered + 1 end
        end
        local sx, sz = Commander.SeatOf(st)
        LOG(string.format('Reforged tmd army %d: %s: %s; clusters of %d or more structures %d, covered %d; the seat %s; missile defences standing %d, begun by this rule %d (at the seat %d), under way %d',
            st.index, R6T(st.tick), S.missile and string.format('their first missile thrower seen at %s (%s)', R6T(S.missile), S.missileBy or '?') or 'no missile thrower of theirs seen',
            R11K.clusterMin, table.getn(clusters), covered, (Near(st, st.cats.tmd, sx, sz, R11K.tmdCover) > 0) and 'covered' or 'not covered',
            st.brain:GetCurrentUnits(st.cats.tmd), S.tmdBegun, S.tmdSeat, Pending(st, 'r11tmd')))
    end
end

-- (round 11) Army's call with either flag: the look at the threat map; with r11Navy the navy's lead ship (the lowest
-- id: whose sailing the checks ask) and the fighters on the yards; the summary lines
function R11Step(st)
    local S = R11State(st)
    R11See(st)
    if st.L.r11Navy then
        local lead, leadId
        for _, u in (st.brain:GetListOfUnits(st.cats.navy, false) or {}) do
            if not Gone(u) and u:GetFractionComplete() == 1 then
                local id = R11Id(u)
                if (not leadId) or id < leadId then lead, leadId = u, id end
            end
        end
        S.lead = lead
        R11Air(st, S)
    end
    if st.tick - S.said >= R11K.say then
        S.said = st.tick
        R11Say(st, S)
    end
end

-- (round 12 follow-up, 2026-12-04; the level flag r12Tml, from 8:00) the missile defence on the economy of round 7.
-- M1's builds (R11Tmd: a missile defence at the commander's seat, then by each cluster of 4 or more structures) never
-- ran there: its builder hook is in JobCore and JobBP, and with m28eco the board has the engineers. And a missile
-- defence wants a tier-2 builder: round 12's panels had no tier-2 engineer before 13:00 to 14:00, their first missile
-- building firing at 12:29 to 13:10. So, from their first missile thrower seen (M1's look) or our commander's first big
-- hit (commander.lua, missile mode): M1's builds by every free tier-2 engineer, after the board's step; and while
-- fewer than R12K.t2Want tier-2 engineers stand, one ordered from a tier-2 land factory, R12K.t2Every ticks apart
-- (the tier-2 engineer on a missile defence is held out of the board with eco/safety.lua's "running" mark,
-- eng.EcoRunUntil, refreshed each step while the build is under way (R12K.hold ticks at a time, R12K.jobMax at most);
-- idle again once begun (R12K.started) is done, and its job let go. Without it the board took them back on their way:
-- r12tmlg-2-A began 7 missile defences from 13:47 to 18:51 and finished none)
R12K = { t2Want = 2, t2Every = 600, hold = 150, jobMax = 1200, started = 100 }
function R12Tmd(st)
    local S = R11State(st)
    if not S.missile then
        local M = st.r12m
        if M and M.hit then
            S.missile, S.missileBy = M.hit, 'a big hit on the commander'
            R11Log(st, 'tmd', 'our commander hit hard by something out of reach: missile defences from now')
        end
    end
    if not S.missile then
        local T = st.cmd and st.cmd.T
        if T and st.tick - (S.r12look or -9999) >= R11K.every then
            S.r12look = st.tick
            for _, id in T.order do
                local m = T.mem[id]
                if m.tick == T.tick and m.unit and not m.unit:BeenDestroyed() then
                    local k = R11Kind(st, m)
                    if k and k.missile then
                        S.missile, S.missileBy = st.tick, m.uid or '?'
                        R11Log(st, 'tmd', string.format('their first missile thrower seen (%s at %.0f, %.0f, %.0f from home): missile defences from now',
                            m.uid or '?', m.x, m.z, Dist(m.x, m.z, st.x, st.z)))
                        break
                    end
                end
            end
        end
    end
    if not S.missile and not st.L.r13Def then return end
    local t2 = 0
    for _, e in st.engineers do
        if not Gone(e) and e:GetFractionComplete() == 1 and Fact(e:GetUnitId()).tech >= 2 then
            t2 = t2 + 1
            local job = e.ReforgedJob
            if job and job.kind == 'r11tmd' then
                local age = st.tick - job.tick
                if age >= R12K.jobMax or (age >= R12K.started and e:IsIdleState()) then
                    e.ReforgedJob = nil
                    job = nil
                else
                    e.EcoRunUntil = st.tick + R12K.hold
                end
            end
            if S.missile and not st.L.r13Def and not (job and job.kind == 'r11tmd') and not (e:IsUnitState('Building') or e:IsUnitState('Repairing')) then
                if R11Tmd(st, e, S) then
                    e.EcoRunUntil = st.tick + R12K.hold
                    e.EcoJob = nil
                end
            end
        end
    end
    if t2 < R12K.t2Want and st.tick - (S.t2Ordered or -9999) >= R12K.t2Every then
        local fs = {}
        for _, f in st.factories do
            if not Gone(f) and f:GetFractionComplete() == 1 and EntityCategoryContains(categories.LAND, f) and Fact(f:GetUnitId()).tech >= 2
                and not f:IsUnitState('Upgrading') then table.insert(fs, f) end
        end
        table.sort(fs, function(a, b) return R11Id(a) < R11Id(b) end)
        if fs[1] and Order(st, fs[1], 'engineer') then
            S.t2Ordered = st.tick
            S.t2N = (S.t2N or 0) + 1
            R11Log(st, 'tmd', string.format('a tier-2 engineer ordered for the missile defence (%d tier-2 engineers standing; %d ordered)', t2, S.t2N))
        end
    end
    if st.tick - (S.r12said or -9999) >= 600 then
        S.r12said = st.tick
        local sx, sz = Commander.SeatOf(st)
        local standing = 0
        for _, u in (st.brain:GetListOfUnits(st.cats.tmd, false) or {}) do
            if not Gone(u) and u:GetFractionComplete() >= 1 then standing = standing + 1 end
        end
        LOG(string.format('Reforged tmd army %d: %s: missile known since %s (%s); tier-2 engineers %d, ordered %d; missile defences standing %d, begun %d (at the seat %d), the seat %s',
            st.index, R6T(st.tick), R6T(S.missile), S.missileBy or '?', t2, S.t2N or 0, standing, S.tmdBegun, S.tmdSeat,
            (Near(st, st.cats.tmd, sx, sz, R11K.tmdCover) > 0) and 'covered' or 'not covered'))
    end
end

-- =================================================================================================================
-- Round 13 A (archive/ai-plans/round-13-plan.md, "A. Defence graft", 2026-12-04; the level flag r13Def, on r12Tml):
-- the current AI's base defences on round 7's economy. r12tml had none all game; r6shadow (the current AI) 23 at
-- 15:00 and 39 to 47 at 20 to 23 min (ueb2101 14, ueb2104 16, ueb4202 4, ueb4201 6, ueb2301 2 at 20:58, seed 777 A).
-- They come from its own placement, as board jobs (eco/defence.lua, the board's 'defence' provider, through EcoApi.R13):
--   keep      KeepBuilds: round the seat, 4 missile defences, 2 tier-2 shields, a tier-2 radar, 3 anti-air
--   strong    StrongBuilds (bpStrong): at the army's hold point 2 missile defences and 2 tier-2 guns; a missile defence
--             by each of the 4 outermost guarded extractors
--   approach  R13Approach: on their approach line, R13K.approachOut out from home towards their main group last seen
--             on our half (else their start): 2 tier-2 guns, a missile defence, a tier-2 shield; tier-1 guns (3) and
--             anti-air (2) by any builder
--   posts     R13Post (the fortify role's): by each of our extractors over 60 from home with no gun within 30, the
--             farthest first, a gun then an anti-air
-- 15% of what we spend from 9:00 at most (R13Share: the spent book's defence kinds against all of it).
-- The commander takes its tier-2 engineering from 9:00 (R13Acu: no tier-2 engineer stood before 13:00 to 14:00 in
-- round 12's panels) and builds at its seat what the keep wants of tier 2: the seat's missile defence by 12:00.
-- And the cause of r12Tml's missile defence that never started: commander.lua's Mend took the six engineers nearest a
-- commander under 60% to repair it, every 1.2 s, the one building beside it among them (fixed there).
R13K = { from = 5400, share = 0.15, approachOut = 80, approachR = 40, acuEnergy = 600, acuRetry = 1200, seatR = 45, postFar = 260,
    ringR = 45, ringN = 6, assist = 4,
    t2Want = 2, t2Every = 600, defKinds = { keep = true, strong = true, post = true, r13def = true, r11tmd = true, defence = true,
    -- ([r17-2a] the volley's launchers and the experimentals as defence-board jobs, eco/defence.lua: ai.lua R17Experimental)
    volley = true, experimental = true, navalAA = true, torpedo = true } }

-- the defence share of our mass since 9:00: share, under the limit. Our defences, shields and missile defences that stand
-- now (the unfinished by how far they are built), less those of 9:00, against the mass our extractors made and our
-- engineers reclaimed since 9:00 (the army's own stats). (First counted from the spent book's orders: the far posts
-- begun and never reached took the share, r13defh-777-A: 9 posts begun, 0 built, the share at 16% with 6 standing)
local function R13DefMass(st)
    local m = 0
    for _, u in (st.brain:GetListOfUnits((categories.STRUCTURE * (categories.DEFENSE + categories.SHIELD + categories.ANTIMISSILE)) - categories.WALL, false) or {}) do
        -- (round 19, r19AntiAir: the anti-air has a budget of its own, R19Budget)
        -- (round 20: nor the works of a point, eco/front.lua's own account)
        if not Gone(u) and not u.R20Front and not (st.L.r19AntiAir and EntityCategoryContains(st.cats.antiAir, u)) then m = m + Fact(u:GetUnitId()).mass * u:GetFractionComplete() end
    end
    return m
end
local function R13Made(st)
    local m = 0
    for _, name in { 'Economy_TotalProduced_Mass', 'Economy_Reclaimed_Mass' } do
        local ok, stat = pcall(st.brain.GetArmyStat, st.brain, name, 0)
        if ok and stat and stat.Value then m = m + stat.Value end
    end
    return m
end
function R13Share(st)
    local S = st.r13 or {}
    st.r13 = S
    if st.tick < R13K.from then return 0, false end
    if S.shareTick == st.tick then return S.share, S.room end
    local made, def = R13Made(st), R13DefMass(st)
    if not S.m0 then S.m0, S.d0 = made, def end
    local share = (def - S.d0) / math.max(1, made - S.m0)
    -- (round 18: with eco/grow.lua a smaller share, by its own number)
    local most = R13K.share
    if st.L.r18Grow and st.eco and st.eco.grow and st.eco.grow.K then most = st.eco.grow.K.defShare or most end
    S.shareTick, S.share, S.room = st.tick, share, share < most or (made - S.m0) < 500
    return S.share, S.room
end

-- their approach: R13K.approachOut out from home towards their largest group seen on our half (the army's own groups,
-- 400 mass or more), else their nearest start; fixed at the first look from 9:00
function R13ApproachPoint(st)
    local S = st.r13 or {}
    st.r13 = S
    if S.approach then return S.approach[1], S.approach[2] end
    local ex, ez, best
    for _, e in st.enemies do
        local d = Dist(e.x, e.z, st.x, st.z)
        if (not best) or d < best then ex, ez, best = e.x, e.z, d end
    end
    if not ex then return st.x, st.z end
    local tx, tz = ex, ez
    for _, g in ((st.cmd and st.cmd.groups) or {}) do
        if g.mass >= 400 and Dist(g.x, g.z, st.x, st.z) < Dist(g.x, g.z, ex, ez) then
            tx, tz = g.x, g.z
            break
        end
    end
    local d = math.max(1, Dist(tx, tz, st.x, st.z))
    local out = math.min(R13K.approachOut, d * 0.5)
    S.approach = { st.x + (tx - st.x) / d * out, st.z + (tz - st.z) / d * out }
    LOG(string.format('Reforged def army %d: %s: their approach taken towards %.0f,%.0f: the posts at %.0f,%.0f', st.index, R6T(st.tick), tx, tz, S.approach[1], S.approach[2]))
    return S.approach[1], S.approach[2]
end

local function R13Want(st, eng, kind, cat, x, z, r, n, minTech)
    if Near(st, cat, x, z, r) >= n then return false end
    local id = Best(st, eng, kind)
    if not id or Fact(id).tech < minTech or not R19Old(st, kind, id) then return false end
    local px, pz = FindPlace(st, id, x, z, 1, 7)
    if not px then return false end
    return Build(st, eng, 'r13def', id, px, pz, 500)
end

function R13Approach(st, eng)
    local px, pz = R13ApproachPoint(st)
    if Danger(st, px, pz, 40) > (st.L.engineerDanger or kDanger) then return false end
    local r = R13K.approachR
    if Fact(eng:GetUnitId()).tech >= 2 then
        if R13Want(st, eng, 'pointDefence', st.cats.pointDefence * (categories.TECH2 + categories.TECH3), px, pz, r, 2, 2) then return true end
        if R13Want(st, eng, 'tmd', st.cats.tmd, px, pz, r, 1, 2) then return true end
        if R13Want(st, eng, 'shield', st.cats.shield * categories.TECH2, px, pz, r, 1, 2) then return true end
    end
    if R13Want(st, eng, 'pointDefence', st.cats.pointDefence, px, pz, r, 6, 1) then return true end
    if R13Want(st, eng, 'antiAir', st.cats.antiAir, px, pz, r, 4, 1) then return true end
    return false
end

-- the ring: R13K.ringN points R13K.ringR from home, from their side round, a gun (tier 2 by a tier-2 builder) and an
-- anti-air at each (the current AI's 14 guns and 16 anti-air of 20:58 stood round its base and extractors)
function R13Ring(st, eng)
    local ex, ez, best
    for _, e in st.enemies do
        local d = Dist(e.x, e.z, st.x, st.z)
        if (not best) or d < best then ex, ez, best = e.x, e.z, d end
    end
    local a0 = ex and math.atan2(ez - st.z, ex - st.x) or 0
    local t2 = Fact(eng:GetUnitId()).tech >= 2
    for i = 0, R13K.ringN - 1 do
        local k = (math.mod(i, 2) == 0) and (i / 2) or -((i + 1) / 2)
        local a = a0 + k * 2 * math.pi / R13K.ringN
        local px, pz = st.x + math.cos(a) * R13K.ringR, st.z + math.sin(a) * R13K.ringR
        if px > 8 and pz > 8 and px < st.mapW - 8 and pz < st.mapH - 8 and Danger(st, px, pz, 40) <= (st.L.engineerDanger or kDanger) then
            if t2 and R13Want(st, eng, 'pointDefence', st.cats.pointDefence * (categories.TECH2 + categories.TECH3), px, pz, 14, 1, 2) then return true end
            if R13Want(st, eng, 'pointDefence', st.cats.pointDefence, px, pz, 14, 1, 1) then return true end
            if R13Want(st, eng, 'antiAir', st.cats.antiAir, px, pz, 14, 1, 1) then return true end
        end
    end
    return false
end

-- (the fortify role's posts, as JobBP gives them)
function R13Post(st, eng)
    local list = {}
    for _, m in st.mexes do
        if not Gone(m) and m:GetFractionComplete() == 1 then
            local mx, mz = PosOf(m)
            table.insert(list, { x = mx, z = mz, d = Dist(mx, mz, st.x, st.z) })
        end
    end
    -- (the nearest first, within R13K.postFar: farthest first, as the fortify role goes, its builders did not reach
    -- the posts 300 to 400 out in 2 min (r13defh-777-A))
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.x < b.x
    end)
    for _, m in list do
        if m.d > 60 and m.d <= R13K.postFar and Danger(st, m.x, m.z, 40) <= (st.L.engineerDanger or kDanger) then
            if PostAt(st, eng, 'pointDefence', m.x, m.z, 30) then return true end
            if PostAt(st, eng, 'antiAir', m.x, m.z, 30) then return true end
        end
    end
    return false
end

-- (the commander) its tier-2 engineering from 9:00, then what the keep wants of tier 2 at the seat, by its own hand
function R13Acu(st)
    local acu = st.acu
    if (not acu) or Gone(acu) or st.tick < R13K.from then return end
    local S = st.r13 or {}
    st.r13 = S
    if acu:IsUnitState('Enhancing') or acu:IsUnitState('Upgrading') then
        -- (engineers' hands on its tier-2 engineering: began 10:00, held 11:42 alone, r13defi-777-A)
        if S.enhTick and not S.enhDone then Commander.Assist(st, acu, R13K.assist) end
        return
    end
    local bp = acu:GetBlueprint() or {}
    if S.enh == nil then
        S.enh = false
        local names = {}
        for name, e in (bp.Enhancements or {}) do
            if type(e) == 'table' and e.BuildableCategoryAdds and not e.Prerequisite then table.insert(names, name) end
        end
        table.sort(names)
        for _, name in names do
            if name == 'AdvancedEngineering' then S.enh = name end
        end
        if not S.enh then S.enh = names[1] or false end
    end
    if not S.enh then return end
    local has = false
    if acu.HasEnhancement then
        local ok, r = pcall(acu.HasEnhancement, acu, S.enh)
        has = ok and r and true or false
    end
    if not has then
        if S.enhTick and st.tick - S.enhTick < R13K.acuRetry then return end
        local ax, az = PosOf(acu)
        local enemies = st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(ax, az), 60, 'Enemy') or {}
        if st.energyIn < R13K.acuEnergy or enemies[1] then return end
        if st.L.r18Grow and not R18MayWork(st, acu, S.enh) then return end
        local e = bp.Enhancements[S.enh] or {}
        S.enhTick = st.tick
        IssueClearCommands({ acu })
        IssueScript({ acu }, { TaskName = 'EnhanceTask', Enhancement = S.enh })
        LOG(string.format('Reforged def army %d: %s: the commander begins %s (mass %s, energy %s, time %s; energy +%.0f) at %.0f,%.0f, %.0f from home',
            st.index, R6T(st.tick), S.enh, tostring(e.BuildCostMass), tostring(e.BuildCostEnergy), tostring(e.BuildTime), st.energyIn, ax, az, Dist(ax, az, st.x, st.z)))
        return
    end
    if not S.enhDone then
        S.enhDone = st.tick
        LOG(string.format('Reforged def army %d: %s: the commander holds %s', st.index, R6T(st.tick), S.enh))
    end
    -- (not while it builds, fights or runs; a hand it lends at the seat is taken off: it held its tier 2 at 11:42 and
    -- began at 12:39, helping the keep's builds, r13defi-777-A)
    if acu:IsUnitState('Building') or acu:IsUnitState('Repairing') or acu:IsUnitState('Attacking') or (acu.R12Flee and st.tick < acu.R12Flee.untilTick) then return end
    -- (where it stands: the seat, or its place out of their missiles' reach (commander.lua, r12Tml); the first missile
    -- defence there covers the commander itself)
    local sx, sz = Commander.SeatOf(st)
    local P = st.r12place
    if P and P.x then sx, sz = P.x, P.z end
    local ax, az = PosOf(acu)
    if Dist(ax, az, sx, sz) > 25 then return end
    sx, sz = ax, az
    local share, room = R13Share(st)
    -- (its first missile defence whatever the share: the seat's by 12:00)
    if not room and Near(st, st.cats.tmd, sx, sz, R13K.seatR) > 0 then return end
    local function want(kind, cat, n)
        if Near(st, cat, sx, sz, R13K.seatR) >= n then return false end
        local id = Best(st, acu, kind)
        if not id or Fact(id).tech < 2 then return false end
        local px, pz = FindPlace(st, id, sx, sz, 1, 7)
        if not px then return false end
        if Build(st, acu, 'keep', id, px, pz, 500) then
            LOG(string.format('Reforged def army %d: %s: the commander builds %s at %.0f,%.0f, %.0f from home', st.index, R6T(st.tick), id, px, pz, Dist(px, pz, st.x, st.z)))
            return true
        end
        return false
    end
    if want('tmd', st.cats.tmd, 2) then return end
    if want('pointDefence', st.cats.pointDefence * (categories.TECH2 + categories.TECH3), 2) then return end
    if want('shield', st.cats.shield * categories.TECH2, 1) then return end
end

-- the minute line
function R13Say(st)
    local S = st.r13 or {}
    st.r13 = S
    if st.tick - (S.said or -9999) < 600 then return end
    S.said = st.tick
    local n, kinds = 0, {}
    for _, u in (st.brain:GetListOfUnits(categories.STRUCTURE * categories.DEFENSE - categories.WALL, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() >= 1 then
            n = n + 1
            local id = u:GetUnitId()
            kinds[id] = (kinds[id] or 0) + 1
        end
    end
    local ids = {}
    for id in kinds do table.insert(ids, id) end
    table.sort(ids)
    local parts = {}
    for _, id in ids do table.insert(parts, id .. ' ' .. kinds[id]) end
    local share = R13Share(st)
    local okD, D = pcall(import, '/moho64ui/reforged/eco/defence.lua')
    local summary = (okD and D and D.Summary) and D.Summary(st) or '-'
    LOG(string.format('Reforged def army %d: %s: defences standing %d (%s); share of spending since 9:00 %.0f%%; the commander %s; %s',
        st.index, R6T(st.tick), n, table.concat(parts, ', '), share * 100, S.enhDone and ('holds ' .. tostring(S.enh)) or (S.enhTick and 'upgrading or refused' or 'without its tier 2'), summary)
        -- ([r17-2a] bpAnchor's counts, the volley's and the experimentals')
        .. (st.L.bpAnchor and string.format('; anchor: topped up %d, held at six %d', st.bpAnchorAt or 0, st.bpAnchorCap or 0) or '')
        .. (st.L.volley and string.format('; volleys %d', st.volleys or 0) or '')
        .. (st.L.r17Exp and string.format('; experimentals begun %d, helps %d, carried on %d', st.r17ExpBegun or 0, st.r17ExpHelps or 0, st.r17ExpResumes or 0) or ''))
end

-- ---------------------------------------------------------------------------------------------------------------
-- (round 19, r19Air: an answer from the air and to the air; the flags r19AntiAir and r19Fighters, each on its
-- own.) Against M28 its aircraft were our largest killer (25,265 of 71,779 mass, lab game VA8) and nothing of ours went
-- by what flies: no anti-air turret (the siege set took the defence share), 17 mobile anti-air against 31 aircraft and
-- 98 against 14, four fighters on a fixed round. The pits (lab game Rarena, each kind against each, equal places):
-- 6 tier-1 anti-air or 2 tier-1 turrets kill none of 4 tier-2 gunships and die; 4 tier-2 flak kill all 4 for one, one
-- tier-2 flak turret kills 3; 6 interceptors kill 4 gunships for none. So from their first tier-2 aircraft on only
-- tier-2 anti-air counts.
--   r19AntiAir   R19Turret (eco/defence.lua's 'def:air' jobs): turrets by the most enemy air mass of the last three
--                minutes, out of a budget beside the siege set's; R19MobileAA: mobile anti-air by the same
--   r19Fighters  R19Wing: the fighters as one wing onto aircraft over our ground; R19AirOrder: their number
-- (Tried and taken out: r19Strike, one wave of 8 to 30 bombers and gunships at outer extractors while rich and ahead in
-- the air. 22 games with it against 22 without: killed/lost 0.89 against 0.96 (the released AI), 0.58 against 0.78 (LOUD),
-- panels RZ5, RZ6 against RZ3, RZ4)
R19K = { bucket = 300, buckets = 6, from = 5400, early = 3600, floor = 400, share = 0.3, most = 0.06, mostHigh = 0.12, high = 1000, hands = 2,
    jobAge = 3000, rest = 100, bad = 900, offer = 100, spot = 6000, begin = 200, walk = 8, fail = 600, failHome = 200, tries = 5, homeR = 45, homeN = 2, homePer = 1500, cover = 34, far = 260, killR = 60, killAge = 3000,
    maFloor = 110, maFrom = 3600, maShare = 0.9, maMost = 0.25, maLeast = 960, postN = 3, posts = 6, postR = 50, postFar = 320, postDanger = 300, postRest = 600,
    richAt = 0.6, richFor = 600, fightFloor = 4, fightShare = 1.3, hitShare = 0.4, fightMost = 0.1, fightFrom = 200, richEvery = 40, richMax = 30,
    fresh = 50, group = 60, reach = 260, mexR = 60, odds = 1.2, aaR = 45, aaFree = 300, aaPer = 0.3 }

R19Kinds = {}
function R19Kind(id)
    local k = R19Kinds[id]
    if k then return k end
    local bp = GetUnitBlueprintByName(id) or {}
    local anti, hit = false, false
    for _, c in (bp.Categories or {}) do
        if c == 'ANTIAIR' then anti = true elseif c == 'BOMBER' or c == 'GROUNDATTACK' or c == 'TRANSPORTATION' or c == 'ANTINAVY' then hit = true end
    end
    local tech = Fact(id).tech
    k = { fighter = anti and not hit, tech = tech }
    -- (what it weighs in the air against another's mass: 8 interceptors, 400 mass, lost to 4 Swift Winds, 24 to two
    -- Restorers without a scratch on them; a gunship or bomber that cannot shoot at aircraft next to nothing)
    k.risk = 0.1
    if anti then k.risk = (tech >= 3 and 3) or (tech == 2 and 1.3) or 1 end
    R19Kinds[id] = k
    return k
end

-- what flies against us, once a step: the most of the last three minutes (all, their fighters, what hits the ground),
-- their best aircraft's tier, the extractors lost with their aircraft over them, and whether our store is rich
function R19See(st)
    local S = st.r19
    if not S then
        S = { b = {}, peak = 0, fight = 0, hit = 0, tech = 0, known = {}, keys = {}, kills = {}, nKills = 0, jobs = {}, bad = {}, shun = {}, spots = {}, nJob = 0,
            extra = 0, made = 0, sent = 0 }
        st.r19 = S
    end
    local T = st.cmd and st.cmd.T
    if S.tick == st.tick or not T then return S end
    S.tick = st.tick
    local all, fight, over = 0, 0, {}
    for _, id in T.order do
        local m = T.mem[id]
        if m.air and m.mobile then
            local k = R19Kind(m.uid)
            all = all + m.air
            if k.fighter and k.tech >= 3 then S.asf = st.tick end
            if k.fighter then fight = fight + m.air elseif st.tick - m.tick <= 200 then table.insert(over, m) end
            if k.tech > S.tech then S.tech = k.tech end
        end
    end
    S.now = all
    local n = math.floor(st.tick / R19K.bucket)
    local b = S.b[n] or { 0, 0, 0 }
    S.b[n] = b
    b[1], b[2], b[3] = math.max(b[1], all), math.max(b[2], fight), math.max(b[3], all - fight)
    S.peak, S.fight, S.hit = 0, 0, 0
    for i = n - R19K.buckets, n do
        local c = S.b[i]
        if c then S.peak, S.fight, S.hit = math.max(S.peak, c[1]), math.max(S.fight, c[2]), math.max(S.hit, c[3]) end
    end
    -- (extractors gone from where one stood)
    local there = {}
    for _, m in st.mexes do
        if not Gone(m) then
            local x, z = PosOf(m)
            local key = math.floor(x) .. ':' .. math.floor(z)
            there[key] = true
            if m:GetFractionComplete() >= 1 then
                local f = Fact(m:GetUnitId())
                if not S.known[key] then table.insert(S.keys, key) end
                S.known[key] = { x = x, z = z, mass = f.mass, tech = f.tech }
            end
        end
    end
    local kept = {}
    for _, key in S.keys do
        if there[key] then
            table.insert(kept, key)
        else
            local k = S.known[key]
            S.known[key] = nil
            for _, m in over do
                if Dist(m.x, m.z, k.x, k.z) <= R19K.killR then
                    k.tick = st.tick
                    table.insert(S.kills, k)
                    S.nKills = S.nKills + 1
                    break
                end
            end
        end
    end
    S.keys = kept
    while S.kills[1] and st.tick - S.kills[1].tick > R19K.killAge do table.remove(S.kills, 1) end
    if st.massRatio > R19K.richAt then S.richFrom = S.richFrom or st.tick else S.richFrom = nil end
    S.rich = S.richFrom and st.tick - S.richFrom >= R19K.richFor or false
    return S
end

-- the least tier of anti-air worth its mass against what they fly
function R19Tier(S)
    return S.tech >= 2 and 2 or 1
end

-- (a turret of tier 1 only where they bomb with tier 1: two built at 9:00 as the floor were worth nothing at 11:30, when
-- their first gunships came, lab games Rx2M777 to M1177)
function R19TurretTier(S)
    if S.tech < 2 and S.hit >= 180 then return 1 end
    return 2
end

function R19MassOf(st, cat, tier)
    local m, n = 0, 0
    for _, u in (st.brain:GetListOfUnits(cat, false) or {}) do
        if not Gone(u) then
            local f = Fact(u:GetUnitId())
            if f.tech >= tier then m, n = m + f.mass, n + 1 end
        end
    end
    return m, n
end

-- the next anti-air turrets' places, the best first: the seat's two, then the extractors of tier 2 and up (any, where
-- their aircraft lately killed one) by the mass one turret covers there, then more at the seat by what they fly. The best
-- extractor and the seat are both given: the board sends nobody where the way is not safe, and one such place held the
-- whole budget from 16:33 to 24:40 (lab game RwM777, 1,200 mass standing against 3,383 wanted)
function R19Places(st, S)
    local tier = R19TurretTier(S)
    local aa = {}
    for _, u in (st.brain:GetListOfUnits(st.cats.antiAir, false) or {}) do
        if not Gone(u) and Fact(u:GetUnitId()).tech >= tier then
            local x, z = PosOf(u)
            table.insert(aa, { x = x, z = z })
        end
    end
    for _, j in S.jobs do table.insert(aa, j) end
    local function Have(x, z, r)
        local n = 0
        for _, a in aa do if Dist(a.x, a.z, x, z) <= r then n = n + 1 end end
        return n
    end
    local function Bad(x, z)
        for _, b in S.bad do if b.untilTick > st.tick and Dist(b.x, b.z, x, z) < 20 then return true end end
        return false
    end
    local out = {}
    -- (one begun and left: finished first, 656,172 stood at 94% from 15:07 on, lab game RZaM777)
    for _, u in (st.brain:GetListOfUnits(st.cats.antiAir, false) or {}) do
        if not out[1] and not Gone(u) and u:GetFractionComplete() < 1 and Fact(u:GetUnitId()).tech >= tier then
            local x, z = PosOf(u)
            local held = Bad(x, z)
            for _, j in S.jobs do if Dist(j.x, j.z, x, z) <= 2 then held = true end end
            if not held and (Dist(x, z, st.x, st.z) <= R19K.homeR or R19Way(st, x, z)) then table.insert(out, { x = x, z = z, fix = u, seat = true }) end
        end
    end
    local sx, sz = Commander.SeatOf(st)
    local home = Have(sx, sz, R19K.homeR)
    local seatOk = not Bad(sx, sz)
    S.seatHas = home
    if home < R19K.homeN and seatOk then table.insert(out, { x = sx, z = sz, seat = true }) end
    if S.peak > 0 then
        local list = {}
        for _, key in S.keys do
            local k = S.known[key]
            local d = Dist(k.x, k.z, st.x, st.z)
            local hot = 1
            for _, q in S.kills do if Dist(q.x, q.z, k.x, k.z) <= R19K.killR then hot = 3 end end
            if d > R19K.homeR and d <= R19K.far and (k.tech >= 2 or hot > 1) and Have(k.x, k.z, R19K.cover) == 0 and not Bad(k.x, k.z) then
                local v = 0
                for _, key2 in S.keys do
                    local k2 = S.known[key2]
                    if Dist(k2.x, k2.z, k.x, k.z) <= R19K.cover then v = v + k2.mass end
                end
                table.insert(list, { x = k.x, z = k.z, v = v * hot / (d + 100), i = Count(list) })
            end
        end
        table.sort(list, function(a, b)
            if a.v ~= b.v then return a.v > b.v end
            return a.i < b.i
        end)
        -- (the first of the best few with a safe way from home, by the board's own check)
        for i = 1, math.min(R19K.tries, table.getn(list)) do
            local p = list[i]
            if Danger(st, p.x, p.z, 40) <= (st.L.engineerDanger or 80) and R19Way(st, p.x, p.z) then
                table.insert(out, p)
                break
            end
        end
    end
    if home >= R19K.homeN and home < R19K.homeN + math.floor(S.peak / R19K.homePer) and seatOk then table.insert(out, { x = sx, z = sz, seat = true }) end
    return out
end

-- whether an engineer from home may go there (eco/safety.lua's way and place, as the board asks them)
function R19Way(st, x, z)
    if R19K.safety == nil then
        local ok, m = pcall(import, '/moho64ui/reforged/eco/safety.lua')
        R19K.safety = ok and m or false
    end
    if not R19K.safety then return true end
    return R19K.safety.RouteSafe(st, EcoApi, st.x, st.z, x, z) and R19K.safety.Safe(st, EcoApi, x, z, false) and true or false
end

function R19Leave(st, S, x, z, ticks)
    table.insert(S.bad, { x = x, z = z, untilTick = st.tick + ticks })
    if Count(S.bad) > 12 then table.remove(S.bad, 1) end
end

-- a turret's engineer is off it: built, or its place is left alone, longer each time it fails (seven orders within 8 of
-- one place 254 from home in 93 s and none of them built, lab game RwM777; at home a third of the time)
function R19Ended(st, S, j)
    local frac = 0
    for _, u in (st.brain:GetListOfUnits(st.cats.antiAir, false) or {}) do
        if not Gone(u) then
            local x, z = PosOf(u)
            if Dist(x, z, j.x, j.z) <= 2 then frac = math.max(frac, u:GetFractionComplete()) end
        end
    end
    if frac >= 1 then S.built = (S.built or 0) + 1 return end
    local e, why = j.eng, 'taken off it'
    if Gone(e) then why = 'dead' elseif e.EcoRunUntil and e.EcoRunUntil > st.tick then why = 'ran' end
    -- (never begun by one alive and not run: it stood 10 to 15 off, shut out by our own buildings, and fourteen went to the
    -- same spot from 10:40 to 36:22, lab game RZ13: another spot at once)
    if frac <= 0 and why == 'taken off it' then
        table.insert(S.spots, { x = j.x, z = j.z, untilTick = st.tick + R19K.spot })
        if Count(S.spots) > 24 then table.remove(S.spots, 1) end
    end
    S.fails = S.fails or {}
    local f
    for _, q in S.fails do if Dist(q.x, q.z, j.x, j.z) < 20 then f = q end end
    if not f then
        f = { x = j.x, z = j.z, n = 0 }
        table.insert(S.fails, f)
    end
    f.n = f.n + 1
    local base = Dist(j.x, j.z, st.x, st.z) <= R19K.homeR and R19K.failHome or R19K.fail
    -- (begun, and its engineer neither dead nor run: the next one may go at once)
    if why == 'taken off it' and (frac > 0 or f.n < 4) then base = 0 else R19Leave(st, S, j.x, j.z, base * math.min(4, f.n)) end
    S.lostJobs = (S.lostJobs or 0) + 1
    if S.lostJobs <= 40 then
        LOG(string.format('Reforged air army %d: %s: anti-air at %.0f,%.0f not built (%.0f%%, engineer %s), time %d; left alone %.0f s',
            st.index, R6T(st.tick), j.x, j.z, frac * 100, why, f.n, base * math.min(4, f.n) / 10))
    end
end

-- the anti-air budget: what is wanted and what stands, in mass
function R19Budget(st, S)
    if S.budTick == st.tick then return S.want, S.have, S.made end
    local made = 0
    for _, name in { 'Economy_TotalProduced_Mass', 'Economy_Reclaimed_Mass' } do
        local ok, stat = pcall(st.brain.GetArmyStat, st.brain, name, 0)
        if ok and stat and stat.Value then made = made + stat.Value end
    end
    local want = math.min(math.max(S.peak > 0 and R19K.floor or 0, R19K.share * S.peak), (S.peak > R19K.high and R19K.mostHigh or R19K.most) * made)
    if S.peak <= 0 and st.L.r15Small and st.r15m and st.r15m.small then want = 0 end
    local have, tier = 0, R19TurretTier(S)
    for _, u in (st.brain:GetListOfUnits(st.cats.antiAir, false) or {}) do
        if not Gone(u) and Fact(u:GetUnitId()).tech >= tier then have = have + Fact(u:GetUnitId()).mass * u:GetFractionComplete() end
    end
    S.budTick, S.want, S.have, S.made = st.tick, want, have, made
    return want, have, made
end

-- (the older rules' anti-air, KeepBuilds, PostAt and R13Want: only while the budget has room, and none under the tier
-- that counts: 16 of 19 turrets at 39:20 were theirs of tier 1, 3,600 mass against 600 wanted, lab game RwN777)
function R19Old(st, kind, id)
    if kind ~= 'antiAir' or not st.L.r19AntiAir then return true end
    local S = R19See(st)
    local want, have = R19Budget(st, S)
    return Fact(id).tech >= R19TurretTier(S) and have < want
end

-- (eco/defence.lua) the turrets under way and the next one: { key, x, z, tier, n }
function R19Jobs(st)
    local S = R19See(st)
    if st.tick < R19K.early or (st.tick < R19K.from and S.hit < 200) then return {} end
    local out, kept, lost = {}, {}, {}
    for _, j in S.jobs do
        local e = j.eng
        if not Gone(e) and e.EcoJob and e.EcoJob.key == j.key and st.tick - j.tick < R19K.jobAge
            and (not j.by or st.tick < j.by or e:IsUnitState('Building') or e:IsUnitState('Repairing')) or st.tick - j.tick < 10 then
            table.insert(kept, j)
            table.insert(out, j)
        else
            table.insert(lost, j)
        end
    end
    S.jobs = kept
    for _, j in lost do R19Ended(st, S, j) end
    local want, have, made = R19Budget(st, S)
    local n = Count(kept)
    if n >= (S.peak > R19K.high and R19K.hands or 1) or st.tick < (S.restTill or 0) then return out end
    local room = have + 300 * n < want
    -- (the seat's two whatever the share, once something that hits the ground flies: the second came at 12:10 to 16:33 in
    -- five games of five, the first had used up the floor, lab games RwM777 to M1177)
    local seat = S.hit > 0 and have < R19K.most * made
    for _, p in ((room or seat) and R19Places(st, S) or {}) do
        if room or p.fix or (seat and p.seat and S.seatHas < R19K.homeN) then
            -- (offered this long and nobody could go: the next)
            local o = p.seat and 'oSeat' or 'oOut'
            local q = S[o]
            if not q or Dist(q.x, q.z, p.x, p.z) > 5 or st.tick - q.last > 60 then
                q = { x = p.x, z = p.z, tick = st.tick }
                S[o] = q
            end
            q.last = st.tick
            if not p.seat and st.tick - q.tick > R19K.offer and R19Hands(st, S) then
                R19Leave(st, S, p.x, p.z, R19K.fail)
                S.waited = (S.waited or 0) + 1
                S[o] = nil
            else
                S.nJob = S.nJob + 1
                table.insert(out, { key = 'def:air:' .. S.nJob, x = p.x, z = p.z, tier = R19TurretTier(S), new = true, fix = p.fix })
            end
        end
    end
    return out
end

-- an engineer of the turret's tier with nothing the board gave it
function R19Hands(st, S)
    local tier = R19TurretTier(S)
    for _, e in (st.engineers or {}) do
        if not Gone(e) and e ~= st.acu and Fact(e:GetUnitId()).tech >= tier and (not e.EcoJob or e.EcoJob.spare)
            and not (e.EcoRunUntil and e.EcoRunUntil > st.tick) then return true end
    end
    return false
end

-- a free spot by the place, none of those an engineer could not get to: rings round it, then round points 14 and 28 off
function R19Spot(st, S, id, x, z)
    for i = 0, 16 do
        local cx, cz = x, z
        if i > 0 then
            local a, r = math.mod(i - 1, 8) * math.pi / 4, i > 8 and 28 or 14
            cx, cz = x + math.cos(a) * r, z + math.sin(a) * r
        end
        local px, pz = FindPlace(st, id, cx, cz, 1, 7)
        if px then
            local ok = Dist(px, pz, x, z) <= R19K.homeR
            for _, q in S.spots do if q.untilTick > st.tick and Dist(q.x, q.z, px, pz) < 8 then ok = false end end
            if ok then return px, pz end
        end
        if not S.spots[1] then return nil end
    end
    return nil
end

-- (the job's start: the best anti-air this engineer builds, by the place)
function R19Turret(st, eng, j)
    local S = R19See(st)
    if j.fix then
        if Gone(j.fix) or j.fix:GetFractionComplete() >= 1 then return false end
        IssueRepair({ eng }, j.fix)
        eng.ReforgedJob = { kind = 'r13def', tick = st.tick, id = j.fix:GetUnitId(), x = j.x, z = j.z }
        table.insert(S.jobs, { key = j.key, x = j.x, z = j.z, tier = j.tier, tick = st.tick, eng = eng })
        S.sent = S.sent + 1
        return true
    end
    local id = Best(st, eng, 'antiAir')
    -- (tier 3, 800 mass, only once their tier 3 flies: two at 14:07 and 16:06 against 280 to 730 mass, lab game RZd2)
    if id and Fact(id).tech > 2 and S.tech < 3 then
        for _, c in Choices(st, eng, 'antiAir') do if Fact(c).tech == 2 then id = c break end end
    end
    if id and Fact(id).tech >= j.tier then
        local px, pz = R19Spot(st, S, id, j.x, j.z)
        if px and Build(st, eng, 'r13def', id, px, pz, 500) then
            local ex, ez = PosOf(eng)
            table.insert(S.jobs, { key = j.key, x = px, z = pz, tier = j.tier, tick = st.tick, eng = eng, by = st.tick + R19K.begin + R19K.walk * Dist(ex, ez, px, pz) })
            S.sent = S.sent + 1
            LOG(string.format('Reforged air army %d: %s: anti-air %s at %.0f,%.0f, %.0f from home (wanted %.0f mass, standing %.0f; their air %.0f)',
                st.index, R6T(st.tick), id, px, pz, Dist(px, pz, st.x, st.z), S.want or 0, S.have or 0, S.peak))
            return true
        end
    end
    S.restTill = st.tick + R19K.rest
    R19Leave(st, S, j.x, j.z, R19K.bad)
    return false
end

-- (Factories, a land factory's turn) mobile anti-air by their aircraft remembered, every other turn at most while short;
-- the tier-1 kind only until their first tier-2 aircraft
function R19MobileAA(st, f, tech, orders)
    local S = R19See(st)
    if st.tick < R19K.maFrom or tech < R19Tier(S) then return false end
    if S.maTick ~= st.tick then
        S.maTick = st.tick
        S.maHave = R19MassOf(st, st.cats.mobileAA, R19Tier(S))
        local army = R19MassOf(st, st.cats.landArmy, 1)
        S.maWant = math.min(math.max(R19K.maFloor, R19K.maShare * S.peak), math.max(R19K.maLeast, R19K.maMost * army))
        if S.peak <= 0 and st.L.r15Small and st.r15m and st.r15m.small then S.maWant = 0 end
    end
    -- (round 28, cover.lua: tier-2 flak in step with the army, from a tier-2 factory, before their gunships come)
    if st.L.r28Cover and tech >= 2 then
        local C = import('/moho64ui/reforged/cover.lua')
        if C.On(st) then
            if S.r28Tick ~= st.tick then
                S.r28Tick, S.r28Have = st.tick, R19MassOf(st, st.cats.mobileAA, 2)
                S.r28Want = C.Want(st, R19MassOf(st, st.cats.landArmy - st.cats.mobileAA, 1), R19Tier(S))
            end
            if S.r28Have < S.r28Want then
                for _, c in Choices(st, f, 'mobileAA') do
                    if Fact(c).tech == 2 then
                        IssueBuildFactory({ f }, c, 1)
                        st.spent.army = (st.spent.army or 0) + Fact(c).mass
                        S.r28Have, S.maHave = S.r28Have + Fact(c).mass, S.maHave + Fact(c).mass
                        C.Made(st)
                        return true
                    end
                end
            end
        end
    end
    -- (every turn while under half of it stands, else every other)
    if S.maHave >= S.maWant or (S.maHave * 2 >= S.maWant and math.mod(orders, 2) ~= 0) then return false end
    -- (the tier-2 flak also from a tier-3 factory: one tier-3 Cougar, 600 mass, lost to 4 gunships it killed one of,
    -- three flak, 480, killed 6 for one, lab games Rarena2, Rarena3)
    local id
    for _, c in Choices(st, f, 'mobileAA') do
        if Fact(c).tech == 2 or not id then id = c end
        if Fact(c).tech == 2 then break end
    end
    if not id or Fact(id).tech < R19Tier(S) then return false end
    IssueBuildFactory({ f }, id, 1)
    st.spent.army = (st.spent.army or 0) + Fact(id).mass
    S.maHave = S.maHave + Fact(id).mass
    return true
end

-- mobile anti-air out where their aircraft are: groups of three by our dearest extractors, first by those near where one
-- was lately lost to aircraft; a third of it, two at least, stays at home. (Pits, lab game Rarena2: three tier-2 flak, 480
-- mass, kill six tier-2 gunships, 1,620, and lose one; six kill two Restorers, 2,400. Against M28 all of it stood within
-- 28 of home while the extractors 100 to 250 out fell to aircraft, lab game VA8.) A group goes home when a ground
-- force comes that it cannot stand against, or when no extractor of ours is left there
function R19Posts(st)
    local S = R19See(st)
    if not (st.cmd and st.cmd.T) then return end
    S.posts = S.posts or {}
    local tier = R19Tier(S)
    local free, n = {}, 0
    for _, u in (st.brain:GetListOfUnits(st.cats.mobileAA, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() == 1 and not u.R15Duel and Fact(u:GetUnitId()).tech >= tier then
            n = n + 1
            if not u.R19Post and not u.R28Cover then table.insert(free, u) end
        end
    end
    local function Extractors(x, z, r)
        local v = 0
        for _, key in S.keys do
            local k = S.known[key]
            if Dist(k.x, k.z, x, z) <= r then v = v + k.mass end
        end
        return v
    end
    local kept = {}
    for _, p in S.posts do
        p.units = Alive(p.units)
        local why
        if not p.units[1] then why = 'dead'
        elseif Extractors(p.x, p.z, 40) <= 0 then why = 'nothing left there'
        elseif Danger(st, p.x, p.z, 45) > R19K.postDanger then why = 'a ground force' end
        if why then
            S.postEnds = S.postEnds or {}
            table.insert(S.shun, { x = p.x, z = p.z, untilTick = st.tick + R19K.postRest })
            if Count(S.shun) > 12 then table.remove(S.shun, 1) end
            S.postEnds[why] = (S.postEnds[why] or 0) + 1
            for _, u in p.units do u.R19Post, u.ReforgedGuard = nil, nil end
            if p.units[1] then
                IssueClearCommands(p.units)
                IssueMove(p.units, Ground(st.gx, st.gz))
            end
        else
            table.insert(kept, p)
            -- (back to its place: the hold's rule (command.lua R10Hold) moves every land unit out of a reach it stands in)
            if st.tick - (p.told or 0) >= 100 then
                p.told = st.tick
                local off = {}
                for _, u in p.units do
                    local ux, uz = PosOf(u)
                    if Dist(ux, uz, p.x, p.z) > 20 then table.insert(off, u) end
                end
                if off[1] then
                    IssueClearCommands(off)
                    IssueMove(off, Ground(p.x + 3, p.z + 3))
                end
            end
        end
    end
    S.posts = kept
    if S.peak <= 0 or st.tick - (S.postTick or 0) < 50 then return end
    -- (groups of six, three at most, once their tier-3 aircraft fly: six flak kill two Restorers, eight lost to four)
    local each, most = R19K.postN, R19K.posts
    if S.tech >= 3 then each, most = 2 * each, math.floor(most / 2) end
    S.postTick = st.tick
    local spare = Count(free) - math.max(2, math.ceil(n / 3))
    if st.L.r28Cover and import('/moho64ui/reforged/cover.lua').On(st) then spare = Count(free) - import('/moho64ui/reforged/cover.lua').Home(n) end
    if spare < 1 then return end
    local function Take(x, z, count)
        local got = {}
        while Count(got) < count do
            local b, bd
            for i, u in ipairs(free) do
                local ux, uz = PosOf(u)
                local d = Dist(ux, uz, x, z)
                if not bd or d < bd then b, bd = i, d end
            end
            if not b then break end
            local u = free[b]
            table.remove(free, b)
            table.insert(got, u)
        end
        return got
    end
    -- (a group short of its three first)
    for _, p in S.posts do
        if spare >= 1 and Count(p.units) < each then
            local u = Take(p.x, p.z, 1)[1]
            if u then
                spare = spare - 1
                u.R19Post, u.ReforgedGuard = true, 'r19'   -- (ReforgedGuard: command.lua leaves it out of the body)
                table.insert(p.units, u)
                IssueClearCommands({ u })
                IssueMove({ u }, Ground(p.x, p.z))
            end
        end
    end
    if spare < each or Count(S.posts) >= most then return end
    local best, bestV
    for _, key in S.keys do
        local k = S.known[key]
        local d = Dist(k.x, k.z, st.x, st.z)
        local ok = d > 60 and d <= R19K.postFar
        for _, p in S.posts do if Dist(p.x, p.z, k.x, k.z) < R19K.postR then ok = false end end
        for _, b in S.shun do if b.untilTick > st.tick and Dist(b.x, b.z, k.x, k.z) < 40 then ok = false end end
        if ok then
            local hot = 1
            for _, q in S.kills do if Dist(q.x, q.z, k.x, k.z) <= R19K.killR * 1.5 then hot = 3 end end
            local v = Extractors(k.x, k.z, 35) * hot / (d + 150)
            if ((not bestV) or v > bestV) and Danger(st, k.x, k.z, 45) <= 80 and Threat.Along(st.cmd.T, { 'land', 'guns' }, st.x, st.z, k.x, k.z, 30) <= R19K.postDanger then
                best, bestV = k, v
            end
        end
    end
    if not best then return end
    local units = Take(best.x, best.z, each)
    for _, u in units do u.R19Post, u.ReforgedGuard = true, 'r19' end
    table.insert(S.posts, { x = best.x, z = best.z, units = units, tick = st.tick })
    S.postN = (S.postN or 0) + 1
    IssueClearCommands(units)
    IssueMove(units, Ground(best.x + 3, best.z + 3))
end

-- (Factories, an air factory's turn) true: ordered, or it waits
function R19AirOrder(st, f)
    local S = R19See(st)
    local L = st.L
    if S.aoTick ~= st.tick then
        S.aoTick = st.tick
        S.fMass, S.fN = R19MassOf(st, st.cats.fighter, 1)
        S.sMass, S.sN = R19MassOf(st, st.cats.striker, 1)
        local _, _, made = R19Budget(st, S)
        S.fWant = math.min(R19K.fightShare * S.fight + R19K.hitShare * S.hit, R19K.fightMost * made)
        -- (no interceptors beyond the floor once their tier-3 fighters fly: 28 of them went to 10 in half a minute at 19:30
        -- and killed nothing, lab game Rx2M977)
        local top = Best(st, f, 'fighter')
        if S.asf and st.tick - S.asf <= 3000 and top and Fact(top).tech < 2 then S.fWant = 0 end
        -- (and more than the floor only on an income that spares them: against M28, 100 to 170 a second, up to 40 of them
        -- killed 100 mass a game; against LOUD, 200 and more at 15:00, they paid: its losses to our air 1,185 and 3,570
        -- without them, 8,040 and 19,107 with, seeds 777 and 877, lab games RyL, RwL)
        if (st.massInSlow or 0) < R19K.fightFrom then
            S.fWant = 0
        end
        -- (mass to spare: more of them, one each R19K.richEvery)
        if S.rich and st.tick - (S.richTick or 0) >= R19K.richEvery then
            S.richTick, S.extra = st.tick, math.min(R19K.richMax, S.extra + 1)
        elseif not S.rich then S.extra = 0 end
    end
    if L.r57Sky and import('/moho64ui/reforged/eco/sky.lua').On(st) then   -- (round 57: tier-3 fighters against theirs)
        local done = import('/moho64ui/reforged/eco/sky.lua').Order(st, EcoApi, f, S, S.made or 0)
        if done ~= nil then return done end
    end
    if L.r19Fighters then
        local id = Best(st, f, 'fighter')
        -- (round 61, r61Wing; off: the first interceptors before the first bomber, seen or not. 12 games against M28AI: a third of the
        -- engineers lost to 10:00, four a game, fell to single tier-1 bombers, and our air factory's first three aircraft were bombers)
        if L.r61Wing and id and st.tick < 7200 and S.fN < (L.r61_first or 2) and Order(st, f, 'fighter') then
            S.fN, S.fMass = S.fN + 1, S.fMass + Fact(id).mass
            return true
        end
        if id and (S.fN < R19K.fightFloor + S.extra or S.fMass < S.fWant) and (S.peak > 0 or S.sN >= (L.strikeSize or 3) * 2) and Order(st, f, 'fighter') then
            S.fN, S.fMass = S.fN + 1, S.fMass + Fact(id).mass
            return true
        end
        -- (no bombers into an air that is theirs: they died within two minutes and held the factory's turns)
        if S.fight > 0.5 * S.fMass and S.fight >= 200 then return true end
    end
    return false
end

-- their anti-air on the ground known near a place (their fighters are the wing's own count)
function R19Guns(st, x, z, r)
    local s = 0
    for _, m in Threat.Near(st.cmd.T, 'aa', x, z, r) do
        if not m.air then s = s + m.aa * (m.hp or 1) end
    end
    return s
end

-- (round 61, r61Wing) is one of our engineers this near, no farther from home than the wing goes?
function R61Hands(st, x, z)
    if st.tick > 9000 or Dist(x, z, st.x, st.z) > R19K.reach * 1.5 then return false end
    for _, e in (st.engineers or {}) do
        if not Gone(e) then
            local ex, ez = PosOf(e)
            if Dist(ex, ez, x, z) <= 50 then return true end
        end
    end
    return false
end

-- the fighters as one wing: onto the aircraft of theirs over our ground worth most (what hits our extractors first)
-- where the wing is R19K.odds times what flies there and little anti-air stands under it; else its round over the base
function R19Wing(st)
    local S = R19See(st)
    if not (st.cmd and st.cmd.T) then return end
    local T = st.cmd.T
    local wing, ours = {}, 0
    for _, u in (st.brain:GetListOfUnits(st.cats.fightAir, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() == 1 and not u.R22Escort then
            table.insert(wing, u)
            ours = ours + Fact(u:GetUnitId()).mass * R19Kind(u:GetUnitId()).risk * u:GetHealth() / math.max(1, u:GetMaxHealth())
        end
    end
    if not wing[1] then S.goal = nil return end
    local wx, wz = Center(wing)
    local seen = {}
    for _, id in T.order do
        local m = T.mem[id]
        if m.air and m.mobile and st.tick - m.tick <= R19K.fresh then table.insert(seen, m) end
    end
    -- (by squares of R19K.group: each aircraft over our ground looks at the nine round it, not at all that were seen, whose
    -- number squared it was: 40,000 looks a step with 200 bombers over the base)
    local grid, g0 = {}, R19K.group
    for _, m in seen do
        local key = math.floor(m.x / g0) * 1000 + math.floor(m.z / g0)
        if not grid[key] then grid[key] = {} end
        table.insert(grid[key], m)
    end
    local best, bestV
    local sky = st.L.r57Sky and import('/moho64ui/reforged/eco/sky.lua')
    if sky and not sky.On(st) then sky = nil end
    for _, m in seen do
        local over = Dist(m.x, m.z, st.x, st.z) <= R19K.homeR * 2.5 or (sky and sky.Over(st, EcoApi, m.x, m.z))   -- (round 57: or the army)
        if not over and (Dist(m.x, m.z, st.x, st.z) <= R19K.reach * 1.5 or st.isle and st.isle.air) then   -- (round 22: over any extractor of ours when the fighters are the army)
            for _, key in S.keys do
                local k = S.known[key]
                if Dist(k.x, k.z, m.x, m.z) <= R19K.mexR then over = true break end
            end
        end
        if not over and st.L.r61Wing then over = R61Hands(st, m.x, m.z) end   -- (round 61: or our engineers on their way)
        if over then
            local fight, hit, risk = 0, 0, 0
            local kx, kz = math.floor(m.x / g0), math.floor(m.z / g0)
            for i = kx - 1, kx + 1 do
                for k = kz - 1, kz + 1 do
                    for _, o in (grid[i * 1000 + k] or {}) do
                        if Dist(o.x, o.z, m.x, m.z) <= g0 then
                            risk = risk + o.air * (o.hp or 1) * R19Kind(o.uid).risk
                            if R19Kind(o.uid).fighter then fight = fight + o.air * (o.hp or 1) else hit = hit + o.air * (o.hp or 1) end
                        end
                    end
                end
            end
            if ours >= R19K.odds * risk then
                local v = (2 * hit + 0.5 * fight) / (Dist(m.x, m.z, wx, wz) + 80)
                if ((not bestV) or v > bestV) and R19Guns(st, m.x, m.z, R19K.aaR) <= R19K.aaFree + R19K.aaPer * ours then best, bestV = m, v end
            end
        end
    end
    if best then
        local g = S.goal
        if not g or Dist(best.x, best.z, g.x, g.z) > 25 or st.tick - g.tick >= 60 then
            if not g then S.sorties = (S.sorties or 0) + 1 end
            S.goal = { x = best.x, z = best.z, tick = st.tick }
            for _, u in wing do u.ReforgedPatrol, u.R11Yard = nil, nil end
            IssueClearCommands(wing)
            IssueAggressiveMove(wing, Ground(best.x, best.z))
        end
        return
    end
    -- (round 22, isle.lua: the wing keeps on to where they were seen, and waits where extractors were lost, not over the base:
    -- seen for five seconds, 600 away, it turned back each time)
    local cx, cz = st.x, st.z
    if st.isle and st.isle.air then
        local I = import('/moho64ui/reforged/isle.lua')
        if S.goal and st.tick - S.goal.tick < I.K.wingOn then return end
        local moved
        cx, cz, moved = I.Station(st, R19Guns)
        if moved then for _, u in wing do u.ReforgedPatrol = nil end end
    end
    if sky then   -- (round 57: it waits over the army once their tier-3 aircraft are known)
        local moved
        cx, cz, moved = sky.Post(st, EcoApi)
        if moved then for _, u in wing do u.ReforgedPatrol = nil end end
    end
    S.goal = nil
    -- (nothing to fight: the round over the base, each given it once)
    local r = 40
    for _, u in wing do
        if not u.ReforgedPatrol then
            u.ReforgedPatrol = true
            IssueClearCommands({ u })
            IssueMove({ u }, Ground(cx, cz))
            for _, c in { { r, r }, { -r, r }, { -r, -r }, { r, -r } } do
                IssuePatrol({ u }, Ground(math.max(8, math.min(st.mapW - 8, cx + c[1])), math.max(8, math.min(st.mapH - 8, cz + c[2]))))
            end
        end
    end
end

-- the minute line
function R19Say(st)
    local S = R19See(st)
    if st.tick - (S.said or -9999) < 600 then return end
    S.said = st.tick
    local fm, fn = R19MassOf(st, st.cats.fightAir, 1)
    local sm, sn = R19MassOf(st, st.cats.strikeAir, 1)
    local mm, mn = R19MassOf(st, st.cats.mobileAA, 1)
    local tm, tn = R19MassOf(st, st.cats.antiAir, 1)
    local at, ends = 0, S.postEnds or {}
    for _, p in (S.posts or {}) do
        for _, u in p.units do
            if not Gone(u) then
                local ux, uz = PosOf(u)
                if Dist(ux, uz, p.x, p.z) <= 25 then at = at + 1 end
            end
        end
    end
    LOG(string.format('Reforged air army %d: %s: their air now %.0f, most %.0f (fighters %.0f, tier %d); extractors lost to it %d; ours: fighters %d (%.0f, wanted %.0f), sorties %d, bombers %d (%.0f); mobile anti-air %d (%.0f, wanted %.0f), turrets %d (%.0f, wanted %.0f), sent %d, built %d, not built %d, waited for %d; groups out %d with %d at their place, begun %d (ends: dead %d, nothing left %d, ground force %d); rich %s',
        st.index, R6T(st.tick), S.now or 0, S.peak, S.fight, S.tech, S.nKills, fn, fm, S.fWant or 0, S.sorties or 0, sn, sm, mn, mm, S.maWant or 0, tn, tm, S.want or 0, S.sent, S.built or 0, S.lostJobs or 0, S.waited or 0, Count(S.posts or {}), at, S.postN or 0, ends.dead or 0, ends['nothing left there'] or 0, ends['a ground force'] or 0, S.rich and 'yes' or 'no')
        .. (st.L.r57Sky and string.format('; sky: tier-3 fighters %d (%.0f), made %d, air factories tier %d', S.r57N or 0, S.r57Mass or 0, S.r57Made or 0, st.airTech or 0) or ''))
end

local function Army(st)
    R6OutTrack(st)
    if st.L.r19AntiAir or st.L.r19Fighters then R19Say(st) end
    if st.isle and st.isle.on then import('/moho64ui/reforged/isle.lua').Status(st, EcoApi) end
    if st.isle and st.isle.on and st.L.r22IsleNuke then import('/moho64ui/reforged/isle.lua').Nuke(st, EcoApi) end
    if st.L.r19AntiAir then
        -- (round 28: the army's escort first, home and the outer extractors have the rest)
        if st.L.r28Cover and import('/moho64ui/reforged/cover.lua').On(st) then import('/moho64ui/reforged/cover.lua').Step(st, EcoApi, R19Tier(R19See(st))) end
        R19Posts(st)
    end
    -- (round 11, N1 / M1: what is seen of their ships and missiles, the fighters on the yards, the lines; R11Step)
    if st.L.r11Navy or st.L.r11Tmd then R11Step(st) end
    Navy(st)
    R6Guards(st)
    if st.L.push then
        Push(st)
        if st.push and st.push.active then
            Fighters(st)
            Scouts(st)
            return
        end
    end
    if st.L.raid then
        Collect(st, st.cats.landArmy, 'pool')
        Raiders(st)
    end
    if st.L.core then
        -- (the land army is command.lua's; the air as before)
    else
        if st.L.hunt and Fields then Hunt(st) end
        Waves(st, st.cats.landArmy, 'pool', 'groups', 'wave', false)
        -- (2026-12-06, the AI matrix: the lower levels' ships in waves as the land army, a wave at most navalWave + 4)
        if st.L.navalCap then
            st.navalWave = math.min(st.navalWave, (st.L.navalWave or 4) + 4)
            Waves(st, st.cats.navy - categories.LAND, 'navalPool', 'navalGroups', 'navalWave', false)
        end
    end
    if st.isle and st.isle.air and st.L.r22IsleAir then import('/moho64ui/reforged/isle.lua').Air(st, EcoApi)
    elseif st.L.strike and Fields then Strike(st) else Waves(st, st.cats.strikeAir, 'airPool', 'airGroups', 'airWave', true) end
    Fighters(st)
    Scouts(st)
end

-- ---------------------------------------------------------------------------------------------------------------
-- the loop

-- (adjacency's count, flag `adj`: the bonuses the game has put on our own buildings, by the buffs' names; its
-- scripts keep each in unit.Buffs.BuffTable[type][name] with a Count of the buildings giving it)
local function AdjStacks(u, pat)
    local n = 0
    local bt = u.Buffs and u.Buffs.BuffTable
    if type(bt) ~= 'table' then return 0 end
    for _, byName in bt do
        if type(byName) == 'table' then
            for name, d in byName do
                if type(name) == 'string' and string.find(name, pat) and type(d) == 'table' then n = n + (d.Count or 1) end
            end
        end
    end
    return n
end
local function AdjReport(st)
    local facWith, facAll, facB = 0, 0, 0
    for _, f in st.factories do
        if not Gone(f) and f:GetFractionComplete() == 1 then
            facAll = facAll + 1
            local b = AdjStacks(f, 'PowerEnergyBuildBonus')
            if b > 0 then facWith, facB = facWith + 1, facB + b end
        end
    end
    local mexWith, mexAll, mexB = 0, 0, 0
    for _, m in st.mexes do
        if not Gone(m) and m:GetFractionComplete() == 1 and Fact(m:GetUnitId()).tech >= 2 then
            mexAll = mexAll + 1
            local b = AdjStacks(m, 'MassStorage')
            if b > 0 then mexWith, mexB = mexWith + 1, mexB + b end
        end
    end
    local genWith, genB, touching = 0, 0, 0
    for _, g in (st.brain:GetListOfUnits(categories.STRUCTURE * categories.ENERGYPRODUCTION, false) or {}) do
        if not Gone(g) and g:GetFractionComplete() == 1 then
            local b = AdjStacks(g, 'EnergyStorage')
            if b > 0 then genWith, genB = genWith + 1, genB + b end
            -- (by position: a generator whose square touches a factory's along a side)
            local gx, gz = PosOf(g)
            local gs = Fact(g:GetUnitId()).size
            for _, f in st.factories do
                if not Gone(f) and f:GetFractionComplete() == 1 then
                    local fx, fz = PosOf(f)
                    local fs = Fact(f:GetUnitId()).size
                    local h, w = (fs + gs) / 2, math.abs(fs - gs) / 2 + 0.01
                    if (math.abs(math.abs(gx - fx) - h) < 0.6 and math.abs(gz - fz) <= w) or (math.abs(math.abs(gz - fz) - h) < 0.6 and math.abs(gx - fx) <= w) then
                        touching = touching + 1
                    end
                end
            end
        end
    end
    st.adjTouching = touching
    -- (every adjacency bonus on our buildings, by the game's own lists, whatever the scripts name them)
    if not st.adjNameSet then
        local set = {}
        if AdjListsMod == nil then
            local ok, m = pcall(import, '/lua/sim/AdjacencyBuffs.lua')
            AdjListsMod = ok and type(m) == 'table' and m or false
        end
        if AdjListsMod then
            for _, names in AdjListsMod do
                if type(names) == 'table' then
                    for _, n in names do if type(n) == 'string' then set[n] = true end end
                end
            end
        end
        st.adjNameSet = set
    end
    local total = 0
    for _, t in AdjStructures(st) do
        local bt = t.u.Buffs and t.u.Buffs.BuffTable
        if type(bt) == 'table' then
            for _, byName in bt do
                if type(byName) == 'table' then
                    for name, d in byName do
                        if st.adjNameSet[name] and type(d) == 'table' then total = total + (d.Count or 1) end
                    end
                end
            end
        end
    end
    st.adjTotal = total
    LOG(string.format("Reforged AI: army %d adjacency at %d:%02d: factories with generators touching %d of %d (%d bonuses), tier-2+ extractors with storage %d of %d (%d storages), generators with energy storage %d (%d); orders: generators by factories %d, mass storages %d, energy storages by generators %d; generators standing against a factory by position %d; places chosen by their worth %d (%.1f mass a second in all); adjacency bonuses on our buildings %d",
        st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), facWith, facAll, facB, mexWith, mexAll, mexB,
        genWith, genB, st.adjPower or 0, st.r6Storages or 0, st.adjEStorage or 0, st.adjTouching or 0, st.adjPlaced or 0, st.adjWorth or 0, st.adjTotal or 0))
    -- [r17-2b] (r17AdjAll's own counts, a line of its own: the line above is the development line's, unchanged)
    if st.L.r17AdjAll then
        LOG(string.format("Reforged AI: army %d r17 adjacency at %d:%02d: generators placed beside our buildings %d; mass storages standing %d (ordered %d, %.1f mass a second of bonus chosen), energy storages standing %d; part-built storages finished %d",
            st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), st.r17AdjGens or 0,
            st.brain:GetCurrentUnits(st.cats.storage), st.r6Storages or 0, st.r17StoreWorth or 0,
            st.brain:GetCurrentUnits(st.cats.estorage), st.r17StoreFinish or 0))
    end
    -- [r17-2b] (r17AdjGuard's counts, a line of its own; the first two under the test global ReforgedR17GuardCount only)
    if st.L.r17AdjGuard then
        LOG(string.format("Reforged AI: army %d r17 guards at %d:%02d: places moved in by the reach %d (from 40 or more out %d), refused for our units on them %d; touching places refused for our units: by a factory or generator %d, eco generators and energy storages %d, mass storage plans %d",
            st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), st.r17GReach or 0, st.r17GReachFar or 0,
            st.r17GClear or 0, st.r17GPow or 0, st.r17GNext or 0, st.r17GStore or 0))
    end
end

local function Status(st)
    local brain = st.brain
    -- [r17-2b] (TEST ONLY: a test game's global ReforgedAdjReport has the count at every level, adjacency on or not; it
    -- reads, it orders nothing: round-17-2b.md's "before" counts of the lower levels)
    if st.L.adj or rawget(_G, 'ReforgedAdjReport') then AdjReport(st) end
    LOG(string.format("Reforged AI: army %d (%s) at %d:%02d: mass +%.1f (%d%%), energy +%.0f (%d%%), %d engineers, %d land + %d air factories (tech %d / %d), %d extractors, %d land army, %d attacks, %d retreats, %d reclaim jobs",
        st.index, st.L.name, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), st.massIn, math.floor(st.massRatio * 100),
        st.energyIn, math.floor(st.energyRatio * 100), Count(st.engineers), st.landFactories, st.airFactories,
        st.landTech, st.airTech, Count(st.mexes), brain:GetCurrentUnits(st.cats.landArmy), st.launches, st.retreats, st.reclaimJobs or 0))
    if st.why then
        local parts = {}
        for k, n in st.why do table.insert(parts, k .. " x" .. n) end
        table.sort(parts)
        LOG("Reforged AI: army " .. st.index .. " refused: " .. table.concat(parts, ", "))
        st.why = nil
    end
    -- [r17-2a] (r17Raid: the raid groups' picks and the steps a pick was held, so far)
    if st.L.r17Raid and (st.r17RaidPicks or 0) > 0 then
        LOG(string.format("Reforged AI: army %d raids: %d groups, %d picks, %d steps held (%d of them by the step's budget)", st.index, Count(st.raids or {}), st.r17RaidPicks or 0, st.r17RaidHeld or 0, st.r17RaidLate or 0))
    end
    if st.L.reclaim then
        local land, air = WantedFactories(st)
        local upgrading = 0
        for _, m in st.mexes do
            if not Gone(m) and m:IsUnitState('Upgrading') then upgrading = upgrading + 1 end
        end
        LOG(string.format("Reforged AI: army %d state: land path %s, factories wanted %d land %d air, energy demand %.0f, mass demand %.0f, %d extractors upgrading, %d props claimed, %d flights, lost %.0f",
            st.index, tostring(st.landPath), land, air, st.energyDemand or 0, st.massAskAvg or 0, upgrading, (function() local n = 0 for _ in st.propClaims do n = n + 1 end return n end)(),
            st.flights or 0, brain:GetArmyStat('Units_MassValue_Lost', 0).Value or 0) .. string.format(", energy +%.0f of %.0f wanted, %d pulled to power", st.energyIn, (st.energyDemand or 0) * 1.3, st.pulled or 0)
            .. (st.L.blueprint and string.format("; blueprint: %d spending jobs, %d strong-point builds, %d leashes, %d tier-2 factory upgrades, %d shore guns; navy: %d naval factories (%d begun), %d ships of %d wanted, %d ordered, %d targets, %d helps; %d extractors queued, %d forward factories, %d anti-air by the naval factories, %d generators by factories, %d expansion factories begun, %d extractor orders, %d reclaimers to extractors (poor fields), site builders %d, site points %d, site factories held by the budget %d; upgrades (D1): on from %s, begun %d, helpers given %d, storage orders %d, tier-2 extractors standing %d; gate (5a): %s, power ahead %d, old rule while short %d, predictions %d off %.1f s on average; engineers' factory %s (%d turns held); power by the rule %d, target %d", st.bpSpent or 0, st.bpStrong or 0, st.bpLeash or 0, st.bpT2Ups or 0, st.bpShore or 0,
                st.navalFactories or 0, st.bpNaval or 0, st.navyCount or 0, st.navyWant or 0, st.navyOrders or 0, st.navyTargets or 0, st.navyHelps or 0, st.mexQueued or 0, st.bpForwardN or 0, st.navalAA or 0, st.r6Adjacent or 0, st.r6Expands or 0, st.mexOrders or 0, st.r6PoorToMex or 0, st.r6SiteBuilders or 0, st.r6SitePoints or 0, st.r6SiteBudget or 0, st.r6UpFrom and string.format('%d:%02d', math.floor(st.r6UpFrom / 600), math.mod(math.floor(st.r6UpFrom / 10), 60)) or '-', st.r6UpBegun or 0, st.r6UpHelpers or 0, st.r6Storages or 0, st.r6T2 or 0, R6GateText(st), st.r6PowerAhead or 0, st.r6GateOld or 0, st.r6PredN or 0, (st.r6PredErr or 0) / math.max(1, st.r6PredN or 0) / 10, (st.bpEngWork == false) and 'on the army' or 'on engineers', st.bpEngStopped or 0, st.gensNeed or 0, st.energyTarget or 0) or ''))
        -- the engineers by job, and the builds under way by kind
        local jobs, idle = {}, 0
        local roles = {}
        for _, e in st.engineers do
            if not Gone(e) then
                local k = e.ReforgedJob and e.ReforgedJob.kind or (e:IsIdleState() and 'idle' or 'none')
                jobs[k] = (jobs[k] or 0) + 1
                if e.ReforgedRole then roles[e.ReforgedRole] = (roles[e.ReforgedRole] or 0) + 1 end
            end
        end
        local parts = {}
        for k, n in jobs do table.insert(parts, k .. " " .. n) end
        table.sort(parts)
        if roles.base or roles.field then table.insert(parts, string.format("(roles: base %d, field %d)", roles.base or 0, roles.field or 0)) end
        -- (round 6 step E: the blueprint's roles)
        do
            local bp = {}
            for _, e in st.engineers do
                if not Gone(e) and e.ReforgedBP then bp[e.ReforgedBP] = (bp[e.ReforgedBP] or 0) + 1 end
            end
            table.insert(parts, string.format("(blueprint roles: reclaim %d, extractors %d, follow %d, fortify %d, outbound %d)", bp.reclaim or 0, bp.mex or 0, bp.follow or 0, bp.fortify or 0, bp.out or 0))
            -- (round 6 step E2: each outbound builder: when it left, arrived at its first cluster, and its first extractor stood)
            if st.L.r6Outbound then
                local ob = {}
                for _, e in st.engineers do
                    if not Gone(e) and e.R6Left then
                        local function T(k) return k and string.format('%d:%02d', math.floor(k / 600), math.mod(math.floor(k / 10), 60)) or '-' end
                        table.insert(ob, string.format('%s %s/%s/%s', tostring(e.R6N), T(e.R6Left), T(e.R6Arrived), T(e.R6First)))
                    end
                end
                table.sort(ob)
                table.insert(parts, '(outbound left/arrived/first: ' .. table.concat(ob, ', ') .. ')')
            end
        end
        -- (bp21: the reclaimers, and how many have another reclaimer within 20: how spread out they are)
        do
            local rec = {}
            for _, e in st.engineers do
                if not Gone(e) and e.ReforgedJob and e.ReforgedJob.kind == 'reclaim' then
                    local x, z = PosOf(e)
                    table.insert(rec, { x = x, z = z })
                end
            end
            local close = 0
            for i, a in rec do
                for j, b in rec do
                    if i ~= j and Dist(a.x, a.z, b.x, b.z) < 20 then close = close + 1 break end
                end
            end
            table.insert(parts, string.format("(reclaimers %d, %d with another within 20)", table.getn(rec), close))
            -- (round 6 step 0: the extractor jobs: walking or building, how old; and the orders so far)
            local mv, bd, ot, ages = 0, 0, 0, {}
            local long = 0
            for _, e in st.engineers do
                local j = e.ReforgedJob
                if not Gone(e) and j and j.kind == 'mex' then
                    if e:IsUnitState('Building') then bd = bd + 1 elseif e:IsUnitState('Moving') then
                        mv = mv + 1
                        if st.tick - (j.tick or st.tick) > 600 then long = long + 1 end
                    else ot = ot + 1 end
                    table.insert(ages, st.tick - (j.tick or st.tick))
                end
            end
            table.sort(ages)
            local dparts = {}
            for k, n in (st.r6DangerBy or {}) do table.insert(dparts, k .. ' ' .. n) end
            table.sort(dparts)
            table.insert(parts, string.format("(extractor jobs: walking %d (over 60 s %d), building %d, other %d, median age %ds; orders so far %d; paired %d, handed on %d; danger by %s)", mv, long, bd, ot,
                math.floor((ages[math.floor((table.getn(ages) + 1) / 2)] or 0) / 10), st.mexOrders or 0, st.r6Paired or 0, st.r6Handoffs or 0, table.concat(dparts, ' ')))
        end
        -- (2026-12-03: the second-tier engineers apart, by role, job and what they are doing: 76 strong-point orders
        -- by 15:00 left no tier-2 gun standing at 16:58, seed 4242 start 1)
        local t2 = {}
        for _, e in st.engineers do
            if not Gone(e) and Fact(e:GetUnitId()).tech >= 2 then
                local k = (e.ReforgedRole or '-') .. '/' .. (e.ReforgedJob and e.ReforgedJob.kind or 'none') .. '/' ..
                    (e:IsUnitState('Building') and 'building' or (e:IsUnitState('Moving') and 'moving' or (e:IsIdleState() and 'idle' or 'other')))
                t2[k] = (t2[k] or 0) + 1
            end
        end
        local t2parts = {}
        for k, n in t2 do table.insert(t2parts, k .. ' ' .. n) end
        table.sort(t2parts)
        if t2parts[1] then table.insert(parts, '[tier 2: ' .. table.concat(t2parts, ', ') .. ']') end
        local res = {}
        for _, r in st.reserved do
            if r.eng and not Gone(r.eng) and r.eng.ReforgedJob == r.job then res[r.kind] = (res[r.kind] or 0) + 1 end
        end
        local rparts = {}
        for k, n in res do table.insert(rparts, k .. " " .. n) end
        table.sort(rparts)
        LOG(string.format("Reforged AI: army %d jobs: %s | under way: %s | outstanding %.0f of budget %.0f", st.index, table.concat(parts, ", "),
            table.concat(rparts, ", "), Outstanding(st), brain:GetEconomyStored('MASS') + st.massIn * 15))
        if st.L.fields then
            local crews, cells = 0, 0
            for _, n in st.cellCrews do
                if n > 0 then crews, cells = crews + n, cells + 1 end
            end
            local hunt = st.hunt and (st.hunt.active and (st.hunt.target and "hunting" or (st.hunt.post and "at the post" or "forward")) or "home") or "off"
            LOG(string.format("Reforged AI: army %d fields: %.0f mass within 320 on our side, %d crews on %d cells, %d on big rocks; the commander %s; %d strikes out",
                st.index, st.fieldMass or 0, crews, cells, (function() local n = 0 for _, k in st.bigCrews do n = n + k end return n end)(), hunt, st.strike and Count(st.strike.groups) or 0))
            -- (where the mass went, as shares: M28's over its first ten minutes, read off its games, run about
            -- engineers 30%, army 25%, factories 12%, upgrades 10%, power 10%, extractors 8%, defences 5%)
            local total = 0
            for _, v in st.spent do total = total + v end
            local parts = {}
            for _, k in { 'engineers', 'army', 'factory', 'upgrades', 'power', 'mex', 'defence', 'guard', 'experimental' } do
                if st.spent[k] then table.insert(parts, string.format("%s %.0f (%d%%)", k, st.spent[k], math.floor(st.spent[k] / math.max(1, total) * 100))) end
            end
            -- (2026-12-03: the other kinds too; at 11:00 a third of the total was in kinds the line left out)
            local listed = { engineers = true, army = true, factory = true, upgrades = true, power = true, mex = true, defence = true, guard = true, experimental = true }
            local others = {}
            for k, v in st.spent do
                if not listed[k] then table.insert(others, { k = k, v = v }) end
            end
            table.sort(others, function(a, b)
                if a.v ~= b.v then return a.v > b.v end
                return a.k < b.k
            end)
            for _, o in others do table.insert(parts, string.format("%s %.0f (%d%%)", o.k, o.v, math.floor(o.v / math.max(1, total) * 100))) end
            LOG(string.format("Reforged AI: army %d spent %.0f: %s; reclaimed %.0f; upgrades: extractors %.0f (%d), factories %.0f (%d)", st.index, total, table.concat(parts, ", "),
                brain:GetArmyStat('Economy_Reclaimed_Mass', 0).Value or 0, st.upMex or 0, st.upMexN or 0, st.upFac or 0, st.upFacN or 0))
        end
    end
    -- (the enemy's side, for the tests: what is left of each)
    for _, e in st.enemies do
        LOG(string.format("Reforged AI: army %d sees enemy army %d: %d buildings, %d units in all", st.index, e.index,
            ArmyBrains[e.index]:GetCurrentUnits(st.cats.enemyBuilding), ArmyBrains[e.index]:GetCurrentUnits(categories.ALLUNITS)))
    end
end

local function Stage(st, name, fn)
    local ok, why = pcall(fn, st)
    if not ok then
        st.errors = st.errors + 1
        if st.errors <= 12 then WARN("Reforged AI: army " .. st.index .. ", " .. name .. ": " .. tostring(why)) end
    end
end

local function Run(brain, level)
    -- (the armies' first units are made after the brains: wait for them, each army a tick apart; a test's tuning
    -- may add a tick, the noise check of round 4: the same AI a tick later)
    local tune = rawget(_G, 'ReforgedTuning')
    WaitTicks(10 + brain:GetArmyIndex() + ((type(tune) == 'table' and tune.noop) or 0))
    if not Spots then Spots = MakeSpots() end
    local st = Setup(brain, level)
    if st.L.fields and not Fields then Fields = MakeFields() end
    brain.Reforged = st
    local L = st.L
    -- (TEST ONLY: the arena, tools/ai_ladder/arena.ps1, sets ReforgedArena: the army named 'command' gets only the
    -- core's command loop, any other nothing; no economy runs)
    local arena = rawget(_G, 'ReforgedArena')
    if arena then
        if arena[st.index] == 'command' and L.core then
            st.cmd = Command.New(st)
            st.cmdThread = ForkThread(Command.Loop, st)
        end
        while not brain:IsDefeated() and not st.stopped do
            st.tick = GetGameTick()
            Stage(st, 'census', Census)
            WaitTicks(L.step)
        end
        return
    end
    -- (the core: the land army's command on loops of its own, 0.4 s and 0.2 s)
    if L.core then
        st.cmd = Command.New(st)
        st.cmdThread = ForkThread(Command.Loop, st)
    end
    LOG(string.format("Reforged AI %d (%s): army %d (%s) starts at %.0f, %.0f; the map has %d mass points; %s", Version, L.name,
        st.index, tostring(brain.Nickname or brain.Name), st.x, st.z, Count(Spots.mass),
        st.fast and "the slow parts in C++ (ReforgedFast)" or "all in Lua"))
    do
        local parts = {}
        for _, s in Spots.hydro do table.insert(parts, string.format("%.0f", Dist(s.x, s.z, st.x, st.z))) end
        LOG(string.format("Reforged AI: army %d: %d hydrocarbon points, at %s from the start", st.index, Count(Spots.hydro), table.concat(parts, ", ")))
    end
    -- (a status line about every minute of game time, whatever the level's step)
    local statusEvery = math.max(1, math.floor(600 / L.step))
    while not brain:IsDefeated() and not st.stopped do
        st.steps = st.steps + 1
        st.tick = GetGameTick()
        Stage(st, 'census', Census)
        -- (Extreme: a quarter more income, in mass and energy, each step)
        if L.bonus then
            brain:GiveResource('MASS', st.massIn * L.bonus * L.step / 10)
            brain:GiveResource('ENERGY', st.energyIn * L.bonus * L.step / 10)
        end
        if L.m28eco and Eco then
            Stage(st, 'eco', EcoStep)
        else
            Stage(st, 'engineers', Engineers)
        end
        Stage(st, 'factories', Factories)
        if math.mod(st.steps, L.armyEvery) == 0 then Stage(st, 'army', Army) end
        -- (round 7: the economy's own upgrades module and stall manager replace these)
        if math.mod(st.steps, L.upgradeEvery) == 0 and not (L.m28eco and Eco) then Stage(st, 'upgrades', Upgrades) end
        if math.mod(st.steps, statusEvery) == 0 then Stage(st, 'status', Status) end
        WaitTicks(L.step)
    end
    LOG("Reforged AI: army " .. st.index .. " (" .. L.name .. ") is out of the game")
end

-- Hand an army to the AI: from the game's start (an AI's seat: its level from the lobby's key) or in the middle of a
-- game (a player who left: `level`, or Intermediate).
function Start(brain, level)
    if brain.ReforgedThread then return end
    brain.ReforgedThread = ForkThread(Run, brain, level or LevelOf(brain))
end

-- Give an army back (a player who left and rejoined: aibrain.lua's LetGo, after it kills ReforgedThread): the
-- core's command loop ends too, so no order of ours reaches the player's units again.
function Stop(brain)
    local st = brain.Reforged
    if st then
        st.stopped = true
        if st.cmdThread then
            KillThread(st.cmdThread)
            st.cmdThread = nil
        end
    end
    if brain.ReforgedThread then
        KillThread(brain.ReforgedThread)
        brain.ReforgedThread = nil
    end
    brain.Reforged = nil
end

-- (for the lobbies: the keys, in order)
Keys = { 'reforged_novice', 'reforged_apprentice', 'reforged', 'reforged_advanced', 'reforged_extreme' }
