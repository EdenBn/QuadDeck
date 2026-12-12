--[[
  QuadDeck · Demo option: sample data for the simulator and guide screenshots.
  Cycles through scenes every 6 s (arming flag, PREARM, armed, low battery, link lost). Sticks move.
  Nothing is sent to any FC; the real state layer is not used while Demo is on.
]]
return function(P)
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
  local D = {}
  -- pretend FC memory shared by the state and the MSP answers (analog VTX only with wgt.demoAnalog)
  local batT, bat, mem
  local function batCfg()                                  -- parsed once per write, not every frame
    if batT ~= mem[32] then batT, bat = mem[32], P.batteryConfig(mem[32]) end
    return bat
  end
  mem = {
    [111] = { 7, 54, 67, 67, 67, 0, 50, 0, 0x6C, 0x07, 54, 7, 7, 54, 0, 100, 0xE8, 0x03, 0xE8, 0x03, 0xE8, 0x03, 3 },
    [140] = { 1, 100, 100, 100, 100, 100, 100, 100, 100 },
    [32] = { 33, 43, 35, 0xC2, 0x01, 1, 1, 0x4A, 0x01, 0xAE, 0x01, 0x5E, 0x01 },   -- battery: 3.30 / 4.30 / 3.50 V, 450 mAh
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
    return {
      link = s.link == "up", lq = s.link == "up" and (s.lq or 100) or 0, rssi = s.link == "up" and -58 or nil,
      rss1 = s.link == "up" and -58 or nil, rss2 = s.link == "up" and -64 or nil, snr = s.link == "up" and 9 or nil,
      pwr = s.link == "up" and 100 or nil,
      rate = "500Hz", floor = -105, v = s.v or 4.32, mah = s.mah or 0, a = s.a or 0.3, fm = s.armed and "ACRO" or "ACRO*",
      ail = s.armed and wave(1.3, 500) or 0, ele = s.armed and wave(0.9, 400) or 0,
      thr = s.armed and (wave(0.7, 300) - 200) or (s.thr or -1024), rud = s.armed and wave(1.7, 250) or 0,
      txV = getValue("tx-voltage") or 7.7,
      gps = { lat = 45.12341 + (s.armed and 0.0021 or 0), lon = 7.56782 + (s.armed and 0.0004 or 0) }, sats = 9,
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
    st.craft = st.craft and st.craft.demo and st.craft or { demo = true, name = "AIR75", video = "digital", cells = 1,
      uid = "3A010203040506070809C902", hTime = "185,192,201,178,196", hCap = "520,515,530", dayN = 2, dayT = 381, dayLq = 62, dayLqN = 2, frame = "Quad X", propsOut = "1", chg = "Rates Pitch; Capacity 450 to 650 mAh", dayD = (function() local d = getDateTime and getDateTime(); return d and (d.year * 400 + d.mon * 32 + d.day) or 0 end)() }
    local old = st.fc and st.fc.status
    st.craft.lastMah = 455
    st.craft.hHover = st.craft.hHover or "38,39,38,40,39,41,40,41,42,41"
    st.craft.hTime = "176,185,192,188,201,178,196,190,205,192"
    st.craft.hCap = st.craft.hCap or "530,525,528,520,515,522,518,530"
    st.craft.video = wgt.demoAnalog and "analog" or "digital"
    st.craft.pitOk = st.craft.pitOk or 1
    st.fc = { api = { major = 1, minor = 46, v = 1.46 }, variant = "Betaflight", version = "4.5.2", board = "SPEEDYBEEF405V4", ranges = ranges, boxIds = BOXIDS, boxNames = BOXNAMES, namesAsked = true,
      vtx = P.vtx(wgt.demoAnalog and mem[88] or { 5 }), flash = P.flash(mem[70]), mixer = P.mixer(mem[42]),
      battery = batCfg(), status = { flags = s.flags or {},
        pidProfile = old and old.pidProfile or 1, rateProfile = old and old.rateProfile or 1, pidCount = 4, rateCount = 4 } }
    if s.link == "lost" and not wgt.lostAt then wgt.lostAt = getTime() - 1200 end
    if s.link ~= "lost" then wgt.lostAt = nil end
  end

  function D.timeLeft() local s = cur(); return s.armed and (s.lq and 48 or 95) or nil end

  -- pack summary scene: a 1S 450 mAh whoop pack, two arms, flown a bit deep
  function D.summaryScene() return cur().summary and (not D.closed or getTime() - D.closed > 600) or false end
  function D.summary()
    local line, t = {}, 0
    for k = 0, 95 do
      local v = 4.15 - k * 0.0045 - (k % 9 == 4 and 0.18 or 0) - (k > 47 and k < 50 and 0.05 or 0)
      local lq = (k > 60 and k < 70) and (100 - (k - 60) * 5) or 100
      if k == 48 then line[#line + 1] = { t, false } else line[#line + 1] = { t, v, lq } end
      t = t + 2
    end
    return { arms = 2, time = 192, mah = 455, pctCap = 101, vLoadMin = 3.55, restAfter = 3.71, restBefore = 4.33,
      aPeak = 11.6, aAvg = 4.1, punch = 6, above80 = 9, hover = 41, stick = { 72, 81, 45 }, minMargin = 7,
      line = line, capEst = 520, health = { { 3, "101% of the pack used" }, { 1, "Rest 3.71 V/cell after landing" } } }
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
      if cmd == 130 then local v = math.floor((cur().v or 4.32) * 100 + 0.5); return cb({ 1, 194, 1, math.floor(v / 10), 0, 0, 0, 0, 0, v % 256, math.floor(v / 256) }) end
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
    local F = { cat({ 0, 9 }, z("Packet Rate"), z("50Hz;100Hz Full;150Hz;250Hz;333Hz Full;500Hz;D250;D500;F500;F1000"), { 5, 0, 9, 5 }, z("")),
      cat({ 0, 9 }, z("Max Power"), z("10;25;50;100;250"), { 3, 0, 4, 3 }, z("mW")),
      cat({ 0, 13 }, z("Enable WiFi"), { 0, 20 }, z("")), cat({ 0, 13 }, z("BLE Joystick"), { 0, 20 }, z("")),
      cat({ 0, 9 }, z("Dynamic"), z("Off;On;AUX9"), { 1, 0, 2, 1 }, z("")),
      cat({ 0, 9 }, z("Telem Ratio"), z("Std;Off;1:128;1:64;1:32;1:16;1:8;1:4;1:2;Race"), { 0, 0, 9, 0 }, z("")) }
    local E
    local function cmdAnswer(id, step) E.handle(0x2B, cat({ 0xEA, 0xEE, id, 0 }, { 0, 13 }, z(id == 3 and "Enable WiFi" or "BLE Joystick"), { step, 20 }, z(""))) end
    E = newElrs(function(cmd, b)
      if cmd == 0x28 then E.handle(0x29, cat({ 0xEA, 0xEE }, z("ELRS TX"), { 0, 0, 0, 0, 0, 0, 0, 0, 0, 4, 1, 0, 6, 1 }))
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
    local uid = "3A010203040506070809C902"
    local plan = { { -2, 10, 2, 190, 3.42, 1, 1 }, { -2, 10, 25, 201, 3.38, 2, 1 }, { -2, 10, 47, 186, 3.35, 3, 1 },
      { -1, 17, 5, 178, 3.44, 1, 1 }, { -1, 17, 30, 196, 3.31, 2, 2 }, { 0, 9, 40, 185, 3.40, 3, 1 }, { 0, 10, 4, 192, 3.29, 1, 2 } }
    local k = 0
    function L.seed()                          -- one pack per call (create() and each refresh stay under the CPU limit)
      k = k + 1
      local p = plan[k]
      if not p then return false end
      local line = {}
      for t = 0, p[4], 6 do line[#line + 1] = { t, 3.95 - 0.5 * t / p[4] - (t % 20 == 0 and 0.08 or 0), 100 - (t > p[4] * 0.6 and 30 or 0) } end
      line[#line + 1] = { p[4], false }
      L.add(uid, { time = p[4], vLoadMin = p[5], mah = 400 + p[6] * 10, pack = p[6], health = p[7] > 1 and { { 2, "x" } } or {},
        capEst = 520 - p[6] * 5 }, line, { year = d.year, mon = d.mon, day = math.max(1, d.day + p[1]), hour = p[2], min = p[3] })
      return true
    end
    return L
  end

  return D
end
