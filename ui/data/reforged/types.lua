-- Reforged AI: unit types the game's options forbid (ours, round 22, 2026-12-29; the level flag r22Types). Written for this
-- project; nothing of it comes from another AI.
--
-- The AI reads the game's option once, as every player can in the lobby:
--   no aircraft allowed    no air factory, no step for one.
--   no tier-1 army         the first land factory goes up to tier 2 as soon as two stand (xc3_t1a on SCMP_007: seven factories with
--                          nothing to make and a full store from 5:30 to 10:00, the first tank at 9:30).
--   no land army           st.r22types.noLand says so, and no more happens here: it is the case of the maps with no land way
--                          (isle.lua, where there is one). Rules of its own for it stood here once: on SCMP_009 ahead, on
--                          SCMP_007 12,920 lost for 2,740 killed against the AI without them (xc8_nl7a), so they went.
-- Fair: the option is everybody's. The option's reading is the same on all PCs.

K = {
    t1Inc = 14,             -- (no tier-1 army: the first step from this income)
}

-- is a unit of the category left that the option does not forbid?
local function Left(units, cat)
    for _, id in EntityCategoryGetUnitList(cat) or {} do
        if type(id) == 'string' and not units[string.lower(id)] then return true end
    end
    return false
end

-- once a game and army: what is forbidden (st.r22types: noLand, noAir, noT1, noNuke, noBomb)
function Read(st)
    if st.r22types then return st.r22types end
    local t = { noLand = false, noAir = false, noT1 = false, noNuke = false, noBomb = false }
    st.r22types = t
    -- (simInit.lua keeps what it has forbidden in ReforgedRestricted, and the names, in a game by the old rules, in SC64Restricted)
    local options = ScenarioInfo and ScenarioInfo.Options or {}
    local units = ScenarioInfo and ScenarioInfo.ReforgedRestricted
    if type(units) ~= 'table' then
        local names = options.SC64Restricted or options.RestrictedCategories
        if type(names) ~= 'table' or not names[1] then return t end
        local ok, r = pcall(function() return import('/moho64ui/reforged/restrictions.lua').Resolve(names) end)
        if not ok or type(r) ~= 'table' then
            LOG('Reforged r22: the forbidden units could not be read: ' .. tostring(r))
            return t
        end
        units = r.units
    end
    local n = 0
    for _ in units do n = n + 1 end
    if n == 0 then return t end
    local c = categories
    t.noLand = not Left(units, c.MOBILE * c.LAND * (c.DIRECTFIRE + c.INDIRECTFIRE) - c.ENGINEER - c.COMMAND - c.SUBCOMMANDER - c.EXPERIMENTAL - c.SCOUT)
    t.noAir = not Left(units, c.MOBILE * c.AIR * (c.ANTIAIR + c.BOMBER + c.GROUNDATTACK) - c.EXPERIMENTAL - c.TRANSPORTATION)
    t.noT1 = not t.noLand and not Left(units, c.MOBILE * c.LAND * c.TECH1 * (c.DIRECTFIRE + c.INDIRECTFIRE) - c.ENGINEER - c.SCOUT)
    t.noNuke = not Left(units, c.STRUCTURE * c.NUKE - c.EXPERIMENTAL)   -- (isle.lua: no launcher)
    t.noBomb = not Left(units, c.MOBILE * c.AIR * (c.TECH2 + c.TECH3) * (c.BOMBER + c.GROUNDATTACK) - c.EXPERIMENTAL - c.TRANSPORTATION)   -- (isle.lua: no force of bombers)
    LOG(string.format('Reforged r22 army %d: the options forbid %d units; an army on land %s%s, in the air %s', st.index, n,
        t.noLand and 'no' or 'yes', t.noT1 and ', none of tier 1' or '', t.noAir and 'no' or 'yes'))
    return t
end

-- no tier-1 army on land, but a later one: the first factory goes up at once, and two are enough until then
function NoT1(st) return (st.L.r22Types and st.r22types and st.r22types.noT1) or false end
function NoAir(st) return (st.L.r22Types and st.r22types and st.r22types.noAir) or false end
