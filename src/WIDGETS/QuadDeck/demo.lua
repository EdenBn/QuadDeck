--[[
  QuadDeck · Demo option: sample data for the simulator and guide screenshots.
  Cycles through scenes every 6 s (arming flag, PREARM, armed, low battery, link lost). Sticks move.
  Nothing is sent to any FC; the real state layer is not used while Demo is on.
  Three sample crafts (option DemoCraft): 1 a 1S whoop, 2 a 6S 5" freestyle (analog, current sensor, no GPS),
  3 a 6S LiHV 7" long range (GPS, 50 Hz). Scene volts are per cell; amps, mAh and times scale per craft.
]]
-- v = volts a cell; mah / a / t scale the whoop's values; cap mAh; rssi and the packet rate set the margin
local CRAFTS = {
  { name = "AIR75", uid = "3A010203040506070809C902", cells = 1, cap = 450, mah = 1, a = 1, t = 1, rate = "500Hz", floor = -105, rateI = 5, powI = 3,
    rssi = -58, sats = 9, video = "digital", chg = "Rates Pitch; Capacity 450 to 650 mAh", hv = "1", full = 4.35, hTime = "176,185,192,188,201,178,196,190,205,192", hCap = "530,525,528,520,515,522,518,530" },
  { name = "APEX5", uid = "3A0102030405060708095F05", cells = 6, cap = 1300, mah = 2.75, a = 4.8, t = 1.1, rate = "250Hz", floor = -108, rateI = 3, powI = 3,
    rssi = -66, video = "analog", chg = "Rates Roll; Motor idle 5.5 to 6.0 %", hTime = "205,212,198,221,209,215,200,218,207,211", hCap = "1290,1285,1280,1276,1270,1272,1268,1265" },
  { name = "LR7", uid = "3A01020304050607080971C7", cells = 6, cap = 1800, mah = 3.7, a = 2.1, t = 2.9, rate = "50Hz", floor = -115, rateI = 0, powI = 4,
    rssi = -86, sats = 11, video = "digital", chg = "GPS Rescue; Min sats 8 to 10", hv = "1", lr = "1", full = 4.35,
    hTime = "540,566,552,580,571,548,590,575,562,584", hCap = "1810,1805,1798,1800,1792,1795,1788,1790" },
}
return function(P, k)
  local K = CRAFTS[k] or CRAFTS[1]
  local SCENES = {
    { link = "up", armed = false, flags = { "THROTTLE" }, thr = 300 },
    { link = "up", armed = false, flags = {}, prearm = true },
    { link = "up", armed = true, v = 3.92, mah = 212, a = 7.9 },
    { link = "up", armed = true, v = 3.47, mah = 402, a = 9.8, lq = 64 },
    { link = "lost", armed = false, lastArmed = true, v = 3.61, mah = 455, a = 0 },
    { link = "up", armed = false, v = 3.71, mah = 455, a = 0.2, summary = true },
  }
  local ranges = {
    { id = 0, aux = 0, lo = 1700, hi = 2100 }, { id = 36, aux = 4, lo = 1700, hi = 2100 },
    { id = 1, aux = 1, lo = 1300, hi = 1700 }, { id = 35, aux = 1, lo = 1700, hi = 2100 },
    { id = 13, aux = 2, lo = 1700, hi = 2100 }, { id = 49, aux = 5, lo = 1700, hi = 2100 },
    { id = 40, aux = 6, lo = 1700, hi = 2100 },
  }
  local BOXIDS = { 0, 1, 13, 35, 36, 40, 49 }
  local BOXNAMES = { "ARM", "ANGLE", "BEEPER", "FLIP OVER AFTER CRASH", "PREARM", "VTX PWR", "LAUNCH CONTROL" }
  local D = { k = CRAFTS[k] and k or 1, cap = K.cap }
  K.pwr = K.lr and 250 or 100
  for _, s in ipairs(SCENES) do                            -- per craft, once: the values inputs() hands out
    s.V, s.M, s.A = (s.v or K.full or 4.32) * K.cells, math.floor((s.mah or 0) * K.mah), (s.a or 0.3) * K.a
    s.R = s.link == "up" and K.rssi - (s.lq and 9 or 0) or nil
    s.G = K.sats and { lat = 45.12341 + (s.armed and (K.lr and 0.0118 or 0.0021) or 0), lon = 7.56782 + (s.armed and (K.lr and 0.0063 or 0.0004) or 0) }
  end
  -- pretend FC memory shared by the state and the MSP answers (analog VTX only with wgt.demoAnalog)
  local batT, bat, mem
  local batCfg
  -- Betaflight's own count, made at plug-in: volts / Max Cell Voltage + 1 (a full LiHV reads one cell too many at 4.30)
  local function bfCells()
    local v = math.floor((K.full or 4.32) * K.cells * 100 + 0.5)
    return K.hv and math.min(8, math.floor(v / math.floor(batCfg().max * 100 + 0.5)) + 1) or K.cells
  end
  function batCfg()                                        -- parsed once per write, not every frame
    if batT ~= mem[32] then batT, bat = mem[32], P.batteryConfig(mem[32]) end
    return bat
  end
  mem = {
    [111] = { 7, 54, 67, 67, 67, 0, 50, 0, 0x6C, 0x07, 54, 7, 7, 54, 0, 100, 0xE8, 0x03, 0xE8, 0x03, 0xE8, 0x03, 3 },
    [140] = { 1, 100, 100, 100, 100, 100, 100, 100, 100 },
    [32] = { 33, 43, 35, K.cap % 256, math.floor(K.cap / 256), 1, 1, 0x4A, 0x01, 0xAE, 0x01, 0x5E, 0x01 },   -- battery: 3.30 / 4.30 / 3.50 V
    [88] = { 3, 5, 4, 2, 0, 0x89, 0x16, 1, 0, 0, 0, 1, 5, 8, 4 },
    [40] = { 2, 6, 10, 1, 0x90, 0x01, 0, 0, 6, 80, 2, 0, 0, 0, 0 },
    [56] = { 1, 5, 10, 0, 110, 10, 1 },
    [70] = { 3, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0x9F, 0 },
    [42] = { 3, 1 },
  }
  for i = 10, 53 do mem[140][i] = 0 end
  mem[140][18], mem[140][19], mem[140][36], mem[140][37] = 1, 100, 1, 100   -- filter sliders on, 1.00
  local BANDS = { { "BOSCAM A", "A", 5865 }, { "BOSCAM B", "B", 5733 }, { "BOSCAM E", "E", 5705 },
    { "FATSHARK", "F", 5740 }, { "RACEBAND", "R", 5658 } }
  local STEP = { -20, 19, -20, 20, 37 }
  local POW = { 25, 100, 200, 400 }
  -- scenes cycle on FLY only; other pages stay on the bench (connected, disarmed)
  local function cur() return D.hold and SCENES[2] or SCENES[math.floor(getTime() / 600) % #SCENES + 1] end

  function D.inputs(wgt)
    local s, t = cur(wgt), getTime() / 100
    local wave = function(f, a) return math.floor(math.sin(t * f) * a) end
    local up = s.link == "up"
    return {
      link = up, lq = up and (s.lq or 100) or 0, rssi = s.R, rss1 = s.R, rss2 = up and s.R - 6 or nil, snr = up and 9 or nil,
      pwr = up and K.pwr or nil, rate = K.rate, floor = K.floor, v = s.V, mah = s.M, a = s.A, fm = s.armed and "ACRO" or "ACRO*",
      ail = s.armed and wave(1.3, 500) or 0, ele = s.armed and wave(0.9, 400) or 0,
      thr = s.armed and (wave(0.7, 300) - 200) or (s.thr or -1024), rud = s.armed and wave(1.7, 250) or 0,
      txV = getValue("tx-voltage") or 7.7,
      gps = s.G, sats = K.sats,
    }
  end

  -- channel values for the scene (PREARM on AUX5 = ch9, ANGLE on AUX2 = ch6)
  function D.ch(n)
    local s = cur()
    if n == 9 and (s.prearm or s.armed) then return 2000 end
    if n == 5 and s.armed then return 2000 end
    if n == 6 and s.lq then return 1500 end
    return 1000
  end

  function D.state(wgt)
    D.hold = wgt.page ~= "FLY"
    local s, st = cur(wgt), wgt.st
    st.link, st.armed, st.lastArmed, st.reading = s.link, s.armed, s.lastArmed or false, nil
    st.newCraft = false
    st.craft = st.craft and st.craft.demo == D.k and st.craft or { demo = D.k, name = K.name, video = K.video, cells = K.cells,
      hv = K.hv, lr = K.lr, uid = K.uid, hTime = "185,192,201,178,196", hCap = "520,515,530", dayN = 2, dayT = 381, dayLq = 62, dayLqN = 2, frame = "Quad X", propsOut = "1", chg = K.chg, dayD = (function() local d = getDateTime and getDateTime(); return d and (d.year * 400 + d.mon * 32 + d.day) or 0 end)() }
    local old = st.fc and st.fc.status
    st.craft.lastMah = math.floor(455 * K.mah)
    st.craft.hHover = st.craft.hHover or "38,39,38,40,39,41,40,41,42,41"
    st.craft.hTime = K.hTime
    st.craft.hCap = st.craft.hCap or K.hCap
    local analog = wgt.demoAnalog or K.video == "analog"
    st.craft.video = analog and "analog" or "digital"
    st.craft.pitOk = st.craft.pitOk or 1
    st.fc = { api = { major = 1, minor = 46, v = 1.46 }, variant = "Betaflight", version = "4.5.2", board = "SPEEDYBEEF405V4", ranges = ranges, boxIds = BOXIDS, boxNames = BOXNAMES, namesAsked = true,
      vtx = P.vtx(analog and mem[88] or { 5 }), flash = P.flash(mem[70]), mixer = P.mixer(mem[42]),
      battery = batCfg(), cells = bfCells(), status = { flags = s.flags or {},
        pidProfile = old and old.pidProfile or 1, rateProfile = old and old.rateProfile or 1, pidCount = 4, rateCount = 4 } }
    if s.link == "lost" and not wgt.lostAt then wgt.lostAt = getTime() - 1200 end
    if not (s.summary or wgt.dirty) then D.grow(12) end   -- the summary's pack, a few points per quiet frame before it opens (CPU limit)
    if s.link ~= "lost" then wgt.lostAt = nil end
  end

  function D.timeLeft() local s = cur(); return s.armed and math.floor((s.lq and 48 or 95) * K.t) or nil end

  -- pack summary scene: two arms, flown a bit deep (the whoop's pack, scaled to the craft)
  function D.summaryScene() return cur().summary and (not D.closed or getTime() - D.closed > 600) or false end
  -- the pack's line, n points at a time; built once per craft: the same pack every time (CPU limit)
  local line, lv, lq0 = {}, 9, 100
  function D.grow(n)
    for k = #line, math.min(95, #line + n - 1) do
      local v = 4.15 - k * 0.0045 - (k % 9 == 4 and 0.18 or 0) - (k > 47 and k < 50 and 0.05 or 0)
      local lq = (k > 60 and k < 70) and (100 - (k - 60) * 5) or 100
      local t = k * 2 * K.t
      if k == 48 then line[k + 1] = { t, false } else line[k + 1] = { t, v, lq }; lv, lq0 = math.min(lv, v), math.min(lq0, lq) end
    end
  end
  function D.summary()
    if D.sum then return D.sum end
    D.grow(96)
    local mah = math.floor(455 * K.mah)
    local pct = math.floor(mah * 100 / K.cap + 0.5)
    D.sum = { arms = 2, time = math.floor(192 * K.t), mah = mah, pctCap = pct, vLoadMin = 3.55, restAfter = 3.71, restBefore = K.full or 4.33,
      aPeak = 11.6 * K.a, aAvg = 4.1 * K.a, punch = K.lr and 0 or 6, above80 = K.lr and 0 or 9, hover = K.lr and 33 or 41,
      stick = K.lr and { 31, 38, 22 } or { 72, 81, 45 }, minMargin = 7,
      line = line, capEst = math.floor(K.cap * 1.15 / 10) * 10, health = { { pct > 100 and 3 or 2, pct .. "% of the pack used" }, { 1, "Rest 3.71 V/cell after landing" } }, lineLo = { nil, lv, lq0 } }
    return D.sum
  end

  -- a pretend FC for TUNE: answers at once, keeps what is written (ACTUAL rates, simplified tuning on)
  -- m.fault (set by hand in a test copy): "noreply", "nosave" (250 lost), "nocheck" (read-back lost), "profile"
  function D.msp()
    local WR = { [204] = 111, [141] = 140, [33] = 32 }
    local prof = { 0, 0 }                                  -- PID, rate profile (0-based)
    local m = {}
    local saved
    function m.request(cmd, payload, cb)
      local f = m.fault
      if f == "noreply" then return cb(nil, "noreply") end
      if f == "profile" and cmd == 150 then prof[2] = (prof[2] + 1) % 3; m.fault = nil end
      if f == "nosave" and cmd == 250 then return cb(nil, "timeout") end
      if f == "nocheck" and saved and WR[saved] == cmd then saved = nil; return cb(nil, "timeout") end
      if cmd == 250 then saved = m.last end
      m.last = cmd
      if cmd == 150 then return cb({ 125, 0, 0, 0, 0, 0, cur().armed and 1 or 0, 0, 0, 0, prof[1], 20, 0, 4, prof[2], 0, 26, 0, 0, 0, 0, 0, 0, 0, 4 }) end
      if cmd == 130 then local v = math.floor((cur().v or K.full or 4.32) * K.cells * 100 + 0.5)
        return cb({ bfCells(), K.cap % 256, math.floor(K.cap / 256), math.min(255, math.floor(v / 10)), 0, 0, 0, 0, 0, v % 256, math.floor(v / 256) }) end
      if cmd == 137 then
        local B = BANDS[payload[1]]
        local b = { payload[1], 8 }
        for k = 1, 8 do b[#b + 1] = string.byte(B[1], k) or 32 end
        b[#b + 1] = string.byte(B[2]); b[#b + 1] = 1; b[#b + 1] = 8
        for k = 0, 7 do local f = B[3] + k * STEP[payload[1]]; b[#b + 1] = f % 256; b[#b + 1] = math.floor(f / 256) end
        return cb(b)
      end
      if cmd == 138 then
        local v = POW[payload[1]]; local l = tostring(v) .. "   "
        return cb({ payload[1], v % 256, 0, 3, string.byte(l, 1), string.byte(l, 2), string.byte(l, 3) })
      end
      if cmd == 89 then
        local band, ch = math.floor(payload[1] / 8) + 1, payload[1] % 8 + 1
        local f = BANDS[band][3] + (ch - 1) * STEP[band]
        local m = mem[88]; m[2], m[3], m[4], m[6], m[7] = band, ch, payload[3], f % 256, math.floor(f / 256)
        return cb({})
      end
      if cmd == 34 then                                     -- 20 mode slots; the demo ranges first
        if not mem[34] then
          mem[34] = {}
          for k = 1, 20 do local r = ranges[k]; local o = (k - 1) * 4
            mem[34][o + 1], mem[34][o + 2] = r and r.id or 0, r and r.aux or 0
            mem[34][o + 3], mem[34][o + 4] = r and (r.lo - 900) / 25 or 0, r and (r.hi - 900) / 25 or 0 end
        end
        return cb({ table.unpack(mem[34]) })
      end
      if cmd == 35 then local o = payload[1] * 4; for k = 1, 4 do mem[34][o + k] = payload[k + 1] end; return cb({}) end
      if cmd == 142 then                                    -- simplified sliders -> PIDs (rough Betaflight shape)
        local mm, d, pi, ff, ig = payload[2] / 100, payload[5] / 100, payload[6] / 100, payload[8] / 100, payload[4] / 100
        local b = {}
        for ax = 1, 3 do
          local P, I, D, F = 45 * mm * pi, 80 * mm * pi * ig, ax == 3 and 0 or 30 * mm * d, 120 * mm * ff
          for _, v in ipairs({ P, I, D, ax == 3 and 0 or D, F }) do b[#b + 1] = math.floor(v + 0.5) % 256 end
          b[#b + 1] = math.floor(F / 256)
        end
        return cb(b)
      end
      if cmd == 41 then local m = mem[40]; m[5], m[6], m[7], m[8] = payload[2], payload[3], payload[4], payload[5]; return cb({}) end
      if cmd == 57 then local m = mem[56]; m[5], m[6], m[7] = payload[2], payload[3], payload[4]; return cb({}) end
      if cmd == 210 then local v = payload[1]; if v >= 128 then prof[2] = v - 128 else prof[1] = v end; return cb({}) end
      if WR[cmd] then local c = {}; for i = 1, #payload do c[i] = payload[i] end; mem[WR[cmd]] = c; return cb({}) end
      if cmd == 250 then return cb({}) end
      local b = mem[cmd]
      if not b then return cb(nil, "timeout") end
      local c = {}; for i = 1, #b do c[i] = b[i] end
      cb(c)
    end
    function m.busy() return false end
    function m.cancel() end
    function m.tick() end
    function m.setUid() end
    return m
  end

  -- a pretend ELRS module for LINK: answers at once, keeps what is written
  function D.elrs(newElrs)
    local function z(t) local b = {}; for k = 1, #t do b[k] = string.byte(t, k) end; b[#b + 1] = 0; return b end
    local function cat(...) local t = {}; for _, a in ipairs({ ... }) do for _, v in ipairs(a) do t[#t + 1] = v end end; return t end
    local F = { cat({ 0, 9 }, z("Packet Rate"), z("50Hz;100Hz Full;150Hz;250Hz;333Hz Full;500Hz;D250;D500;F500;F1000"), { K.rateI, 0, 9, 5 }, z("")),
      cat({ 0, 9 }, z("Max Power"), z("10;25;50;100;250"), { K.powI, 0, 4, 3 }, z("mW")),
      cat({ 0, 13 }, z("Enable WiFi"), { 0, 20 }, z("")), cat({ 0, 13 }, z("BLE Joystick"), { 0, 20 }, z("")),
      cat({ 0, 9 }, z("Dynamic"), z("Off;On;AUX9"), { 1, 0, 2, 1 }, z("")),
      cat({ 0, 9 }, z("Telem Ratio"), z("Std;Off;1:128;1:64;1:32;1:16;1:8;1:4;1:2;Race"), { 0, 0, 9, 0 }, z("")) }
    local E
    local function cmdAnswer(id, step) E.handle(0x2B, cat({ 0xEA, 0xEE, id, 0 }, { 0, 13 }, z(id == 3 and "Enable WiFi" or "BLE Joystick"), { step, 20 }, z(""))) end
    local uid = { 1, 2, 3, 4, 5, 6 }                  -- the binding UID: set and asked over the module's own MSP
    E = newElrs(function(cmd, b)
      if cmd == 0x28 then E.handle(0x29, cat({ 0xEA, 0xEE }, z("ELRS TX"), { 69, 76, 82, 83, 0, 0, 0, 0, 0, 4, 1, 0, 6, 1 }))
      elseif cmd == 0x7C and b[5] == 0x2D then uid = { table.unpack(b, 7, 12) }
      elseif cmd == 0x7A and b[5] == 0x2D then E.handle(0x7B, cat({ 0xEA, 0xEE, 0x30, 7, 0x2D, 0 }, uid, { 0 }))
      elseif cmd == 0x2C and F[b[3]] then E.handle(0x2B, cat({ 0xEA, 0xEE, b[3], 0 }, F[b[3]]))
      elseif cmd == 0x2D and (b[3] == 3 or b[3] == 4) then if b[4] == 1 then cmdAnswer(b[3], 2) end
      elseif cmd == 0x2D and F[b[3]] then local f = F[b[3]]; f[#f - 4] = b[4] end
    end)
    return E
  end

  -- a flight log in memory: three days of packs (CRAFT > Logs, Packs)
  function D.logs(newLogs)
    local files = {}
    local fs = { read = function(p) return files[p] end, write = function(p, b) files[p] = b; return true end,
      del = function(p) files[p] = nil end, list = function() local t = {}; for k in pairs(files) do t[#t + 1] = string.match(k, "[^/]+$") end; return t end,
      size = function(p) return files[p] and #files[p] end }
    local L = newLogs(fs, "/demo/")
    local d = getDateTime and getDateTime() or { year = 2026, mon = 12, day = 12 }
    local uid = K.uid
    local plan = { { -2, 10, 2, 190, 3.42, 1, 1 }, { -2, 10, 25, 201, 3.38, 2, 1 }, { -2, 10, 47, 186, 3.35, 3, 1 },
      { -1, 17, 5, 178, 3.44, 1, 1 }, { -1, 17, 30, 196, 3.31, 2, 2 }, { 0, 9, 40, 185, 3.40, 3, 1 }, { 0, 10, 4, 192, 3.29, 1, 2 } }
    local k = 0
    function L.seed()                          -- one pack per call (create() and each refresh stay under the CPU limit)
      k = k + 1
      local p = plan[k]
      if not p then return false end
      local line = {}
      local T = math.floor(p[4] * K.t)
      for t = 0, T, 6 * K.t do line[#line + 1] = { t, 3.95 - 0.5 * t / T - (t % 20 == 0 and 0.08 or 0), 100 - (t > T * 0.6 and 30 or 0) } end
      line[#line + 1] = { T, false }
      L.add(uid, { time = T, vLoadMin = p[5], mah = math.floor((400 + p[6] * 10) * K.mah), pack = p[6], health = p[7] > 1 and { { 2, "x" } } or {},
        capEst = math.floor((520 - p[6] * 5) * K.cap / 450) }, line, { year = d.year, mon = d.mon, day = math.max(1, d.day + p[1]), hour = p[2], min = p[3] })
      return true
    end
    return L
  end

  return D
end
