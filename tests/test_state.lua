-- Self-tests for state.lua:  lua tests/test_state.lua   (from the project folder)
if not bit32 then bit32 = { band = function(a, b) return a & b end, bxor = function(a, b) return a ~ b end } end
local DIR = "src/WIDGETS/QuadDeck/"
local P = dofile(DIR .. "parse.lua")
local fails = 0
local function ok(c, what) if not c then fails = fails + 1; print("FAIL " .. what) end end

-- fake MSP: records requests, test answers them; tick() refuses to send when not allowed
local function fakeMsp()
  local m = { q = {}, sent = {}, allowedLog = {} }
  function m.request(cmd, pl, cb) m.q[#m.q + 1] = { cmd = cmd, cb = cb, page = pl and pl[1] } end
  function m.busy() return #m.q > 0 end
  function m.cancel() local q = m.q; m.q = {}; for _, r in ipairs(q) do r.cb(nil, "cancelled") end end
  function m.tick(_, allowed) m.allowed = allowed; if allowed and m.q[1] then m.sent[#m.sent + 1] = m.q[1].cmd end end
  function m.answer(replies)   -- answer the head of the queue
    local r = table.remove(m.q, 1)
    if r then local b = replies[r.page and (r.cmd .. "/" .. r.page) or r.cmd]; r.cb(b, (not b) and "timeout" or nil) end
    return r and r.cmd
  end
  return m
end
local function fakeStore()
  local t = { data = {}, writes = 0 }
  function t.load(k) return t.data[k] end
  function t.save(k, v) t.data[k] = v; t.writes = t.writes + 1 end
  return t
end

local R = {
  [1] = { 0, 1, 46 },
  [2] = { 66, 84, 70, 76 },
  [3] = { 4, 5, 2 },
  [4] = { 83, 52, 48, 53, 0, 0, 2, 0, 9, 83, 84, 77, 51, 50, 70, 52, 48, 53, 15, 83, 80, 69, 69, 68, 89, 66, 69, 69, 70, 52, 48, 53, 86, 52, 4, 83, 80, 66, 69 },
  [160] = { 0x3A, 1, 2, 3, 4, 5, 6, 7, 8, 9, 0xC9, 0x02 },
  [130] = { 6, 0x14, 0x05, 210, 0, 0, 0, 0, 0 },          -- MSP_BATTERY_STATE: 6 cells detected
  [10] = { 65, 73, 82, 55, 53 },
  [88] = { 5 },
  [34] = { 0, 0, 32, 48, 1, 1, 16, 32 },
  [238] = { 2, 0, 0, 0, 1, 0, 0 },
  [119] = { 0, 1, 2, 35 },
}
local status = { 125, 0, 0, 0, 0x23, 0, 0, 0, 0, 0, 0, 20, 0, 4, 0, 0, 26, 128, 0, 0, 0, 0 } -- THROTTLE

-- 1. connect: reads in order, craft identified, nothing written to the FC
local msp, store = fakeMsp(), fakeStore()
local st = dofile(DIR .. "state.lua")(msp, P, store)
local now = 0
local function step(inp) now = now + 100; st.update(now, inp) end
step({ link = true, fm = "ACRO*", page = "FLY" })
local order = {}
for _ = 1, 18 do local c = msp.answer(R); if c then order[#order + 1] = c end end
ok(table.concat(order, ",") == "1,2,3,4,160,10,88,32,130,34,238,119,70,42,150,111,140", "connect read order: " .. table.concat(order, ","))
ok(st.fc.cells == 6, "cells from the FC: " .. tostring(st.fc.cells))
ok(st.craft and st.craft.name == "AIR75" and st.craft.video == "digital" and st.newCraft, "new craft identified")
ok(st.fc.ranges[2].lo == 1300, "mode ranges kept")
ok(st.fc.variant == "Betaflight" and st.fc.version == "4.5.2" and st.fc.board == "SPEEDYBEEF405V4", "firmware: " .. tostring(st.fc.variant) .. " " .. tostring(st.fc.version) .. " " .. tostring(st.fc.board))
ok(store.data["last"] and not store.data[st.craft.uid], "new craft only remembered as last, not saved as a profile")

-- 2. STATUS_EX polled once a second while disarmed on FLY, every 5 s elsewhere; ESC temps every 5 s
step({ link = true, fm = "ACRO*", page = "FLY" })
ok(msp.q[1] and msp.q[1].cmd == 150 and msp.q[2] and msp.q[2].cmd == 134, "STATUS_EX + ESC temps asked on FLY")
R[150] = status
R[134] = { 4, 40, 0, 0, 0, 0, 0, 55, 0, 0, 41, 0, 0 }
msp.answer(R); msp.answer(R)
ok(st.fc.status and st.fc.status.flags[1] == "THROTTLE", "arming flag read")
ok(st.fc.escTemp == 55, "hottest ESC read")
step({ link = true, fm = "ACRO*", page = "FLY" })
ok(#msp.q == 0, "not again within a second")
local asked = 0
for _ = 1, 60 do
  step({ link = true, fm = "ACRO*", page = "TUNE" })
  for _, r in ipairs(msp.q) do if r.cmd == 150 then asked = asked + 1 end end
  while msp.answer(R) do end
end
ok(asked == 1, "other pages: STATUS_EX every 5 s only (" .. asked .. " in 6 s)")

-- 3. arming: queue dropped, nothing allowed
step({ link = true, fm = "ACRO*", page = "FLY" })
ok(#msp.q >= 1 and msp.q[1].cmd == 150, "status queued before arming")
step({ link = true, fm = "ACRO", page = "FLY" })
ok(st.armed and #msp.q == 0 and msp.allowed == false, "armed: queue cancelled, MSP not allowed")
for _ = 1, 20 do step({ link = true, fm = "ACRO", page = "FLY" }) end
ok(#msp.q == 0, "no MSP while armed")

-- 4. link lost while armed = failsafe; craft still shown
step({ link = false, page = "FLY" })
ok(st.link == "lost" and st.failsafe and st.lastArmed, "failsafe, not a landing")
ok(st.craft and st.craft.name == "AIR75", "craft kept after link loss")

-- 5. radio restart with the quad unplugged: last craft still there
local st2 = dofile(DIR .. "state.lua")(fakeMsp(), P, store)
ok(st2.craft and st2.craft.name == "AIR75" and st2.link == "none", "last used craft shown after restart")

-- 6. link back while armed (after failsafe): no reads until disarmed
local m3 = fakeMsp()
local st3 = dofile(DIR .. "state.lua")(m3, P, fakeStore())
now = 0
st3.update(100, { link = true, fm = "ANGL", page = "FLY" })
ok(st3.armed and #m3.q == 0, "armed on connect: no reads")

-- 7. old FC (API 1.40): MODE_RANGES_EXTRA skipped; a failed read is skipped, not fatal
local m4, R4 = fakeMsp(), {}
for k, v in pairs(R) do R4[k] = v end
R4[1] = { 0, 1, 40 }; R4[88] = nil
local st4 = dofile(DIR .. "state.lua")(m4, P, fakeStore())
st4.update(100, { link = true, fm = "ACRO*", page = "LINK" })
order = {}
for _ = 1, 18 do local c = m4.answer(R4); if c then order[#order + 1] = c end end
ok(table.concat(order, ",") == "1,2,3,4,160,10,88,32,130,34,119,70,42,150,111,140", "API 1.40 order: " .. table.concat(order, ","))
ok(st4.craft and st4.craft.video == nil, "missing VTX reply stays nil")

-- 8. receiver linked, FC silent: flagged, retried after 5 s, cleared when the FC answers
local m5 = fakeMsp()
local st5 = dofile(DIR .. "state.lua")(m5, P, fakeStore())
st5.update(100, { link = true, fm = nil, page = "FLY" })
m5.answer({})
ok(st5.fc.silent and not st5.reading, "FC silent flagged")
st5.update(2000, { link = true, page = "FLY" })
ok(#m5.q == 0, "no retry before 5 s")
st5.update(5200, { link = true, page = "FLY" })
m5.answer(R)
ok(not st5.fc.silent and st5.reading == 2, "retry after 5 s, FC answered")

-- 9. changed in Betaflight since last time: a known craft, pitch rate and capacity edited elsewhere
local function rates(pitch) local b = {}; for k = 1, 23 do b[k] = 50 end; b[4] = pitch; b[23] = 3; return b end
local function batt(cap) return { 33, 43, 35, cap % 256, math.floor(cap / 256), 1, 1, 74, 1, 174, 1, 94, 1 } end
local m6, s6 = fakeMsp(), fakeStore()
local R6 = {}
for k, v in pairs(R) do R6[k] = v end
R6[111], R6[32] = rates(67), batt(450)
local function connect(st_)
  st_.update(100, { link = true, fm = "ACRO*", page = "LINK" })
  for _ = 1, 18 do m6.answer(R6) end
  st_.update(200, { link = false, page = "LINK" })
end
local a6 = dofile(DIR .. "state.lua")(m6, P, s6)
connect(a6)
s6.save(a6.craft.uid, a6.craft); a6.newCraft = false   -- remembered
ok(a6.craft.fR1 and not a6.craft.chg, "first look kept, nothing reported")
R6[111], R6[32] = rates(70), batt(650)
local b6 = dofile(DIR .. "state.lua")(m6, P, s6)
connect(b6)
local chg = b6.craft.chg or ""
ok(chg:find("Rates Pitch", 1, true) and chg:find("Capacity 450 to 650", 1, true), "changes reported: " .. chg)
b6.snap(111, rates(80))
local c6 = dofile(DIR .. "state.lua")(m6, P, s6)
R6[111] = rates(80)
connect(c6)
ok(c6.craft.chg == chg, "own write not reported: " .. tostring(c6.craft.chg))

-- Betaflight 2025+: disarmed also ends in '!' (arming disabled) or '?' (GPS rescue not ready)
for _, fm in ipairs({ "ACRO!", "ANGL?", "ACRO*" }) do step({ link = true, fm = fm, page = "FLY" }); ok(not st.armed, fm .. " is disarmed") end
step({ link = true, fm = "ACRO", page = "FLY" }); step({ link = true, fm = "!FS!", page = "FLY" }); ok(st.armed, "!FS! while armed stays armed (no suffix in failsafe)")
step({ link = true, fm = "ACRO*", page = "FLY" }); step({ link = true, fm = "!FS!", page = "FLY" }); ok(not st.armed, "!FS! while disarmed stays disarmed")
step({ link = true, fm = "ACRO", page = "FLY" }); ok(st.armed, "no suffix: armed")
step({ link = true, fm = "ACRO*", page = "FLY" })

-- the link comes back while still armed (a short failsafe): the reads start once disarmed
do
  local reqs, cb = {}, nil
  local m = { request = function(c, _, f) reqs[#reqs + 1] = c; cb = f end, cancel = function() if cb then local f = cb; cb = nil; f(nil, "cancelled") end end,
    busy = function() return false end, tick = function() end, setUid = function() end }
  local S = dofile(DIR .. "state.lua")(m, P, { load = function() end, save = function() end })
  S.update(0, { link = true, fm = "ACRO*" }); S.update(100, { link = true, fm = "ACRO" })      -- armed: reads cancelled
  S.update(200, { link = false, fm = "ACRO" }); reqs = {}
  S.update(300, { link = true, fm = "ACRO" })
  for t = 400, 3000, 100 do S.update(t, { link = true, fm = "ACRO*" }) end
  ok(#reqs >= 1 and reqs[1] == 1, "reads start again after the relink: " .. #reqs)
end

-- a full page of 32 modes: the second page is read too (USER1-4 on a big build), the change check keeps page 0
do
  local R2 = {}; for k, v in pairs(R) do R2[k] = v end
  local ids = {}; for k = 1, 32 do ids[k] = k - 1 end
  R2[119], R2["119/1"] = ids, { 40, 41 }
  local m2 = fakeMsp(); local s2 = dofile(DIR .. "state.lua")(m2, P, fakeStore())
  s2.update(100, { link = true, fm = "ACRO*", page = "FLY" })
  for _ = 1, 20 do m2.answer(R2) end
  ok(s2.fc.boxIds and #s2.fc.boxIds == 34 and s2.fc.boxIds[34] == 41, "second mode page appended: " .. tostring(s2.fc.boxIds and #s2.fc.boxIds))
  ok(s2.raw[119] and #s2.raw[119] == 32, "change check keeps page 0")
end

-- no FM sensor: armed comes from STATUS_EX, polled every 2 s while armed, so the disarm is seen
do
  local m3 = fakeMsp(); local s3 = dofile(DIR .. "state.lua")(m3, P, fakeStore())
  local t = 0
  local function up() t = t + 100; s3.update(t, { link = true, page = "FLY" }); m3.tick(t, true) end
  up(); for _ = 1, 20 do m3.answer(R) end
  local armedSt = {}; for k, v in ipairs(status) do armedSt[k] = v end; armedSt[7] = 1      -- ARM box bit
  local R3 = {}; for k, v in pairs(R) do R3[k] = v end
  R3[150] = armedSt
  for _ = 1, 30 do up(); while m3.answer(R3) do end end
  ok(s3.armed, "no FM: armed from STATUS_EX")
  R3[150] = status
  for _ = 1, 30 do up(); while m3.answer(R3) do end end
  ok(not s3.armed, "no FM: the disarm is seen (poll kept going)")
end

-- 11. an all-digit fingerprint (PIDs 10 64 64 ..) reads back from the craft file as a number: not a change
do
  local m7, s7 = fakeMsp(), fakeStore()
  local R7 = {}
  for k, v in pairs(R) do R7[k] = v end
  R7[140] = { 0x10, 0x64, 0x64, 0x64, 0x64, 0x64, 0x64, 0x64, 0x64 }
  local function conn(st_)
    st_.update(100, { link = true, fm = "ACRO*", page = "LINK" })
    for _ = 1, 18 do m7.answer(R7) end
    st_.update(200, { link = false, page = "LINK" })
  end
  local a = dofile(DIR .. "state.lua")(m7, P, s7)
  conn(a)
  local c = a.craft
  s7.save(c.uid, c); a.newCraft = false
  ok(c.fP1 == "1064646464646464", "PID fingerprint: " .. tostring(c.fP1))
  c.fP1 = 1064646464646464                        -- as the craft file reads it back
  local b = dofile(DIR .. "state.lua")(m7, P, s7)
  conn(b)
  ok(not b.craft.chg, "same PIDs: nothing reported: " .. tostring(b.craft.chg))
end

print(fails == 0 and "all state tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
