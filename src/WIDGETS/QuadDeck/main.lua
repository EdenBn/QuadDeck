--[[
  QuadDeck - EdgeTX 2.11+ full-screen widget for Betaflight quads (LVGL)
  © 2026 Eden Banim
  main.lua: widget entry, CRSF frame pump, layout and pages.
  Logic lives in msp.lua (transport), parse.lua (MSP replies), state.lua (what is connected / armed).
  Option "Demo" feeds sample data so every page can be checked in the simulator without a quad.
]]
local DIR = "/WIDGETS/QuadDeck/"
local DBG = io.open(DIR .. "debug.txt", "r")
if DBG then io.close(DBG); DBG = { n = 0, gap = 0, t0 = getTime() } end
local function dbgLine(line)                     -- debug.txt on: one line in slow.txt (at most 300 a session)
  if not DBG or (DBG.lines or 0) >= 300 then return end
  DBG.lines = (DBG.lines or 0) + 1
  local f = io.open(DIR .. "slow.txt", "a")
  if f then io.write(f, line, "\n"); io.close(f) end
end
local function dbgFlight(wgt)                    -- the pack recorder's state, for a flight that was not counted
  local st, p = wgt.st, wgt.flight and wgt.flight.pack
  return string.format("armed=%s fm=%s arms=%d air=%d open=%s saved=%s", tostring(st.armed), tostring(wgt.inp and wgt.inp.fm),
    p and p.arms or -1, p and math.floor(p.armedMs / 1000) or -1, tostring(wgt.flight and wgt.flight.open), tostring(wgt.histSaved))
end
local floor, min, max = math.floor, math.min, math.max

local P = loadScript(DIR .. "parse.lua")()
local newMsp = loadScript(DIR .. "msp.lua")()
local newState = loadScript(DIR .. "state.lua")()
local newAlerts = loadScript(DIR .. "alerts.lua")()
local newHeat = loadScript(DIR .. "heat.lua")()
local newLogs = loadScript(DIR .. "logs.lua")()
local newFind = loadScript(DIR .. "find.lua")()
local FINDF, SIMF = DIR .. "find_state.txt", DIR .. "simrun.txt"
local T = loadScript(DIR .. "tune.lua")()
local X = loadScript(DIR .. "pit.lua")()
local newFlight, FL = loadScript(DIR .. "flight.lua")()
local newElrs = loadScript(DIR .. "elrs.lua")()

local options = {
  { "Demo", BOOL, 0 },     -- sample data for the simulator and screenshots; never sends anything
  { "Summary", BOOL, 1 },  -- open the pack summary 30 s after landing (off = never opens by itself)
  { "TimerTip", BOOL, 0 }, -- CRAFT suggests a timer from this craft's usual air time
  { "SagComp", BOOL, 1 },  -- FLY: small second line with the voltage at rest estimated from the sag
  { "ArmedPic", BOOL, 0 }, -- your own picture while armed (img/armed/<craft>.png or all.png)
  -- last: EdgeTX keeps option values by position, so a new one goes at the end
  { "DemoCraft", VALUE, 1, 1, 3 }, -- which sample craft: 1 whoop (1S LiHV), 2 5" freestyle (6S), 3 7" long range (6S LiHV, GPS)
}

local VERSION = "0.14.2"
-- tested with (newer: everything runs, writes stay behind the layout check)
local TESTED = { etx = "2.12", elrs = 4, api = 1.49 }

-- settings: CRAFT > Settings (settings.txt) win over the widget options, which stay as first-run defaults
-- on unless turned off in settings (older models keep SagComp 0 in their widget options, so these win over them)
local SET_ON = { SagComp = 1, TabLock = 1, TabName = 1, HeatChip = 1 }
local function opt(wgt, k)
  local v = wgt.set and wgt.set[k]
  if v ~= nil and v ~= "" then return tonumber(v) end
  return SET_ON[k] or wgt.options[k]
end

---------------------------------------------------------------- colours
local C = {}                       -- filled in place: the tab files keep this same table
-- the accent, picked in setup (settings "Accent"; the EdgeTX theme gets the same colour): none of them is a status colour
local ACCENTS = { [0] = { 243, 191, 45 }, { 94, 200, 229 }, { 255, 110, 170 }, { 170, 145, 250 }, { 235, 235, 235 } }
local function initColors(a)
  local c = lcd.RGB
  local ac = ACCENTS[a] or ACCENTS[0]
  local t = { bg = c(28, 28, 28), surface = c(46, 46, 46), rule = c(66, 66, 66), text = c(235, 235, 235),
        muted = c(168, 168, 168), dis = c(110, 110, 110), accent = c(ac[1], ac[2], ac[3]), ok = c(46, 180, 90),
        warn = c(255, 140, 26), err = c(200, 16, 46), errText = c(255, 122, 138), info = c(46, 155, 243),
        dark = c(28, 28, 28), white = c(255, 255, 255), okInk = c(13, 36, 22),
        warnDark = c(160, 78, 0), errDark = c(160, 13, 37) }
  for k, v in pairs(t) do C[k] = v end
end

-- EdgeTX fonts: small 13 px, body 16, title 24, value 32, hero 48
local F_S, F_B, F_T, F_V = SMLSIZE, 0, MIDSIZE, DBLSIZE

---------------------------------------------------------------- crafts on the SD card
-- one small "key=value" file per craft; "last" = the last used craft (shown while unplugged)
local store = {}
local function path(k, ext) return DIR .. "crafts/" .. k .. (ext or ".txt") end
local function readAll(p)
  local f = io.open(p, "r")
  if not f then return nil end
  local s = io.read(f, 32768)               -- craft files are ~1 KB; a cut read would be saved back cut
  io.close(f)
  return s
end
local TEXT = { hv = 1, lr = 1, nav = 1, ltOwn = 1, propsOut = 1 }   -- flags compared with "1": kept as text
local function parseKV(s)
  local t = {}
  for key, v in string.gmatch(s or "", "([%w_]+)=([^\n]*)") do   -- a number only if it reads back the same:
    local n = not TEXT[key] and tonumber(v)                            -- "0264646464" (a fingerprint) stays text
    t[key] = n and tostring(n) == v and n or v
  end
  return next(t) and t or nil
end
function store.load(k)                     -- a save cut by power loss: the backup is used
  return parseKV(readAll(path(k))) or parseKV(readAll(path(k, ".bak")))
