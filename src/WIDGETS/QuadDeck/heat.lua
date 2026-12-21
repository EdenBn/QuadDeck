--[[
  QuadDeck · heat heads-up. Pure logic, tested on the PC.
    local h, nudge = heat.step(nowMs, { armed, link, video, core, esc, temp })
  core = FC processor °C (STATUS_EX, disarmed), esc = hottest ESC °C (MSP 134, disarmed),
  temp = CRSF "Temp" sensor (only if the FC sends one; Betaflight does not), video = "digital" / "analog".
  No temperature reaches the FC from an O4 / VTX: video on with the quad disarmed and the link up stands in
  (it heats without airflow; the count resets on arming or unplugging).
  h = { chip = "ESC 96°" | nil, level = 0..2 }; nudge = 1 / 2 when the level rises (armed: 2 only, rule 3).
  A level steps down only 5 °C below its limit. dismiss() hides the chip until the level rises.
]]
local floor = math.floor
local LIM = { { "core", 80, 95, "FC" }, { "esc", 90, 110, "ESC" }, { "temp", 80, 100, "Temp" } }
local GROUND = { 240000, 480000 }                 -- ms of video on the ground: 4 min heads-up, 8 min high

return function()
  local H = { lv = {}, shown = 0, hidden = 0 }
  function H.dismiss() H.hidden = H.shown end
  function H.step(now, s)
    local best, chip = 0, nil
    for _, l in ipairs(LIM) do
      local v, old, n = s[l[1]], H.lv[l[1]] or 0, 0
      if v and v > 0 then
        n = v >= l[3] and 2 or v >= l[2] and 1 or 0
        if n < old and v > l[old + 1] - 5 then n = old end
        if n > best then best, chip = n, l[4] .. " " .. floor(v + 0.5) .. "\194\176" end
      end
      H.lv[l[1]] = n
    end
    if s.video and s.link and not s.armed then H.since = H.since or now else H.since = nil end
    local t = H.since and now - H.since or 0
    local g = t >= GROUND[2] and 2 or t >= GROUND[1] and 1 or 0
    if g > best then best, chip = g, "Video on " .. floor(t / 60000) .. " min" end
    local nudge
    if best > H.shown and (not s.armed or best == 2) then nudge = best end
    H.shown = best
    if best == 0 then H.hidden = 0 end
    local r = H.r or {}; H.r = r                     -- (one table, reused: no garbage a frame)
    r.chip, r.level = best > H.hidden and chip or nil, best
    return r, nudge
  end
  return H
end
