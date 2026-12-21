-- Review fixes in the pure modules (logs, flight, lights):  lua tests/test_regress.lua
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end

-- logs: the pack number picked after the cap wrote a "gone=" line under the pack's line is still saved
do
  local newLogs = dofile("src/WIDGETS/QuadDeck/logs.lua")
  local files = {}
  local fs = { read = function(p) return files[p] end, write = function(p, t) files[p] = t; return true end,
    del = function(p) files[p] = nil end, size = function(p) return files[p] and #files[p] or nil end,
    list = function(d) local t = {}; for p in pairs(files) do if p:sub(1, #d) == d then t[#t + 1] = p:sub(#d + 1) end end; return t end }
  local L = newLogs(fs, "/L/", 3000)
  local line = {}; for j = 1, 100 do line[j] = { j * 2, 3.9, 100 } end
  for m = 1, 6 do L.add("Q", { time = 60, health = {} }, line, { year = 2026, mon = 12, day = 12, hour = 10, min = m }) end
  local idx = files["/L/Q.idx"]
  ok(idx:match("gone=[^\n]*\n$"), "the cap noted under the last pack's line")
  ok(L.setLastPack("Q", 7), "pack number saved with a gone= line last")
  idx = files["/L/Q.idx"]
  local rows = {}; for l in idx:gmatch("[^\n]+") do if l:match("^%d%d%d%d%-") then rows[#rows + 1] = l end end
  ok(rows[#rows]:match("^[^,]*,[^,]*,[^,]*,7,") and idx:match("gone=[^\n]*\n$"), "last pack line holds 7, the gone= note kept: " .. idx)
end

-- flight: the link back while armed with the voltage up (out of a sag) is the same pack, not a new one
do
  local new = dofile("src/WIDGETS/QuadDeck/flight.lua")
  local R, t = new(), 0
  local function run(ms, s) for _ = 1, ms / 100 do t = t + 100; R.step(t, s) end end
  run(2000, { link = true, armed = false, v = 16.4, cells = 4, a = 0.3, lq = 100 })
  local pack = R.pack
  run(30000, { link = true, armed = true, v = 14.0, cells = 4, a = 30, lq = 90, mah = 500 })   -- 3.5 V/cell under load
  run(1000, { link = false, armed = true })                                                     -- a short drop
  run(2000, { link = true, armed = true, v = 14.8, cells = 4, a = 5, lq = 90, mah = 520 })     -- back, throttle off: 3.7
  ok(R.pack == pack and R.pack.armedMs >= 30000 and not R.open, "same pack, flight kept, nothing opened in flight")
  run(1000, { link = false, armed = false }); run(1000, { link = true, armed = false, v = 16.8, cells = 4, a = 0.3, lq = 100 })
  ok(R.open and R.swap, "disarmed, link back with a fresh pack: the flown one's summary first")
end

-- lights: failsafe blinks 2 / s with a still look (it once updated only every 500 ms)
local newLights = dofile("src/WIDGETS/QuadDeck/lights.lua")
local function fake()
  local o = { led = {}, sets = 0 }
  function o.set(i, r, g, b) o.sets = o.sets + 1; o.led[i] = r and { r, g, b } or "rel" end
  function o.apply() end
  return o
end
local function cfg(x)
  local c = { on = true, maxBright = 1, ground = "look", air = "look", buttons = "radio",
    disarmed = { effect = "solid", color = { 100, 100, 100 }, bright = 1 }, armed = { effect = "solid", color = { 0, 100, 0 }, bright = 1 } }
  for k, v in pairs(x or {}) do c[k] = v end
  return c
end
do
  local o = fake(); local Lt = newLights(o); Lt.config(cfg())
  local t = 0
  for _ = 1, 100 do t = t + 50; Lt.step(t, { link = true, armed = true, thr = -1024 }) end
  t = 10000
  local flips, last = 0, nil
  for _ = 0, 20 do                                 -- one second, a call every 50 ms
    Lt.step(t, { link = false, armed = true, failsafe = true, thr = -1024 })
    local on = o.led[10] and o.led[10][1] > 0
    if last ~= nil and on ~= last then flips = flips + 1 end
    last = on; t = t + 50
  end
  ok(flips >= 4, "failsafe double blink shows with a still look: " .. flips .. " changes in 1 s")
end
-- lights: a WiFi / BLE sim with "In a sim" off: the rings go dark once, not frozen on the last frame
do
  local o = fake(); local Lt = newLights(o); Lt.config(cfg({ sim = false }))
  local t = 0
  for _ = 1, 10 do t = t + 100; Lt.step(t, { link = true, thr = -1024 }) end
  ok(o.led[10] and o.led[10][1] == 100, "rings lit before the sim")
  for _ = 1, 10 do t = t + 100; Lt.step(t, { link = false, sim = true, thr = -1024 }) end
  local dark = true
  for i = 0, 19 do if not (type(o.led[i]) == "table" and o.led[i][1] == 0 and o.led[i][2] == 0 and o.led[i][3] == 0) then dark = false end end
  ok(dark, "sim with In a sim off: all ring LEDs dark")
  local n = o.sets; for _ = 1, 10 do t = t + 100; Lt.step(t, { link = false, sim = true, thr = -1024 }) end
  ok(o.sets == n, "dark sent once")
  for _ = 1, 3 do t = t + 100; Lt.step(t, { link = true, thr = -1024 }) end
  ok(o.led[10][1] == 100, "sim over: the look back")
end

print(fails == 0 and "all regress tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
