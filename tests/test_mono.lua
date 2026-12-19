-- Mono lite (SCRIPTS/TELEMETRY/qd.lua + SCRIPTS/QD/pg_*.lua) on a 128x64 and a 212x64 radio: FLY, the pack
-- summary, LINK (ELRS settings and presets against a fake module), LEDS (lights.txt, the model's LED function
-- paused and put back); every screen inside the display, no two texts on top of each other, each run under budget.
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local realIo = io

---------------------------------------------------------------- the radio
local Env = {}
local now, drawn = 0, {}
local V = { RQly = 100, RxBt = 16.4, ["1RSS"] = -60, FM = "ACRO*", thr = -1024, ail = 0, ele = 0, rud = 0 }
Env.V = V
BOLD, RIGHT, SMLSIZE, DBLSIZE, INVERS, MIDSIZE, XXLSIZE, BLINK, CENTER, SOLID, DOTTED = 1, 2, 4, 8, 16, 32, 64, 128, 256, 0, 1
EVT_VIRTUAL_NEXT, EVT_VIRTUAL_PREV, EVT_VIRTUAL_ENTER, EVT_VIRTUAL_EXIT, EVT_VIRTUAL_NEXT_PAGE = 101, 102, 103, 104, 105
EVT_ENTER_BREAK = 103
FUNC_SET_SCREEN = 23
function getTime() return now end
function getFieldInfo(n) return V[n] ~= nil and { id = n } or nil end
function getValue(n) return V[n] end
local TIMER = { mode = 0, value = 0, name = "" }
local CF = { { func = 25, active = 1 }, { func = 10, active = 1 } }   -- an RGB LED line (23 + 2) and a sound line
model = { getTimer = function() return TIMER end, getInfo = function() return { name = "Air75" } end,
  getCustomFunction = function(i) local c = CF[i + 1]; return c and { func = c.func, active = c.active } end,
  setCustomFunction = function(i, c) CF[i + 1].active = c.active end }
Env.TIMER, Env.CF = TIMER, CF
local W = { 0 }
local function width(t, f)
  local adv = f & SMLSIZE > 0 and 5 or f & MIDSIZE > 0 and 9 or f & DBLSIZE > 0 and 12 or f & XXLSIZE > 0 and 23 or 6
  return #t * adv, f & SMLSIZE > 0 and 7 or f & MIDSIZE > 0 and 12 or f & DBLSIZE > 0 and 16 or 8
