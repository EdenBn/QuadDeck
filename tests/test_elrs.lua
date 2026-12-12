-- Self-tests for elrs.lua:  lua tests/test_elrs.lua
local newElrs = dofile("src/WIDGETS/QuadDeck/elrs.lua")
local fails = 0
local function ok(c, what) if not c then fails = fails + 1; print("FAIL " .. what) end end

local function bytes(s) local t = {}; for k = 1, #s do t[k] = s:byte(k) end; t[#t + 1] = 0; return t end
local function cat(...) local t = {}; for _, a in ipairs({ ... }) do for _, v in ipairs(a) do t[#t + 1] = v end end; return t end

-- a fake module: 3 fields; field 2 = Packet Rate (sent in 2 chunks), field 3 = Max Power
local FIELDS = {
  [1] = cat({ 0, 11 }, bytes("Other")),                                              -- folder
  [2] = cat({ 0, 9 }, bytes("Packet Rate"), bytes("50Hz;100Hz Full;;250Hz;500Hz"), { 4, 0, 4, 0 }, bytes("")),
  [3] = cat({ 0, 9 }, bytes("Max Power"), bytes("10;25;100;250"), { 2, 0, 3, 0 }, bytes("mW")),
  [4] = cat({ 1, 13 }, bytes("Enable WiFi"), { 0, 20 }, bytes("")),                 -- command, step 0
}
local pushed = {}
local sent, E = {}, nil
local refuse, dup = 0, false                         -- refuse: the next N writes find the queue full
local function push(cmd, b)
  if cmd == 0x2D and refuse > 0 then refuse = refuse - 1; return false end
  sent[#sent + 1] = { cmd, b }
end
local function answer()
  local m = table.remove(sent, 1)
  if not m then return false end
  local cmd, b = m[1], m[2]
  if cmd == 0x28 then
    E.handle(0x29, cat({ 0xEA, 0xEE }, bytes("ELRS TX"), { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 4, 1 }))
  elseif cmd == 0x2C then
    local f = FIELDS[b[3]]
    local half = math.floor(#f / 2)
    if b[3] == 2 and b[4] == 0 then E.handle(0x2B, cat({ 0xEA, 0xEE, 2, 1 }, { table.unpack(f, 1, half) }))
    elseif b[3] == 2 then
      if dup then E.handle(0x2B, cat({ 0xEA, 0xEE, 2, 1 }, { table.unpack(f, 1, half) })) end   -- a late resend
      E.handle(0x2B, cat({ 0xEA, 0xEE, 2, 0 }, { table.unpack(f, half + 1) }))
    else E.handle(0x2B, cat({ 0xEA, 0xEE, b[3], 0 }, f)) end
  elseif cmd == 0x2D and b[3] == 4 then              -- command: a linked module asks to confirm first
    pushed[#pushed + 1] = b[4]
    local step = ({ [1] = 3, [4] = 2, [5] = 0 })[b[4]]
    if step then E.handle(0x2B, cat({ 0xEA, 0xEE, 4, 0 }, { 1, 13 }, bytes("Enable WiFi"), { step, 20 }, bytes(""))) end
  elseif cmd == 0x2D then
    local f = FIELDS[b[3]]
    local i = 3; while f[i] ~= 0 do i = i + 1 end; i = i + 1; while f[i] ~= 0 do i = i + 1 end
    f[i + 1] = b[4]                                  -- the module stores the new value
  end
  return true
end

E = newElrs(push)
local now = 0
for _ = 1, 40 do now = now + 100; E.tick(now); answer() end
ok(E.state == "done", "read done: " .. E.state)
ok(E.f.rate and E.f.rate.value == 4 and E.f.rate.options[5] == "500Hz", "packet rate across 2 chunks")
ok(E.f.rate.options[3] == "", "empty option kept in its place")
ok(E.f.power and E.f.power.value == 2 and E.f.power.options[3] == "100", "max power")

ok(not E.set("rate", 2, now), "an empty option cannot be chosen")
ok(E.set("rate", 3, now), "write 250Hz")
for _ = 1, 20 do now = now + 100; E.tick(now); answer() end
ok(E.result == "ok" and E.f.rate.value == 3, "written and read back: " .. tostring(E.result))

-- wireless joystick: click, confirm, running; stop = cancel
ok(E.f.wifi and E.f.wifi.cmd and not E.f.ble, "Enable WiFi found, no BLE on this module")
ok(not E.run("ble", now), "no BLE command: nothing sent")
E.result = nil
ok(E.run("wifi", now), "start WiFi")
for _ = 1, 5 do now = now + 100; E.tick(now); answer() end
ok(E.state == "running" and pushed[1] == 1 and pushed[2] == 4, "click, confirm, running: " .. E.state)
for _ = 1, 20 do now = now + 100; E.tick(now); answer() end
ok(#pushed == 2, "nothing more sent while it runs")
E.stop(); answer()
ok(E.state == "off" and pushed[3] == 5, "stop sends cancel")

-- a module that never answers: fails after 3 tries, nothing else sent
sent = {}
local E2 = newElrs(function(c, b) sent[#sent + 1] = c end)
now = 0
for _ = 1, 40 do now = now + 100; E2.tick(now) end
ok(E2.state == "failed" and #sent == 3, "no module: 3 pings, then failed (" .. #sent .. ")")

-- a repeated chunk is dropped, not joined twice; a write the radio could not queue is sent again
do
  dup, sent = true, {}
  E = newElrs(push)
  for _ = 1, 40 do now = now + 100; E.tick(now); answer() end
  ok(E.f.rate and E.f.rate.options[5] == "500Hz" and #E.f.rate.options == 5, "repeated chunk dropped: options right")
  dup, refuse = false, 1
  ok(E.set("rate", 1, now), "write 100Hz Full (queue full at first)")
  for _ = 1, 20 do now = now + 100; E.tick(now); answer() end
  ok(E.result == "ok" and E.f.rate.value == 1, "write sent again and read back: " .. tostring(E.result))
end

print(fails == 0 and "all elrs tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
