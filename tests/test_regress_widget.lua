-- Review fixes in the widget (main.lua):  lua tests/test_regress_widget.lua
bit32 = bit32 or { band = function(a, b) return a & b end, bor = function(a, b) return a | b end, bxor = function(a, b) return a ~ b end,
  rshift = function(a, n) return a >> n end, lshift = function(a, n) return (a << n) & 0xffffffff end }
local keys = {}                                  -- fields compared with a quoted number (read before the harness swaps io)
for _, f in ipairs({ "main", "tab_craft", "tab_link", "tab_nav", "tab_switches", "tab_tune", "tune", "state", "lights", "find" }) do
  local fh = io.open("src/WIDGETS/QuadDeck/" .. f .. ".lua", "r")
  for k in fh:read("a"):gmatch("%.([%a_][%w_]*)%s*[=~]=%s*\"%d+\"") do keys[k] = true end
  fh:close()
end
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local V = {}
local ids, names = {}, {}
function getFieldInfo(n) if not ids[n] then names[#names + 1] = n; ids[n] = #names end; return { id = ids[n], name = n } end
function getSourceValue(id) local v = V[names[id]]; if v == nil then return 0, true end; return v, true end
local ch = {}
function getOutputValue(i) return ch[i] or 0 end
local pushed = {}
function crossfireTelemetryPush(c, b) pushed[#pushed + 1] = { c, b }; return true end
local D = "/WIDGETS/QuadDeck/"
local function run(W, wgt, n, ev) for _ = 1, n or 1 do H.now = H.now + 10; W.refresh(wgt, ev or 0) end end
local function press(wgt, label)
  local hs = wgt.hitsForTest()
  for k = #hs, 1, -1 do if hs[k][7] == label then hs[k][5](); return true end end
end

-- 1. flags saved as "1" (LiHV, long range, Nav, own looks, props) read back as "1", not the number 1.
-- Every field the code compares with a quoted number must read back as text (a new flag joins the list)
do
  local body = {}
  for k in pairs(keys) do body[#body + 1] = k .. "=1\n" end
  ok(#body >= 5, "flag comparisons found: " .. #body)
  H.files[D .. "crafts/settings.txt"] = table.concat(body) .. "m1=1\nrings=0\n"
  local _, w = H.load({})
  for k in pairs(keys) do ok(w.set[k] == "1", k .. " reads back as \"1\": " .. type(w.set[k])) end
  ok(w.set.m1 == 1 and w.set.rings == 0, "other numbers stay numbers")
  H.files[D .. "crafts/settings.txt"] = nil
end

-- 1 (same class): the module's version reads back as the number 4 and was compared with "4": settings saved every tick
do
  H.files[D .. "crafts/module.txt"] = "ver=4\ntlm=Std\nv=1\n"
  local W, wgt = H.load({})
  wgt.elrs = { state = "done", ver = "4.1.0", f = {}, tick = function() end, handle = function() end }
  local n = 0
  local open0 = io.open
  io.open = function(p, m) if p == D .. "crafts/module.new" and m == "w" then n = n + 1 end; return open0(p, m) end
  run(W, wgt, 20)
  io.open = open0
  ok(n == 0, "module file not written again when nothing changed: " .. n)
end

-- 2. the Logs timeline reader and the pack-log writer: each its own job (shared once: a crash, a lost log line)
do
  local W, wgt = H.load({})
  wgt.st.craft = { uid = "ABCD", name = "Q" }
  wgt.logJob = wgt.logs.begin("ABCD", { time = 60, health = {} }, { { 0, 3.9, 100 }, { 2, 3.8, 99 } },
    { year = 2026, mon = 12, day = 12, hour = 12, min = 0 })
  local row = {}
  wgt.logLineOf, wgt.logRow, wgt.logLine = row, row, nil
  wgt.logs.timelineJob = function() return function() return nil end end   -- a long timeline, still reading
  run(W, wgt, 40)
  ok(not wgt.failed, "no crash: " .. tostring(wgt.failed))
  ok(wgt.logged and (H.files[D .. "logs/ABCD.idx"] or ""):match("2026%-12%-12"), "the pack's log line written")
end

-- 5. a failure in flight: the screen stays as it was, warnings and the pack keep running; shown once disarmed
do
  V.RQly, V.FM, V.RxBt = 100, "ACRO", 16
  local W, wgt = H.load({})
  run(W, wgt, 30)
  ok(wgt.st.armed, "armed")
  local clears, steps = 0, 0
  local clear0, step0 = lvgl.clear, wgt.alerts.step
  lvgl.clear = function() clears = clears + 1; return clear0() end
  wgt.alerts.step = function(...) steps = steps + 1; return step0(...) end
  wgt.failed = "test failure"
  run(W, wgt, 10)
  ok(clears == 0, "in flight: the screen is not replaced")
  ok(steps >= 10, "in flight: battery warnings keep running: " .. steps)
  V.FM = "ACRO*"; run(W, wgt, 5)
  ok(clears > 0 and wgt.failShown, "disarmed: the failure shows")
  lvgl.clear, wgt.alerts.step = clear0, step0
  V.RQly, V.FM, V.RxBt = nil, nil, nil
end

-- 6. ELRS Telem Ratio Off, no FM sensor: the ARM switch alone says armed; switch off = disarmed again
do
  local W, wgt = H.load({})
  wgt.mod.tlm = "Off"
  ch[4] = 1024; run(W, wgt, 20)
  ok(wgt.st.armed, "ARM switch on: armed")
  ch[4] = -1024; run(W, wgt, 20)
  ok(not wgt.st.armed, "ARM switch off: disarmed (it once stayed ARMED)")
  ch[4] = nil
end

-- 15. leaving full screen (or the failure screen) from LINK > Find ends Find: the next LINK tap opens LINK, not Find
do
  local W, wgt = H.load({})
  wgt.goPage("LINK"); wgt.goSub("LINK", "FIND"); run(W, wgt, 3)
  local fs0 = lvgl.isFullScreen
  lvgl.isFullScreen = function() return false end
  run(W, wgt, 2)
  lvgl.isFullScreen = fs0
  ok(wgt.page == "FLY", "out of full screen: FLY")
  wgt.goPage("LINK"); run(W, wgt, 2)
  ok(wgt.sub.LINK == nil, "LINK opens on LINK, Find not started: " .. tostring(wgt.sub.LINK))
  wgt.goSub("LINK", "FIND"); run(W, wgt, 2)
  wgt.failed = "x"; run(W, wgt, 2); run(W, wgt, 1, EVT_VIRTUAL_ENTER)
  ok(wgt.page == "FLY" and wgt.sub.LINK == nil, "failure screen back to FLY: Find ended")
end

-- 16. "Put ELRS back" with a module reader that failed earlier: the module is read again, not given up at once
do
  local W, wgt = H.load({})
  local fake = { state = "failed", f = {}, tick = function() end, handle = function() end }
  wgt.elrs = fake
  wgt.find.backup({ power = 1, dyn = 1 })
  wgt.findLive = true
  run(W, wgt, 5)
  ok(wgt.findQ and wgt.elrs ~= fake and not wgt.findMsg, "a new reader, restore waiting for it: " .. tostring(wgt.findMsg))
end

-- 17. a WiFi / BLE sim started here survives a widget rebuild: running, Stop offered; a radio restart ends it
do
  local function boot() local d = getDateTime(); return (d.year * 400 + d.mon * 32 + d.day) * 86400 + d.hour * 3600 + d.min * 60 + d.sec - math.floor(H.now / 100) end
  local W, wgt = H.load({})
  wgt.elrs = nil; run(W, wgt, 1)
  wgt.goPage("LINK"); run(W, wgt, 2)
  wgt.elrs.resume("wifi", 9); run(W, wgt, 2)
  ok((H.files[D .. "simrun.txt"] or ""):match("^wifi 9 "), "running sim kept in a file: " .. tostring(H.files[D .. "simrun.txt"]))
  wgt.goPage("FLY")
  local W2, w2 = H.load({})                                  -- the widget rebuilt (model or option change)
  run(W2, w2, 3)
  ok(w2.elrs and w2.elrs.cmd == "wifi" and w2.elrs.state == "running", "after a rebuild: the sim is known to run")
  pushed = {}
  ok(press(w2, "Stop sim - back to the quad link"), "Stop offered on FLY")
  local cancel = false
  for _, p in ipairs(pushed) do if p[1] == 0x2D and p[2][3] == 9 and p[2][4] == 5 then cancel = true end end
  run(W2, w2, 3)
  ok(cancel and not H.files[D .. "simrun.txt"], "Stop sent to the module, file gone")
  H.files[D .. "simrun.txt"] = "ble 4 " .. (boot() - 5000)   -- written before the radio restarted
  local _, w3 = H.load({})
  ok(not (w3.elrs and w3.elrs.cmd) and not H.files[D .. "simrun.txt"], "after a restart: not running, file gone")
end

-- 18. Find's manual Power +/-: Dynamic power goes off first (the module overrides a set power while it is on)
do
  local W, wgt = H.load({})
  local log = {}
  local E = { state = "done", f = { power = { id = 3, options = { "10", "25", "100", "250" }, value = 1 }, dyn = { id = 4, options = { "Off", "On" }, value = 1 } },
    tick = function() end, handle = function() end }
  function E.set(k, i) log[#log + 1] = k .. "=" .. i; E.f[k].value = i; return true end
  wgt.elrs = E
  wgt.goPage("LINK"); wgt.goSub("LINK", "FIND"); run(W, wgt, 3)
  log = {}; E.f.dyn.value = 1
  ok(press(wgt, "Power +"), "Power + on Find")
  run(W, wgt, 3)
  ok(log[1] == "dyn=0" and log[2] == "power=2", "dyn off, then the power: " .. table.concat(log, " "))
end

-- a TUNE trial belongs to its quad: another quad's in memory is dropped (it stays in its own file), this quad's loads
do
  local W, wgt = H.load({ Demo = 1 })
  run(W, wgt, 30)
  local uid = wgt.st.craft and wgt.st.craft.uid
  ok(uid and wgt.st.link == "up", "demo quad on the link")
  local hx = string.rep("11", 23)
  H.files[D .. "crafts/" .. uid .. "-trial.txt"] = "read=111\nwrite=204\nname=Rates\nnew=" .. string.rep("22", 23) .. "\nold=" .. hx .. "\nv=1\n"
  wgt.tune.trial = { uid = "OTHERQUAD000", read = 111, write = 204, new = { 1 }, old = { 2 } }
  wgt.trLoaded, wgt.trSaved = nil, wgt.tune.trial
  run(W, wgt, 3)
  local t = wgt.tune.trial
  ok(t and t.uid == uid and t.new[1] == 0x22, "this quad's own trial loaded: " .. tostring(t and t.uid))
end

-- turtle (FLIP OVER AFTER CRASH, the owner's 35:3:1700-2100 next to ANGLE 1300-1700 on AUX4): Betaflight's flight
-- mode text stays "AIR"; the AUX4 row says TURTLE (the arm tile stays ARMED), ANGLE in the middle, ACRO low
do
  local W, wgt = H.load({ Demo = 0 })
  run(W, wgt, 3)
  wgt.st.fc.ranges = { { id = 0, aux = 1, lo = 1700, hi = 2100 }, { id = 1, aux = 3, lo = 1300, hi = 1700 },
    { id = 13, aux = 6, lo = 900, hi = 1300 }, { id = 35, aux = 3, lo = 1700, hi = 2100 }, { id = 36, aux = 5, lo = 1700, hi = 2100 },
    { id = 49, aux = 2, lo = 1300, hi = 1700 } }
  wgt.st.link, wgt.st.armed = "up", true
  local function row4() for _, r in ipairs(wgt.auxRowsForTest()) do if r.aux == 3 then return r.now end end end
  ch[7] = 1024                                   -- CH8 (AUX4) high: 2012 us
  ok(wgt.armBlockForTest().title == "ARMED", "armed in turtle: the tile stays ARMED, not " .. wgt.armBlockForTest().title)
  ok(row4() == "TURTLE", "AUX4 row: TURTLE " .. tostring(row4()))
  ch[7] = 1300                                   -- output past 100 % (limits over 100): 2150 us, Betaflight holds it at 2099
  ok(row4() == "TURTLE", "AUX4 past 2100 us: still TURTLE, as Betaflight sees it " .. tostring(row4()))
  ch[7] = -1300                                  -- 850 us: held at 900, still the low position
  ok(row4() == "ACRO", "AUX4 under 900 us: ACRO " .. tostring(row4()))
  local fs = wgt.fsxForTest and wgt.fsxForTest()
  if fs then ch[5] = 1300; ok(fs.armSwitch(wgt.st.fc.ranges), "ARM (AUX2) past 2100 us: still on"); ch[5] = -1024 end
  ch[7] = 0
  ok(wgt.armBlockForTest().title == "ARMED" and row4() == "ANGLE", "AUX4 middle: ARMED, ANGLE " .. tostring(row4()))
  ch[7] = -1024
  ok(wgt.armBlockForTest().title == "ARMED" and row4() == "ACRO", "AUX4 low: ARMED, ACRO " .. tostring(row4()))
end

-- debug.txt on: arm, disarm and the pack summary each leave a line in slow.txt (a flight that was not counted can be traced)
do
  H.files[D .. "debug.txt"], H.files[D .. "slow.txt"] = "", nil
  local W, wgt = H.load({ Demo = 0 })
  wgt.st.craft = { uid = "DBG1", name = "Q" }; wgt.st.newCraft = false
  V.RQly, V.FM, V.RxBt = 100, "AIR*", 4.2; run(W, wgt, 30)
  V.FM = "AIR"; run(W, wgt, 150)
  V.FM = "AIR*"; run(W, wgt, 350)
  local log = H.files[D .. "slow.txt"] or ""
  ok(log:find("armed=true fm=AIR ", 1, true) and log:find("armed=false fm=AIR%* arms=1 air=15 open=true saved=true"),
    "slow.txt traces arm, landing and the save:\n" .. log)
  H.files[D .. "debug.txt"], V.RQly, V.FM, V.RxBt = nil, nil, nil, nil
end

print(fails == 0 and "all widget regress tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
