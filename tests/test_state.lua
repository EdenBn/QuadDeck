-- Self-tests for state.lua:  lua tests/test_state.lua   (from the project folder)
if not bit32 then bit32 = { band = function(a, b) return a & b end, bxor = function(a, b) return a ~ b end } end
local DIR = "src/WIDGETS/TXLauncher/"
local P = dofile(DIR .. "parse.lua")
local fails = 0
local function ok(c, what) if not c then fails = fails + 1; print("FAIL " .. what) end end

-- fake MSP: records requests, test answers them; tick() refuses to send when not allowed
local function fakeMsp()
  local m = { q = {}, sent = {}, allowedLog = {} }
  function m.request(cmd, _, cb) m.q[#m.q + 1] = { cmd = cmd, cb = cb } end
  function m.busy() return #m.q > 0 end
  function m.cancel() local q = m.q; m.q = {}; for _, r in ipairs(q) do r.cb(nil, "cancelled") end end
  function m.tick(_, allowed) m.allowed = allowed; if allowed and m.q[1] then m.sent[#m.sent + 1] = m.q[1].cmd end end
  function m.answer(replies)   -- answer the head of the queue
    local r = table.remove(m.q, 1)
    if r then local b = replies[r.cmd]; r.cb(b, (not b) and "timeout" or nil) end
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
  [160] = { 0x3A, 1, 2, 3, 4, 5, 6, 7, 8, 9, 0xC9, 0x02 },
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
for _ = 1, 15 do local c = msp.answer(R); if c then order[#order + 1] = c end end
ok(table.concat(order, ",") == "1,160,10,88,32,34,238,119,70,42,150,111,140", "connect read order: " .. table.concat(order, ","))
ok(st.craft and st.craft.name == "AIR75" and st.craft.video == "digital" and st.newCraft, "new craft identified")
ok(st.fc.ranges[2].lo == 1300, "mode ranges kept")
ok(store.data["last"] and not store.data[st.craft.uid], "new craft only remembered as last, not saved as a profile")

-- 2. STATUS_EX polled once a second while disarmed on FLY only
step({ link = true, fm = "ACRO*", page = "FLY" })
ok(msp.q[1] and msp.q[1].cmd == 150, "STATUS_EX asked on FLY")
R[150] = status
msp.answer(R)
ok(st.fc.status and st.fc.status.flags[1] == "THROTTLE", "arming flag read")
step({ link = true, fm = "ACRO*", page = "FLY" })
ok(#msp.q == 0, "not again within a second")
for _ = 1, 10 do step({ link = true, fm = "ACRO*", page = "TUNE" }) end
ok(#msp.q == 0, "not on other pages")

-- 3. arming: queue dropped, nothing allowed
step({ link = true, fm = "ACRO*", page = "FLY" })
ok(#msp.q == 1, "status queued before arming")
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
for _ = 1, 15 do local c = m4.answer(R4); if c then order[#order + 1] = c end end
ok(table.concat(order, ",") == "1,160,10,88,32,34,119,70,42,150,111,140", "API 1.40 order: " .. table.concat(order, ","))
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
  for _ = 1, 15 do m6.answer(R6) end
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

print(fails == 0 and "all state tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
