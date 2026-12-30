-- Our own work, MIT (LICENSE at the root of this project). Not part of M28AI and not under its licence: the options it reads
-- from the game's setup, each with its type, its default and the values it knows.
-- The engine reads this before a game with an M28 army starts: an option that is missing gets the default, one that is there gets
-- the type of `kind` (the launcher sends every value as text, and M28 compares some with numbers).
--   key, kind = 'text' or 'number', default, values = what may be chosen
-- Plain data: the engine runs this file without any function of the game.
-- An option with one value is not offered: it is always that. Texts must be spelled exactly so ('1.0', not '1').

local onOff = { 1, 2 }           -- 1 yes, 2 no
local micro = { 1, 2, 3, 4, 5 }  -- 1 yes, 2 no, 3 to 5 with at most 1 to 3 units at once

local upTo10 = {  -- (steps of 0.1)
    '0.5', '0.6', '0.7', '0.8', '0.9', '1.0', '1.1', '1.2', '1.3', '1.4', '1.5', '1.6', '1.7', '1.8', '1.9', '2.0', '2.1', '2.2', '2.3', '2.4',
    '2.5', '2.6', '2.7', '2.8', '2.9', '3.0', '3.1', '3.2', '3.3', '3.4', '3.5', '3.6', '3.7', '3.8', '3.9', '4.0', '4.1', '4.2', '4.3', '4.4',
    '4.5', '4.6', '4.7', '4.8', '4.9', '5.0', '5.1', '5.2', '5.3', '5.4', '5.5', '5.6', '5.7', '5.8', '5.9', '6.0', '6.1', '6.2', '6.3', '6.4',
    '6.5', '6.6', '6.7', '6.8', '6.9', '7.0', '7.1', '7.2', '7.3', '7.4', '7.5', '7.6', '7.7', '7.8', '7.9', '8.0', '8.1', '8.2', '8.3', '8.4',
    '8.5', '8.6', '8.7', '8.8', '8.9', '9.0', '9.1', '9.2', '9.3', '9.4', '9.5', '9.6', '9.7', '9.8', '9.9', '10.0',
}

return {
    { key = 'M28OvwR', kind = 'text', default = '0.0', values = { '-0.5', '-0.4', '-0.3', '-0.2', '-0.1', '-0.05', '-0.02', '-0.01',
        '0.0', '0.01', '0.02', '0.05', '0.1', '0.2', '0.3', '0.4', '0.5' } },
    { key = 'M28OvwT', kind = 'text', default = '15', values = { '0.5', '1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11', '12', '13',
        '14', '15', '20', '25', '30', '35', '40', '45', '50', '55', '60' } },
    { key = 'M28OvwC', kind = 'text', default = '1.5', values = upTo10 },
    { key = 'M28TimeBetweenOrders', kind = 'text', default = '1.0', values = { '1.0', '1.1', '1.2', '1.3', '1.4', '1.5', '2.0', '2.5', '3.0',
        '3.5', '4.0', '5.0', '6.0', '7.0', '8.0', '9.0', '10.0' } },
    { key = 'M28Aggression', kind = 'text', default = '1.0', values = { '0.1', '0.2', '0.3', '0.4', '0.5', '0.6', '0.7', '0.8', '0.9', '1.0',
        '1.1', '1.2', '1.3', '1.4', '1.5', '1.6', '1.7', '1.8', '1.9', '2.0', '2.5', '3.0', '4.0', '5.0' } },
    { key = 'M28CPUPerformance', kind = 'number', default = 2, values = onOff },
    { key = 'M28PrioritiseBPs', kind = 'number', default = 1, values = onOff },
    { key = 'M28DodgeMicro', kind = 'number', default = 1, values = micro },
    { key = 'M28HoverMicro', kind = 'number', default = 1, values = micro },
    { key = 'M28Teammate', kind = 'number', default = 1, values = onOff },
    -- Not offered. A cheating army's units get the original's own fixed bonus of 2.0, so any other value would only make M28 reckon wrong.
    { key = 'CheatMult', kind = 'text', default = '2.0', values = { '2.0' } },
    { key = 'BuildMult', kind = 'text', default = '2.0', values = { '2.0' } },
    -- (an M28 and a human commanding one army: 2 = off)
    { key = 'M28CombinedArmy', kind = 'number', default = 2, values = { 2 } },
}
