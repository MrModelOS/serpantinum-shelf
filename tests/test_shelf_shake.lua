-- Drive the installed Lua handler at its own sample rate, without a desktop.
local source = arg[0]:gsub("tests/test_shelf_shake.lua$", "shake.lua")
local bindings, events, timer, point, escape = {}, {}, {}, {}, false
local bindCount = 0
local env = setmetatable({hl = {
    bind = function(key, callback, options)
        assert(key == "mouse:272" and options.non_consuming and options.transparent)
        local edge = options.release and "up" or "down"
        assert(not bindings[edge])
        bindCount = bindCount + 1
        bindings[edge] = callback
        return {remove = function() bindings[edge] = nil end}
    end,
    timer = function(callback, options)
        assert(not timer.tick)
        timer.tick, timer.period = callback, options.timeout
        return timer
    end,
    get_cursor_pos = function() return point end,
    is_key_down = function(key) return key == "Escape" and escape end,
    dispatch = function(event) events[#events + 1] = event end,
    dsp = {event = function(text) return text end},
}}, {__index = _G})
function timer:set_enabled(active) self.active = active end
function timer:set_timeout(ms) self.period, self.active = ms, true end
local function loadGesture(owner, install, peek, shake, sensitivity)
    env.owner, env.install = owner, install
    env.peek, env.shake = peek ~= false, shake ~= false
    env.sensitivity = sensitivity or 50
    assert(loadfile(source, "t", env))()
end
local function configure(owner, install, peek, shake)
    loadGesture(owner, install, peek, shake)
    assert(not timer.active, "timer running at rest after install or teardown")
end
local function tune(owner, sensitivity)
    local active, count = timer.active, bindCount
    loadGesture(owner, true, true, true, sensitivity)
    assert(bindCount == count, "sensitivity update rebound the mouse")
    assert(timer.active == active, "sensitivity update changed tracking state")
end
local function begin()
    point.x, point.y, events = 0, 0, {}
    bindings.down()
end
local function move(x, y, ms)
    point.x, point.y = x, y or 0
    for _ = 1, math.ceil((ms or 1) / timer.period) do
        if timer.active then timer.tick() end
    end
end
local function expect(label, sequence)
    local actual = {}
    for i, event in ipairs(events) do actual[i] = assert(event:match("^mrmodel%.shelf%.(%a+)")) end
    local result = table.concat(actual, " ")
    assert(result == sequence, label .. ": got '" .. result .. "', expected '" .. sequence .. "'")
end
local function finish(label, sequence)
    bindings.up()
    assert(not timer.active)
    expect(label, sequence)
end

configure(1, true)
begin()
for i = 1, 25 do move(i % 2 == 0 and 5 or -5, i % 3) end
finish("click with jitter", "")
begin()
move(19, 1, 32); move(-2, 0, 32); move(16, 2)
expect("short shake before release", "pick shake")
for i = 1, 6 do move(i % 2 == 0 and 22 or -20) end
finish("one pocket per hold", "pick shake end")
begin()
move(0, -21); move(1, 3); move(0, -16)
finish("vertical", "pick shake end")
begin()
move(21.5); move(0.6); move(16.42); move(16.7)
finish("fractional horizontal crossing", "pick shake end")
local dx, dy = events[2]:match(" (%-?%d+) (%-?%d+)$")
assert(tonumber(dx) > 0 and tonumber(dy) == 0, "missing horizontal fling direction")
begin()
move(0, 21.5); move(0, 0.6); move(0, 16.42); move(0, 16.7)
finish("fractional vertical crossing", "pick shake end")
dx, dy = events[2]:match(" (%-?%d+) (%-?%d+)$")
assert(tonumber(dx) == 0 and tonumber(dy) > 0, "missing vertical fling direction")
begin()
move(-130, 73, 600); move(-151, 94); move(-131, 77); move(-149, 95)
finish("diagonal after a pause", "pick shake end")
begin()
move(200); move(176); move(181); move(178)
finish("overshoot and correction", "pick end")
begin()
move(170); move(60); move(77)
finish("long U-turn with small correction", "pick end")
begin()
for i = 1, 80 do move(i * 12, i % 2 == 0 and 11 or -11) end
finish("wobbly straight drag", "pick end")
begin()
for i = 1, 80 do move(i % 2 == 0 and 17 or -17, i * 19) end
finish("lateral oscillation during vertical travel", "pick pick end")
begin()
for i = 1, 8 do move(i * 7, i % 2 == 0 and -12 or 12) end
finish("small lateral corrections while still moving forward", "pick end")
begin()
move(140); move(121, 0, 280); move(141, 0, 260); move(120)
finish("slow adjustments", "pick end")
begin()
move(26); move(5)
finish("interrupted shake", "pick end")
begin()
move(24); escape = true; move(-8); escape = false; move(20)
finish("cancel while holding", "pick end")
begin()
move(44, 0, 61000)
assert(not timer.active)
expect("lost release", "pick end")
begin()
move(44); configure(2, true); configure(1, false)
expect("replacement cancels pending pickup", "pick end")
begin()
move(30); move(7); move(32)
finish("retired owner cannot remove a new gesture", "pick shake end")

local function checkThresholds(step)
    local lead = step * 0.75
    for _, axis in ipairs({"horizontal", "vertical"}) do
        local function along(pos)
            if axis == "horizontal" then move(pos) else move(0, pos) end
        end
        local label = axis .. " at sensitivity " .. env.sensitivity
        begin()
        along(19); along(19 - step); along(18.75)
        expect(label .. " just short", "pick")
        along(19)
        finish(label .. " exact return", "pick shake end")
        begin()
        along(lead - 0.25); along(-18); along(lead)
        finish(label .. " short lead-in", "pick end")
        begin()
        along(lead); along(-18); along(lead)
        finish(label .. " exact lead-in", "pick shake end")
    end
end
checkThresholds(16)
begin()
move(19); move(9); move(19)
finish("default ignores small shake", "pick end")
tune(2, 0)
checkThresholds(24)
begin()
move(26); move(6); move(26)
finish("low ignores medium shake", "pick end")
begin()
move(19); move(9); move(19)
finish("low ignores small shake", "pick end")
begin()
move(31); move(4); move(31)
finish("low accepts large shake", "pick shake end")
begin()
move(19)
expect("pickup before tuning", "pick")
tune(2, 100)
expect("tuning preserves pickup", "pick")
move(9); move(19)
finish("high recognizes small shake during same hold", "pick shake end")
checkThresholds(8)
begin()
move(13.75); move(-13.75); move(13.75)
finish("high ignores jitter below pickup", "")
begin()
move(14)
finish("high picks up at 14 pixels", "pick end")
begin()
for i = 1, 80 do move(i * 12, i % 2 == 0 and 11 or -11) end
finish("high ignores wobbly straight drag", "pick end")
begin()
move(19); move(9, 0, 280); move(19)
finish("high ignores slow return", "pick end")
tune(1, 0)
begin()
move(19); move(9); move(19)
finish("retired owner cannot lower sensitivity", "pick shake end")

local function fastDragThenShake()
    begin()
    move(28); move(410, 15, 200)
    move(390, 14); move(415, 16); move(392, 16)
end
configure(3, true, true, false)
fastDragThenShake()
finish("peek only: catch up once, no shake", "pick pick end")
configure(4, true, false, true)
fastDragThenShake()
finish("shake only: no pickup coordinates", "shake")
configure(4, false)
assert(not bindings.down and not bindings.up and not timer.active)
print("Shelf gesture paths and lifecycle: OK")
