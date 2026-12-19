-- Self-tests for msp.lua + parse.lua on the PC:  lua tests/test_msp.lua   (from the project folder)
-- A fake FC answers 0x7A requests with chunked 0x7B replies, as Betaflight does over CRSF.
if not bit32 then   -- PC Lua 5.4 has no bit32; EdgeTX (5.3 build) does
  bit32 = { band = function(a, b) return a & b end, bxor = function(a, b) return a ~ b end }
end
local DIR = "src/WIDGETS/QuadDeck/"
local P = dofile(DIR .. "parse.lua")
local fails = 0
local function ok(c, what) if not c then fails = fails + 1; print("FAIL " .. what) end end

-- fake link ------------------------------------------------------------------------------------
local toRadio, sent, ready = {}, {}, true
local replies = {}                     -- cmd -> reply bytes
local CH = 57                          -- reply bytes per CRSF frame after dest/orig/status
local fcSeq = 0
local function fcAnswer(cmd)
  local body = replies[cmd]
  if not body then return end
  local all = #body >= 255 and { 0xFF, cmd, #body % 256, #body // 256 } or { #body, cmd }   -- jumbo, as msp_shared.c
  for _, x in ipairs(body) do all[#all + 1] = x end
  local i, first = 1, true
  repeat
    local f = { 0xEA, 0xC8, fcSeq + 0x20 + (first and 0x10 or 0) }
    fcSeq = (fcSeq + 1) % 16
    while i <= #all and #f - 3 < CH do f[#f + 1] = all[i]; i = i + 1 end
    toRadio[#toRadio + 1] = { 0x7B, f }
    first = false
  until i > #all
end
local reqBuf = {}
local function push(t, f)
  if not t then return ready end
  sent[#sent + 1] = { t, f }
  if bit32.band(f[3], 0x10) ~= 0 then reqBuf = {} end
  for i = 4, #f do reqBuf[#reqBuf + 1] = f[i] end
  if #reqBuf >= reqBuf[1] + 3 then fcAnswer(reqBuf[2]) end   -- size, cmd, payload, crc all in
  return true
end
local function pop()
  local x = table.remove(toRadio, 1)
  if x then return x[1], x[2] end
end

local msp = dofile(DIR .. "msp.lua")(push, pop)
local now = 0
local function run(n) for _ = 1, n or 20 do now = now + 50; msp.tick(now, true) end end

-- 1. request frame layout (as Betaflight's TX scripts)
local got
replies[1] = { 0, 1, 46 }
msp.request(1, nil, function(b, e) got = { b, e } end)
run(1)
local f = sent[1][2]
run()
ok(sent[1][1] == 0x7A and f[1] == 0xC8 and f[2] == 0xEA, "request header")
ok(bit32.band(f[3], 0x30) == 0x30 and f[4] == 0 and f[5] == 1 and f[6] == 1, "request status/size/cmd/crc")

-- 1b. a reply of 255+ bytes (BOXNAMES on a big build): jumbo header, size in the next two bytes
do
  local big = {}; for k = 1, 300 do big[k] = 65 + k % 26 end
  replies[116] = big
  local gb
  msp.request(116, nil, function(b) gb = b end)
  run(40)
  ok(gb and #gb == 300 and gb[1] == big[1] and gb[300] == big[300], "jumbo reply: 300 bytes, first and last right")
end

-- 2. API version, one-chunk reply
replies[1] = { 0, 1, 46 }
msp.request(1, nil, function(b, e) got = { b, e } end)
run()
local api = got[1] and P.api(got[1])
ok(api and api.v == 1.46, "api 1.46")

-- 3. long reply over several chunks (MODE_RANGES, 20 slots = 80 bytes)
local mr = {}
for s = 1, 20 do for k = 1, 4 do mr[#mr + 1] = 0 end end
local function slot(n, id, aux, lo, hi) local i = (n - 1) * 4; mr[i + 1], mr[i + 2], mr[i + 3], mr[i + 4] = id, aux, (lo - 900) / 25, (hi - 900) / 25 end
slot(1, 0, 0, 1700, 2100)     -- ARM on AUX1 high
slot(2, 1, 1, 1300, 1700)     -- ANGLE on AUX2 middle
slot(3, 35, 1, 1700, 2100)    -- TURTLE on AUX2 high
replies[34] = mr
got = nil
msp.request(34, nil, function(b, e) got = { b, e } end)
run()
local ranges = got and P.modeRanges(got[1])
ok(ranges and #ranges == 3, "3 mode ranges from 80 bytes over 2 chunks")
ok(ranges and ranges[2].aux == 1 and ranges[2].lo == 1300 and ranges[2].hi == 1700, "ANGLE range in µs")
ok(P.boxName(ranges[3].id) == "FLIP OVER AFTER CRASH" and P.shortName(ranges[3].id) == "TURTLE" and P.boxName(99) == "MODE 99", "box names")

-- 4. MODE_RANGES_EXTRA: slot 3 linked with AND to ARM
local ex = { 20 }
for s = 1, 20 do ex[#ex + 1] = mr[(s - 1) * 4 + 1]; ex[#ex + 1] = 0; ex[#ex + 1] = 0 end
ex[2 + 3 * 2 + 1], ex[2 + 3 * 2 + 2] = 1, 36
P.modeExtra(ex, ranges)
ok(ranges[3].logic == "AND" and ranges[3].linked == 36 and ranges[1].logic == "OR", "AND link")

-- 5. STATUS_EX: armed bit, profiles, arming flags THROTTLE + ANGLE, ARMSWITCH = last flag
local function statusEx(modes, flags, count, reboot)
  local b = { 125, 0, 0, 0, 0x23, 0, modes, 0, 0, 0, 0, 20, 0, 4, 1, 0, count }
  for k = 0, 3 do b[#b + 1] = math.floor(flags / 256 ^ k) % 256 end
  b[#b + 1] = reboot and 1 or 0
  return b
end
local s = P.statusEx(statusEx(0, 2 ^ 7 + 2 ^ 8, 26), 1.46)
ok(s and not s.armed and s.flags[1] == "THROTTLE" and s.flags[2] == "ANGLE", "flags THROTTLE, ANGLE")
ok(s.pidProfile == 1 and s.rateProfile == 2 and s.pidCount == 4, "profiles")
s = P.statusEx(statusEx(1, 2 ^ 25, 26, true), 1.46)
ok(s.armed and s.flags[1] == "ARMSWITCH" and s.rebootNeeded, "armed, ARMSWITCH, reboot")
ok(P.armFlagName(3, 26, 1.44) == "BADRX" and P.armFlagName(3, 26, 1.46) == "NOT_DISARMED", "bit 3 name per version")
ok(P.armFlagName(25, 29, 1.47) == "FLIP_SWITCH" and P.armFlagName(28, 29, 1.47) == "ARM_SWITCH", "2025.12 flags")
ok(P.armFlagName(28, 30, 1.49) == "AUTOPILOT_SW" and P.armFlagName(29, 30, 1.49) == "ARM_SWITCH" and P.armFlagName(25, 30, 1.49) == "FLIP_SWITCH", "2026.12 flags")
s = P.statusEx(statusEx(0, 2 ^ 31, 32), 1.50)
ok(s.flags[1] == "ARM_SWITCH", "bit 31 (top bit) read; unknown API: last flag is the ARM switch")
s = P.statusEx(statusEx(0, 2 ^ 29, 32), 1.50)
ok(s.flags[1] == "FLAG 29", "unknown API: other flags not guessed")
local bc = P.batteryConfig({ 33, 43, 35, 0x14, 0x05, 1, 2, 0x4A, 0x01, 0xAE, 0x01, 0x5E, 0x01 })
ok(bc.capacity == 1300 and bc.min == 3.30 and bc.warn == 3.50 and bc.realCurrent == false, "battery config, virtual current")
ok(P.statusEx({ 1, 2, 3 }) == nil, "short STATUS_EX rejected")

-- 6. UID, name, VTX
ok(P.uid({ 0x3A, 1, 2, 3, 4, 5, 6, 7, 8, 9, 0xC9, 0x02 }).uid == "3A010203040506070809C902", "uid hex")
ok(P.name({ 65, 73, 82, 55, 53, 32 }).name == "AIR75", "name trimmed")
ok(P.vtx({ 3, 1, 1, 2, 0, 0x6C, 0x16 }).kind == "analog" and P.vtx({ 3, 1, 1, 2, 0, 0x6C, 0x16 }).freq == 5740, "vtx analog")
ok(P.vtx({ 5 }).kind == "digital" and P.vtx({ 0 }).kind == nil and P.vtx({ 0xFF }).kind == nil, "vtx digital / none")

-- 7. no reply: asked again after the quiet second, then the 5 s watchdog clears it (err "noreply")
got = nil
local before7 = #sent
msp.request(77, nil, function(b, e) got = { b, e } end)
run(120)
ok(got and got[2] == "noreply", "watchdog after retries")
ok(#sent - before7 == 2, "read asked twice in 5 s (quiet second between)")
ok(not msp.busy(), "queue empty after timeout")

-- 8. not allowed (armed): nothing is sent; cancel reports to every caller
local before, n = #sent, 0
msp.request(1, nil, function(_, e) if e == "cancelled" then n = n + 1 end end)
msp.request(150, nil, function(_, e) if e == "cancelled" then n = n + 1 end end)
for _ = 1, 20 do now = now + 50; msp.tick(now, false) end
ok(#sent == before, "nothing sent while not allowed")
msp.cancel()
ok(n == 2 and not msp.busy(), "cancel reports to both")

-- 9. write with payload longer than one frame: chunked, CRC last, 0x7C
replies[200] = {}
got = nil
local pl = {}
for i = 1, 20 do pl[i] = i end
before = #sent
msp.request(200, pl, function(b, e) got = { b, e } end, true)
run()
local frames, crc, data = 0, 0, {}
for i = before + 1, #sent do frames = frames + 1; ok(sent[i][1] == 0x7C, "write frame type"); for k = 4, #sent[i][2] do data[#data + 1] = sent[i][2][k] end end
for i = 1, #data - 1 do crc = bit32.bxor(crc, data[i]) end
ok(frames == 4 and data[1] == 20 and data[2] == 200 and data[#data] == crc, "write: 4 frames of 7, size, cmd, CRC")
ok(got and got[2] == nil, "write acknowledged")

-- VTX table, blackbox, sensor meters
local function chars(t) local o = {}; for k = 1, #t do o[k] = string.byte(t, k) end; return o end
local function cat(...) local t = {}; for _, a in ipairs({ ... }) do for _, v in ipairs(a) do t[#t + 1] = v end end; return t end
local RB = cat({ 5, 8 }, chars("RACEBAND"), { string.byte("R"), 1, 8 },
  { 0x1A, 0x16, 0x2D, 0x16, 0x40, 0x16, 0x53, 0x16, 0x66, 0x16, 0x79, 0x16, 0x8C, 0x16, 0x9F, 0x16 })
local band = P.vtxBand(RB, 5)
ok(band and band.letter == "R" and band.name == "RACEBAND" and band.count == 8 and band.freqs[1] == 5658 and band.freqs[8] == 5791, "VTX band R")
ok(P.vtxBand(RB, 4) == nil, "band reply for another index is refused")
local pw = P.vtxPower(cat({ 2, 25, 0, 3 }, chars("25 ")), 2)
ok(pw and pw.value == 25 and pw.label == "25", "VTX power level")
local v = P.vtx({ 3, 5, 4, 2, 0, 0x89, 0x16, 1, 0, 0, 0, 1, 5, 8, 4 })
ok(v.kind == "analog" and v.band == 5 and v.channel == 4 and v.powers == 4 and v.freq == 5769, "VTX config with table")
local fl = P.flash({ 3, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0x80, 0 })
ok(fl and fl.pct == 50, "blackbox half full")
ok(P.flash({ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }) == nil, "no blackbox chip")
local mx = P.mixer({ 3, 1 })
ok(mx and mx.name == "Quad X" and mx.motors == 4 and mx.propsOut, "mixer: quad X, props out")
ok(P.mixer({ 3, 0 }).propsOut == false, "mixer: props in")
ok(P.mixer({ 99, 0 }) == nil and P.mixer({ 3 }) == nil, "mixer: unknown or short = nil")
local vm = P.meter({ 1, 5, 10, 0, 110, 10, 1 }, "v")
ok(vm and vm.scale == 110 and vm.divval == 10, "voltage meter")
local cm = P.meter({ 2, 6, 10, 1, 0x90, 0x01, 0xFF, 0xFF, 6, 80, 2, 0, 0, 0, 0 }, "a")
ok(cm and cm.scale == 400 and cm.offset == -1 and cm.type == 1, "current meter (ADC, id 10)")
ok(P.meter({ 1, 4, 10, 0, 110, 10 }, "v") == nil, "short sub-frame: read-only")

-- 10. A4: a late reply inside the quiet window is ignored; a write is never re-sent; a new craft cancels
local held = {}
local function hold() while #toRadio > 0 do held[#held + 1] = table.remove(toRadio, 1) end end
replies[90] = { 1 }
got = nil
msp.request(90, nil, function(b, e) got = { b, e } end)
run(1); hold()                                   -- the FC answers, but late
for _ = 1, 32 do now = now + 50; msp.tick(now, true); hold() end    -- 1.6 s: timed out, quiet window open
for _, x in ipairs(held) do toRadio[#toRadio + 1] = x end
held = {}
run(1)
ok(got == nil, "late reply in the quiet window ignored")
run(40)
ok(got and got[2] == nil and got[1][1] == 1, "asked again after the quiet second, then answered")
replies[201] = nil
got = nil
local w0 = #sent
msp.request(201, { 1, 2 }, function(b, e) got = { b, e } end, true)
run(60)
ok(got and got[2] == "timeout" and #sent - w0 == 1, "write not re-sent on timeout")
local why
msp.setUid("A")
msp.request(1, nil, function(_, e) why = e end)
msp.setUid("B")
ok(why == "cancelled" and not msp.busy(), "new craft UID cancels the old questions")

-- current scale is int16: a sensor wired backwards reads negative, not 65 436
do local m = P.meter({ 1, 6, 10, 1, 0x9C, 0xFF, 0, 0 }, "a"); ok(m and m.scale == -100, "negative current scale: " .. tostring(m and m.scale)) end

-- nothing asked: frames stay in the shared queue for other Lua scripts (ELRS / Betaflight TX Lua)
toRadio = { { 0x2B, { 0xEA, 0xEE, 1 } } }
run(3)
ok(#toRadio == 1, "idle: the shared CRSF queue is left alone")
-- safety: nothing waits for the next link; a write is checked before every frame; asked for one quad, never another
do
  local m = dofile(DIR .. "msp.lua")(push, pop)
  local t0, e = 100000, nil
  replies[204] = {}
  m.request(204, { 1, 2, 3 }, function(b, err) e = err end, true)        -- tapped while the link is down
  m.tick(t0, false)
  ok(e == "cancelled" and not m.busy(), "link down: a queued write is dropped, not kept for the next quad")
  local n0 = #sent
  m.tick(t0 + 50, true); m.tick(t0 + 100, true)
  ok(#sent == n0, "link back: nothing old goes out")
  -- the gate says no: nothing sent, err refused with the reason
  local why = "ARM switch on"
  m.writeGate = function() return why end
  e = nil
  m.request(204, { 1, 2, 3 }, function(b, err) e = err end, true)
  m.tick(t0 + 150, true)
  ok(e == "refused" and m.why == "ARM switch on" and #sent == n0, "gate closed: refused before the first frame")
  -- a long write: the gate closes after its first frame, the rest (and the last frame) never go
  why = nil
  local big = {}; for k = 1, 30 do big[k] = k end
  e = nil
  m.request(204, big, function(b, err) e = err end, true)
  m.tick(t0 + 200, true)
  local n1 = #sent
  ok(n1 == n0 + 1, "first frame of the long write sent")
  why = "Armed"
  m.tick(t0 + 250, true)
  ok(e == "refused" and #sent == n1, "armed mid-write: the rest is not sent")
  -- reads are not gated
  m.writeGate = function() return "Armed" end
  replies[1] = { 0, 1, 46 }; local rb
  m.request(1, nil, function(b) rb = b end)
  for k = 1, 6 do m.tick(t0 + 300 + k * 50, true) end
  ok(rb and rb[3] == 46, "reads still go when writes are closed")
  -- a request made for quad A, sent only while A is the quad
  m.writeGate = nil
  m.setUid("A")
  e = nil
  m.request(1, nil, function(b, err) e = err end)
  m.setUid(nil); m.setUid("B")                                           -- reconnect, then B is identified
  m.tick(t0 + 700, true)
  ok(e == "cancelled", "asked for quad A, not sent to quad B")
end
toRadio = {}
print(fails == 0 and "all MSP tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
