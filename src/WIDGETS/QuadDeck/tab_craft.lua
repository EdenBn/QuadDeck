-- QuadDeck · CRAFT tab: quad, packs, logs, PIT, TXled, settings, the new-craft steps (loaded the first time the tab opens; the shared screen kit comes in U)
-- © 2026 Eden Banim
return function(U)
local C, FL, F_B, F_S, F_T, K, P, T = U.C, U.FL, U.F_B, U.F_S, U.F_T, U.K, U.P, U.T
local TESTED, VERSION, X, auxName, backRow, box, button, cover = U.TESTED, U.VERSION, U.X, U.auxName, U.backRow, U.box, U.button, U.cover
local craftTips, floor, fmtTime, hist, hit, icon, knownCrafts, lightsGet = U.craftTips, U.floor, U.fmtTime, U.hist, U.hit, U.icon, U.knownCrafts, U.lightsGet
local lightsOwn, lightsSave, max, min, moved, opt, packCells, rangeOf = U.lightsOwn, U.lightsSave, U.max, U.min, U.moved, U.opt, U.packCells, U.rangeOf
local safeWrite, store, swLabel, switchPill, text, tile, today, mk = U.safeWrite, U.store, U.swLabel, U.switchPill, U.text, U.tile, U.today, U.mk
---------------------------------------------------------------- CRAFT
local craftLights                                -- defined with the lights screen below

-- a new craft, in steps: what it is, battery, long range check, TXled; then remembered. Nothing goes to the FC.
local function craftWizard(wgt, W, H)
  local st, c = wgt.st, wgt.st.craft
  local n = wgt.cw
  if not n or not c then return end
  local leds = setRGBLedColor and applyRGBLedColors and true
  local last = leds and 4 or 3
  cover(W, H, 0)
  local function go(k) wgt.cw = k; wgt.dirty = true end
  text(12, 10, W - 24, "New craft - step " .. n .. " of " .. last, F_S, C.muted)
  local y = 30
  if n == 1 then
    text(12, y, W - 24, (c.name and c.name ~= "") and c.name or "No craft name", F_T, C.text)
    local mx = st.fc.mixer
    text(12, y + 40, W - 24, (mx and (mx.name .. ", props " .. (mx.propsOut and "out" or "in")) or "Frame unknown") ..
      " - video " .. (c.video or "?"), F_B, C.text)
    text(12, y + 66, W - 24, (c.name and c.name ~= "") and "Name and frame come from Betaflight. Change them there."
      or "Set Craft name in Betaflight > Configuration; it names the tab and the logs.", F_S, C.muted)
  elseif n == 2 then
    text(12, y, W - 24, "Battery", F_T, C.text)
    local cap = st.fc.battery and st.fc.battery.capacity
    local cells = tonumber(c.cells) or packCells(wgt) or 1
    c.cells = cells
    button(12, y + 40, 64, 44, "-", function() c.cells = max(1, cells - 1); wgt.dirty = true end, C.rule)
    text(80, y + 50, 100, cells .. "S", F_T, C.text, CENTER)
    button(184, y + 40, 64, 44, "+", function() c.cells = min(8, cells + 1); wgt.dirty = true end, C.rule)
    text(264, y + 44, W - 276, "cells (from the voltage now)", F_S, C.muted)
    text(12, y + 96, W - 24, "Capacity " .. ((cap and cap > 0) and (cap .. " mAh, from Betaflight") or "not set in Betaflight (Power & Battery)"), F_B, C.text)
    for k, o in ipairs({ { "LiPo", nil }, { "LiHV", "1" } }) do        -- LiHV: full at 4.35 V a cell
      local on = c.hv == o[2]
      button(12 + (k - 1) * 120, y + 126, 112, 40, o[1], function() c.hv = o[2]; wgt.dirty = true end,
        on and C.accent or C.rule, on and C.dark or C.text)
    end
  elseif n == 3 then
    text(12, y, W - 24, "Long range pre-flight check?", F_T, C.text)
    text(12, y + 36, W - 24, "Before each pack: GPS 8+ sats and link margin 20 dB+. For a craft you fly far.", F_S, C.muted)
    for k, o in ipairs({ { "Off", nil }, { "On", "1" } }) do
      local on = c.lr == o[2]
      button(12 + (k - 1) * 120, y + 64, 112, 44, o[1], function() c.lr = o[2]; wgt.dirty = true end,
        on and C.accent or C.rule, on and C.dark or C.text)
    end
  else
    local on = wgt.ltCfg and wgt.ltCfg.on
    text(12, y, W - 24, "TXled", F_T, C.text)
    text(12, y + 36, W - 24, on and "TXled is on: this craft uses the same looks."
      or "The gimbal rings and 6POS buttons can show arm state, link and pack. Off until you turn them on.", F_S, C.muted)
    if not on then button(12, y + 80, 220, 44, "Set up TXled", function()
      st.newCraft = false; store.save(c.uid, c); wgt.cw = nil; wgt.goSub("CRAFT", "LIGHTS")
    end, C.rule) end
  end
  local by, bw = H - 46 - 44, floor((W - 8 - 6) / 2)
  button(4, by, bw, 40, n == 1 and "Later" or "Back", function() if n == 1 then wgt.cw = nil; wgt.dirty = true else go(n - 1) end end, C.rule)
  button(10 + bw, by, bw, 40, n == last and "Save craft" or "Next", function()
    if n < last then return go(n + 1) end
    st.newCraft = false; store.save(c.uid, c); wgt.cw = nil; wgt.dirty = true
  end, C.accent, C.dark)
end



