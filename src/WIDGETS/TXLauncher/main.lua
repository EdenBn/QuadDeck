--[[
  TXLauncher - EdgeTX 2.11+ full-screen launcher widget for Betaflight quads (LVGL)
  © 2026 Eden Banim · edan107@gmail.com
  main.lua: widget entry, CRSF frame pump, layout and pages.
  Logic lives in msp.lua (transport), parse.lua (MSP replies), state.lua (what is connected / armed).
  Option "Demo" feeds sample data so every page can be checked in the simulator without a quad.
]]
local DIR = "/WIDGETS/TXLauncher/"
local DBG = io.open(DIR .. "debug.txt", "r")
if DBG then io.close(DBG); DBG = { n = 0, gap = 0, t0 = getTime() } end
local floor, min, max = math.floor, math.min, math.max

local P = loadScript(DIR .. "parse.lua")()
local newMsp = loadScript(DIR .. "msp.lua")()
local newState = loadScript(DIR .. "state.lua")()
local newAlerts = loadScript(DIR .. "alerts.lua")()
local T = loadScript(DIR .. "tune.lua")()
local newFlight, FL = loadScript(DIR .. "flight.lua")()
local newElrs = loadScript(DIR .. "elrs.lua")()

local options = {
  { "Demo", BOOL, 0 },     -- sample data for the simulator and screenshots; never sends anything
  { "Summary", BOOL, 1 },  -- open the pack summary 30 s after landing (off = never opens by itself)
  { "TimerTip", BOOL, 0 }, -- CRAFT suggests a timer from this craft's usual air time
  { "SagComp", BOOL, 0 },  -- FLY: small second line with the voltage at rest estimated from the sag
  { "ArmedPic", BOOL, 0 }, -- your own picture while armed (img/armed/<craft>.png or all.png)
}

---------------------------------------------------------------- colours (DESIGN.md)
local C
local function initColors()
  local c = lcd.RGB
  C = { bg = c(28, 28, 28), surface = c(46, 46, 46), rule = c(66, 66, 66), text = c(235, 235, 235),
        muted = c(168, 168, 168), dis = c(110, 110, 110), accent = c(243, 191, 45), ok = c(46, 180, 90),
        warn = c(255, 140, 26), err = c(200, 16, 46), errText = c(255, 122, 138), info = c(46, 155, 243),
        dark = c(28, 28, 28), white = c(255, 255, 255), okInk = c(13, 36, 22),
        warnDark = c(160, 78, 0), errDark = c(160, 13, 37) }
end

-- EdgeTX fonts: small 13 px, body 16, title 24, value 32, hero 48 (DESIGN.md)
local F_S, F_B, F_T, F_V = SMLSIZE, 0, MIDSIZE, DBLSIZE

---------------------------------------------------------------- crafts on the SD card
-- one small "key=value" file per craft; "last" = the last used craft (shown while unplugged)
local store = {}
function store.load(k)
  local f = io.open(DIR .. "crafts/" .. k .. ".txt", "r")
  if not f then return nil end
  local s = io.read(f, 2048)
  io.close(f)
  local t = {}
  for key, v in string.gmatch(s or "", "([%w_]+)=([^\n]*)") do t[key] = tonumber(v) or v end
  return next(t) and t or nil
end
function store.save(k, t)
  local f = io.open(DIR .. "crafts/" .. k .. ".txt", "w")
  if not f then return end
  for key, v in pairs(t) do
    if type(v) == "number" or type(v) == "string" then io.write(f, key, "=", tostring(v), "\n") end
  end
  io.close(f)
end

