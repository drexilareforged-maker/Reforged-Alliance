-- [cuelimit] (2026-12-23, TODO 42 and 57) A cue sounds no more often at a time than its bank allows: the Riptide's gun 4.
--   moho64ui --init <init.lua> --stage setup --lua ui/tests/cue_limits.lua --frames 8 --log out.log
-- With CUELIMIT_OUT set (a folder), the mixes are written there as they are (16 bits, stereo, 48000 a second).
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local out = rawget(_G, 'CUELIMIT_OUT')
local function count(category) return moho64ui_SoundCategory(category).sounds end
moho64ui_SoundListener(100, 60, 100, 100, 0, 101, 80)
moho64ui_SoundMix(3000)
local before = count("Weapons")
for i = 1, 20 do moho64ui_SoundAt("UELWeapon", "UEL0203_Riot_Gun", 100 + i, 0, 100) end
check("twenty Riptides fire at once: four of their guns sound", count("Weapons") - before, 4)
moho64ui_SoundMix(20)
for i = 1, 5 do moho64ui_SoundAt("UELWeapon", "UEL0201_Cannon_Sgl", 100 + i, 0, 100) end
check("another unit's gun has its own four", count("Weapons") - before, 8)
moho64ui_SoundMix(5000)
check("all of them end", count("Weapons"), 0)
check("and the gun is heard again", moho64ui_SoundAt("UELWeapon", "UEL0203_Riot_Gun", 100, 0, 100), true)
moho64ui_SoundMix(5000)
-- what is heard: `crowd` Riptides firing, each three times a second, and the Ahwassa's bomb 1.5 s into it
local function scene(name, crowd, bomb)
    local file = out and (out .. '/' .. name .. '.raw') or nil
    for step = 0, 79 do
        for i = 1, crowd do
            if math.mod(step * 50 + i * 137, 350) < 50 then moho64ui_SoundAt("UELWeapon", "UEL0203_Riot_Gun", 80 + 2 * i, 0, 100) end
        end
        if bomb and step == 30 then moho64ui_SoundAt("XSA_Weapon", "XSA0402_Strategic_Bomb", 100, 20, 100) end
        moho64ui_SoundMix(50, file)
    end
    moho64ui_SoundMix(6000)
end
if out then scene('r1', 1) scene('r4', 4) scene('r20', 20) scene('bomb', 0, true) scene('r20bomb', 20, true) end
LOG("TEST done: " .. failed .. " failed")
