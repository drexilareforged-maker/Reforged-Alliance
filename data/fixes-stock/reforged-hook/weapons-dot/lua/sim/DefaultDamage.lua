-- [reforged-weapons] (2026-12-11, builder tgt) The pulse thread of damage over time (clean-room sim.md F-sim-346), a
-- Reforged hook (package "weapons-dot": joined to the end of /lua/sim/defaultdamage.lua; only in a Reforged game).
--
--   Every pulse waits one spacing first, then strikes: `pulses` pulses, `pulseTime` seconds apart, counted from the
--   tick `start` (the impact's tick, handed over by the package's Projectile.DoDamage; else the tick the thread first
--   runs). The spacing is turned into whole ticks with the fraction carried from pulse to pulse and the last one
--   rounded, so the last pulse lands pulses x pulseTime after the start. The waits are measured on the game's tick
--   count (WaitTicks(n) resumes n - 1 ticks later, and a thread started from an impact first runs a tick later), so
--   the pulses land on the same ticks whoever started the thread. A shell's impact hit is dealt by the package's
--   Projectile.DoDamage, which starts this thread for the pulses after it; a beam starts it as the original did
--   (DoTPulses pulses, DoTTime / DoTPulses apart), so a beam's first pulse also waits one spacing. Area pulses strike
--   the given point; single-target pulses follow the unit and stop when it is gone.
do
    local function Waits(pulses, pulseTime, start)
        local step, i = (pulseTime or 0) * 10, 0
        start = start or GetGameTick()
        return function()
            i = i + 1
            -- (the fraction carried: pulse i lands i x step ticks after the start, the last one rounded)
            local due = start + ((i == pulses) and math.floor(i * step + 0.5) or math.floor(i * step + 0.001))
            local d = due - GetGameTick()
            if d > 0 then WaitTicks(d + 1) end
        end
    end

    UnitDoTThread = function(instigator, unit, pulses, pulseTime, damage, damType, friendly, start)
        local wait = Waits(pulses, pulseTime, start)
        for i = 1, pulses do
            wait()
            if not unit or unit:BeenDestroyed() then break end
            Damage(instigator, unit:GetPosition(), unit, damage, damType)
        end
    end

    AreaDoTThread = function(instigator, position, pulses, pulseTime, radius, damage, damType, friendly, start)
        local wait = Waits(pulses, pulseTime, start)
        for i = 1, pulses do
            wait()
            DamageArea(instigator, position, radius, damage, damType, friendly)
        end
    end
end
