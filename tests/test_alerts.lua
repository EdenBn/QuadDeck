-- Self-tests for alerts.lua:  lua tests/test_alerts.lua
local new = dofile("src/WIDGETS/QuadDeck/alerts.lua")
local fails = 0
local function ok(c, what) if not c then fails = fails + 1; print("FAIL " .. what) end end

-- run for `ms` at 100 ms steps with inputs s; return the list of files said
local function run(A, t0, ms, s)
  local said = {}
  for t = t0, t0 + ms, 100 do local m = A.step(t, s); if m then said[#said + 1] = m.file .. "@" .. t end end
  return said, t0 + ms + 100
end
local base = { armed = true, link = true, warnV = 3.5, minV = 3.3, lq = 100 }
local function with(t) local s = {}; for k, v in pairs(base) do s[k] = v end; for k, v in pairs(t) do s[k] = v end; return s end

-- 1. short sag (punch-out) under 3 s: nothing
local A = new()
local said = run(A, 0, 2500, with({ perCell = 3.4 }))
ok(#said == 0, "2.5 s sag is not a warning")

-- 2. LOW after 3 s, once more after 30 s, then quiet
A = new()
said = run(A, 0, 70000, with({ perCell = 3.45 }))
ok(#said == 2 and said[1]:match("^batlow@3000") and said[2]:match("^batlow@33"), "LOW at 3 s and once 30 s later: " .. table.concat(said, " "))
ok(A.packLow, "pack marked low")

-- 3. LAND NOW every 15 s, LOW not repeated after LAND
A = new()
said = run(A, 0, 34000, with({ perCell = 3.2 }))
local lands = 0
for _, x in ipairs(said) do if x:match("^landnow") then lands = lands + 1 end end
ok(lands == 3, "LAND at 3, 18, 33 s: " .. table.concat(said, " "))

-- 4. link weak once per dip; re-armed after 10 s good
A = new()
local t
said, t = run(A, 0, 5000, with({ perCell = 4.0, lq = 70 }))
ok(#said == 1 and said[1]:match("^linkweak"), "link weak once")
local s2
s2, t = run(A, t, 5000, with({ perCell = 4.0, lq = 95 }))
local s3
s3, t = run(A, t, 2000, with({ perCell = 4.0, lq = 70 }))
ok(#s3 == 0, "no repeat within 10 s of good")
s2, t = run(A, t, 11000, with({ perCell = 4.0, lq = 95 }))
s3, t = run(A, t, 2000, with({ perCell = 4.0, lq = 70 }))
ok(#s3 == 1, "repeat after 10 s good")

-- 5. critical every 5 s
A = new()
said = run(A, 0, 11000, with({ perCell = 4.0, lq = 50 }))
ok(#said == 3, "critical at 0, 5, 10 s: " .. table.concat(said, " "))

-- 6. telemetry lost while armed: once; back once. Lost while disarmed: nothing
A = new()
said, t = run(A, 0, 5000, with({ link = false }))
ok(#said == 1 and said[1]:match("^tlmlost"), "telemetry lost once")
said, t = run(A, t, 1000, with({ perCell = 4.0 }))
ok(#said == 1 and said[1]:match("^tlmback"), "telemetry back")
A = new()
said = run(A, 0, 5000, with({ link = false, armed = false }))
ok(#said == 0, "no warning when disarmed")

-- 7. one message per 3 s, most urgent first
A = new()
said = run(A, 0, 3100, with({ perCell = 3.2, lq = 70 }))
ok(said[1]:match("^linkweak@0"), "link weak first (only thing due at 0)")
ok(said[2] and said[2]:match("^landnow@3"), "land now next, 3 s later: " .. table.concat(said, " "))

-- 8. no voice when disarmed on the bench
A = new()
said = run(A, 0, 40000, with({ armed = false, perCell = 3.0, lq = 10 }))
ok(#said == 0, "disarmed: silent")

-- a LAND that comes while another message holds the 3 s slot is kept, even when a milder one comes after it
do
  local A2 = new()
  A2.step(-2500, with({ perCell = 3.2, lq = 100 }))                -- the pack under minimum from -2.5 s
  local m0 = A2.step(0, with({ perCell = 3.2, lq = 75 }))          -- link weak: takes the slot (LAND not due yet)
  local said2 = {}
  for t = 100, 3500, 100 do
    local m = A2.step(t, with({ perCell = 3.2, lq = t >= 600 and 55 or 75 }))   -- LAND due at 0.5 s, link critical after
    if m then said2[#said2 + 1] = m.file end
  end
  ok(m0 and m0.file == "linkweak" and said2[1] == "landnow", "LAND waiting in the 3 s slot is not dropped by a later message (" .. tostring(said2[1]) .. ")")
end
-- a LAND kept while the slot is busy plays on the step the slot frees, even when a milder one comes on that step
do
  local A3 = new()
  A3.step(-3000, with({ perCell = 3.4 }))                          -- under the warning cell from -3 s
  A3.step(-2000, with({ perCell = 3.2 }))                          -- under the minimum from -2 s
  local m0 = A3.step(0, with({ perCell = 3.2 }))                   -- LOW plays, takes the slot
  local m1 = A3.step(1000, with({ perCell = 3.2 }))                -- LAND due: waits
  local m3 = A3.step(3000, with({ perCell = 3.2, lq = 75 }))       -- slot frees, link weak due on the same step
  ok(m0 and m0.file == "batlow" and not m1 and m3 and m3.file == "landnow",
    "LAND waiting is played first when the slot frees with a milder new one (" .. tostring(m3 and m3.file) .. ")")
end
print(fails == 0 and "all alert tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
