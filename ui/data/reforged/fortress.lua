-- Reforged AI: the moving fortress (ours, round 20, 2026-12-28; requested: "the main army needs to be the fortress that
-- protects engineers making fortified points"; the level flag r20Hold). archive/ai-plans/round-20-fortress.md, sections 6 and 14.
-- The army goes forward in bounds, stops on a line, and fights in front of the point behind it (eco/front.lua).
--
-- st.front (written here only): { n, state = 'bound' | 'stand' | 'march' | 'drop', x, z (the works), lx, lz (the middle of
--   the army's line), dx, dz (towards the enemy), since, own (the body's orders are ours), cover (engineers may work there),
--   odds, mass, theirs, stands (a finished building of the point stands), homeUnder }; nil: nothing of this runs.
-- command.lua's and campaign.lua's functions: import(...).Kit.

-- once a thought (command.lua R12Choose): the option { kind, key, x, z, own = true, ... }, or nil: the army does what it did
function Step(st, C, body, bx, bz, D, gx, gz, tick) return nil end
-- while a campaign runs (campaign.lua Run, before the march): true when it stands at a point and has its orders
function Campaign(st, C, P, core, join, cx, cz, ex, ez, tick) return false end
-- where a campaign steps back to: the newest point that stands, x, z, or nil
function Back(st, cx, cz) return nil end
-- the army's split while the fortress owns the body (command.lua Body): the body, and those who wait
function Split(st, C, army) return army, {} end
-- the campaign's forecast by the newer fight model (r20Fore): as Shadow.GateRecs
function Fore(ours, recs, opts) return import('/moho64ui/reforged/shadow.lua').GateRecs(ours, recs, opts) end
