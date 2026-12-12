-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md group F, "Shields") Reforged games only (a Reforged hook,
-- package "fixes": joined to the end of /lua/shield.lua after the packages before it in name order, so the classes
-- wrapped here are the Reforged balance's). Each change wraps what it finds; nothing of a base class is assigned.
--
-- F-sim-500: a personal shield (UnitShield) has no collision shape of its own: shells, beams and area damage strike
-- the unit, and the unit's damage goes to its shield while the shield is up (lua/sim/Unit.lua of this package). The
-- shield keeps its look on the unit. The original's box round the unit let area damage reach the unit and the box
-- both, so an overwhelmed shield's overkill was dealt on top of the damage the unit had already taken.
--
-- F-sim-502: the damage of a strategic nuclear blast (a nuke launcher's, a strategic missile submarine's, the
-- experimental nuke launcher's) is neither absorbed nor taken by bubble shields: every unit in the blast takes its own
-- full damage, shield generators and the units under them alike, and the launcher is hurt by its own blast when it
-- is in it. The rings and their timing stay the original's. A commander's death blast keeps the balance's shield
-- rule (balance.md 3.1); a commander's tactical nuke respects shields.
-- When a strategic missile applies its own rings at its impact (the "damage" package's F-sim-348: proj.ReforgedRings,
-- an instant ring as direct damage unit by unit, a timed ring as the original's slow ring), those rings are dealt as
-- a strategic blast too: the instant ones inside the impact (lua/sim/Projectile.lua of this package), the timed ones
-- (the Seraphim experimental launcher's) by their launcher and damage type while they last. The blast scripts then
-- stay a picture, as that package makes them.
do
    -- The kind of nuclear blast whose damage is being dealt at this moment: 'strategic', 'death' or nil. It is set
    -- only around one damage call (the call deals its damage before it returns), so a blast's waits between its rings
    -- leave it unset.
    local Blast = nil

    function ReforgedNukeBlast()
        return Blast
    end

    -- fn(...) run with the blast's kind known; it deals its damage before it returns
    local function During(kind, fn, a, b, c, d, e, f, g, h)
        local before = Blast
        Blast = kind
        local ok, r = pcall(fn, a, b, c, d, e, f, g, h)
        Blast = before
        if not ok then error(r, 0) end
        return r
    end

    local function Area(kind, who, pos, radius, amount, damageType, friendly, selfToo)
        During(kind, DamageArea, who, pos, radius, amount, damageType, friendly, selfToo)
    end

    local function Ring(kind, who, pos, inner, outer, amount, damageType, friendly, selfToo)
        During(kind, DamageRing, who, pos, inner, outer, amount, damageType, friendly, selfToo)
    end

    -- The timed strategic rings still running whose launcher is gone: { damage type, last tick }.
    local slowAny = nil

    -- The kind of nuclear blast a hit belongs to: the one being dealt at this moment, or a strategic missile's timed
    -- ring still running, known by its launcher (the hit's instigator; none once the launcher is gone) and its damage
    -- type until its last step.
    function ReforgedNukeHit(instigator, damageType)
        if Blast then return Blast end
        local slow
        if instigator then slow = instigator.ReforgedSlowNuke else slow = slowAny end
        if slow and slow[1] == damageType and GetGameTick() <= slow[2] then return 'strategic' end
        return nil
    end

    -- A strategic missile's impact (fn: the projectile's OnImpact, called with self, targetType, targetEntity): when it
    -- carries its own rings and strikes something other than a shell, they are dealt as a strategic blast.
    function ReforgedNukeImpact(proj, fn, targetType, targetEntity)
        local rings, data = proj.ReforgedRings, proj.Data
        if not rings or type(data) ~= 'table' or data.ReforgedBlast ~= 'strategic'
            or targetType == 'Projectile' or targetType == 'ProjectileUnderwater' then
            return fn(proj, targetType, targetEntity)
        end
        local seconds = 0
        for i = 1, 2 do
            local r = rings[i]
            if r and r.Time and r.Time > seconds then seconds = r.Time end
        end
        if seconds > 0 then
            local last = GetGameTick() + math.ceil(seconds * 10) + 3
            local launcher = proj:GetLauncher()
            if launcher and not launcher:BeenDestroyed() then launcher.ReforgedSlowNuke = { rings.Type, last } end
            if not (slowAny and slowAny[1] == rings.Type and slowAny[2] > last) then slowAny = { rings.Type, last } end
        end
        return During('strategic', fn, proj, targetType, targetEntity)
    end

    -- The kind of the blast a nuclear blast script is about to deal, from the data its missile passes on: a strategic
    -- weapon's missile carries ReforgedBlast (lua/sim/weapon.lua of this package); a dead unit's own blast is a death
    -- blast. Nil for every other (a commander's tactical nuke, a bomb): those run as the original's.
    function ReforgedNukeKind(blast, data)
        if data and data.ReforgedBlast then return data.ReforgedBlast end
        local who = blast:GetLauncher()
        if who and IsUnit(who) and who.Dead then return 'death' end
        return nil
    end

    -- One ring set of a nuclear blast: the original's InnerRingDamage / OuterRingDamage of the five nuclear blast
    -- scripts (which = 'Inner' or 'Outer'), the same calls in the same order and timing, each dealt with the blast's
    -- kind known. opts.normal: the script deals Normal damage throughout; opts.hurtsLauncher: the script's blast hurts
    -- its launcher (a strategic blast always does).
    function ReforgedNukeRings(blast, which, opts)
        local radius = blast['Nuke' .. which .. 'RingRadius']
        local amount = blast['Nuke' .. which .. 'RingDamage']
        local ticks = blast['Nuke' .. which .. 'RingTicks']
        local total = blast['Nuke' .. which .. 'RingTotalTime']
        local kind = blast.ReforgedBlast
        local selfToo = opts.hurtsLauncher or kind == 'strategic'
        local damageType = opts.normal and 'Normal' or blast.DamageData.DamageType
        local pos = blast:GetPosition()
        if total == 0 then
            Area(kind, blast:GetLauncher(), pos, radius, amount, damageType, true, selfToo)
        else
            local width = radius / ticks
            local wait = total / ticks
            Area(kind, blast:GetLauncher(), pos, width, amount, 'Normal', true, selfToo)
            WaitSeconds(wait)
            for i = 2, ticks do
                Ring(kind, blast:GetLauncher(), pos, width * (i - 1), width * i, amount, damageType, true, selfToo)
                WaitSeconds(wait)
            end
        end
    end

    -- bubble shields: a strategic blast passes through them
    local function Bubble(base)
        return Class(base) {
            OnGetDamageAbsorption = function(self, instigator, amount, type)
                if ReforgedNukeHit(instigator, type) == 'strategic' then return 0 end
                return base.OnGetDamageAbsorption(self, instigator, amount, type)
            end,

            OnDamage = function(self, instigator, amount, vector, type)
                if ReforgedNukeHit(instigator, type) == 'strategic' then return end
                return base.OnDamage(self, instigator, amount, vector, type)
            end,
        }
    end

    local function Personal(base)
        return Class(base) {
            ReforgedPersonal = true,

            CreateShieldMesh = function(self)
                base.CreateShieldMesh(self)
                self:SetCollisionShape('None')
            end,
        }
    end

    Shield = Bubble(Shield)
    AntiArtilleryShield = Bubble(AntiArtilleryShield)
    UnitShield = Personal(UnitShield)
end
