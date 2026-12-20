local newLights = dofile("src/WIDGETS/QuadDeck/lights.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end

-- Fake hardware: remembers the last colour per LED ("rel" = handed back), counts sets and applies.
local function fake()
  local o = { led = {}, sets = 0, applies = 0 }
  function o.set(i, r, g, b) o.sets = o.sets + 1; o.led[i] = r and { r, g, b } or "rel" end
  function o.apply() o.applies = o.applies + 1 end
  return o
end
local function is(c, r, g, b) return type(c) == "table" and c[1] == r and c[2] == g and c[3] == b end
local LEFT, RIGHT, BTN = 10, 0, 20     -- first LED of each group (TX15 layout)
local DIS = { link = true, thr = -1024 }
local function base(extra)
  local c = { on = true, maxBright = 1, overlays = { heat = false, find = false }, buttons = "radio",
              disarmed = { effect = "solid", color = { 100, 100, 100 }, bright = 1 },
              armed = { effect = "solid", color = { 0, 100, 0 }, bright = 1 } }
  for k, v in pairs(extra or {}) do c[k] = v end
  return c
end
local function with(s, extra) local o = {} for k, v in pairs(s) do o[k] = v end for k, v in pairs(extra) do o[k] = v end return o end

-- Off by default: nothing sent.
local o = fake(); local Lt = newLights(o)
ok(Lt.step(0, DIS) == false and o.sets == 0, "off by default: no LED writes")

-- Disarmed / Armed looks, only changed LEDs, one apply.
o = fake(); Lt = newLights(o); Lt.config(base())
ok(Lt.step(0, DIS) and o.applies == 1 and o.sets == 26, "first frame: all 26 LEDs, one apply")
ok(is(o.led[LEFT], 100, 100, 100) and o.led[BTN] == "rel", "disarmed look on rings, buttons left to the radio")
o.sets, o.applies = 0, 0
Lt.step(100, DIS)
ok(o.sets == 0 and o.applies == 0, "nothing changed: no writes, no apply")
Lt.step(200, with(DIS, { armed = true }))
ok(o.sets == 20 and o.applies == 1 and is(o.led[RIGHT], 0, 100, 0), "armed look: only the 20 ring LEDs change")

-- 15 Hz cap.
ok(Lt.step(220, DIS) == false and Lt.step(265, DIS) == false and Lt.step(266, DIS) == true, "steps closer than 66 ms skipped")
-- Nothing moving: twice a second, but a change shows at once.
o = fake(); Lt = newLights(o); Lt.config(base())
Lt.step(1000, DIS); Lt.step(1100, DIS)
ok(Lt.step(1200, DIS) == false and Lt.step(1600, DIS) == true, "solid looks, nothing changed: 2 Hz")
ok(Lt.step(1700, with(DIS, { armed = true })) == true, "arming shows at once")
o = fake(); Lt = newLights(o); Lt.config(base({ disarmed = { effect = "breathe", color = { 0, 0, 200 }, bright = 1 } }))
Lt.step(1000, DIS)
ok(Lt.step(1100, DIS) == true, "an animated look keeps 15 Hz")

-- Brightness cap.
o = fake(); Lt = newLights(o); Lt.config(base({ maxBright = 0.2, disarmed = { effect = "solid", color = { 255, 255, 255 }, bright = 1 } }))
Lt.step(0, DIS)
ok(is(o.led[LEFT], 51, 51, 51), "look brightness capped by maxBright")

-- Switch looks: newest first, above Armed / Disarmed.
o = fake(); Lt = newLights(o)
Lt.config(base({ switches = { { sw = "SA", look = { color = { 0, 0, 200 }, bright = 1 } },
                              { sw = "SB", look = { color = { 200, 0, 0 }, bright = 1 } } } }))
Lt.step(0, with(DIS, { switches = { SA = true } }))
ok(is(o.led[LEFT], 0, 0, 200), "switch look replaces the Disarmed look")
Lt.step(100, with(DIS, { switches = { SA = true, SB = true } }))
ok(is(o.led[LEFT], 200, 0, 0), "newest switch wins")
Lt.step(200, with(DIS, { armed = true, switches = { SA = true } }))
ok(is(o.led[LEFT], 0, 0, 200), "switch look above the Armed look")

-- Overlays above looks; heat on the left ring only; gauge above heat; Find above gauge; failsafe above all.
o = fake(); Lt = newLights(o)
Lt.config(base({ overlays = { heat = true, find = true },
  armed = { effect = "solid", color = { 100, 100, 100 }, bright = 1 } }))
Lt.step(0, with(DIS, { thr = 1024 }))
ok(is(o.led[LEFT], 100, 100, 100), "disarmed: full throttle shows no heat")
local FULL = with(DIS, { thr = 1024, armed = true })
Lt.step(80, FULL)
ok(not is(o.led[LEFT], 100, 100, 100) and o.led[LEFT][1] == 255, "full throttle: heat on the left ring")
ok(is(o.led[RIGHT], 100, 100, 100), "heat leaves the right ring alone")
Lt.step(150, with(DIS, { armed = true }))
ok(is(o.led[LEFT], 100, 100, 100), "zero throttle: no heat, look shows through")
Lt.config(base({ overlays = { gauge = true, find = true }, armed = { effect = "solid", color = { 100, 100, 100 }, bright = 1 } }))
Lt.step(230, with(FULL, { pack = 0.1 }))
local lit, red = 0, 0
for i = 10, 19 do if o.led[i][1] > 0 then lit = lit + 1 end if is(o.led[i], 255, 0, 0) then red = red + 1 end end
ok(red > 0 and red == lit and lit < 10, "pack gauge: low pack = red, partly filled")
Lt.find(1)
Lt.step(330, with(DIS, { thr = 1024, pack = 0.1 }))     -- 330 % 350 >= 100: Find gap
ok(is(o.led[LEFT], 0, 0, 0) and is(o.led[RIGHT], 0, 0, 0), "Find owns both rings between ticks")
Lt.step(700, with(DIS, { thr = 1024, pack = 0.1 }))   -- 700 % 350 = 0: a tick
ok(is(o.led[LEFT], 255, 200, 0), "Find tick, hot = yellow")
Lt.step(1000, with(FULL, { pack = 0.1, failsafe = true }))
ok(is(o.led[LEFT], 255, 0, 0) and is(o.led[RIGHT], 255, 0, 0), "failsafe red above Find")
Lt.find(nil)

-- System layer (feedback lights): disarmed only; on free buttons flash > hello > loading.
local LOOKB = { 100, 100, 100 }                    -- the Disarmed look, as the free buttons show it
o = fake(); Lt = newLights(o); Lt.config(base({ buttons = "auto" }))
Lt.loading(0.5)
Lt.step(0, DIS)
ok(is(o.led[BTN], 200, 200, 200) and is(o.led[BTN + 2], 200, 200, 200) and is(o.led[BTN + 3], 0, 0, 0), "loading 50 %: 3 of 6")
ok(is(o.led[LEFT], 100, 100, 100) and is(o.led[LEFT + 4], 100, 100, 100) and is(o.led[LEFT + 5], 0, 0, 0)
  and is(o.led[RIGHT + 5], 0, 0, 0), "loading 50 %: each ring half full, softer than the buttons")
Lt.hello(0, 0, 255)
Lt.step(100, DIS)
Lt.step(850, DIS)
ok(is(o.led[BTN + 5], 0, 0, 255), "hello: colour peaks on the buttons, above loading")
Lt.flash(false)
Lt.step(920, DIS)
ok(is(o.led[BTN], 255, 0, 0) and is(o.led[LEFT + 7], 255, 0, 0), "flash above hello: red on a failed write, rings too")
Lt.step(1600, DIS)
Lt.step(2700, DIS)
ok(is(o.led[BTN + 5], 0, 0, 0), "flash and hello over: back to loading")
Lt.loading(false)
Lt.step(2800, DIS)
ok(is(o.led[BTN], 100, 100, 100) and is(o.led[LEFT + 7], 100, 100, 100), "loading done: buttons and rings show the look")
Lt.flash(true); Lt.hello(9, 9, 9); Lt.loading()
Lt.step(3000, with(DIS, { armed = true }))
ok(is(o.led[BTN], 0, 100, 0), "armed: no feedback, the Armed look")
Lt.step(3100, DIS)
ok(is(o.led[BTN], 100, 100, 100), "feedback asked for while armed is dropped, not shown later")

-- Hello on the rings: one soft head of light going round, the look elsewhere; over after 1.5 s
o = fake(); Lt = newLights(o); Lt.config(base({ buttons = "auto" }))
Lt.step(0, DIS); Lt.hello(255, 255, 255); Lt.step(100, DIS)
local lit = 0
for i = 0, 19 do if o.led[i][1] > 100 then lit = lit + 1 end end
ok(lit >= 2 and lit <= 6 and is(o.led[LEFT + 5], 100, 100, 100), "hello: a short head on each ring, the look behind")
Lt.step(1700, DIS)
ok(is(o.led[LEFT], 100, 100, 100) and is(o.led[RIGHT], 100, 100, 100) and not Lt.he, "hello over: looks back")
-- feedback lights off: nothing of it shows
o = fake(); Lt = newLights(o); Lt.config(base({ buttons = "auto", fb = false }))
Lt.hello(255, 0, 0); Lt.nav(true); Lt.loading(); Lt.flash(true)
ok(not (Lt.he or Lt.nv or Lt.ld or Lt.fl), "Feedback off: hello, sweep, loading and flash dropped")

-- 6POS Automatic: a button set as a switch keeps the model's colours (handed back), even on failsafe;
-- free ones follow the rings and blink red on failsafe
local SW3 = { false, false, true, false, false, false }
o = fake(); Lt = newLights(o); Lt.config(base({ buttons = "auto" }))
Lt.step(0, with(DIS, { inUse = SW3 }))
ok(o.led[BTN + 2] == "rel" and is(o.led[BTN], 100, 100, 100), "auto: SW3 a switch = radio's own, SW1 = the look")
Lt.flash(true); Lt.step(100, with(DIS, { inUse = SW3 }))
ok(o.led[BTN + 2] == "rel" and is(o.led[BTN], 0, 220, 60), "auto: write flash on free buttons only")
Lt.step(1000, with(DIS, { inUse = SW3, armed = true, failsafe = true }))
ok(is(o.led[BTN], 255, 0, 0) and o.led[BTN + 2] == "rel", "auto: failsafe red on free buttons, SW3 keeps its colours")
-- Radio's own: never touched
o = fake(); Lt = newLights(o); Lt.config(base({ buttons = "radio" }))
Lt.loading(); Lt.step(0, with(DIS, { failsafe = true }))
local any = false; for k = 0, 5 do any = any or type(o.led[BTN + k]) == "table" end
ok(not any, "radio's own: buttons untouched, even on failsafe and writes")
-- All six: the one that is on bright, the others dim, switches included
o = fake(); Lt = newLights(o); Lt.config(base({ buttons = "all" }))
Lt.step(0, with(DIS, { inUse = SW3, btn = SW3 }))
ok(is(o.led[BTN + 2], 100, 100, 100) and is(o.led[BTN], 15, 15, 15), "all six: SW3 on bright, SW1 dim")
-- buttons animate with the look
o = fake(); Lt = newLights(o)
Lt.config(base({ buttons = "auto", disarmed = { effect = "rainbow", color = { 200, 200, 200 }, bright = 1 } }))
Lt.step(0, DIS)
ok(not is(o.led[BTN], o.led[BTN + 3][1], o.led[BTN + 3][2], o.led[BTN + 3][3]), "rainbow runs across the buttons too")
-- old 0.11 names still read
ok(Lt.config({ buttons = "pos" }).buttons == "all" and Lt.config({ buttons = "ind" }).buttons == "auto"
  and Lt.config({}).buttons == "auto", "old button names mapped; default Automatic")

-- page change: one sweep left ring > SW1..SW6 > right ring (back = the other way); sub-page: a blink of the free
-- buttons; none when armed
local function litAt(o2, ids) local n = 0 for _, i in ipairs(ids) do local c = o2.led[i]; if type(c) == "table" and c[1] > 20 then n = n + 1 end end return n end
local LEFTS, RIGHTS, BTNS = {}, {}, {}
for k = 0, 9 do LEFTS[#LEFTS + 1] = LEFT + k; RIGHTS[#RIGHTS + 1] = RIGHT + k end
for k = 0, 5 do BTNS[#BTNS + 1] = BTN + k end
o = fake(); Lt = newLights(o); Lt.config(base({ buttons = "auto", disarmed = { effect = "off" } }))
Lt.step(0, DIS); Lt.nav(true, 1); Lt.step(100, DIS)
ok(litAt(o, LEFTS) > 0 and litAt(o, RIGHTS) == 0, "next tab: the sweep starts on the left ring")
Lt.step(200, DIS)
ok(litAt(o, BTNS) > 0, "then crosses the buttons")
Lt.step(420, DIS)
ok(litAt(o, RIGHTS) > 0 and litAt(o, LEFTS) == 0, "and ends on the right ring")
Lt.step(900, DIS)
ok(litAt(o, LEFTS) + litAt(o, RIGHTS) + litAt(o, BTNS) == 0, "sweep over")
Lt.nav(true, -1); Lt.step(1000, DIS)
ok(litAt(o, RIGHTS) > 0 and litAt(o, LEFTS) == 0, "back: starts on the right ring")
Lt.step(1500, DIS)
Lt.nav(false); Lt.step(1600, DIS)
local all = true; for k = 0, 5 do all = all and type(o.led[BTN + k]) == "table" and o.led[BTN + k][1] > 0 end
ok(all and litAt(o, LEFTS) == 0, "sub-page: the buttons blink, rings stay")
Lt.nav(true); Lt.step(1700, with(DIS, { armed = true }))
ok(not Lt.nv, "no sweep while armed")
-- the sweep shows above an overlay (feedback > functional)
o = fake(); Lt = newLights(o); Lt.config(base({ overlays = { gauge = true }, disarmed = { effect = "off" } }))
Lt.step(0, with(DIS, { pack = 0 })); Lt.nav(true, 1); Lt.step(100, with(DIS, { pack = 0 }))
ok(litAt(o, LEFTS) > 0, "sweep above the pack gauge")

-- Turning Lights off hands overridden buttons back once.
o = fake(); Lt = newLights(o); Lt.config(base({ buttons = "auto" }))
Lt.loading(1); Lt.step(0, DIS)
Lt.config(base({ on = false }))
o.sets = 0
Lt.step(100, DIS)
ok(o.led[BTN] == "rel" and o.sets == 6, "off: buttons released")
o.sets = 0; Lt.step(200, DIS)
ok(o.sets == 0, "off: then silent")
-- Sim: off unless chosen.
o = fake(); Lt = newLights(o); Lt.config(base())
Lt.step(0, with(DIS, { sim = true }))
ok(o.sets == 0, "sim: lights off by default")
Lt.config(base({ sim = true })); Lt.step(100, with(DIS, { sim = true }))
ok(o.sets == 26, "sim: on when chosen")

-- Flash rate: no LED goes dark -> bright more than 3 / s (armed: 2 / s) over 3 s at 20 Hz.
local function rate(cfg, s, setup)
  local o2 = fake(); local L2 = newLights(o2); L2.config(cfg)
  if setup then setup(L2) end
  local seq = {}
  for t = 0, 3000, 50 do
    L2.step(t, s)
    for i = 0, 25 do
      local c = o2.led[i]
      seq[i] = seq[i] or {}
      seq[i][#seq[i] + 1] = type(c) == "table" and c[1] + c[2] + c[3] or 0
    end
  end
  local worst = 0
  for i = 0, 25 do
    local peak, n, on = 0, 0, nil
    for _, v in ipairs(seq[i]) do peak = math.max(peak, v) end
    if peak >= 30 then
      for _, v in ipairs(seq[i]) do
        local now = v >= peak / 2
        if now and on == false then n = n + 1 end
        on = now
      end
    end
    worst = math.max(worst, n)
  end
  return worst
end
local STICK = { link = true, thr = 1024, rud = 300, ail = 500, ele = -200 }
local ALL = { heat = true, find = true, arm = true, gauge = true, gps = true }
for _, e in ipairs({ "solid", "stick", "breathe", "gradient", "rainbow", "police", "off" }) do
  local c = base({ disarmed = { effect = e, color = { 200, 0, 0 }, color2 = { 0, 0, 200 } },
                   armed = { effect = e, color = { 200, 0, 0 }, color2 = { 0, 0, 200 } } })
  ok(rate(c, STICK) <= 9, e .. ": at most 3 flashes / s")
  ok(rate(c, with(STICK, { armed = true })) <= 6, e .. ": armed at most 2 flashes / s")
end
local FC = base({ overlays = { find = true } })
local function hot(L2) L2.find(1) end
ok(rate(FC, DIS, hot) <= 9 and rate(FC, with(DIS, { armed = true }), hot) <= 6, "Find: hottest tick still capped")
ok(rate(base(), with(DIS, { failsafe = true })) <= 6, "failsafe double blink: 2 / s")
ok(rate(base({ overlays = { arm = true } }), with(DIS, { prearm = true })) <= 9, "prearm breathe")
ok(rate(base({ buttons = "auto" }), DIS, function(L2) L2.loading() end) <= 9, "loading spinner")
ok(rate(base({ overlays = ALL }), with(STICK, { armed = true, pack = 0.5, lq = 80, sats = 9 }), hot) <= 6, "all overlays armed")
-- Police and the theme shows over a whole cycle: no LED (rings and the six) flashes more than 3 times in any 1 s
local function maxFlash(setup, label)
  local o2 = fake(); local L2 = newLights(o2)
  L2.config(base({ disarmed = { effect = "police", bright = 1 }, buttons = "all" }))
  setup(L2)
  local seq = {}
  for t = 0, 20000, 50 do
    L2.step(t, with(DIS, { btn = { true, true, true, true, true, true } }))
    for i = 0, 40 do local c = o2.led[i]; seq[i] = seq[i] or {}; seq[i][#seq[i] + 1] = type(c) == "table" and c[1] + c[2] + c[3] or 0 end
  end
  local worst, used = 0, 0
  for i = 0, 40 do
    local peak, ons, on = 0, {}, nil
    for _, v in ipairs(seq[i]) do peak = math.max(peak, v) end
    if peak >= 30 then
      used = used + 1
      for n, v in ipairs(seq[i]) do local now = v >= peak / 2; if now and on == false then ons[#ons + 1] = n * 50 end; on = now end
      for a = 1, #ons do local c = 0; for b2 = a, #ons do if ons[b2] - ons[a] < 1000 then c = c + 1 end end; worst = math.max(worst, c) end
    end
  end
  ok(used >= 12 and worst <= 3, label .. ", 20 s: every LED at most 3 flashes in any second (worst " .. worst .. ", " .. used .. " LEDs lit)")
end
maxFlash(function() end, "police")
for _, th in ipairs(newLights(fake()).themes) do
  maxFlash(function(L2) L2.preview(th.disarmed) end, "theme " .. th.name)
  ok(th.disarmed.show, "theme " .. th.name .. " is a show")
end
-- Armed: police turns into its calm solid colour.
o = fake(); Lt = newLights(o)
Lt.config(base({ armed = { effect = "police", color = { 0, 0, 90 }, bright = 1 } }))
Lt.step(0, with(DIS, { armed = true }))
ok(is(o.led[LEFT], 0, 0, 90) and is(o.led[RIGHT], 0, 0, 90), "armed: police becomes solid")
for _, t in ipairs(Lt.themes) do
  ok(t.armed.effect ~= "police" and t.armed.effect ~= "rainbow", "theme " .. t.name .. ": calm armed look")
end
-- A theme is a show only: a saved one is ignored.
o = fake(); Lt = newLights(o); Lt.config(base({ theme = "hanukkah" }))
Lt.step(0, with(DIS, { armed = true }))
ok(is(o.led[LEFT], 0, 100, 0), "theme never flown")

-- Config validation.
Lt = newLights(fake())
local c = Lt.config({ on = "yes", maxBright = 5, theme = "nope", extra = 1,
  disarmed = { effect = "laser", color = { 300, -5 }, bright = "x" },
  armed = { effect = "breathe", color = { 300, -5, 12.4 }, bright = 2 },
  overlays = { heat = "no", gps = true, bogus = true },
  switches = { { sw = "SA" }, { sw = 5 }, "x", { sw = "S A" } } })
ok(c.on == false and c.maxBright == 1 and c.theme == nil and c.extra == nil, "bad top-level values: safe defaults")
ok(c.disarmed.effect == "solid" and c.disarmed.color[1] == 200 and c.disarmed.bright == 0.15, "bad look: default look")
ok(c.armed.effect == "breathe" and is(c.armed.color, 255, 0, 12) and c.armed.bright == 1, "colours and brightness clamped")
ok(c.overlays.heat == true and c.overlays.gps == true and c.overlays.bogus == nil, "overlays: defaults + unknown dropped")
ok(#c.switches == 1 and c.switches[1].sw == "SA" and c.switches[1].look.effect == "solid", "only valid switch entries")
ok(Lt.config(nil).on == false and Lt.config(42).maxBright == 0.5, "no config: off, default cap")

-- Serialize round trip.
local function same(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
local full = { on = true, sim = true, maxBright = 0.37, buttons = "all", fb = false,
  disarmed = { effect = "gradient", color = { 1, 2, 3 }, color2 = { 250, 251, 252 }, bright = 0.33 },
  armed = { effect = "stick", color = { 0, 255, 0 }, bright = 0.5 },
  overlays = { heat = false, arm = true, gps = true },
  switches = { { sw = "SA", look = { effect = "police", bright = 0.9 } }, { sw = "SF", look = { effect = "rainbow" } } } }
local txt = Lt.serialize(full)
ok(string.sub(txt, 1, 4) == "v=1\n", "first line is the format version")
ok(same(Lt.parse(txt), Lt.config(full)), "serialize -> parse round trip")
ok(same(Lt.parse(Lt.serialize({})), Lt.config({})), "defaults round trip")
ok(Lt.parse("v=2\non=1\n") == nil and Lt.parse("on=1\n") == nil and Lt.parse(nil) == nil, "unknown version / no version: nil")
local p = Lt.parse("v=1\r\non=1\r\nfuture.key=7\nwhatever\nd.effect=breathe\n")
ok(p and p.on == true and p.disarmed.effect == "breathe", "unknown keys ignored, CRLF ok")

-- LED layout: EdgeTX 3.0 map, 2.12 TX15 (26 LEDs), other radios one ring
getRGBLedInfo = function() return { groups = { gimbal_left = { first = 0, count = 4 }, gimbal_right = { first = 4, count = 4 } }, cfs = { first = 8, count = 6, perSwitch = 1 } } end
local LL = newLights(fake()).layout
ok(#LL.left == 4 and #LL.right == 4 and #LL.buttons == 6 and LL.buttons[1] == 8, "3.0: layout from getRGBLedInfo")
getRGBLedInfo, LED_STRIP_LENGTH = nil, 26
ok(newLights(fake()).layout.buttons[1] == 20, "2.12, 26 LEDs: TX15 layout")
LED_STRIP_LENGTH = 12
LL = newLights(fake()).layout
ok(#LL.left == 12 and #LL.buttons == 0, "2.12, other radio: one ring, no buttons")
LED_STRIP_LENGTH = nil

-- the installer said no rings are fitted: only SW1-SW6 are driven
do
  local o2 = fake(); o2.noRings = true
  local L2 = newLights(o2)
  ok(#L2.layout.left == 0 and #L2.layout.right == 0 and #L2.layout.buttons == 6, "no rings: buttons only")
end
-- F1 RPM: armed, the throttle fills both rings from the bottom, green > amber > red; the six fill in the same colours;
-- over 95 % everything flashes red (2.5 / s); nothing while disarmed
do
  local o2 = fake(); local L2 = newLights(o2)
  L2.config(base({ overlays = { rpm = true }, buttons = "all" }))
  L2.step(0, with(DIS, { thr = 1024 }))
  ok(is(o2.led[LEFT], 100, 100, 100), "f1 rpm: nothing while disarmed")
  L2.step(100, with(DIS, { armed = true, thr = -1024 }))
  ok(is(o2.led[LEFT], 0, 0, 0) and is(o2.led[BTN], 0, 0, 0), "f1 rpm idle: rings and buttons dark")
  L2.step(200, with(DIS, { armed = true, thr = 0 }))
  local lit, g, am, rd = 0, 0, 0, 0
  for i = 0, 19 do local c = o2.led[i]; if c[1] + c[2] + c[3] > 0 then lit = lit + 1 end
    if is(c, 0, 220, 60) then g = g + 1 elseif is(c, 255, 140, 0) then am = am + 1 elseif is(c, 255, 0, 0) then rd = rd + 1 end end
  ok(lit > 4 and lit < 16 and g > 0 and am > 0 and rd == 0, "f1 rpm half: rings half full, green and amber, no red yet")
  ok(is(o2.led[BTN], 0, 220, 60) and is(o2.led[BTN + 2], 255, 140, 0) and is(o2.led[BTN + 5], 0, 0, 0), "f1 rpm half: green, amber lit, red not yet")
  L2.step(300, with(DIS, { armed = true, thr = 700 }))
  ok(is(o2.led[BTN + 4], 255, 0, 0) and is(o2.led[BTN + 5], 0, 0, 0), "f1 rpm 84 %: the first red one on")
  L2.step(400, with(DIS, { armed = true, thr = 1024 }))
  ok(is(o2.led[LEFT], 255, 0, 0) and is(o2.led[BTN], 255, 0, 0), "f1 rpm full: all red")
  L2.step(600, with(DIS, { armed = true, thr = 1024 }))
  ok(is(o2.led[LEFT], 0, 0, 0) and is(o2.led[BTN + 5], 0, 0, 0), "f1 rpm full: flashes (2.5 / s)")
end

-- F1 RPM with a Stick look: F1 RPM as ever, a white LED where each stick points.
-- Stick with a background: the ring in the background colour, the look's colour where the stick points
do
  local o4 = fake(); local L4 = newLights(o4)
  L4.config(base({ overlays = { rpm = true }, buttons = "all",
    armed = { effect = "stick", color = { 255, 0, 0 }, color2 = { 0, 0, 255 }, bright = 1 } }))
  L4.step(0, DIS)
  L4.step(100, with(DIS, { armed = true, thr = 1024, rud = 0 }))      -- left stick straight up, full throttle
  local top, bot = o4.led[LEFT], o4.led[LEFT]
  for i = 10, 19 do local c = o4.led[i]; if c[1] > top[1] then top = c end; if c[3] > bot[3] then bot = c end end
  local white, blue = 0, 0
  for i = 10, 19 do if is(o4.led[i], 200, 200, 200) then white = white + 1 elseif is(o4.led[i], 0, 80, 255) then blue = blue + 1 end end
  ok(white == 1 and blue == 0, "F1 RPM with Stick: one white LED at the stick")
  local red = 0; for i = 10, 19 do if is(o4.led[i], 255, 0, 0) then red = red + 1 end end
  ok(red == 9, "F1 RPM with Stick: full throttle flashes red around it")
  ok(is(o4.led[BTN], 255, 0, 0), "F1 RPM with Stick: the six flash red at full throttle")
  L4.config(base({ armed = { effect = "stick", color = { 255, 0, 0 }, color2 = { 0, 0, 255 }, bright = 1 } }))
  L4.step(300, with(DIS, { armed = true, thr = 1024, rud = 0 }))
  top, bot = o4.led[LEFT], o4.led[LEFT]
  for i = 10, 19 do local c = o4.led[i]; if c[1] > top[1] then top = c end; if c[3] > bot[3] then bot = c end end
  ok(top[1] > 200 and top[3] < 60, "stick with background: red where the stick points")
  ok(bot[3] > 100 and bot[1] == 0, "stick with background: blue away from it")
end

-- Overlays that cannot share the rings: an old saved clash keeps the one that showed; heat + GPS fit
do
  local L3 = newLights(fake())
  local c = L3.config(base({ overlays = { rpm = true, heat = true } }))
  ok(c.overlays.rpm and not c.overlays.heat, "clash: F1 RPM kept (it hid heat), heat off")
  c = L3.config(base({ overlays = { rpm = true, heat = true, gps = true } }))
  ok(c.overlays.gps and c.overlays.heat and not c.overlays.rpm, "clash: GPS kept (it hid F1 RPM's right ring), heat fits with it")
  c = L3.config(base({ overlays = { heat = true, gps = true, arm = true } }))
  ok(c.overlays.heat and c.overlays.gps and c.overlays.arm, "heat, GPS and arm state go together")
  c = L3.config(base({ overlays = { gauge = true, heat = true } }))
  ok(c.overlays.gauge and not c.overlays.heat, "clash: Pack / LQ kept, heat off")
  for a, l in pairs(L3.clash) do for b in pairs(l) do ok(L3.clash[b] and L3.clash[b][a], "clash is both ways: " .. a .. " " .. b) end end
end
print(fails == 0 and "all lights tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
