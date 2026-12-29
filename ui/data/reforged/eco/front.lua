-- Reforged AI: the point behind the army's line (ours, round 20, 2026-12-28; requested: "engineers need to move in and make more
-- factories, point, anti air defenses and artillery. Specifically t2 artillery"; the level flag r20Point).
-- archive/ai-plans/round-20-fortress.md, sections 7 and 14. The army's part is fortress.lua (st.front).

local Dist = VDist2
kCoverR = 45

-- st.front while the army covers its point and x, z is within r (45) of it; else nil
function Cover(st, x, z, r)
    local F = st.front
    if F and F.cover and F.x and x and Dist(x, z, F.x, F.z) <= (r or kCoverR) then return F end
    return nil
end
-- is it an engineer of a point's crew?
function Crew(e)
    local k = e.EcoJob and e.EcoJob.key
    return type(k) == 'string' and string.sub(k, 1, 6) == 'front:'
end
-- x, z at a point (units made there wait there, not at home)
function Near(st, x, z)
    local F = st.front
    return F and F.x and Dist(x, z, F.x, F.z) <= 60 or false
end
-- the board's provider (eco/board.lua)
function Jobs(st, A, zone, out) end
