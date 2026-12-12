-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-538, F-sim-361's flare half) Reforged games only (a
-- Reforged hook, package "fixes": joined to the end of /lua/defaultantiprojectile.lua). The flares the Aeon tactical
-- missile defences' shells carry (projectiles/AIMAntiMissile01's hook makes them; Projectile.AddFlare makes any other)
-- are made from this module's Flare after it loads, so the class below takes their place.
--
-- An enemy missile that is both TACTICAL and MISSILE (never a strategic one, never an allied one; the original's
-- flares took any MISSILE of any other army, nukes too) crossing a flare sphere has its own flight stopped (the
-- "flight" package's ReforgedStopFlight, and any movement thread of its script). Then, unless a flare already turned
-- it or the flare shell carrying the sphere has turned 3 missiles (all its spheres together), it is turned onto that
-- shell as the original does: it homes on the shell at a turn rate of 120 degrees a second, its lifetime is set to 3 s,
-- and 10 to 15 ticks later (the game's random) it is shot down with 200 damage wherever it is; meeting the shell first
-- ends it as before. The UEF commander's tactical nuke is a tactical missile and is turned like the others.
do
    local FlareBeforeFixes = Flare

    local Has = EntityCategoryContains
    local TURNED = categories.TACTICAL * categories.MISSILE
    local STRATEGIC = categories.STRATEGIC
    local MaxTurns = 3
    local Pull = 120
    local Life = 3
    local KillDamage = 200

    local function Gone(e) return not e or e:BeenDestroyed() end

    -- an enemy tactical missile (not strategic) of `army`'s enemies
    function ReforgedFlareCatches(army, other)
        return not Gone(other) and Has(TURNED, other) and not Has(STRATEGIC, other) and IsEnemy(army, other:GetArmy())
    end

    local function StopFlight(missile)
        if missile.ReforgedStopFlight then missile:ReforgedStopFlight() end
        if missile.MoveThread then
            KillThread(missile.MoveThread)
            missile.MoveThread = nil
        end
    end

    local function ShootDown(missile, by)
        WaitTicks(10 + math.min(5, math.floor(6 * Random())))
        if Gone(missile) then return end
        if Gone(by) then by = nil end
        missile:OnDamage(by, KillDamage, Vector(0, 1, 0), 'Normal')
    end

    Flare = Class(FlareBeforeFixes) {
        OnCollisionCheck = function(self, other)
            local owner = self.Owner
            if Gone(owner) or not ReforgedFlareCatches(owner:GetArmy(), other) then return false end
            StopFlight(other)
            local turns = owner.ReforgedFlareTurns or 0
            if other.ReforgedFlared or turns >= MaxTurns then return false end
            owner.ReforgedFlareTurns = turns + 1
            other.ReforgedFlared = owner
            other:SetNewTarget(owner)
            other:TrackTarget(true)
            other:SetTurnRate(Pull)
            other:SetLifetime(Life)
            local by = owner.GetLauncher and owner:GetLauncher() or nil
            ForkThread(ShootDown, other, by)
            return false
        end,
    }
end
