-- Self-tests for tune.lua:  lua tests/test_tune.lua
if not bit32 then bit32 = { band = function(a, b) return a & b end, bxor = function(a, b) return a ~ b end } end
local DIR = "src/WIDGETS/QuadDeck/"
local P = dofile(DIR .. "parse.lua")
local T = dofile(DIR .. "tune.lua")
local fails = 0
local function ok(c, what) if not c then fails = fails + 1; print("FAIL " .. what) end end

-- RC_TUNING reply, ACTUAL rates: roll 70/670/0.54, pitch 70/670/0.54, yaw 70/670/0.54 (BF 4.4 defaults)
local rc = { 7, 54, 67, 67, 67, 0, 50, 0, 0x6C, 0x07, 54, 7, 7, 54, 0, 100, 0xE8, 0x03, 0xE8, 0x03, 0xE8, 0x03, 3 }

-- 1. parse + columns + read-only rules
local r = T.rates(rc, 1.46)
ok(r and r.type == "ACTUAL" and r.writable, "ACTUAL rates, writable on 1.46")
ok(r.cols[1][2](rc[T.byte(1, 1)]) == 70 and r.cols[2][2](rc[T.byte(2, 2)]) == 670 and r.cols[3][2](rc[T.byte(3, 3)]) == "0.54",
  "grid cells: centre 70, max 670, expo 0.54")
ok(not T.rates(rc, 1.50).writable and T.rates(rc, 1.49).writable, "2026.12 (1.49) writable, unknown newer API = read-only")
ok(not T.rates(rc, 1.48).writable and T.rates(rc, 1.47).writable and T.rates(rc, 1.44).writable and not T.rates(rc, 1.43).writable, "only the checked APIs: 1.48 and 1.43 read-only")
ok(not T.rates(rc, 1.43).writable, "older API = read-only")
ok(T.rates({ 1, 2, 3 }, 1.46) == nil, "short reply = no rates")
local odd = T.copy(rc); odd[23] = 9
ok(not T.rates(odd, 1.46).writable and T.rates(odd, 1.46).type == "TYPE 9", "unknown rates type = read-only")

-- 2. ACTUAL curve: centre slope at 0, max at full stick
ok(math.abs(T.actual(rc, 1, 1) - 670) < 0.01 and math.abs(T.actual(rc, 1, -1) + 670) < 0.01, "full stick = max rate")
ok(math.abs(T.actual(rc, 1, 0.001) / 0.001 - 70) < 1, "centre sensitivity = 70 deg/s")

-- 3. hex backup round trip, diff
ok(T.diff(T.unhex(T.hex(rc)), rc) == 0, "hex backup round trip")
local new = T.copy(rc); new[3] = 80
ok(T.diff(rc, new) == 1, "one change counted")

