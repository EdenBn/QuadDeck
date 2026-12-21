-- Bind code from the setup page (bind.txt = the UID only): the frame to the ELRS module, the check after,
-- refused while armed and on ELRS 3.x, the LINK confirm flow.  lua tests/test_bindcode.lua
if not bit32 then bit32 = { band = function(a, b) return a & b end, bxor = function(a, b) return a ~ b end } end
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local function same(a, b) if #a ~= #b then return false end; for k = 1, #a do if a[k] ~= b[k] then return false end end; return true end
local function z(s) local t = {}; for k = 1, #s do t[k] = s:byte(k) end; t[#t + 1] = 0; return t end
local function cat(...) local t = {}; for _, a in ipairs({ ... }) do for _, v in ipairs(a) do t[#t + 1] = v end end; return t end
-- DEVICE_INFO: name, serial "ELRS" (or not), hw id, sw version, 0 parameters
local function info(major, minor, rev, serial)
  return cat({ 0xEA, 0xEE }, z("ELRS TX"), serial or { 69, 76, 82, 83 }, { 0, 0, 0, 0, 0, major, minor, rev, 0, 1 })
end
local UID = "0a1b2c3d4e5f"
-- MSP_ELRS_RXTX_CONFIG (0x2D), sub-command UID (0): 0x30, size 7, 0x2D, 0, the 6 bytes, xor of size..data
local SET = { 0xEE, 0xEA, 0x30, 7, 0x2D, 0x00, 0x0A, 0x1B, 0x2C, 0x3D, 0x4E, 0x5F, 0x3B }
local ASK = { 0xEE, 0xEA, 0x30, 1, 0x2D, 0x00, 0x2C }
local function reply(u) return cat({ 0xEA, 0xEE, 0x30, 7, 0x2D, 0 }, u, { 0 }) end

-- 1. elrs.lua: frame bytes, the check after the restart
local newElrs = dofile("src/WIDGETS/QuadDeck/elrs.lua")
local function module(major)
  local sent, E = {}, nil
  E = newElrs(function(c, b) sent[#sent + 1] = { c, b } end)
  E.tick(0); E.handle(0x29, info(major, 1, 0))
  return E, sent
end
local E, sent = module(4)
ok(E.state == "done" and E.bindOk, "ELRS 4.1 read: " .. E.state)
ok(E.bind(UID, 1000), "bind accepted")
ok(sent[2] and sent[2][1] == 0x7C and same(sent[2][2], SET), "UID write frame: 0x7C to 0xEE, 0x2D sub 0, 6 bytes, CRC")
ok(E.state == "bind", "waits for the restart")
E.tick(2000); ok(#sent == 2, "not asked during the restart")
E.tick(3600); ok(sent[3] and sent[3][1] == 0x7A and same(sent[3][2], ASK), "UID read frame after the restart")
E.handle(0x7B, reply({ 0x0A, 0x1B, 0x2C, 0x3D, 0x4E, 0x5F }))
ok(E.state == "done" and E.bound == "ok", "read back the same UID: ok (" .. tostring(E.bound) .. ")")
E, sent = module(4); E.bind(UID, 0); E.tick(2600)
E.handle(0x7B, reply({ 1, 2, 3, 4, 5, 6 }))
ok(E.bound == "differs", "another UID read back: differs")
E, sent = module(4); E.bind(UID, 0)
for t = 2600, 12000, 500 do E.tick(t) end
ok(E.state == "done" and E.bound == "sent" and #sent == 7, "no answer after 5 asks: sent, unconfirmed (" .. #sent .. " frames)")
E, sent = module(4)
ok(not E.bind("0a1b2c3d4e", 0) and not E.bind("my phrase!!!", 0) and #sent == 1, "only a 12-digit UID is sent")
E, sent = module(3)
ok(not E.bindOk and not E.bind(UID, 0) and #sent == 1, "ELRS 3.x: refused, nothing sent")
E, sent = newElrs(function(c, b) end), nil
E.tick(0); E.handle(0x29, info(4, 1, 0, { 0, 0, 0, 0 }))
ok(not E.bindOk, "not an ELRS module (serial): refused")

-- 2. the LINK screen with a real (stand-in) module: bind.txt -> button -> confirm -> Apply -> checked -> file gone
local H = dofile("tests/harness.lua")
local BINDF = "/WIDGETS/QuadDeck/bind.txt"
local out, inq, mod, ver = {}, {}, nil, 4
function crossfireTelemetryPush(c, b)
  if c == nil then return true end
  out[#out + 1] = { c, b }
  if c == 0x28 then inq[#inq + 1] = { 0x29, info(ver, 1, 0) }
  elseif c == 0x7C and b[1] == 0xEE and b[5] == 0x2D then mod = { table.unpack(b, 7, 12) }
  elseif c == 0x7A and b[1] == 0xEE and b[5] == 0x2D and mod then inq[#inq + 1] = { 0x7B, reply(mod) } end
  return true
end
function crossfireTelemetryPop() local m = table.remove(inq, 1); if m then return m[1], m[2] end end
local texts = {}
local label = lvgl.label
lvgl.label = function(a) texts[#texts + 1] = tostring(a.text); return label(a) end
local function shown(s) for _, t in ipairs(texts) do if string.find(t, s, 1, true) then return t end end end
local function writes() local n = 0; for _, o in ipairs(out) do if o[1] == 0x7C then n = n + 1 end end; return n end

local function open()
  out, inq, mod = {}, {}, nil
  local W, wgt = H.load({ Demo = 0 })
  local function run(n) for _ = 1, n do H.now = H.now + 10; W.refresh(wgt, 0) end end
  local function find(lab) local hs = wgt.hitsForTest(); for k = #hs, 1, -1 do if hs[k][7] == lab then return hs[k] end end end
  local function press(lab) local h = find(lab); if h then h[5](); return true end end
  local function build() texts = {}; wgt.dirty = true; run(2) end
  wgt.goPage("LINK")
  for _ = 1, 40 do run(1); if wgt.elrs and wgt.elrs.state == "done" then break end end
  build()
  return wgt, run, find, press, build
end

H.files[BINDF] = "v=1\nuid=" .. UID .. "\n"
local wgt, run, find, press, build = open()
ok(wgt.elrs and wgt.elrs.state == "done" and wgt.elrs.bindOk, "LINK read the module")
local b = find("Apply bind code")
ok(b and b[4] >= 36, "Apply bind code on LINK, 36 px: " .. tostring(b and b[4]))
ok(find("Find my quad"), "Find my quad still there")
ok(press("Apply bind code"), "open the confirm"); build()
ok(wgt.link.phase == "bind" and shown("Code  0A 1B 2C 3D 4E 5F"), "confirm shows the code: " .. tostring(shown("Code")))
ok(shown("same") and shown("phrase"), "confirm says the receiver needs the same phrase")
wgt.st.armed = true
ok(press("Apply"), "Apply while armed"); build()
ok(writes() == 0 and wgt.link.phase == "bind" and shown("disarm"), "armed: nothing sent, says why")
wgt.st.armed = false
ok(press("Apply") and writes() == 1, "disarmed: Apply sends once")
local w
for _, o in ipairs(out) do if o[1] == 0x7C then w = o[2] end end
ok(w and same(w, SET), "LINK sends the UID frame")
ok(wgt.link.phase == "bindbusy", "applying...")
run(60)
ok(wgt.link.phase == "result" and wgt.link.ok and string.find(wgt.link.msg or "", "Done", 1, true), "checked: " .. tostring(wgt.link.msg))
ok(H.files[BINDF] == nil, "bind.txt deleted after the module confirmed it")
ok(press("OK")); build()
ok(not find("Apply bind code"), "no file, no button")
ok(not wgt.failed, "no error " .. tostring(wgt.failed or ""))

-- ELRS 3.x: says why and where, never sends
ver = 3
H.files[BINDF] = "v=1\nuid=" .. UID .. "\n"
wgt, run, find, press, build = open()
ok(press("Apply bind code")); build()
ok(shown("3.1.0") and shown("ExpressLRS"), "3.x: explains and points to the ELRS Lua script")
ok(press("Apply") and writes() == 0, "3.x: nothing sent")
ok(H.files[BINDF] ~= nil, "3.x: bind.txt kept")
-- a malformed file offers nothing
H.files[BINDF] = "v=1\nuid=my phrase\n"; build()
ok(not find("Apply bind code"), "a file without a 12-digit UID: no button")

-- Apply, then leave LINK during the restart (and the module reader reset): the check still runs,
-- bind.txt goes once confirmed, the result waits for LINK (never shown on another page by itself)
ver = 4
H.files[BINDF] = "v=1\nuid=" .. UID .. "\n"
wgt, run, find, press, build = open()
ok(press("Apply bind code")); build()
ok(press("Apply") and wgt.link.phase == "bindbusy", "applied")
wgt.goPage("FLY"); run(2)
wgt.elrs = nil                                         -- e.g. the widget's options saved: the reader starts over
run(60)
ok(H.files[BINDF] == nil, "left LINK during the wait: bind.txt deleted after the module confirmed it")
ok(wgt.page == "FLY" and wgt.link.phase == nil, "the screen stays on FLY")
wgt.goPage("LINK"); build()
ok(wgt.link.phase == "result" and wgt.link.ok and string.find(wgt.link.msg or "", "Done", 1, true),
  "back on LINK: the bind result is shown (" .. tostring(wgt.link.phase) .. " " .. tostring(wgt.link.msg) .. ")")
ok(press("OK"), "OK closes it"); build()
wgt.goPage("FLY"); wgt.goPage("LINK"); build()
ok(wgt.link.phase == nil, "shown once")
-- back on LINK while still waiting: the wait shows again
H.files[BINDF] = "v=1\nuid=" .. UID .. "\n"
wgt, run, find, press, build = open()
ok(press("Apply bind code")); build(); press("Apply")
wgt.goPage("FLY"); run(2); wgt.goPage("LINK"); build()
ok(wgt.link.phase == "bindbusy", "back on LINK mid-wait: still applying (" .. tostring(wgt.link.phase) .. ")")
run(60)
ok(wgt.link.phase == "result" and wgt.link.ok and H.files[BINDF] == nil, "then the result: " .. tostring(wgt.link.msg))

print(fails == 0 and "bind code: all passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
