-- Shield strength in the unit panel (ours, 2026-12-19; players' report PR-128 "the strength of shields and mobile shields is
-- not displayed"). The game's unit panel shows a unit's shield as a thin bar and a percentage; the build menu's tooltip
-- shows the shield's full strength, but nothing says what a built shield generator's shield holds. In a Reforged game
-- the unit panel's health line gets the shield's points after the health: "400 / 400   Shield 3200 / 4000". The shield's
-- full strength is the blueprint's (Defense.Shield.ShieldMaxHealth), or the strongest of the unit's installed upgrades
-- that gives one (a commander's shield upgrade); the points are that times the panel's shield ratio. Called from our hook of
-- /lua/ui/game/unitview.lua. Not in a Vanilla game.

--- the shield's full strength for a panel's unit, or 0
function Max(info, bp)
    local own = bp and bp.Defense and bp.Defense.Shield and bp.Defense.Shield.ShieldMaxHealth or 0
    local best = own
    if info and info.entityId and bp and bp.Enhancements then
        local ok, have = pcall(function() return import('/lua/enhancementcommon.lua').GetEnhancements(info.entityId) end)
        if ok and type(have) == 'table' then
            for _, name in have do
                local e = bp.Enhancements[name]
                if e and (e.ShieldMaxHealth or 0) > best then best = e.ShieldMaxHealth end
            end
        end
    end
    return best
end

--- The text for the health line of the panel, or nil when the unit has no shield to tell of.
function Text(info, bp)
    if not info or not info.health then return nil end
    local max = Max(info, bp)
    if max <= 0 then return nil end
    local ratio = info.shieldRatio or 0
    -- (a unit that has no shield up now, and none installed: the original's panel says nothing either)
    local own = bp and bp.Defense and bp.Defense.Shield and bp.Defense.Shield.ShieldMaxHealth or 0
    if ratio <= 0 and own <= 0 then return nil end
    return string.format('%d / %d    Shield %d / %d', info.health, info.maxHealth, math.floor(ratio * max + 0.5), max)
end