end
lcd = { clear = function() drawn = {} end,
  drawText = function(x, y, t, f) f = f or 0; t = tostring(t)
    local w, h = width(t, f)
    local x0 = f & RIGHT > 0 and x - w or f & CENTER > 0 and x - w // 2 or x
    drawn[#drawn + 1] = { "T", x0, y, w, h, f, t } end,
  drawLine = function(x1, y1, x2, y2, p, f) drawn[#drawn + 1] = { "L", x1, y1, x2, y2, p or 0 } end,
  drawRectangle = function(x, y, w, h, f) drawn[#drawn + 1] = { "R", x, y, w, h, f or 0 } end,
  drawFilledRectangle = function(x, y, w, h, f) drawn[#drawn + 1] = { "F", x, y, w, h, f or 0 } end }
function loadScript(p)
  local n = string.match(p, "([^/]+)$")
  local f = realIo.open("src/SCRIPTS/QD/" .. n, "r")
  if f then f:close(); return loadfile("src/SCRIPTS/QD/" .. n) end
  return loadfile("src/WIDGETS/QuadDeck/" .. n)
end
Env.buzz = 0
function playHaptic() Env.buzz = Env.buzz + 1 end

-- SD card in memory
local FS = {}
Env.FS = FS
io = { open = function(p, m)
    if m == "r" then return FS[p] and { p = p, pos = 1 } or nil end
    FS[p] = ""; return { p = p, w = true }
  end,
  read = function(h, n) local s = string.sub(FS[h.p], h.pos, h.pos + n - 1); h.pos = h.pos + n; return s end,
  write = function(h, s) FS[h.p] = FS[h.p] .. s end, close = function() end }
function fstat(p) return (FS[p] or FS[p .. "/"]) and { size = #(FS[p] or "") } or nil end
function mkdir(p) FS[p .. "/"] = "" end
function del(p) FS[p] = nil end
function rename(a, b) FS[b], FS[a] = FS[a], nil; return 0 end

-- ELRS module: 3 settings, answers each request at once
local function bytes(s) local t = {}; for k = 1, #s do t[k] = string.byte(s, k) end; t[#t + 1] = 0; return t end
local function cat(...) local t = {}; for _, a in ipairs({ ... }) do for _, v in ipairs(a) do t[#t + 1] = v end end; return t end
local MOD = { { "Packet Rate", "25Hz;50Hz;100Hz;100Hz Full;150Hz;250Hz;333Hz Full;500Hz;D250;D500;F500;F1000", 7 },
  { "Telem Ratio", "Std;Off;1:128;1:64;1:32;1:16;1:8;1:4;1:2;Race", 0 }, { "Max Power", "10;25;50;100;250;500", 3 } }
Env.MOD, Env.elrsOn = MOD, true
local frames = {}
function crossfireTelemetryPush(cmd, b)
  if not Env.elrsOn then return true end
  if cmd == 0x28 then frames[#frames + 1] = { 0x29, cat({ 0xEA, 0xEE }, bytes("ELRS TX"), { 0, 0, 0, 0, 0, 0, 0, 0, 0, 3, 6, 0, #MOD }) }
  elseif cmd == 0x2C then
    local f = MOD[b[3]]
    frames[#frames + 1] = { 0x2B, cat({ 0xEA, 0xEE, b[3], 0, 0, 9 }, bytes(f[1]), bytes(f[2]), { f[3], 0, 0, 0 }, bytes("")) }
  elseif cmd == 0x2D then MOD[b[3]][3] = b[4] end
  return true
end
function crossfireTelemetryPop() local f = table.remove(frames, 1); if f then return f[1], f[2] end end

-- LEDs (only for the LEDS part): two 10-LED rings and six buttons, as getRGBLedInfo describes them
Env.leds = {}
local function ledsOn()
  setRGBLedColor = function(i, r, g, b) Env.leds[i] = { r, g, b }; return true end
  applyRGBLedColors = function() end
  getRGBLedInfo = function() return { length = 26, bling = 20, cfs = { first = 20, count = 6, perSwitch = 1 },
    groups = { gimbal_left = { first = 10, count = 10, startAngle = 10, direction = -1 }, gimbal_right = { first = 0, count = 10, startAngle = 190, direction = -1 } } } end
end

---------------------------------------------------------------- running it
local S
Env.worst = 0
local function load(w, leds)
  LCD_W, LCD_H = w, 64
  if leds then ledsOn() else setRGBLedColor, applyRGBLedColors, getRGBLedInfo = nil, nil, nil end
  S = dofile("src/SCRIPTS/TELEMETRY/qd.lua")
  S.init()
end
local function run(ev)
  local c = 0
  debug.sethook(function() c = c + 1 end, "", 1)
  S.run(ev)
  debug.sethook()
  Env.worst = math.max(Env.worst, c)
end
local function bg()
  local c = 0
  debug.sethook(function() c = c + 1 end, "", 1)
  S.background()
  debug.sethook()
  Env.worst = math.max(Env.worst, c)
end
local function wait(sec) for _ = 1, sec * 10 do now = now + 10; bg(); run() end end
local function key(e) now = now + 1; run(e); run() end
Env.load, Env.run, Env.wait, Env.key = load, run, wait, key
Env.drawn = function() return drawn end
if MONO_ENV_ONLY then return Env end

local function has(s) for _, d in ipairs(drawn) do if d[1] == "T" and string.find(d[7], s, 1, true) then return d end end end
-- every text inside the screen and clear of every other text
local function layoutOk(where)
  local T = {}
  for _, d in ipairs(drawn) do
    if d[1] == "T" then
      T[#T + 1] = d
      ok(d[2] >= 0 and d[2] + d[4] <= LCD_W + 1 and d[3] >= 0 and d[3] + d[5] <= LCD_H + 1, where .. ": inside " .. LCD_W .. "x64: '" .. d[7] .. "'")
    end
  end
  for i = 1, #T do
    for j = i + 1, #T do
      local a, b = T[i], T[j]
      local apart = a[2] + a[4] <= b[2] + 1 or b[2] + b[4] <= a[2] + 1 or a[3] + a[5] <= b[3] + 1 or b[3] + b[5] <= a[3] + 1
      ok(apart, where .. ": '" .. a[7] .. "' over '" .. b[7] .. "'")
    end
  end
end

for _, w in ipairs({ 128, 212 }) do
  now = 0; V.FM, V.thr, V.RxBt, V.RQly = "ACRO*", -1024, 16.4, 100
  MOD[1][3], MOD[2][3], MOD[3][3] = 7, 0, 3
  load(w)
  -- FLY
  wait(2)
  ok(has("4.10V") and has("4S") and has("Disarmed") and has("1/2"), w .. " disarmed: per-cell voltage, 4S, page 1/2")
  layoutOk(w .. " FLY disarmed")
  V.FM = "ACRO"; V.thr = 200; wait(20)
  ok(has("ARMED") and has("Armed") and has("0:"), w .. " armed with time")
  layoutOk(w .. " FLY armed")
  V.RxBt = 13.6; wait(5)
  ok(Env.buzz > 0, "battery LOW buzzes")
  ok(has("LOW"), "LOW shown next to the pack")
  layoutOk(w .. " FLY low")
  key(EVT_VIRTUAL_NEXT)
  ok(has("LINK"), "the wheel changes the page (armed too)")
  key(EVT_VIRTUAL_EXIT)
  V.FM = "ACRO*"; V.thr = -1024; V.RxBt = 14.8; wait(32)
  ok(has("Pack summary") and has("Lowest"), w .. " summary opens after landing")
  layoutOk(w .. " summary")
  key(EVT_VIRTUAL_ENTER)
  ok(not has("Pack summary"), "ENTER closes it")
  key(EVT_VIRTUAL_ENTER)
  ok(has("Pack summary"), "ENTER on FLY opens the last summary")
  key(EVT_VIRTUAL_EXIT)
  TIMER.mode, TIMER.value = 1, 95; wait(1)
  ok(has("Timer 1") and has("1:35"), "Timer 1 shown when set")
  TIMER.mode = 0

  -- LINK: read, pick, confirm, write, read back
  key(EVT_VIRTUAL_NEXT)
  ok(has("LINK") and has("2/2"), w .. " LINK page")
  wait(3)
  ok(has("500Hz") and has("100mW") and has("Std"), w .. " ELRS settings read: " .. tostring(has("Rate") and has("Rate")[7]))
  layoutOk(w .. " LINK")
  key(EVT_VIRTUAL_ENTER); key(EVT_VIRTUAL_ENTER)
  ok(has("Packet rate"), "rate list opens")
  layoutOk(w .. " LINK pick")
  key(EVT_VIRTUAL_PREV); key(EVT_VIRTUAL_ENTER)
  ok(has("Packet rate?") and has("333Hz Full") and has("Change"), "confirm lists now and new")
  layoutOk(w .. " LINK confirm")
  key(EVT_VIRTUAL_ENTER)
  wait(2)
  ok(MOD[1][3] == 6 and has("Changed and checked"), "rate written and read back")
  layoutOk(w .. " LINK result")
  key(EVT_VIRTUAL_ENTER)
  -- armed: no change
  V.FM = "ACRO"; wait(1)
  key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_ENTER)
  ok(has("Armed") and MOD[3][3] == 3, "armed: nothing changes")
  key(EVT_VIRTUAL_ENTER); V.FM = "ACRO*"; wait(1)
  -- presets: Race / Freestyle / Long range come ready-made; save the current set as Custom, change power, apply Custom
  key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_ENTER)
  ok(has("Race") and has("Long range"), "presets listed")
  layoutOk(w .. " presets")
  key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_ENTER)
  ok(has("Save as Custom?"), "an empty preset offers to save")
  layoutOk(w .. " preset save")
  key(EVT_VIRTUAL_ENTER)
  ok(has("Saved as Custom") and string.find(FS["/SCRIPTS/QD/crafts/elrsfav.txt"] or "", "rate4=333Hz Full", 1, true), "preset saved to crafts/elrsfav.txt")
  key(EVT_VIRTUAL_ENTER)
  MOD[3][3], MOD[1][3] = 5, 7
  key(EVT_VIRTUAL_EXIT); key(EVT_VIRTUAL_EXIT); key(EVT_VIRTUAL_EXIT)   -- leave and come back: read again
  key(EVT_VIRTUAL_NEXT); wait(3)
  ok(has("500mW"), "module read again")
  key(EVT_VIRTUAL_ENTER); key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_ENTER)
  key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_ENTER)   -- Custom, 4th
  ok(has("Apply Custom?") and has("500>100mW"), "apply lists the changes")
  layoutOk(w .. " preset apply")
  key(EVT_VIRTUAL_ENTER)
  ok(has("Changing"), "busy while writing")
  key(EVT_VIRTUAL_NEXT_PAGE)
  ok(has("Changing"), "no page change while writing")
  wait(3)
  ok(MOD[1][3] == 6 and MOD[3][3] == 3 and has("Preset applied"), "preset applied, each setting read back")
  key(EVT_VIRTUAL_ENTER)
  ok(has("Custom"), "matching preset named on LINK")
  local fav = "/SCRIPTS/QD/crafts/elrsfav.txt"
  FS[fav] = string.gsub(FS[fav], "n4=Custom", "n4=Long range")
  key(EVT_VIRTUAL_EXIT); key(EVT_VIRTUAL_EXIT); key(EVT_VIRTUAL_NEXT); wait(3)
  ok(has("Long range"), "a long preset name fits")
  layoutOk(w .. " LINK long preset")
  -- no module
  key(EVT_VIRTUAL_EXIT); key(EVT_VIRTUAL_EXIT); Env.elrsOn = false
  key(EVT_VIRTUAL_NEXT); wait(3)
  ok(has("No answer"), "no module: says so")
  layoutOk(w .. " no module")
  Env.elrsOn = true; key(EVT_VIRTUAL_ENTER); wait(3)
  ok(has("500Hz") or has("333Hz Full"), "ENTER tries again")
  key(EVT_VIRTUAL_EXIT); key(EVT_VIRTUAL_EXIT)
  for k in pairs(FS) do FS[k] = nil end
end

-- LEDS (radio with rings + 6POS buttons)
now = 0; V.FM = "ACRO*"
load(128, true)
wait(1)
ok(has("1/3"), "LEDS page added on a radio with RGB LEDs")
key(EVT_VIRTUAL_PREV)
ok(has("TXled") and has("Off") and has("Disarmed"), "LEDS page")
layoutOk("LEDS")
key(EVT_VIRTUAL_ENTER); key(EVT_VIRTUAL_ENTER)
ok(has("Lights on?"), "turning on asks first")
layoutOk("LEDS confirm")
key(EVT_VIRTUAL_ENTER)
ok(CF[1].active == 0 and CF[2].active == 1 and string.find(FS["/SCRIPTS/QD/lights.txt"] or "", "on=1", 1, true)
  and FS["/SCRIPTS/QD/lightsf.txt"] == "Air75|0\n", "on: model LED line paused and saved, lights.txt on")
wait(1)
ok(Env.leds[10] ~= nil, "LEDs driven")
key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_ENTER); key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_NEXT)
ok(has("Blue"), "editing the Disarmed look")
layoutOk("LEDS edit")
key(EVT_VIRTUAL_ENTER)
ok(string.find(FS["/SCRIPTS/QD/lights.txt"], "d.color=0,80,255", 1, true), "look saved")
key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_NEXT)
ok(has("Feedback") and has("On"), "feedback lights row")
key(EVT_VIRTUAL_NEXT)
ok(has("Buttons") and has("Auto"), "button mode row (scrolled)")
layoutOk("LEDS scrolled")
key(EVT_VIRTUAL_ENTER); key(EVT_VIRTUAL_NEXT); key(EVT_VIRTUAL_EXIT)
ok(has("Auto") and not string.find(FS["/SCRIPTS/QD/lights.txt"], "buttons=radio", 1, true), "EXIT puts the value back")
V.FM = "ACRO"; wait(1); key(EVT_VIRTUAL_ENTER)
ok(has("Armed - disarm"), "armed: lights not changed")
key(EVT_VIRTUAL_ENTER); V.FM = "ACRO*"; wait(1)
for _ = 1, 5 do key(EVT_VIRTUAL_PREV) end
key(EVT_VIRTUAL_ENTER)
ok(CF[1].active == 1 and FS["/SCRIPTS/QD/lightsf.txt"] == "" and string.find(FS["/SCRIPTS/QD/lights.txt"], "on=0", 1, true), "off: model LED line back")
-- restart with Lights off: the engine is not loaded
CF[1].active = 0
load(128, true); Env.leds = {}; wait(1)
ok(next(Env.leds) == nil, "Lights off after restart: engine not started")

ok(Env.worst < 15000, "worst call " .. Env.worst .. " instructions")
-- EdgeTX Lua has no string methods (s:sub): the lite files use string.sub(s, ...)
for _, f in ipairs({ "SCRIPTS/TELEMETRY/qd", "SCRIPTS/QD/pg_link", "SCRIPTS/QD/pg_leds", "SCRIPTS/QD/ltx" }) do
  local n = 0
  for line in realIo.lines("src/" .. f .. ".lua") do
    n = n + 1
    for m in string.gmatch(string.gsub(line, "%-%-.*$", ""), ":(%a+)%(") do
      ok(not ({ find = 1, match = 1, sub = 1, gsub = 1, gmatch = 1, format = 1, upper = 1, lower = 1, rep = 1, byte = 1, len = 1 })[m], f .. ".lua:" .. n .. " uses :" .. m .. "()")
    end
  end
end
if fails > 0 then print(fails .. " failed"); os.exit(1) end
print("all mono tests passed (worst call " .. Env.worst .. " instructions)")
