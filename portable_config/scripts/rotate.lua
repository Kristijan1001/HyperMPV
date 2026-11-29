-- rotate.lua
-- Adds 90° video rotation, exposed as script-bindings so it plugs straight
-- into your input_uosc.conf `#!` menu labels (and can also get a keybind).
--
-- Bindings this registers (script name = filename, so "rotate.lua" -> "rotate"):
--   script-binding rotate/cw     -- rotate clockwise 90°
--   script-binding rotate/ccw    -- rotate counter-clockwise 90°
--   script-binding rotate/reset  -- back to 0°

local function get_rotation()
    return mp.get_property_number("video-rotate", 0)
end

local function set_rotation(deg)
    deg = deg % 360
    mp.set_property_number("video-rotate", deg)
    mp.osd_message("Rotation: " .. deg .. "°")
end

local function rotate_cw()
    set_rotation(get_rotation() + 90)
end

local function rotate_ccw()
    set_rotation(get_rotation() - 90)
end

local function rotate_reset()
    set_rotation(0)
end

mp.add_key_binding(nil, "cw", rotate_cw)
mp.add_key_binding(nil, "ccw", rotate_ccw)
mp.add_key_binding(nil, "reset", rotate_reset)
