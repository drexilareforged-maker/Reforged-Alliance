
-- [editions375] (2027-01-01, TODO 375) What the online version check leaves out, and when the list of unit restrictions counts:
-- the comparison itself, with and without forbidden units. A front-end test (--stage setup --lua, --frames 2).
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local D = import('/moho64ui/lua/identity_diff.lua')
local direct = import('/moho64ui/lua/sc64_direct.lua')
local mine = D.Limits()
LOG("TEST note: this copy's list of unit restrictions: " .. tostring(mine))
check("this copy's list has a name", type(mine) == 'string' and string.find(mine, "^%d+%-%d+%-%d+$") ~= nil, true)
check("the same each time", D.Limits(), mine)
local known = import('/lua/ui/lobby/restrictedunitsdata.lua').restrictedUnits
local some = next(known)
local title, cats = known[some].name, known[some].categories
known[some].name = "another title"
check("a title is not compared", D.Limits(), mine)
known[some].name = title
known[some].categories = { "TECH1", "SOMETHING" }
check("what a name forbids is", D.Limits() ~= mine, true)
known[some].categories = cats
known.NEWNAME375 = { categories = { "TECH1" } }
check("one name more is", D.Limits() ~= mine, true)
known.NEWNAME375 = nil
check("as before again", D.Limits(), mine)
check("no options: nothing forbidden", D.Limited(nil), false)
check("an empty list: nothing forbidden", D.Limited({ RestrictedCategories = {} }), false)
check("one name: forbidden", D.Limited({ RestrictedCategories = { "T1" } }), true)
local a = { program = "p", code = "c", ours = "o", limits = "1-1-1" }
local b = { program = "p", code = "c", ours = "o", limits = "2-2-2" }
direct.State.config = { GameOptions = {} }
check("another list, nothing forbidden: alike", direct.DiffersForTests(a, b), nil)
direct.State.config = { GameOptions = { RestrictedCategories = { "T3" } } }
local said = direct.DiffersForTests(a, b)
LOG("TEST note: " .. tostring(said))
check("another list, units forbidden: said", said ~= nil and string.find(said, "the list of unit restrictions", 1, true) ~= nil, true)
check("the same list, units forbidden: alike", direct.DiffersForTests(a, a), nil)
local hint = direct.HintForTests(a, b, 'long')
LOG("TEST note: " .. tostring(hint))
check("and it says what to do, in both languages", hint ~= nil and string.find(hint, "Start without unit restrictions", 1, true) ~= nil and string.find(hint, "Начните без запретов", 1, true) ~= nil, true)
check("the same list: nothing to do", direct.HintForTests(a, a, 'long'), nil)
direct.State.config = { GameOptions = {} }
check("nothing forbidden: nothing to do", direct.HintForTests(a, b, 'long'), nil)
direct.State.config = false
LOG("TEST done: " .. failed .. " failed")
