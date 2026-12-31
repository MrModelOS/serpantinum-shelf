-- The lifetime helper supplies local owner and install. A retiring helper must
-- never remove a replacement instance's bindings during a shell reload.
local state = __serpantinum_mrmodel_shelf_shake
if not install then
    if state and state.owner == owner and state.remove then state.remove() end
    return
end

local period = 16
if not state then
    -- Hyprland retains repeat timers until config reload. Reuse just one,
    -- disarmed between gestures, even if the setting is toggled many times.
    state = {}
    state.timer = hl.timer(function() state.sample() end, {timeout = period, type = "repeat"})
    __serpantinum_mrmodel_shelf_shake = state
elseif state.owner and state.owner > owner then
    return
end
-- Retune a live gesture without resetting its turns or rearming a retired owner.
state.distance = math.floor(24 - sensitivity * 0.16 + 0.5)
if state.owner == owner then return end
if state.remove then state.remove() end
-- An earlier version may have left a different sampling period. Hyprland
-- also arms a timer when setting its timeout, even if it was disabled.
state.timer:set_timeout(period)
state.timer:set_enabled(false)

local x, y = {}, {}
local elapsed, startX, startY
local picked, shaken, catchUp

local function reset(axis, pos, across)
    axis.peak, axis.cross, axis.time = pos, across, 0
    axis.direction, axis.turned = 0, false
end

-- Seed a direction, then look for two quick turns. Measure from the actual
-- extrema, not from the point at which the previous threshold was crossed.
local function flick(axis, pos, across)
    local delta = pos - axis.peak
    if delta * axis.direction > 0 then
        axis.peak, axis.cross, axis.time = pos, across, elapsed
        return false
    end
    if math.abs(delta) < (axis.direction == 0 and 0.75 * state.distance or state.distance) then return false end

    local fast = axis.direction ~= 0 and elapsed - axis.time <= 144
    if fast and axis.turned and elapsed - axis.since <= 256 then
        -- A shake retraces its path. Reject lateral wobble during steady
        -- travel, a bend around an obstacle, and tiny corrections to a U-turn.
        local dx, dy = axis.peak - axis.from, axis.cross - axis.side
        local drift = across - axis.cross
        local dot = dx * delta + dy * drift
        -- The last two legs must be within 30 degrees of retracing each other.
        if dot < 0 and dot * dot >= 0.75 * (dx * dx + dy * dy) * (delta * delta + drift * drift) then
            if math.abs(delta) < math.min(36, math.abs(dx) * 0.42) then return false end
            return delta, drift
        end
    end
    axis.turned = fast
    axis.from, axis.side, axis.since = axis.peak, axis.cross, axis.time
    axis.peak, axis.cross, axis.time = pos, across, elapsed
    axis.direction = delta > 0 and 1 or -1
    return false
end

local function release()
    state.timer:set_enabled(false)
    if picked and peek then hl.dispatch(hl.dsp.event("mrmodel.shelf.end")) end
    picked = false
end

local function press()
    if picked then release() end
    local pos = hl.get_cursor_pos()
    if not pos then return end
    reset(x, pos.x, pos.y)
    reset(y, pos.y, pos.x)
    startX, startY = pos.x, pos.y
    elapsed, picked, shaken, catchUp = 0, false, false, nil
    state.timer:set_enabled(true)
end

state.sample = function()
    -- This timer runs only between press and release. A lost release (e.g.
    -- seat change) must not leave the invitation or the timer active.
    elapsed = elapsed + period
    if elapsed >= 60000 or (picked and hl.is_key_down("Escape")) then return release() end
    if shaken or (picked and not shake and not catchUp) then return end
    local pos = hl.get_cursor_pos()
    if not pos then return release() end
    local px, py = math.floor(pos.x), math.floor(pos.y)
    if not picked then
        local dx, dy = pos.x - startX, pos.y - startY
        if dx * dx + dy * dy >= 14 * 14 then
            picked = true
            if peek then
                startX, startY, catchUp = px, py, elapsed + 112
                hl.dispatch(hl.dsp.event(string.format("mrmodel.shelf.pick %d %d", px, py)))
            end
        end
    elseif catchUp and elapsed >= catchUp then
        -- One relocation for fast drags, never a stream of cursor samples.
        catchUp = nil
        if math.abs(px - startX) >= 90 or math.abs(py - startY) >= 48 then
            hl.dispatch(hl.dsp.event(string.format("mrmodel.shelf.pick %d %d", px, py)))
        end
    end
    if not shake then return end
    -- The threshold can be crossed entirely within one logical pixel.
    -- Use the full return leg, not the rounded distance since the last tick.
    local dx, dy = flick(x, pos.x, pos.y)
    if not dx then dy, dx = flick(y, pos.y, pos.x) end
    if dx and picked then
        shaken = true
        hl.dispatch(hl.dsp.event(string.format("mrmodel.shelf.shake %d %d %d %d",
            px, py, math.floor(dx + 0.5), math.floor(dy + 0.5))))
        if not peek then release() end
    end
end

local down, up
state.owner = owner
state.remove = function()
    release()
    if down then down:remove() end
    if up then up:remove() end
    -- Keep the generation so a delayed older install cannot take over.
    state.sample, state.remove = nil, nil
end
local opts = {non_consuming = true, transparent = true, ignore_mods = true}
down = assert(hl.bind("mouse:272", press, opts))
opts.release = true
up = assert(hl.bind("mouse:272", release, opts))
