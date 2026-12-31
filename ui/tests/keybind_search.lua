-- [ui-58] (2026-12-11) The Key Bindings dialog's search: a field above the list that keeps, as one types, the actions
-- whose name, keys, action name or category hold the text (any case; "+" as a space). Checked as a player uses it,
-- the keys typed into the field and the mouse on the dialog:
--   1. the dialog opens with the field holding the keyboard, an empty search, the whole list;
--   2. "reclaim" typed: only matching actions, each under its header, Reclaim among them; the first rows show them;
--   3. a key: "alt+e", "Alt + E" and "ALT e" find the same actions, the key's family among them;
--   4. a category's name keeps its actions; no match: an empty list and a line saying so;
--   5. every action of the list is found by its own name (the list's own data: an action added later is found too);
--   6. Esc empties the field (the dialog stays), Clear empties it, at most 20 letters, Up and Down move the selection;
--   7. a click on a row: the row chosen, the field holds the keyboard again; Assign Key's question takes the keyboard
--      and gives it back to the field after Esc;
--   8. Esc on an empty field closes the dialog; open again: the search is empty; the key that opens it (F1) closes it.
-- Front end: run_test58.ps1 -Front -Test <this file>; a game: run_test58.ps1 -ThreeArmies -Test <this file>.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function alive(c) return c ~= nil and c ~= false and not IsDestroyed(c) end
local function middle(c) return (c.Left() + c.Right()) / 2, (c.Top() + c.Bottom()) / 2 end
local function click(c)
    if not alive(c) then return false end
    local x, y = middle(c)
    moho64ui_MouseMove(x, y)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Left", true, x, y)
    moho64ui_MouseButton("Left", false, x, y)
    WaitSeconds(0.4)
    return true
end
local function waitFor(seconds, done)
    local waited = 0
    while waited < seconds do
        if done() then return true end
        WaitSeconds(0.25)
        waited = waited + 0.25
    end
    return done() and true or false
end
local function escape()
    moho64ui_Key(27)
    WaitSeconds(0.4)
end
-- text typed as a player types it: each letter a key pressed (a capital with Shift, "+" as Shift and "=")
local function typeText(text)
    for i = 1, string.len(text) do
        local ch = string.sub(text, i, i)
        if ch == '+' then
            moho64ui_Key('+', 'Shift')
        elseif string.find(ch, '%u') then
            moho64ui_Key(ch, 'Shift')
        else
            moho64ui_Key(ch)
        end
        WaitSeconds(0.05)
    end
    WaitSeconds(0.3)
end
local function buttonIn(root, text)
    local found = nil
    if not alive(root) then return nil end
    root:ApplyFunction(function(control)
        if control.label and control.OnClick and control.label.GetText and control.label:GetText() == text then found = control end
    end)
    return found
end
local function fold(s)
    s = string.lower(tostring(s or ''))
    s = string.gsub(s, '%+', ' ')
    s = string.gsub(s, '%s+', ' ')
    return s
end

local ingame = false
do
    local ok, info = pcall(function() return SessionGetScenarioInfo() end)
    ingame = ok and type(info) == 'table' and info.Options ~= nil
end
local where = ingame and "game: " or "front end: "

ForkThread(function()
    WaitSeconds(ingame and 5 or 3)
    local KB = import('/lua/ui/dialogs/keybindings.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    local function st() return KB.ReforgedKeyState() end
    local function panel() return alive(st().panel) and st().panel or nil end
    local function focus()
        local p = panel()
        return p and p:GetCurrentFocusControl() or nil
    end
    local function entries(lines)
        local out = {}
        for _, line in lines or st().lines do if line.type == 'entry' then table.insert(out, line) end end
        return out
    end
    local function hasAction(lines, action)
        for _, line in lines do if line.action == action then return true end end
        return false
    end
    -- every entry matches, each comes under a header, no header without an entry after it
    local function wellFormed(lines, want)
        local w = fold(want)
        local lastHeader = false
        for i, line in lines do
            if line.type == 'header' then
                if not (lines[i + 1] and lines[i + 1].type == 'entry') then return "a header with nothing under it: " .. tostring(line.text) end
                lastHeader = true
            else
                if not lastHeader then return "an entry before any header: " .. tostring(line.text) end
                local found = false
                for _, s in { line.text, line.keys, line.action, line.category } do
                    if s and string.find(fold(s), w, 1, true) then found = true end
                end
                if not found then return "an entry that does not match: " .. tostring(line.text) .. " / " .. tostring(line.keys) end
            end
        end
        return 'ok'
    end

    -- 1. open: the field holds the keyboard, the whole list
    KB.CreateUI()
    check(where .. "Key Bindings opens", waitFor(3, function() return panel() ~= nil end), true)
    if not panel() then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    WaitSeconds(0.5)
    local field = st().search
    check(where .. "it has a search field", alive(field), true)
    check(where .. "the field holds the keyboard", alive(field) and focus() == field, true)
    check(where .. "the search starts empty", alive(field) and field:GetText(), '')
    local all = table.getn(entries())
    check(where .. "the whole list at first (" .. all .. " actions)", all > 50, true)

    -- 2. a name typed
    typeText("reclaim")
    check(where .. "the letters went into the field", field:GetText(), 'reclaim')
    local lines = st().lines
    check(where .. "'reclaim': fewer actions", table.getn(entries(lines)) > 0 and table.getn(entries(lines)) < all, true)
    check(where .. "'reclaim': each action matches, under its header", wellFormed(lines, 'reclaim'), 'ok')
    check(where .. "'reclaim': Reclaim among them", hasAction(lines, 'reclaim'), true)
    local rows = st().rows or {}
    check(where .. "'reclaim': the list shows them from its top (a header, then an action)",
        rows[1] and rows[1].line and rows[1].line.type == 'header' and rows[2] and rows[2].line and rows[2].line.type == 'entry', true)
    check(where .. "'reclaim': no key went to the game or the key map (the dialog still open)", panel() ~= nil, true)

    -- 3. a key, written three ways
    local function actionsOf(text)
        local out = {}
        for _, line in entries(KB.ReforgedKeySearch(text)) do table.insert(out, line.action) end
        table.sort(out)
        return table.concat(out, ',')
    end
    escape()
    typeText("alt+e")
    check(where .. "'alt+e' typed (with the plus key)", field:GetText(), 'alt+e')
    local typed = {}
    for _, line in entries() do table.insert(typed, line.action) end
    table.sort(typed)
    local a1 = table.concat(typed, ',')
    -- ([keys112]: a Vanilla game's own keys have nothing on Alt-E, so there the list is empty)
    if vanilla then check(where .. "Vanilla: 'alt+e' finds nothing (no key on it)", a1, '')
    else check(where .. "'alt+e' finds actions", a1 ~= '', true) end
    check(where .. "'Alt + E' finds the same", actionsOf("Alt + E"), a1)
    check(where .. "'ALT e' finds the same", actionsOf("ALT e"), a1)
    check(where .. "'alt e': each matches, under its header", wellFormed(st().lines, 'alt e'), 'ok')
    local altE = HK.Current().build['Alt-E'] or HK.Current().unit['Alt-E'] or HK.Current().orders['Alt-E']
    if altE then
        check(where .. "'alt e': " .. altE .. " (on Alt-E now) among them", hasAction(st().lines, altE), true)
    end

    -- 4. a category's name; nothing found
    local header, under = nil, 0
    for _, line in st().all do
        if line.type == 'header' then
            if header then break end
            header = line.text
        elseif header then
            under = under + 1
        end
    end
    if header then
        local found = entries(KB.ReforgedKeySearch(header))
        check(where .. "the category '" .. header .. "' keeps its " .. under .. " actions", table.getn(found) >= under, true)
    end
    KB.ReforgedKeySearch("qqzzxxqq")
    check(where .. "no match: an empty list", table.getn(st().lines), 0)
    check(where .. "no match: a line says so", st().count and st().count:GetText(), "No action has that name or key.")

    -- 5. every action found by its own name (the list's own data)
    local missing = {}
    for _, line in entries(st().all) do
        if not hasAction(KB.ReforgedKeyFilterLines(st().all, line.text), line.action) then table.insert(missing, line.action) end
    end
    check(where .. "every action (" .. table.getn(entries(st().all)) .. ") found by its own name", table.concat(missing, ','), '')
    missing = {}
    for _, line in entries(st().all) do
        if not hasAction(KB.ReforgedKeyFilterLines(st().all, line.action), line.action) then table.insert(missing, line.action) end
    end
    check(where .. "every action found by its action name", table.concat(missing, ','), '')

    -- 6. Esc, Clear, the length, Up and Down
    KB.ReforgedKeySearch('')
    typeText("stop")
    escape()
    check(where .. "Esc with text: the field emptied", field:GetText(), '')
    check(where .. "Esc with text: the whole list back", table.getn(entries()), all)
    check(where .. "Esc with text: the dialog stays", panel() ~= nil, true)
    typeText("move")
    click(buttonIn(panel(), "Clear Search"))
    check(where .. "Clear (a click): the field emptied", field:GetText(), '')
    check(where .. "Clear: the whole list back", table.getn(entries()), all)
    check(where .. "after the click the field holds the keyboard again", focus() == field, true)
    typeText("abcdefghijklmnopqrstuvwxyz")
    check(where .. "at most 20 letters", string.len(field:GetText()), 20)
    KB.ReforgedKeySearch('')
    local list = entries()
    moho64ui_Key(319)  -- (Down: the code a key event carries)
    WaitSeconds(0.3)
    local s1 = st().selected
    moho64ui_Key(319)
    WaitSeconds(0.3)
    check(where .. "Down twice: the second action chosen", st().selected, list[2] and list[2].action)
    check(where .. "(Down once: the first)", s1, list[1] and list[1].action)
    moho64ui_Key(317)  -- (Up)
    WaitSeconds(0.3)
    check(where .. "Up: the first again", st().selected, list[1] and list[1].action)

    -- 7. the mouse on a row; Assign Key's question
    typeText("patrol")
    local row = nil
    for _, r in st().rows or {} do
        if r.line and r.line.type == 'entry' then row = r break end
    end
    click(row)
    check(where .. "a click on a found row chooses it", row ~= nil and st().selected == (row.line and row.line.action), true)
    check(where .. "the field holds the keyboard after the click", focus() == field, true)
    check(where .. "the search kept after the click", field:GetText(), 'patrol')
    if not vanilla then
        click(buttonIn(panel(), "Assign Key"))
        check(where .. "Assign Key: its question holds the keyboard", alive(st().capture) and focus() == st().capture, true)
        escape()
        check(where .. "Esc: the question gone, the dialog and the search kept", not alive(st().capture) and panel() ~= nil and field:GetText() == 'patrol', true)
        check(where .. "the field holds the keyboard again", focus() == field, true)
    end

    -- 8. Esc on an empty field closes; open again: empty; F1 closes
    escape()
    check(where .. "Esc empties the field first", field:GetText(), '')
    escape()
    check(where .. "Esc on the empty field closes the dialog", waitFor(2, function() return panel() == nil end), true)
    check(where .. "no capture left", GetInputCapture() == nil, true)
    KB.CreateUI()
    waitFor(3, function() return panel() ~= nil end)
    WaitSeconds(0.3)
    check(where .. "open again: the search is empty", alive(st().search) and st().search:GetText(), '')
    check(where .. "open again: the whole list", table.getn(entries()), all)
    local opener = nil
    for key, action in HK.Current().orders do if action == 'toggle_key_bindings' and key == 'F1' then opener = key end end
    if opener then
        typeText("camera")
        moho64ui_Key(342)
        check(where .. "F1 (the key that opens it) closes it, text or not", waitFor(2, function() return panel() == nil end), true)
    else
        LOG("TEST note: F1 is not the Key Bindings key here: closed by Close")
        click(buttonIn(panel(), LOC("<LOC _Close>Close")))
    end
    check(where .. "closed: no capture left", GetInputCapture() == nil, true)
    check(where .. "closed: nobody holds the keyboard", GetFrame(0):GetCurrentFocusControl() == nil, true)
    LOG("TEST done: " .. failed .. " failed")
end)