-- per-craft history: comma lists of the last 20 packs (hTime, hHover, hCap)
local function hist(c, key) local t = {}; for v in string.gmatch(c and c[key] or "", "[^,]+") do t[#t + 1] = tonumber(v) end; return t end
local function histAdd(c, key, v)
  local t = hist(c, key); t[#t + 1] = v
  while #t > 20 do table.remove(t, 1) end
  c[key] = table.concat(t, ",")
end

---------------------------------------------------------------- radio inputs
-- sources by id: getValue("name") searches every frame; the id is looked up once (a sensor not found yet,
-- e.g. before telemetry starts, is looked up again every 2 s)
local SRC = {}
local function val(name)
  local s = SRC[name]
  if not s or (not s.id and getTime() > s.at) then
    local fi = getFieldInfo and getFieldInfo(name)
    s = { id = fi and fi.id, at = getTime() + 200 }; SRC[name] = s
  end
  if s.id then return getValue(s.id) end
end
local function tlm(name)
  local v = val(name)
  return type(v) == "number" and v or nil
end
local chOverride                              -- Demo: scene channel values
local function chUs(n)                        -- channel n (1-based) in µs, as the FC sees it
  if chOverride then return chOverride(n) end
  local v = getOutputValue and getOutputValue(n - 1) or getValue("ch" .. n) or 0
  return floor(1500 + v / 2 + 0.5)
end
local RATES = { [0] = "4Hz", "25Hz", "50Hz", "100Hz", "100Hz Full", "150Hz", "200Hz", "250Hz", "333Hz Full",
  "500Hz", "D250", "D500", "F500", "F1000", "DK250", "DK500", "K1000" }
-- shortcut: floors are the ELRS 2.4 GHz LoRa sensitivity values; 900 MHz / LR1121 tables come with LINK params
local FLOOR = { ["50Hz"] = -117, ["100Hz Full"] = -112, ["150Hz"] = -112, ["250Hz"] = -108, ["333Hz Full"] = -105,
  ["500Hz"] = -105, ["D250"] = -104, ["D500"] = -104, ["F500"] = -104, ["F1000"] = -104 }
local function margin(i) local f = i.rate and FLOOR[i.rate]; return f and i.rssi and i.rssi > -130 and floor(i.rssi - f) end
-- shortcut: RFMD index → name differs between ELRS versions; the LINK step reads the rate from ELRS params

-- live inputs, or sample data with the Demo option
local function readInputs(wgt)
  if wgt.demo then return wgt.demo.inputs(wgt) end
  local lq = tlm("RQly")
  local fm = val("FM")
  local i = {
    link = (lq or 0) > 0, lq = lq, rssi = max(tlm("1RSS") or -130, tlm("2RSS") or -130),
    rate = RATES[tlm("RFMD") or -1], snr = tlm("RSNR"), pwr = tlm("TPWR"), rss1 = tlm("1RSS"), rss2 = tlm("2RSS"),
    v = tlm("RxBt"), a = tlm("Curr"), mah = tlm("Capa"),
    fm = type(fm) == "string" and fm ~= "" and fm or nil,
    ail = val("ail") or 0, ele = val("ele") or 0, thr = val("thr") or 0, rud = val("rud") or 0,
    txV = val("tx-voltage") or 0,
    sats = tlm("Sats"),
  }
  local g = val("GPS")
  if type(g) == "table" and g.lat and g.lat ~= 0 then i.gps = g end
  if not i.link and wgt.st and wgt.st.link == "none" then          -- never linked: old sensor values mean nothing
    i.lq, i.rssi, i.rss1, i.rss2, i.rate, i.snr, i.pwr, i.v, i.a, i.mah, i.gps = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
  end
  return i
end

---------------------------------------------------------------- what to show (pure, from state + inputs)
local FIX = { THROTTLE = "throttle not at zero, lower it", ANGLE = "not level (over 25°)",
  BOOTGRACE = "just powered on, wait", RXLOSS = "no receiver signal at the FC",
  BADRX = "link back while ARM on, flip ARM off", NOT_DISARMED = "link back while ARM on, flip ARM off",
  MSP = "Configurator connected, unplug USB", CLI = "Configurator connected, unplug USB",
  REBOOT_REQD = "power-cycle the quad", NO_ACC_CAL = "calibrate the accelerometer",
  NOPREARM = "flip PREARM first", RUNAWAY = "runaway takeoff, re-plug the pack",
  CRASH = "crash detected, re-arm", FAILSAFE = "failsafe active", CALIB = "calibrating, keep it still",
  ARMSWITCH = "ARM on at power-up, flip it off", ARM_SWITCH = "ARM on at power-up, flip it off",
  FLIP_SWITCH = "turtle switch on, flip it off", ALT_HOLD_SW = "alt hold switch on, flip it off",
  POS_HOLD_SW = "pos hold switch on, flip it off" }

-- physical switch driving a channel, from the radio's mixer (first switch source); nil = unknown
local swCache = {}
local function chanSwitch(ch)
  if swCache[ch] ~= nil then return swCache[ch] or nil end
  local name = false
  local n = model.getMixesCount and model.getMixesCount(ch - 1) or 0
  for k = 0, n - 1 do
    local m = model.getMix(ch - 1, k)
    local sn = m and m.source and getSourceName and getSourceName(m.source)
    sn = sn and string.match(sn, "S[A-Z]") or sn and string.match(sn, "SW%d")
    if sn then name = sn break end
  end
  swCache[ch] = name
  return name or nil
end
local function auxName(aux) return chanSwitch(5 + aux) or ("AUX" .. (aux + 1)) end

local function rangeOf(st, name)               -- first mode range of a box name
  for _, r in ipairs(st.fc.ranges or {}) do if P.boxName(r.id) == name then return r end end
end
local function rangeOn(r) local us = chUs(5 + r.aux); return us >= r.lo and us < r.hi end

-- simulator: "usb" when the model's RF modules are off (a sim model, or USB sim started here), "wifi" / "ble"
-- while the ELRS module runs as a wireless joystick (started here, runs until Stop, whatever page is open)
local usbSaved, usbStart, usbStop
local modOff, modAt = false, -1e9            -- RF modules off, last checked (memoModOff)
local function simKind(wgt)
  if wgt.usbSim then return "usb" end
  local E = wgt.elrs
  return E and E.cmd and (E.state == "cmd" or E.state == "running") and E.cmd or nil
end
local SIMNAME = { wifi = "WiFi", ble = "Bluetooth" }

-- arm block for this update: { kind, title, sub, icon, more = { flags after the first } }
local function armBlock(wgt, st)
  local sk = simKind(wgt)
  if sk == "usb" then return { kind = "sim", title = "USB simulator", sub = "Plug in USB, choose USB Joystick" } end
  if sk then
    return { kind = "sim", title = SIMNAME[sk] .. " sim on", sub = wgt.elrs.state == "cmd" and "Starting..."
      or sk == "wifi" and "PC: home WiFi, or ExpressLRS TX / expresslrs" or "PC: pair ExpressLRS Joystick" }
  end
  if st.link == "lost" then
    local ago = floor((wgt.now - (wgt.lostAt or wgt.now)) / 100)
    if st.lastArmed then
      local b = rangeOf(st, "BEEPER")
      return { kind = "lost", title = "Telemetry lost", icon = "tri_d",
        sub = "Last seen armed " .. ago .. " s ago - " .. (b and ("BEEPER: " .. auxName(b.aux)) or "turn on the beeper") }
    end
    return { kind = "dis", title = "No telemetry", sub = "Link lost " .. ago .. " s ago" }
  end
  if st.link ~= "up" then return { kind = "dis", title = "Power the quad", sub = "Radio is ready" } end
  if st.fc.silent then
    return { kind = "notready", title = "No FC data", icon = "x_w",
      sub = "Receiver linked, FC silent - Telemetry on in Betaflight? Right model?" }
  end
  if st.armed then
    local a = rangeOf(st, "ARM")
    return { kind = "armed", title = "ARMED", icon = "dot_k", sub = "Disarm: " .. (a and auxName(a.aux) or "ARM switch") }
  end
  if st.reading then return { kind = "read", title = "Reading FC", sub = "Craft, modes, battery - " .. st.reading .. "/10" } end
  local s = st.fc.status
  if s and #s.flags > 0 then
    local k = (wgt.flagIdx or 0) % #s.flags + 1          -- tap the chip to see the next reason
    local f = s.flags[k]
    local more = {}
    for j = 1, #s.flags - 1 do more[j] = s.flags[(k + j - 1) % #s.flags + 1] end
    return { kind = "notready", title = f, icon = "x_w", sub = "Arming disabled - " .. (FIX[f] or "see Betaflight"), more = more }
  end
  local pre, arm = rangeOf(st, "PREARM"), rangeOf(st, "ARM")
  if pre and not rangeOn(pre) then return { kind = "dis", title = "Disarmed", sub = "Flip PREARM: " .. auxName(pre.aux) } end
  if pre then return { kind = "prearm", title = "PREARM", sub = "Now flip ARM: " .. (arm and auxName(arm.aux) or "ARM switch") } end
  return { kind = "dis", title = "Disarmed", sub = arm and ("Flip ARM: " .. auxName(arm.aux)) or "Ready to arm" }
end

-- switch rows (fallback that always works: one row per AUX channel with modes; the switch-name
-- mapping from the radio mixer comes with the SWITCHES page)
local FLIGHT = { ANGLE = 1, HORIZON = 1, ["ACRO TRAINER"] = 1, ["GPS RESCUE"] = 1, POSHOLD = 1, ALTHOLD = 1 }
local function auxRows(st)
  local rows, byAux = {}, {}
  for _, r in ipairs(st.fc.ranges or {}) do
    local n = P.boxName(r.id)
    if n ~= "ARM" and n ~= "PREARM" then
      local a = byAux[r.aux]
      if not a then a = { aux = r.aux, names = {}, ranges = {} }; byAux[r.aux] = a; rows[#rows + 1] = a end
      a.names[#a.names + 1] = n
      a.ranges[#a.ranges + 1] = r
    end
  end
  for _, a in ipairs(rows) do
    local on, flight = {}, false
    for _, r in ipairs(a.ranges) do
      if rangeOn(r) then local n = P.boxName(r.id); on[#on + 1] = n; flight = flight or FLIGHT[n] end
    end
    a.now = #on > 0 and table.concat(on, " + ") or "off"
    if not flight and #on == 0 then
      for _, n in ipairs(a.names) do if FLIGHT[n] then a.now = "ACRO" break end end
    end
    a.list = table.concat(a.names, " / ")
  end
  return rows
end

local function fmtTime(s)
  s = max(0, floor(s or 0))
  return string.format("%02d:%02d", floor(s / 60), s % 60)
end

---------------------------------------------------------------- tiny LVGL kit (live values via obj:set)
local K                                        -- current build: { live = {}, hits = {} }
local function live(o, key, fn)
  if o then K.live[#K.live + 1] = { o, key, fn, live } end   -- never equal to a value: the first update always applies
  return o
end
local function runLive()
  for _, f in ipairs(K.fast) do f() end          -- sticks: every frame
  K.slow = (K.slow or 0) + 1
  if K.slow % 3 ~= 1 then return end             -- everything else ~7 times a second (frees the CPU for the sticks)
  for _, d in ipairs(K.live) do
    local v = d[3]()
    if v ~= d[4] then
      d[4] = v
      if d[2] == "show" then if v then d[1]:show() else d[1]:hide() end
      else d[1]:set({ [d[2]] = v }) end
    end
  end
end
local function box(x, y, w, h, col, r)
  local o = lvgl.rectangle({ x = floor(x), y = floor(y), w = floor(w), h = floor(h), filled = true,
    color = type(col) == "function" and col() or col, rounded = r or 0 })
  if type(col) == "function" then live(o, "color", col) end
  return o
end
local function text(x, y, w, t, font, col, align)
  local o = lvgl.label({ x = floor(x), y = floor(y), w = w and floor(w) or nil, font = font or F_B,
    text = type(t) == "function" and t() or t, color = type(col) == "function" and col() or (col or C.text),
    align = align })
  if type(t) == "function" then live(o, "text", t) end
  if type(col) == "function" then live(o, "color", col) end
  return o
end
-- touch: one list of tap areas, checked in refresh() on EVT_TOUCH_TAP (LVGL buttons proved unreliable in the
-- simulator, and drawn boxes look the same on every radio). A tap shows a short outline (feedback < 100 ms).
local function hit(x, y, w, h, fn, edit) K.hits[#K.hits + 1] = { x, y, w, h, fn, edit } end   -- edit: the wheel then changes it
-- an overlay: hides the page and its buttons (a tap on it never reaches what is underneath)
local function cover(W, H, y)
  box(0, y, W, H - y, C.bg)
  hit(0, y, W, H - y, function() end)
  K.cover = #K.hits
end
local function button(x, y, w, h, label, fn, col, tcol, font)
  hit(x, y, w, h, fn); K.hits[#K.hits][7] = label
  box(x, y, w, h, col or C.surface, 6)
  text(x, y + floor((h - (font == F_S and 15 or 18)) / 2), w, label, font or F_B, tcol or C.text, CENTER)
end
-- computed once per screen update and shared by every element showing it (performance)
local frame = 0
local function memo(fn)
  local f, v = -1, nil
  return function() if f ~= frame then f, v = frame, fn() end; return v end
end
-- small pictures the font has no glyph for (img/i, drawn by tools_icons.py)
local function icon(x, y, name, size)
  size = size or 14
  return lvgl.image({ x = floor(x), y = floor(y), w = size, h = size, file = DIR .. "img/i/" .. name .. "_" .. size .. ".png" })
end
local CW = { [SMLSIZE] = 7, [0] = 9, [MIDSIZE] = 13, [DBLSIZE] = 19 }
local function textW(str, f)
  if lcd.sizeText then local w = lcd.sizeText(str, f); if w then return w end end
  return #str * (CW[f] or 9)
end
-- a big number with its unit small after it ("4.32" + "V"), left- or right-aligned in w
local function bigUnit(x, y, w, num, unit, col, right)
  local uw = textW(unit, F_B + BOLD)
  text(x, y, w - uw - 2, num, F_V, col, right and RIGHT or nil)
  local u = text(right and (x + w - uw) or x, y + 15, uw + 4, unit, F_B + BOLD, col)
  if not right then live(u, "x", function() return x + textW(num(), F_V) + 2 end) end
end
local lastTap = { 0, -1, -1 }
-- touch: the button under the finger, or the nearest one within 12 px (gloves, edges, gaps between tabs);
-- buttons under an overlay never count
local function target(tx, ty)
  local best, bd = nil, 13
  for k = #K.hits, (K.cover or 1), -1 do         -- last drawn = on top
    local h = K.hits[k]
    local dx = tx < h[1] and h[1] - tx or tx >= h[1] + h[3] and tx - (h[1] + h[3] - 1) or 0
    local dy = ty < h[2] and h[2] - ty or ty >= h[2] + h[4] and ty - (h[2] + h[4] - 1) or 0
    if dx == 0 and dy == 0 then return h end
    if dx + dy < bd then best, bd = h, dx + dy end
  end
  return best
end
-- wheel: turn = move the ring over the buttons, ENTER = press; on an editable cell ENTER starts editing
-- (turn = value), ENTER or RTN ends it. The ring index survives a rebuild of the same page.
local foc = { i = nil, edit = false }
local function ring()
  if not K.ring then return end
  local h = foc.i and K.hits[foc.i]
  if not h then K.ring:hide() return end
  K.ring:set({ x = h[1] - 3, y = h[2] - 3, w = h[3] + 6, h = h[4] + 6, color = foc.edit and C.accent or C.info }); K.ring:show()
end
local function wheel(d, bump)
  if foc.edit and bump then bump(d) return end
  local lo, n = (K.cover or 0) + 1, #K.hits
  if lo > n then return end
  local i = foc.i and foc.i + d or (d > 0 and lo or n)
  if i < lo then i = n elseif i > n then i = lo end
  foc.i, foc.edit = i, false
  ring()
end
local function flash(h)
  if not K.flash then return end
  K.flash:set({ x = h[1] - 2, y = h[2] - 2, w = h[3] + 4, h = h[4] + 4 }); K.flash:show()
  K.flashUntil = getTime() + 15
end
-- press: highlight at once; release (TAP, or BREAK after a longer or slightly moving press): act once
local pressed
local function touchAt(event, tx, ty)
  foc.i, foc.edit = nil, false; ring()
  if event == EVT_TOUCH_FIRST then
    pressed = target(tx, ty) or false
    if pressed then flash(pressed) end
    return
  end
  local h = target(tx, ty)
  if pressed and h ~= pressed then               -- slid off: still the pressed one if within 24 px
    local p = pressed
    if tx > p[1] - 24 and tx < p[1] + p[3] + 24 and ty > p[2] - 24 and ty < p[2] + p[4] + 24 then h = p end
  end
  local now = getTime()                          -- TAP and BREAK both arrive for one press: act once
  if not pressed and now - lastTap[1] < 30 and math.abs(tx - lastTap[2]) < 24 and math.abs(ty - lastTap[3]) < 24 then return end
  pressed = nil
  if not h then return end
  lastTap = { now, tx, ty }
  flash(h)
  h[5]()
end

---------------------------------------------------------------- header + tabs
local TABS = { "FLY", "TUNE", "LINK", "SWITCHES", "CRAFT" }
local craftTips                                -- defined with the CRAFT page

-- header right side: (clock) 00:00 | TX [battery outline, fill, %] 7.1V, right-aligned
local function headerRight(wgt, W)
  local g = getGeneralSettings and getGeneralSettings() or {}
  local warnV, minV, maxV = g.battWarn or 6.6, g.battMin or 6.0, g.battMax or 8.4
  if not (maxV > minV and minV > 2 and maxV < 20) then minV, maxV = 6.0, 8.4 end   -- unexpected units
  if warnV <= minV then warnV = minV + 0.6 end                                       -- warning not set
  local function v() return wgt.inp.txV or 0 end
  local function pct() return max(0, min(100, floor((v() - minV) / (maxV - minV) * 100 + 0.5))) end
  local function lvl() return v() <= warnV - 0.2 and 2 or v() <= warnV and 1 or 0 end
  local LINE, FILL = { C.muted, C.warn, C.errText }, { C.dis, C.warnDark, C.errDark }
  local bx = W - 8 - 36 - 38                              -- battery icon 32 x 18 + nub, then the voltage
  text(bx + 38, 8, 40, function() return string.format("%.1fV", v()) end, F_S,
    function() return lvl() > 0 and LINE[lvl() + 1] or C.text end)
  local fill = box(bx + 2, 9, 28, 14, function() return FILL[lvl() + 1] end, 2)
  live(fill, "w", function() return max(1, floor(28 * pct() / 100)) end)
  local o = lvgl.rectangle({ x = bx, y = 7, w = 32, h = 18, filled = false, thickness = 2, rounded = 4, color = LINE[1] })
  live(o, "color", function() return LINE[lvl() + 1] end)
  box(bx + 32, 13, 2, 6, function() return LINE[lvl() + 1] end, 1)
  text(bx, 8, 32, function() return tostring(pct()) end, F_S, C.white, CENTER)
  text(bx - 24, 8, 22, "TX", F_S, C.muted)
  local dx = bx - 32
  box(dx, 7, 1, 18, C.rule)                               -- divider
  text(dx - 56, 6, 48, function()
    local t = model.getTimer and model.getTimer(0)
    return fmtTime(t and t.value)
  end, F_B, C.text, RIGHT)
  local cx = dx - 56                                      -- clock icon, if this EdgeTX has circles
  if lvgl.circle then
    lvgl.circle({ x = cx - 8, y = 17, radius = 6, filled = false, thickness = 2, color = C.muted })
    box(cx - 9, 13, 2, 5, C.muted)
    box(cx - 9, 17, 4, 2, C.muted)
    box(cx - 11, 8, 6, 2, C.muted)
  end
end

local function header(wgt, W, title)
  box(0, 0, W, 32, C.surface)
  box(0, 32, W, 1, C.rule)
  local st = wgt.st
  text(8, 4, 170, function() return st.craft and st.craft.name or "No craft" end, F_B + BOLD,
    function() return st.craft and C.text or C.muted end)
  local nm = st.craft and st.craft.name or "No craft"
  text(min(16 + textW(nm, F_B + BOLD), 190), 10, 110, function()
    if st.newCraft then return "New craft" end
    return st.craft and st.craft.video or ""
  end, F_S, function() return st.newCraft and C.accent or C.muted end)
  headerRight(wgt, W)
end

local function tabs(wgt, W, H)
  local tw = floor((W - 8 - 4 * 4) / 5)
  for i, name in ipairs(TABS) do
    local on = wgt.page == name
    button(4 + (i - 1) * (tw + 4), H - 42, tw, 38, (tw < 70 and name == "SWITCHES") and "SWITCH" or name, function() wgt.goPage(name) end,
      on and C.accent or C.surface, on and C.dark or C.text, F_S)
    if name == "CRAFT" and not on and not wgt.st.armed and #craftTips(wgt) > 0 then
      box(4 + (i - 1) * (tw + 4) + tw - 12, H - 38, 7, 7, C.accent, 3)     -- a suggestion is waiting
    end
  end
end

---------------------------------------------------------------- FLY
local ARMK
local function stickBox(x, y, s, xs, ys)
  box(x, y, s, s, C.surface, 6)
  box(x + floor(s / 2), y + 4, 1, s - 8, C.rule)
  box(x + 4, y + floor(s / 2), s - 8, 1, C.rule)
  local d = 12
  local function px(v) return floor(x + s / 2 + v / 1024 * (s - d) / 2) end
  local function py(v) return floor(y + s / 2 - v / 1024 * (s - d) / 2) end
  -- light trail of where the stick was: a point per 4 px moved, last 6, older = darker
  local N, dots, trail = 6, {}, {}
  for k = N, 1, -1 do
    dots[k] = box(x + s / 2, y + s / 2, 4, 4, k > 4 and C.rule or k > 2 and C.dis or C.muted, 2); dots[k]:hide()
  end
  local o = box(x + s / 2 - d / 2, y + s / 2 - d / 2, d, d, C.text, 3)
  local lx, ly
  -- every frame (the rest of the screen updates slower): one set per moved object, nothing when still
  K.fast[#K.fast + 1] = function()
    local nx, ny = px(xs()), py(ys())
    if nx == lx and ny == ly then return end
    lx, ly = nx, ny
    o:set({ x = nx - d / 2, y = ny - d / 2 })
    local last = trail[1]
    if last and math.abs(last[1] - nx) + math.abs(last[2] - ny) < 4 then return end
    table.insert(trail, 1, { nx, ny }); trail[N + 1] = nil
    for k = 1, #trail do dots[k]:set({ x = trail[k][1] - 1, y = trail[k][2] - 1 }); dots[k]:show() end
  end
end

-- which position a switch is in (1 = low), and how many it has (3 when a mode sits in the middle)
local function swPos(r)
  local n = 2
  for _, x in ipairs(r.ranges) do if x.lo > 1150 and x.hi < 1850 then n = 3 end end
  local us = chUs(5 + r.aux)
  return n, us < 1300 and 1 or us > 1700 and n or 2
end

local function today() local d = getDateTime and getDateTime(); return d and (d.year * 400 + d.mon * 32 + d.day) or 0 end

-- radio switches without a quad (sim, or before one connects): the switch the mixer puts on each AUX
-- channel and where it is now, 3 positions (a 2-position switch never lights the middle)
local function switchList()
  local l = {}
  for ch = 5, 16 do local sw = chanSwitch(ch); if sw then l[#l + 1] = { ch = ch, sw = sw } end end
  return l
end
local function swAt(ch) local us = chUs(ch); return us < 1300 and 1 or us > 1700 and 3 or 2 end
local function switchRows(x, y, w, h, cols)
  local l = switchList()
  if #l == 0 then text(x + 8, y + 8, w - 16, "No switch mixed to AUX channels", F_S, C.muted) return end
  local rows = max(1, floor((h + 4) / 30))
  local cw = floor((w - (cols - 1) * 6) / cols)
  for k = 1, min(#l, rows * cols) do
    local e = l[k]
    local cx, cy = x + floor((k - 1) / rows) * (cw + 6), y + ((k - 1) % rows) * 30
    box(cx, cy, cw, 26, C.surface, 6)
    text(cx + 8, cy + 3, 40, e.sw, F_B + BOLD, C.text)
    text(cx + 48, cy + 5, 60, "AUX" .. (e.ch - 4), F_S, C.muted)
    for d = 1, 3 do
      local dx = cx + cw - 10 - (4 - d) * 11
      lvgl.rectangle({ x = dx, y = cy + 9, w = 8, h = 8, filled = false, thickness = 1, color = C.muted, rounded = 2 })
      live(box(dx, cy + 9, 8, 8, C.accent, 2), "show", function() return swAt(e.ch) == d end)
    end
  end
end

-- pre-flight: before the first arm of a pack, the stick area shows a short check instead of the sticks.
-- Gone on arm, on throttle up, or with x (until the next pack). Wide screens only.
local function preflightOn(wgt, W)
  local st, p, i = wgt.st, wgt.flight and wgt.flight.pack, wgt.inp
  if (W or 480) < 400 or st.armed or st.link ~= "up" or st.reading or not st.craft or simKind(wgt) then return false end
  if p and (p.arms or 0) > 0 then return false end
  if wgt.pfOff ~= nil and wgt.pfOff == (p or false) then return false end
  return not (i and i.thr and i.thr > -924)
end

-- pre-flight all green for 10 s: it steps aside (any warning keeps it until arm, throttle or x)
local function pfAuto(wgt)
  local shown = preflightOn(wgt, LCD_W)
  if not shown then wgt.pfGood = nil end         -- a stale "all green" never hides the next card
  if wgt.pfGood and shown then
    wgt.pfGoodAt = wgt.pfGoodAt or getTime()
    if getTime() - wgt.pfGoodAt > 1000 then wgt.pfOff = wgt.flight.pack or false; wgt.dirty = true end
  else wgt.pfGoodAt = nil end
end

local function pageFly(wgt, W, H)
  -- live values read wgt.inp at refresh time (a new table every tick)
  local i = setmetatable({}, { __index = function(_, k) return wgt.inp[k] end })
  local st = wgt.st
  local top, bodyH = 36, H - 36 - 46
  local rowH = min(100, floor(bodyH * 0.42))
  local lost = function() return st.link == "lost" end
  local old = function() return lost() and C.muted or C.text end
  local AB = memo(function() return armBlock(wgt, st) end)

  -- link (left)
  local wm, wo = icon(8, top + 1, "wifi_m"), icon(8, top + 1, "tri_o")
  live(wm, "show", function() return not lost() end)
  live(wo, "show", lost)
  text(26, top, 120, function()
    return lost() and (floor((wgt.now - (wgt.lostAt or wgt.now)) / 100) .. " s ago") or "LQ"
  end, F_S, function() return lost() and C.warn or C.muted end)
  bigUnit(8, top + 12, 150, function() return i.lq and tostring(floor(i.lq)) or "-" end, "%",
    function() if lost() then return C.muted end; return i.lq and i.lq < 60 and C.errText or i.lq and i.lq < 80 and C.warn or C.text end)
  text(8, top + 48, 150, function()
    if lost() then return wgt.lastRssi and ("last " .. floor(wgt.lastRssi) .. " dBm") or "" end
    return i.rssi and i.rssi > -130 and (floor(i.rssi) .. " dBm") or "-"
  end, F_B + BOLD, old)
  text(8, top + 66, 150, function()
    local m = margin(i)
    return (i.rate or "") .. (m and string.format("  %+d dB", m) or "")
  end, F_S, function() local m = margin(i); return m and m < 10 and C.warn or C.muted end)

  -- sticks (centre), mode 2: left = yaw / throttle, right = roll / pitch. In a sim they move to the big
  -- block below (there is no quad data to show), and the sim's name takes their place.
  local s = min(78, rowH - 18)
  local cx = floor(W / 2)
  local simMode, pf = simKind(wgt) ~= nil, preflightOn(wgt, W)
  if simMode then
    text(cx - 90, top + 14, 180, function() return AB().title end, F_B + BOLD, C.info, CENTER)
    text(cx - 90, top + 38, 180, function() return AB().sub end, F_S, C.muted, CENTER)
  elseif not pf then
    stickBox(cx - s - 4, top + 2, s, function() return i.rud end, function() return i.thr end)
    stickBox(cx + 4, top + 2, s, function() return i.ail end, function() return i.ele end)
    text(cx - 60, top + s + 4, 120, function() return "THR " .. floor((i.thr + 1024) / 20.48) .. "%" end, F_S,
      function() return AB().title == "THROTTLE" and C.errText or C.muted end, CENTER)
  end

  -- battery (right)
  local function cells()
    local c = st.craft and st.craft.cells
    if not c and i.v and i.v > 0 then c = floor(i.v / 4.35) + 1 end
    return c
  end
  local function perCell() local c = cells(); return c and i.v and i.v / c end
  local function battCol()
    local bc, pc = st.fc.battery, perCell()
    if not pc then return C.text end
    if lost() then return C.muted end
    if pc < ((bc and bc.min) or 3.3) then return C.errText end
    if pc < ((bc and bc.warn) or 3.5) then return C.warn end
    return C.text
  end
  local function storage()      -- plugged in, not flown yet, resting at storage voltage
    local pc, p = perCell(), wgt.flight.pack
    return pc and not st.armed and st.link == "up" and p and p.arms == 0 and pc >= 3.75 and pc <= 3.90
  end
  text(W - 158, top, 150, function() local c = cells(); return "Battery" .. (c and ("  " .. c .. "S") or "") end, F_S, C.muted, RIGHT)
  bigUnit(W - 158, top + 12, 150, function() return i.v and string.format("%.2f", i.v) or "-" end, "V", battCol, true)
  -- two small lines: >1S = V/cell, then mAh and A; 1S = mAh and A, then pack of the day
  local lines = memo(function()
    local pc, c = perCell(), cells() or 1
    local ma = i.mah and (floor(i.mah) .. " mAh  " .. string.format("%.1f A", i.a or 0)) or ""
    if lost() then return { pc and string.format("last %.2f V/cell", pc) or "", "last values" } end
    if pc and storage() then return { string.format("Storage charge %.2f V/cell", pc), "charge before flying" } end
    local vc = pc and string.format("%.2f V/cell", pc) or ""
    local k = pc and wgt.options.SagComp == 1 and st.armed and wgt.flight.sag()
    if k and i.a then vc = string.format("%.2f V/cell  rest ~%.2f", pc, pc + k * i.a) end
    local cr = st.craft
    local n = cr and tonumber(cr.dayD) == today() and tonumber(cr.dayN) or 0
    local tl = st.armed and wgt.timeLeft()
    tl = tl and ("~" .. fmtTime(tl) .. " left") or nil
    if c > 1 then return { vc, tl and (ma .. "  " .. tl) or ma } end
    return { ma, tl or (cr and ("pack " .. (n + 1) .. " today")) or "" }
  end)
  text(W - 238, top + 50, 230, function() return lines()[1] end, F_S,
    function() return storage() and C.warn or old() end, RIGHT)
  text(W - 238, top + 66, 230, function() return lines()[2] end, F_S, C.muted, RIGHT)
  if pf then                                     -- pre-flight check in the stick area
    local px, pw = 154, W - 312
    box(px, top, pw, rowH - 6, C.surface, 8)
    text(px + 8, top + 3, pw - 40, "Pre-flight", F_S, C.muted)
    button(px + pw - 30, top + 2, 28, 22, "x", function() wgt.pfOff = wgt.flight.pack or false; wgt.dirty = true end, C.rule, C.text, F_S)
    local checks = memo(function()
      local l, fc, cr = {}, st.fc, st.craft
      if cr and cr.chg then                      -- "Changed: Rates +1" (details on CRAFT)
        local _, n = string.gsub(cr.chg, ";", "")
        l[#l + 1] = { false, "Changed: " .. string.match(cr.chg, "%a+") .. (n > 0 and (" +" .. n) or "") }
      end
      local pc = perCell()
      if pc then
        if storage() then l[#l + 1] = { false, string.format("Storage charge %.2f", pc) }
        elseif pc < 4.10 then l[#l + 1] = { false, string.format("Pack not full %.2f V", pc) }
        else l[#l + 1] = { true, string.format("Pack full %.2f V", pc) } end
      end
      local n = cr and tonumber(cr.dayD) == today() and tonumber(cr.dayN) or 0
      local ft = n > 0 and tonumber(cr.dayT)
      l[#l + 1] = { true, "Pack " .. (n + 1) .. (ft and string.format(", flown %d:%02d", floor(ft / 60), ft % 60) or " today") }
      local mx = fc.mixer
      if mx then l[#l + 1] = { true, mx.name .. ", props " .. (mx.propsOut and "out" or "in") } end
      local sp = fc.status
      if sp then l[#l + 1] = { true, "Rate " .. sp.rateProfile .. "  PID " .. sp.pidProfile } end
      if fc.ranges and not rangeOf(st, "BEEPER") then l[#l + 1] = { false, "No beeper switch" } end
      if fc.flash and fc.flash.pct >= 90 then l[#l + 1] = { false, "Blackbox " .. fc.flash.pct .. "% full" } end
      local good = true
      for _, x in ipairs(l) do good = good and x[1] end
      wgt.pfGood = good
      return l
    end)
    local nl = min(5, floor((rowH - 30) / 15))
    for k = 1, nl do
      local y = top + 22 + (k - 1) * 15
      local ok_, bad = icon(px + 6, y + 1, "check_g"), icon(px + 6, y + 1, "tri_o")
      live(ok_, "show", function() local c = checks()[k]; return c ~= nil and c[1] end)
      live(bad, "show", function() local c = checks()[k]; return c ~= nil and not c[1] end)
      text(px + 24, y, pw - 30, function() local c = checks()[k]; return c and c[2] or "" end, F_S,
        function() local c = checks()[k]; return c and not c[1] and C.warn or C.text end)
    end
  end
  box(4, top + rowH, W - 8, 1, C.rule)

  -- arm block (bottom left): icon + title, what to do, more reasons
  local by, bh = top + rowH + 6, H - 46 - (top + rowH + 6) - 4
  local bw = floor(W * 0.44)
  if simMode then                                -- sim: big sticks here instead
    local bs = min(bh - 4, floor((bw - 12) / 2))
    local x0 = 4 + floor((bw - 2 * bs - 8) / 2)
    stickBox(x0, by + 2, bs, function() return i.rud end, function() return i.thr end)
    stickBox(x0 + bs + 8, by + 2, bs, function() return i.ail end, function() return i.ele end)
  else
  box(4, by, bw, bh, function() return ARMK[AB().kind][1] end, 8)
  local ink = function() return ARMK[AB().kind][2] end
  local cy = by + floor(bh / 2) - (bh > 110 and 8 or 4)
  local function long() return textW(AB().title, F_T + BOLD) > bw - 44 end
  local l24 = text(8, cy - 32, bw - 8, function() return AB().title end, F_T + BOLD, ink, CENTER)
  local l16 = text(8, cy - 26, bw - 8, function() return AB().title end, F_B + BOLD, ink, CENTER)
  live(l24, "show", function() return not long() end)
  live(l16, "show", long)
  for _, nm in ipairs({ "x_w", "tri_d", "dot_k" }) do
    local ic = icon(0, cy - 30, nm, 22)
    live(ic, "show", function() return AB().icon == nm end)
    live(ic, "x", function()
      local f = long() and F_B + BOLD or F_T + BOLD
      return floor(4 + bw / 2 - (textW(AB().title, f) + 26) / 2)
    end)
  end
  live(l24, "x", function() return AB().icon and 8 + 13 or 8 end)
  live(l16, "x", function() return AB().icon and 8 + 13 or 8 end)
  text(10, cy + 2, bw - 12, function() return AB().sub end, F_B, ink, CENTER)
  -- "+1: RXLOSS >" chip: tap shows the next reason first
  local chip = box(4 + floor(bw / 2) - 70, by + bh - 30, 140, 24, C.errDark, 12)
  local ct = text(4 + floor(bw / 2) - 66, by + bh - 27, 120, function()
    local m = AB().more
    return m and #m > 0 and ("+" .. #m .. ": " .. table.concat(m, ", ")) or ""
  end, F_S, C.white, CENTER)
  local cv = icon(4 + floor(bw / 2) + 52, by + bh - 25, "chev_w")
  for _, o in ipairs({ chip, ct, cv }) do live(o, "show", function() return AB().more and #AB().more > 0 end) end
  hit(4, by + bh - 34, bw, 34, function() wgt.flagIdx = (wgt.flagIdx or 0) + 1 end)
  end

  -- switches (bottom right): name, what is on, the other modes or how to turn it on, position dots
  local rx, rw = bw + 10, W - bw - 14
  local function gpsCard()                       -- lost quad: last GPS fix, its age, distance from the arm spot
    local fx = function() return wgt.fix end
    local show = function() return lost() and fx() ~= nil end
    local o = {
      box(rx, by, rw, bh, C.surface, 8),
      text(rx + 10, by + 6, rw - 20, function() local f = fx(); return f and ("Last GPS - " .. floor((wgt.now - f.at) / 100) .. " s ago") or "" end, F_S, C.muted),
      text(rx + 10, by + 26, rw - 20, function() local f = fx(); return f and string.format("%.5f %s", math.abs(f.lat), f.lat >= 0 and "N" or "S") or "" end, F_B + BOLD, C.text),
      text(rx + 10, by + 48, rw - 20, function() local f = fx(); return f and string.format("%.5f %s", math.abs(f.lon), f.lon >= 0 and "E" or "W") or "" end, F_B + BOLD, C.text),
      text(rx + 10, by + 72, rw - 20, function()
        local f = fx(); if not f then return "" end
        local d = f.home and floor(f.home) .. " m from arming" or "arming spot unknown"
        return d .. (f.sats and (" - " .. floor(f.sats) .. " sats") or "")
      end, F_S, C.text),
    }
    for _, x in ipairs(o) do live(x, "show", show) end
  end
  local rows = auxRows(st)
  local sk = simKind(wgt)
  if #rows == 0 and sk and (sk ~= "usb" or wgt.usbOwn) then  -- sim started on LINK: Stop here
    local E = wgt.elrs
    button(rx, by, rw, 34, sk == "usb" and "Stop sim - module and LEDs back on" or "Stop sim - back to the quad link", function()
      if sk == "usb" then usbStop(); wgt.usbOwn = nil; modAt = -1e9
      else E.stop(); wgt.simOffAt = getTime() end
      wgt.dirty = true
    end, C.accent, C.dark, F_S)
    switchRows(rx, by + 40, rw, bh - 40, 1)
    return
  end
  if #rows == 0 and (sk == "usb" or st.link ~= "up") then switchRows(rx, by, rw, bh, 1) gpsCard() return end
  if #rows == 0 then
    gpsCard()
    box(rx, by, rw, bh, C.surface, 8)
    text(rx + 8, by + floor(bh / 2) - 10, rw - 16, function()
      return st.link == "up" and "No modes read yet" or "Switch roles appear when a craft connects"
    end, F_S, C.muted, CENTER)
    return
  end
  local live_rows = memo(function() return auxRows(st) end)
  local n = min(#rows, 4)
  local h = floor((bh - (n - 1) * 4) / n)
  for k = 1, n do
    local r, y = rows[k], by + (k - 1) * (h + 4)
    local function now() local x = live_rows()[k]; return x and x.now or "" end
    box(rx, y, rw, h, C.surface, 6)
    text(rx + 8, y + 4, 40, auxName(r.aux), F_S, C.muted)
    text(rx + 48, y + (n > 3 and 1 or 0), rw - 80, now, F_B + BOLD, function() return now() == "off" and C.muted or C.text end)
    if n <= 3 and h >= 40 then                        -- room for a second line (not on 272-px screens)
      text(rx + 8, y + h - 18, rw - 16, function() return now() == "off" and "flip to enable" or r.list end, F_S, C.muted)
    end
    local np = swPos(r)
    for d = 1, np do
      local dx = rx + rw - 10 - (np - d + 1) * 11
      lvgl.rectangle({ x = dx, y = y + 7, w = 8, h = 8, filled = false, thickness = 1, color = C.muted, rounded = 2 })
      local f = box(dx, y + 7, 8, 8, C.text, 2)
      live(f, "show", function() local _, at = swPos(r); return at == d end)
    end
  end
  gpsCard()
end

---------------------------------------------------------------- CRAFT
-- suggestions for the craft (never automatic): { text, button, action, key, value }
craftTips = function(wgt)
  local c, st, tips = wgt.st.craft, wgt.st, {}
  if not c then return tips end
  if st.newCraft and st.link == "up" then
    tips[#tips + 1] = { "New craft: remember it to keep its history and pack data.", "Remember", function()
      st.newCraft = false; store.save(c.uid, c)
    end }
  end
  if c.chg then
    tips[#tips + 1] = { "Changed in Betaflight since last time: " .. c.chg .. ".", "OK", function()
      c.chg = nil; store.save(c.uid, c); store.save("last", c)
    end }
  end
  local times = hist(c, "hTime")
  if wgt.options.TimerTip == 1 and #times >= 3 then
    local m = floor(FL.median(times) / 10 + 0.5) * 10
    local t = model.getTimer and model.getTimer(0)
    if t and math.abs((t.start or 0) - m) > 15 then
      tips[#tips + 1] = { "Packs last about " .. fmtTime(m) .. " (median of " .. #times .. "). Set timer 1 to count down from it?",
        "Set timer", function() model.setTimer(0, { start = m, value = m }) end, "dTimer", m }
    end
  end
  local caps = hist(c, "hCap")
  local fcCap = st.fc.battery and st.fc.battery.capacity
  if #caps >= 3 and fcCap and fcCap > 0 then
    local m = FL.median(caps)
    if math.abs(m - fcCap) / fcCap > 0.15 then
      tips[#tips + 1] = { "Packs measure about " .. floor(m) .. " mAh; the FC says " .. fcCap ..
        ". Check Battery capacity in Betaflight.", nil, nil, "dCap", m }
    end
  end
  -- "Not now" hides a tip until its value moves by more than 10 %
  local out = {}
  for _, t in ipairs(tips) do
    local d = t[4] and tonumber(c[t[4]])
    if not (d and t[5] and math.abs(t[5] - d) <= 0.1 * math.abs(d)) then out[#out + 1] = t end
  end
  return out
end

local function knownCrafts()
  local list = {}
  if not dir then return list end
  for f in dir(DIR .. "crafts") do
    local k = string.match(f, "^(%x+)%.txt$")
    if k and #k >= 12 then
      local c = store.load(k)
      if c then list[#list + 1] = c end
    end
  end
  table.sort(list, function(a, b) return (a.name or "") < (b.name or "") end)
  return list
end

-- one FC write, safety rule 1: disarmed check → fresh read + layout check → backup → write → EEPROM →
-- read back → verify. j = { read, readArg, parse(b) → old | nil, payload(old) → bytes | nil, msg, write,
-- verify(old2) → bool, name }. done(ok, text)
local function safeWrite(wgt, j, done, step)
  local st, m = wgt.st, wgt.msp
  local api = st.fc.api and st.fc.api.v
  local uid = st.craft and st.craft.uid or "unknown"
  step = step or function() end
  step("Checking disarmed")
  m.request(150, nil, function(b)
    local s0 = b and P.statusEx(b, api)
    if not s0 then return done(false, "No answer from the FC") end
    if s0.armed then return done(false, "Armed - nothing written") end
    step("Reading")
    m.request(j.read, j.readArg, function(rb)
      local old = rb and j.parse(rb)
      if not old then return done(false, "Unknown layout - left as it is") end
      local pl, why = j.payload(old)
      if not pl then return done(false, why or "Nothing to change") end
      store.save(uid .. "-bak-" .. j.read, { hex = T.hex(rb) })              -- backup first
      step("Writing")
      m.request(j.write, pl, function(_, e1)
        if e1 then return done(false, "Write failed (" .. e1 .. ")") end
        step("Saving")
        m.request(250, nil, function(_, e2)
          if e2 then return done(false, "Not saved - a power-cycle loses it") end
          step("Checking")
          m.request(j.read, j.readArg, function(back)
            local now = back and j.parse(back)
            if now and j.verify(now) then wgt.st.snap(j.read, back); done(true, j.name .. " saved and checked")
            else done(false, "Read-back does not match") end
          end)
        end, true)
      end, true)
    end)
  end)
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
  local y0, ah = 38, H - 46 - 38 - 4 - 40
  local h = floor((ah - 8) / 3)
  trend(4, y0, W - 8, h, hist(c, "hTime"), "Air time per pack", fmtTime, C.accent)
  trend(4, y0 + h + 4, W - 8, h, hist(c, "hHover"), "Hover throttle %", function(v) return floor(v + 0.5) .. "%" end, C.info)
  trend(4, y0 + 2 * (h + 4), W - 8, h, hist(c, "hCap"), "Pack capacity measured", function(v) return floor(v) .. " mAh" end, C.ok)
  text(8, H - 46 - 34, W - 120, "Last 20 packs of " .. (c.name or "this craft") .. ". Hover rising = props or motors wearing.", F_S, C.muted)
  button(W - 100, H - 46 - 38, 96, 32, "Back", function() wgt.craftView = nil; wgt.dirty = true end, C.rule)
end

-- sensor calibration: charger mAh and a multimeter fix Betaflight's current and voltage scales
local function calOverlay(wgt, W, H)
  local K2 = wgt.cal
  if not K2 or not K2.phase then return end
  local st = wgt.st
  cover(W, H, 32)
  box(12, 38, W - 24, H - 84, C.surface, 10)
  local x0, cw = 24, W - 48
  if K2.phase == "busy" then
    text(x0, 100, cw, function() return (K2.msg or "") .. "..." end, F_T, C.text, CENTER) return
  elseif K2.phase == "result" then
    text(x0, 80, cw, K2.msg or "", F_T, K2.ok and C.text or C.errText)
    button(x0, H - 92, cw, 40, "OK", function() K2.phase = "pick"; K2.cur, K2.volt = nil, nil; wgt.calRead(); wgt.dirty = true end, C.accent, C.dark)
    return
  end
  local fcMah, fcV = st.craft and tonumber(st.craft.lastMah), wgt.inp.v
  local function row(y, title, have, val, fmt, stepv, ok, apply)
    text(x0, y, cw, title, F_S, C.muted)
    text(x0, y + 16, 200, have, F_S, C.text)
    button(x0 + 196, y + 12, 40, 30, "-", function() K2[val] = (K2[val] or 0) - stepv; wgt.dirty = true end, C.rule)
    text(x0 + 238, y + 17, 82, function() return K2[val] and fmt(K2[val]) or "-" end, F_B, C.text, CENTER)
    button(x0 + 322, y + 12, 40, 30, "+", function() K2[val] = (K2[val] or 0) + stepv; wgt.dirty = true end, C.rule)
    button(x0 + 368, y + 12, cw - 368, 30, "Write", function() if ok() then apply() end end,
      ok() and C.accent or C.rule, ok() and C.dark or C.muted, F_S)
  end
  local real = st.fc.battery and st.fc.battery.realCurrent
  -- current: true use / FC count; Betaflight current goes down as the scale goes up
  local function curNew()
    local m = K2.cur
    if not (m and m.type == 1 and real and fcMah and fcMah > 50 and K2.ch and K2.ch > 0) then return nil end
    local r = fcMah / K2.ch
    if r < 0.7 or r > 1.3 then return nil, "over 30% off - check the numbers" end
    return floor(m.scale * r + 0.5)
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
          return { 10, want % 256, floor(want / 256), o.offset % 65536 % 256, floor(o.offset % 65536 / 256) } end,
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

local function pageCraft(wgt, W, H)
  local st = wgt.st
  local c = st.craft
  local y0 = 38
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
    button(W - 100, H - 46 - 38, 96, 32, "Back", function() wgt.craftView = nil; wgt.dirty = true end, C.rule)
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
    { "Firmware", st.fc.api and ("MSP API " .. st.fc.api.major .. "." .. st.fc.api.minor) or "-" },
    { "Today", tonumber(c.dayD) == today() and (c.dayN .. " packs  " .. fmtTime(tonumber(c.dayT) or 0)) or ("none (" .. packs .. " logged)") },
    { "Blackbox", st.fc.flash and (st.fc.flash.pct .. "% full") or "-" },
    { "Props", c.frame and (c.frame .. ", props " .. (c.propsOut == "1" and "out" or "in")) or "-" },
  }
  if tonumber(c.dayD) == today() and c.dayLq then rows[#rows + 1] = { "Worst link", "LQ " .. c.dayLq .. "% (pack " .. c.dayLqN .. ")" } end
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
    text(92, y + (rh < 20 and 2 or 0), lw - 96, r[2], rh < 20 and F_S or F_B, r[1] == "Props" and c.frame == "Quad X" and C.info or C.text)
    if r[1] == "Props" and c.frame == "Quad X" then hit(8, y, lw - 8, rh, function() wgt.craftView = "props"; wgt.dirty = true end) end
  end
  local bwid = floor((lw - 20) / 2)
  button(12, H - 46 - 42, bwid, 32, "Trends", function() wgt.craftView = "trends"; wgt.dirty = true end, C.rule, C.text, F_S)
  button(20 + bwid, H - 46 - 42, bwid, 32, "Sensors", function()
    if st.link ~= "up" or st.armed then return end
    wgt.cal = { phase = "pick", ch = tonumber(c.lastMah), meter = wgt.inp.v and floor(wgt.inp.v * 100 + 0.5) / 100 }
    wgt.calRead(); wgt.dirty = true
  end, C.rule, function() return st.link == "up" and not st.armed and C.text or C.muted end, F_S)
  -- right: suggestions, then other known crafts
  local x, rw = lw + 8, W - lw - 12
  local y = y0
  local tips = craftTips(wgt)
  for _, t in ipairs(tips) do
    local h = 17 * math.ceil(#t[1] / 30) + 40
    if y + h > H - 50 then break end
    box(x, y, rw, h - 4, C.surface, 8)
    text(x + 8, y + 4, rw - 16, t[1], F_S, C.text)
    if t[2] then button(x + 8, y + h - 36, 100, 28, t[2], function() t[3](); wgt.dirty = true end, C.accent, C.dark) end
    if t[4] then
      button(x + rw - 98, y + h - 36, 90, 28, "Not now", function() c[t[4]] = t[5]; store.save(c.uid, c); wgt.dirty = true end, C.rule)
    end
    y = y + h
  end
  if #tips == 0 then text(x + 4, y + 4, rw - 8, "No suggestions for this craft.", F_S, C.muted); y = y + 26 end
  local others = knownCrafts()
  if #others > 0 and y + 40 < H - 50 then
    text(x + 4, y + 4, rw, "Known crafts", F_S, C.muted)
    y = y + 22
    for _, o in ipairs(others) do
      if y + 20 > H - 50 then break end
      local n = #hist(o, "hTime")
      text(x + 4, y, rw - 8, (o.name or "?") .. (n > 0 and (" - " .. n .. " packs") or ""), F_S,
        o.uid == c.uid and C.accent or C.text)
      y = y + 18
    end
  end
end

local function pageSwitches(wgt, W, H)
  local st = wgt.st
  local y0 = 38
  if not st.fc.ranges or #st.fc.ranges == 0 then
    text(10, y0, W - 20, st.link == "up" and "No modes read yet - the radio's switches:"
      or "Radio switches (modes appear when a craft connects)", F_S, C.muted)
    switchRows(4, y0 + 20, W - 8, H - 46 - y0 - 24, 2)
    return
  end
  text(10, y0, 140, "Mode", F_S, C.muted); text(160, y0, 80, "Switch", F_S, C.muted)
  text(250, y0, 140, "Range (us)", F_S, C.muted); text(W - 70, y0, 60, "Now", F_S, C.muted)
  local n = min(#st.fc.ranges, floor((H - 46 - y0 - 18) / 26))
  for k = 1, n do
    local r = st.fc.ranges[k]
    local y = y0 + 16 + (k - 1) * 26
    box(4, y, W - 8, 24, C.surface, 4)
    text(10, y + 2, 145, P.boxName(r.id) .. (r.logic == "AND" and " (AND)" or ""), F_B, C.text)
    text(160, y + 2, 85, auxName(r.aux), F_B, C.text)
    text(250, y + 4, 140, r.lo .. "-" .. r.hi, F_S, C.muted)
    -- position bar: the range in grey, where the channel is now as a white tick
    local bx, bw = 330, W - 420
    box(bx, y + 10, bw, 4, C.bg, 2)
    box(bx + floor((r.lo - 900) / 1200 * bw), y + 9, max(2, floor((r.hi - r.lo) / 1200 * bw)), 6, C.muted, 2)
    local tick = box(bx, y + 5, 2, 14, C.text)
    live(tick, "x", function() return bx + floor((min(2100, max(900, chUs(5 + r.aux))) - 900) / 1200 * bw) end)
    text(W - 70, y + 2, 64, function() return rangeOn(r) and "on" or "off" end, F_B + BOLD,
      function() return rangeOn(r) and C.accent or C.muted end)
  end
  if #st.fc.ranges > n then text(10, H - 46 - 16, W - 20, "+" .. (#st.fc.ranges - n) .. " more", F_S, C.muted) end
end

local function rangeLeft(m)
  if not m then return "" end
  if m <= 0 then return "At the edge of range" end
  if m >= 20 then return "Over 10x this distance left" end
  return string.format("About %.1fx this distance left", 10 ^ (m / 20))
end

-- ELRS module settings: pick → confirm → write → read back (disarmed only)
local function linkOverlay(wgt, W, H)
  local L, E = wgt.link, wgt.elrs
  if not L.phase or not E then return end
  if L.phase == "sim" then                              -- two deliberate taps: open, then pick
    cover(W, H, 32)
    box(24, 40, W - 48, H - 88, C.surface, 10)
    text(40, 50, W - 80, "Simulator", F_T, C.text)
    text(40, 84, W - 80, "USB: the radio module and gimbal LEDs turn off; plug in, pick USB Joystick. WiFi / Bluetooth: the ELRS module becomes the joystick. Stop is on FLY.", F_S, C.muted)
    local keys = { "usb" }
    for _, k in ipairs({ "wifi", "ble" }) do if E.f[k] then keys[#keys + 1] = k end end
    local bw2 = floor((W - 80 - (#keys - 1) * 12) / #keys)
    for n, k in ipairs(keys) do
      button(40 + (n - 1) * (bw2 + 12), H - 150, bw2, 44, k == "usb" and "USB cable" or SIMNAME[k], function()
        if wgt.st.link == "up" or wgt.st.armed then L.phase = nil; wgt.dirty = true return end   -- never takes a quad's link
        if k == "usb" then
          if usbStart() then modAt = -1e9; wgt.usbOwn = true; L.phase = nil; wgt.goPage("FLY") end
        elseif E.run(k, getTime() * 10) then L.phase = nil; wgt.goPage("FLY") end
      end, C.accent, C.dark)
    end
    button(40, H - 96, W - 80, 40, "Cancel", function() L.phase = nil; wgt.dirty = true end, C.rule)
    return
  end
  local f = E.f[L.key]
  if not f then L.phase = nil return end
  local what = L.key == "rate" and "Packet rate" or "TX power"
  local unit = L.key == "power" and " mW" or ""
  cover(W, H, 32)
  box(24, 40, W - 48, H - 88, C.surface, 10)
  local bx, by, bw = 40, H - 96, floor((W - 96) / 2)
  if L.phase == "pick" then
    text(40, 50, W - 80, what, F_T, C.text)
    local list = {}
    for k, o in ipairs(f.options) do if o ~= "" then list[#list + 1] = { k - 1, o } end end
    local cols = (#list > 9 and H < 300) and 4 or 3
    local cw = floor((W - 80 - (cols - 1) * 8) / cols)
    for n, o in ipairs(list) do
      if n > 12 then break end
      local x, y = 40 + ((n - 1) % cols) * (cw + 8), 84 + floor((n - 1) / cols) * 36
      local on = o[1] == f.value
      button(x, y, cw, 30, o[2] .. unit, function()
        if not on then L.pick, L.phase = o[1], "confirm"; wgt.dirty = true end
      end, on and C.accent or C.rule, on and C.dark or C.text, F_S)
    end
    button(bx, by + 8, W - 80, 36, "Cancel", function() L.phase = nil; wgt.dirty = true end, C.rule)
  elseif L.phase == "confirm" then
    text(40, 60, W - 80, what .. ": " .. (f.options[f.value + 1] or "?") .. unit .. "  to  " .. f.options[L.pick + 1] .. unit .. "?", F_T, C.text)
    text(40, 110, W - 80, L.key == "rate" and "The link drops for a moment while the quad follows. Disarmed only."
      or "Higher power reaches further and runs the module warmer. Disarmed only.", F_S, C.muted)
    button(bx, by, bw, 44, "Cancel", function() L.phase = nil; wgt.dirty = true end, C.rule)
    button(bx + bw + 16, by, bw, 44, "Change", function()
      if wgt.st.armed then L.phase, L.msg = "result", "Armed - nothing changed"; wgt.dirty = true return end
      if L.key == "rate" then wgt.quietUntil = getTime() + 400 end   -- the short drop is not a landing
      if E.set(L.key, L.pick, getTime() * 10) then L.phase = "busy" else L.phase, L.msg = "result", "Not a valid choice" end
      wgt.dirty = true
    end, C.accent, C.dark)
  elseif L.phase == "busy" then
    text(40, 100, W - 80, "Changing...", F_T, C.text, CENTER)
  elseif L.phase == "result" then
    text(40, 80, W - 80, L.msg or "", F_T, L.ok and C.text or C.errText)
    button(bx, by, W - 80, 44, "OK", function() L.phase = nil; wgt.dirty = true end, C.accent, C.dark)
  end
end

-- VTX (analog): band / channel / power from the FC's own VTX table, written the safe way
local function vtxOverlay(wgt, W, H)
  local U, t, v = wgt.vtxUi, wgt.vtxt, wgt.st.fc.vtx
  if not (U and U.phase and t and v) then return end
  cover(W, H, 32)
  box(12, 38, W - 24, H - 84, C.surface, 10)
  local x0, cw = 24, W - 48
  if U.phase == "busy" then text(x0, 100, cw, function() return (U.msg or "") .. "..." end, F_T, C.text, CENTER) return end
  if U.phase == "result" then
    text(x0, 80, cw, U.msg or "", F_T, U.ok and C.text or C.errText)
    button(x0, H - 92, cw, 40, "OK", function() wgt.vtxUi = nil; wgt.dirty = true end, C.accent, C.dark)
    return
  end
  local function freq(b, ch) local B = t.bands[b]; return B and B.freqs[ch] end
  local function lbl(b, ch, p)
    local B, P2 = t.bands[b], t.powers[p]
    return (B and B.letter or "?") .. ch .. " " .. (freq(b, ch) or "?") .. " - " .. (P2 and P2.label or "?") .. " mW"
  end
  text(x0, 44, cw, "Now " .. lbl(v.band, v.channel, v.power), F_S, C.muted)
  local function rowOf(y, n, label, key, name)
    local bw = min(48, floor((cw - (n - 1) * 6) / n))
    for k = 1, n do
      local on = U[key] == k
      button(x0 + (k - 1) * (bw + 6), y, bw, 30, name(k), function() U[key] = k; wgt.dirty = true end,
        on and C.accent or C.rule, on and C.dark or C.text, F_S)
    end
  end
  local g = H >= 300 and 36 or 33
  rowOf(62, #t.bands, "Band", "band", function(k) return t.bands[k].letter end)
  rowOf(62 + g, t.bands[U.band] and t.bands[U.band].count or 8, "Channel", "chan", function(k) return tostring(k) end)
  rowOf(62 + 2 * g, #t.powers, "Power", "power", function(k) return t.powers[k].label end)
  local f = freq(U.band, U.chan)
  local same = U.band == v.band and U.chan == v.channel and U.power == v.power
  text(x0, 64 + 3 * g, cw, f and (f > 0 and ("Send " .. lbl(U.band, U.chan, U.power) .. "?  Check nobody else flies on it.")
    or "This channel is empty in the VTX table") or "", F_S, C.text)
  local bw2 = floor((cw - 12) / 2)
  local byy = H >= 300 and H - 92 or H - 86
  button(x0, byy, bw2, 36, "Cancel", function() wgt.vtxUi = nil; wgt.dirty = true end, C.rule)
  local can = f and f > 0 and not same
  button(x0 + bw2 + 12, byy, bw2, 36, "Send", function()
    if not can then return end
    local idx, pw, b0, c0 = (U.band - 1) * 8 + (U.chan - 1), U.power, U.band, U.chan
    U.phase, U.msg = "busy", "Checking disarmed"
    safeWrite(wgt, { read = 88, parse = function(b) local x = P.vtx(b); return x and x.band and x.kind == "analog" and x end,
      write = 89, name = "VTX",
      payload = function(o) return { idx % 256, floor(idx / 256), pw, o.pit and 1 or 0 } end,
      verify = function(o) return o.band == b0 and o.channel == c0 and o.power == pw end },
      function(ok, msg)
        U.ok, U.msg, U.phase = ok, msg, "result"
        if ok then wgt.st.fc.vtx.band, wgt.st.fc.vtx.channel, wgt.st.fc.vtx.power = b0, c0, pw end
        wgt.dirty = true
      end, function(m) U.msg = m end)
    wgt.dirty = true
  end, can and C.accent or C.rule, can and C.dark or C.muted)
end

local function pageLink(wgt, W, H)
  local i = setmetatable({}, { __index = function(_, k) return wgt.inp[k] end })
  local st = wgt.st
  local y0 = 38
  local lw = floor(W * 0.5) - 6
  box(4, y0, lw, 92, C.surface, 8)
  text(12, y0 + 4, 200, "Link margin", F_S, C.muted)
  text(12, y0 + 20, lw - 16, function() local m = margin(i); return m and string.format("%+d dB", m) or "-" end, F_V,
    function() local m = margin(i); return m and m < 5 and C.errText or m and m < 10 and C.warn or C.text end)
  text(12, y0 + 56, lw - 16, function() return rangeLeft(margin(i)) end, F_S, C.text)
  text(12, y0 + 72, lw - 16, function()
    local f = i.rate and FLOOR[i.rate]
    return f and ("above the " .. f .. " dBm floor of " .. i.rate) or "rate unknown"
  end, F_S, C.muted)
  local rows = {
    { "LQ", function() return i.lq and (floor(i.lq) .. " %") or "-" end },
    { "RSSI 1 / 2", function() if not (i.rss1 or i.rss2) then return "-" end
      return (i.rss1 and floor(i.rss1) or "-") .. " / " .. (i.rss2 and floor(i.rss2) or "-") .. " dBm" end },
    { "SNR", function() return i.snr and (floor(i.snr) .. " dB") or "-" end },
    { "TX power now", function() return i.pwr and (floor(i.pwr) .. " mW") or "-" end },
  }
  for k, r in ipairs(rows) do
    local y = y0 + 100 + (k - 1) * 24
    text(12, y, 110, r[1], F_S, C.muted)
    text(120, y - 2, lw - 120, r[2], F_B, C.text)
  end
  -- right: the module's own settings
  local rx, rw = lw + 12, W - lw - 16
  box(rx, y0, rw, H - 46 - y0 - 4, C.surface, 8)
  text(rx + 8, y0 + 4, rw - 16, "ELRS module", F_S, C.muted)
  local E = wgt.elrs
  for k, key in ipairs({ "rate", "power" }) do
    local y = y0 + 24 + (k - 1) * 42
    button(rx + 8, y, rw - 16, 36, "", function()
      local f = E and E.f[key]
      if f and not st.armed then wgt.link.key, wgt.link.phase = key, "pick"; wgt.dirty = true end
    end, C.rule)
    text(rx + 16, y + 9, 100, key == "rate" and "Packet rate" or "TX power", F_S, C.muted)
    text(rx + 100, y + 8, rw - 130, function()
      local f = E and E.f[key]
      return f and f.options[(f.value or 0) + 1] and (f.options[f.value + 1] .. (key == "power" and " mW" or "")) or "-"
    end, F_B, C.text, RIGHT)
    icon(rx + rw - 28, y + 11, "chev_w")
  end
  text(rx + 8, y0 + 114, rw - 16, function()
    if st.armed then return "Armed - change it after landing" end
    if not E then return "" end
    if E.state == "failed" then return "The module did not answer. Use the ELRS Lua." end
    if E.state ~= "done" then return "Reading the module..." end
    if not (E.f.rate or E.f.power) then return "Not found on this module. Use the ELRS Lua." end
    return "Other ELRS settings: ELRS Lua."
  end, F_S, function() return E and E.state == "failed" and C.warn or C.muted end)
  -- VTX on the quad
  local vy = min(y0 + 160, H - 46 - 4 - 42)
  if st.link ~= "up" and not st.armed and (not wgt.usbSim or wgt.usbOwn) then
    if H >= 300 then text(rx + 8, vy - 16, rw - 16, "No quad linked", F_S, C.muted) end
    button(rx + 8, vy, rw - 16, 36, "", function()
      if E and (E.state == "done" or E.state == "failed" or wgt.usbOwn) and not st.armed and st.link ~= "up" and not simKind(wgt) then
        wgt.link.phase = "sim"; wgt.dirty = true
      end
    end, C.rule)
    text(rx + 16, vy + 9, rw - 50, function()
      local sk = simKind(wgt)
      return sk and ((sk == "usb" and "USB" or SIMNAME[sk]) .. " sim on - Stop on FLY") or "Simulator"
    end, F_S, C.text)
    icon(rx + rw - 28, vy + 11, "chev_w")
    return
  end
  if H >= 300 then text(rx + 8, vy - 16, rw - 16, "VTX on the quad", F_S, C.muted) end
  button(rx + 8, vy, rw - 16, 36, "", function()
    local v, t = st.fc.vtx, wgt.vtxt
    if st.armed or not (v and v.kind == "analog" and t and t.ok) then return end
    wgt.vtxUi = { phase = "pick", band = v.band, chan = v.channel, power = v.power }; wgt.dirty = true
  end, C.rule)
  text(rx + 16, vy + 9, rw - 50, function()
    local v, t = st.fc.vtx, wgt.vtxt
    if not v or not v.kind then return st.link == "up" and "No VTX found" or "Connect the quad" end
    if v.kind == "digital" then return "Digital: set it in the goggles" end
    if not (t and t.ok) then return t and t.bad and "VTX table unreadable: read-only" or "Reading the VTX table..." end
    local B, Pw = t.bands[v.band], t.powers[v.power]
    return "VTX  " .. (B and B.letter or "?") .. v.channel .. "  " .. (B and B.freqs[v.channel] or "?") .. "  " .. (Pw and Pw.label or "?") .. " mW"
  end, F_S, C.text)
  icon(rx + rw - 28, vy + 11, "chev_w")
end

---------------------------------------------------------------- TUNE
-- reads 111 (+140) when TUNE opens on a connected, disarmed craft; every write goes through T.writer
local function tuneRead(wgt)
  local tu, st = wgt.tune, wgt.st
  if tu.asked or st.link ~= "up" or st.armed or st.reading then return end
  tu.asked = true
  local api = st.fc.api and st.fc.api.v
  wgt.msp.request(150, nil, function(b)
    local s2 = b and P.statusEx(b, api)
    if s2 then st.fc.status = s2; wgt.dirty = true end
  end)
  wgt.msp.request(111, nil, function(b)
    tu.rates = T.rates(b, api)
    tu.redit = tu.rates and T.copy(b)
    wgt.dirty = true
    if api and api >= 1.44 then
      wgt.msp.request(140, nil, function(b2)
        tu.simple = T.simple(b2, api)
        tu.sedit = tu.simple and T.copy(b2)
        wgt.dirty = true
      end)
    end
  end)
end

local function tuneSet(wgt, phase, msg) wgt.tune.phase, wgt.tune.msg = phase, msg; wgt.dirty = true end

-- what Save writes for the open view: { read, write, old, new, name }
local function tuneJob(wgt)
  local tu = wgt.tune
  if tu.view == "PIDS" then
    return tu.simple and { read = 140, write = 141, old = tu.simple.bytes, new = tu.sedit, name = "PIDs" }
  end
  return tu.rates and { read = 111, write = 204, old = tu.rates.bytes, new = tu.redit, name = "rates" }
end
local function tuneChanges(wgt)
  local n = 0
  for _, v in ipairs({ "RATES", "PIDS" }) do
    local o = wgt.tune.view; wgt.tune.view = v
    local j = tuneJob(wgt); if j then n = n + T.diff(j.old, j.new) end
    wgt.tune.view = o
  end
  return n
end

local function tuneWrite(wgt, job)
  local st, tu = wgt.st, wgt.tune
  local uid = st.craft and st.craft.uid or "unknown"
  if not job.restore then store.save(uid .. "-bak-" .. job.read, { hex = T.hex(job.old) }) end  -- backup first
  tu.lastRead, tu.noRestore = job.read, nil
  tuneSet(wgt, "busy", "Checking disarmed")
  wgt.writer.run(job.read, job.write, job.new, function(ok, msg, back)
    if ok then
      st.snap(job.read, back)
      tu.asked = false; tu.rates, tu.simple = nil, nil    -- show what the FC holds now
      tuneRead(wgt)
    end
    tu.ok = ok
    tuneSet(wgt, "result", msg)
  end, function(stepName) tu.msg = stepName end)
end

-- switch PID or rate profile: disarmed check → MSP_SELECT_SETTING → EEPROM → read back (rule 1)
local function profileSwitch(wgt, kind, n)
  local st, tu, m = wgt.st, wgt.tune, wgt.msp
  local api = st.fc.api and st.fc.api.v
  local was = st.fc.status and (kind == "pid" and st.fc.status.pidProfile or st.fc.status.rateProfile)
  local label = (kind == "pid" and "PID" or "Rate") .. " profile "
  local function done(ok, msg) tu.ok, tu.noRestore = ok, true; tuneSet(wgt, "result", msg) end
  tu.prevProfile = { kind, was }
  tuneSet(wgt, "busy", "Checking disarmed")
  m.request(150, nil, function(b)
    local s0 = b and P.statusEx(b, api)
    if not s0 then return done(false, "No answer from the FC") end
    if s0.armed then return done(false, "Armed - nothing changed") end
    tu.msg = "Switching"
    m.request(210, { kind == "pid" and (n - 1) or (n - 1 + 128) }, function(_, err)
      if err then return done(false, "The FC refused the switch") end
      tu.msg = "Saving"
      m.request(250, nil, function(_, err2)
        if err2 then return done(false, "Not saved to EEPROM") end
        m.request(150, nil, function(b2)
          local s2 = b2 and P.statusEx(b2, api)
          if s2 then st.fc.status = s2 end
          local now = s2 and (kind == "pid" and s2.pidProfile or s2.rateProfile)
          tu.asked = false; tu.rates, tu.simple = nil, nil              -- read the new profile's values
          if now == n then done(true, label .. n .. " (was " .. (was or "?") .. ")")
          else done(false, "Read back shows profile " .. tostring(now)) end
        end)
      end, true)
    end, true)
  end)
end

local function pageTune(wgt, W, H)
  local tu, st = wgt.tune, wgt.st
  local y0 = 38
  local locked = function() return st.armed or st.link ~= "up" end
  -- top bar: view switch left, Revert / Save right
  for k, v in ipairs({ { "RATES", "Rates" }, { "PIDS", "PIDs" } }) do
    local on = tu.view == v[1]
    button(4 + (k - 1) * 84, y0, 80, 32, v[2], function() tu.view = v[1]; wgt.dirty = true end,
      on and C.rule or C.surface, on and C.text or C.muted)
  end
  local job = tuneJob(wgt)
  local function changes() return job and T.diff(job.old, job.new) or 0 end
  local writable = job and ((tu.view == "PIDS" and tu.simple.writable and tu.simple.on) or (tu.view == "RATES" and tu.rates.writable))
  if writable then
    button(W - 214, y0, 90, 32, "Revert", function()
      if changes() > 0 then
        if tu.view == "PIDS" then tu.sedit = T.copy(tu.simple.bytes) else tu.redit = T.copy(tu.rates.bytes) end
        wgt.dirty = true
      end
    end)
    button(W - 120, y0, 116, 32, function() local n = changes(); return n > 0 and ("Save " .. n) or "Save" end, function()
      if changes() > 0 and not locked() then tuneSet(wgt, "confirm") end
    end, C.accent, C.dark)
  end
  -- profile: which one the FC flies now; tap to switch (disarmed, nothing unsaved)
  local pkind = tu.view == "PIDS" and "pid" or "rate"
  button(172, y0, 90, 32, function()
    if st.armed then return "Locked" end
    local s2 = st.fc.status
    local n = s2 and (pkind == "pid" and s2.pidProfile or s2.rateProfile)
    return n and ((pkind == "pid" and "PID " or "Rate ") .. n) or "Profile"
  end, function()
    if locked() or not st.fc.status or tuneChanges(wgt) > 0 then return end
    tu.pick = pkind; tuneSet(wgt, "profile")
  end, C.surface, C.text, F_S)

  local top = y0 + 40
  if st.link ~= "up" and not job then
    text(8, top + 8, W - 16, "Connect a craft (battery in, link up) to read its rates and PIDs.", F_B, C.muted)
    return
  end
  if not job then
    local old = tu.view == "PIDS" and st.fc.api and st.fc.api.v < 1.44
    text(8, top + 8, W - 16, old and "PIDs here need Betaflight 4.3 or newer." or "Reading from the FC...", F_B, C.muted)
    return
  end
  if not writable then
    local why = tu.view == "PIDS" and not tu.simple.on and "Simplified tuning is off on this craft: read-only here."
      or "Read-only: this Betaflight version is not checked yet."
    text(8, H - 64, W - 16, why, F_S, C.muted)
  end

  if tu.view == "RATES" then
    local r, b = tu.rates, tu.redit
    text(W - 150, top - 4, 144, r.type, F_S, C.muted, RIGHT)
    local cx, cw = 64, 78
    local rh = min(38, floor((H - 46 - top - 18 - 12 - 40) / 3))
    for c = 1, 3 do text(cx + (c - 1) * (cw + 4), top, cw, r.cols[c][1], F_S, C.muted, CENTER) end
    for a, name in ipairs({ "Roll", "Pitch", "Yaw" }) do
      local y = top + 18 + (a - 1) * (rh + 4)
      text(8, y + 9, 54, name, F_B, C.text)
      for c = 1, 3 do
        local x = cx + (c - 1) * (cw + 4)
        local function sel() return tu.sel[1] == a and tu.sel[2] == c end
        box(x - 2, y - 2, cw + 4, rh + 4, function() return sel() and C.accent or C.bg end, 8)
        box(x, y, cw, rh, function()
          return b[T.byte(a, c)] ~= r.bytes[T.byte(a, c)] and C.rule or C.surface
        end, 6)
        text(x, y + 7, cw, function() return tostring(r.cols[c][2](b[T.byte(a, c)])) end, F_B + BOLD, C.text, CENTER)
        hit(x, y, cw, rh, function() tu.sel = { a, c } end, true)
      end
    end
    -- curve of the selected axis (ACTUAL only): deg/s against stick, both halves
    local gx, gy, gw, gh = 318, top + 18, W - 326, 3 * (rh + 4) - 4
    box(gx, gy, gw, gh, C.surface, 6)
    box(gx + floor(gw / 2), gy + 4, 1, gh - 8, C.rule)
    box(gx + 4, gy + floor(gh / 2), gw - 8, 1, C.rule)
    if r.type == "ACTUAL" then
      local N = 25
      for k = 0, N - 1 do
        local xs = -1 + 2 * k / (N - 1)
        local px = gx + 4 + floor(k * (gw - 12) / (N - 1))
        local dot = box(px, gy, 3, 3, C.accent, 1)
        live(dot, "y", function()
          local top2 = max(200, b[T.AXES[tu.sel[1]][3]] * 10)
          return gy + floor(gh / 2 - T.actual(b, tu.sel[1], xs) / top2 * (gh / 2 - 6)) - 1
        end)
      end
      text(gx + 4, gy + 2, gw - 8, function() return ({ "Roll", "Pitch", "Yaw" })[tu.sel[1]] .. " " .. (b[T.AXES[tu.sel[1]][3]] * 10) .. "°/s" end, F_S, C.muted)
    end
    -- edit bar: − value +
    if writable then
      local ey = top + 18 + 3 * (rh + 4) + 2
      local eh = min(40, H - 46 - ey - 4)
      local function bump(d)
        if locked() then return end
        local c = r.cols[tu.sel[2]]
        local i = T.byte(tu.sel[1], tu.sel[2])
        b[i] = max(c[3], min(c[4], b[i] + d))
      end
      tu.bump = bump
      button(8, ey, 70, eh, "-", function() bump(-1) end)
      text(84, ey + (eh > 34 and 2 or -2), 150, function() return r.cols[tu.sel[2]][1] .. " " .. ({ "roll", "pitch", "yaw" })[tu.sel[1]] end, F_S, C.muted, CENTER)
      text(84, ey + (eh > 34 and 16 or 10), 150, function() return tostring(r.cols[tu.sel[2]][2](b[T.byte(tu.sel[1], tu.sel[2])])) end, F_B + BOLD, C.text, CENTER)
      button(240, ey, 70, eh, "+", function() bump(1) end)
    end
  else
    local b = tu.sedit
    local ph = min(33, floor((H - 46 - top) / #T.SIMPLE))
    for k, f in ipairs(T.SIMPLE) do
      local y = top + (k - 1) * ph
      local ty = y + floor((ph - 3 - 20) / 2)
      box(4, y, W - 8, ph - 3, C.surface, 4)
      text(12, ty, 220, f[1], F_B, C.text)
      text(W - 200, ty, 70, function() return string.format("%.2f", b[f[2]] / 100) end, F_B + BOLD,
        function() return b[f[2]] ~= tu.simple.bytes[f[2]] and C.accent or C.text end, CENTER)
      if writable then
        local function bump(d) if not locked() then b[f[2]] = max(0, min(200, b[f[2]] + d)) end end
        button(W - 270, y + 1, 60, ph - 5, "-", function() bump(-5) end, C.rule)
        button(W - 124, y + 1, 60, ph - 5, "+", function() bump(5) end, C.rule)
      end
    end
  end
end

-- overlays: confirm, busy, result, leave-with-changes
local function tuneOverlay(wgt, W, H)
  local tu = wgt.tune
  if not tu.phase then return end
  local job = tu.restoreJob or tuneJob(wgt)
  cover(W, H, 32)
  box(24, 56, W - 48, H - 112, C.surface, 10)
  local name = wgt.st.craft and wgt.st.craft.name or "the FC"
  local bx, by, bw = 40, H - 112, floor((W - 96) / 2)
  if tu.phase == "confirm" then
    local what = job.restore and ("Put the previous " .. job.name .. " back on " .. name .. "?")
      or ("Write " .. T.diff(job.old, job.new) .. (T.diff(job.old, job.new) == 1 and " change" or " changes") .. " to the " .. job.name .. " of " .. name .. "?")
    text(40, 70, W - 80, what, F_T, C.text)
    text(40, 140, W - 80, "Disarmed is checked first. Old values are backed up; Restore puts them back.", F_S, C.muted)
    button(bx, by, bw, 44, "Cancel", function() tu.restoreJob = nil; tuneSet(wgt, nil) end, C.rule)
    button(bx + bw + 16, by, bw, 44, job.restore and "Restore" or "Write", function()
      tu.restoreJob = nil; tuneWrite(wgt, job)
    end, C.accent, C.dark)
  elseif tu.phase == "profile" then
    local s2 = wgt.st.fc.status or {}
    local pid = tu.pick == "pid"
    local count = min(8, pid and (s2.pidCount or 4) or (s2.rateCount or 4))
    local now = pid and s2.pidProfile or s2.rateProfile
    text(40, 70, W - 80, (pid and "PID" or "Rate") .. " profile for " .. name, F_T, C.text)
    text(40, 104, W - 80, "The FC switches and saves it. Disarmed is checked first.", F_S, C.muted)
    local cw = floor((W - 80 - (count - 1) * 8) / count)
    for k = 1, count do
      button(40 + (k - 1) * (cw + 8), H >= 300 and 132 or 120, cw, H >= 300 and 48 or 34, tostring(k), function()
        if k ~= now then profileSwitch(wgt, tu.pick, k) end
      end, k == now and C.accent or C.rule, k == now and C.dark or C.text)
    end
    button(bx, by, bw, 44, "Cancel", function() tuneSet(wgt, nil) end, C.rule)
  elseif tu.phase == "busy" then
    text(40, 90, W - 80, function() return (tu.msg or "") .. "..." end, F_T, C.text, CENTER)
    text(40, 140, W - 80, "Keep the craft disarmed and the link up.", F_S, C.muted, CENTER)
  elseif tu.phase == "result" then
    text(40, 80, W - 80, (tu.ok and "OK - " or "Not saved - ") .. (tu.msg or ""), F_T, tu.ok and C.text or C.errText)
    local uid = wgt.st.craft and wgt.st.craft.uid or "unknown"
    local read = tu.lastRead or (tu.view == "PIDS" and 140 or 111)
    local bak = not tu.noRestore and store.load(uid .. "-bak-" .. read)
    button(bx, by, bw, 44, "OK", function() tu.noRestore = nil; tuneSet(wgt, nil) end, C.accent, C.dark)
    if bak and bak.hex then
      button(bx + bw + 16, by, bw, 44, "Restore previous", function()
        tu.restoreJob = { read = read, write = read == 140 and 141 or 204, new = T.unhex(bak.hex),
          old = {}, name = read == 140 and "PIDs" or "rates", restore = true }
        tuneSet(wgt, "confirm")
      end, C.rule)
    end
  elseif tu.phase == "leave" then
    text(40, 80, W - 80, tuneChanges(wgt) .. (tuneChanges(wgt) == 1 and " change" or " changes") .. " not saved.", F_T, C.text)
    local w3 = floor((W - 112) / 3)
    button(40, by, w3, 44, "Stay", function() tuneSet(wgt, nil) end, C.rule)
    button(56 + w3, by, w3, 44, "Discard", function()
      if tu.rates then tu.redit = T.copy(tu.rates.bytes) end
      if tu.simple then tu.sedit = T.copy(tu.simple.bytes) end
      local to = tu.leaveTo; tuneSet(wgt, nil); wgt.goPage(to)
    end, C.rule)
    button(72 + 2 * w3, by, w3, 44, "Save", function() tuneSet(wgt, "confirm") end, C.accent, C.dark)
  end
end

---------------------------------------------------------------- pack summary

-- one small chart: dots per 2 s point, gaps where disarmed; y from lo..hi
local function chart(x, y, w, h, line, idx, lo, hi, title, col, fmt)
  box(x, y, w, h, C.surface, 4)
  local tMax, low = 1, nil
  for _, p in ipairs(line) do tMax = max(tMax, p[1]); if p[idx] then low = min(low or 1e9, p[idx]) end end
  text(x + 4, y + 1, w - 8, title .. (low and (" - low " .. string.format(fmt, low)) or ""), F_S, C.muted)
  local step = max(1, math.ceil(#line / 48))         -- ~48 points: the shape, not lab precision
  for k = 1, #line, step do
    local p = line[k]
    local v = p[idx]
    if v then
      local py = y + h - 3 - floor((min(hi, max(lo, v)) - lo) / (hi - lo) * (h - 18))
      local px = x + 2 + floor(p[1] / tMax * (w - 6))
      K.later[#K.later + 1] = function() box(px, py, 3, 3, col, 1) end   -- drawn a few per refresh (CPU limit)
    end
  end
end

local function pageSummary(wgt, W, H, S)
  local st = wgt.st
  local c = st.craft
  text(8, 38, 300, "Pack summary - " .. S.arms .. (S.arms == 1 and " arm" or " arms"), F_B + BOLD, C.text)
  button(W - 100, 36, 96, 30, "Close", function() wgt.closeSummary() end, C.rule)
  local times = hist(c, "hTime")
  local avgT = #times >= 3 and FL.median(times)
  local tiles = {
    { "Fly time", fmtTime(S.time), avgT and ("usual " .. fmtTime(avgT)) or "" },
    { "Used mAh", S.mah and tostring(S.mah) or "-", S.mah and S.pctCap and (S.pctCap .. "% of " .. wgt.cap) or (S.mah and "" or "no current sensor") },
    { "Min battery", S.vLoadMin and string.format("%.2f V", S.vLoadMin) or "-", S.restAfter and string.format("rest %.2f", S.restAfter) or "per cell" },
    { "Max current", S.aPeak and (floor(S.aPeak + 0.5) .. " A") or "-", S.aAvg and ("avg " .. floor(S.aAvg + 0.5) .. " A") or "" },
  }
  local tw = floor((W - 8 - 12) / 4)
  local th = H >= 300 and 54 or 48
  local cy = 72 + th + 4                       -- charts start
  local iy = H - 46 - 22                       -- info line
  local ch1 = floor((iy - 4 - cy) * 0.55)
  for k, t in ipairs(tiles) do
    local x = 4 + (k - 1) * (tw + 4)
    box(x, 72, tw, th, C.surface, 6)
    text(x + 6, 73, tw - 8, t[1], F_S, C.muted)
    text(x + 6, 86, tw - 8, t[2], F_B + BOLD, C.text)
    text(x + 6, 72 + th - 18, tw - 8, t[3], F_S, C.muted)
  end
  -- two charts sharing time (never one chart with two scales)
  chart(4, cy, 232, ch1, S.line, 2, 3.0, 4.35, "V/cell", C.accent, "%.2f")
  chart(4, cy + ch1 + 4, 232, iy - 4 - cy - ch1 - 4, S.line, 3, 0, 100, "LQ %", C.info, "%d")
  -- right: health first, then what the data says
  local lines = {}
  for _, h in ipairs(S.health) do
    lines[#lines + 1] = { h[2], h[1] == 3 and C.errText or h[1] == 2 and C.warn or C.text, h[1] == 3 and "tri_r" or h[1] == 2 and "tri_o" or "check_w" }
  end
  if #lines == 0 then lines[1] = { "Pack looks normal", C.text, "check_g" } end
  if S.punch > 0 then lines[#lines + 1] = { S.punch .. " punch-outs, " .. S.above80 .. "% of time above 80%", C.text } end
  if S.capEst then lines[#lines + 1] = { "Pack holds ~" .. S.capEst .. " mAh (from voltage)", C.text } end
  if S.minMargin and S.minMargin < 10 then
    lines[#lines + 1] = { string.format("Margin fell to %+d dB: a lower packet rate reaches further", S.minMargin), C.warn }
  end
  local y = cy + 2
  for k = 1, #lines do
    local h = 17 * math.ceil(#lines[k][1] / 31) + 3      -- about 31 small characters per line here
    if y + h > iy then break end                        -- health lines come first, so they always fit
    if lines[k][3] then icon(242, y + 2, lines[k][3]) end
    text(260, y, W - 266, lines[k][1], F_S, lines[k][2])
    y = y + h
  end
  local info = {}
  if S.hover then info[#info + 1] = "Hover " .. S.hover .. "%" end
  if S.stick then info[#info + 1] = "stick used: roll " .. S.stick[1] .. "%, pitch " .. S.stick[2] .. "%, yaw " .. S.stick[3] .. "%" end
  if #info > 0 then text(8, iy + 2, W - 16, table.concat(info, " - "), F_S, C.muted) end
end

---------------------------------------------------------------- armed picture (opt-in; approved exception to rule 3)
local picCache = {}
local function picFile(name)
  if picCache[name] == nil then
    picCache[name] = false
    for _, f in ipairs({ name .. ".png", name .. ".jpg", "all.png", "all.jpg" }) do
      local h = io.open(DIR .. "img/armed/" .. f, "r")
      if h then io.close(h); picCache[name] = DIR .. "img/armed/" .. f; break end
    end
  end
  return picCache[name] or nil
end

-- picture shows only while armed, linked, above the FC minimum, until tapped away (back after the next arm)
local function picMode(wgt)
  local st, i = wgt.st, wgt.inp
  if wgt.options.ArmedPic ~= 1 or wgt.page ~= "FLY" or not st.armed or st.link ~= "up" or wgt.picOff then return nil end
  local c = st.craft
  local cells = c and c.cells or (i.v and i.v > 0 and floor(i.v / 4.35) + 1)
  local bc = st.fc.battery
  if cells and i.v and i.v / cells < ((bc and bc.min) or 3.3) then return nil end     -- LAND NOW: back to FLY
  return picFile(c and c.name or "all")
end

local function pagePicture(wgt, W, H, file)
  local i = setmetatable({}, { __index = function(_, k) return wgt.inp[k] end })
  lvgl.image({ x = 0, y = 36, w = W, h = H - 36, file = file, fill = true })
  box(0, 0, W, 36, C.bg)
  box(4, 4, 96, 28, C.ok, 6)
  text(4, 8, 96, "ARMED", F_B + BOLD, C.okInk, CENTER)
  text(110, 6, 80, function() local t = model.getTimer and model.getTimer(0); return fmtTime(t and t.value) end, F_B + BOLD, C.text)
  text(200, 6, 120, function() return i.v and string.format("%.2fV", i.v) or "-" end, F_B + BOLD, C.text)
  text(W - 130, 6, 124, function() return i.lq and ("LQ " .. floor(i.lq) .. "%") or "" end, F_B + BOLD,
    function() return i.lq and i.lq < 80 and C.warn or C.text end, RIGHT)
  hit(0, 0, W, H, function() wgt.picOff = true; wgt.dirty = true end)
end

local function pageSoon(wgt, W, H, name)
  box(4, 40, W - 8, H - 90, C.surface, 8)
  text(12, 52, W - 24, name .. " comes in the next build.", F_B, C.muted)
end

---------------------------------------------------------------- build / refresh
local function build(wgt)
  local W, H = LCD_W, LCD_H
  lvgl.clear()
  K = { live = {}, hits = {}, later = {}, fast = {} }
  box(0, 0, W, H, C.bg)
  local titles = { TUNE = "Tune", LINK = "Link", SWITCHES = "Switches", CRAFT = "Craft" }
  header(wgt, W, titles[wgt.page])
  local S = wgt.page == "FLY" and wgt.sumOpen and wgt.summary()
  local pic = picMode(wgt)
  if pic then pagePicture(wgt, W, H, pic)
    K.flash = lvgl.rectangle({ x = 0, y = 0, w = 10, h = 10, filled = false, thickness = 2, color = C.info, rounded = 8 })
  K.ring = lvgl.rectangle({ x = 0, y = 0, w = 10, h = 10, filled = false, thickness = 3, color = C.info, rounded = 8 }); K.ring:hide()
    K.flash:hide()
    wgt.dirty = false
    return
  elseif S then pageSummary(wgt, W, H, S)
  elseif wgt.page == "FLY" then pageFly(wgt, W, H)
  elseif wgt.page == "CRAFT" then pageCraft(wgt, W, H)
  elseif wgt.page == "SWITCHES" then pageSwitches(wgt, W, H)
  elseif wgt.page == "LINK" then pageLink(wgt, W, H)
  elseif wgt.page == "TUNE" then pageTune(wgt, W, H)
  else pageSoon(wgt, W, H, wgt.page) end
  tabs(wgt, W, H)
  if wgt.page == "TUNE" then tuneOverlay(wgt, W, H) end
  if wgt.page == "LINK" then linkOverlay(wgt, W, H); vtxOverlay(wgt, W, H) end
  if wgt.page == "CRAFT" then calOverlay(wgt, W, H) end
  if lvgl.isFullScreen and not lvgl.isFullScreen() then           -- touch is off until the user opens full screen
    local y = wgt.st.armed and H - 46 or 33                          -- armed: keep the flight data, cover only the tabs
    cover(W, H, y)
    if not wgt.st.armed then
      text(0, floor(H / 2) - 40, W, "Touch and hold here", F_T, C.text, CENTER)
      text(0, floor(H / 2) - 6, W, "(if a menu opens: Full screen)", F_B, C.muted, CENTER)
      text(0, floor(H / 2) + 26, W, "Long RTN, or a short MDL / SYS / TELE: back to EdgeTX", F_S, C.muted, CENTER)
    else
      text(0, H - 34, W, "Touch and hold, then Full screen, to use the tabs", F_S, C.muted, CENTER)
    end
  end
  K.flash = lvgl.rectangle({ x = 0, y = 0, w = 10, h = 10, filled = false, thickness = 2, color = C.info, rounded = 8 })
  K.ring = lvgl.rectangle({ x = 0, y = 0, w = 10, h = 10, filled = false, thickness = 3, color = C.info, rounded = 8 }); K.ring:hide()
  K.flash:hide()
  wgt.dirty = false
end

-- both RF modules off: a sim model (checked every 2 s; the model can change under the widget)
local function memoModOff()
  local t = getTime()
  if t - modAt < 200 then return modOff end
  modAt = t
  local g = model.getModule
  local a, b = g and g(0), g and g(1)
  modOff = g ~= nil and (not a or (a.Type or 0) == 0) and (not b or (b.Type or 0) == 0)
  return modOff
end

-- USB sim: internal module off + gimbal LEDs off, saved first so Stop (even after a power cycle) puts
-- them back. Restore file: "model|Type,subType,modelId,firstChannel,channelsCount|LED SF indices"
local USBF = DIR .. "usbsim.txt"
local RGB_SF = FUNC_SET_SCREEN and FUNC_SET_SCREEN + 2          -- FUNC_RGB_LED has no Lua constant
local function modelName() local i = model.getInfo and model.getInfo(); return i and i.name or "" end
usbSaved = function()
  local f = io.open(USBF, "r"); if not f then return end
  local s = io.read(f, 200) or ""; io.close(f)
  local name, m, sf = string.match(s, "^(.-)|([%d,%-]+)|([%d,]*)$")
  if not name or name ~= modelName() then return end
  local v = {}
  for n in string.gmatch(m, "[%-%d]+") do v[#v + 1] = tonumber(n) end
  if #v ~= 5 then return end
  local idx = {}
  for n in string.gmatch(sf, "%d+") do idx[#idx + 1] = tonumber(n) end
  return v, idx
end
local function ledsOff()
  if not setRGBLedColor then return end
  for i = 0, 63 do if setRGBLedColor(i, 0, 0, 0) == false then break end end
  if applyRGBLedColors then applyRGBLedColors() end
end
usbStart = function()
  local m = model.getModule and model.getModule(0)
  if not m or (m.Type or 0) == 0 or not model.setModule then return false end
  local idx = {}
  for i = 0, 63 do
    local cf = model.getCustomFunction(i)
    if not cf then break end
    if cf.func == RGB_SF and cf.active == 1 then idx[#idx + 1] = i end
  end
  local f = io.open(USBF, "w"); if not f then return false end          -- nothing changes unless saved
  io.write(f, modelName(), "|", table.concat({ m.Type, m.subType or 0, m.modelId or 0, m.firstChannel or 0, m.channelsCount or 16 }, ","),
    "|", table.concat(idx, ","))
  io.close(f)
  if not usbSaved() then return false end
  model.setModule(0, { Type = 0 })
  for _, i in ipairs(idx) do
    local cf = model.getCustomFunction(i); cf.active = 0; model.setCustomFunction(i, cf)
  end
  ledsOff()
  return true
end
usbStop = function()
  local v, idx = usbSaved()
  if not v then return end
  model.setModule(0, { Type = v[1] })                    -- Type first: it resets the other fields
  model.setModule(0, { subType = v[2], modelId = v[3], firstChannel = v[4], channelsCount = v[5] })
  for _, i in ipairs(idx) do
    local cf = model.getCustomFunction(i)
    if cf and cf.func == RGB_SF then cf.active = 1; model.setCustomFunction(i, cf) end
  end
  local f = io.open(USBF, "w"); if f then io.close(f) end           -- emptied: no restore pending
end

local function tick(wgt)
  wgt.now = getTime()
  wgt.inp = readInputs(wgt)
  local i0 = wgt.inp
  if wgt.now < (wgt.quietUntil or 0) then i0.link = true end     -- packet rate change: the short drop is expected
  if wgt.page == "TUNE" and wgt.tune then tuneRead(wgt) end
  if wgt.demo then wgt.demo.state(wgt) end
  if i0.link and i0.rssi and i0.rssi > -130 then wgt.lastRssi = i0.rssi end
  -- GPS: keep the last fix (age shown when the link is lost) and the distance from where it armed
  local g = i0.gps
  if i0.link and g then
    if not wgt.st.armed then wgt.armSpot = { g.lat, g.lon } end
    local d
    if wgt.armSpot then
      local dy = (g.lat - wgt.armSpot[1]) * 110540
      local dx = (g.lon - wgt.armSpot[2]) * 111320 * math.cos(math.rad(g.lat))
      d = math.sqrt(dx * dx + dy * dy)
    end
    wgt.fix = { lat = g.lat, lon = g.lon, at = wgt.now, sats = i0.sats, home = d }
  end
  if wgt.st.link ~= "up" and not wgt.demo then wgt.vtxt = nil end      -- a new connection reads the VTX table again
  wgt.usbSim = not wgt.demo and memoModOff()
  if wgt.usbSim and wgt.usbOwn == nil then wgt.usbOwn = usbSaved() ~= nil end
  if not wgt.usbSim then wgt.usbOwn = nil end
  if wgt.simOffAt and wgt.now - wgt.simOffAt > 300 then wgt.elrs, wgt.simOffAt = nil, nil end   -- module rebooted: read again
  -- ELRS module: read on LINK (settings, wireless sim), kept while a sim runs; disarmed only
  local sk0 = simKind(wgt)
  if (wgt.page == "LINK" or (sk0 and sk0 ~= "usb")) and not wgt.st.armed then
    if not wgt.elrs then
      wgt.elrs = wgt.demo and wgt.demo.elrs(newElrs) or newElrs(function(c, b)
        if crossfireTelemetryPush then crossfireTelemetryPush(c, b) end
      end)
    end
    wgt.elrs.tick(wgt.now * 10)
    local v = wgt.st.fc.vtx
    if not wgt.vtxt and wgt.st.link == "up" and v and v.kind == "analog" and v.bands and v.powers then
      local t = { bands = {}, powers = {}, left = v.bands + v.powers }
      wgt.vtxt = t
      local function one(ok)
        if not ok then t.bad = true end
        t.left = t.left - 1
        if t.left == 0 then t.ok = not t.bad; wgt.dirty = true end
      end
      for k = 1, v.bands do wgt.msp.request(137, { k }, function(b) t.bands[k] = b and P.vtxBand(b, k); one(t.bands[k]) end) end
      for k = 1, v.powers do wgt.msp.request(138, { k }, function(b) t.powers[k] = b and P.vtxPower(b, k); one(t.powers[k]) end) end
    end
    local L, E = wgt.link, wgt.elrs
    if L.phase == "busy" and E.result then
      L.ok = E.result == "ok"
      L.msg = L.ok and "Changed and checked" or "The module did not take it"
      E.result, L.phase, wgt.dirty = nil, "result", true
    end
  end
  if wgt.demo then
    wgt.demo.state(wgt)
    local open = wgt.demo.summaryScene()
    if open ~= wgt.sumOpen then wgt.sumOpen = open; wgt.dirty = true end
    pfAuto(wgt)
    return
  end
  pfAuto(wgt)
  local st, i = wgt.st, wgt.inp
  local cells = st.craft and st.craft.cells or (i.v and i.v > 0 and (floor(i.v / 4.35) + 1))
  local bc = st.fc.battery
  local say = wgt.alerts.step(wgt.now * 10, { armed = st.armed or st.failsafe, link = i.link,
    perCell = cells and i.v and i.v > 0 and i.v / cells, warnV = bc and bc.warn or 3.5, minV = bc and bc.min or 3.3,
    lq = i.link and i.lq, margin = margin(i) })
  -- no voice of our own: EdgeTX already speaks telemetry and link alarms (two voices = noise).
  -- Only the battery, which EdgeTX does not watch per cell, gets a buzz.
  if say and (say.file == "batlow" or say.file == "landnow") and playHaptic then
    playHaptic(say.file == "landnow" and 60 or 20, 0)
  end
  local f = wgt.flight
  f.step(wgt.now * 10, { link = i.link, armed = st.armed, v = i.v, cells = cells, a = i.a, mah = i.mah, lq = i.lq,
    margin = margin(i), thr = i.thr, ail = i.ail, ele = i.ele, rud = i.rud })
  if f.open and not wgt.histSaved then wgt.saveHistory() end   -- once per pack, summary screen on or off
  wgt.histSaved = f.open or nil
  local open = f.open and wgt.options.Summary == 1
  if open ~= (wgt.sumOpen or false) then wgt.sumOpen = open; wgt.dirty = true end
  local mx, cr = st.fc.mixer, st.craft             -- frame / props kept with the craft (shown unplugged too)
  if mx and cr then cr.frame, cr.propsOut = mx.name, mx.propsOut and "1" or "0" end
  local wasLink = wgt.st.link
  wgt.st.update(wgt.now * 10, { link = wgt.inp.link, fm = wgt.inp.fm, page = wgt.page })
  if wasLink == "up" and wgt.st.link == "lost" then wgt.lostAt = wgt.now end
end

local function create(zone, opts)
  initColors()
  ARMK = { notready = { C.err, C.white }, dis = { C.rule, C.text }, prearm = { C.accent, C.dark },
    armed = { C.ok, C.okInk }, lost = { C.warn, C.dark }, read = { C.surface, C.text }, sim = { C.info, C.dark } }
  local push = function(t, f)
    if not crossfireTelemetryPush then return false end
    if t == nil then return crossfireTelemetryPush() end
    return crossfireTelemetryPush(t, f)
  end
  local pop = function() if crossfireTelemetryPop then return crossfireTelemetryPop() end end
  local wgt
  -- one pump for every CRSF frame: ELRS module replies go to the LINK reader, the rest to MSP
  local pump = function()
    while true do
      local c, d = pop()
      if not c then return end
      if c == 0x29 or c == 0x2B then
        if wgt and wgt.elrs then wgt.elrs.handle(c, d) end
      else return c, d end
    end
  end
  local msp = newMsp(push, pump)
  wgt = { zone = zone, options = opts, page = "FLY", dirty = true, link = {},
    tune = { view = "RATES", sel = { 1, 1 } } }
  wgt.st = newState(msp, P, store)
  wgt.alerts = newAlerts()
  wgt.flight = newFlight()
  local function realCurrent() local b = wgt.st.fc.battery; return b and b.realCurrent end
  function wgt.calRead()
    wgt.msp.request(40, nil, function(b) if wgt.cal then wgt.cal.cur = b and P.meter(b, "a") or false; wgt.dirty = true end end)
    wgt.msp.request(56, nil, function(b) if wgt.cal then wgt.cal.volt = b and P.meter(b, "v") or false; wgt.dirty = true end end)
  end
  function wgt.timeLeft()
    if wgt.demo then return wgt.demo.timeLeft and wgt.demo.timeLeft() end
    local b = wgt.st.fc.battery
    return wgt.flight.timeLeft(b and b.capacity, realCurrent())
  end
  function wgt.summary()
    if wgt.demo then wgt.cap = 450; return wgt.demo.summary() end
    local b = wgt.st.fc.battery
    wgt.cap = b and b.capacity or 0
    return wgt.flight.summary(b and b.capacity, realCurrent())
  end
  function wgt.closeSummary()
    if wgt.demo then wgt.demo.closed = getTime() else wgt.flight.close() end
    wgt.sumOpen = false; wgt.dirty = true
  end
  function wgt.saveHistory()                       -- once per pack, when its summary opens
    local S, c = wgt.summary(), wgt.st.craft
    if not S or not c then return end
    histAdd(c, "hTime", S.time)
    if S.mah then c.lastMah = S.mah end
    local d = today()                          -- packs flown today, for "pack N today"
    local same = tonumber(c.dayD) == d                 -- the day's session lives in the craft file (survives power-off)
    c.dayN = (same and tonumber(c.dayN) or 0) + 1; c.dayD = d
    c.dayT = (same and tonumber(c.dayT) or 0) + (S.time or 0)
    local lq                                    -- worst link of this pack: lowest LQ while armed
    for _, pt in ipairs(S.line or {}) do if pt[3] and (not lq or pt[3] < lq) then lq = pt[3] end end
    if not same then c.dayLq, c.dayLqN = nil, nil end
    if lq and (not tonumber(c.dayLq) or lq < tonumber(c.dayLq)) then c.dayLq, c.dayLqN = floor(lq), c.dayN end
    if S.hover then histAdd(c, "hHover", S.hover) end
    if S.capEst then histAdd(c, "hCap", S.capEst) end
    store.save("last", c)
    if c.uid and not wgt.st.newCraft then store.save(c.uid, c) end
  end
  if opts.Demo == 1 then wgt.demo = loadScript(DIR .. "demo.lua")()(P) end
  chOverride = wgt.demo and wgt.demo.ch
  function wgt.useMsp(m)
    wgt.msp = m
    wgt.writer = T.writer(m, P, function() return wgt.st.fc.api and wgt.st.fc.api.v end)
    wgt.tune.asked, wgt.tune.rates, wgt.tune.simple = false, nil, nil
  end
  wgt.realMsp = msp
  wgt.useMsp(wgt.demo and wgt.demo.msp() or msp)
  function wgt.goPage(name)
    if wgt.tune.phase == "busy" then return end                  -- a write in progress finishes first
    if (wgt.cal and wgt.cal.phase == "busy") or wgt.link.phase == "busy" or (wgt.vtxUi and wgt.vtxUi.phase == "busy") then return end
    wgt.cal, wgt.craftView, wgt.vtxUi = nil, nil, nil
    if wgt.tune.phase == "result" or wgt.tune.phase == "confirm" then wgt.tune.phase = nil end
    if wgt.page == "TUNE" and name ~= "TUNE" and tuneChanges(wgt) > 0 then
      wgt.tune.leaveTo = name; tuneSet(wgt, "leave") return
    end
    if name == "TUNE" then wgt.tune.asked = false end           -- fresh values each visit
    if name == "LINK" and wgt.elrs and wgt.elrs.state == "failed" then wgt.elrs = nil end   -- try the module again
    wgt.link.phase = nil
    wgt.page = name; wgt.dirty = true
  end
  tick(wgt)
  return wgt
end

local function update(wgt, opts)
  wgt.options = opts
  local demo = opts.Demo == 1
  if demo and not wgt.demo then wgt.demo = loadScript(DIR .. "demo.lua")()(P) end
  if not demo then wgt.demo = nil end
  chOverride = wgt.demo and wgt.demo.ch
  wgt.useMsp(wgt.demo and wgt.demo.msp() or wgt.realMsp)
  wgt.elrs = nil
  wgt.dirty = true
end

local function background(wgt) tick(wgt) end

local function refresh(wgt, event, touchState)
  if not lvgl then
    lcd.drawText(wgt.zone.x + 4, wgt.zone.y + 4, "TXLauncher needs EdgeTX 2.11+", SMLSIZE)
    return
  end
  tick(wgt)
  if lvgl.isFullScreen and not lvgl.isFullScreen() and wgt.page ~= "FLY" then wgt.page = "FLY"; wgt.dirty = true end
  -- full screen keeps every key and Lua cannot pass one on to EdgeTX. A short MDL / SYS / TELE leaves full
  -- screen (press again for EdgeTX's menu); a long press is left alone, so it can never fire the wrong thing
  if event == EVT_MODEL_LONG or event == EVT_SYS_LONG or event == EVT_TELEM_LONG then wgt.keyLong = true
  elseif lcd.exitFullScreen and event and (event == EVT_MODEL_BREAK or event == EVT_SYS_BREAK or event == EVT_TELEM_BREAK) then
    if not wgt.keyLong then lcd.exitFullScreen() end              -- the release after a long press: nothing
    wgt.keyLong = nil
  end
  if touchState and K and (event == EVT_TOUCH_FIRST or event == EVT_TOUCH_TAP or event == EVT_TOUCH_BREAK) then
    touchAt(event, touchState.x, touchState.y)
  end
  if event and K then
    local bump = wgt.page == "TUNE" and wgt.tune.view == "RATES" and not wgt.tune.phase and wgt.tune.bump
    if event == EVT_VIRTUAL_NEXT or event == EVT_VIRTUAL_INC or event == EVT_ROT_RIGHT then wheel(1, bump)
    elseif event == EVT_VIRTUAL_PREV or event == EVT_VIRTUAL_DEC or event == EVT_ROT_LEFT then wheel(-1, bump)
    elseif event == EVT_VIRTUAL_ENTER then
      local h = foc.i and K.hits[foc.i]
      if foc.edit then foc.edit = false; ring()
      elseif h then flash(h); h[5](); foc.edit = h[6] and bump and true or false; ring() end
    elseif event == EVT_VIRTUAL_EXIT then
      if foc.edit then foc.edit = false; ring()
      else                                      -- RTN = the open dialog's Cancel (or Close); never a write
        for k = #K.hits, (K.cover or 1), -1 do
          local h = K.hits[k]
          if h[7] == "Cancel" or h[7] == "Close" then flash(h); h[5](); break end
        end
      end
    end
  end
  if event == EVT_VIRTUAL_NEXT_PAGE or event == EVT_VIRTUAL_PREV_PAGE then
    local n = #TABS
    for k, name in ipairs(TABS) do
      if name == wgt.page then
        wgt.goPage(TABS[(k - 1 + (event == EVT_VIRTUAL_NEXT_PAGE and 1 or n - 1)) % n + 1])
        break
      end
    end
  end
  local full = lvgl.isFullScreen and (lvgl.isFullScreen() and "F" or (wgt.st.armed and "a" or "d")) or ""
  if not wgt.st.armed then wgt.picOff = nil end              -- next arm shows the picture again
  local E = wgt.elrs
  local key = (simKind(wgt) or "") .. (wgt.usbOwn and "O" or "") .. (preflightOn(wgt, LCD_W) and "Q" or "") .. (E and E.state or "") .. (picMode(wgt) and "P" or "") .. full .. wgt.page .. (wgt.st.craft and wgt.st.craft.name or "") .. #auxRows(wgt.st)
  if wgt.dirty or key ~= wgt.builtKey then
    if wgt.page ~= foc.page then foc.i, foc.edit, foc.page = nil, false, wgt.page end
    build(wgt); wgt.builtKey = key
    if foc.i and foc.i > #K.hits then foc.i = nil end
    if foc.i and foc.i <= (K.cover or 0) then foc.i = K.cover + 1 end   -- an overlay opened: ring on its first button
    ring()
  end
  if DBG then                                    -- debug.txt on the SD card: screen updates per second, longest gap
    local t = getTime(); DBG.n = DBG.n + 1; DBG.gap = max(DBG.gap, t - (DBG.last or t)); DBG.last = t
    if t - DBG.t0 >= 200 then DBG.txt = string.format("%d/s  gap %d ms", floor(DBG.n * 100 / (t - DBG.t0)), DBG.gap * 10); DBG.n, DBG.gap, DBG.t0 = 0, 0, t end
    if not K.dbg then K.dbg = lvgl.label({ x = 150, y = 34, w = 180, text = "", color = C.info, font = F_S }) end
    K.dbg:set({ text = DBG.txt or "" })
  end
  frame = frame + 1
  if event and event ~= 0 then K.slow = 0 end    -- a press or key: show its result this frame
  runLive()
  for _ = 1, min(30, #K.later) do table.remove(K.later, 1)() end
  if K.flashUntil and getTime() > K.flashUntil then K.flash:hide(); K.flashUntil = nil end
end

return { name = "TXLauncher", options = options, create = create, update = update,
         refresh = refresh, background = background, useLvgl = true }
