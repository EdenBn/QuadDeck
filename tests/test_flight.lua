-- Self-tests for flight.lua:  lua tests/test_flight.lua
local new, F = dofile("src/WIDGETS/QuadDeck/flight.lua")
local fails = 0
local function ok(c, what) if not c then fails = fails + 1; print("FAIL " .. what) end end

-- SOC table
ok(F.soc(4.20) == 100 and F.soc(3.0) == 0 and math.abs(F.soc(3.84) - 50) < 0.01, "SOC table ends and middle")
ok(F.median({ 5, 1, 3 }) == 3 and F.median({ 1, 2, 3, 4 }) == 2.5, "median")

-- a 4S pack: 20 s on the bench, 120 s armed (hover then punch), 40 s rest after landing
local R = new()
local t = 0
local function run(ms, s) for _ = 1, ms / 100 do t = t + 100; R.step(t, s) end end
local base = { link = true, cells = 4, a = 0.4, lq = 100, margin = 30, ail = 0, ele = 0, rud = 0 }
local function with(x) local s = {}; for k, v in pairs(base) do s[k] = v end; for k, v in pairs(x) do s[k] = v end; return s end
run(20000, with({ armed = false, v = 16.6, mah = 0, thr = -1024 }))           -- 4.15 V/cell resting
run(60000, with({ armed = true, v = 15.2, mah = 300, a = 12, thr = -460 }))   -- hover ~27 %
run(1000, with({ armed = true, v = 13.0, mah = 330, a = 60, thr = 900, ail = 1024 }))  -- punch, 3.25 V/cell
run(59000, with({ armed = true, v = 14.6, mah = 700, a = 15, thr = -400, margin = 12, lq = 90 }))
ok(not R.open, "not open while armed")
run(25000, with({ armed = false, v = 15.0, mah = 700, a = 0.3, thr = -1024 }))  -- 3.75 at rest
ok(not R.open, "not open before 30 s")
run(6000, with({ armed = false, v = 15.0, mah = 700, a = 0.3, thr = -1024 }))
ok(R.open, "open 30 s after disarm")
local S = R.summary(1300, true)
ok(S.arms == 1 and math.abs(S.time - 120) <= 1, "one arm, 2 min: " .. S.time)
ok(S.mah == 400 and S.pctCap == 31, "mAh used 400 = 31 %: " .. tostring(S.mah) .. " " .. tostring(S.pctCap))
ok(math.abs(S.vLoadMin - 3.25) < 0.01 and math.abs(S.restAfter - 3.75) < 0.01, "min under load, rest after")
ok(S.punch == 1 and S.aPeak == 60, "one punch-out, peak 60 A")
ok(S.hover and S.hover >= 26 and S.hover <= 29, "hover ~27 %: " .. tostring(S.hover))
ok(S.stick and S.stick[1] < 10 and S.stick[3] == 0, "stick use ignores the 1 % top: roll " .. tostring(S.stick and S.stick[1]))
ok(S.minMargin == 12, "min margin")
ok(S.capEst and S.capEst > 500 and S.capEst < 700, "capacity estimate ~600 (400 mAh for 70 % → 95-25): " .. tostring(S.capEst))
ok(#S.health == 0, "healthy pack: no lines")
ok(#S.line >= 60 and S.line[#S.line][2] == false, "timeline with disarm gap")

-- re-arm closes; virtual current: no mAh, no capacity
R.step(t + 100, with({ armed = true, v = 14.8, mah = 700, thr = -400 }))
ok(not R.open, "re-arm closes")
S = R.summary(1300, false)
ok(S.mah == nil and S.capEst == nil, "no real sensor: no mAh features")

-- failsafe: link drops while armed → no summary; drops while disarmed → summary
R = new(); t = 0
run(2000, with({ armed = false, v = 16.4, mah = 0, thr = -1024 }))
run(5000, with({ armed = true, v = 15.0, mah = 50, thr = -400 }))
run(1000, with({ link = false, armed = true }))
ok(not R.open, "failsafe while armed: nothing opens")
R = new(); t = 0
run(2000, with({ armed = false, v = 16.4, mah = 0, thr = -1024 }))
run(15000, with({ armed = true, v = 15.0, mah = 50, thr = -400 }))
run(2000, with({ armed = false, v = 15.4, mah = 50, thr = -1024 }))
run(500, with({ link = false, armed = false }))
ok(R.open, "battery unplugged after landing: summary opens")
-- new pack: link back with higher voltage resets the session
run(500, with({ armed = false, v = 16.6, mah = 0, thr = -1024 }))
ok(R.pack.arms == 0 and not R.open, "new pack after plug-in")

-- health lines, worst first, max 3
R = new(); t = 0
run(2000, with({ armed = false, v = 16.8, mah = 0, thr = -1024 }))
run(100, with({ armed = true, v = 15.6, mah = 0, thr = -400 }))
run(10000, with({ armed = true, v = 11.6, mah = 1250, thr = -400 }))           -- 2.9 V/cell under load
run(20000, with({ armed = false, v = 12.8, mah = 1250, a = 0.2, thr = -1024 })) -- 3.2 at rest
S = R.summary(1300, true)
ok(#S.health == 3 and S.health[1][1] == 3, "3 lines, worst first: " .. #S.health)

-- sag: 4S pack, 0.005 V/cell per A (20 mOhm per cell)
R = new(); t = 0
run(1000, with({ armed = false, v = 16.4, mah = 0, thr = -1024 }))
ok(R.sag() == nil, "no sag estimate before flying")
for k = 1, 200 do
  local a = 5 + (k % 20) * 2
  t = t + 100; R.step(t, with({ armed = true, v = (4.1 - 0.005 * a) * 4, mah = k, a = a, thr = -300 }))
end
ok(R.sag() and math.abs(R.sag() - 0.005) < 0.0005, "sag slope 0.005 V/cell/A: " .. tostring(R.sag()))


-- time left: 10 mAh/s with 1000 mAh used of 1500 → (1200 - 1000) / 10 = 20 s; failsafe line
R = new(); t = 0
run(1000, with({ armed = false, v = 16.4, mah = 0, thr = -1024 }))
ok(R.timeLeft(1500, true) == nil, "no time left before arming")
for k = 1, 300 do t = t + 100; R.step(t, with({ armed = true, v = 15, mah = 700 + k, thr = -300 })) end
ok(R.timeLeft(1500, true) == 20, "time left 20 s at 10 mAh/s: " .. tostring(R.timeLeft(1500, true)))
ok(R.timeLeft(1500, false) == nil, "no time left without a real current sensor")
run(500, with({ armed = true, v = 15, mah = 1000, thr = -300, lq = 40 }))
R.step(t + 100, with({ link = false, armed = true }))
run(2000, with({ armed = false, v = 15.2, mah = 1000, thr = -1024 }))
S = R.summary(1500, true)
ok(S.health[1] and S.health[1][2]:find("Failsafe at 0:3") and S.health[1][2]:find("LQ was 40"), "failsafe line: " .. tostring(S.health[1] and S.health[1][2]))

-- a 5 s bench arm is not a flight: no summary
do
  local B, bt = new(), 0
  local function brun(ms, s) for _ = 1, ms / 100 do bt = bt + 100; B.step(bt, s) end end
  brun(5000, with({ armed = false, v = 16.6, mah = 0, thr = -1024 }))
  brun(5000, with({ armed = true, v = 16.5, mah = 2, thr = -1024 }))
  brun(40000, with({ armed = false, v = 16.6, mah = 2, thr = -1024 }))
  ok(not B.open, "5 s bench arm: no summary")
end

-- failsafe, then the pack swapped before the link came back: the flown pack keeps its summary first
do
  local R2 = new(); local t2 = 0
  local function run2(ms, s) for _ = 1, ms / 100 do t2 = t2 + 100; R2.step(t2, s) end end
  run2(5000, with({ armed = false, v = 16.6, mah = 0 }))
  run2(30000, with({ armed = true, v = 14.8, mah = 500, a = 15, thr = -400 }))
  local flown = R2.pack
  run2(2000, with({ link = false, armed = true }))                    -- failsafe
  run2(3000, with({ armed = false, v = 16.7, mah = 0 }))              -- link back, a fresh pack
  ok(R2.open and R2.pack == flown and #flown.fs == 1, "swap after failsafe: summary of the flown pack")
  R2.close()
  ok(R2.pack ~= flown and not R2.open, "closed: the new pack starts")
end
print(fails == 0 and "all flight tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