-- 4. write path with a fake FC
local function fc(opts)
  local m = { log = {}, mem = T.copy(rc) }
  function m.request(cmd, payload, cb)
    m.log[#m.log + 1] = cmd
    if cmd == 150 then
      local s = { 125, 0, 0, 0, 0, 0, opts.armed and 1 or 0, 0, 0, 0, 0, 20, 0, 4, 0, 0, 26, 0, 0, 0, 0, 0 }
      return cb(s)
    elseif cmd == 204 then
      if not opts.ignore then m.mem = T.copy(payload) end
      if opts.lost then return cb(nil, "timeout") end
      return cb({})
    elseif cmd == 250 then return cb({})
    elseif cmd == 111 then return cb(T.copy(m.mem)) end
  end
  return m
end
local res
local m = fc({})
T.writer(m, P, function() return 1.46 end).run(111, 204, new, function(o, msg) res = { o, msg } end)
ok(res[1] and table.concat(m.log, ",") == "150,204,250,111", "write path order: " .. table.concat(m.log, ","))
ok(m.mem[3] == 80, "FC holds the new value")

m = fc({ armed = true })
T.writer(m, P, function() return 1.46 end).run(111, 204, new, function(o, msg) res = { o, msg } end)
ok(not res[1] and res[2]:match("Armed") and table.concat(m.log, ",") == "150", "armed: nothing written")

m = fc({ ignore = true })
T.writer(m, P, function() return 1.46 end).run(111, 204, new, function(o, msg) res = { o, msg } end)
ok(not res[1] and res[2] == "Check failed at byte 3", "read-back mismatch reported: " .. tostring(res[2]))

local kind
m = fc({})
T.writer(m, P, function() return 1.46 end).run(111, 204, new, function(o, msg) res = { o, msg } end, nil, { rate = 2 })
ok(not res[1] and res[2]:match("Profile changed on the FC %(was 2") and table.concat(m.log, ",") == "150", "other profile on the FC: nothing written")
m = fc({ lost = true })
T.writer(m, P, function() return 1.46 end).run(111, 204, new, function(o, msg, _, k) res = { o, msg }; kind = k end)
ok(res[1] and table.concat(m.log, ",") == "150,204,111,250,111", "write reply lost, but it landed: read back, then saved")
m = fc({ lost = true, ignore = true })
T.writer(m, P, function() return 1.46 end).run(111, 204, new, function(o, msg, _, k) res = { o, msg }; kind = k end)
ok(not res[1] and kind == "none" and table.concat(m.log, ",") == "150,204,111", "write lost and not landed: nothing changed, not re-sent")

-- 141: Betaflight recalculates the filter cutoffs on the write (bytes 20-27, 38-45 change): still saved
do
  local mem = {}; for k = 1, 53 do mem[k] = 0 end; mem[18], mem[19], mem[36], mem[37] = 1, 100, 1, 100
  local nw = T.copy(mem); nw[37] = 120
  local log = {}
  local f = { request = function(cmd, payload, cb)
    log[#log + 1] = cmd
    if cmd == 150 then return cb({ 125, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 20, 0, 4, 0, 0, 26, 0, 0, 0, 0, 0 })
    elseif cmd == 141 then mem = T.copy(payload); mem[20] = 77; mem[38] = 88; return cb({})
    elseif cmd == 250 then return cb({})
    elseif cmd == 140 then return cb(T.copy(mem)) end
  end }
  local r
  T.writer(f, P, function() return 1.46 end).run(140, 141, nw, function(o, msg) r = { o, msg } end, nil, nil, T.check140(nw))
  ok(r[1] and r[2] == "Saved and checked", "141: recalculated filter bytes are not a failed check: " .. tostring(r[2]))
end

-- BETAFLIGHT rates curve (applyBetaflightRates): RC rate 1.00, super 0.70, expo 0 -> 667 deg/s at full stick
local bfr = {}; for k = 1, 30 do bfr[k] = 0 end
local ax = T.AXES[1]; bfr[ax[1]], bfr[ax[2]], bfr[ax[3]] = 100, 0, 70
ok(math.abs(T.curve("BETAFLIGHT", bfr, 1, 1) - 666.7) < 1 and math.abs(T.curve("BETAFLIGHT", bfr, 1, 0.5) - 153.8) < 1, "Betaflight rates curve")
-- KISS / Raceflight as fc/rc.c; every type's Configurator starting values land near 667 deg/s at full stick
ok(math.abs(T.curve("KISS", bfr, 1, 1) - 666.7) < 1 and math.abs(T.curve("KISS", bfr, 1, 0.5) - 153.8) < 1, "KISS curve")
do
  local rf = T.defaults(bfr, "RACEFLIGHT")
  ok(rf[23] == 1 and rf[1] == 37 and rf[2] == 50 and rf[3] == 80 and rf[13] == 37 and rf[5] == 80, "Raceflight starting values, type 1")
  ok(math.abs(T.curve("RACEFLIGHT", rf, 1, 1) - 666) < 0.5 and math.abs(T.curve("RACEFLIGHT", rf, 1, 0.5) - 161.875) < 0.01, "Raceflight curve")
  for _, ty in ipairs({ "BETAFLIGHT", "KISS", "ACTUAL", "QUICK", "RACEFLIGHT" }) do
    local d = T.defaults(bfr, ty)
    ok(T.RTYPE[d[23]] == ty and math.abs(T.curve(ty, d, 3, 1) - 668) < 4, ty .. " starting values: 666-670 deg/s yaw")
  end
  ok(T.defaults(bfr, "NOPE") == nil and bfr[23] == 0, "unknown type: nil, the old bytes untouched")
end
do local c = {}; for k, v in pairs(bfr) do c[k] = v end; c[17], c[18] = 244, 1; ok(math.abs(T.curve("BETAFLIGHT", c, 1, 1) - 500) < 0.01 and math.abs(T.curve("BETAFLIGHT", c, 1, -1) + 500) < 0.01, "rate_limit 500 caps the curve") end

-- 5. simplified tuning needs 53 bytes
local s = {}; for i = 1, 53 do s[i] = 100 end; s[1] = 1
ok(T.simple(s, 1.46).on and T.simple(s, 1.46).writable and T.simple({ 1 }, 1.46) == nil, "simplified tuning parse")

-- PID preview (MSP 142): request = first 17 bytes, reply 18 bytes, a line of what changes
do
  local r = T.pidReq({ 1, 100, 100, 100, 100, 100, 100, 100, 100, 0, 0, 0, 0, 0, 0, 0, 0, 5, 5 })
  ok(#r == 17 and r[2] == 100 and r[17] == 0, "pidReq: 17 bytes")
  local a = T.pids({ 45, 80, 30, 30, 120, 0, 47, 84, 34, 34, 125, 0, 45, 80, 0, 0, 120, 0 })
  local b = T.pids({ 48, 80, 32, 32, 44, 1, 50, 84, 36, 36, 125, 0, 45, 80, 0, 0, 120, 0 })
  ok(a and a[1][5] == 120 and b[1][5] == 300, "pids: F is u16")
  ok(T.pidLine(a, b) == "Roll P 45>48 D 30>32 FF 120>300   Pitch P 47>50 D 34>36", "pidLine: " .. tostring(T.pidLine(a, b)))
  ok(T.pidLine(a, a) == "Same PIDs" and T.pids({ 1, 2 }) == nil, "pidLine same / short reply")
end

-- rates type switch: max kept, curve close (within 8 % of max at 1/4, 1/2, 3/4 stick), both ways
do
  local act = { 7, 54, 67, 67, 67, 0, 50, 0, 0x6C, 0x07, 54, 7, 7, 54, 0, 100, 0xE8, 0x03, 0xE8, 0x03, 0xE8, 0x03, 3 }
  local bf = T.convert(act, "BETAFLIGHT")
  ok(bf and bf[23] == 0, "Actual to Betaflight: type byte 0")
  local worst = 0
  for a = 1, 3 do for _, x in ipairs({ 0.25, 0.5, 0.75, 1 }) do
    local d = math.abs(T.curve("BETAFLIGHT", bf, a, x) - T.actual(act, a, x)) / T.actual(act, a, 1)
    worst = math.max(worst, d)
  end end
  ok(worst < 0.08, string.format("Betaflight copy within 8 %% (worst %.1f %%)", worst * 100))
  local back = T.convert(bf, "ACTUAL")
  local w2 = 0
  for a = 1, 3 do for _, x in ipairs({ 0.25, 0.5, 0.75, 1 }) do
    w2 = math.max(w2, math.abs(T.actual(back, a, x) - T.actual(act, a, x)) / T.actual(act, a, 1))
  end end
  ok(back[23] == 3 and w2 < 0.08, string.format("and back to Actual within 8 %% (worst %.1f %%)", w2 * 100))
  ok(T.convert(act, "ACTUAL") == nil and T.convert(act, "KISS") == nil, "same type / other types: nil")
  -- a typical Betaflight 4.x default: RC rate 1.00, super 0.70, expo 0
  local d = T.copy(act); d[23] = 0
  for a = 1, 3 do local ax = T.AXES[a]; d[ax[1]], d[ax[2]], d[ax[3]] = 100, 0, 70 end
  local ac = T.convert(d, "ACTUAL")
  ok(ac and math.abs(T.actual(ac, 1, 1) - T.bf(d, 1, 1)) <= 10, "BF 1.00 / 0.70 max " .. math.floor(T.bf(d, 1, 1)) .. " kept: " .. (ac and math.floor(T.actual(ac, 1, 1)) or "?"))
end

do   -- one axis of the conversion per call stays far under the radio's 20 000 instructions
  local act = { 7, 54, 67, 67, 67, 0, 50, 0, 0x6C, 0x07, 54, 7, 7, 54, 0, 100, 0xE8, 0x03, 0xE8, 0x03, 0xE8, 0x03, 3 }
  local job, worst, n = T.convertJob(act, "BETAFLIGHT"), 0, 0
  for _ = 1, 9 do
    local c = 0
    debug.sethook(function() c = c + 1 end, "", 1)
    job()
    debug.sethook()
    worst = math.max(worst, c)
  end
  ok(worst < 4000, "conversion: " .. worst .. " instructions per step")
end

-- try: write + read back, no 250
do
  local log, mem = {}, { [111] = { 1, 2, 3 } }
  local fake = { request = function(cmd, payload, cb)
    log[#log + 1] = cmd
    if cmd == 150 then return cb({ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }) end
    if cmd == 204 then mem[111] = { table.unpack(payload) }; return cb({}) end
    if cmd == 111 then return cb({ table.unpack(mem[111]) }) end
    return cb({})
  end }
  local P = { statusEx = function() return { armed = false } end }
  local W2 = T.writer(fake, P, function() return 1.46 end)
  local res
  W2.run(111, 204, { 4, 5, 6 }, function(ok, msg, back, kind) res = { ok, msg, kind } end, nil, nil, nil, true)
  local saw250 = false
  for _, c in ipairs(log) do if c == 250 then saw250 = true end end
  ok(res and res[1] and res[3] == "trying" and not saw250, "try: written, read back, no 250 (" .. table.concat(log, ",") .. ")")
end

-- the confirm sheet's lines: old > new in the Configurator's words; a type switch shows max °/s per axis
do
  local old = {}
  for k = 1, 23 do old[k] = 0 end
  old[1], old[3], old[2], old[23] = 7, 67, 54, 3                 -- ACTUAL roll: centre 70, max 670, expo 0.54
  old[13], old[4], old[14], old[12], old[5], old[11] = 7, 67, 54, 7, 67, 54
  local new = {}; for k = 1, 23 do new[k] = old[k] end
  new[1] = 8
  local l = T.changeLines(111, old, new)
  ok(#l == 1 and l[1] == "Roll Center Sensitivity 70 > 80", "rates line: " .. tostring(l[1]))
  local conv = T.convert(old, "BETAFLIGHT")
  l = T.changeLines(111, old, conv)
  ok(l[1] == "Rates Type ACTUAL > BETAFLIGHT" and string.find(l[2] or "", "Roll max 670 > ", 1, true), "type switch lines: " .. tostring(l[2]))
  local s0, s1 = {}, {}
  for k = 1, 53 do s0[k] = 100; s1[k] = 100 end
  s1[3] = 110
  l = T.changeLines(140, s0, s1)
  ok(#l == 1 and l[1] == "Pitch Damping 1.00 > 1.10", "PID line: " .. tostring(l[1]))
  ok(#T.SIMPLE == 8 and T.SIMPLE[1][1] == "Damping" and T.SIMPLE[8][1] == "Master Multiplier", "8 sliders in Betaflight's order")
end

-- filters: names and on / off shown as Betaflight's TX Lua page, listed in the confirm
do
  local a = {}; for k = 1, 60 do a[k] = 100 end
  a[36], a[18] = 0, 1
  local b = T.copy(a); b[36], b[37] = 1, 110
  local l = T.changeLines(140, a, b)
  ok(table.concat(l, "|") == "Gyro Tuning OFF > ON|Gyro Multiplier 1.00 > 1.10", "filter change lines: " .. table.concat(l, "|"))
end
print(fails == 0 and "all tune tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)