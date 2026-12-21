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
  local c = { on = true, maxBright = 1, ground = "look", air = "look", buttons = "radio",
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
ok(o.sets == 20 and o.applies == 1 and is(o.led[RIGHT], 0, 220, 60), "arming: only the 20 ring LEDs change (the 2 s green)")

-- 15 Hz cap.
local ARM = with(DIS, { armed = true })
ok(Lt.step(220, ARM) == false and Lt.step(265, ARM) == false and Lt.step(266, ARM) == true, "steps closer than 66 ms skipped")
ok(Lt.step(280, DIS) == true and Lt.step(310, with(DIS, { failsafe = true })) == true and is(o.led[LEFT], 255, 0, 0),
  "disarming and a failsafe show at once, not after the 66 ms gate")
Lt.step(400, DIS)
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
Lt.step(200, with(DIS, { armed = true, switches = { SA = true } })); Lt.step(2300, with(DIS, { armed = true, switches = { SA = true } }))
ok(is(o.led[LEFT], 0, 0, 200), "switch look above the Armed look")

-- Throttle heat in flight: the left ring a clean bar (dark above), the right ring the Armed look
o = fake(); Lt = newLights(o)
Lt.config(base({ air = "heat", armed = { effect = "solid", color = { 100, 100, 100 }, bright = 1 } }))
Lt.step(0, with(DIS, { thr = 1024 }))
ok(is(o.led[LEFT], 100, 100, 100), "disarmed: full throttle shows no heat")
local FULL = with(DIS, { thr = 1024, armed = true })
Lt.step(80, FULL); Lt.step(2200, FULL)                       -- after the 2 s arm flash
ok(o.led[LEFT][1] == 255 and is(o.led[RIGHT], 100, 100, 100), "full throttle: heat on the left ring, the look on the right")
Lt.step(2300, with(FULL, { thr = 0 }))
local dark, hot = 0, 0
for i = 10, 19 do if is(o.led[i], 0, 0, 0) then dark = dark + 1 elseif o.led[i][1] == 255 then hot = hot + 1 end end
ok(dark > 2 and hot > 2 and dark + hot == 10, "half throttle: lit below, dark above (no look mixed in)")
-- arm state always on: PREARM breathes amber, arming flashes green 2 s
o = fake(); Lt = newLights(o); Lt.config(base())
Lt.step(500, with(DIS, { prearm = true }))
ok(o.led[LEFT][1] > o.led[LEFT][3] and o.led[LEFT][2] < o.led[LEFT][1], "PREARM: amber breathe")
Lt.step(1000, with(DIS, { armed = true }))
ok(is(o.led[LEFT], 0, 220, 60), "armed: 2 s green")
Lt.step(3100, with(DIS, { armed = true }))
ok(is(o.led[LEFT], 0, 100, 0), "then the Armed look")
-- Find above the rings' owner, failsafe above Find
o = fake(); Lt = newLights(o); Lt.config(base({ ground = "status" }))
Lt.find(1)
Lt.step(330, with(DIS, { pack = 0.1 }))     -- 330 % 350 >= 100: Find gap
ok(is(o.led[LEFT], 0, 0, 0) and is(o.led[RIGHT], 0, 0, 0), "Find owns both rings between ticks")
Lt.step(700, with(DIS, { pack = 0.1 }))     -- a tick
ok(is(o.led[LEFT], 255, 200, 0), "Find tick, hot = yellow")
Lt.step(1000, with(DIS, { pack = 0.1, failsafe = true }))
ok(is(o.led[LEFT], 255, 0, 0) and is(o.led[RIGHT], 255, 0, 0), "failsafe red above Find")
Lt.find(nil)

-- Flight status: the six = the pack (green, fewer as it drains, top one dims), sag blinks, link on the right ring
local function six(o2) local t = {} for k = 0, 5 do t[k + 1] = o2.led[BTN + k] end return t end
o = fake(); Lt = newLights(o); Lt.config(base({ ground = "status", air = "status", buttons = "all" }))
Lt.step(0, with(DIS, { pack = 1, lq = 100 }))
local S = six(o)
ok(is(S[1], 0, 220, 60) and is(S[6], 0, 220, 60), "full pack: six green")
Lt.step(600, with(DIS, { pack = 0.75, lq = 100 }))
S = six(o)
ok(is(S[4], 0, 220, 60) and S[5][2] > 0 and S[5][2] < 220 and is(S[6], 0, 0, 0), "75 %: four green, the fifth dimmed, the sixth out")
Lt.step(1200, with(DIS, { pack = 0.25, lq = 100 }))
ok(is(six(o)[1], 255, 140, 0), "under 30 %: amber")
Lt.step(1800, with(DIS, { pack = 0.1, lq = 100 }))
ok(six(o)[1][1] > 100 and six(o)[1][2] == 0, "under 15 %: red (the last one dimming)")
local lit = 0
for i = 0, 9 do if is(o.led[RIGHT + i], 200, 200, 200) then lit = lit + 1 end end
ok(lit == 10, "right ring: the link, full and neutral")
-- sag: armed, a punch takes the pack from 80 % to 50 %: the LEDs it takes off blink in the pack's colour
o = fake(); Lt = newLights(o); Lt.config(base({ air = "status", buttons = "all" }))
local FLY = with(DIS, { armed = true, lq = 100 })
Lt.step(0, with(FLY, { pack = 0.8, thr = -1024 })); Lt.step(2100, with(FLY, { pack = 0.8, thr = -1024 }))
Lt.step(2200, with(FLY, { pack = 0.5, thr = 1024 }))       -- 2200 % 500 < 250: on
S = six(o)
ok(is(S[3], 0, 220, 60) and is(S[5], 0, 220, 60) and is(S[6], 0, 0, 0), "sag on: lit to the rest level (80 %), in green")
Lt.step(2350, with(FLY, { pack = 0.5, thr = 1024 }))       -- off half
S = six(o)
ok(is(S[3], 0, 220, 60) and is(S[4], 0, 0, 0), "sag off: the loaded level (50 %) stays, the sag blinks")
Lt.step(3200, with(FLY, { pack = 0.1, thr = 1024 }))       -- the punch takes it under 15 %
ok(is(six(o)[2], 255, 0, 0), "sag under critical: red")
Lt.config(base({ air = "status", sag = "red", buttons = "all" }))
Lt.step(4000, with(FLY, { pack = 0.8, thr = -1024 })); Lt.step(4200, with(FLY, { pack = 0.5, thr = 1024 }))
ok(is(six(o)[4], 255, 0, 0) and is(six(o)[1], 0, 220, 60), "sag always red, if chosen")
-- GPS first on the ground: satellites fill the right ring until 8
o = fake(); Lt = newLights(o); Lt.config(base({ ground = "status" }))
Lt.step(0, with(DIS, { pack = 1, lq = 100, sats = 3 }))
lit = 0; for i = 0, 9 do if o.led[RIGHT + i][1] > 0 then lit = lit + 1 end end
ok(lit > 0 and lit < 6, "ground, 3 satellites: the right ring partly filled")
Lt.step(600, with(DIS, { pack = 1, lq = 100, sats = 9 }))
lit = 0; for i = 0, 9 do if o.led[RIGHT + i][1] > 0 then lit = lit + 1 end end
ok(lit == 10, "8 or more: the link again")
-- no link, no pack: the look
o = fake(); Lt = newLights(o); Lt.config(base({ ground = "status" }))
Lt.step(0, { thr = -1024 })
ok(is(o.led[LEFT], 100, 100, 100) and is(o.led[RIGHT], 100, 100, 100), "status without data: the look")
-- left ring Throttle heat in flight, if chosen
o = fake(); Lt = newLights(o); Lt.config(base({ air = "status", stLeft = "heat" }))
Lt.step(0, with(FLY, { pack = 1, thr = 1024 })); Lt.step(2100, with(FLY, { pack = 1, thr = 1024 }))
ok(o.led[LEFT][1] == 255 and o.led[LEFT][2] > 0, "status, left ring heat")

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
ok(o.led[BTN] == "rel" and is(o.led[LEFT + 7], 100, 100, 100), "loading done: the rings show the look, the buttons back to the radio")
Lt.flash(true); Lt.hello(9, 9, 9); Lt.loading()
Lt.step(3000, with(DIS, { armed = true }))
ok(o.led[BTN] == "rel", "armed: no feedback on the buttons")
Lt.step(3100, DIS)
ok(o.led[BTN] == "rel" and is(o.led[LEFT], 100, 100, 100), "feedback asked for while armed is dropped, not shown later")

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
ok(o.led[BTN + 2] == "rel" and o.led[BTN] == "rel", "auto: SW3 a switch = radio's own; an ordinary look keeps SW1 off")
Lt.flash(true); Lt.step(100, with(DIS, { inUse = SW3 }))
ok(o.led[BTN + 2] == "rel" and is(o.led[BTN], 0, 220, 60), "auto: write flash on free buttons only")
Lt.step(1000, with(DIS, { inUse = SW3, armed = true, failsafe = true }))
ok(is(o.led[BTN], 255, 0, 0) and o.led[BTN + 2] == "rel", "auto: failsafe red on free buttons, SW3 keeps its colours")
do local o2 = fake(); local L2 = newLights(o2); L2.config(base({ buttons = "auto", ground = "police" }))
  L2.step(4000, with(DIS, { inUse = SW3 })); L2.step(4050, with(DIS, { inUse = SW3 }))   -- (the first Police call makes its program)
  ok(o2.led[BTN + 2] == "rel" and type(o2.led[BTN]) == "table", "auto: Police paints the free buttons, SW3 keeps its colours") end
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
Lt.config(base({ buttons = "auto", ground = "rainbow" }))
Lt.step(0, DIS)
ok(o.led[BTN] == "rel" and o.led[BTN + 3] == "rel", "rainbow (an ordinary look) leaves the buttons to the radio")
Lt.config(base({ buttons = "auto", ground = "birthday" })); Lt.step(1000, DIS)
ok(type(o.led[BTN]) == "table" and not is(o.led[BTN], o.led[BTN + 3][1], o.led[BTN + 3][2], o.led[BTN + 3][3]), "a show runs across the buttons too")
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
-- the sweep shows above Flight status (feedback > functional)
o = fake(); Lt = newLights(o); Lt.config(base({ ground = "status", disarmed = { effect = "off" } }))
Lt.step(0, with(DIS, { pack = 0 })); Lt.nav(true, 1); Lt.step(100, with(DIS, { pack = 0 }))
ok(litAt(o, LEFTS) > 0, "sweep above Flight status")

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
ok(o.sets == 20 and is(o.led[LEFT], 0, 0, 0) and o.led[BTN] == nil, "sim: lights off by default (rings dark once, buttons untouched)")
o.sets = 0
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
for _, e in ipairs({ "solid", "stick", "breathe", "gradient", "off" }) do
  local c = base({ disarmed = { effect = e, color = { 200, 0, 0 }, color2 = { 0, 0, 200 } },
                   armed = { effect = e, color = { 200, 0, 0 }, color2 = { 0, 0, 200 } } })
  ok(rate(c, STICK) <= 9, e .. ": at most 3 flashes / s")
  ok(rate(c, with(STICK, { armed = true })) <= 6, e .. ": armed at most 2 flashes / s")
end
for _, g in ipairs({ "rainbow", "xmas", "status" }) do
  ok(rate(base({ ground = g, air = g }), with(STICK, { armed = true, pack = 0.5, lq = 80 })) <= 9, g .. " in flight: at most 3 flashes / s")
end
local FC = base()
local function hot(L2) L2.find(1) end
ok(rate(FC, DIS, hot) <= 9 and rate(FC, with(DIS, { armed = true }), hot) <= 6, "Find: hottest tick still capped")
ok(rate(base(), with(DIS, { failsafe = true })) <= 6, "failsafe double blink: 2 / s")
ok(rate(base(), with(DIS, { prearm = true })) <= 9, "prearm breathe")
ok(rate(base({ buttons = "auto" }), DIS, function(L2) L2.loading() end) <= 9, "loading spinner")
ok(rate(base({ air = "status" }), with(STICK, { armed = true, pack = 0.5, lq = 80, sats = 9 }), hot) <= 6, "Flight status and Find armed")
-- The theme shows over a whole cycle (police may flash fast): no LED (rings and the six) flashes more than 3 times in any 1 s
local function maxFlash(setup, label)
  local o2 = fake(); local L2 = newLights(o2)
  L2.config(base({ ground = "police", buttons = "all" }))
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
-- Police: a varied light-bar program, 60 s without errors, only the LEDs it may paint, a failsafe still on top
do
  local o2 = fake(); local L2 = newLights(o2)
  L2.config(base({ ground = "police", air = "police", buttons = "auto" }))
  local SW3b, frames, sigs, whites, allWhite, ringWhite, redL, blueR, bad = { false, false, true, false, false, false }, 0, {}, 0, false, false, false, false, nil
  for t = 0, 60000, 50 do
    local okc, err = pcall(L2.step, t, with(DIS, { inUse = SW3b }))
    if not okc then bad = err; break end
    if o2.led[BTN + 2] ~= "rel" then bad = "SW3 painted" end
    local sig, w6 = {}, 0
    for i = 0, 25 do
      local c = o2.led[i]
      if i ~= BTN + 2 and type(c) ~= "table" then bad = "LED " .. i .. " not painted" end
      if type(c) == "table" then
        sig[#sig + 1] = c[1] > 0 and (c[3] > 0 and "w" or "r") or c[3] > 0 and "b" or "."
        if c[1] > 200 and c[3] > 200 then if i >= BTN then w6 = w6 + 1 else ringWhite = true end end
        if i >= LEFT and i < BTN and c[1] > 0 and c[3] == 0 then redL = true end
        if i < LEFT and c[3] > 0 and c[1] == 0 then blueR = true end
      end
    end
    if w6 > 0 then whites = whites + 1 end
    if w6 >= 5 then allWhite = true end
    sig = table.concat(sig)
    sigs[sig] = true
  end
  local n = 0; for _ in pairs(sigs) do n = n + 1 end
  ok(not bad, "police 60 s: runs, paints every free LED, never SW3 (a switch) " .. tostring(bad or ""))
  ok(n >= 100, "police: the program varies (" .. n .. " different frames in 60 s)")
  ok(whites >= 10 and not allWhite and ringWhite, "police: white bursts on some of the six (never all) and on the rings")
  ok(redL and blueR, "police: red left, blue right")
  L2.step(61000, with(DIS, { armed = true, failsafe = true, inUse = SW3b }))
  ok(is(o2.led[LEFT], 255, 0, 0) and is(o2.led[RIGHT], 255, 0, 0) and is(o2.led[BTN], 255, 0, 0), "police in flight: the failsafe blink still on top")
end
for _, th in ipairs(newLights(fake()).themes) do
  maxFlash(function(L2) L2.preview(th.disarmed) end, "theme " .. th.name)
  ok(th.disarmed.show, "theme " .. th.name .. " is a show")
end
-- Police in flight too, if chosen: light bars, red left, blue right
o = fake(); Lt = newLights(o)
Lt.config(base({ air = "police" }))
local seen = {}
for t = 2100, 6000, 50 do Lt.step(t, with(DIS, { armed = true })); local c = o.led[LEFT]; if c[1] > 0 then seen.r = true end; c = o.led[RIGHT]; if c[3] > 0 then seen.b = true end end
ok(seen.r and seen.b, "police in flight: red left, blue right")
-- A theme is a show only: a saved one is ignored.
o = fake(); Lt = newLights(o); Lt.config(base({ theme = "hanukkah" }))
Lt.step(0, with(DIS, { armed = true })); Lt.step(2100, with(DIS, { armed = true }))
ok(is(o.led[LEFT], 0, 100, 0), "theme never flown")

-- Config validation.
Lt = newLights(fake())
local c = Lt.config({ on = "yes", maxBright = 5, theme = "nope", extra = 1,
  disarmed = { effect = "laser", color = { 300, -5 }, bright = "x" },
  armed = { effect = "breathe", color = { 300, -5, 12.4 }, bright = 2 },
  ground = "laser", air = "rpm", stLeft = "x", sag = "red",
  switches = { { sw = "SA" }, { sw = 5 }, "x", { sw = "S A" } } })
ok(c.on == false and c.maxBright == 1 and c.theme == nil and c.extra == nil, "bad top-level values: safe defaults")
ok(c.disarmed.effect == "solid" and c.disarmed.color[1] == 200 and c.disarmed.bright == 0.15, "bad look: default look")
ok(c.armed.effect == "breathe" and is(c.armed.color, 255, 0, 12) and c.armed.bright == 1, "colours and brightness clamped")
ok(c.ground == "look" and c.air == "rpm" and c.stLeft == "pack" and c.sag == "red", "choices: unknown = default, valid kept")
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
  ground = "hanukkah", air = "status", stLeft = "heat", sag = "red", six = "radio", idle = false, seasons = "xmas",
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
  L2.config(base({ air = "rpm", buttons = "all" }))
  L2.step(0, with(DIS, { thr = 1024 }))
  ok(is(o2.led[LEFT], 100, 100, 100), "f1 rpm: nothing while disarmed")
  L2.step(100, with(DIS, { armed = true, thr = -1024 })); L2.step(2200, with(DIS, { armed = true, thr = -1024 }))
  ok(is(o2.led[LEFT], 0, 0, 0) and is(o2.led[BTN], 0, 0, 0), "f1 rpm idle: rings and buttons dark")
  L2.step(2300, with(DIS, { armed = true, thr = 0 }))
  local lit, g, am, rd = 0, 0, 0, 0
  for i = 0, 19 do local c = o2.led[i]; if c[1] + c[2] + c[3] > 0 then lit = lit + 1 end
    if is(c, 0, 220, 60) then g = g + 1 elseif is(c, 255, 140, 0) then am = am + 1 elseif is(c, 255, 0, 0) then rd = rd + 1 end end
  ok(lit > 4 and lit < 16 and g > 0 and am > 0 and rd == 0, "f1 rpm half: rings half full, green and amber, no red yet")
  ok(is(o2.led[BTN], 0, 220, 60) and is(o2.led[BTN + 2], 255, 140, 0) and is(o2.led[BTN + 5], 0, 0, 0), "f1 rpm half: green, amber lit, red not yet")
  L2.step(2400, with(DIS, { armed = true, thr = 700 }))
  ok(is(o2.led[BTN + 4], 255, 0, 0) and is(o2.led[BTN + 5], 0, 0, 0), "f1 rpm 84 %: the first red one on")
  L2.step(2800, with(DIS, { armed = true, thr = 1024 }))
  ok(is(o2.led[LEFT], 255, 0, 0) and is(o2.led[BTN], 255, 0, 0), "f1 rpm full: all red")
  L2.step(3000, with(DIS, { armed = true, thr = 1024 }))
  ok(is(o2.led[LEFT], 0, 0, 0) and is(o2.led[BTN + 5], 0, 0, 0), "f1 rpm full: flashes (2.5 / s)")
end

-- F1 RPM with a Stick look: F1 RPM as ever, a white LED where each stick points.
-- Stick with a background: the ring in the background colour, the look's colour where the stick points
do
  local o4 = fake(); local L4 = newLights(o4)
  L4.config(base({ air = "rpm", buttons = "all",
    armed = { effect = "stick", color = { 255, 0, 0 }, color2 = { 0, 0, 255 }, bright = 1 } }))
  L4.step(0, DIS)
  L4.step(100, with(DIS, { armed = true, thr = 1024, rud = 0 })); L4.step(2400, with(DIS, { armed = true, thr = 1024, rud = 0 }))      -- left stick up, full throttle
  local top, bot = o4.led[LEFT], o4.led[LEFT]
  for i = 10, 19 do local c = o4.led[i]; if c[1] > top[1] then top = c end; if c[3] > bot[3] then bot = c end end
  local white, blue = 0, 0
  for i = 10, 19 do if is(o4.led[i], 200, 200, 200) then white = white + 1 elseif is(o4.led[i], 0, 80, 255) then blue = blue + 1 end end
  ok(white == 1 and blue == 0, "F1 RPM with Stick: one white LED at the stick")
  local red = 0; for i = 10, 19 do if is(o4.led[i], 255, 0, 0) then red = red + 1 end end
  ok(red == 9, "F1 RPM with Stick: full throttle flashes red around it")
  ok(is(o4.led[BTN], 255, 0, 0), "F1 RPM with Stick: the six flash red at full throttle")
  L4.config(base({ armed = { effect = "stick", color = { 255, 0, 0 }, color2 = { 0, 0, 255 }, bright = 1 } }))
  L4.step(2600, with(DIS, { armed = true, thr = 1024, rud = 0 }))
  top, bot = o4.led[LEFT], o4.led[LEFT]
  for i = 10, 19 do local c = o4.led[i]; if c[1] > top[1] then top = c end; if c[3] > bot[3] then bot = c end end
  ok(top[1] > 200 and top[3] < 60, "stick with background: red where the stick points")
  ok(bot[3] > 100 and bot[1] == 0, "stick with background: blue away from it")
end

-- 0.13 settings move into the two choices
do
  local L3 = newLights(fake())
  local c = L3.parse("v=1\nov.rpm=1\nov.heat=1\n")
  ok(c.air == "rpm" and c.ground == "look", "old F1 RPM: In flight F1 RPM")
  c = L3.parse("v=1\nov.gauge=1\nov.heat=0\n")
  ok(c.air == "status" and c.ground == "status", "old Pack / LQ: Flight status both")
  c = L3.parse("v=1\nov.heat=1\nd.effect=police\n")
  ok(c.air == "heat" and c.ground == "police" and c.disarmed.effect == "solid", "old heat and police look: the choices")
  c = L3.parse("v=1\nov.heat=0\nov.gps=1\n")
  ok(c.air == "look" and c.ground == "status", "old GPS: Flight status on the ground")
  ok(L3.config({}).air == "heat" and L3.config({}).ground == "look", "defaults: heat in flight, your look on the ground")
end

-- Defaults (Automatic, six Follow): an ordinary look keeps the six off (the owner's choice); Flight status with no
-- pack reading shows the radio's battery on the six, as the Battery setting does, instead of going dark
do
  local o2 = fake(); local L2 = newLights(o2)
  L2.config(base({ buttons = "auto" }))
  L2.step(0, with(DIS, { tx = 0.5 }))
  ok(o2.led[BTN] == "rel" and o2.led[BTN + 5] == "rel", "ordinary look, six Follow: the six stay off")
  L2.config(base({ buttons = "auto", ground = "status" }))
  L2.step(1000, with(DIS, { tx = 0.5 }))
  ok(is(six(o2)[1], 0, 220, 60) and is(six(o2)[3], 0, 220, 60) and is(six(o2)[6], 0, 0, 0),
    "Flight status, no pack reading: the six show the radio's battery (" .. tostring(o2.led[BTN]) .. ")")
  L2.step(2000, with(DIS, { pack = 1, tx = 0.2 }))
  ok(is(six(o2)[6], 0, 220, 60), "Flight status with a pack: the pack, not the radio")
end

-- Police at the radio's real call rate (about 50 ms, jittered): a quad flash shows 4 distinct pulses, none merged or lost
for _, idle in ipairs({ true, false }) do                 -- (the quad flash comes after a minute: idle, or not)
  local o2 = fake(); local L2 = newLights(o2)
  L2.config(base({ ground = "police", idle = idle }))
  L2.step(0, DIS)
  local g; for _, x in ipairs(L2.policeProg()) do if x.r == 2 then g = x; break end end
  ok(g, "the Police program has a quad flash")
  local t, seed, runs, lit, dark = g.at + 70 - 300, 3, 0, false, 0
  while g and t < g.at + 70 + 1500 do
    seed = (seed * 75 + 74) % 65537
    t = t + 40 + seed % 26                             -- 40-65 ms between calls
    L2.step(t, DIS)
    local c = o2.led[LEFT]
    local on = type(c) == "table" and (c[1] + c[2] + c[3]) > 0
    if t >= g.at + 70 then
      if on and not lit then runs = runs + 1; dark = 0 end
      if not on then dark = dark + 1 end
      if runs > 0 and dark >= 4 then break end         -- the other side's turn: this burst is over
    end
    lit = on
  end
  ok(runs == 4, "Police quad flash sampled every ~50 ms, idle " .. tostring(idle) .. ": 4 pulses (" .. runs .. ")")
end

-- Six buttons: always the pack, whatever the rings show; no pack reading = the six follow the rings
do
  local o2 = fake(); local L2 = newLights(o2)
  L2.config(base({ six = "pack", buttons = "auto" }))
  L2.step(0, with(DIS, { pack = 0.5 }))
  local S2 = six(o2)
  ok(is(o2.led[LEFT], 100, 100, 100) and is(S2[1], 0, 220, 60) and is(S2[3], 0, 220, 60) and is(S2[6], 0, 0, 0),
    "six = pack: the rings keep the look, the six show half a pack")
  L2.config(base({ six = "pack", air = "rpm", buttons = "auto" }))
  L2.step(1000, with(DIS, { armed = true, thr = 1024, pack = 0.9 })); L2.step(3200, with(DIS, { armed = true, thr = 0, pack = 0.9 }))
  local low = 0; for k = 0, 9 do if is(o2.led[LEFT + k], 0, 220, 60) then low = low + 1 end end
  ok(is(six(o2)[1], 0, 220, 60) and is(six(o2)[5], 0, 220, 60) and low >= 3 and low <= 6, "six = pack with F1 RPM: rings RPM, six the pack")
  L2.config(base({ six = "pack", buttons = "auto" }))
  L2.step(5000, DIS)
  ok(is(six(o2)[1], 100, 100, 100), "six = pack, no pack reading: the six follow the look")
  L2.step(5600, with(DIS, { link = false, tx = 0.5 }))
  ok(is(six(o2)[3], 0, 220, 60) and is(six(o2)[6], 0, 0, 0), "six = pack, no quad: the radio's battery")
  L2.config(base({ six = "radio", buttons = "auto" }))
  L2.step(5800, with(DIS, { pack = 1, tx = 0.2 }))
  ok(is(six(o2)[1], 255, 140, 0) and is(six(o2)[3], 0, 0, 0), "six = radio: the radio's battery, amber under 30 %")
  L2.config(base({ six = "pack", buttons = "auto" }))
  L2.step(6000, with(DIS, { pack = 0.5, inUse = { true } }))
  ok(o2.led[BTN] == "rel" and is(six(o2)[2], 0, 220, 60), "six = pack: a button set as a switch keeps the radio's colours")
end
-- Idle: a minute untouched on the ground, everything breathes dimmed; a stick, arming or PREARM wakes it at once
do
  local o2 = fake(); local L2 = newLights(o2)
  L2.config(base({ buttons = "auto", switches = { { sw = "SA", look = { color = { 100, 100, 100 }, bright = 1 } } } }))
  L2.step(0, DIS); L2.step(59000, DIS)
  ok(is(o2.led[LEFT], 100, 100, 100), "idle: not before a minute")
  L2.step(63000, DIS)
  local v = o2.led[LEFT][1]
  ok(v >= 14 and v <= 51 and o2.led[BTN] == "rel", "idle: rings breathe dimmed (" .. v .. ")")
  local seen = {}
  for t = 63100, 69000, 100 do L2.step(t, DIS); seen[o2.led[LEFT][1]] = true end
  local n = 0; for _ in pairs(seen) do n = n + 1 end
  ok(n > 5, "idle: the breath moves")
  L2.step(69100, with(DIS, { ail = 600 }))
  ok(is(o2.led[LEFT], 100, 100, 100), "idle: a stick wakes it at once")
  L2.step(69200, DIS); L2.step(130000, DIS); L2.step(133000, DIS)
  ok(o2.led[LEFT][1] < 60, "idle again after another minute")
  L2.step(133100, with(DIS, { armed = true }))
  ok(is(o2.led[LEFT], 0, 220, 60), "idle: arming shows the green at once, full")
  L2.step(135300, with(DIS, { armed = true })); L2.step(200000, with(DIS, { armed = true }))
  ok(is(o2.led[LEFT], 0, 100, 0), "never idle while armed")
  L2.step(200100, DIS); L2.step(263000, DIS)
  L2.step(263100, with(DIS, { prearm = true }))
  ok(o2.led[LEFT][1] > 0 and o2.led[LEFT][2] > 0 and o2.led[LEFT][3] == 0, "idle: PREARM wakes it (amber)")
  L2.step(264000, with(DIS, { switches = { SA = true } })); L2.step(330000, with(DIS, { switches = { SA = true } }))
  L2.step(330100, DIS)
  ok(is(o2.led[LEFT], 100, 100, 100), "idle: a switch wakes it")
  L2.config(base({ idle = false })); L2.step(400000, DIS); L2.step(470000, DIS)
  ok(is(o2.led[LEFT], 100, 100, 100), "idle off: stays as set")
end
-- Seasons: dates (Hanukkah moves each year, into January too), the show on the ground only, switches above it
do
  local L2 = newLights(fake())
  local S = L2.seasonOf
  ok(S(2026, 12, 4) == "hanukkah" and S(2026, 12, 12) == "hanukkah" and S(2026, 12, 13) == nil and S(2026, 12, 3) == nil, "seasons: Hanukkah 2026")
  ok(S(2026, 12, 22) == "xmas" and S(2040, 12, 25) == "xmas" and S(2026, 12, 27) == nil, "seasons: Christmas")
  ok(S(2027, 12, 24) == "hanukkah" and S(2028, 1, 1) == "hanukkah" and S(2028, 1, 2) == nil, "seasons: Hanukkah into January wins over Christmas")
  ok(S(2026, 10, 31) == "halloween" and S(2026, 10, 24) == nil and S(2026, 6, 1) == nil and S(nil, 1, 1) == nil, "seasons: Halloween, other days none")
  local o2 = fake(); L2 = newLights(o2)
  L2.config(base({ buttons = "auto", switches = { { sw = "SA", look = { color = { 0, 0, 200 }, bright = 1 } } } }))
  L2.season("halloween")
  L2.step(0, DIS)
  ok(not is(o2.led[LEFT], 100, 100, 100), "season: its show on the ground")
  L2.step(100, with(DIS, { switches = { SA = true } }))
  ok(is(o2.led[LEFT], 0, 0, 200), "season: a switch look stays above it")
  L2.step(200, with(DIS, { armed = true })); L2.step(2300, with(DIS, { armed = true }))
  ok(is(o2.led[LEFT], 0, 100, 0), "season: never in flight")
  L2.season(nil); L2.step(2400, DIS)
  ok(is(o2.led[LEFT], 100, 100, 100), "season off: the look again")
  L2.season("nope"); L2.step(2500, DIS)
  ok(is(o2.led[LEFT], 100, 100, 100), "unknown season: ignored")
end
-- Try: an In flight choice plays on the ground while TXled asks, and stops when it is cleared
do
  local o2 = fake(); local L2 = newLights(o2)
  L2.config(base({ air = "heat", buttons = "auto" }))
  L2.try("heat"); L2.step(0, with(DIS, { thr = 1024 }))
  ok(o2.led[LEFT][1] == 255 and is(o2.led[RIGHT], 0, 100, 0), "try heat on the ground: the left ring fills with the throttle")
  L2.try(nil); L2.step(100, with(DIS, { thr = 1024 }))
  ok(is(o2.led[LEFT], 100, 100, 100), "try cleared: the ground choice again")
  L2.try("laser"); ok(L2.tr == nil, "try: unknown choice ignored")
  local c2 = L2.config({ seasons = true }); ok(c2.seasons == "off", "seasons: an old on/off value is off")
  ok(L2.config({ seasons = "xmas" }).seasons == "xmas" and L2.config({}).seasons == "off", "seasons: one show, off by default")
end
-- The greeting: the rings and the six fill round in yellow, then fade out
do
  local o2 = fake(); local L2 = newLights(o2)
  L2.config(base({ buttons = "auto" }))
  L2.hello(243, 191, 45, true)
  L2.step(0, DIS); L2.step(400, DIS)
  local n = 0; for k = 0, 9 do if o2.led[LEFT + k][3] < 40 and o2.led[LEFT + k][1] > 120 then n = n + 1 end end
  ok(n >= 3 and n <= 7 and o2.led[BTN][1] > 120 and o2.led[BTN + 5][1] == 0, "greeting: half way round at 0.4 s")
  L2.step(900, DIS)
  n = 0; for k = 0, 9 do if o2.led[LEFT + k][1] > 120 then n = n + 1 end end
  ok(n == 10, "greeting: full at 0.9 s")
  L2.step(1600, DIS)
  ok(is(o2.led[LEFT], 100, 100, 100), "greeting: gone at 1.6 s, the look again")
end
-- Stick look: every call steps (no rate gate), the greeting gives way at the first stick move, a slow move wakes idle
do
  local o2 = fake(); local L2 = newLights(o2)
  L2.config(base({ buttons = "auto", disarmed = { effect = "stick", color = { 0, 0, 255 }, bright = 1 } }))
  L2.hello(255, 255, 255, true)
  L2.step(0, with(DIS, { thr = 0, rud = 0 }))
  ok(L2.he ~= nil and L2.step(10, with(DIS, { thr = 1024, rud = 0 })) and L2.he == nil, "stick look: steps 10 ms apart, a stick move ends the greeting")
  local top = o2.led[LEFT + 2]
  ok(L2.step(20, with(DIS, { thr = -1024, rud = 0 })) and o2.led[LEFT + 2] ~= top, "stick look: the ring follows at once")
  local thr = -1024
  for t = 100, 66000, 100 do thr = thr + (t % 1000 == 0 and 30 or 0); L2.step(t, with(DIS, { thr = math.min(thr, 1024) })) end
  ok(not L2.fI, "idle: a slow stick move (30 a second) keeps it awake")
end
print(fails == 0 and "all lights tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
