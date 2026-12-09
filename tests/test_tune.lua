-- Self-tests for tune.lua:  lua tests/test_tune.lua
if not bit32 then bit32 = { band = function(a, b) return a & b end, bxor = function(a, b) return a ~ b end } end
local DIR = "src/WIDGETS/TXLauncher/"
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
ok(not T.rates(rc, 1.48).writable, "unknown newer API = read-only")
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

-- 5. simplified tuning needs 53 bytes
local s = {}; for i = 1, 53 do s[i] = 100 end; s[1] = 1
ok(T.simple(s, 1.46).on and T.simple(s, 1.46).writable and T.simple({ 1 }, 1.46) == nil, "simplified tuning parse")

print(fails == 0 and "all tune tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