-- trend over the last packs: one dot per pack, a line at the median
local function trend(x, y, w, h, vals, title, fmt, col)
  box(x, y, w, h, C.surface, 6)
  local med = FL.median(vals)
  text(x + 8, y + 2, w - 16, title .. (med and (" - median " .. fmt(med)) or " - no packs yet"), F_S, C.muted)
  if #vals < 2 then return end
  local lo, hi = 1e9, -1e9
  for _, v in ipairs(vals) do lo = min(lo, v); hi = max(hi, v) end
  if hi - lo < 1e-6 then lo, hi = lo - 1, hi + 1 end
  local py = function(v) return y + h - 6 - floor((v - lo) / (hi - lo) * (h - 26)) end
  box(x + 8, py(med), w - 16, 1, C.rule)
  for k, v in ipairs(vals) do
    local px = x + 8 + floor((k - 1) / (#vals - 1) * (w - 22))
    K.later[#K.later + 1] = function() box(px, py(v) - 2, 5, 5, col, 2) end
  end
  text(x + w - 120, y + 2, 112, "last " .. fmt(vals[#vals]), F_S, C.text, RIGHT)
end

local function pageTrends(wgt, W, H)
  local c = wgt.st.craft
  local y0, ah = 6, H - 46 - 6 - 4 - 40
  local h = floor((ah - 8) / 3)
  trend(4, y0, W - 8, h, hist(c, "hTime"), "Air time per pack", fmtTime, C.accent)
  trend(4, y0 + h + 4, W - 8, h, hist(c, "hHover"), "Hover throttle %", function(v) return floor(v + 0.5) .. "%" end, C.info)
  trend(4, y0 + 2 * (h + 4), W - 8, h, hist(c, "hCap"), "Pack capacity measured", function(v) return floor(v) .. " mAh" end, C.ok)
  text(8, H - 46 - 34, W - 120, "Last 20 packs of " .. (c.name or "this craft") .. ". Hover rising = props or motors wearing.", F_S, C.muted)
  button(W - 100, H - 46 - 40, 96, 36, "Back", function() wgt.craftView = nil; wgt.dirty = true end, C.rule)
end

-- sensor calibration: charger mAh and a multimeter fix Betaflight's current and voltage scales
local function calOverlay(wgt, W, H)
  local J = wgt.hvJob                             -- LiHV: Max Cell Voltage to 4.40 V, the checked way
  if J then
    cover(W, H, 0)
    box(24, 40, W - 48, H - 88, C.surface, 10)
    local by, bw = H - 96, floor((W - 96) / 2)
    local function close() wgt.hvJob = nil; wgt.dirty = true end
    if J.phase == "confirm" then
      text(40, 52, W - 80, "Max Cell Voltage: " .. string.format("%.2f", J.old) .. " V  to  4.40 V?", F_T, C.text)
      text(40, 100, W - 80, "Power & Battery in Betaflight. Changes the cell count of a full pack and the voltage-based "
        .. "battery %; warning and minimum stay. 5S and up: use Force Cell Count. Checked, backed up, saved, read back.", F_S, C.muted)
      button(40, by, bw, 44, "Cancel", close, C.rule)
      button(56 + bw, by, bw, 44, "Write", function()
        J.phase, J.msg = "busy", "Checking disarmed"
        safeWrite(wgt, { read = 32, write = 33, name = "Max Cell Voltage",
          parse = function(b) return #b == 13 and { raw = b, c = P.batteryConfig(b) } or nil end,   -- 13 bytes in 4.3 - 2026.12
          payload = function(o)
            if math.abs(o.c.max - J.old) > 0.005 then return nil, "Changed on the FC meanwhile" end
            local pl = {}; for k = 1, 13 do pl[k] = o.raw[k] end
            pl[2], pl[10], pl[11] = 44, 440 % 256, floor(440 / 256)
            return pl
          end,
          verify = function(o) return math.abs(o.c.max - 4.40) < 0.005 end },
          function(ok, msg)
            J.phase, J.ok, J.msg = "result", ok, ok and (msg .. ". Re-plug the pack to count again") or msg
            if ok and wgt.st.fc.battery then wgt.st.fc.battery.max = 4.40 end
            wgt.dirty = true
          end, function(m) J.msg = m; wgt.dirty = true end)
        wgt.dirty = true
      end, C.accent, C.dark)
    else
      text(40, 60, W - 80, J.msg or "", F_T, J.phase == "result" and (J.ok and C.text or C.warn) or C.muted)
      if J.phase == "result" then button(40, by, W - 80, 44, "Done", close, C.rule) end
    end
    return
  end
  local K2 = wgt.cal
  if not K2 or not K2.phase then return end
  local st = wgt.st
  cover(W, H, 0)
  box(12, 38, W - 24, H - 84, C.surface, 10)
  local x0, cw = 24, W - 48
  if K2.phase == "busy" then
    text(x0, 100, cw, function() return (K2.msg or "") .. "..." end, F_T, C.text, CENTER) return
  elseif K2.phase == "result" then
    text(x0, 80, cw, K2.msg or "", F_T, K2.ok and C.text or C.errText)
    button(x0, H - 92, cw, 40, "OK", function() K2.phase = "pick"; K2.cur, K2.volt = nil, nil; wgt.calRead(); wgt.dirty = true end, C.accent, C.dark)
    return
  end
  local fcMah, fcV = st.craft and tonumber(st.craft.lastMah), K2.v100 or wgt.inp.v
  local function row(y, title, have, val, fmt, stepv, ok, apply)
    text(x0, y, cw, title, F_S, C.muted)
    text(x0, y + 16, 200, have, F_S, C.text)
    button(x0 + 196, y + 10, 40, 36, "-", function() K2[val] = (K2[val] or 0) - stepv; wgt.dirty = true end, C.rule)
    text(x0 + 238, y + 18, 82, function() return K2[val] and fmt(K2[val]) or "-" end, F_B, C.text, CENTER)
    button(x0 + 322, y + 10, 40, 36, "+", function() K2[val] = (K2[val] or 0) + stepv; wgt.dirty = true end, C.rule)
    button(x0 + 368, y + 10, cw - 368, 36, "Write", function() if ok() then apply() end end,
      ok() and C.accent or C.rule, ok() and C.dark or C.muted, F_S)
  end
  local real = st.fc.battery and st.fc.battery.iSource == 1     -- the scale is the ADC sensor's: an ESC source ignores it
  -- current: true use / FC count; Betaflight current goes down as the scale goes up
  local function curNew()
    local m = K2.cur
    if not (m and m.type == 1 and real and fcMah and fcMah > 50 and K2.ch and K2.ch > 0) then return nil end
    local r = fcMah / K2.ch
    if r < 0.7 or r > 1.3 then return nil, "over 30% off - check the numbers" end
    local w = floor(m.scale * r + 0.5)
    if w == 0 or w < -16000 or w > 16000 then return nil, "outside Betaflight's range - set it in Betaflight" end
    return w
  end
  local function voltNew()
    local m = K2.volt
    if not (m and fcV and fcV > 1 and K2.meter and K2.meter > 1) then return nil end
    local r = K2.meter / fcV
    if r < 0.85 or r > 1.15 then return nil, "over 15% off - check the numbers" end
    return min(255, max(10, floor(m.scale * r + 0.5)))
  end
  local cn, cwhy = curNew()
  local vn, vwhy = voltNew()
  local vy2 = H >= 300 and 124 or 112
  row(46, "Current: charger put back (mAh)", fcMah and ("FC counted " .. fcMah .. " mAh") or "Fly a pack first", "ch",
    function(v) return tostring(floor(v)) end, 10, function() return cn ~= nil end, function()
      local want = cn
      K2.phase, K2.msg = "busy", "Checking disarmed"
      safeWrite(wgt, { read = 40, parse = function(b) return P.meter(b, "a") end, write = 41, name = "Current scale",
        payload = function(o) if o.scale ~= K2.cur.scale then return nil, "Changed on the FC meanwhile" end
          local w = want % 65536                     -- int16, two's complement
          return { 10, w % 256, floor(w / 256), o.offset % 65536 % 256, floor(o.offset % 65536 / 256) } end,
        verify = function(o) return o.scale == want end },
        function(ok, msg) K2.ok, K2.msg, K2.phase = ok, msg, "result"; wgt.dirty = true end, function(m) K2.msg = m end)
      wgt.dirty = true
    end)
  text(x0, vy2 - 24, cw, not real and "No current sensor on this craft" or K2.cur == nil and "Reading the FC..."
    or K2.cur == false and "Unknown layout on this firmware: read-only"
    or cn and ("Scale " .. K2.cur.scale .. " to " .. cn) or (cwhy or "Enter what the charger put back"), F_S,
    cn and C.accent or C.muted)
  row(vy2, "Voltage: multimeter on the pack (V)", fcV and string.format("FC reads %.2f V", fcV) or "Connect the pack", "meter",
    function(v) return string.format("%.2f", v) end, 0.01, function() return vn ~= nil end, function()
      local want = vn
      K2.phase, K2.msg = "busy", "Checking disarmed"
      safeWrite(wgt, { read = 56, parse = function(b) return P.meter(b, "v") end, write = 57, name = "Voltage scale",
        payload = function(o) if o.scale ~= K2.volt.scale then return nil, "Changed on the FC meanwhile" end
          return { 10, want, o.divval, o.divmul } end,
        verify = function(o) return o.scale == want end },
        function(ok, msg) K2.ok, K2.msg, K2.phase = ok, msg, "result"; wgt.dirty = true end, function(m) K2.msg = m end)
      wgt.dirty = true
    end)
  text(x0, vy2 + 52, cw, K2.volt == nil and "Reading the FC..." or K2.volt == false and "Unknown layout on this firmware: read-only" or vn and ("Scale " .. K2.volt.scale .. " to " .. vn)
    or (vwhy or "Enter what the meter shows"), F_S, vn and C.accent or C.muted)
  if H >= 300 then text(x0, 198, cw, "Disarmed only. Old values are backed up first.", F_S, C.muted) end
  button(x0, H - 92, cw, 40, "Done", function() K2.phase = nil; wgt.dirty = true end, C.rule)
end

local pageSummary = U.pageSummary                -- the FLY pack summary, used by CRAFT > Logs
-- suggestion cards from tips[from] down to bottom; the ones that don't fit: "+N more", a tap shows them on a page
local function tipCards(wgt, c, tips, from, x, y, rw, bottom)
  local cpl, last = floor((rw - 16) / 7), from - 1
  for k = from, #tips do
    local t = tips[k]
    local h = 17 * math.ceil(#t[1] / cpl) + 46
    if y + h > bottom - (k < #tips and 40 or 0) then break end
    box(x, y, rw, h - 4, C.surface, 8)
    text(x + 8, y + 4, rw - 16, t[1], F_S, C.text)
    -- a note to acknowledge is grey "Got it"; a real action (Set timer...) keeps the accent
    local ack = t[2] == "OK"
    if t[2] then button(x + 8, y + h - 42, 100, 36, ack and "Got it" or t[2], function() t[3](); wgt.dirty = true end,
      ack and C.rule or C.accent, ack and C.text or C.dark) end
    if t[4] then
      button(x + rw - 98, y + h - 42, 90, 36, "Not now", function() c[t[4]] = t[5]; store.save(c.uid, c); wgt.dirty = true end, C.rule)
    end
    y = y + h; last = k
  end
  if last < #tips then
    button(x, y, rw, 36, "+" .. (#tips - last) .. " more suggestions", function()
      wgt.craftView, wgt.tipFrom = "tips", last + 1; wgt.dirty = true
    end, C.rule, C.text, F_S)
    y = y + 40
  end
  return y
end

local function craftQuad(wgt, W, H)
  local st = wgt.st
  local c = st.craft
  if c and wgt.craftView == "tips" then             -- the suggestions that didn't fit beside the quad
    button(4, 4, 84, 36, "< Quad", function() wgt.craftView, wgt.tipFrom = nil, nil; wgt.dirty = true end, C.surface, C.text, F_S)
    text(100, 12, 300, "Suggestions", F_B + BOLD, C.text)
    local tips = craftTips(wgt)
    local from = min(wgt.tipFrom or 1, max(1, #tips))
    if #tips == 0 then text(8, 52, W - 16, "No suggestions for this craft.", F_B, C.muted) return end
    tipCards(wgt, c, tips, from, 4, 44, W - 8, H - 50)
    return
  end
  local y0 = wgt.craftView and 6 or 42
  if not wgt.craftView then backRow(wgt, "CRAFT", "Craft", c and c.name or "Quad") end
  if c and wgt.craftView == "trends" then return pageTrends(wgt, W, H) end
  if c and wgt.craftView == "props" then             -- motor order and spin, top view (Betaflight's default order)
    local pin = c.propsOut ~= "1"
    box(4, y0, W - 8, H - 46 - y0 - 4, C.surface, 8)
    text(12, y0 + 6, 200, (c.frame or "Quad X") .. ", props " .. (pin and "in" or "out"), F_B + BOLD, C.text)
    text(12, y0 + 30, 210, "Top view, front up. Each motor spins the way shown; the prop's leading edge goes that way.", F_S, C.muted)
    text(12, y0 + 96, 210, pin and "Props in: front props turn towards the middle." or "Props out: front props turn away from the middle (keeps the camera clear of grass).", F_S, C.muted)
    local cx, cy, d = W - 130, y0 + 98, 52
    box(cx - 22, cy - 16, 44, 32, C.rule, 6)
    text(cx - 26, cy - d - 10, 52, "front", F_S, C.text, CENTER)
    local cw = { [1] = true, [2] = false, [3] = false, [4] = true }        -- props in, Betaflight Quad X
    for m, xy in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
      local x, y = cx + xy[1] * d, cy + xy[2] * d
      local turn = cw[m] == pin
      box(x - 24, y - 24, 48, 48, turn and C.accent or C.info, 24)
      icon(x - 18, y - 18, turn and "cw_d" or "ccw_d", 36)
      text(x + (xy[1] > 0 and 22 or -48), y - 34, 26, tostring(m), F_B + BOLD, C.text, CENTER)
      text(x - 30, y + 25, 60, turn and "CW" or "CCW", F_S, C.muted, CENTER)
    end
    text(12, H - 46 - 64, W - 160, "Motor numbers are Betaflight's default order; a remapped board differs.", F_S, C.muted)
    button(W - 100, H - 46 - 40, 96, 36, "Back", function() wgt.craftView = nil; wgt.dirty = true end, C.rule)
    return
  end
  if not c then
    box(4, y0, W - 8, H - 46 - y0 - 4, C.surface, 8)
    text(12, y0 + 10, W - 24, "No craft yet. Power a quad: it is recognised by its flight controller.", F_B, C.muted)
    return
  end
  -- left: this craft
  local lw = floor((W - 12) / 2)
  box(4, y0, lw, H - 46 - y0 - 4, C.surface, 8)
  local packs = #hist(c, "hTime")
  local rows = {
    { "Name", c.name }, { "Video", c.video or "-" }, { "Battery", (c.cells and (c.cells .. "S") or "-") ..
      (st.fc.battery and st.fc.battery.capacity and st.fc.battery.capacity > 0 and (" " .. st.fc.battery.capacity .. " mAh") or "") },
    { "Status", st.link == "up" and (st.newCraft and "new - connected" or "connected") or "not connected" },
    { "Firmware", st.fc.version and ((st.fc.variant or "Betaflight") .. " " .. st.fc.version) or "-" },
    st.fc.board and { "Board", st.fc.board } or nil,
    { "Today", tonumber(c.dayD) == today() and (c.dayN .. " packs  " .. fmtTime(tonumber(c.dayT) or 0)) or ("none (" .. packs .. " logged)") },
    st.fc.flash and st.fc.flash.pct > 80 and { "Blackbox", st.fc.flash.pct .. "% full - download and erase" } or nil,
    { "Props", c.frame and (c.frame .. ", props " .. (c.propsOut == "1" and "out" or "in") .. "") or "-" },
    { "Long range", c.lr == "1" and "GPS + margin check on" or "check off" },
  }
  do local r2 = {}; for k = 1, 12 do if rows[k] then r2[#r2 + 1] = rows[k] end end; rows = r2 end   -- drop hidden rows
  if tonumber(c.dayD) == today() and c.dayLq then rows[#rows + 1] = { "Worst link", "LQ " .. c.dayLq .. "%" .. (c.dayLqN and (" (pack " .. c.dayLqN .. ")") or "") } end
  local ht = hist(c, "hTime")
  if #ht > 0 then
    local last = {}
    for k = max(1, #ht - 2), #ht do last[#last + 1] = fmtTime(ht[k]) end
    rows[#rows + 1] = { "Last packs", table.concat(last, "  ") }
  end
  local rh = min(24, floor((H - 46 - y0 - 12 - 40) / #rows))
  for k, r in ipairs(rows) do
    local y = y0 + 6 + (k - 1) * rh
    text(12, y + 2, 80, r[1], F_S, C.muted)
    text(92, y + (rh < 20 and 2 or 0), lw - 96, r[2], rh < 20 and F_S or F_B, C.text)
    if r[1] == "Long range" then                                   -- tap: pre-flight adds GPS sats and link margin
      icon(lw - 9, y + floor(rh / 2) - 8, "chev_w")
      hit(8, y, lw - 8, rh, function()
        if not c.uid then return end
        wgt.pick = { title = "Long range pre-flight check", cur = c.lr == "1",
          list = { { "Off", false, "the usual checks" }, { "On", true, "GPS 8+ sats, margin 20 dB+" } },
          set = function(v) c.lr = v and "1" or nil; store.save(c.uid, c) end }
        wgt.dirty = true
      end)
    end
    if r[1] == "Props" and c.frame == "Quad X" then
      icon(lw - 9, y + floor(rh / 2) - 8, "chev_w")                -- tap shows the motor order
      hit(8, y, lw - 8, rh, function() wgt.craftView = "props"; wgt.dirty = true end)
    end
  end
  local bwid = floor((lw - 20) / 2)
  button(12, H - 46 - 42, bwid, 36, "Trends", function() wgt.craftView = "trends"; wgt.dirty = true end, C.rule, C.text, F_S)
  button(20 + bwid, H - 46 - 42, bwid, 36, "Calibrate", function()   -- current and voltage sensors
    if st.link ~= "up" or st.armed then return end
    wgt.cal = { phase = "pick", ch = tonumber(c.lastMah), meter = wgt.inp.v and floor(wgt.inp.v * 100 + 0.5) / 100 }
    wgt.calRead(); wgt.dirty = true
  end, C.rule, function() return st.link == "up" and not st.armed and C.text or C.muted end, F_S)
  -- right: suggestions, then other known crafts
  local x, rw = lw + 8, W - lw - 12
  local tips = craftTips(wgt)
  local y = tipCards(wgt, c, tips, 1, x, y0, rw, H - 50)
  if #tips == 0 then text(x + 4, y + 4, rw - 8, "No suggestions for this craft.", F_S, C.muted); y = y + 26 end
  local others = knownCrafts()
  if #others > 0 and y + 40 < H - 50 then
    text(x + 4, y + 4, rw, "Known crafts", F_S, C.muted)
    y = y + 22
    for _, o in ipairs(others) do
      if y + 20 > H - 50 then break end
      local n = #hist(o, "hTime")
      text(x + 4, y, rw - 8, (o.name or "?") .. (n > 0 and (" - " .. n .. " packs") or "") .. (o.uid == c.uid and " (this one)" or ""), F_S, C.text)
      y = y + 18
    end
  end
end

local function craftHome(wgt, W, H)
  local st, c = wgt.st, wgt.st.craft
  local tips = c and #craftTips(wgt) or 0
  local list = {
    { c and c.name or "Quad", c and (st.link == "up" and "connected" or "not connected") or "power a quad to add it", "QUAD", nil,
      tips > 0 and function() return { tostring(tips), tips > 1 and "suggestions" or "suggestion" } end },
    { "Packs", c and (wgt.packNo and "battery wear, this pack" or "battery wear") or "-", "PACKS", not c,
      wgt.packNo and function() return { "#" .. wgt.packNo } end },
    { "Logs", c and "packs flown" or "-", "LOGS", not c, c and function() return { tostring(#hist(c, "hTime")) } end },
    { "Settings", "QuadDeck " .. VERSION, "SETTINGS" },
  }
  if setRGBLedColor and applyRGBLedColors then        -- radios with RGB LEDs only
    local on = wgt.ltCfg and wgt.ltCfg.on
    table.insert(list, #list, { "TXled", "gimbal ring lights", "LIGHTS", nil, function() return { on and "On" or "Off" } end })
  end
  if c and #X.users(st.fc.boxIds) > 0 then          -- only when the FC can switch a pad (a USER mode exists)
    local r = X.mapped(st.fc.ranges, X.users(st.fc.boxIds)[1].id)
    table.insert(list, 2, { "PIT Mode", (r and ("video off on " .. auxName(r.aux)) or "video power: not on a switch") ..
      (c.pitOk == 1 and "" or c.pitOk == 0 and " - pad not switched" or " - not tested"), "PIT" })
  end
  local cols = #list > 4 and 3 or 2
  local ch = floor((H - 46 - 6 - 6 - 6) / 2)
  for k, t in ipairs(list) do                    -- no holes: the last row's tiles share its width
    local r, i = floor((k - 1) / cols), (k - 1) % cols
    local n = min(cols, #list - r * cols)
    local cw = floor((W - 8 - (n - 1) * 6) / n)
    local x, y = 4 + i * (cw + 6), 6 + r * (ch + 6)
    tile(x, y, cw, ch, t[1], t[2], function() wgt.goSub("CRAFT", t[3]) end, t[4], t[5])
    if k == 1 and tips > 0 then box(x + cw - 44, y + 14, 7, 7, C.accent, 3) end
  end
end

-- the craft's log is read a few lines per refresh (CPU limit); the page waits for it
local function logReady(wgt, uid)
  if not wgt.logs.seed and wgt.logs.ready(uid) then return true end
  wgt.logWait = true
  return false
end

local function craftPacks(wgt, W, H)
  local c = wgt.st.craft
  backRow(wgt, "CRAFT", "Craft", "Packs")
  if not logReady(wgt, c.uid) then text(8, 50, W - 16, "Reading the log...", F_B, C.muted) return end
  local list = wgt.logs.packs(c.uid) or {}
  local function pct(v, up) return v and string.format("%+d%%", floor(v * 100 + (v > 0 and 0.5 or -0.5))) or "-" end
  text(10, 44, 60, "Pack", F_S, C.muted); text(80, 44, 70, "Flights", F_S, C.muted); text(160, 44, 90, "Last", F_S, C.muted)
  text(260, 44, 100, "Voltage sag", F_S, C.muted); text(360, 44, 110, "Capacity", F_S, C.muted)
  local y, rows = 62, floor((H - 46 - 62 - 40) / 36)
  for k, p in ipairs(list) do
    if k > rows then break end
    box(4, y, W - 8, 34, C.surface, 4)
    text(10, y + 7, 66, p.n and ("#" .. p.n) or "no number", F_B, p.n and C.text or C.muted)
    text(80, y + 7, 70, tostring(p.cycles), F_B, C.text)
    text(160, y + 9, 96, p.lastDate or "-", F_S, C.muted)
    if p.n then
      local sw, cw2 = p.sagTrend and p.sagTrend > 0.25, p.capTrend and p.capTrend < -0.15
      text(260, y + 7, 96, pct(p.sagTrend), F_B, sw and C.warn or C.text)
      text(360, y + 7, 110, pct(p.capTrend), F_B, cw2 and C.warn or C.text)
    end
    y = y + 36
  end
  text(8, H - 46 - 38, W - 16, #list == 0 and "No packs logged yet." or
    "Sag, Capacity: % change in the last flights (from 6 flights). Number a pack on the summary after landing.", F_S, C.muted)
end

local function craftLogs(wgt, W, H)
  local c, L = wgt.st.craft, wgt.logs
  backRow(wgt, "CRAFT", "Craft", "Logs")
  if not logReady(wgt, c.uid) then text(8, 50, W - 16, "Reading the log...", F_B, C.muted) return end
  local d = getDateTime and getDateTime()
  local today = d and string.format("%04d-%02d-%02d", d.year, d.mon, d.day) or ""
  local label = setmetatable({}, { __index = function(t, day)     -- only the days on screen are worked out
    local g = L.day(c.uid, day, today)
    local s = g and (g.label .. " - " .. g.count .. (g.count == 1 and " pack " or " packs ") .. fmtTime(g.total_s)) or day
    t[day] = s
    return s
  end })
  local RH, bottom = 34, H - 46 - 42
  local n = floor((bottom - 62) / (RH + 2))
  local top = max(1, wgt.logTop or 1)
  local rows = L.page(c.uid, top, n) or {}
  if #rows == 0 and top == 1 then text(8, 50, W - 16, "No flights logged yet. Each pack (10 s+ armed) adds a line here.", F_B, C.muted) return end
  -- column heads once, then rows a finger can hit (34 px)
  for _, hd in ipairs({ { 10, "Time" }, { 76, "Flown" }, { 150, "Pack" }, { 200, "Min V" }, { 296, "Min LQ" } }) do
    text(hd[1], 44, 90, hd[2], F_S, C.muted)
  end
  local y, day = 62, nil
  local first = #K.hits + 1
  for _, r in ipairs(rows) do
    if y + RH > bottom then break end
    if r.date ~= day then
      if y + 20 + RH > bottom then break end    -- a day label never sits alone at the bottom
      day = r.date
      text(8, y + 1, W - 16, label[day] or day, F_S, C.muted)
      y = y + 20
    end
    box(4, y, W - 8, RH, C.surface, 4)
    local ty = y + floor((RH - 22) / 2)
    text(10, ty, 60, r.time, F_B, C.text)
    text(76, ty, 70, fmtTime(r.armed), F_B, C.text)
    text(150, ty, 50, r.pack and ("#" .. r.pack) or "", F_B, C.muted)
    text(200, ty, 90, r.minV and string.format("%.2f V", r.minV) or "-", F_B, C.text)
    text(296, ty, 90, r.minLQ and (r.minLQ .. " %") or "-", F_B, C.text)
    if r.worst >= 2 then icon(W - 60, ty + 2, r.worst >= 3 and "tri_r" or "tri_o") end
    if r.tl then text(W - 26, ty, 16, ">", F_B, C.muted) end
    hit(4, y, W - 8, RH, function() wgt.logRow = r; wgt.dirty = true end)
    y = y + RH + 2
  end
  -- wheel past the first / last row, or a finger slide, moves the list (rows, not pages)
  K.scroll = { first = first, last = #K.hits, fn = function(dd)
    local nt = max(1, top + dd)
    if nt == top or (dd > 0 and #rows < n) then return false end
    wgt.logTop = nt; wgt.dirty = true; return true
  end }
  local by = H - 46 - 38
  button(4, by, 110, 36, "Newer", function() wgt.logTop = max(1, top - n); wgt.dirty = true end, C.surface,
    top > 1 and C.text or C.muted, F_S)
  button(W - 114, by, 110, 36, "Older", function() if #rows == n then wgt.logTop = top + n; wgt.dirty = true end end, C.surface,
    #rows == n and C.text or C.muted, F_S)
end

-- one flight from the log: the pack summary screen fed from its line and timeline
local function logSummary(wgt, r)
  if wgt.logLineOf ~= r then wgt.logLineOf, wgt.logLine = r, nil end
  local line = wgt.logLine or {}                 -- read in the next tick (one file, up to 300 points)
  local health = {}
  if r.worst >= 2 then health[1] = { r.worst, r.worst >= 3 and "A critical warning fired on this flight" or "A warning fired on this flight" } end
  return { time = r.armed, mah = r.mah, vLoadMin = r.minV, health = health, line = line, capEst = r.capEst, punch = 0,
    above80 = 0, log = r }
end

-- Digital PIT Mode: put the video-power USER mode on a switch (checked FC write), then test it with the goggles
local function pitWrite(wgt, u, aux)
  local st, Pm = wgt.st, wgt.pit
  local uid = st.craft and st.craft.uid or "unknown"
  if wgt.tune.trial then Pm.phase, Pm.ok, Pm.msg = "result", false, "Keep or revert the values you are trying in TUNE first"; wgt.dirty = true return end
  Pm.phase, Pm.msg = "busy", "Reading the modes"
  wgt.msp.request(34, nil, function(raw)
    local function fail(m) Pm.phase, Pm.ok, Pm.msg = "result", false, m; wgt.dirty = true end
    if not raw then return fail("No reply from the FC. Check the battery is plugged in") end
    if #raw ~= 80 then return fail("Unknown mode layout on this FC: read-only") end   -- 20 slots x 4 bytes
    local slot = X.freeSlot(raw, wgt.st.raw and wgt.st.raw[238])
    if not slot then return fail("All 20 mode slots are in use: free one in Betaflight") end
    local d = getDateTime and getDateTime()
    local pl = X.payload(slot, u.id, aux, 1700, 2100)
    if not store.save(uid .. "-bak-34", { hex = T.hex(raw), slot = slot, put = T.hex({ pl[2], pl[3], pl[4], pl[5] }),
      at = d and string.format("%02d.%02d %02d:%02d", d.day, d.mon, d.hour, d.min) or "" }) then   -- backup first, or nothing
      return fail("Backup could not be saved (SD card full?) - nothing written")
    end
    wgt.writer.run(34, 35, pl, function(ok, msg, back, kind)
      Pm.phase, Pm.ok, Pm.msg = "result", ok, ok and ("Saved and checked: " .. u.name .. " on " .. auxName(aux)) or msg
      if back then st.fc.ranges = P.modeRanges(back) or st.fc.ranges; if ok then st.snap(34, back) end end   -- (no "changed in Betaflight" next connect)
      wgt.dirty = true
    end, function(n) Pm.msg = n; wgt.dirty = true end, nil, X.check(slot, u.id, aux, 1700, 2100))
  end)
end
local function craftPit(wgt, W, H)
  local st, c = wgt.st, wgt.st.craft
  local Pm = wgt.pit
  backRow(wgt, "CRAFT", "Craft", "Digital PIT Mode")
  local users = X.users(st.fc.boxIds, st.fc.boxNames)
  local u = users[min(Pm.pick or 1, #users)]
  if not u then text(8, 50, W - 16, "This FC has no switchable pad (no USER mode): nothing to set up.", F_B, C.muted) return end
  local r = X.mapped(st.fc.ranges, u.id)
  -- which USER mode (most boards have one): the picked one in accent, as every other choice
  for k, uu in ipairs(#users > 1 and users or {}) do
    local on = k == (Pm.pick or 1)
    button(4 + (k - 1) * 116, 42, 112, 30, uu.name, function() Pm.pick = k; wgt.dirty = true end,
      on and C.accent or C.surface, on and C.dark or C.text, F_S)
  end
  local ty = #users > 1 and 78 or 42
  box(4, ty, W - 8, H - 46 - ty - 48, C.surface, 8)
  text(12, ty + 6, W - 24, u.name .. (u.name ~= u.user and (" (" .. u.user .. ")") or "") ..
    (r and (" - on " .. auxName(r.aux) .. " " .. r.lo .. "-" .. r.hi) or " - not on a switch"), F_B, C.text)
  local info
  if not r then
    info = "Move the switch you want for video power. It goes on 1700-2100 (switch up = this mode on). Arming never changes it."
  elseif c.pitOk == 1 then info = "Tested: the video goes off with " .. auxName(r.aux) .. ". FLY shows PIT ON while it is off."
  elseif c.pitOk == 0 then info = "Tested: this pad does not switch the video. Nothing is shown on FLY."
  else info = "Test it once: goggles on, quad powered, then flip " .. auxName(r.aux) .. "." end
  text(12, ty + 32, W - 24, info, F_S, C.muted)
  -- the three steps as a picture (drawn once per build): done ones ticked, the next one in accent
  local cy = H - 46 - 48 - 74
  if cy >= ty + (r and 70 or 96) then
    local now = not r and 1 or c.pitOk ~= 1 and 2 or 4
    local cw3 = floor((W - 24) / 3)
    box(12 + floor(cw3 / 2), cy + 13, cw3 * 2, 2, C.rule)
    for k, s2 in ipairs({ { "Pick a switch", "free AUX, 1700-2100" }, { "Video off", "flip it: goggles go dark" },
      { "Video back", "flip back: picture returns" } }) do
      local x = 12 + (k - 1) * cw3
      local done, nxt = k < now, k == now
      box(x + floor(cw3 / 2) - 14, cy, 28, 28, nxt and C.accent or C.rule, 14)
      if done then icon(x + floor(cw3 / 2) - 7, cy + 7, "check_w")
      else text(x, cy + 5, cw3, tostring(k), F_B + BOLD, nxt and C.dark or C.text, CENTER) end
      text(x, cy + 32, cw3, s2[1], F_B + BOLD, C.text, CENTER)
      text(x, cy + 50, cw3, s2[2], F_S, C.muted, CENTER)
    end
  end
  if not r then
    local arm = rangeOf(st, "ARM")
    text(12, ty + 70, W - 24, function()
      local best
      for ch = 5, 16 do if moved(ch) and not (arm and ch - 5 == arm.aux) then best = ch end end
      Pm.cand = best and best - 5 or nil
      return best and ("You moved " .. auxName(best - 5)) or "Waiting for a switch to move..."
    end, F_B, C.text)
  end
  local by, bw = H - 46 - 42, floor((W - 8 - 6) / 2)
  if not r then
    button(4, by, W - 8, 38, function() return Pm.cand and ("Use " .. auxName(Pm.cand)) or "Move a switch first" end, function()
      if Pm.cand and not st.armed and st.link == "up" then Pm.aux, Pm.phase = Pm.cand, "confirm"; wgt.dirty = true end
    end, C.accent, C.dark)
  else
    button(4, by, bw, 38, "Test with goggles", function() if st.link == "up" then Pm.phase = "test"; wgt.dirty = true end end, C.rule)
    button(10 + bw, by, bw, 38, "Undo", function()
      local b = store.load((c.uid or "unknown") .. "-bak-34")
      if b and b.hex and not st.armed and st.link == "up" then Pm.phase = "undo"; wgt.dirty = true end
    end, C.rule, (store.load((c.uid or "unknown") .. "-bak-34") and C.text or C.muted))
  end
end
local function pitOverlay(wgt, W, H)
  local Pm, st, c = wgt.pit, wgt.st, wgt.st.craft
  if not Pm.phase then return end
  local users = X.users(st.fc.boxIds, st.fc.boxNames)
  local u = users[min(Pm.pick or 1, #users)]
  cover(W, H, 0)
  box(24, 40, W - 48, H - 88, C.surface, 10)
  local bx, by, bw = 40, H - 96, floor((W - 96) / 2)
  local function close() Pm.phase = nil; wgt.dirty = true end
  if Pm.phase == "confirm" then
    text(40, 44, W - 80, "Step 1 of 3: the switch", F_S, C.muted)
    text(40, 60, W - 80, "Put " .. u.name .. " on " .. auxName(Pm.aux) .. " (1700-2100)?", F_T, C.text)
    text(40, 100, W - 80, "Disarmed is checked first. The modes are backed up, saved, and read back. Undo puts them back.", F_S, C.muted)
    button(bx, by, bw, 44, "Cancel", close, C.rule)
    button(bx + bw + 16, by, bw, 44, "Write", function() pitWrite(wgt, u, Pm.aux); wgt.dirty = true end, C.accent, C.dark)
  elseif Pm.phase == "undo" then
    text(40, 52, W - 80, "Put the modes back as they were before?", F_T, C.text)
    text(40, 100, W - 80, "Only the slot QuadDeck used is written. Checked like every write.", F_S, C.muted)
    button(bx, by, bw, 44, "Cancel", close, C.rule)
    button(bx + bw + 16, by, bw, 44, "Undo", function()
      local b = store.load((c.uid or "unknown") .. "-bak-34")
      local raw = b and T.unhex(b.hex)
      local p = raw and b.slot and X.undo(raw, tonumber(b.slot))
      if not p then Pm.phase, Pm.ok, Pm.msg = "result", false, "No backup to put back"; wgt.dirty = true return end
      if wgt.tune.trial then Pm.phase, Pm.ok, Pm.msg = "result", false, "Keep or revert the values you are trying in TUNE first"; wgt.dirty = true return end
      Pm.phase, Pm.msg = "busy", "Checking disarmed"
      local o = p[1] * 4
      -- the slot must still hold what QuadDeck put there (an older backup: the PIT mode), else Betaflight changed it since
      local put = b.put and T.unhex(b.put)
      local function held(now)
        for k = 1, 4 do if not now[o + k] or (put and now[o + k] ~= put[k]) then return false end end
        return put ~= nil or (u and now[o + 1] == u.id)
      end
      wgt.writer.run(34, 35, p, function(ok, msg, back)
        Pm.phase, Pm.ok, Pm.msg = "result", ok, ok and "Put back and checked"
          or string.find(msg, "Changed on the FC", 1, true) and "Changed in Betaflight since - undo it there" or msg
        if back then st.fc.ranges = P.modeRanges(back) or st.fc.ranges; if ok then st.snap(34, back) end end
        if ok then c.pitOk = nil; store.save(c.uid, c) end
        wgt.dirty = true
      end, function(n) Pm.msg = n; wgt.dirty = true end, nil, function(bk)
        for k = 1, 4 do if not bk or bk[o + k] ~= raw[o + k] then return false, o + k end end
        return true
      end, nil, held)
      wgt.dirty = true
    end, C.accent, C.dark)
  elseif Pm.phase == "test" then
    local r = X.mapped(st.fc.ranges, u.id)
    text(40, 44, W - 80, "Step 2 of 3: video off", F_S, C.muted)
    text(40, 60, W - 80, "Goggles on. Flip " .. (r and auxName(r.aux) or "the switch") .. " now.", F_T, C.text)
    text(40, 100, W - 80, "Did the video go off?", F_B, C.text)
    button(bx, by, bw, 44, "No change", function()
      c.pitOk = 0; store.save(c.uid, c)
      Pm.phase, Pm.ok, Pm.msg = "result", false, "This pad does not switch the video. Check the USER mode in Betaflight."; wgt.dirty = true
    end, C.rule)
    button(bx + bw + 16, by, bw, 44, "Yes, it went off", function() Pm.phase = "back"; wgt.dirty = true end, C.accent, C.dark)
  elseif Pm.phase == "back" then
    local r = X.mapped(st.fc.ranges, u.id)
    text(40, 44, W - 80, "Step 3 of 3: video back", F_S, C.muted)
    text(40, 60, W - 80, "Flip " .. (r and auxName(r.aux) or "the switch") .. " back.", F_T, C.text)
    text(40, 100, W - 80, "Is the video on again?", F_B, C.text)
    button(bx, by, bw, 44, "Still off", function()
      c.pitOk = 0; store.save(c.uid, c)
      Pm.phase, Pm.ok, Pm.msg = "result", false, "Video stays off: power-cycle the quad and check the pad in Betaflight."; wgt.dirty = true
    end, C.rule)
    button(bx + bw + 16, by, bw, 44, "Yes, it's back", function()
      c.pitOk = 1; store.save(c.uid, c)
      Pm.phase, Pm.ok, Pm.msg = "result", true, "Done. FLY shows PIT ON while the video is off."; wgt.dirty = true
    end, C.accent, C.dark)
  elseif Pm.phase == "busy" then
    text(40, 100, W - 80, function() return (Pm.msg or "") .. "..." end, F_T, C.text, CENTER)
  elseif Pm.phase == "result" then
    text(40, 70, W - 80, Pm.msg or "", F_T, Pm.ok and C.text or C.errText)
    local nxt = Pm.ok and Pm.aux and string.find(Pm.msg or "", "Saved", 1, true)
    button(bx, by, W - 80, 44, nxt and "Next: test with goggles" or "OK", function()
      if nxt then Pm.aux = nil; Pm.phase = "test"; wgt.dirty = true else close() end
    end, C.accent, C.dark)
  end
end

-- CRAFT > Settings: Screen, Alerts, About as tiles, and under them what is connected now (read only)
local SET_LIST = {
  screen = { "Screen", { { "TabName", "Craft name as 1st tab", "else the tab says FLY" },
    { "SagComp", "Rest voltage on FLY", "estimated, while armed" },
    { "ArmedPic", "Armed picture", "your own picture" },
    { "TabLock", "Lock tabs while armed", "PAGE still changes pages" },
    { "Nav", "Nav screen for this quad", "tap the first tab again to open it" } } },
  alerts = { "Alerts", { { "Summary", "Pack summary", "opens after landing" },
    { "TimerTip", "Timer suggestion", "from your flight times" },
    { "HeatChip", "Heat warning", "FC or VTX running hot" } } },
}
local function setOn(wgt, key)
  if key == "Nav" then local c = wgt.st.craft; return c ~= nil and c.nav == "1" end   -- per quad, off by default
  local v = opt(wgt, key)
  if v == nil then v = 0 end
  return v == 1
end
-- versions: name, value, tested (true, false = newer than tested, "old" = older, nil = nothing to compare)
local function etxTested(ver)
  local a, b = string.match(ver, "^(%d+)%.(%d+)")
  local ta, tb = string.match(TESTED.etx, "^(%d+)%.(%d+)")
  if not a then return nil end
  local d = (tonumber(a) * 100 + tonumber(b)) - (tonumber(ta) * 100 + tonumber(tb))
  if d == 0 then return true end
  return d < 0 and "old"
end
local function setVersions(wgt)
  local st, e = wgt.st, wgt.elrs
  local ver = getVersion and getVersion() or "?"
  local api = st.fc.api and st.fc.api.v
  return {
    { "EdgeTX", ver, etxTested(ver) },
    { "ELRS", e and e.ver and ((e.dev and (e.dev .. " ") or "") .. e.ver) or "- (open LINK)", e and e.ver and (tonumber(string.match(e.ver, "^%d+")) or 99) <= TESTED.elrs or nil },
    { st.fc.variant or "Betaflight", api and (st.fc.version or "?") or "-", api and api <= TESTED.api or nil },
  }, api
end

local function craftSettings(wgt, W, H)
  local st = wgt.st
  local view = wgt.setView
  local function sub(title)
    button(4, 4, 84, 36, "< Settings", function() wgt.setView = nil; wgt.dirty = true end, C.surface, C.text, F_S)
    text(100, 12, 300, title, F_B + BOLD, C.text)
  end
  if SET_LIST[view] then                                 -- one switch per full-width row, its meaning under it
    local L = SET_LIST[view]
    sub(L[1])
    for k, it in ipairs(L[2]) do
      local rh = #L[2] > 5 and 38 or #L[2] > 4 and 45 or 56
      local y = 46 + (k - 1) * rh
      local on = setOn(wgt, it[1])
      button(4, y, W - 8, rh - 6, "", function()
        if it[1] == "Nav" then
          local c = st.craft
          if c and c.uid then c.nav = c.nav ~= "1" and "1" or nil; store.save(c.uid, c); wgt.navOn = nil end
          wgt.dirty = true; return
        end
        wgt.set = wgt.set or {}
        wgt.set[it[1]] = setOn(wgt, it[1]) and 0 or 1
        store.save("settings", wgt.set); wgt.dirty = true
      end, C.surface)
      K.hits[#K.hits][7] = it[2]
      local sy = floor((rh - 6) / 2) - 9                -- the switch, centred in the row
      if rh < 45 then                                   -- six rows: the meaning beside the name
        text(14, y + 6, 200, it[2], F_B, C.text)
        text(220, y + 9, W - 336, it[3], F_S, C.muted)
      else
        text(14, y + 5, W - 120, it[2], F_B, C.text)
        text(14, y + 27, W - 120, it[3], F_S, C.muted)
      end
      text(W - 104, y + sy, 40, on and "On" or "Off", F_S, on and C.text or C.muted)
      switchPill(W - 58, y + sy, on)
    end
    return
  end
  local rows, api = setVersions(wgt)
  if view == "about" then
    sub("About")
    table.insert(rows, 1, { "QuadDeck", VERSION })
    if api then
      rows[#rows + 1] = { "Board", st.fc.board or "-" }
      rows[#rows + 1] = { "MSP API", st.fc.api.major .. "." .. st.fc.api.minor }
    end
    box(4, 46, W - 8, H - 46 - 50, C.surface, 8)
    local y = 54
    for _, r in ipairs(rows) do
      text(14, y, 110, r[1], F_S, C.muted)
      text(130, y - 2, W - 150, r[2] .. (r[3] == false and "  newer than tested" or r[3] == "old" and "  older than tested" or ""), F_B, (r[3] == false or r[3] == "old") and C.warn or C.text)
      y = y + 24
    end
    local mem = collectgarbage and floor(collectgarbage("count")) or 0
    text(14, y + 6, W - 28, "Memory " .. mem .. " KB, " .. (wgt.errN or 0) .. " errors logged", F_S, C.muted)
    if wgt.lastErr then text(14, y + 24, W - 28, wgt.lastErr, F_S, C.muted) end
    return
  end
  backRow(wgt, "CRAFT", "Craft", "Settings")
  local tw = floor((W - 8 - 12) / 3)
  local function n(view2)
    local on = 0
    for _, it in ipairs(SET_LIST[view2][2]) do if setOn(wgt, it[1]) then on = on + 1 end end
    return on .. " on, " .. (#SET_LIST[view2][2] - on) .. " off"
  end
  local T3 = { { "Screen", n("screen"), "screen" }, { "Alerts", n("alerts"), "alerts" }, { "About", "QuadDeck " .. VERSION, "about" } }
  for k, t in ipairs(T3) do
    tile(4 + (k - 1) * (tw + 6), 46, tw, 80, t[1], t[2], function() wgt.setView = t[3]; wgt.dirty = true end)
    K.hits[#K.hits][7] = t[1]
  end
  -- what is connected now: information only, the wheel skips it
  local y0, c = 132, st.craft
  box(4, y0, W - 8, H - 46 - 4 - y0, C.surface, 8)
  text(14, y0 + 6, 200, "Connected now", F_S, C.muted)
  local fc = rows[3]                               -- every value on one line: a long one is cut (About shows it whole)
  text(14, y0 + 24, W - 28, U.fit(api and (c and c.name or "Quad") or "No quad connected", W - 28, F_B + BOLD), F_B + BOLD, C.text)
  local hw = floor((W - 28) / 2)
  local cells = { { fc[1], fc[2] }, { "MSP API", api and (st.fc.api.major .. "." .. st.fc.api.minor) or "-" },
    { "Board", api and (st.fc.board or "-") or "-" }, { "EdgeTX", rows[1][2] }, { "ELRS", rows[2][2] } }
  for k, cl in ipairs(cells) do
    local x, y = 14 + ((k - 1) % 2) * hw, y0 + 50 + floor((k - 1) / 2) * 22
    text(x, y, 76, U.fit(cl[1], 74, F_S), F_S, C.muted)
    text(x + 78, y, hw - 84, U.fit(cl[2], hw - 86, F_S), F_S, C.text)
  end
  local newer, older = {}, {}
  for _, r in ipairs(rows) do if r[3] == false then newer[#newer + 1] = r[1] elseif r[3] == "old" then older[#older + 1] = r[1] end end
  local note = #newer > 0 and (table.concat(newer, ", ") .. " newer than tested") or #older > 0 and (table.concat(older, ", ") .. " older than tested") or nil
  text(14, y0 + 116, W - 28, note or "All versions tested with QuadDeck", F_S, note and C.warn or C.muted)
end

-- CRAFT > TXled: what the rings show on the ground and in flight (one choice each), then Looks and Settings pages.
-- What is edited shows on the real LEDs at once (disarmed). The layers' order is fixed in lights.lua.
local LT_EFFECTS = { { "solid", "Solid" }, { "breathe", "Breathe" }, { "stick", "Stick" }, { "gradient", "Gradient" },
  { "rainbow", "Rainbow" }, { "police", "Police" }, { "off", "Off" } }    -- the last two: switch looks only
local function ltImg(n) return "/WIDGETS/QuadDeck/img/lt/" .. n .. ".png" end
local SHOWS = { { "Christmas", "xmas", "red and green" }, { "Hanukkah", "hanukkah", "blue, white, candles" },
  { "Birthday", "birthday", "rainbow confetti" }, { "Halloween", "halloween", "fire and lightning" } }
-- the choices: name, value, what it does (short: it sits beside the picture), picture
local GROUND = { { "Disarmed look", "look", "your look", "look_d" }, { "Flight status", "status", "pack, link, GPS", "status" },
  { "Police", "police", "light bars", "police" }, { "Rainbow", "rainbow", "turning colours", "rainbow" },
  { "Shows", "shows", "4 holiday shows", "xmas" } }
local AIR = { { "Armed look", "look", "your look", "look_a" }, { "Throttle heat", "heat", "left ring, throttle", "heat" },
  { "F1 RPM", "rpm", "shift lights", "rpm" }, { "Flight status", "status", "pack and link", "status" },
  { "Police", "police", "light bars", "police" }, { "Rainbow", "rainbow", "turning colours", "rainbow" },
  { "Shows", "shows", "4 holiday shows", "xmas" } }
local function chOf(list, v)
  for _, o in ipairs(list) do if o[2] == v then return o end end
  for _, o in ipairs(SHOWS) do if o[2] == v then return { o[1], v, o[3], v } end end
  return list[1]
end
local LT_COLOURS = { { 255, 255, 255 }, { 255, 0, 0 }, { 255, 90, 0 }, { 255, 200, 0 }, { 0, 220, 60 }, { 0, 200, 200 },
  { 0, 60, 255 }, { 160, 0, 255 } }
local function effName(e) for _, x in ipairs(LT_EFFECTS) do if x[1] == e then return x[2] end end return e end
local function swatch(x, y, w, h, col) box(x, y, w, h, lcd.RGB(col[1], col[2], col[3]), 4) end
local function lookLine(l) return effName(l.effect) .. " - " .. floor(l.bright * 100 + 0.5) .. "%" end

local function lightsEdit(wgt, W, H)
  local e, Lt = wgt.ltEdit, wgt.lt
  local l = e.look
  local function upd() Lt.preview(l); wgt.dirty = true end
  local function close(save)
    if save then
      local cfg = wgt.ltCfg
      if e.key == "disarmed" or e.key == "armed" then cfg[e.key] = l
      elseif e.key == "new" then cfg.switches[#cfg.switches + 1] = { sw = e.sw, look = l }
      else cfg.switches[e.key].look = l end
      lightsSave(wgt, cfg)
    end
    wgt.ltEdit = nil; Lt.preview(nil); wgt.dirty = true
  end
  button(4, 4, 80, 36, "< TXled", function() close(false) end, C.surface, C.text, F_S)
  text(90, 12, 220, e.title, F_B + BOLD, C.text)
  button(W - 100, 4, 96, 36, "Done", function() close(true) end, C.accent, C.dark)
  if type(e.key) == "number" then
    local sure = e.sure                                       -- removing can't be undone: it takes a second tap
    button(W - 204, 4, 96, 36, sure and "Tap again" or "Remove", function()
      if e.sure then
        table.remove(wgt.ltCfg.switches, e.key); lightsSave(wgt, wgt.ltCfg); close(false)
      else e.sure = true; wgt.dirty = true end
    end, sure and C.err or C.surface, sure and C.text or C.errText, F_S)
  end
  local eff = {}                                  -- police and rainbow are choices of their own for Disarmed / Armed
  for _, f in ipairs(LT_EFFECTS) do if type(e.key) ~= "string" or e.key == "new" or (f[1] ~= "police" and f[1] ~= "rainbow") then eff[#eff + 1] = f end end
  local bw = floor((W - 8 - 4 * (#eff - 1)) / #eff)
  for k, f in ipairs(eff) do
    local x = 4 + (k - 1) * (bw + 4)
    button(x, 46, bw, 34, f[2], function() l.effect = f[1]; upd() end,
      l.effect == f[1] and C.accent or C.surface, l.effect == f[1] and C.dark or C.text, F_S)
  end
  local function row(y, label, key, none)
    text(8, y + 10, 70, label, F_S, C.muted)
    local cols = LT_COLOURS
    if none then cols = { { 0, 0, 0 } }; for _, c in ipairs(LT_COLOURS) do cols[#cols + 1] = c end end
    local sw = floor((W - 90 - (#cols - 1) * 6) / #cols)
    for k, col in ipairs(cols) do
      local x = 84 + (k - 1) * (sw + 6)
      local cur = l[key]
      if cur[1] == col[1] and cur[2] == col[2] and cur[3] == col[3] then box(x - 3, y - 3, sw + 6, 40, C.accent, 6) end
      if none and k == 1 then text(x, y + 9, sw, "None", F_S, C.text, CENTER); box(x, y + 33, sw, 1, C.muted, 0)
      else swatch(x, y, sw, 34, col) end
      hit(x, y, sw, 34, function() l[key] = { col[1], col[2], col[3] }; upd() end)
    end
  end
  local y = 92
  if l.effect ~= "rainbow" and l.effect ~= "police" and l.effect ~= "off" then row(y, "Colour", "color"); y = y + 46 end
  if l.effect == "gradient" then row(y, "2nd colour", "color2"); y = y + 46 end
  if l.effect == "stick" then row(y, "Background", "color2", true); y = y + 46 end
  if l.effect ~= "off" then
    text(8, y + 10, 70, "Bright", F_S, C.muted)
    button(84, y, 70, 34, "-", function() l.bright = max(0.05, l.bright - 0.05); upd() end)
    text(160, y + 7, 80, floor(l.bright * 100 + 0.5) .. "%", F_B + BOLD, C.text, CENTER)
    button(246, y, 70, 34, "+", function() l.bright = min(1, l.bright + 0.05); upd() end)
    text(326, y + 10, W - 330, "max " .. floor(wgt.ltCfg.maxBright * 100 + 0.5) .. "%", F_S, C.muted)
    y = y + 46
  end
  local note = not wgt.ltCfg.on and "TXled is off: turn it on to see this."
    or l.effect == "stick" and (l.color2[1] + l.color2[2] + l.color2[3] > 0 and "Each ring in the background colour; the colour above where the stick points."
      or "Each ring brightens where its stick points. Pick a background for two colours.") or nil
  if note then text(8, min(y, H - 46 - 24), W - 16, note, F_S, C.muted) end
end

craftLights = function(wgt, W, H)
  local Lt = lightsGet(wgt)
  if wgt.ltEdit then return lightsEdit(wgt, W, H) end
  local cfg, st = wgt.ltCfg, wgt.st
  if wgt.ltAsk then                                      -- turning on takes the LEDs from the model: one confirm
    text(20, 20, W - 40, "Turn TXled on?", F_T, C.text)
    text(20, 64, W - 40, "QuadDeck takes over the gimbal rings, and the 6POS buttons not set as switches (switches keep their colours; "
      .. "the free ones stay off with plain looks). "
      .. "This model's RGB LED special function is paused; turning TXled off puts it back, even after a restart.", F_B, C.muted)
    button(20, H - 46 - 56, 140, 44, "Cancel", function() wgt.ltAsk = nil; wgt.dirty = true end, C.rule)
    button(W - 180, H - 46 - 56, 160, 44, "Turn on", function()
      wgt.ltAsk = nil
      if lightsOwn(wgt, true) then wgt.ltCfg.on = true; lightsSave(wgt, wgt.ltCfg) end
      wgt.dirty = true
    end, C.accent, C.dark)
    return
  end
  -- a pick or a tap sets the looks in use when it happens: a quad that connects while a picker is open loads its
  -- own looks into wgt.ltCfg, and the table this page was drawn with would save the old looks over them
  local function set(k, v) local c2 = wgt.ltCfg; c2[k] = v; lightsSave(wgt, c2); wgt.dirty = true end
  local function sub(title)                              -- a TXled page: "< TXled" and its name
    button(4, 4, 84, 36, "< TXled", function() wgt.ltView = nil; wgt.dirty = true end, C.surface, C.text, F_S)
    text(100, 12, 300, title, F_B + BOLD, C.text)
  end
  local function open(key, title, look)
    if st.armed then return end
    local c = {}
    for k, v in pairs(look) do c[k] = type(v) == "table" and { v[1], v[2], v[3] } or v end
    wgt.ltEdit = { key = key, title = title, look = c, sw = wgt.ltNewSw }
    Lt.preview(c); wgt.dirty = true
  end
  local function pick(title, list, cur, set, note)
    local l = {}
    for _, o in ipairs(list) do l[#l + 1] = { o[1], o[2], o[3], nil, o[4] and ltImg(o[4]) } end
    wgt.pick = { title = title, list = l, cur = cur, cols = 2, set = set, note = note }
    wgt.dirty = true
  end

  if wgt.ltView == "looks" then                          -- Looks: Disarmed, Armed, and a look per switch
    sub("Looks")
    local rows = { { "Disarmed", cfg.disarmed, "disarmed" }, { "Armed", cfg.armed, "armed" } }
    for k, r in ipairs(rows) do
      local y = 48 + (k - 1) * 50
      button(4, y, W - 8, 44, "", function() open(r[3], r[1] .. " look", r[2]) end, C.surface)
      K.hits[#K.hits][7] = r[1] .. " look"
      text(14, y + 12, 110, r[1], F_B + BOLD, C.text)
      if r[2].effect ~= "off" then swatch(130, y + 10, 24, 24, r[2].color) end
      text(164, y + 12, W - 200, lookLine(r[2]), F_B, C.muted)
      icon(W - 28, y + 15, "chev_w")
    end
    local y = 152
    box(4, y, W - 8, 44, C.surface, 8)
    text(14, y + 12, 110, "Switches", F_B + BOLD, C.text)
    local x = 130
    for k, e in ipairs(cfg.switches) do
      if x + 96 > W - 110 then break end
      button(x, y + 4, 92, 36, swLabel(e.sw), function() open(k, swLabel(e.sw) .. " look", e.look) end, C.rule, C.text, F_S)
      x = x + 98
    end
    if wgt.ltPick then
      text(x, y + 12, W - x - 10, "Flip the switch...", F_B, C.accent)
    elseif #cfg.switches < 8 then
      button(W - 106, y + 4, 96, 36, "+ Switch", function()
        if st.armed then return end
        wgt.ltPick = { at = getTime() }; wgt.dirty = true
      end, C.rule, C.text, F_S)
    end
    text(8, 206, W - 16, "A switch look shows while its switch is on, above what the rings show on the ground or in flight. "
      .. "It can be Police or Rainbow too.", F_S, C.muted)
    return
  end

  if wgt.ltView == "settings" then                       -- Settings: each tile opens a short list; Enter + wheel steps it
    sub("Settings")
    local BRI = { { "25%", 0.25 }, { "50%", 0.5 }, { "75%", 0.75 }, { "100%", 1 } }
    local BTN = { { "Automatic", "auto", "switches keep their colours" }, { "Radio's own", "radio", "never touched" },
      { "All six", "all", "the one on bright" } }
    local SIM = { { "Off", false, "model's own LEDs" }, { "On", true, "same looks in a sim" } }
    local FB = { { "On", true, "start, connect, pages, writes" }, { "Off", false, "failsafe still shows" } }
    local LEFT = { { "Pack", "pack", "as on the six", nil, ltImg("left_pack") }, { "Throttle heat", "heat", "in flight", nil, ltImg("left_heat") } }
    local SAG = { { "Pack's colour", "pack", "red when critical" }, { "Always red", "red", "every punch" } }
    local SIX = { { "Follow the rings", "follow", "Police, shows, status", nil, ltImg("six_follow") }, { "Battery", "pack", "quad's, else radio's", nil, ltImg("six_pack") },
      { "Radio battery", "radio", "always the radio's", nil, ltImg("six_radio") } }
    local IDLE = { { "Breathe", true, "after a minute untouched" }, { "Stay as set", false, "never dims" } }
    local SSN = { { "Off", "off", "never by date" }, { "All three", "all", "on their dates" }, { "Hanukkah", "hanukkah", "8 days, moves each year" },
      { "Christmas", "xmas", "20-26 December" }, { "Halloween", "halloween", "25-31 October" } }
    local items = { { "Brightness", BRI, "maxBright" }, { "6POS buttons used", BTN, "buttons" }, { "Event flashes", FB, "fb" },
      { "6POS buttons show", SIX, "six" }, { "On the ground, idle", IDLE, "idle" }, { "Seasons", SSN, "seasons" },
      { "In a sim", SIM, "sim" }, { "Status: left ring", LEFT, "stLeft" }, { "Status: sag", SAG, "sag" } }
    local iw = floor((W - 8 - 2 * 6) / 3)
    for k, it in ipairs(items) do
      local x, y = 4 + ((k - 1) % 3) * (iw + 6), 46 + floor((k - 1) / 3) * 64
      local v = cfg[it[3]]
      if it[3] == "maxBright" then v = floor(v * 4 + 0.5) / 4 end
      button(x, y, iw, 58, "", function()
        wgt.pick = { title = it[1], list = it[2], cur = cfg[it[3]], set = function(nv) set(it[3], nv) end,
          cols = it[2][1][5] and 2 or nil,                -- with pictures: two wide tiles a row
          -- EdgeTX colours a button set as a switch only if its "Allow Lua override" is on (On and Off colour)
          note = it[3] == "six" and "Follow: Police, shows and Flight status light the six (no pack: the radio's battery); with plain looks they stay off. "
            .. "A button set as a switch keeps EdgeTX's colours unless MDL > Function switches > Allow Lua override is on for it."
            or it[3] == "buttons" and "A button set as a switch keeps EdgeTX's colours unless MDL > Function switches > Allow Lua override is on for it."
            or it[3] == "seasons" and "On its days the show plays on the ground in place of your choice. A bar says so, with Keep or Turn off." or nil }
        wgt.dirty = true
      end, C.surface)
      K.hits[#K.hits][7] = it[1]
      K.hits[#K.hits][6] = function(d)                 -- Enter, then the wheel: the next / previous choice, saved at once
        local j = 1
        for k2, o in ipairs(it[2]) do if o[2] == v then j = k2 end end
        local nv = it[2][max(1, min(#it[2], j + d))][2]
        if nv ~= v then v = nv; set(it[3], nv) end
      end
      local cur = "?"
      for _, o in ipairs(it[2]) do if o[2] == v then cur = o[1] end end
      text(x + 10, y + 6, iw - 34, it[1], F_S, C.muted)
      text(x + 10, y + 27, iw - 34, cur, F_B, C.text)
      icon(x + iw - 22, y + 22, "chevd_w")
    end
    text(8, 240, W - 16, "The pack: six green when full, fewer as it drains; under load the part it loses blinks.", F_S, C.muted)
    return
  end

  backRow(wgt, "CRAFT", "Craft", "TXled")
  -- on / off: the same switch as in Settings, the state in a word too (no button that reads like a sentence)
  button(W - 104, 4, 100, 36, "", function()
    if st.armed then return end
    if wgt.ltCfg.on then set("on", false); lightsOwn(wgt, false) else wgt.ltAsk = true end
    wgt.dirty = true
  end, C.bg)
  K.hits[#K.hits][7] = "TXled on/off"
  text(W - 96, 13, 40, cfg.on and "On" or "Off", F_S, cfg.on and C.text or C.muted)
  switchPill(W - 54, 13, cfg.on)
  -- whose looks these are: every quad's (the radio's), or this quad's own (crafts/<uid>-lt.txt); the chosen one in accent
  local c = st.craft
  text(8, 54, 84, "Looks for", F_S, C.muted)
  local sw2 = floor((W - 96 - 4 - 4) / 2)
  if c and c.uid then
    local own = c.ltOwn == "1"
    for k, o in ipairs({ { "All quads", false }, { (c.name or "This quad") .. " only", true } }) do
      local on = own == o[2]
      button(96 + (k - 1) * (sw2 + 4), 44, sw2, 36, o[1], function()
        if st.armed or on then return end
        c.ltOwn = o[2] and "1" or nil; store.save(c.uid, c)
        if o[2] then lightsSave(wgt, wgt.ltCfg) end    -- starts from the looks in use now
        wgt.dirty = true
      end, on and C.accent or C.surface, on and C.dark or C.text, F_S)
    end
  else
    text(96, 52, W - 104, "All quads (a connected quad can have its own)", F_B, C.text)
  end
  -- what the rings show: one choice per state, a picture of it, the list opens with a tap or Enter
  local function choice(y, label, list, key)
    local o = chOf(list, cfg[key])
    button(4, y, W - 8, 44, "", function()
      if st.armed then return end
      local isShow = false
      for _, s2 in ipairs(SHOWS) do isShow = isShow or s2[2] == wgt.ltCfg[key] end
      pick(label .. ", the rings show", list, isShow and "shows" or wgt.ltCfg[key], function(v)
        if v == "shows" then
          pick("Shows", (function() local l = {}; for _, s2 in ipairs(SHOWS) do l[#l + 1] = { s2[1], s2[2], s2[3], s2[2] } end; return l end)(),
            wgt.ltCfg[key], function(v2) set(key, v2); if key == "air" then wgt.ltTry = getTime(); Lt.try(v2) end end)
          return
        end
        set(key, v)
        if v == "look" then                                -- your own look: its editor opens at once (also in Looks)
          local lk = key == "air" and "armed" or "disarmed"
          open(lk, (key == "air" and "Armed" or "Disarmed") .. " look", wgt.ltCfg[lk])
        elseif key == "air" then wgt.ltTry = getTime(); Lt.try(v) end   -- see it now, on the ground
      end, key == "air" and "What you pick plays here for 8 s, as in flight. Heat and F1 RPM: move the throttle." or nil)
    end, C.surface)
    K.hits[#K.hits][7] = label
    text(14, y + 12, 140, label, F_B + BOLD, C.text)
    mk("image", { x = W - 268, y = y + 10, w = 72, h = 24, file = ltImg(o[4]) })
    text(W - 188, y + 12, 150, o[1], F_B, C.text, RIGHT)
    icon(W - 28, y + 15, "chevd_w")
  end
  choice(86, "On the ground", GROUND, "ground")
  choice(134, "In flight", AIR, "air")
  local hw = floor((W - 14) / 2)
  local function page(x, label, line, view)
    button(x, 184, hw, 46, "", function() if not st.armed then wgt.ltView = view; wgt.dirty = true end end, C.surface)
    K.hits[#K.hits][7] = label
    text(x + 10, 186, hw - 36, label, F_B + BOLD, C.text)
    text(x + 10, 208, hw - 36, line, F_S, C.muted)
    icon(x + hw - 22, 200, "chev_w")
  end
  local n = #cfg.switches
  page(4, "Looks", "Disarmed, Armed" .. (n > 0 and (", " .. n .. " switch" .. (n > 1 and "es" or "")) or ""), "looks")
  page(10 + hw, "Settings", "Bright " .. floor(cfg.maxBright * 100 + 0.5) .. "%, 6POS " .. (cfg.buttons == "auto" and "auto" or cfg.buttons == "all" and "all six" or "radio"), "settings")
  -- a show plays while this page is open (about 6 s), nothing is saved; an outlined action
  button(4, 234, W - 8, 36, "", function()
    if st.armed then return end
    local l = {}
    for _, t in ipairs(Lt.themes) do l[#l + 1] = { t.label, t, "plays while this page is open", nil, ltImg(t.name) } end
    wgt.pick = { title = "Play a show", list = l, cols = 2, cur = -1, set = function(nv) wgt.ltShowUntil = true; Lt.preview(nv.disarmed) end }
    wgt.dirty = true
  end, C.rule)
  K.hits[#K.hits][7] = "Play a show"
  text(4, 242, W - 8, "Play a show", F_B, C.text, CENTER)
end

local function pageCraft(wgt, W, H)
  local sub = wgt.sub.CRAFT
  local c = wgt.st.craft
  if (sub == "PACKS" or sub == "LOGS") and not (c and c.uid) then sub = nil end
  if sub == "LOGS" and wgt.logRow then return pageSummary(wgt, W, H, logSummary(wgt, wgt.logRow)) end
  if sub == "QUAD" then return craftQuad(wgt, W, H) end
  if sub == "PACKS" then return craftPacks(wgt, W, H) end
  if sub == "LOGS" then return craftLogs(wgt, W, H) end
  if sub == "SETTINGS" then return craftSettings(wgt, W, H) end
  if sub == "PIT" then craftPit(wgt, W, H); return pitOverlay(wgt, W, H) end
  if sub == "LIGHTS" then return craftLights(wgt, W, H) end
  return craftHome(wgt, W, H)
end

-- SWITCHES > Sim: what the sim sees (channels 1-8 live) and each quad's rates to type into the sim
return { page = pageCraft, cal = calOverlay, wizard = craftWizard }
end