end
-- safe save: <k>.new is written and read back first, the old file becomes <k>.bak, then .new takes its place
local FMT = 1                              -- file format; a newer one (a later QuadDeck wrote it) is never overwritten
function store.save(k, t)
  if (tonumber(t.v) or 0) > FMT then return false end
  t.v = FMT
  local out = {}
  for key, v in pairs(t) do
    if type(v) == "number" or type(v) == "string" then out[#out + 1] = key .. "=" .. tostring(v) .. "\n" end
  end
  local body = table.concat(out)
  if #k >= 12 and string.match(k, "^%x+$") then store.crafts, store.cjob = nil, nil end   -- a craft file: read the list again
  local f = io.open(path(k, ".new"), "w")
  if not f then return false end
  io.write(f, body)
  io.close(f)
  if #(readAll(path(k, ".new")) or "") ~= #body then return false end   -- card full or failing: old file kept
  local old = readAll(path(k))
  if old and #old > 0 then
    local b = io.open(path(k, ".bak"), "w")
    if b then io.write(b, old); io.close(b) end
  end
  if rename and del then                   -- EdgeTX 2.11+: 0 = done
    del(path(k))
    if rename(path(k, ".new"), path(k)) == 0 then return true end
  end
  f = io.open(path(k), "w")                -- no rename in this EdgeTX: write in place (the .bak covers a cut)
  if f then io.write(f, body); io.close(f) end
  return f ~= nil
end

-- files for the flight logs: whole-file read, safe write (.new, read back, then replace), list, size
local fsx = {}
-- ELRS's own "armed" is the radio's CH5 (AUX1): with telemetry off it is the only sign of an armed quad
function fsx.ch5() local v = getOutputValue and getOutputValue(4); return (v or 0) > 0 end
-- the radio's ARM switch is on: the FC's own ARM range (MSP 34, mode id 0) on its AUX channel; CH5 when not read
function fsx.armSwitch(ranges)
  if not (ranges and getOutputValue) then return fsx.ch5() end
  for _, r in ipairs(ranges) do
    if r.id == 0 then
      local us = math.max(901, math.min(2099, 1500 + (getOutputValue(4 + r.aux) or 0) * 500 / 1024))   -- held as Betaflight does
      if us >= r.lo and us < r.hi then return true end
    end
  end
  return false
end
function fsx.read(p)
  local f = io.open(p, "r") or (string.sub(p, -4) ~= ".new" and io.open(p .. ".new", "r"))
  if not f then return nil end
  local t = {}
  while true do
    local c = io.read(f, 4096)
    if not c or c == "" then break end
    t[#t + 1] = c
  end
  io.close(f)
  return table.concat(t)
end
function fsx.write(p, body)
  local f = io.open(p .. ".new", "w")
  if not f then return false end
  io.write(f, body); io.close(f)
  if #(fsx.read(p .. ".new") or "") ~= #body then return false end   -- (a power cut after del: read finds .new)
  if rename and del then
    del(p)
    if rename(p .. ".new", p) == 0 then return true end
  end
  f = io.open(p, "w")
  if not f then return false end
  io.write(f, body); io.close(f)
  if del then del(p .. ".new") end
  return true
end
function fsx.del(p) if del then del(p) end end
function fsx.bootAt()                            -- when the radio started, in seconds: a file from before a restart is old
  local d = getDateTime and getDateTime()
  return d and ((d.year * 400 + d.mon * 32 + d.day) * 86400 + d.hour * 3600 + d.min * 60 + d.sec - floor(getTime() / 100)) or 0
end
-- ELRS keeps rate / power per Receiver number (Model > Internal RF), not per model name; old backups hold a name
function fsx.rxKey() local m = model.getModule and model.getModule(0); return "rx" .. tostring(m and m.modelId or 0) end
function fsx.mine(k) return not k or k == fsx.rxKey() or k == fsx.modelName() end
function fsx.modelName() local i = model.getInfo and model.getInfo(); return i and i.name or "" end   -- files kept per model
function fsx.modelKey()                          -- the model's file name: stays through a rename, unique for twins
  local i = model.getInfo and model.getInfo()
  return i and i.filename and i.filename ~= "" and i.filename or fsx.modelName()
end
function fsx.list(d)
  local t = {}
  local it = dir and dir(d)
  if it then for n in it do t[#t + 1] = n end end
  return t
end
function fsx.size(p) local st = fstat and fstat(p); return st and st.size end

-- per-craft history: comma lists of the last 20 packs (hTime, hHover, hCap)
local function hist(c, key) local t = {}; for v in string.gmatch(c and c[key] or "", "[^,]+") do t[#t + 1] = tonumber(v) end; return t end
local function histAdd(c, key, v)
  local t = hist(c, key); t[#t + 1] = v
  while #t > 20 do table.remove(t, 1) end
  c[key] = table.concat(t, ",")
end

-- cells: the craft's own number, else what Betaflight detected at plug-in, else one guess per pack from the
-- voltage at rest (disarmed), kept while it flies: a guess under load drops a cell (6S at 3.55 V/cell reads as 5S).
-- (a low 6S and a full 5S both read ~21 V at rest: only the FC can tell)
local function packCells(wgt)
  local c = wgt.st.craft and tonumber(wgt.st.craft.cells) or wgt.st.fc.cells
  if c then return c end
  local v = wgt.inp.v
  if not wgt.cellsG and v and v > 0 and not wgt.st.armed then wgt.cellsG = floor(v / 4.4) + 1 end
  return wgt.cellsG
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
  if not s.id then return end
  if not getSourceValue then return getValue(s.id) end
  local v, cur = getSourceValue(s.id)                  -- EdgeTX 2.12: cur = false once the sensor stops updating
  if v ~= nil and cur ~= false then s.fresh = getTime() end   -- (nothing returned: no data, not fresh)
  return v
end
-- seconds since a sensor last updated, nil while it is current
local function age(name)
  local s = SRC[name]
  local t = s and s.fresh and getTime() - s.fresh
  return t and t > 150 and floor(t / 100) or nil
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
-- move a switch to find it: the AUX channels that moved in the last 2 s (SWITCHES lights their rows)
local chSeen, chMoved = {}, {}
local function trackMoves(now)
  for ch = 5, 16 do
    local v = chUs(ch)
    if chSeen[ch] and math.abs(v - chSeen[ch]) > 150 then chMoved[ch] = now end
    chSeen[ch] = v
  end
end
local function moved(ch) return chMoved[ch] and getTime() - chMoved[ch] < 200 end
-- ELRS rates (checked against ELRS 3.6.4 / 4.1.0 source). RFMD numbers: 3.x one list; 4.x per band
-- (900 MHz 0-11, 2.4 GHz from 20, dual band from 100). Floors: the sensitivity in the module's own list,
-- per band ("50Hz" is -120 at 900 MHz, -115 at 2.4 GHz). 3.6 LR1121 lists names with no dBm: own table.
local RF = {
  v3 = { [0] = "4Hz", "25Hz", "50Hz", "100Hz", "100Hz Full", "150Hz", "200Hz", "250Hz", "333Hz Full", "500Hz",
    "D250", "D500", "F500", "F1000", "D50Hz", "200Hz Full", "DK500", "K1000", "K1000", "K1000 Full" },
  -- 4.x: 900 MHz from 0, 2.4 GHz from 20, dual band from 100 (list position + base)
  v4 = { [0] = { "25Hz", "50Hz", "100Hz", "100Hz Full", "150Hz", "200Hz", "200Hz Full", "250Hz", "333Hz Full", "500Hz",
    "D50Hz", "K1000 Full" }, [20] = { "25Hz", "50Hz", "100Hz", "100Hz Full", "150Hz", "200Hz", "200Hz Full", "250Hz",
    "333Hz Full", "500Hz", "D250", "D500", "F500", "F1000", "DK250", "DK500", "K1000" }, [100] = { "100Hz Full", "150Hz" } },
  g = { ["50Hz"] = -115, ["100Hz Full"] = -112, ["150Hz"] = -112, ["250Hz"] = -108, ["333Hz Full"] = -105,
    ["500Hz"] = -105, D250 = -104, D500 = -104, F500 = -104, F1000 = -104, DK250 = -103, DK500 = -103, K1000 = -103 },
  s = { D50Hz = -112, ["25Hz"] = -123, ["50Hz"] = -120, ["100Hz"] = -117, ["100Hz Full"] = -112, ["200Hz"] = -112,
    ["200Hz Full"] = -111, ["250Hz"] = -111, ["K1000 Full"] = -101 },
  x = { ["50 2.4G"] = -115, ["100 Full 2.4G"] = -112, ["150 2.4G"] = -112, ["250 2.4G"] = -108, ["333 Full 2.4G"] = -105,
    ["500 2.4G"] = -105, ["DK500 2.4G"] = -103, ["50 Low Band"] = -120, ["100 Low Band"] = -117,
    ["100 Full Low Band"] = -112, ["200 Low Band"] = -112, ["200 Full Low Band"] = -111, ["250 Low Band"] = -111,
    ["K1000 Full Low Band"] = -101, ["X100 Full"] = -112, X150 = -112 } }
-- RFMD → name, floor; ver = the module's major version (nil: unknown, only the 4.x 2.4 GHz numbers are sure)
function RF.of(r, ver)
  if not r then return end
  local base = r >= 100 and 100 or r >= 20 and 20 or 0
  local n = (ver == 3 and RF.v3[r]) or ((ver or 0) >= 4 or r >= 20) and RF.v4[base][r - base + 1] or nil
  if not n then return end
  local sub = (ver or 4) >= 4 and r < 20
  return n, (sub and RF.s[n]) or RF.g[n] or RF.s[n]
end
local function margin(i) local f = i.floor; return f and i.rssi and i.rssi > -130 and floor(i.rssi - f) end

-- live inputs, or sample data with the Demo option. One table, refilled: link, LQ, RSSI, flight mode and sticks
-- every call; pack, power, GPS and the rest only when slow (4 times a second: they change slower than that)
local INP = {}
local function readInputs(wgt, slow)
  if wgt.demo then return wgt.demo.inputs(wgt) end
  local i = INP
  local lq = tlm("RQly")
  local fm = val("FM")
  local r1, r2 = tlm("1RSS"), tlm("2RSS")             -- a single-antenna receiver sends 0 dBm for the other one
  r1, r2 = r1 and r1 < 0 and r1 or nil, r2 and r2 < 0 and r2 or nil
  i.link, i.lq, i.rssi = (lq or 0) > 0 and not age("RQly"), lq, max(r1 or -130, r2 or -130)   -- a frozen LQ (1.5 s) is no link
  i.rss1, i.rss2, i.snr = r1, r2, tlm("RSNR")
  i.fm = type(fm) == "string" and fm ~= "" and fm or nil
  i.ail, i.ele, i.thr, i.rud = val("ail") or 0, val("ele") or 0, val("thr") or 0, val("rud") or 0
  if slow or i.txV == nil then
    i.pwr, i.v, i.a, i.mah = tlm("TPWR"), tlm("RxBt"), tlm("Curr"), tlm("Capa")
    i.txV, i.sats, i.temp, i.ant = val("tx-voltage") or 0, tlm("Sats"), tlm("Temp"), tlm("ANT")
    i.vAge = i.link and age("RxBt") or nil
    i.rate, i.floor = RF.of(tlm("RFMD"), wgt.mod and tonumber(wgt.mod.ver))
    -- the module's own rate list beats the RFMD number (ELRS 4 numbers rates per band): "50Hz(-115dBm)"
    local fr = wgt.elrs and wgt.elrs.f and wgt.elrs.f.rate
    local o = fr and fr.options and fr.options[(fr.value or -1) + 1]
    if o and o ~= "" then
      if o ~= wgt.rateO then wgt.rateO, wgt.rateN, wgt.rateF = o, string.match(o, "^([^%(]+)"), tonumber(string.match(o, "%((%-%d+)dBm%)")) end
      i.rate, i.floor = wgt.rateN, wgt.rateF or RF.x[wgt.rateN or ""] or i.floor
    end
    local g = val("GPS")
    i.gps = type(g) == "table" and g.lat and g.lat ~= 0 and g or nil
  end
  if not i.link and wgt.st and wgt.st.link == "none" then          -- never linked: old sensor values mean nothing
    i.lq, i.rssi, i.rss1, i.rss2, i.rate, i.floor, i.snr, i.pwr, i.v, i.a, i.mah, i.gps = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
  end
  return i
end

---------------------------------------------------------------- what to show (pure, from state + inputs)
local FIX = { THROTTLE = "throttle not at zero, lower it", ANGLE = "not level (over the arming angle, 25° by default)",
  BOOTGRACE = "just powered on, wait", RXLOSS = "no receiver signal at the FC",
  BADRX = "link back while ARM on, flip ARM off", NOT_DISARMED = "link back while ARM on, flip ARM off",
  MSP = "Configurator connected, unplug USB", CLI = "Configurator connected, unplug USB",
  REBOOT_REQD = "power-cycle the quad", NO_ACC_CAL = "calibrate the accelerometer",
  NOPREARM = "flip PREARM first", RUNAWAY = "runaway takeoff: check props, flip ARM off",
  CRASH = "crash detected: flip ARM off, then arm", BOXFAILSAFE = "failsafe switch on, flip it off",
  CMS = "OSD menu open, close it", DSHOT_TELEM = "no ESC RPM data: bidirectional DShot?",
  RPMFILTER = "no ESC RPM data: bidirectional DShot?", MOTOR_PROTO = "motor protocol not set",
  GPS = "waiting for GPS fix", RESCUE_SW = "GPS rescue switch on, flip it off", FAILSAFE = "failsafe active", CALIB = "calibrating, keep it still",
  ARMSWITCH = "ARM on while blocked, flip it off", ARM_SWITCH = "ARM on while blocked, flip it off",
  FLIP_SWITCH = "turtle used: flip ARM off, then arm", ALT_HOLD_SW = "alt hold switch on, flip it off",
  POS_HOLD_SW = "pos hold switch on, flip it off", AUTOPILOT_SW = "autopilot switch on, flip it off" }

-- physical switch driving a channel, from the radio's mixer (first switch source); nil = unknown
local swCache = {}
local function chanSwitch(ch)
  if swCache[ch] ~= nil then return swCache[ch] or nil end
  local name = false
  local n = model.getMixesCount and model.getMixesCount(ch - 1) or 0
  for k = 0, n - 1 do
    local m = model.getMix(ch - 1, k)
    local sn = m and m.source and getSourceName and getSourceName(m.source)
    sn = sn and (string.match(sn, "(SW%d)$") or string.match(sn, "(S[A-H])$"))   -- SW1 is not "SW"; a renamed switch: unknown
    if sn then name = sn break end
  end
  swCache[ch] = name
  return name or nil
end
local function auxName(aux) return chanSwitch(5 + aux) or ("AUX" .. (aux + 1)) end

local function rangeOf(st, name)               -- first mode range of a box name
  for _, r in ipairs(st.fc.ranges or {}) do if P.boxName(r.id) == name then return r end end
end
local function rangeOn(r)                    -- as Betaflight: the channel held inside 901..2099 first (rc_modes.c)
  local us = max(901, min(2099, chUs(5 + r.aux))); return us >= r.lo and us < r.hi
end
-- turtle (FLIP OVER AFTER CRASH) on: Betaflight's flight-mode text never says it (it stays ACRO / AIR / STAB)
local function turtleOn(st) local r = rangeOf(st, "FLIP OVER AFTER CRASH"); return r ~= nil and rangeOn(r) end

-- simulator: "usb" when the model's RF modules are off (a sim model, or USB sim started here), "wifi" / "ble"
-- while the ELRS module runs as a wireless joystick (started here, runs until Stop, whatever page is open)
local usbSaved, usbStart, usbStop
local lightsGet, lightsOwn, lightsSave              -- Lights (further down, next to the USB sim's LED code)
local modOff, modAt = false, -1e9            -- RF modules off, last checked (memoModOff)
local function modCheckNow() modAt = -1e9 end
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
    local n = P.shortName(r.id)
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
      if rangeOn(r) then local n = P.shortName(r.id); on[#on + 1] = n; flight = flight or FLIGHT[n] end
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
local K = { live = {}, hits = {}, later = {}, fast = {} }           -- current build, reset in place: { live = {}, hits = {} }
local function put(o, key, v) if key == "show" then if v then o:show() else o:hide() end else o:set({ [key] = v }) end end
-- now: the value the object was created with. Without it the value is set at once: an object that shows only at
-- times is hidden from the start (in its turn among the live updates, a fifth a frame, it showed for ~0.2 s)
local function live(o, key, fn, now)
  if o then
    if now == nil then now = fn(); put(o, key, now) end
    K.live[#K.live + 1] = { o, key, fn, now }
  end
  return o
end
-- LVGL objects of one build: the first 16 at once, the rest 30 per refresh after it (EdgeTX stops a call over
-- 20 000 Lua instructions). A later one is a stand-in that keeps its calls until the real object exists; the
-- drawing order stays the same.
local MAXNOW = 16
local UNPACK = table.unpack or unpack
local PROXY = { __index = function(p, name)
  return function(_, ...)
    local r = rawget(p, "real")
    if r then return r[name](r, ...) end
    p.q[#p.q + 1] = { name, ... }
  end
end }
local function defer(make)                       -- a stand-in now; make() runs in a later refresh
  local p = setmetatable({ q = {} }, PROXY)
  K.later[#K.later + 1] = function()
    local r = make()
    p.real = r
    for _, c in ipairs(p.q) do r[c[1]](r, UNPACK(c, 2)) end
    p.q = nil
  end
  return p
end
local function mk(kind, args)
  if not K.building then return lvgl[kind](args) end
  if K.made >= MAXNOW then return defer(function() return lvgl[kind](args) end) end
  K.made = K.made + 1
  return lvgl[kind](args)
end
local function runLive()
  for _, f in ipairs(K.fast) do f() end          -- sticks: every frame
  -- everything else 4 times a second, a fifth of the list per frame (keeps each refresh light)
  K.slow = (K.slow or 0) + 1
  local n, part = #K.live, K.slow % 5
  local from, to = floor(n * part / 5) + 1, floor(n * (part + 1) / 5)
  if K.fresh then K.fresh = nil; return end      -- just built: every value is new already
  if K.slow == 1 then from, to = 1, n end        -- a key or tap: all at once, so its result shows this frame
  for i = from, to do
    local d = K.live[i]
    local v = d[3]()
    if v ~= d[4] then d[4] = v; put(d[1], d[2], v) end
  end
end
local box
function box(x, y, w, h, col, r)
  if K.building and K.made >= MAXNOW then return defer(function() return box(x, y, w, h, col, r) end) end
  local c = type(col) == "function" and col() or col
  local o = mk("rectangle", { x = floor(x), y = floor(y), w = floor(w), h = floor(h), filled = true,
    color = c, rounded = r or 0 })
  if type(col) == "function" then live(o, "color", col, c) end
  return o
end
local text
function text(x, y, w, t, font, col, align)
  if K.building and K.made >= MAXNOW then return defer(function() return text(x, y, w, t, font, col, align) end) end
  local tv, cv = type(t) == "function" and t() or t, type(col) == "function" and col() or (col or C.text)
  local o = mk("label", { x = floor(x), y = floor(y), w = w and floor(w) or nil, font = font or F_B,
    text = tv, color = cv, align = align })
  if type(t) == "function" then live(o, "text", t, tv) end
  if type(col) == "function" then live(o, "color", col, cv) end
  return o
end
-- touch: one list of tap areas, checked in refresh() on EVT_TOUCH_TAP (LVGL buttons proved unreliable in the
-- simulator, and drawn boxes look the same on every radio). A tap shows a short outline (feedback < 100 ms).
local function hit(x, y, w, h, fn, edit) K.hits[#K.hits + 1] = { x, y, w, h, fn, edit } end   -- edit: the wheel then changes it
-- an overlay: hides the page and its buttons (a tap on it never reaches what is underneath)
local function cover(W, H, y)
  for _, h in ipairs(K.hits) do if h.native then h.native:hide() end end   -- EdgeTX buttons under it: no wheel, no tap
  box(0, y, W, H - y, C.bg)
  hit(0, y, W, H - y, function() end)
  K.cover = #K.hits
end
-- in full screen an EdgeTX button: the wheel moves between them and ENTER presses (EdgeTX keeps the wheel
-- from LVGL widgets); outside full screen EdgeTX makes none, so it is drawn
local function button(x, y, w, h, label, fn, col, tcol, font, drawn)
  hit(x, y, w, h, fn); K.hits[#K.hits][7] = label
  if not drawn and lvgl.button and lvgl.isFullScreen and lvgl.isFullScreen() then
    local c = type(col) == "function" and col() or col or C.surface
    local tc = type(tcol) == "function" and tcol() or tcol or C.text
    local btn = mk("button", { x = floor(x), y = floor(y), w = floor(w), h = floor(h), text = label,
      font = font or F_B, color = c, textColor = tc, cornerRadius = 6,
      press = function() K.nativeAt = getTime(); fn(); return 0 end })
    K.hits[#K.hits].native = btn
    if type(col) == "function" then live(btn, "color", col, c) end   -- 4 times a second, like every drawn colour
    if type(tcol) == "function" then live(btn, "textColor", tcol, tc) end
    return
  end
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
  return mk("image", { x = floor(x), y = floor(y), w = size, h = size, file = DIR .. "img/i/" .. name .. "_" .. size .. ".png" })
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
  if foc.edit then                                 -- editing a value: the wheel changes it
    local h = foc.i and K.hits[foc.i]
    local b = h and type(h[6]) == "function" and h[6] or bump
    if b then b(d) return end
  end
  local sc = K.scroll                              -- a list: past its first / last row the wheel scrolls it
  if sc and foc.i and ((d > 0 and foc.i == sc.last) or (d < 0 and foc.i == sc.first)) and sc.fn(d) then
    foc.keep = d > 0 and "last" or "first"
    return
  end
  local lo, n = (K.cover or 0) + 1, #K.hits
  if lo > n then return end
  local i = foc.i and foc.i + d or (d > 0 and lo or n)
  for _ = 1, n do                                  -- every button but the tabs (touch, or PAGE)
    if i < lo then i = n elseif i > n then i = lo end
    if not K.hits[i].tab then break end
    i = i + d
  end
  if K.hits[i] and K.hits[i].tab then return end
  foc.i, foc.edit = i, false
  ring()
end
local function flash(h)
  if not K.flash then return end
  K.flash:set({ x = h[1] - 2, y = h[2] - 2, w = h[3] + 4, h = h[4] + 4 }); K.flash:show()
  K.flashUntil = getTime() + 15
end
-- Touch, as EdgeTX 2.12 sends it to an LVGL widget (lua_widget.cpp): FIRST and SLIDE positions are measured from
-- the drawn object under the finger, not the widget, so they are useless for aiming; BREAK has none. Only TAP
-- (a release within 250 ms) carries the true point, in screen coordinates. So: a TAP acts, once, at its point
-- minus the widget's place on screen; a slide scrolls by its own movement (slideY is a true distance).
local used, slid = true, 0
local function touchAt(event, tx, ty, slideY, lock)
  foc.i, foc.edit = nil, false; ring()
  if event == EVT_TOUCH_FIRST then used, slid = false, 0 return end
  if event == EVT_TOUCH_SLIDE then
    slid = slid + (slideY or 0)
    if not used and K.scroll and math.abs(slid) > 30 then   -- finger up = further down the list
      used = true
      K.scroll.fn(slid < 0 and max(1, floor(-slid / 36)) or min(-1, -floor(slid / 36)))
    end
    return
  end
  if event ~= EVT_TOUCH_TAP or used then return end       -- one action per press
  used = true
  local h = target(tx, ty)
  if not h or (lock and h.tab) then return end              -- tabs locked while armed: PAGE only
  -- an EdgeTX button pressed itself just now; a tap on text drawn over one still comes here
  if h.native and getTime() - (K.nativeAt or -100) < 30 then return end
  flash(h)
  h[5]()
end

---------------------------------------------------------------- header + tabs
local TABS = { "FLY", "TUNE", "LINK", "SWITCHES", "CRAFT" }
-- sub-pages: TUNE and CRAFT open on tiles (nil = tiles), SWITCHES on its first view. TELE = next one.
local SUBS = { TUNE = { "RATES", "PIDS", "FILTERS", "PROFILES", "HISTORY" }, SWITCHES = { "MODES", "CHANNELS", "SIM" },
  CRAFT = { "QUAD", "PACKS", "LOGS", "LIGHTS", "SETTINGS" } }   -- (LIGHTS: radios with RGB LEDs only)
local craftTips                                -- defined with the CRAFT page

-- right end of the bar: radio battery (outline, fill = %, voltage inside; amber / red only when low).
-- While something is hot the heat chip takes this place (tap hides it).
local function barRight(wgt, x, y, w, h)
  local g = getGeneralSettings and getGeneralSettings() or {}
  local warnV, minV, maxV = g.battWarn or 6.6, g.battMin or 6.0, g.battMax or 8.4
  if not (maxV > minV and minV > 2 and maxV < 20) then minV, maxV = 6.0, 8.4 end   -- unexpected units
  if warnV <= minV then warnV = minV + 0.6 end                                       -- warning not set
  local function v() return wgt.inp.txV or 0 end
  local function pct() return max(0, min(100, floor((v() - minV) / (maxV - minV) * 100 + 0.5))) end
  local function lvl() return v() <= warnV - 0.2 and 2 or v() <= warnV and 1 or 0 end
  local LINE, FILL = { C.muted, C.warn, C.errText }, { C.dis, C.warnDark, C.errDark }
  if wgt.heatChip then
    box(x, y, w, h, wgt.heatLevel == 2 and C.errDark or C.warnDark, 6)
    text(x, y + 10, w, function() return wgt.heatChip or "" end, F_S, C.white, CENTER)
    hit(x, y, w, h, function() if wgt.heatChip then wgt.heat.dismiss(); wgt.heatChip = nil end end)
    return
  end
  if wgt.pitChip then                               -- Digital PIT Mode on (video off): red, with how long
    box(x, y, w, h, C.errDark, 6)
    text(x, y + 1, w, "PIT ON", F_S, C.white, CENTER)
    text(x, y + 18, w, function() return wgt.pitChip and fmtTime(floor((getTime() - wgt.pitChip) / 100)) or "" end, F_S, C.white, CENTER)
    return
  end
  local bx, by, iw, ih = x + 4, y + 8, w - 12, h - 16
  local fill = box(bx + 2, by + 2, iw - 4, ih - 4, function() return FILL[lvl() + 1] end, 2)
  live(fill, "w", function() return max(1, floor((iw - 4) * pct() / 100)) end)
  local o = mk("rectangle", { x = bx, y = by, w = iw, h = ih, filled = false, thickness = 2, rounded = 4, color = LINE[1] })
  live(o, "color", function() return LINE[lvl() + 1] end)
  box(bx + iw, by + 6, 3, ih - 12, function() return LINE[lvl() + 1] end, 1)
  text(bx, by + 2, iw, function() return string.format("%.1fV", v()) end, F_S, C.white, CENTER)
end

-- first tab: the craft's name (Betaflight craft name), "FLY" without one; too wide → first word, else cut + "..."
local function flyLabel(wgt, w)
  local n = wgt.st.craft and wgt.st.craft.name
  if not n or n == "" or opt(wgt, "TabName") == 0 then return "FLY" end
  if textW(n, F_S) <= w then return n end
  local first = string.match(n, "^(%S+)")
  if first and textW(first, F_S) <= w then return first end
  local k = #n
  while k > 1 and textW(string.sub(n, 1, k) .. "...", F_S) > w do k = k - 1 end
  return string.sub(n, 1, k) .. "..."
end

-- one bar at the bottom: five tabs, then the radio battery (or the heat chip while something is hot)
local function tabs(wgt, W, H)
  local bw = 62
  local tw = floor((W - 8 - bw - 5 * 4) / 5)
  for i, name in ipairs(TABS) do
    local on = wgt.page == name
    local label = name == "FLY" and flyLabel(wgt, tw - 8) or ((tw < 80 and name == "SWITCHES") and "SWITCH" or name)
    button(4 + (i - 1) * (tw + 4), H - 42, tw, 38, label, function() wgt.goPage(name) end,
      on and C.accent or C.surface, on and C.dark or C.text, F_S, true)
    K.hits[#K.hits].tab = true                   -- touch only: the wheel stays on the page, PAGE changes it
    if name == "CRAFT" and not on and not wgt.st.armed and not (wgt.tipAt and wgt.now - wgt.tipAt < 500) then
      wgt.tipAt, wgt.tipN = wgt.now, #craftTips(wgt)                      -- checked every 5 s, not every build (CPU limit)
    end
    if name == "CRAFT" and not on and not wgt.st.armed and wgt.tipN > 0 then
      box(4 + (i - 1) * (tw + 4) + tw - 12, H - 38, 7, 7, C.accent, 3)     -- a suggestion is waiting
    end
  end
  barRight(wgt, W - 4 - bw, H - 42, bw, 38)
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
  if #l == 0 then text(x + 8, y + 8, w - 16, "No radio switch drives AUX1-8 on this model. Set one in Model > Mixes.", F_S, C.muted) return end
  local rows = max(1, floor((h + 4) / 30))
  local cw = floor((w - (cols - 1) * 6) / cols)
  for k = 1, min(#l, rows * cols) do
    local e = l[k]
    local cx, cy = x + floor((k - 1) / rows) * (cw + 6), y + ((k - 1) % rows) * 30
    box(cx, cy, cw, 26, function() return moved(e.ch) and C.rule or C.surface end, 6)
    live(box(cx, cy + 3, 4, 20, C.accent, 2), "show", function() return moved(e.ch) end)   -- just moved: an accent bar too
    text(cx + 8, cy + 3, 40, e.sw, F_B + BOLD, C.text)
    text(cx + 48, cy + 5, 60, "AUX" .. (e.ch - 4), F_S, C.muted)
    for d = 1, 3 do
      local dx = cx + cw - 10 - (4 - d) * 11
      mk("rectangle", { x = dx, y = cy + 9, w = 8, h = 8, filled = false, thickness = 1, color = C.muted, rounded = 2 })
      live(box(dx, cy + 9, 8, 8, C.accent, 2), "show", function() return swAt(e.ch) == d end)
    end
  end
end

-- this quad's own ELRS preset (LINK > Presets > This quad), read once per quad; rate names without "(-115dBm)"
local function quadPreset(wgt)
  local c = wgt.st.craft
  if not (c and c.uid) then return nil end
  if wgt.qpUid ~= c.uid then wgt.qpUid, wgt.qp = c.uid, store.load(c.uid .. "-elrs") or false end
  return wgt.qp or nil
end
local function rateName(r) return r and (string.gsub(string.gsub(tostring(r), "%(.*", ""), "%s+$", "")) end
-- the link runs another packet rate than this quad's preset (from telemetry): the preset's rate, or nil
local function presetOff(wgt)
  local qp, now = quadPreset(wgt), wgt.inp and rateName(wgt.inp.rate)
  local want = qp and rateName(qp.rate)
  return want and now and want ~= now and wgt.st.link == "up" and want or nil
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
  local top, bodyH = 4, H - 4 - 46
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
  local function cells() return packCells(wgt) end
  local function perCell() local c = cells(); return c and i.v and i.v / c end
  local function battCol()
    local bc, pc = st.fc.battery, perCell()
    if not pc then return C.text end
    if lost() or i.vAge then return C.muted end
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
    if i.vAge then return { pc and string.format("%.2f V/cell", pc) or "", "not updated, " .. i.vAge .. " s ago" } end
    if pc and storage() then return { string.format("Storage charge %.2f V/cell", pc), "charge before flying" } end
    local vc = pc and string.format("%.2f V/cell", pc) or ""
    local k = pc and opt(wgt, "SagComp") == 1 and st.armed and wgt.flight.sag()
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
    -- tap anywhere on the card closes it (the x alone is too small for a finger)
    local function pfClose() wgt.pfOff = wgt.flight.pack or false; wgt.dirty = true end
    hit(px, top, pw, rowH - 6, pfClose)
    button(px + pw - 30, top + 2, 28, 22, "x", pfClose, C.rule, C.text, F_S)
    local checks = memo(function()
      local l, fc, cr = {}, st.fc, st.craft
      local set = cr and tonumber(cr.cells)
      if set and fc.cells and fc.cells ~= set then   -- e.g. a full 1S LiHV read as 2S: Betaflight warns at once (fix on CRAFT)
        l[#l + 1] = { false, "BF counts " .. fc.cells .. "S, not " .. set .. "S" }
      end
      local pr = presetOff(wgt)
      if pr then l[#l + 1] = { false, "Preset " .. pr .. ", link " .. rateName(i.rate) } end
      if cr and cr.chg then                      -- "Changed: GPS Rescue +1" (details on CRAFT)
        local _, n = string.gsub(cr.chg, ";", "")
        local what = string.match(cr.chg, "^[^;]+")
        if #what > 12 then what = string.match(what, "%a+") end   -- one line in the 168 px card
        l[#l + 1] = { false, "Changed: " .. what .. (n > 0 and (" +" .. n) or "") }
      end
      if cr and cr.lr == "1" then               -- long range craft (CRAFT > Quad): GPS and link margin first
        local sats, m = i.sats and floor(i.sats) or 0, margin(i)
        l[#l + 1] = { sats >= 8, "GPS " .. sats .. " sats" .. (sats >= 8 and "" or " - wait for 8") }
        l[#l + 1] = { m ~= nil and m >= 20, m and string.format("Link margin %+d dB", m) or "Link margin -" }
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
  -- timer: the model's timer 1 if set, else armed time of this pack; "last 03:10" when disarmed
  local tc = { at = -99, s = "" }                -- worked out twice a second (CPU)
  text(10, by + 4, bw - 16, function()
    if wgt.now - tc.at < 50 then return tc.s end
    local t = model.getTimer and model.getTimer(0)
    local v = t and (t.mode or 0) ~= 0 and t.value
    if not v then local p = wgt.flight.pack; v = p and p.armedMs > 0 and floor(p.armedMs / 1000) end
    tc.at, tc.s = wgt.now, v and ((st.armed and "" or "last ") .. fmtTime(v)) or ""
    return tc.s
  end, F_B, ink, RIGHT)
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
  -- link lost: "Find my quad" in the same place (one tap opens LINK > Find)
  local fc = box(4 + floor(bw / 2) - 70, by + bh - 30, 140, 24, C.surface, 12)
  local ft = text(4 + floor(bw / 2) - 66, by + bh - 27, 120, "Find my quad", F_S, C.text, CENTER)
  for _, o in ipairs({ fc, ft }) do live(o, "show", function() return st.link == "lost" end) end
  hit(4, by + bh - 34, bw, 34, function()
    if st.link == "lost" then wgt.goPage("LINK"); wgt.goSub("LINK", "FIND") return end
    wgt.flagIdx = (wgt.flagIdx or 0) + 1
  end)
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
      if sk == "usb" then usbStop(wgt); wgt.usbOwn = nil; modCheckNow()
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
      box(dx, y + 7, 8, 8, function() local _, at = swPos(r); return at == d and C.text or C.rule end, 2)   -- one object a dot (CPU)
    end
  end
  gpsCard()
end

---------------------------------------------------------------- shared by every page (the CRAFT screens are in tab_craft.lua)
-- suggestions for the craft (never automatic): { text, button, action, key, value }
craftTips = function(wgt)
  local c, st, tips = wgt.st.craft, wgt.st, {}
  if wgt.etxOld then tips[1] = { "EdgeTX 2.12.6 or newer is recommended (this radio: " .. wgt.etxOld .. "). Everything still works." } end
  if not c then return tips end
  if st.newCraft and st.link == "up" then
    tips[#tips + 1] = { "New craft: set it up in 4 short steps to keep its history and pack data.", "Set up", function()
      wgt.cw = 1
    end }
  end
  -- LiHV: Betaflight counts cells as volts / Max Cell Voltage + 1; at 4.30 a full 4S LiHV (17.4 V) reads 5S and
  -- warns at once (a full 1S LiHV at 4.35 V reads 2S). 4.40 counts LiHV right and still counts a LiPo right.
  -- First of the tips: it is a warning on every plug-in until fixed.
  local bc = st.fc.battery
  if (c.hv == "1" or c.hvSeen) and bc and bc.max and bc.max < 4.395 and st.fc.api and st.fc.api.v >= 1.44 then
    tips[#tips + 1] = { (c.hv == "1" and "LiHV packs" or "A LiHV pack (over 4.22 V a cell at rest)") .. ": Betaflight's Max Cell Voltage is "
      .. string.format("%.2f", bc.max) .. " V, so a full pack can count one cell too many and warn at once. Set it to 4.40 V?",
      "Change", function() wgt.hvJob = { phase = "confirm", old = bc.max } end, "dHv", 1 }
  end
  local pr = presetOff(wgt)                       -- suggested, never applied by itself
  if pr then
    tips[#tips + 1] = { "This quad's link preset is " .. pr .. "; the link runs " .. rateName(wgt.inp.rate) .. " now. Apply it?", "Apply",
      function() wgt.goPage("LINK"); wgt.link.fav, wgt.link.phase = 5, "fav"; wgt.dirty = true end,
      "dQp", tonumber(string.match(wgt.inp.rate, "%d+")) }
  end
  if c.chg then
    tips[#tips + 1] = { "Changed in Betaflight since last time: " .. c.chg .. ".", "OK", function()
      c.chg = nil; store.save(c.uid, c); store.save("last", c)
    end }
  end
  local times = hist(c, "hTime")
  if opt(wgt, "TimerTip") == 1 and #times >= 3 then
    local m = floor(FL.median(times) / 10 + 0.5) * 10
    local t = model.getTimer and model.getTimer(0)
    if t and (t.mode or 0) ~= 0 and math.abs((t.start or 0) - m) > 15 then   -- (a timer set to OFF never counts)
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

local function knownCrafts()                  -- kept until a craft file is saved; read 2 files a frame (CPU limit:
  local J = store.cjob                          -- 20 crafts at once would stop the widget), the page fills in
  if store.crafts and not J then return store.crafts end
  if not J then
    J = { names = {}, i = 0, list = {} }
    local it = dir and dir(DIR .. "crafts")     -- dir() returns nothing for a missing folder
    if it then for f in it do
      local k = string.match(f, "^(%x+)%.txt$")
      if k and #k >= 12 then J.names[#J.names + 1] = k end
    end end
    store.cjob = J
  end
  for _ = 1, 2 do
    J.i = J.i + 1
    local k = J.names[J.i]
    if not k then break end
    local c = store.load(k)
    if c then J.list[#J.list + 1] = c end
  end
  table.sort(J.list, function(a, b) return (a.name or "") < (b.name or "") end)
  if J.i >= #J.names then store.cjob, store.crafts = nil, J.list else store.cmore = true end
  return J.list
end

-- one FC write, safety rule 1: disarmed check → fresh read + layout check → backup → write → EEPROM →
-- read back → verify. j = { read, readArg, parse(b) → old | nil, payload(old) → bytes | nil, msg, write,
-- verify(old2) → bool, name }. done(ok, text)
local function safeWrite(wgt, j, done, step)
  local st, m = wgt.st, wgt.msp
  local api = st.fc.api and st.fc.api.v
  local uid = st.craft and st.craft.uid or "unknown"
  step = step or function() end
  -- a value being tried lives in the FC's RAM: any EEPROM save would keep it, so nothing else saves meanwhile
  if wgt.tune.trial then return done(false, "Keep or revert the values you are trying in TUNE first") end
  step("Checking disarmed")
  m.request(150, nil, function(b)
    local s0 = b and P.statusEx(b, api)
    if not s0 then return done(false, "No reply from the FC. Check the battery is plugged in") end
    if s0.armed then return done(false, "Armed - nothing written") end
    step("Reading")
    m.request(j.read, j.readArg, function(rb)
      local old = rb and j.parse(rb)
      if not old then return done(false, "Unknown layout - left as it is") end
      local pl, why = j.payload(old)
      if not pl then return done(false, why or "Nothing to change") end
      if not store.save(uid .. "-bak-" .. j.read, { hex = T.hex(rb) }) then   -- backup first, or nothing
        return done(false, "Backup could not be saved (SD card full?) - nothing written")
      end
      step("Writing")
      local function save()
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
      end
      m.request(j.write, pl, function(_, e1)
        if not e1 then return save() end
        if e1 == "error" then return done(false, "The FC refused the write - nothing changed") end
        if e1 == "refused" then return done(false, (m.why or "Not safe") .. " - nothing written") end
        if e1 ~= "timeout" then return done(false, "Interrupted - the FC may run the new value until power-off. Reopen to check") end
        step("Checking")                                          -- a write is never sent twice: read it back
        m.request(j.read, j.readArg, function(back)
          local now = back and j.parse(back)
          if now and j.verify(now) then save() else done(false, "No reply from the FC. Nothing changed") end
        end)
      end, true)
    end)
  end)
end

-- a tile: title, one line of what is there now, tap opens it (off = greyed, no tap)
-- fig() = { "670", "°/s" }: the one value that matters, large at the foot of the tile (an instrument, not a button)
-- one line of text in w px: a longer one is cut with "..."
local function fit(s, w, f)
  if textW(s, f) <= w then return s end
  local k = #s
  while k > 1 and textW(string.sub(s, 1, k) .. "...", f) > w do k = k - 1 end
  return string.sub(s, 1, k) .. "..."
end
local function tile(x, y, w, h, title, sub, fn, off, fig)
  hit(x, y, w, h, off and function() end or fn)
  box(x, y, w, h, C.surface, 8)
  if type(title) == "string" then title = fit(title, w - 60, F_B + BOLD) end   -- clear of the dot and chevron
  text(x + 10, y + 8, w - 20, title, F_B + BOLD, off and C.muted or C.text)
  text(x + 10, y + 34, w - 20, sub, F_S, C.muted)
  if fig and h >= 110 then                       -- fig: a function, read live like the line above
    local function num() local f = fig(); return f and f[1] or "" end
    text(x + 10, y + h - 50, w - 20, num, F_V, C.text)
    local u = text(x + 14, y + h - 30, w - 24, function() local f = fig(); return f and f[2] or "" end, F_S, C.muted)
    live(u, "x", function() return x + 14 + textW(num(), F_V) end)
  end
  if not off then icon(x + w - 24, y + 12, "chev_w") end
end

-- the row on top of a sub-page opened from tiles: "< Tab" and the sub-page's name
-- an on / off switch (42 x 18): knob right + accent = on; the word next to it says it too
local function switchPill(x, y, on)
  box(x, y, 42, 18, on and C.accent or C.rule, 9)
  box(on and x + 26 or x + 2, y + 2, 14, 14, on and C.dark or C.text, 7)
end

local function backRow(wgt, page, label, title)
  button(4, 4, 84, 36, "< " .. label, function() wgt.goSub(page, nil) end, C.surface, C.text, F_S)
  text(100, 12, 300, title, F_B + BOLD, C.text)
end

local POS = { [0] = "up", "mid", "down" }

local function swLabel(sw)
  local n, p = string.sub(sw, 1, -2), tonumber(string.sub(sw, -1))
  if string.sub(n, 1, 2) == "SW" then return n .. (p == 2 and " on" or " off") end   -- a 6POS button
  return n .. " " .. (POS[p] or "?")
end

-- a short picker: every choice in view as a button, the current one selected; tap = choose and close
-- the sim's switches, asked once when a sim starts (SWITCHES > Sim changes them later)
local function simAskOverlay(wgt, W, H)
  local a = wgt.simAsk
  if not a then return end
  cover(W, H, 0)
  text(16, 24, W - 32, a == "arm" and "Sim: your ARM switch" or "Sim: a Reset switch?", F_T, C.text)
  text(16, 70, W - 32, a == "arm" and "Flip the switch you arm with in the sim." or "Flip the switch that resets or respawns.", F_B, C.text)
  text(16, 96, W - 32, a == "arm" and "TXled then shows armed when it is on." or "TXled flashes green again on a reset.", F_S, C.muted)
  text(16, 140, W - 32, "Waiting for a switch to move...", F_B, C.accent)
  button(W - 140, H - 60, 124, 44, "Skip", function()
    wgt.set[a == "arm" and "simArm" or "simReset"] = "-"; store.save("settings", wgt.set)
    wgt.ltPick = nil; wgt.simAsk = a == "arm" and not wgt.set.simReset and "reset" or nil; wgt.dirty = true
  end, C.surface, C.text)
end
-- a season's show plays: one quiet bar above the tabs, Keep or Turn off (off for this season; Settings has Seasons)
local SSN = { hanukkah = "Hanukkah", xmas = "Christmas", halloween = "Halloween" }
local function seasonBar(wgt, W, H)
  local z = wgt.ssn
  if not z or z.seen or wgt.pick then return end
  local y = H - 100
  box(2, y - 2, W - 4, 52, C.bg, 12)                 -- a gap round it: it floats above the page
  box(4, y, W - 8, 48, C.rule, 10)
  box(5, y + 1, W - 10, 46, C.surface, 9)
  text(16, y + 6, W - 230, SSN[z.n] .. " lights", F_B + BOLD, C.text)
  text(16, y + 26, W - 230, "On the rings today, on the ground", F_S, C.muted)
  button(W - 210, y + 6, 96, 36, "Keep", function() z.seen = true; wgt.dirty = true end, C.rule, C.text, F_S)
  button(W - 108, y + 6, 96, 36, "Turn off", function()
    wgt.set.ssnOff = z.n .. z.y; store.save("settings", wgt.set)
    wgt.ssn = nil; if wgt.lt then wgt.lt.season(nil) end; wgt.dirty = true
  end, C.rule, C.text, F_S)
end
local function pickOverlay(wgt, W, H)
  local pk = wgt.pick
  if not pk then return end
  cover(W, H, 0)
  button(4, 4, 84, 36, "< Back", function() wgt.pick = nil; wgt.dirty = true end, C.surface, C.text, F_S)
  text(100, 12, W - 110, pk.title, F_B + BOLD, C.text)
  local n = #pk.list
  local cols = pk.cols or (n <= 4 and n or 3)
  local bw = floor((W - 8 - (cols - 1) * 6) / cols)
  local bh = n <= 4 and 72 or 56
  for k, o in ipairs(pk.list) do
    local x, y = 4 + ((k - 1) % cols) * (bw + 6), 60 + floor((k - 1) / cols) * (bh + 6)
    local on = o[2] == (pk.cur or false) or (type(o[2]) == "number" and type(pk.cur) == "number" and math.abs(o[2] - pk.cur) < 0.01)
    local mine = o[4] and not on                       -- o[4]: saved by you: an outlined tile (the line under says where it applies)
    button(x, y, bw, bh, "", function() wgt.pick = nil; pk.set(o[2]); wgt.dirty = true end, on and C.accent or mine and C.muted or C.surface)
    if mine then box(x + 1, y + 1, bw - 2, bh - 2, C.bg, 5) end
    K.hits[#K.hits][7] = o[1]
    if on then K.ringAt = #K.hits end
    if o[5] then                                       -- o[5]: a picture of the choice, right; name and line left
      text(x + 10, y + floor(bh / 2) - 19, bw - 100, o[1], F_B, on and C.dark or C.text)
      if o[3] then text(x + 10, y + floor(bh / 2) + 2, bw - 100, o[3], F_S, on and C.dark or C.muted) end
      mk("image", { x = x + bw - 82, y = y + floor((bh - 24) / 2), w = 72, h = 24, file = o[5] })
    else
      text(x + 6, y + (o[3] and floor(bh / 2) - 18 or floor(bh / 2) - 10), bw - 12, o[1], F_B, on and C.dark or C.text, CENTER)
      if o[3] then text(x + 6, y + floor(bh / 2) + 2, bw - 12, o[3], F_S, on and C.dark or C.muted, CENTER) end
    end
  end
  if pk.note then text(8, 60 + math.ceil(n / cols) * (bh + 6) + 6, W - 16, pk.note, F_S, C.muted) end
end

---------------------------------------------------------------- LINK > Find (runs on every page: puts ELRS back)
-- ELRS power choices as mW (1-based, blanks skipped), the module's own index for each, and the one in use
local function elrsPowers(E)
  local f = E and E.f.power
  if not (f and f.options) then return nil end
  local P, map, cur = {}, {}, nil
  for k, o in ipairs(f.options) do
    -- EU LR1121 "25/250": sub-GHz (capped at 25) / 2.4 GHz; the 2.4 GHz figure is used (on 868 MHz Find's learning absorbs it)
    local mw = tonumber(o) or tonumber(string.match(o, "/(%d+)"))
    if mw then P[#P + 1] = mw; map[#P] = k - 1; if k - 1 == f.value then cur = #P end end
  end
  return P, map, cur
end
-- put the ELRS settings back as they were before Find changed them (one write at a time, in tick)
local function findRestore(wgt)
  local r = wgt.find.restore()
  if not r or not fsx.mine(r.model) then return end   -- only this Receiver number's own
  wgt.findQ, wgt.findBad, wgt.findQAt = {}, nil, getTime()
  if wgt.elrs and wgt.elrs.state == "failed" and wgt.elrs ~= wgt.bindE then wgt.elrs = nil end   -- read the module again
  if wgt.elrs then wgt.elrs.result = nil end                -- an earlier write's result is not this one's
  if r.power then wgt.findQ[#wgt.findQ + 1] = { "power", r.power } end
  if r.dyn then wgt.findQ[#wgt.findQ + 1] = { "dyn", r.dyn } end
  if r.rate then wgt.findQ[#wgt.findQ + 1] = { "rate", r.rate } end
end
local function findTick(wgt, now)
  local Fd, E, st, i = wgt.find, wgt.elrs, wgt.st, wgt.inp
  -- putting the ELRS settings back may lower the power: never while the quad may fly (armed, failsafe, ARM switch on)
  local calm = not st.armed and not st.failsafe and not fsx.armSwitch(st.fc.ranges)
  if wgt.findQ then                               -- restoring: next write once the module is idle (and calm)
    if not calm then wgt.findQAt = getTime()       -- the wait while the quad may fly does not count
    elseif getTime() - wgt.findQAt > 3000 then     -- 30 s on the bench and not done (module gone?): stop, keep the backup
      wgt.findQ, wgt.findBad = nil, nil
      wgt.findMsg = "Could not put the ELRS settings back: check in the ELRS Lua"
      wgt.dirty = true
      return
    end
    if E and calm and (E.state == "done" or E.state == "failed") then
      if E.state == "failed" or E.result == "failed" then wgt.findBad = true end   -- each write is read back
      E.result = nil
      local q = not wgt.findBad and table.remove(wgt.findQ, 1)
      if q then
        if not E.set(q[1], q[2], now) then wgt.findBad = true end   -- that choice is gone (another module)
      else
        local good = not wgt.findBad
        wgt.findQ, wgt.findBad = nil, nil
        wgt.findMsg = good and "ELRS settings put back" or "Could not put the ELRS settings back: check in the ELRS Lua"
        if good then Fd.forget(); fsx.del(FINDF) end          -- a failure keeps the backup for another try
        wgt.dirty = true
      end
    end
    return
  end
  if not (wgt.page == "LINK" and wgt.sub.LINK == "FIND") then
    wgt.findSt, wgt.findWant = nil, nil
    if wgt.lt and wgt.findLive then wgt.lt.find(nil) end
    if Fd.restore() and wgt.findLive and calm then wgt.findLive = nil; findRestore(wgt) end   -- left Find: back as it was
    -- (not calm: the "Put ELRS back" button waits on LINK until it is)
    return
  end
  if not wgt.findLive and not Fd.restore() then Fd.fresh() end   -- a new search: nothing from the last one
  wgt.findLive = true
  local P, map, cur = elrsPowers(E)
  local s = Fd.step(now, { link = i.link, armed = st.armed, rss1 = i.rss1, rss2 = i.rss2, ant = i.ant, lq = i.lq, snr = i.snr,
    tpwr = i.pwr, powers = P, powerIdx = cur, gps = i.gps, sats = i.sats })
  wgt.findSt = s
  -- Lights: the rings tick faster as the path loss drops. shortcut: 120 dB far .. 50 dB close, tune on the field
  if wgt.lt then wgt.lt.find(s.pathLoss and max(0, min(1, (120 - s.pathLoss) / 70)) or 0) end
  if s.want and P and map[s.want] and s.want ~= cur and E and E.state == "done" then
    if Fd.backup({ power = E.f.power.value, dyn = E.f.dyn and E.f.dyn.value, rate = E.f.rate and E.f.rate.value, model = fsx.rxKey() }) then
      if not wgt.demo then fsx.write(FINDF, Fd.serialize()) end   -- survives a power-off inside Find (banner on the next start)
    end
    if E.f.dyn and E.f.dyn.value ~= 0 then E.set("dyn", 0, now)    -- Dynamic power off first, or the module overrides it
    else E.set("power", map[s.want], now) end
    if playHaptic then playHaptic(10, 0) end
  elseif wgt.findWant and E and E.state == "done" then             -- a manual step waiting for Dynamic power to go off
    E.set("power", wgt.findWant, now); wgt.findWant = nil
  end
  if s.tone and now >= (wgt.toneAt or 0) and playTone then        -- vario-style: pitch and rate follow the signal
    playTone(s.tone.freq, s.tone.len, 0, PLAY_NOW or 0)
    wgt.toneAt = now + s.tone.len + s.tone.pause
  end
end

---------------------------------------------------------------- pack summary

-- one small chart: dots per 2 s point, gaps where disarmed; y from lo..hi
local function chart(x, y, w, h, line, idx, lo, hi, title, col, fmt, low)
  box(x, y, w, h, C.surface, 4)
  local tMax = max(1, line[#line] and line[#line][1] or 1)   -- time only grows along the line
  if not low then for _, p in ipairs(line) do if p[idx] then low = min(low or 1e9, p[idx]) end end end   -- a saved log
  text(x + 4, y + 1, w - 8, title .. (low and (" - low " .. string.format(fmt, low)) or ""), F_S, C.muted)
  local step = max(1, math.ceil(#line / 48))         -- ~48 points: the shape, not lab precision
  -- each point is worked out when it is drawn, a few per refresh: the build frame stays small (CPU limit)
  local sy, sx = (h - 18) / (hi - lo), (w - 6) / tMax
  local function dot(p)
    local v = p[idx]
    if v then box(x + 2 + floor(p[1] * sx), y + h - 3 - floor((min(hi, max(lo, v)) - lo) * sy), 3, 3, col, 1) end
  end
  for k = 1, #line, step do
    local p = line[k]
    K.later[#K.later + 1] = function() dot(p) end
  end
end

local function pageSummary(wgt, W, H, S)
  local st = wgt.st
  local c = st.craft
  local lg = S.log
  if lg then                                   -- a flight from CRAFT > Logs: back, older / newer
    local older, newer = wgt.logs.neighbours(c.uid, lg)
    button(4, 2, 80, 36, "< Logs", function() wgt.logRow = nil; wgt.dirty = true end, C.surface, C.text, F_S)
    text(90, 10, 220, lg.date .. "  " .. lg.time .. (lg.pack and ("  pack #" .. lg.pack) or ""), F_B + BOLD, C.text)
    button(W - 156, 2, 74, 36, "Older", function() if older then wgt.logRow = older; wgt.dirty = true end end,
      C.surface, older and C.text or C.muted, F_S)
    button(W - 78, 2, 74, 36, "Newer", function() if newer then wgt.logRow = newer; wgt.dirty = true end end,
      C.surface, newer and C.text or C.muted, F_S)
  else
    text(8, 10, 300, "Pack summary - " .. S.arms .. (S.arms == 1 and " arm" or " arms"), F_B + BOLD, C.text)
    -- Pack #: numbers a pack so CRAFT > Packs can follow it (one tap, then pick 1-12)
    button(W - 214, 2, 108, 36, wgt.packNo and ("Pack #" .. wgt.packNo) or "Pack #?", function() wgt.packPick = true; wgt.dirty = true end,
      C.surface, wgt.packNo and C.text or C.muted, F_S)
    button(W - 100, 2, 96, 36, "Close", function() wgt.closeSummary() end, C.rule)
  end
  local times = hist(c, "hTime")
  local avgT = #times >= 3 and FL.median(times)
  local tm = not lg and model.getTimer and model.getTimer(0)
  tm = tm and (tm.mode or 0) ~= 0 and tm.value
  local tiles = {
    { "Armed time", fmtTime(S.time), tm and ("timer 1 " .. fmtTime(tm)) or avgT and ("usual " .. fmtTime(avgT)) or "" },
    { "Used mAh", S.mah and tostring(S.mah) or "-", S.mah and S.pctCap and (S.pctCap .. "% of " .. wgt.cap) or (S.mah and "" or "no current sensor") },
    { "Min battery", S.vLoadMin and string.format("%.2f V", S.vLoadMin) or "-", S.restAfter and string.format("rest %.2f", S.restAfter) or "per cell" },
    { "Max current", S.aPeak and (floor(S.aPeak + 0.5) .. " A") or "-", S.aAvg and ("avg " .. floor(S.aAvg + 0.5) .. " A") or "" },
  }
  local tw = floor((W - 8 - 12) / 4)
  local th = H >= 300 and 54 or 48
  local cy = 40 + th + 4                       -- charts start
  local iy = H - 46 - 22                       -- info line
  local ch1 = floor((iy - 4 - cy) * 0.55)
  for k, t in ipairs(tiles) do
    local x = 4 + (k - 1) * (tw + 4)
    box(x, 40, tw, th, C.surface, 6)
    text(x + 6, 41, tw - 8, t[1], F_S, C.muted)
    text(x + 6, 54, tw - 8, t[2], F_B + BOLD, C.text)
    text(x + 6, 40 + th - 18, tw - 8, t[3], F_S, C.muted)
  end
  -- two charts sharing time (never one chart with two scales)
  local lo = S.lineLo or {}
  chart(4, cy, 232, ch1, S.line, 2, 3.0, 4.35, "V/cell", C.accent, "%.2f", lo[2])
  chart(4, cy + ch1 + 4, 232, iy - 4 - cy - ch1 - 4, S.line, 3, 0, 100, "LQ %", C.info, "%d", lo[3])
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
  if wgt.packPick and not lg then
    cover(W, H, 0)
    text(8, 10, W - 16, "Which pack was this? The number stays with this flight in the log.", F_B, C.text)
    local sug = wgt.lastPackNo and (wgt.lastPackNo % 12 + 1)
    local bw = floor((W - 8 - 5 * 6) / 6)
    for n = 1, 12 do
      local x, y = 4 + ((n - 1) % 6) * (bw + 6), 50 + floor((n - 1) / 6) * 60
      button(x, y, bw, 52, "#" .. n, function()
        wgt.packNo, wgt.packPick = n, nil
        if wgt.logged and c and c.uid then wgt.logs.setLastPack(c.uid, n) end
        wgt.dirty = true
      end, n == (wgt.packNo or sug) and C.accent or C.surface, n == (wgt.packNo or sug) and C.dark or C.text)
    end
    button(4, H - 46 - 44, 120, 40, "Cancel", function() wgt.packPick = nil; wgt.dirty = true end, C.rule)
    if wgt.packNo then
      button(W - 164, H - 46 - 44, 160, 40, "No number", function()
        wgt.packNo, wgt.packPick = nil, nil
        if wgt.logged and c and c.uid then wgt.logs.setLastPack(c.uid, nil) end
        wgt.dirty = true
      end, C.rule)
    end
  end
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
  if opt(wgt, "ArmedPic") ~= 1 or wgt.page ~= "FLY" or not st.armed or st.link ~= "up" or wgt.picOff then return nil end
  local cells = packCells(wgt)
  local bc = st.fc.battery
  if cells and i.v and i.v / cells < ((bc and bc.min) or 3.3) then return nil end     -- LAND NOW: back to FLY
  local c = st.craft
  return picFile(c and c.name or "all")
end

local function pagePicture(wgt, W, H, file)
  local i = setmetatable({}, { __index = function(_, k) return wgt.inp[k] end })
  mk("image", { x = 0, y = 0, w = W, h = H - 46, file = file, fill = true })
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

---------------------------------------------------------------- tab files
-- each tab_*.lua is loaded the first time its tab opens (RAM, and main's 200-locals limit), with this kit
local UI = { C = C, K = K, P = P, T = T, F_S = F_S, F_B = F_B, F_T = F_T, floor = floor, min = min, max = max,
  box = box, text = text, button = button, cover = cover, hit = hit, icon = icon, live = live, store = store, mk = mk,
  backRow = backRow, tile = tile, forgetPreset = function(wgt) wgt.qpUid = nil end, F_V = F_V, FINDF = FINDF, SIMNAME = SIMNAME, elrsPowers = elrsPowers,
  findRestore = findRestore, fsx = fsx, margin = margin, modCheckNow = modCheckNow, safeWrite = safeWrite,
  simKind = simKind, FL = FL, TESTED = TESTED, VERSION = VERSION, X = X, auxName = auxName,
  craftTips = craftTips, fmtTime = fmtTime, hist = hist, knownCrafts = knownCrafts, moved = moved, opt = opt,
  packCells = packCells, rangeOf = rangeOf, swLabel = swLabel, switchPill = switchPill, today = today, pageSummary = pageSummary,
  chUs = chUs, rangeOn = rangeOn, turtleOn = turtleOn, switchRows = switchRows, tlm = tlm, fit = fit }
local TABF = {}
local function tab(name)
  UI.usbStart, UI.lightsGet, UI.lightsOwn, UI.lightsSave = usbStart, lightsGet, lightsOwn, lightsSave   -- set further down
  if not TABF[name] then
    local f = loadScript(DIR .. "tab_" .. name .. ".lua")
    if not f then error("tab_" .. name .. ".lua is missing: copy the whole QuadDeck folder again", 0) end
    TABF[name] = f()(UI)
  end
  return TABF[name]
end

---------------------------------------------------------------- build / refresh
local function build(wgt)
  local W, H = LCD_W, LCD_H
  local ac = opt(wgt, "Accent") or 0
  if wgt.accent ~= ac then wgt.accent = ac; initColors(ac) end
  local nav = wgt.page == "FLY" and wgt.navOn and wgt.st.craft and wgt.st.craft.nav == "1"
  local tn = wgt.page ~= "FLY" and string.lower(wgt.page) or nav and "nav"
  if tn and not TABF[tn] then tab(tn); wgt.dirty = true; return end   -- the tab's file loads in this frame, its screen builds in the next
  lvgl.clear()
  for k in pairs(K) do K[k] = nil end
  K.live, K.hits, K.later, K.fast, K.building, K.made = {}, {}, {}, {}, true, 0
  box(0, 0, W, H, C.bg)
  local S = wgt.page == "FLY" and wgt.sumOpen and wgt.summary()
  local pic = picMode(wgt)
  if pic then pagePicture(wgt, W, H, pic)
    K.flash = mk("rectangle", { x = 0, y = 0, w = 10, h = 10, filled = false, thickness = 2, color = C.info, rounded = 8 })
  K.ring = mk("rectangle", { x = 0, y = 0, w = 10, h = 10, filled = false, thickness = 3, color = C.info, rounded = 8 }); K.ring:hide()
    K.flash:hide()
    wgt.dirty = false
    K.building = false
    return
  elseif S then pageSummary(wgt, W, H, S)
  elseif nav then tab("nav").page(wgt, W, H)
  elseif wgt.page == "FLY" then pageFly(wgt, W, H)
  elseif wgt.page == "CRAFT" then tab("craft").page(wgt, W, H)
  elseif wgt.page == "SWITCHES" then tab("switches").page(wgt, W, H)
  elseif wgt.page == "LINK" then tab("link").page(wgt, W, H)
  elseif wgt.page == "TUNE" then tab("tune").page(wgt, W, H)
  else pageSoon(wgt, W, H, wgt.page) end
  tabs(wgt, W, H)
  if wgt.page == "TUNE" then tab("tune").overlay(wgt, W, H) end
  if wgt.page == "LINK" then tab("link").overlay(wgt, W, H); tab("link").vtx(wgt, W, H) end
  if wgt.page == "CRAFT" then tab("craft").cal(wgt, W, H); tab("craft").wizard(wgt, W, H) end
  seasonBar(wgt, W, H)
  pickOverlay(wgt, W, H)
  simAskOverlay(wgt, W, H)
  if lvgl.isFullScreen and not lvgl.isFullScreen() then           -- touch is off until the user opens full screen
    local y = wgt.st.armed and H - 46 or 0                          -- armed: keep the flight data, cover only the tabs
    cover(W, H, y)
    if not wgt.st.armed then                                      -- hold to open: EdgeTX's own long press
      local cy = floor(H / 2)
      mk("image", { x = 0, y = 0, w = W, h = H, file = DIR .. "img/topo.png" })   -- faint map lines, this screen only
      mk("image", { x = floor((W - 112) / 2), y = cy - 104, w = 112, h = 112, file = DIR .. "img/logo_112.png" })   -- the thing to press
      local wq, wd = textW("Quad", F_T), textW("Deck", F_T)
      text(floor((W - wq - wd) / 2), cy + 16, wq + 4, "Quad", F_T, C.text)
      text(floor((W - wq - wd) / 2) + wq, cy + 16, wd + 4, "Deck", F_T, C.accent)
      text(0, cy + 58, W, "Hold the logo to open QuadDeck", F_B, C.text, CENTER)
      text(0, H - 26, W, "Then choose Full screen if a menu opens. Long RTN: back to EdgeTX", F_S, C.muted, CENTER)
    else
      text(0, H - 34, W, "Touch and hold, then Full screen, to use the tabs", F_S, C.muted, CENTER)
    end
  end
  K.flash = mk("rectangle", { x = 0, y = 0, w = 10, h = 10, filled = false, thickness = 2, color = C.info, rounded = 8 })
  K.ring = mk("rectangle", { x = 0, y = 0, w = 10, h = 10, filled = false, thickness = 3, color = C.info, rounded = 8 }); K.ring:hide()
  K.flash:hide()
  wgt.dirty = false
  K.building = false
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
usbSaved = function()
  local f = io.open(USBF, "r"); if not f then return end
  local s = io.read(f, 200) or ""; io.close(f)
  local name, m, sf = string.match(s, "^(.-)|([%d,%-]+)|([%d,]*)$")
  if not name or (name ~= fsx.modelKey() and name ~= fsx.modelName()) then return end
  local v = {}
  for n in string.gmatch(m, "[%-%d]+") do v[#v + 1] = tonumber(n) end
  if #v ~= 5 then return end
  local idx = {}
  for n in string.gmatch(sf, "%d+") do idx[#idx + 1] = tonumber(n) end
  return v, idx
end
local function ledsOff()
  if not setRGBLedColor then return end
  for i = 0, (LED_STRIP_LENGTH or 64) - 1 do setRGBLedColor(i, 0, 0, 0) end   -- a button in use as a switch refuses: skip it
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
  io.write(f, fsx.modelKey(), "|", table.concat({ m.Type, m.subType or 0, m.modelId or 0, m.firstChannel or 0, m.channelsCount or 16 }, ","),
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
usbStop = function(wgt)
  local v, idx = usbSaved()
  if not v then return end
  model.setModule(0, { Type = v[1] })                    -- Type first: it resets the other fields
  model.setModule(0, { subType = v[2], modelId = v[3], firstChannel = v[4], channelsCount = v[5] })
  local lt = wgt.ltCfg and wgt.ltCfg.on                  -- TXled on: its LED lines stay paused, kept with TXled's
  for _, i in ipairs(lt and lightsOwn(wgt, true, idx) and {} or idx) do
    local cf = model.getCustomFunction(i)
    if cf and cf.func == RGB_SF then cf.active = 1; model.setCustomFunction(i, cf) end
  end
  local f = io.open(USBF, "w"); if f then io.close(f) end           -- emptied: no restore pending
  if not lt then lightsOwn(wgt, false) end              -- TXled turned off during the sim: its lines back now
end

-- Lights: the engine (lights.lua) loads the first time it is needed. LEDs go out with setRGBLedColor; a SW
-- button that has a switch set refuses it (returns false): its colour then goes as setCFSLedColor's override,
-- and no colour cancels the override (the model's own on / off colours come back).
local LIGHTF, LIGHTSF = DIR .. "lights.txt", DIR .. "lightsf.txt"
local SWS = { "SA", "SB", "SC", "SD", "SE", "SF", "SG", "SH", "SW1", "SW2", "SW3", "SW4", "SW5", "SW6" }
lightsGet = function(wgt)
  if not wgt.lt then
    wgt.ltInUse = wgt.ltInUse or {}
    wgt.lt = loadScript(DIR .. "lights.lua")()({
      set = function(i, r, g, b)
        local took = setRGBLedColor(i, r or 0, g or 0, b or 0) ~= false
        local bt = wgt.lt.layout.buttons or {}
        if wgt.ltBtnOf ~= bt then wgt.ltBtnOf, wgt.ltBtnJ = bt, {}; for j, id in ipairs(bt) do wgt.ltBtnJ[id] = j end end
        local j = wgt.ltBtnJ[i]                          -- LED id -> SW1-SW6, built once (this runs for every LED change)
        if j then
          wgt.ltInUse[j] = not took                      -- refused = the button has a switch use set in the model
          if not took and setCFSLedColor then if r then setCFSLedColor("SW" .. j, r, g, b) else setCFSLedColor("SW" .. j) end end
        end
      end,
      apply = function() applyRGBLedColors() end, noRings = wgt.set and wgt.set.rings == 0 })
    wgt.ltCfg, wgt.ltFrom = wgt.lt.config(wgt.lt.parse(fsx.read(LIGHTF))), LIGHTF
  end
  return wgt.lt
end
-- a quad can have its own looks (TXled > "This quad"): crafts/<uid>-lt.txt. On / off stays radio-wide.
local function ltPath(wgt)
  local c = wgt.st.craft
  return c and c.ltOwn == "1" and c.uid and (DIR .. "crafts/" .. c.uid .. "-lt.txt") or LIGHTF
end
local function ltLoad(wgt, p)                    -- on a quad change, disarmed only (nothing changes in flight)
  local on = wgt.ltCfg and wgt.ltCfg.on
  wgt.ltCfg, wgt.ltFrom = wgt.lt.config(wgt.lt.parse(fsx.read(p))), p
  wgt.ltCfg.on = on
  wgt.dirty = true
end
lightsSave = function(wgt, cfg)
  wgt.ltCfg = wgt.lt.config(cfg)
  local p = ltPath(wgt)
  wgt.ltFrom = p
  fsx.write(p, wgt.lt.serialize(wgt.ltCfg))
  if p ~= LIGHTF then                            -- on / off is kept in the radio-wide file too
    local g = wgt.lt.config(wgt.lt.parse(fsx.read(LIGHTF)))
    if g.on ~= wgt.ltCfg.on then g.on = wgt.ltCfg.on; fsx.write(LIGHTF, wgt.lt.serialize(g)) end
  end
end
-- one LED owner: Lights on pauses this model's RGB LED special functions (saved first), off puts them back
-- lightsf.txt: one line per model, "<model file name>|<paused special function lines>" (older lines: the model
-- name). Each model's own line is written before anything changes and put back only on that model.
-- also = lines another owner (USB sim) already paused, kept in this line from now on
lightsOwn = function(wgt, on, also)
  if wgt.demo then return true end
  local me, nm, rows, mine = fsx.modelKey(), fsx.modelName(), {}, nil
  for l in string.gmatch(fsx.read(LIGHTSF) or "", "[^\n]+") do
    local name, list = string.match(l, "^(.*)|([%d,]*)$")
    if name == me or name == nm then mine = (mine and (mine .. ",") or "") .. list elseif name then rows[#rows + 1] = l end
  end
  local function save(extra)
    if extra then rows[#rows + 1] = extra end
    return fsx.write(LIGHTSF, #rows > 0 and (table.concat(rows, "\n") .. "\n") or "")
  end
  if on then                                           -- lines still active (added since, a copied model) join the list
    local idx, has, new = {}, {}, {}
    for n in string.gmatch(mine or "", "%d+") do if not has[n] then has[n] = true; idx[#idx + 1] = n end end
    for _, i in ipairs(also or {}) do if not has[tostring(i)] then has[tostring(i)] = true; idx[#idx + 1] = i end end
    for i = 0, 63 do
      local cf = model.getCustomFunction(i)
      if not cf then break end
      if cf.func == RGB_SF and cf.active == 1 then new[#new + 1] = i; if not has[tostring(i)] then idx[#idx + 1] = i end end
    end
    if mine and #new == 0 and not also then return true end   -- already paused on this model, nothing new
    if not save(me .. "|" .. table.concat(idx, ",")) then return false end   -- nothing changes unless saved
    for _, i in ipairs(new) do local cf = model.getCustomFunction(i); cf.active = 0; model.setCustomFunction(i, cf) end
    return true
  end
  if not mine then return true end
  if usbSaved() then return true end                   -- USB sim: the LEDs stay off; its Stop puts these back too
  for n in string.gmatch(mine, "%d+") do
    local cf = model.getCustomFunction(tonumber(n))
    if cf and cf.func == RGB_SF then cf.active = 1; model.setCustomFunction(tonumber(n), cf) end
  end
  if not string.find(mine, "%d") and setRGBLedColor and applyRGBLedColors then   -- the model has no LED line of its
    for i = 0, (BLING_LED_STRIP_LENGTH or LED_STRIP_LENGTH or 0) - 1 do setRGBLedColor(i, 0, 0, 0) end   -- own: dark,
    applyRGBLedColors()                                                            -- not frozen on our last colour
  end
  save()
  return true
end
local function swPos(name)
  local v = getValue(name)
  if type(v) ~= "number" then return nil end
  return v < -300 and 0 or v > 300 and 2 or 1
end
local function swOn(v) return v and v ~= "-" and swPos(string.sub(v, 1, -2)) == tonumber(string.sub(v, -1)) end   -- "SA2"
local function lightsTick(wgt)
  local Lt = wgt.lt
  if not Lt and not (wgt.ltPick and wgt.ltPick.arm) then return end   -- (Sim > ARM switch works without lights)
  if Lt and not wgt.st.armed and wgt.ltFrom ~= ltPath(wgt) then ltLoad(wgt, ltPath(wgt)) end   -- another quad, its own looks
  local st, i, cfg = wgt.st, wgt.inp, wgt.ltCfg
  if wgt.ltPick then                                   -- "+ Switch": the first switch that moves is the one
    local p = wgt.ltPick
    if not p.pos then p.pos = {}; for _, n in ipairs(SWS) do p.pos[n] = swPos(n) end
    else
      -- (in a 6POS group one press turns a button on and the last one off together: the one going on wins)
      local pickN, pickV
      for _, n in ipairs(SWS) do
        local v = swPos(n)
        if v and p.pos[n] and v ~= p.pos[n] and (not pickN or (v == 2 and string.sub(n, 1, 2) == "SW")) then pickN, pickV = n, v end
      end
      for _, n in ipairs(pickN and { pickN } or {}) do
        local v = pickV
        if p.arm then                                  -- Sim ARM / Reset switch: kept in the settings
          wgt.ltPick, wgt.set[p.key or "simArm"], wgt.dirty = nil, n .. v, true
          if p.ask then wgt.simAsk = p.key == "simArm" and not wgt.set.simReset and "reset" or nil end
          store.save("settings", wgt.set)
          break
        end
        do
          wgt.ltPick, wgt.ltNewSw = nil, n .. v
          wgt.ltEdit = { key = "new", title = swLabel(n .. v) .. " look", sw = n .. v,
            look = { effect = "breathe", color = { 0, 60, 255 }, color2 = { 0, 0, 0 }, bright = 0.3 } }
          Lt.preview(wgt.ltEdit.look); wgt.dirty = true
          break
        end
      end
    end
    -- 15 s: gave up. The sim's own ARM / Reset question waits for a switch or Skip (timing it out asked again at
    -- once: the whole screen was rebuilt every 15 s while a sim ran)
    if wgt.ltPick and not p.ask and getTime() - p.at > 1500 then wgt.ltPick = nil; wgt.dirty = true end
  end
  if not Lt then return end
  if st.armed and wgt.ltEdit then wgt.ltEdit = nil; Lt.preview(nil); wgt.dirty = true end
  if wgt.ltShowUntil and (st.armed or wgt.page ~= "CRAFT" or wgt.sub.CRAFT ~= "LIGHTS") then   -- a theme show runs
    wgt.ltShowUntil = nil; if not wgt.ltEdit then Lt.preview(nil) end                           -- while TXled is open
  end
  -- the greeting, once at start on the ground; a season's show if today is one (and not turned off for it)
  if not wgt.ltBoot and cfg.on then
    wgt.ltBoot = true
    if not st.armed then
      Lt.hello(243, 191, 45, true)
      local d = getDateTime and getDateTime()
      local n = cfg.seasons ~= "off" and d and Lt.seasonOf(d.year, d.mon, d.day)
      if n and cfg.seasons ~= "all" and cfg.seasons ~= n then n = nil end
      if n and (wgt.set or {}).ssnOff ~= n .. d.year then Lt.season(n); wgt.ssn = { n = n, y = d.year }; wgt.dirty = true end
    end
  end
  if wgt.ssn and cfg.seasons ~= "all" and cfg.seasons ~= wgt.ssn.n then wgt.ssn = nil; Lt.season(nil); wgt.dirty = true end
  if wgt.ssn and st.armed and not wgt.ssn.seen then wgt.ssn.seen = true; wgt.dirty = true end   -- arming = Keep (the show is ground only)
  -- a profile changed (a switch, Betaflight, TUNE): the "done" flash, on the ground (STATUS_EX: 1-5 s)
  local fs = st.link == "up" and st.fc and st.fc.status
  local pk = fs and fs.pidProfile and (fs.pidProfile .. "/" .. tostring(fs.rateProfile)) or nil
  if pk and wgt.ltProf and pk ~= wgt.ltProf and not st.armed then Lt.flash(true) end
  wgt.ltProf = pk
  local sk = simKind(wgt) ~= nil                       -- a sim session starts: the same flash (needs "In a sim" on)
  if sk and wgt.ltSim == false then Lt.flash(true) end
  wgt.ltSim = sk
  -- trying an In flight choice (TXled): a few seconds on the ground, while that page is open
  if wgt.ltTry and (st.armed or wgt.page ~= "CRAFT" or wgt.sub.CRAFT ~= "LIGHTS" or getTime() - wgt.ltTry > 800) then
    wgt.ltTry = nil; Lt.try(nil)
  end
  -- hello: once per connect, when the quad is known; a drop under 3 s is not a new connect
  if st.link == "up" then
    wgt.ltLost = nil
    if st.craft and not wgt.ltHi then wgt.ltHi = true; Lt.hello(255, 255, 255) end
  elseif wgt.ltHi then
    wgt.ltLost = wgt.ltLost or wgt.now
    if wgt.now - wgt.ltLost > 300 then wgt.ltHi = nil end
  end
  if (wgt.dirty or (K and K.later[1])) and (wgt.ltWait or 0) < 1 then   -- a screen build frame: the LEDs wait a frame
    wgt.ltWait = (wgt.ltWait or 0) + 1; return                               -- (CPU limit), never two in a row
  end
  wgt.ltWait = 0
  -- one table per step, reused (a fresh one each frame was most of the widget's garbage: GC work on the radio)
  local s = wgt.ltS or { switches = {}, bt = {} }
  wgt.ltS = s
  local sw = s.switches
  for k in pairs(sw) do sw[k] = nil end
  for _, e in ipairs(cfg.switches) do sw[e.sw] = swPos(string.sub(e.sw, 1, -2)) == tonumber(string.sub(e.sw, -1)) end
  local cells = packCells(wgt)
  local pc = cells and i.v and i.v > 0 and i.v / cells
  local pre = wgt.lightsPreForTest ~= false and not st.armed and st.link == "up" and rangeOf(st, "PREARM")
  -- a sim never tells the radio it armed: the ARM switch set on SWITCHES > Sim (none set = never armed in a sim)
  local sim, sa, sr = simKind(wgt) ~= nil, wgt.set and wgt.set.simArm, wgt.set and wgt.set.simReset
  local simArmed = sim and swOn(sa)
  local rs = sim and swOn(sr)
  if rs and not wgt.simRs and simArmed then Lt.armedAt = wgt.now * 10 end   -- reset in the sim: the green "go" again
  wgt.simRs = rs
  s.tx = nil
  if cfg.six ~= "follow" or cfg.ground == "status" or cfg.air == "status" then
    if wgt.slow or not wgt.battLH then             -- the radio's battery range, as the bar's (read 4 times a second)
      local g = getGeneralSettings and getGeneralSettings() or {}
      local lo, hi = g.battMin or 6.0, g.battMax or 8.4
      if not (hi > lo and lo > 2 and hi < 20) then lo, hi = 6.0, 8.4 end
      wgt.battLH = { lo, hi }
    end
    local lo, hi = wgt.battLH[1], wgt.battLH[2]
    s.tx = i.txV and i.txV > 0 and max(0, min(1, (i.txV - lo) / (hi - lo))) or nil
  end
  s.btn = nil
  if cfg.buttons == "all" then                     -- SW1-SW6 "on": only a button the model uses as a switch (None = never on)
    s.btn = s.bt
    for j = 1, 6 do s.bt[j] = (wgt.ltInUse[j] and swPos("SW" .. j) == 2) or false end
  end
  s.armed, s.prearm, s.failsafe, s.link = st.armed or simArmed or false, pre and rangeOn(pre) or false, st.failsafe, i.link
  s.thr, s.ail, s.ele, s.rud = i.thr, i.ail, i.ele, i.rud
  s.pack = pc and max(0, min(1, (pc - 3.3) / 0.9)) or nil
  s.lq, s.margin, s.sats, s.sim, s.inUse = i.link and i.lq, i.link and margin(i), i.link and i.sats, sim, wgt.ltInUse
  Lt.step(wgt.now * 10, s)
end

local function tick(wgt, fromRefresh)
  wgt.now = getTime()
  local slow = not wgt.slowAt or wgt.now - wgt.slowAt >= 25 or wgt.now < wgt.slowAt   -- 4 times a second
  if slow then wgt.slowAt = wgt.now end
  wgt.slow = slow
  wgt.inp = readInputs(wgt, slow)
  local i0 = wgt.inp
  if wgt.now < (wgt.quietUntil or 0) then i0.link = true end     -- packet rate change: the short drop is expected
  -- Telem Ratio Off (or Race, which stops while armed): no telemetry in flight is the setting, not a failsafe
  local tf = wgt.elrs and wgt.elrs.f and wgt.elrs.f.tlm
  local to = tf and tf.options and tf.options[(tf.value or -1) + 1]
  local E0, md = wgt.elrs, wgt.mod                   -- the module's version and Telem Ratio, kept for the next start
  if E0 and E0.state == "done" then
    local mv = E0.ver and string.match(E0.ver, "^%d+")
    if (to and to ~= md.tlm) or (mv and mv ~= tostring(md.ver)) then   -- (ver reads back from the file as a number)
      md.tlm, md.ver = to or md.tlm, mv or md.ver; store.save("module", md)
    end
  end
  to = to or md.tlm
  local sw = fsx.armSwitch(wgt.st.fc.ranges)
  if to == "Off" or to == "Race" then               -- telemetry stops at arming: the ARM switch tells instead
    if sw or wgt.st.armed then i0.link = true end
    if sw then i0.fm = "ARM"                         -- (no '*': armed; a blocked arm only makes it more careful)
    elseif to == "Off" and not i0.fm then i0.fm = "ARM*" end   -- Off: armed only ever comes from the switch, so off = disarmed
  elseif sw and i0.link and not i0.fm then           -- no flight mode (no FM sensor, first frames after a restart):
    i0.fm = "ARM"                                    -- the ARM switch on counts as armed, so no MSP goes out
  end
  local fu = wgt.st.fc.uid and wgt.st.fc.uid.uid   -- another quad (by its UID string: each connect parses a new table)
  if fu and fu ~= wgt.tuneUid then
    if wgt.tuneUid then wgt.tune = { view = wgt.tune.view, sel = { 1, 1 } }; wgt.dirty = true end
    wgt.tuneUid = fu
  end
  if wgt.page == "TUNE" and wgt.tune then tab("tune").read(wgt) end
  if wgt.demo then wgt.demo.state(wgt) end
  -- a sim just started: ask once for its ARM switch (TXled shows armed by it), then a Reset switch; Skip = never again
  local sk = simKind(wgt)
  if sk and not wgt.simWas and not wgt.st.armed and wgt.set then
    wgt.simAsk = not wgt.set.simArm and "arm" or not wgt.set.simReset and "reset" or nil
    wgt.dirty = wgt.dirty or wgt.simAsk ~= nil
  end
  if not sk and wgt.simAsk then wgt.simAsk, wgt.ltPick, wgt.dirty = nil, nil, true end
  wgt.simWas = sk
  if wgt.simAsk and not wgt.ltPick then
    wgt.ltPick = { at = wgt.now, arm = true, ask = true, key = wgt.simAsk == "arm" and "simArm" or "simReset" }
  end
  if not fromRefresh then lightsTick(wgt) end       -- on screen: after the build check (never in a build frame)
  if i0.link and i0.rssi and i0.rssi > -130 then wgt.lastRssi = i0.rssi end
  -- GPS: keep the last fix (age shown when the link is lost) and the distance from where it armed
  local g = i0.gps
  if slow and i0.link and g then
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
  if slow then wgt.usbSim = not wgt.demo and memoModOff() end
  if wgt.usbSim and wgt.usbOwn == nil then wgt.usbOwn = usbSaved() ~= nil end
  if not wgt.usbSim then wgt.usbOwn = nil end
  if wgt.simOffAt and wgt.now - wgt.simOffAt > 300 then wgt.elrs, wgt.simOffAt = nil, nil end   -- module rebooted: read again
  -- ELRS module: read on LINK (settings, wireless sim), kept while a sim runs; disarmed only
  local sk0 = simKind(wgt)
  do                                                -- a wireless sim running: kept in a file, so a widget rebuilt
    local E1 = wgt.elrs                             -- (model or option change) still offers its Stop
    if sk0 and sk0 ~= "usb" and E1.state == "running" and not wgt.simRun and not wgt.demo then
      wgt.simRun = { sk0, E1.f[sk0].id }
      fsx.write(SIMF, sk0 .. " " .. E1.f[sk0].id .. " " .. fsx.bootAt())
    elseif wgt.simRun and ((E1 and sk0 ~= wgt.simRun[1]) or wgt.st.link == "up") then   -- stopped, or a quad linked
      if wgt.st.link == "up" and E1 and E1.cmd then wgt.elrs = nil end
      wgt.simRun, sk0 = nil, nil
      fsx.del(SIMF)
    end
  end
  if wgt.st.armed and wgt.st.link == "up" and wgt.link.phase == "busy" then   -- armed mid-write: stop, never resume
    wgt.link.q, wgt.link.ok, wgt.link.msg, wgt.link.phase, wgt.dirty = nil, false, "Armed - stopped. Check the settings after landing", "result", true
  end
  do                                                -- LINK reading the module or the VTX table: the 6POS buttons run
    local E0, t0 = wgt.elrs, wgt.vtxt
    local busy = wgt.page == "LINK" and not wgt.st.armed and E0 ~= nil
      and ((E0.state ~= "done" and E0.state ~= "failed" and E0.state ~= "off") or (t0 ~= nil and not t0.ok and not t0.bad))
    if wgt.lt and (busy ~= (wgt.ltLinkBusy or false) or busy and not wgt.lt.ld) then wgt.ltLinkBusy = busy; if busy then wgt.lt.loading() else wgt.lt.loading(false) end end
  end
  -- (armed with the link down = a lost quad: Find may still raise the power)
  if wgt.bindE then wgt.elrs = wgt.bindE end        -- a bind waiting for its check keeps its reader (a reset must not lose it)
  if (wgt.page == "LINK" or (sk0 and sk0 ~= "usb") or wgt.simRun or wgt.findQ or wgt.bindE) and (not wgt.st.armed or wgt.st.link ~= "up") then
    if not wgt.elrs then
      wgt.elrs = wgt.demo and wgt.demo.elrs(newElrs) or newElrs(function(c, b)
        if crossfireTelemetryPush then return crossfireTelemetryPush(c, b) end   -- false: queue full, sent again
      end)
      if wgt.simRun then wgt.elrs.resume(wgt.simRun[1], wgt.simRun[2]) end   -- a sim started before a rebuild: Stop again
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
    if L.phase == "busy" and L.q then                -- a favorite: one setting at a time, each read back
      if E.result == "failed" or E.state == "failed" then
        L.q, L.ok, L.msg, E.result, L.phase, wgt.dirty = nil, false, "The module did not take it", nil, "result", true
      elseif E.state == "done" then
        E.result = nil
        local n = table.remove(L.q, 1)
        if n then
          if n[1] == "rate" then wgt.quietUntil = getTime() + 400 end   -- the short drop is not a landing
          if not E.set(n[1], n[2], wgt.now * 10) then
            L.q, L.ok, L.msg, L.phase, wgt.dirty = nil, false, "This module has no such setting: " .. n[1], "result", true
          end
        else L.q, L.ok, L.msg, L.phase, wgt.dirty = nil, true, "Preset applied and checked", "result", true end
      end
    elseif wgt.bindE and E.state ~= "bind" then      -- bind code: checked, or sent without an answer (any page)
      local b = E.bound
      wgt.bindE, wgt.bindRes = nil, { b ~= "differs", b == "ok" and "Done: the module has the new binding. Your receiver connects once it has the same phrase."
        or b == "differs" and "The module kept another binding. Try again, or set the phrase in the ELRS Lua script."
        or "Sent; the module did not confirm. Check that the receiver connects." }
      if b == "ok" and not wgt.demo then                -- done: the card file goes (an empty one where del is missing)
        local p = DIR .. "bind.txt"
        if not (del and del(p) == 0) then local f = io.open(p, "w"); if f then io.close(f) end end
      end
      if wgt.page == "LINK" and L.phase == "bindbusy" then wgt.showBind() end   -- else shown when LINK opens next
    elseif L.phase == "busy" and E.result then
      L.ok = E.result == "ok"
      L.msg = L.ok and "Changed and checked" or "The module did not take it"
      E.result, L.phase, wgt.dirty = nil, "result", true
    end
  end
  do                                                -- TUNE > PIDs: preview the PIDs of the slider values (MSP 142)
    local tu = wgt.tune
    if wgt.page == "TUNE" and tu.view == "PIDS" and tu.sedit and tu.simple and tu.simple.on and not wgt.st.armed
      and wgt.st.link == "up" and not tu.phase then
      local key = table.concat(tu.sedit, ",", 1, 9)
      if key ~= tu.pvKey then tu.pvKey, tu.pvAt, tu.pvLine = key, wgt.now, nil end
      if not tu.pvBase and not tu.pvBusy then         -- the PIDs of the saved sliders, once per read
        tu.pvBusy = true
        wgt.msp.request(142, T.pidReq(tu.simple.bytes), function(b) tu.pvBusy = nil; tu.pvBase = T.pids(b) or false end)
      elseif tu.pvBase and tu.pvAt and wgt.now - tu.pvAt >= 50 and not tu.pvBusy then   -- 0.5 s after the last tap
        tu.pvAt, tu.pvBusy = nil, true
        wgt.msp.request(142, T.pidReq(tu.sedit), function(b)
          tu.pvBusy = nil
          if table.concat(tu.sedit, ",", 1, 9) == key then tu.pvNew = T.pids(b); tu.pvLine = T.pidLine(tu.pvBase, tu.pvNew) or "No preview from this FC" end
        end)
      end
    end
  end
  do                                                -- a trial ends when the FC loses power (RAM values gone)
    local tu, st = wgt.tune, wgt.st
    local uid = st.link == "up" and not st.reading and st.craft and st.craft.uid   -- (reading: the craft may be the last one)
    -- the trial outlives a radio restart (the quad may still run it): kept per craft, checked on the next read
    if uid and wgt.trLoaded ~= uid then
      if tu.trial and tu.trial.uid ~= uid then tu.trial = nil end   -- another quad's trial: it stays saved under its own uid
      wgt.trLoaded = uid
      local r = store.load(uid .. "-trial")
      local rd, wr = tonumber(r and r.read), tonumber(r and r.write)
      local nw, od = T.unhex(r and r.new), T.unhex(r and r.old)
      -- only a whole trial (rates 111 > 204 or PIDs 140 > 141, old and new the same size): a damaged file is ignored
      if ((rd == 111 and wr == 204) or (rd == 140 and wr == 141)) and #nw > 0 and #nw == #od and not tu.trial then
        tu.trial = { read = rd, write = wr, name = r.name, new = nw, old = od, down = true, uid = uid }
      end
      wgt.trSaved = tu.trial
    end
    if uid and tu.trial ~= wgt.trSaved then
      local t = tu.trial
      wgt.trSaved = t
      store.save(uid .. "-trial", t and { read = t.read, write = t.write, name = t.name, new = T.hex(t.new), old = T.hex(t.old) } or {})
    end
    local tr = tu.trial
    if tr and st.link ~= "up" then tr.down = true
    elseif tr and tr.down and st.link == "up" and not st.reading and st.raw and st.raw[tr.read] then
      local raw, same = st.raw[tr.read], true          -- (raw is cleared on a link loss: this is a fresh read)
      for k = 1, #tr.new do if not raw or raw[k] ~= tr.new[k] then same = false; break end end
      if same then tr.down = nil                                    -- only the link dropped: still trying
      else tu.trial, tu.trialMsg, wgt.dirty = nil, "Trial ended: the FC was powered off, the saved values run again", true end
    end
  end
  if wgt.tune.convDone then wgt.tune.convDone, wgt.dirty = nil, true end   -- the new columns: a frame later
  if wgt.tune.conv and not wgt.dirty and not (K and K.later[1]) then   -- TUNE rates type switch: an axis per quiet tick
    local nb = wgt.tune.conv()
    if nb then
      local b = wgt.tune.redit
      if b then for i2 = 1, #nb do b[i2] = nb[i2] end end
      wgt.tune.conv, wgt.tune.convDone = nil, true
    end
  end
  if slow and simKind(wgt) and wgt.set and wgt.set.simUsed ~= 1 then wgt.set.simUsed = 1; store.save("settings", wgt.set) end
  if wgt.page == "SWITCHES" or (wgt.page == "CRAFT" and wgt.sub.CRAFT == "PIT") then trackMoves(getTime()) end
  do                                                -- Digital PIT Mode: names once, then the chip while it is on
    local st, c = wgt.st, wgt.st.craft
    if st.fc.boxIds ~= wgt.pitIds then wgt.pitIds, wgt.pitUsers = st.fc.boxIds, X.users(st.fc.boxIds) end
    local us = wgt.pitUsers or {}
    if #us > 0 and st.link == "up" and not st.armed and not st.fc.boxNames and not st.fc.namesAsked and not st.reading then
      st.fc.namesAsked = true
      wgt.msp.request(116, nil, function(b)
        local t = X.names(b)
        st.fc.boxNames = t; wgt.dirty = true
        if t and #(st.fc.boxIds or {}) > 32 then                -- the second page of 32 (msp_box.c)
          wgt.msp.request(116, { 1 }, function(b2) for _, n in ipairs(X.names(b2) or {}) do t[#t + 1] = n end; wgt.dirty = true end)
        end
      end)
    end
    local r = c and c.pitOk == 1 and us[1] and X.mapped(st.fc.ranges, us[1].id)
    local on = r and rangeOn(r)
    if on and not wgt.pitChip then
      wgt.pitChip = getTime()
      if playHaptic then playHaptic(15, 0) end        -- once, when it turns on
    elseif not on then wgt.pitChip = nil end
  end
  findTick(wgt, wgt.now * 10)
  if wgt.logShow then wgt.logShow = nil; wgt.dirty = true end     -- the charts: a frame after the last read step
  if wgt.logLineOf and not wgt.logLine and wgt.logRow == wgt.logLineOf then   -- the flight's timeline, 80 points a tick
    wgt.tlJob = wgt.tlJob and wgt.tlJob.of == wgt.logRow and wgt.tlJob or    -- (its own field: logJob is the
      { of = wgt.logRow, step = wgt.logs.timelineJob(wgt.st.craft.uid, wgt.logRow) }   -- pack log being written)
    local pts = wgt.tlJob.step(80)
    if pts ~= nil then wgt.logLine, wgt.tlJob, wgt.logShow = pts or {}, nil, true end
  end
  if wgt.logWait then                                -- CRAFT > Logs / Packs: the log is read 40 lines per tick
    if wgt.logs.seed then                            -- demo: its log is made first, a pack per tick
      if not wgt.logs.seed() then wgt.logs.seed = nil; wgt.logs.close() end
    elseif not wgt.logs.work(40) then wgt.logWait = nil; wgt.dirty = true end
  end
  do
    -- heat: chip in the header + one beep and buzz when a level is reached; never changes the screen
    local st, i = wgt.st, wgt.inp
    local hz = wgt.heatS or {}; wgt.heatS = hz                -- (step inputs: one table reused, no garbage a frame)
    hz.armed, hz.link, hz.video = st.armed, i.link, not wgt.demo and st.craft and st.craft.video or nil
    hz.core, hz.esc, hz.temp = not st.armed and st.fc.status and st.fc.status.coreTemp or nil, not st.armed and st.fc.escTemp or nil, i.temp
    local hs, nudge = wgt.heat.step(wgt.now * 10, hz)
    wgt.heatChip, wgt.heatLevel = opt(wgt, "HeatChip") ~= 0 and hs.chip or nil, hs.level
    if nudge then
      if playTone then playTone(nudge == 2 and 2000 or 1500, 120, 60, PLAY_NOW or 0) end
      if playHaptic then playHaptic(nudge == 2 and 60 or 20, 0) end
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
  if not st.armed and not (i.v and i.v > 0) then wgt.cellsG = nil end   -- pack out: guess again for the next
  local cells = packCells(wgt)
  local bc = st.fc.battery
  local az = wgt.alertS or {}; wgt.alertS = az
  az.armed, az.link, az.perCell = st.armed or st.failsafe, i.link, cells and i.v and i.v > 0 and i.v / cells
  az.warnV, az.minV, az.lq, az.margin = bc and bc.warn or 3.5, bc and bc.min or 3.3, i.link and i.lq, margin(i)
  local say = wgt.alerts.step(wgt.now * 10, az)
  -- no voice of our own: EdgeTX already speaks telemetry and link alarms (two voices = noise).
  -- Only the battery, which EdgeTX does not watch per cell, gets a buzz.
  if say and (say.file == "batlow" or say.file == "landnow") and playHaptic then
    playHaptic(say.file == "landnow" and 60 or 20, 0)
  end
  local f = wgt.flight
  local fz = wgt.flightS or {}; wgt.flightS = fz
  fz.hv, fz.link, fz.armed, fz.v, fz.cells, fz.a, fz.mah, fz.lq = st.craft and st.craft.hv == "1", i.link, st.armed, i.v, cells, i.a, i.mah, i.lq
  fz.known = not (i.link and i.fm == "!FS!")         -- this frame's flight mode (st reads it only after this step)
  if i.link and i.fm and fz.known then fz.armed = not string.find(i.fm, "[%*!%?]$") end
  fz.margin, fz.thr, fz.ail, fz.ele, fz.rud = margin(i), i.thr, i.ail, i.ele, i.rud
  f.step(wgt.now * 10, fz)
  if f.pack ~= wgt.packObj then                     -- a new pack: its number is asked again (next one suggested)
    wgt.packObj, wgt.lastPackNo, wgt.packNo, wgt.logged, wgt.histSaved = f.pack, wgt.packNo or wgt.lastPackNo, nil, nil, nil
    wgt.alerts.newPack()                            -- LOW and LAND warn again for this pack
    if not st.armed then wgt.cellsG = nil end
  end
  local cu = st.craft and st.craft.uid
  if cu and cu ~= wgt.alertUid and not st.armed then   -- another quad: another battery, LOW and LAND warn again
    if wgt.alertUid then wgt.alerts.newPack(); wgt.cellsG = nil end
    wgt.alertUid = cu
  end
  -- the pack is saved as soon as it is disarmed (a radio turned off right after landing keeps the flight), again
  -- after each later flight on it and once its rest voltage is in (summary time): one entry, updated, never added twice
  -- (last known state: a failsafe is not a landing, but 30 s lost armed ends the flight: pk.fsEnd)
  local pk = f.pack
  local down = not st.armed and not f.wasArmed or (pk and pk.fsEnd)
  if pk and f.open then pk.final = true end
  if pk and down and pk.armedMs >= 10000 then
    local sig = pk.armedMs * 2 + (pk.final and 1 or 0)
    if pk.sig ~= sig then pk.sig, wgt.histSaved, wgt.heavy = sig, true, true; wgt.saveHistory() end   -- set first:
  end                                                  -- a CPU-limit stop must not repeat it
  local J = wgt.logJob                                 -- the log line + timeline, written over several ticks
  if J then
    local mine = J.rec == (pk and pk.sv and pk.sv.log)   -- (a job left from the pack before keeps its number)
    if mine then J.S.pack = wgt.packNo end             -- a pack number picked before the line is written
    if down and not (wgt.heavy or wgt.dirty or (K and K.later[1])) and wgt.logs.step(J, 30) then   -- never armed, nor in a build frame
      if mine then wgt.logged = J.ok end
      wgt.logJob, wgt.logNext = wgt.logNext, nil
    end
  end
  local open = f.open and opt(wgt, "Summary") == 1
  if open ~= (wgt.sumOpen or false) then wgt.sumOpen = open; wgt.dirty = true end
  local mx, cr = st.fc.mixer, st.craft             -- frame / props kept with the craft (shown unplugged too)
  if mx and cr then cr.frame, cr.propsOut = mx.name, mx.propsOut and "1" or "0" end
  local wasLink = wgt.st.link
  wgt.msp.setUid(wgt.st.fc.uid and wgt.st.fc.uid.uid)
  local uz = wgt.updS or {}; wgt.updS = uz
  uz.link, uz.fm, uz.page = wgt.inp.link, wgt.inp.fm, wgt.page
  wgt.st.update(wgt.now * 10, uz)
  if wasLink == "up" and wgt.st.link == "lost" then wgt.lostAt = wgt.now end
  if DBG then                                         -- arm, disarm, link, summary and save: a line each
    local ev = tostring(wgt.st.armed) .. wgt.st.link .. tostring(f.open) .. tostring(wgt.histSaved) .. tostring(wgt.logged)
    if ev ~= DBG.ev then
      DBG.ev = ev
      dbgLine(string.format("%d s event link=%s logged=%s %s", floor(wgt.now / 100), wgt.st.link, tostring(wgt.logged), dbgFlight(wgt)))
    end
  end
end

local function create(zone, opts)
  for k in pairs(SRC) do SRC[k] = nil end         -- another EdgeTX model: other sensor slots and switches
  for k in pairs(swCache) do swCache[k] = nil end
  if setCFSLedColor then for j = 1, 6 do pcall(setCFSLedColor, "SW" .. j) end end   -- (overrides outlive a model)
  local ver, _, maj, mi, rev = getVersion()
  local etxOld = maj and (maj * 10000 + mi * 100 + (rev or 0) < 21206) and ver or nil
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
      if c == 0x29 or c == 0x2B or (c == 0x7B and d[2] == 0xEE) then   -- (0x7B from 0xEE: the module's own MSP)
        if wgt and wgt.elrs then wgt.elrs.handle(c, d) end
      else return c, d end
    end
  end
  local msp = newMsp(push, pump)
  msp.waiting = function() local s = wgt.elrs and wgt.elrs.state; return s and s ~= "done" and s ~= "failed" and s ~= "off" end
  wgt = { zone = zone, options = opts, page = "FLY", dirty = true, link = {}, etxOld = etxOld,
    tune = { view = "RATES", sel = { 1, 1 } } }
  wgt.st = newState(msp, P, store)
  wgt.alerts = newAlerts()
  wgt.mod = store.load("module") or {}
  wgt.heat = newHeat()
  wgt.set = store.load("settings") or {}
  wgt.find = newFind()
  wgt.lightsGetForTest = function() return lightsGet(wgt) end
  wgt.livePassForTest = function() return K.slow end           -- 1 = the last frame updated every live value
  wgt.liveForTest = function() return K.live end                -- this build's live values: { object, key, fn }
  wgt.lightsSaveForTest = function(cfg) lightsSave(wgt, cfg) end
  wgt.tipsForTest = function() return craftTips(wgt) end
  wgt.armBlockForTest = function() return armBlock(wgt, wgt.st) end
  wgt.fsxForTest = function() return fsx end
  wgt.auxRowsForTest = function() return auxRows(wgt.st) end
  if setRGBLedColor and applyRGBLedColors and fsx.size(LIGHTF) then   -- Lights set up before: on again, or put
    local cfg = lightsGet(wgt) and wgt.ltCfg                          -- the model's LED line back if it was turned off
    if (fsx.size(LIGHTSF) or 0) > 0 or cfg.on then lightsOwn(wgt, cfg.on) end   -- this model: paused while on, else back
  end
  wgt.pit = {}
  wgt.find.parse(fsx.read(FINDF))               -- switched off inside Find: LINK offers to put ELRS back
  do                                            -- a wireless sim this widget started before it was rebuilt
    local k, id, t = string.match(fsx.read(SIMF) or "", "^(%a+) (%d+) (%-?%d+)")
    if k and math.abs(fsx.bootAt() - tonumber(t)) <= 10 then wgt.simRun = { k, tonumber(id) } elseif k then fsx.del(SIMF) end
  end
  if mkdir and fstat and not fstat(DIR .. "logs") then mkdir(DIR .. "logs") end
  if mkdir and fstat and not fstat(DIR .. "crafts") then mkdir(DIR .. "crafts") end
  wgt.logs = newLogs(fsx, DIR .. "logs/")
  if opts.Demo == 1 then wgt.logs = loadScript(DIR .. "demo.lua")()(P, opts.DemoCraft).logs(newLogs) end
  wgt.flight = newFlight()
  local function realCurrent() local b = wgt.st.fc.battery; return b and b.realCurrent end
  function wgt.calRead()
    wgt.msp.request(40, nil, function(b) if wgt.cal then wgt.cal.cur = b and P.meter(b, "a") or false; wgt.dirty = true end end)
    wgt.msp.request(56, nil, function(b) if wgt.cal then wgt.cal.volt = b and P.meter(b, "v") or false; wgt.dirty = true end end)
    -- the pack voltage in 0.01 V (MSP_BATTERY_STATE, bytes 10-11, 4.3 - 2026.12): telemetry's 0.1 V is 1.2 % on 1S
    wgt.msp.request(130, nil, function(b) if wgt.cal and b and b[11] then wgt.cal.v100 = (b[10] + b[11] * 256) / 100; wgt.dirty = true end end)
  end
  function wgt.timeLeft()
    if wgt.demo then return wgt.demo.timeLeft and wgt.demo.timeLeft() end
    local b = wgt.st.fc.battery
    return wgt.flight.timeLeft(b and b.capacity, realCurrent())
  end
  function wgt.summary()
    if wgt.demo then wgt.cap = wgt.demo.cap; return wgt.demo.summary() end
    local b = wgt.st.fc.battery
    wgt.cap = b and b.capacity or 0
    return wgt.flight.summary(b and b.capacity, realCurrent())
  end
  function wgt.closeSummary()
    if wgt.demo then wgt.demo.closed = getTime() else wgt.flight.close() end
    wgt.sumOpen = false; wgt.dirty = true
  end
  function wgt.saveHistory()                       -- the pack's entry: added at its first save, then replaced
    local S, c = wgt.summary(), wgt.st.craft
    if not S or not c then return end
    -- saved again (flown again, or its rest voltage came in): still one pack, its total replaces the last,
    -- only the new air time is added to the day, and its log line + timeline are rewritten
    local pk = wgt.flight.pack or {}
    local sv = pk.sv and pk.sv.uid == c.uid and pk.sv or nil   -- (another craft file: an entry of its own there)
    local again, t0 = sv ~= nil, sv and sv.t or 0
    if not sv then sv = { uid = c.uid, log = {} }; pk.sv = sv end
    sv.t = S.time or 0
    local function put(k, v, had)                  -- replace this pack's value, or add it
      if not had then return histAdd(c, k, v) end
      local t = hist(c, k); t[math.max(1, #t)] = v; c[k] = table.concat(t, ",")
    end
    put("hTime", S.time, again)
    if S.mah then c.lastMah = S.mah end
    if pk.hv then c.hvSeen = "1" end                -- rested over 4.22 V a cell: a LiHV pack
    local d = today()                          -- packs flown today, for "pack N today"
    local same = tonumber(c.dayD) == d                 -- the day's session lives in the craft file (survives power-off)
    c.dayN = (same and tonumber(c.dayN) or 0) + (again and same and 0 or 1); c.dayD = d
    c.dayT = (same and tonumber(c.dayT) or 0) + (S.time or 0) - (same and t0 or 0)
    local lq                                    -- worst link of this pack: lowest LQ while armed
    for _, pt in ipairs(S.line or {}) do if pt[3] and (not lq or pt[3] < lq) then lq = pt[3] end end
    if not same then c.dayLq, c.dayLqN = nil, nil end
    if lq and (not tonumber(c.dayLq) or lq < tonumber(c.dayLq)) then c.dayLq, c.dayLqN = floor(lq), c.dayN end
    if S.hover then put("hHover", S.hover, sv.hover); sv.hover = true end
    if S.capEst then put("hCap", S.capEst, sv.cap); sv.cap = true end
    store.save("last", c)
    if c.uid and not wgt.st.newCraft then
      store.save(c.uid, c)
      if not wgt.demo then                     -- one line in the craft's flight log + its timeline
        S.sag, S.pack = wgt.flight.sag and wgt.flight.sag() or nil, wgt.packNo
        -- this pack's unfinished job is dropped (sv.log knows whether its line was written); the pack before's ends first
        local nj, old = wgt.logs.begin(c.uid, S, nil, getDateTime(), sv.log), wgt.logJob
        if old and old.rec ~= sv.log then wgt.logNext = nj else wgt.logJob = nj end
        wgt.logged = nil
      end
    end
  end
  if opts.Demo == 1 then wgt.demo = loadScript(DIR .. "demo.lua")()(P, opts.DemoCraft) end
  chOverride = wgt.demo and wgt.demo.ch
  function wgt.useMsp(m)
    wgt.msp = m
    m.writeGate = function()                       -- asked before every frame of every FC write (safety rule 1)
      local st = wgt.st
      if st.link ~= "up" then return "No link" end
      if st.armed then return "Armed" end
      if st.reading or not st.fc.uid then return "Still reading the quad" end
      if fsx.armSwitch(st.fc.ranges) then return "ARM switch on" end
    end
    wgt.writer = T.writer(m, P, function() return wgt.st.fc.api and wgt.st.fc.api.v end)
    wgt.tune.asked, wgt.tune.rates, wgt.tune.simple, wgt.tune.pvBase = false, nil, nil, nil
  end
  wgt.realMsp = msp
  wgt.useMsp(wgt.demo and wgt.demo.msp() or msp)
  wgt.sub = { SWITCHES = "MODES" }
  function wgt.goSub(page, sub)
    if page == "TUNE" and (sub == "RATES" or sub == "PIDS" or sub == "FILTERS") then wgt.tune.view = sub end
    if wgt.sub[page] ~= sub then wgt.setView = nil end
    if wgt.lt and wgt.sub[page] ~= sub then wgt.lt.nav(false) end   -- the free buttons blink once
    wgt.sub[page] = sub; wgt.dirty = true
  end
  function wgt.nextSub()                       -- TELE: the next sub-page of this tab (from the tiles: the first)
    local list = SUBS[wgt.page]
    if not list then return end
    local cur, n = wgt.sub[wgt.page], 1
    for k, v in ipairs(list) do if v == cur then n = k % #list + 1 end end
    if list[n] == "LIGHTS" and not setRGBLedColor then n = n % #list + 1 end
    wgt.goSub(wgt.page, list[n])
  end
  function wgt.hitsForTest() return K and K.hits or {} end   -- desktop tests press buttons by label
  function wgt.focusForTest() return foc.i and K.hits[foc.i] end
  function wgt.showBind()                                       -- the bind result on LINK, once
    local L, r = wgt.link, wgt.bindRes
    L.ok, L.msg, L.phase, wgt.bindRes, wgt.dirty = r[1], r[2], "result", nil, true
  end
  function wgt.goPage(name)
    if wgt.tune.phase == "busy" then return end                  -- a write in progress finishes first
    if name == "FLY" and wgt.page == "FLY" and wgt.st.craft and wgt.st.craft.nav == "1" then   -- again: Flight / Nav
      wgt.navOn = not wgt.navOn; wgt.dirty = true; return
    end
    if name == wgt.page and SUBS[name] then                     -- the open tab again: back to its first view
      return wgt.goSub(name, name == "SWITCHES" and "MODES" or nil)
    end
    if (wgt.cal and wgt.cal.phase == "busy") or (wgt.hvJob and wgt.hvJob.phase == "busy") or wgt.link.phase == "busy" or (wgt.vtxUi and wgt.vtxUi.phase == "busy") then return end
    wgt.cal, wgt.craftView, wgt.vtxUi, wgt.hvJob, wgt.pick = nil, nil, nil, nil, nil   -- (a picker's choice belongs to its tab)
    if wgt.tune.phase == "result" or wgt.tune.phase == "confirm" then wgt.tune.phase = nil end
    local tu = wgt.tune
    if tu.phase == "compare" then                        -- a Rates Type change left half way: the old values back
      if tu.cmpOld and tu.redit then for k = 1, #tu.cmpOld do tu.redit[k] = tu.cmpOld[k] end end
      tu.phase, tu.cmpOld, tu.conv = nil, nil, nil
    end
    if wgt.page == "TUNE" and name ~= "TUNE" and tab("tune").changes(wgt) > 0 then
      wgt.tune.leaveTo = name; tab("tune").set(wgt, "leave") return
    end
    if name == "TUNE" then wgt.tune.asked = false end           -- fresh values each visit
    if name == "LINK" and wgt.elrs and wgt.elrs.state == "failed" then wgt.elrs = nil end   -- try the module again
    wgt.link.phase = nil
    if name == "LINK" then                                      -- a bind still checking, or its result not seen yet
      if wgt.bindE then wgt.link.phase = "bindbusy" elseif wgt.bindRes then wgt.showBind() end
    end
    if wgt.page == "LINK" and name ~= "LINK" then wgt.sub.LINK = nil end   -- Find ends when LINK is left
    for k in pairs(TABF) do if k ~= string.lower(name) then TABF[k] = nil end end   -- a tab left: its code is freed
    if wgt.lt and name ~= wgt.page then                         -- a sweep in the tab's direction (dropped when armed)
      local a, b = 0, 0
      for k, n in ipairs(TABS) do if n == wgt.page then a = k end if n == name then b = k end end
      wgt.lt.nav(true, b < a and -1 or 1)
    end
    if name ~= wgt.page and not wgt.goingBack then          -- RTN walks this back (10 deep)
      wgt.hist = wgt.hist or {}
      table.insert(wgt.hist, wgt.page)
      if #wgt.hist > 10 then table.remove(wgt.hist, 1) end
    end
    wgt.page = name; wgt.dirty = true
  end
  tick(wgt)
  return wgt
end

local function update(wgt, opts)
  wgt.options = opts
  local demo = opts.Demo == 1
  if demo and not (wgt.demo and wgt.demo.k == (opts.DemoCraft or 1)) then
    wgt.demo = loadScript(DIR .. "demo.lua")()(P, opts.DemoCraft)
    wgt.logs = wgt.demo.logs(newLogs)              -- that craft's sample log
    wgt.fix, wgt.armSpot = nil, nil                -- no GPS fix carried over from the craft before
  end
  if not demo then wgt.demo = nil end
  chOverride = wgt.demo and wgt.demo.ch
  wgt.useMsp(wgt.demo and wgt.demo.msp() or wgt.realMsp)
  wgt.elrs = nil
  wgt.dirty = true
end

local function background(wgt) tick(wgt) end

local function refresh(wgt, event, touchState)
  if not lvgl then
    lcd.drawText(wgt.zone.x + 4, wgt.zone.y + 4, "QuadDeck needs EdgeTX 2.11+", SMLSIZE)
    return
  end
  if DBG then DBG.t0 = getTime() end
  tick(wgt, true)
  if lvgl.isFullScreen and not lvgl.isFullScreen() and wgt.page ~= "FLY" then wgt.page, wgt.sub.LINK, wgt.dirty = "FLY", nil, true end   -- (Find ends)
  -- full screen keeps every key and Lua cannot pass one on to EdgeTX. A short MDL / SYS / TELE leaves full
  -- screen (press again for EdgeTX's menu); a long press is left alone, so it can never fire the wrong thing
  if event == EVT_MODEL_LONG or event == EVT_SYS_LONG or event == EVT_TELEM_LONG then wgt.keyLong = true
  elseif event == EVT_TELEM_BREAK and not wgt.keyLong and not (lvgl.isFullScreen and not lvgl.isFullScreen()) then
    wgt.nextSub()
  elseif lcd.exitFullScreen and event and (event == EVT_MODEL_BREAK or event == EVT_SYS_BREAK or event == EVT_TELEM_BREAK) then
    if not wgt.keyLong then lcd.exitFullScreen() end              -- the release after a long press: nothing
    wgt.keyLong = nil
  end
  -- EdgeTX sends BREAK (finger up) from an empty event slot: its x / y are always 0. The finger's last
  -- place comes from FIRST and SLIDE instead (a BREAK at 0,0 would press "< Back").
  if touchState and K then
    if event == EVT_TOUCH_FIRST or event == EVT_TOUCH_SLIDE or event == EVT_TOUCH_TAP then
      local z = wgt.zone or {}                      -- TAP is in screen coordinates: back to the widget's own
      touchAt(event, (touchState.x or 0) - (z.xabs or 0), (touchState.y or 0) - (z.yabs or 0), touchState.slideY,
        wgt.st.armed and opt(wgt, "TabLock") == 1)
    end
  end
  if event and K then
    local bump = wgt.page == "TUNE" and wgt.tune.view == "RATES" and not wgt.tune.phase and wgt.tune.bump
    if event == EVT_VIRTUAL_NEXT or event == EVT_VIRTUAL_INC or event == EVT_ROT_RIGHT then wheel(1, bump)
    elseif event == EVT_VIRTUAL_PREV or event == EVT_VIRTUAL_DEC or event == EVT_ROT_LEFT then wheel(-1, bump)
    elseif event == EVT_VIRTUAL_ENTER then
      local h = foc.i and K.hits[foc.i]
      if foc.edit then foc.edit = false; ring()
      elseif h and type(h[6]) == "function" then foc.edit = true; ring()   -- a value: the wheel edits it, Enter / RTN ends
      elseif h then flash(h); h[5](); foc.edit = h[6] and bump and true or false; ring() end
    elseif event == EVT_VIRTUAL_EXIT then
      if foc.edit then foc.edit = false; ring()
      else                                      -- RTN = back: the open dialog's Cancel / Close, a picker's or
        local h0                                -- sub-page's "< Back", else the tab you came from; never a write
        for k = #K.hits, (K.cover or 1), -1 do
          local h = K.hits[k]
          local l = h[7]
          if l == "Cancel" or l == "Close" or (type(l) == "string" and string.sub(l, 1, 2) == "< ") then h0 = h; break end
        end
        if h0 then flash(h0); h0[5]()
        elseif not K.cover and wgt.page ~= "FLY" then
          local to = wgt.hist and table.remove(wgt.hist) or "FLY"
          if to == wgt.page then to = "FLY" end
          wgt.goingBack = true; wgt.goPage(to); wgt.goingBack = nil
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
  if not wgt.st.armed then wgt.picOff = nil end              -- next arm shows the picture again
  -- what the screen is built from: checked 4 times a second, on a key or touch, or when marked dirty
  local key = wgt.builtKey
  if wgt.slow or (event and event ~= 0) or wgt.dirty or not key then
    local full = lvgl.isFullScreen and (lvgl.isFullScreen() and "F" or (wgt.st.armed and "a" or "d")) or ""
    local E = wgt.elrs
    key = (simKind(wgt) or "") .. (wgt.usbOwn and "O" or "") .. (preflightOn(wgt, LCD_W) and "Q" or "") .. (E and E.state or "") .. (picMode(wgt) and "P" or "") .. full .. wgt.page .. (wgt.sub and wgt.sub[wgt.page] or "") .. (wgt.st.craft and wgt.st.craft.name or "") .. #(wgt.st.fc.ranges or "") .. (wgt.heatChip and "H" or "") .. (wgt.pitChip and "T" or "")
  end
  if wgt.heavy then wgt.heavy = nil                          -- this tick saved a pack: the screen builds next frame
  elseif K and wgt.builtAt == frame and (wgt.ltWait or 0) >= 1 and not (event and event ~= 0) and wgt.ltCfg and wgt.ltCfg.on then
    -- a build last frame too, and the LEDs missed it: they go first, this rebuild waits a frame (never starved)
  elseif wgt.dirty or key ~= wgt.builtKey then
    if wgt.page ~= foc.page then foc.i, foc.edit, foc.page = nil, false, wgt.page end
    build(wgt); wgt.builtKey = not wgt.dirty and key or nil; K.fresh = true; wgt.builtAt = frame + 1
    if store.cmore then store.cmore = nil; wgt.dirty = true end   -- more craft files to read: build again next frame
    if foc.keep and K.scroll then foc.i = foc.keep == "last" and K.scroll.last or K.scroll.first end
    foc.keep = nil
    if foc.i and K.ringAt and foc.i <= (K.cover or 0) + 1 then foc.i = K.ringAt end
    if foc.i and foc.i > #K.hits then foc.i = nil end
    if foc.i and foc.i <= (K.cover or 0) then foc.i = K.cover + 1 end   -- an overlay opened: ring on its first button
    ring()
  end
  if DBG then                                    -- debug.txt on the SD card: a line in slow.txt per slow update
    local t = getTime()
    local g = t - (DBG.last or t); DBG.last = t
    if g > 15 then DBG.n = (DBG.n or 0) + 1 end
    -- a slow update: one line, 10 s apart. own: the time QuadDeck's last call took (the rest of the gap is EdgeTX),
    -- n = slow gaps since the last line, sim = the sim running, mem = Lua memory in kB
    if g > 15 and t - (DBG.wrote or -1000) > 1000 and (DBG.lines or 0) < 200 then
      DBG.wrote = t
      dbgLine(string.format("%d s %d ms own=%d n=%d %s/%s link=%s reading=%s craft=%s elrs=%s sim=%s mem=%d logs=%s %s", floor(t / 100), g * 10,
        (DBG.own or 0) * 10, DBG.n, wgt.page, tostring(wgt.sub and wgt.sub[wgt.page]), tostring(wgt.st.link), tostring(wgt.st.reading),
        tostring(wgt.st.craft and wgt.st.craft.name), tostring(wgt.elrs and wgt.elrs.state), tostring(simKind(wgt)),
        collectgarbage and floor(collectgarbage("count")) or 0, tostring(wgt.logWait or wgt.logJob ~= nil), dbgFlight(wgt)))
      DBG.n = 0
    end
  end
  frame = frame + 1
  -- a press that does something: show its result this frame. Moving the focus ring (stick / wheel, often held
  -- down and repeating) is not one: a full pass on each repeat made the ring crawl
  local moved = event == EVT_VIRTUAL_NEXT or event == EVT_VIRTUAL_PREV or event == EVT_ROT_RIGHT or event == EVT_ROT_LEFT
    or ((event == EVT_VIRTUAL_INC or event == EVT_VIRTUAL_DEC) and not foc.edit) or event == EVT_TOUCH_SLIDE
  local pressed = event and event ~= 0 and not moved
  -- arming, failsafe or the link changing: every value at once next pass, not a fifth a frame (no mixed screen)
  local ss = (wgt.st.armed and 1 or 0) + (wgt.st.failsafe and 2 or 0) + (wgt.st.link == "up" and 4 or wgt.st.link == "lost" and 8 or 0)
  if pressed or ss ~= wgt.liveSig then K.slow = 0 end
  wgt.liveSig = ss
  runLive()
  if wgt.builtAt ~= frame and not pressed then lightsTick(wgt)        -- (that full pass + the LEDs: over the CPU limit)
  else wgt.ltWait = (wgt.ltWait or 0) + 1 end                         -- a skipped frame: the next one shows the LEDs
  if wgt.builtAt ~= frame then for _ = 1, min(30, #K.later) do table.remove(K.later, 1)() end end   -- not in the build's own frame
  if K.flashUntil and getTime() > K.flashUntil then K.flash:hide(); K.flashUntil = nil end
  if DBG then DBG.own = getTime() - DBG.t0 end
end

---------------------------------------------------------------- safe mode
-- any error: one line in errors.txt and a plain screen; "CPU limit" only skips a second
local ERRF, ERRMAX = DIR .. "errors.txt", 20000
local function logError(wgt, msg)
  local d = getDateTime and getDateTime()
  local line = string.format("%s %s %s\n", d and string.format("%04d-%02d-%02d %02d:%02d:%02d", d.year, d.mon, d.day, d.hour, d.min, d.sec) or "?",
    wgt and wgt.page or "-", string.sub(tostring(msg), 1, 200))
  local st = fstat and fstat(ERRF)
  if st and st.size and st.size > ERRMAX then                   -- keep the newest half
    local f = io.open(ERRF, "r")
    local all = f and io.read(f, ERRMAX + 1000) or ""
    if f then io.close(f) end
    f = io.open(ERRF, "w")
    if f then io.write(f, string.sub(all, -math.floor(ERRMAX / 2))); io.close(f) end
  end
  local f = io.open(ERRF, "a")
  if f then io.write(f, line); io.close(f) end
  if wgt then wgt.errN, wgt.lastErr = (wgt.errN or 0) + 1, string.sub(line, 12, 90) end   -- CRAFT > Settings
end
local function failScreen(wgt, event, touchState)
  if not wgt.failShown and lvgl then
    lvgl.clear()
    lvgl.rectangle({ x = 0, y = 0, w = LCD_W, h = LCD_H, color = C.bg, filled = true })
    lvgl.label({ x = 20, y = 60, w = LCD_W - 40, text = "Something failed", color = C.text, font = F_T })
    lvgl.label({ x = 20, y = 100, w = LCD_W - 40, text = string.sub(tostring(wgt.failed), 1, 120), color = C.muted, font = F_S })
    lvgl.label({ x = 20, y = 160, w = LCD_W - 40, text = "Tap or ENTER: back to FLY. Saved in errors.txt", color = C.text, font = F_B })
    wgt.failShown = true
  end
  if event == EVT_VIRTUAL_ENTER or (touchState and event == EVT_TOUCH_TAP) then
    wgt.failed, wgt.failShown, wgt.dirty, wgt.builtKey = nil, nil, true, nil
    wgt.page, wgt.sub.LINK = "FLY", nil            -- a tab that fails again can't lock the widget (Find ends too)
  end
end
local function guard(wgt, fn, event, touchState)
  if wgt.failed then                             -- LOW / LAND buzz, failsafe and the pack keep running; in flight the
    pcall(tick, wgt)                             -- screen stays as it was (rule 3), the failure shows once disarmed
    if fn == refresh and (wgt.failShown or not (wgt.st and wgt.st.armed)) then failScreen(wgt, event, touchState) end
    return
  end
  if wgt.skipUntil and getTime() < wgt.skipUntil then return end
  local ok, err = pcall(fn, wgt, event, touchState)
  if ok then return end
  err = tostring(err)
  if string.find(err, "CPU limit", 1, true) then wgt.skipUntil = getTime() + 100; return end
  wgt.failed = err
  pcall(logError, wgt, err)
end

return { name = "QuadDeck", options = options, create = create, update = update,
         refresh = function(wgt, e, t) guard(wgt, refresh, e, t) end,
         background = function(wgt) guard(wgt, background) end, useLvgl = true }
