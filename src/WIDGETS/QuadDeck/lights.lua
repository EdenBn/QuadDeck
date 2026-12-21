--[[
  QuadDeck · Lights engine: gimbal rings + SW1–SW6 buttons. Pure logic, tested on the PC; no screen code.
    local Lt = newLights(out, layout)
  out.set(i, r, g, b) colours one LED; out.set(i) with no colour turns a free button off, and hands a button set as
  a switch back to the radio (the model's ON / OFF colours);
  out.apply() shows the frame. On the radio: setRGBLedColor(i, r, g, b) + applyRGBLedColors(); a button whose
  switch is not "NONE" needs setCFSLedColor(name, r, g, b) / setCFSLedColor(name) – that mapping lives in `out`.
  layout = { left = {ids}, right = {ids}, buttons = {6 ids}, leftAt = {startDeg, dir}, rightAt = {...} }
  (angles as EdgeTX getRGBLedInfo(): 0° = right, 90° = up, dir -1 = clockwise). Default: TX15.
    Lt.config(cfg) -> clean cfg   cfg = { on, sim, maxBright, disarmed = look, armed = look,
                                          switches = { { sw = "SA", look = look }, ... }, ground = choice, air = choice,
                                          stLeft = pack|heat, sag = pack|red, six = follow|pack|radio, idle,
                                          seasons = off|all|<show> }
    six = pack: the six show the quad's pack (the radio's battery, s.tx, with no quad), radio: always the radio's,
    whatever owns the rings; follow: the six follow Police and the shows (and Flight status: the pack, else the radio's
    battery; F1 RPM); an ordinary look (solid, stick, breathe, gradient, rainbow, off) keeps the free ones off (the
    model's RGB LED function is paused while TXled is on). Lt.try(choice | nil): an In flight choice plays on the ground (TXled, a few seconds). idle: a minute untouched on the ground, everything dims and
    breathes slowly; a stick, a switch or arming wakes it at once. Lt.seasonOf(y, m, d) -> a show for that date or nil;
    Lt.season(name | nil) plays it on the ground in place of the choice (switch looks and previews stay above it).
    One owner for the rings per state: ground = look|status|police|rainbow|<show>, air = the same + heat|rpm
    (status = Flight status: the pack on the left ring and the six, the link on the right, GPS lock first on the ground).
    look = { effect = solid|stick|breathe|gradient|rainbow|police|off, color = {r,g,b}, color2, bright = 0..1 }
    cfg.buttons = auto | radio | all (SW1-SW6: a button set as a switch keeps the model's ON / OFF colours and the
      free ones follow the rings / never touched / all six driven, the one that is on bright, the rest dim)
    cfg.fb = feedback lights (hello, page sweep, write progress and result); failsafe is not part of it
    Lt.step(nowMs, s) -> true when it ran (≤ 15 Hz; a Stick look and F1 RPM every call). s = { armed, prearm, link, failsafe, thr, ail, ele, rud, btn = {6 bools}
      (-1024..1024), pack (0..1), lq (0..100), margin (dB), sats, switches = { SA = true }, sim, inUse = {6 bools: set as a switch} }
    Lt.loading(f 0..1 | nil = busy | false = done), Lt.flash(ok): buttons and rings. Lt.hello(r, g, b, fill): a sweep around both rings
      + a button fade (fill: the greeting, both rings and the six fill once and fade). Lt.nav(page, dir): page = a sweep left ring > SW1-SW6 > right ring (dir -1 = back), else a
      button blink. All disarmed only.
    Lt.find(level 0..1 | nil): Geiger pulse on both rings. Lt.preview(look | nil): show a look being edited (disarmed).
    Lt.serialize(cfg) -> "v=1\n..."; Lt.parse(text) -> clean cfg | nil. Lt.themes: holiday looks, shown on a tap (Lt.preview), never saved or flown.
  Layers, top first: failsafe > feedback (disarmed) > Find > arm state (PREARM, the 2 s green) > preview > switch look
  (newest first) > the state's choice. Nothing flashes faster than 3 / s, except police.
]]
local floor, min, max, cos, sin, sqrt, pi = math.floor, math.min, math.max, math.cos, math.sin, math.sqrt, math.pi
local EFFECTS = { solid = 1, stick = 1, breathe = 1, gradient = 1, rainbow = 1, police = 1, off = 1 }
local SHOWN = { look = 1, status = 1, police = 1, rainbow = 1, xmas = 1, hanukkah = 1, birthday = 1, halloween = 1 }
local GROUND, AIR = SHOWN, { heat = 1, rpm = 1 }
for k in pairs(SHOWN) do AIR[k] = 1 end
local BTN = { auto = 1, radio = 1, all = 1 }
local OLD_BTN = { look = "auto", ind = "auto", pos = "all" }    -- 0.11 names
local WHITE, GREEN, AMBER, RED = { 200, 200, 200 }, { 0, 220, 60 }, { 255, 140, 0 }, { 255, 0, 0 }
local BLUE, YELLOW = { 0, 80, 255 }, { 255, 200, 0 }                -- Find: blue = colder (colour language 21.13)
local DEF = { disarmed = { effect = "solid", color = WHITE, color2 = { 0, 0, 0 }, bright = 0.15 },
              armed = { effect = "solid", color = GREEN, color2 = { 0, 0, 0 }, bright = 0.3 } }
-- TX15 (EdgeTX hw_defs tx15.json): Lua ids 0-9 right ring, 10-19 left ring, 20-25 SW1-SW6.
local TX15 = { right = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 }, left = { 10, 11, 12, 13, 14, 15, 16, 17, 18, 19 },
               buttons = { 20, 21, 22, 23, 24, 25 }, rightAt = { 190, -1 }, leftAt = { 10, -1 } }

local THEME_OF = { hanukkah = 1, xmas = 1, halloween = 1 }   -- the shows Seasons can play
local function lk(effect, c1, c2, bright, show) return { effect = effect, color = c1, color2 = c2, bright = bright, show = show } end
-- Armed looks stay calm: no police / rainbow.
local THEMES = {
  { name = "xmas", label = "Christmas", disarmed = lk("gradient", { 255, 0, 0 }, { 0, 200, 0 }, 0.4, "xmas"),
    armed = lk("gradient", { 255, 0, 0 }, { 0, 200, 0 }, 0.3) },
  { name = "hanukkah", label = "Hanukkah", disarmed = lk("gradient", { 0, 60, 255 }, { 220, 220, 255 }, 0.4, "hanukkah"),
    armed = lk("solid", { 0, 60, 255 }, { 0, 0, 0 }, 0.3) },
  { name = "birthday", label = "Birthday", disarmed = lk("rainbow", WHITE, WHITE, 0.4, "birthday"),
    armed = lk("breathe", { 255, 0, 160 }, { 0, 0, 0 }, 0.3) },
  { name = "halloween", label = "Halloween", disarmed = lk("gradient", { 255, 90, 0 }, { 120, 0, 200 }, 0.4, "halloween"),
    armed = lk("solid", { 255, 90, 0 }, { 0, 0, 0 }, 0.3) },
}

-- Seasons: a show plays on the ground on its days. Hanukkah moves with the Hebrew calendar: its first day each year.
local HANUKKAH = { [2026] = 338, [2027] = 358, [2028] = 347, [2029] = 335, [2030] = 354, [2031] = 343, [2032] = 332,
                   [2033] = 350, [2034] = 340, [2035] = 359 }   -- day of the year of the first candle (2026: Dec 4)
local function yday(y, m, d)
  local c = { 0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334 }
  return c[m] + d + ((m > 2 and y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)) and 1 or 0)
end
local function seasonOf(y, m, d)
  if type(y) ~= "number" or type(m) ~= "number" or type(d) ~= "number" or m < 1 or m > 12 then return end
  local n = yday(y, m, d)
  local function hk(yy, from) local h = HANUKKAH[yy]; return h and from >= h and from <= h + 8 end   -- the first candle to the eighth day
  if hk(y, n) or (m == 1 and hk(y - 1, n + yday(y - 1, 12, 31))) then return "hanukkah" end   -- (it can run into January)
  if m == 12 and d >= 20 and d <= 26 then return "xmas" end
  if m == 10 and d >= 25 then return "halloween" end
end

local function num(v, lo, hi, d)
  if type(v) ~= "number" or v ~= v then return d end
  return min(hi, max(lo, v))
end
local function colour(c, d)
  if type(c) ~= "table" then return d end
  local o = {}
  for i = 1, 3 do
    if type(c[i]) ~= "number" then return d end
    o[i] = floor(num(c[i], 0, 255, 0) + 0.5)
  end
  return o
end
local function cleanLook(l, d, state)                -- state looks: police and rainbow are choices of their own
  if type(l) ~= "table" then l = {} end
  local e = EFFECTS[l.effect] and not (state and (l.effect == "police" or l.effect == "rainbow")) and l.effect
  return { effect = e or d.effect, color = colour(l.color, d.color),
           color2 = colour(l.color2, d.color2), bright = floor(num(l.bright, 0, 1, d.bright) * 100 + 0.5) / 100 }
end
-- Bad or missing values fall back to safe defaults; unknown fields are dropped.
local function clean(cfg)
  if type(cfg) ~= "table" then cfg = {} end
  local c = { on = cfg.on == true, sim = cfg.sim == true, maxBright = floor(num(cfg.maxBright, 0.05, 1, 0.5) * 100 + 0.5) / 100,
              disarmed = cleanLook(cfg.disarmed, DEF.disarmed, true),
              armed = cleanLook(cfg.armed, DEF.armed, true), switches = {},
              buttons = BTN[cfg.buttons] and cfg.buttons or OLD_BTN[cfg.buttons] or "auto", fb = cfg.fb ~= false,
              stLeft = cfg.stLeft == "heat" and "heat" or "pack", sag = cfg.sag == "red" and "red" or "pack",
              six = (cfg.six == "pack" or cfg.six == "radio") and cfg.six or "follow", idle = cfg.idle ~= false,
              seasons = (cfg.seasons == "all" or THEME_OF[cfg.seasons]) and cfg.seasons or "off" }
  -- 0.13 settings (overlays, police / rainbow looks) become the two choices; heat was on by default
  local ov = type(cfg.overlays) == "table" and cfg.overlays or {}
  local function eff(l) local e = type(l) == "table" and l.effect; return (e == "police" or e == "rainbow") and e end
  c.ground = GROUND[cfg.ground] and cfg.ground or (ov.gauge or ov.gps) and "status" or eff(cfg.disarmed) or "look"
  c.air = AIR[cfg.air] and cfg.air or ov.rpm and "rpm" or ov.gauge and "status" or eff(cfg.armed) == "rainbow" and "rainbow"
    or ov.heat ~= false and "heat" or "look"
  for _, e in ipairs(type(cfg.switches) == "table" and cfg.switches or {}) do
    if type(e) == "table" and type(e.sw) == "string" and string.find(e.sw, "^%w+$") and #c.switches < 8 then
      c.switches[#c.switches + 1] = { sw = e.sw, look = cleanLook(e.look, DEF.disarmed) }
    end
  end
  return c
end

local function hue(h)   -- full-saturation hue 0..1 -> r, g, b 0..1
  local i, f = floor(h * 6) % 6, h * 6 % 1
  if i == 0 then return 1, f, 0 elseif i == 1 then return 1 - f, 1, 0 elseif i == 2 then return 0, 1, f
  elseif i == 3 then return 0, 1 - f, 1 elseif i == 4 then return f, 0, 1 end
  return 1, 0, 1 - f
end
local function mix(a, b, f) return a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f end
local function ring(ids, at, left)
  local R = { ids = ids, n = #ids, left = left, x = {}, y = {}, X = {} }
  at = type(at) == "table" and at or { 90, -1 }
  for k = 1, R.n do
    local a = (at[1] + at[2] * (k - 1) * 360 / R.n) * pi / 180
    R.x[k], R.y[k] = cos(a), sin(a)
    R.X[k] = (left and 0 or 0.75) + (R.x[k] + 1) / 8     -- across the radio, for the page sweep
  end
  return R
end
-- Left stick = rudder / throttle, right = aileron / elevator (mode 2). Returns x, y (-1..1), deflection.
local function stick(s, R)
  if R.cs ~= s then                            -- once a step per ring, not per LED (CPU)
    local x = (R.left and s.rud or s.ail or 0) / 1024
    local y = (R.left and s.thr or s.ele or 0) / 1024
    R.cs, R.cx, R.cy, R.cm = s, x, y, min(1, sqrt(x * x + y * y))
  end
  return R.cx, R.cy, R.cm
end

-- Find and arm state, above the rings' owner: full-brightness r, g, b, or nil to show the layer below.
local function find(t, R, k, calm, Lt)
  local lv = Lt.lv
  local p = max(calm and 500 or 350, 1500 - 1150 * lv)   -- faster ticks when warmer, never over 3 / s
  if t % p >= 150 then return 0, 0, 0 end              -- 150 ms: seen at the 66 ms step rate, jitter or not
  return mix(BLUE, YELLOW, lv)
end
local function arm(t, s, Lt)
  if s.armed then
    if Lt.armedAt and t - Lt.armedAt < 2000 then return GREEN[1], GREEN[2], GREEN[3] end
  elseif s.prearm then
    local w = 0.2 + 0.8 * (0.5 - 0.5 * cos(2 * pi * t / 2000))
    return AMBER[1] * w, AMBER[2] * w, AMBER[3] * w
  end
end
local function thr01(s) return min(1, max(0, ((s.thr or -1024) + 1024) / 2048)) end
-- Throttle heat: the left ring fills with the throttle, red at the bottom to white-hot at the top, dark above
local function heat(s, R, k)
  local h = (R.y[k] + 1) / 2
  if h >= thr01(s) then return 0, 0, 0 end
  return 255, 40 + 200 * h, h > 0.7 and (h - 0.7) * 600 or 0
end

-- F1 RPM: shift lights, as on an F1 steering wheel: the throttle fills both rings from the bottom, green (cruise,
-- to 40 %), amber (punch, to 75 %), red at the top; the six light one by one in the same colours; over 95 %
-- everything flashes red, 2.5 a second ("shift now"). With a Stick look a white LED shows where each stick points.
local function f1(x) return x < 0.4 and GREEN or x < 0.75 and AMBER or RED end   -- cruise / punch / near the top
local function rpm(t, s, R, k, Lt)
  if Lt.stickLook then
    local x, y, m = stick(s, R)
    if m > 0.15 and (x * R.x[k] + y * R.y[k]) / m > 0.94 then return WHITE[1], WHITE[2], WHITE[3] end
  end
  local v = thr01(s)
  if v > 0.95 then if t % 400 < 200 then return RED[1], RED[2], RED[3] end return 0, 0, 0 end
  local h = (R.y[k] + 1) / 2
  if h >= v then return 0, 0, 0 end
  local c = f1(h)
  return c[1], c[2], c[3]
end

-- Flight status. The pack: six green when full, going out as it drains (the top one dims first), amber at 30 %,
-- red at 15 %. Under load the voltage sags: the part it takes off blinks, 2 a second, in the pack's colour (red when
-- the sag takes it under 15 %, or always red if chosen). x = the LED's place from the bottom (0..1), w = its share.
local function packC(v) return v <= 0.15 and RED or v <= 0.3 and AMBER or GREEN end
local function pack(P, t, x, w)
  if x + w <= P.load then return P.c, 1 end
  if x < P.rest then
    if P.sag then return P.sc, t % 500 < 250 and 1 or 0 end
    local f = w > 0 and (P.rest - x) / w or 1
    return P.c, f < 1 and 0.25 + 0.75 * f or 1
  end
  return P.c, 0
end
-- a level bar (the link, GPS satellites) on a ring: lit up to v in colour c
local function bar(B, R, k)
  if (R.y[k] + 1) / 2 >= B.v then return 0, 0, 0 end
  return B.c[1], B.c[2], B.c[3]
end

-- Police: a light-bar show. A program of 30 segments, 1.5-4 s each, made once from a fixed seed (the same show on
-- every radio, a lookup a step). Each segment picks a ring pattern and a pattern for the six apart, never
-- the one before; now and then the right ring runs a pattern of its own, red and blue swap sides, and two or three
-- of the six (never all) give a white burst. Every sixth segment is a steady "cruise" burn. Police may flash fast
-- (the owner's choice); everything else keeps the 3-a-second limit. Every pulse and gap is 70 ms or more: the
-- radio calls about every 50 ms, so each one is seen, none merge.
-- A pattern gets (u ms into the segment, k, n, a = 0 left / 1 right, h = this LED's half) and returns a colour:
-- 0 dark, 1 this side's, 2 the other side's, 3 white, 4 red, 5 blue (red and blue swap with the segment), a weight.
local function quick(v, n, on, gap) return v < n * (on + gap) and v % (on + gap) < on end   -- n pulses from v = 0
local seed = 7
local function rand(n) seed = (seed * 75 + 74) % 65537; return seed % n end   -- small numbers: exact on any Lua
local function strobe(u, k, a)                       -- every LED on its own: fixed noise from its number and time
  local x = k * 13 + a * 57 + floor(u / 70)
  local r = x * (x * 31 + 17) % 97
  return r < 37 and 1 or r < 45 and 3 or r < 56 and 2 or 0
end
local function cruise(u) if quick(u % 1400, 2, 80, 70) then return 1 end return 1, 0.3 end
local tU, tP, tC, tS = -1, 0, 1, 0
local function turn2(u, per)                          -- a turning angle, worked out once a step (CPU)
  if u ~= tU or per ~= tP then tU, tP = u, per; local a = 2 * pi * u / per; tC, tS = cos(a), sin(a) end
  return tC, tS
end
local RING = {
  function(u, k, n, a) return (u % 500 < 250) == (a == 0) and 1 or 0 end,                        -- wig-wag
  function(u, k, n, a) local v = u % 1120; return (v < 560) == (a == 0) and quick(v % 560, 4, 70, 70) and 1 or 0 end,   -- quad flash
  function(u, k, n, a) local v = u % 760; return (v < 380) == (a == 0) and quick(v % 380, 2, 80, 70) and 1 or 0 end,   -- double flash
  function(u, k, n, a) local v = u % 900; return (v < 450) == (a == 0) and quick(v % 450, 3, 75, 70) and 1 or 0 end,   -- triple flash
  function(u, k, n, a, h) if u % 240 >= 170 then return 0 end return h == (u % 480 < 240) and 1 or 2 end,  -- halves trade colours
  function(u, k, n, a)                               -- rotator: a red and a blue beam opposite, the rings turning apart
    local d = (a == 0 and k - 1 - u * n / 700 or u * n / 700 - k + 1) % n
    if d < 3 then return 1, 1 - d / 3 end
    d = d - n / 2
    if d >= 0 and d < 3 then return 2, 1 - d / 3 end
    return 0
  end,
  function(u) local v = u % 600; if v % 300 < 70 then return 0 end return v < 300 and 1 or 2 end,      -- cross: the rings swap colours
  function(u, k, n, a, h)                            -- split quad: one half quad-flashes its colour, then the other
    local v = u % 1120
    if h ~= (v < 560) or not quick(v % 560, 4, 70, 70) then return 0 end
    return h and 1 or 2
  end,
  function(u, k, n, a)                               -- takedown: white strobe, then the colour, the rings in turn
    local v = (u + a * 600) % 1200
    if v < 600 then return quick(v, 4, 70, 70) and 3 or 0 end
    return quick(v - 600, 2, 90, 80) and 1 or 0
  end,
  function(u, k, n, a) return strobe(u, k, a) end,   -- strobe: every LED on its own
  function(u, k) local v = u % 320; if v % 160 >= 90 then return 0 end return (k % 2 == 0) == (v < 160) and 1 or 2 end,  -- alternate
  function(u, k, n, a, h, x, y)                      -- beam: one light with a fading tail, the rings turning apart
    local c, s = turn2(u, 1000)
    local d = x * c + y * (a == 0 and s or -s)
    if d > 0 then return 1, d ^ 4 end
    return 0
  end,
  function(u, k, n, a, h, x, y)                      -- turning split: red and blue halves going round, never dark
    local c, s = turn2(u, 2000)
    return x * c + y * (a == 0 and s or -s) > 0 and 1 or 2
  end,
  cruise,
}
local SIX = {
  function(u, k)                                     -- light bar: outer pairs wig-wag, the centre pair strobes white
    if k == 3 or k == 4 then return quick((u + (k - 3) * 500) % 1000, 2, 75, 70) and 3 or 0 end
    return (u % 500 < 250) == (k <= 2) and 1 or 0
  end,
  function(u, k)                                     -- alternate: odd ones, then even ones
    local v = u % 360
    if v % 180 >= 110 or (k % 2 == 1) ~= (v < 180) then return 0 end
    return k % 2 == 1 and 4 or 5
  end,
  function(u, k)                                     -- scanner: red across, blue back
    local v = u % 900
    local d = math.abs(k - 1 - (v < 450 and v or 900 - v) / 90)
    if d >= 1.5 then return 0 end
    return v < 450 and 4 or 5, 1 - d / 1.5
  end,
  function(u, k) local v = u % 1120; return (k <= 3) == (v < 560) and quick(v % 560, 4, 70, 70) and 1 or 0 end,   -- quad halves
  function(u, k)                                     -- inside out: centre, middle, outer pairs, red then blue
    local st = floor(u / 110) % 6
    if floor(math.abs(k - 3.5)) ~= st % 3 then return 0 end
    return st < 3 and 4 or 5
  end,
  function(u, k)                                     -- takedown: SW2 and SW5 white, the rest wig-wag
    if k == 2 or k == 5 then return quick(u % 660, 3, 70, 70) and 3 or 0 end
    return (u % 400 < 200) == (k <= 3) and 1 or 0
  end,
  function(u, k, n, a) return strobe(u, k + 20, a) end,
  function(u, k, n, a, x)                            -- a bar of light sliding left and right
    local _, s = turn2(u, 1000)
    local d = 1 - math.abs(x - s) * 1.5
    if d > 0 then return 1, d end
    return 0
  end,
  cruise,
}
local PROG, PLEN = {}, 0
local function program()                             -- made by the first Police step, alone in that call (CPU)
  local r, s = 0, 0
  for i = 1, 30 do
    local g = { at = PLEN }
    if i % 6 == 1 then g.r, g.six, g.d = #RING, #SIX, 1500 + 250 * rand(3)
    else
      repeat g.r = 1 + rand(#RING - 1) until g.r ~= r
      repeat g.six = 1 + rand(#SIX - 1) until g.six ~= s
      g.d = 1500 + 250 * rand(11)
      if rand(10) < 3 then g.r2 = g.r % (#RING - 1) + 1 end   -- the right ring on a pattern of its own
      g.swap = rand(4) == 0
      if rand(10) < 6 then                           -- a white burst on two or three of the six
        g.wm, g.wa = {}, 200 + 100 * rand(floor((g.d - 700) / 100))
        for _ = 1, 2 + rand(2) do g.wm[1 + rand(6)] = true end
      end
    end
    g.r2 = g.r2 or g.r
    r, s, PLEN = g.r, g.six, PLEN + g.d
    PROG[i] = g
  end
end
local pT, pI, pG, pU = -1, 1, nil, 0
local function police(t, R, k, b)
  if t ~= pT then                                    -- the segment, once a step
    pT = t
    if not PROG[1] then program() end
    local tt, g = t % PLEN, PROG[pI]
    if tt < g.at or tt >= g.at + g.d then
      pI = 1
      while tt >= PROG[pI].at + PROG[pI].d do pI = pI + 1 end
      g = PROG[pI]
    end
    pG, pU = g, tt - g.at
  end
  local g, u = pG, pU - 70
  if u < 0 then return 0, 0, 0 end                   -- a short dark beat between segments
  local c, w, a
  if R.left == nil then
    a = k <= R.n / 2 and 0 or 1
    c, w = SIX[g.six](u, k, R.n, a, R.x[k])
    if g.wm and g.wm[k] and u >= g.wa and u < g.wa + 420 and (u - g.wa) % 140 < 70 then c, w = 3, 1 end
  else
    a = R.left and 0 or 1
    local x, y = R.x[k], R.y[k]
    c, w = RING[a == 0 and g.r or g.r2](u, k, R.n, a, a == 0 and y > 0 or a == 1 and x < 0, x, y)
  end
  if c == 0 then return 0, 0, 0 end
  w = (w or 1) * b
  if c == 3 then return 255 * w, 255 * w, 255 * w end
  local blue = c == 5 or (c == 1 and a == 1) or (c == 2 and a == 0)
  if g.swap then blue = not blue end
  if blue then return 0, 60 * w, 255 * w end
  return 255 * w, 0, 0
end

-- Theme shows (CRAFT > TXled > Theme, disarmed, while that page is open; never saved or flown). Patterns from
-- holiday light controllers and LED strips: waves, chase, slow glow, twinkle, candle flicker, comet, confetti,
-- fire. Same 3-flashes-a-second limit; flicker never dips under half, so it reads as a glow, not a flash.
local function rnd(a, b) local v = sin(a * 12.9898 + b * 78.233) * 43758.5453; return v - floor(v) end
local function noise(k, t, per)                    -- smooth random 0..1 per LED
  local i, f = floor(t / per), (t % per) / per
  local a = rnd(k, i); return a + (rnd(k, i + 1) - a) * f
end
local sT, sC, sS = -1, 1, 0
local function turn(t, per)
  if t ~= sT then sT = t; local a = 2 * pi * t / per; sC, sS = cos(a), sin(a) end
  return sC, sS
end
local SHOW = {}
function SHOW.xmas(t, R, k, b)                     -- four controller modes, 4 s each
  local m, red = floor(t / 4000) % 4, k % 2 == 0
  if m == 0 then                                   -- in waves: red and green fade in turn
    local w = 0.5 + 0.5 * cos(2 * pi * t / 2000 + (red and 0 or pi))
    if red then return 255 * b * w, 0, 0 end
    return 0, 200 * b * w, 0
  elseif m == 1 then                               -- chasing: red, green, gap, three steps a second
    local c = (k + floor(t / 333)) % 3
    if c == 0 then return 255 * b, 0, 0 elseif c == 1 then return 0, 200 * b, 0 end
    return 0, 0, 0
  elseif m == 2 then                               -- slow glow: red to green to gold
    local f = 0.5 - 0.5 * cos(2 * pi * t / 4000)
    return (255 - 75 * f) * b, (200 * f + 30) * b, 20 * f * b
  end
  if rnd(k, floor(t / 333)) > 0.8 then return 255 * b, 220 * b, 160 * b end   -- twinkle on warm white
  return 40 * b, 30 * b, 15 * b
end
function SHOW.hanukkah(t, R, k, b)
  if R.left == nil then                            -- the six: candles lit one by one, then flickering
    local lit = min(6, floor(t % 8400 / 700))
    if k > lit then return 0, 0, 0 end
    local w = 0.65 + 0.35 * noise(k, t, 120)
    return 255 * b * w, 200 * b * w, 120 * b * w
  end
  local c, s = turn(t, 4000)                       -- rings: blue and white turning slowly
  local f = 0.5 + 0.5 * (R.x[k] * c + R.y[k] * (R.left and s or -s))
  return (220 * f) * b, (60 + 160 * f) * b, 255 * b
end
function SHOW.birthday(t, R, k, b)
  if R.left == nil then local r, g, bl = hue((k / 6 + t / 2000) % 1); return 255 * r * b, 255 * g * b, 255 * bl * b end
  if rnd(k, floor(t / 333)) > 0.9 then             -- confetti
    local r, g, bl = hue(rnd(k + 7, floor(t / 333))); return 255 * r * b, 255 * g * b, 255 * bl * b
  end
  local c, s = turn(t, 1500)                       -- a rainbow comet, the rings turning opposite ways
  local d = R.x[k] * c + R.y[k] * (R.left and s or -s)
  local w = d > 0 and d ^ 3 or 0
  local r, g, bl = hue((k / R.n + t / 3000) % 1)
  return 255 * r * b * w, 255 * g * b * w, 255 * bl * b * w
end
function SHOW.halloween(t, R, k, b)
  if R.left == nil then                            -- the six: purple and orange swapping slowly
    local f = 0.5 + 0.5 * cos(2 * pi * t / 3000 + (k % 2) * pi)
    return (120 + 135 * f) * b, 90 * f * b, 200 * (1 - f) * b
  end
  if t % 3000 < 150 then return 200 * b, 160 * b, 255 * b end   -- lightning, once every 3 s (150 ms: never missed)
  local w = 0.55 + 0.45 * noise(k, t, 120)        -- fire flicker
  return 255 * b * w, (40 + 60 * noise(k + 3, t, 200)) * b * w, 0
end

local gT, gC, gS = -1, 1, 0                       -- the gradient's angle, worked out once a frame (CPU)
local function look(L, t, s, R, k, cap)
  local e, c, b = L.effect, L.color, min(L.bright, cap)
  if e == "off" then return 0, 0, 0 end
  if L.show and SHOW[L.show] then return SHOW[L.show](t, R, k, b) end
  if e == "police" then return police(t, R, k, b) end
  local w = b
  if e == "breathe" then w = b * (0.15 + 0.85 * (0.5 - 0.5 * cos(2 * pi * t / 4000)))
  elseif e == "gradient" then
    if t ~= gT then gT = t; gC, gS = cos(2 * pi * t / 8000), sin(2 * pi * t / 8000) end
    local r, g, bl = mix(c, L.color2, 0.5 + 0.5 * (R.x[k] * gC + R.y[k] * gS))
    return r * b, g * b, bl * b
  elseif e == "rainbow" then
    local r, g, bl = hue(((k - 1) / R.n + t / 10000) % 1)
    return 255 * r * b, 255 * g * b, 255 * bl * b
  elseif e == "stick" then
    local x, y, m = stick(s, R)
    local d = m > 0.05 and max(0, (x * R.x[k] + y * R.y[k]) / m) or 0
    local c2 = L.color2
    if c2 and c2[1] + c2[2] + c2[3] > 0 then           -- two colours: the ring in the background, the colour where it points
      local r, g, bl = mix(c2, c, m * d ^ 4)
      local f = b * (0.5 + 0.5 * m * d ^ 4)
      return r * f, g * f, bl * f
    end
    w = b * (0.12 + 0.88 * m * d ^ 4)
  end
  return c[1] * w, c[2] * w, c[3] * w
end

local function button(Lt, t, j, cap)
  local f, h, l = Lt.fl, Lt.he, Lt.ld
  if f then
    if t - f.t < 400 then local c = f.ok and GREEN or RED; return c[1] * cap, c[2] * cap, c[3] * cap end
    return 0, 0, 0
  end
  if h and h.fill then                           -- the greeting: the six light one by one with the rings, then fade
    local u = t - h.t
    if u < 800 and (j - 1) / 6 >= u / 800 then return 0, 0, 0 end
    local w = cap * 0.6 * (u < 800 and 1 or max(0, 1 - (u - 800) / 700))
    return h.c[1] * w, h.c[2] * w, h.c[3] * w
  end
  if h then
    local w = cap * (1 - math.abs((t - h.t) / 750 - 1))   -- fade in, fade out
    return h.c[1] * w, h.c[2] * w, h.c[3] * w
  end
  if l then
    local on
    if l.f then on = j <= floor(l.f * 6 + 0.5) else on = j == floor(t / 200) % 6 + 1 end
    if on then return WHITE[1] * cap, WHITE[2] * cap, WHITE[3] * cap end
    return 0, 0, 0
  end
  local n = Lt.nv
  if n and not n.page then                       -- sub-page: one soft blink
    if t - n.t >= 150 then return end
    local w = cap * 0.4
    return WHITE[1] * w, WHITE[2] * w, WHITE[3] * w
  end
end
-- Page sweep over the whole row, left ring (0..0.25) > SW1-SW6 (0.3..0.7) > right ring (0.75..1): a soft head
-- of light at X, r, g, b or nil where it is not
local function sweep(Lt, t, X, cap)
  local n = Lt.nv
  if not (n and n.page) then return end
  local p = (t - n.t) / 400
  if n.dir < 0 then p = 1 - p end
  local w = max(0, 1 - math.abs(X - p) / 0.12) * cap * 0.3
  if w > 0.01 then return WHITE[1] * w, WHITE[2] * w, WHITE[3] * w end
end
-- Writes on the rings too: the bar fills each ring from its start (a dot runs round while the length is unknown),
-- the stage flash shows green (red if it stopped) like the buttons
local function busy(Lt, t, R, k, cap, flash)
  local f, l = flash and Lt.fl, not flash and Lt.ld
  if f then
    if t - f.t < 400 then local c = f.ok and GREEN or RED; return c[1] * cap, c[2] * cap, c[3] * cap end
    return 0, 0, 0
  end
  if not l then return end
  local w = cap * 0.5
  if (l.f and k <= floor(l.f * R.n + 0.5)) or (not l.f and k == floor(t / 100) % R.n + 1) then
    return WHITE[1] * w, WHITE[2] * w, WHITE[3] * w
  end
  return 0, 0, 0
end
-- Hello: one soft head of light once around each ring in 1.5 s, with a tail
local function hello(Lt, t, R, k, cap)
  local h = Lt.he
  if not h then return end
  if h.fill then                                              -- the greeting: fill round in 0.8 s, then fade out in 0.7
    local u = t - h.t
    if u < 800 and (k - 1) / R.n >= u / 800 then return 0, 0, 0 end
    local w = cap * 0.6 * (u < 800 and 1 or max(0, 1 - (u - 800) / 700))
    return h.c[1] * w, h.c[2] * w, h.c[3] * w
  end
  local d = ((t - h.t) / 1500 * R.n - (k - 1)) % R.n          -- LEDs behind the head
  if d > 3 then return end
  local w = cap * 0.5 * (1 - d / 3)
  return h.c[1] * w, h.c[2] * w, h.c[3] * w
end

-- which LED is where: EdgeTX 3.0 tells (getRGBLedInfo); 2.12: 26 LEDs is the TX15 (2 rings of 10 + SW1-SW6),
-- anything else one ring of all its LEDs
local function detect()
  local info = getRGBLedInfo and getRGBLedInfo()
  local function add(t, first, n) for i = 0, n - 1 do t[#t + 1] = first + i end end
  if info then
    local L, g = { left = {}, right = {}, buttons = {} }, info.groups or {}
    for side, gr in pairs({ left = g.gimbal_left, right = g.gimbal_right }) do
      if gr then
        add(L[side], gr.first, gr.count)
        if gr.startAngle then L[side .. "At"] = { gr.startAngle, gr.direction } end
      end
    end
    if #L.left + #L.right == 0 then add(L.left, 0, info.bling or 0) end
    local c = info.cfs
    if c then for i = 0, math.min(6, floor(c.count / (c.perSwitch or 1))) - 1 do L.buttons[#L.buttons + 1] = c.first + i * (c.perSwitch or 1) end end
    return L
  end
  local n = BLING_LED_STRIP_LENGTH or LED_STRIP_LENGTH
  if not n or n == 26 then return TX15 end
  local L = { left = {}, right = {}, buttons = {} }
  add(L.left, 0, n)
  return L
end

return function(out, layout)
  layout = layout or detect()
  if out.noRings then layout = { left = {}, right = {}, buttons = layout.buttons } end   -- the installer asked: no rings fitted
  local rings = { ring(layout.left or {}, layout.leftAt, true), ring(layout.right or {}, layout.rightAt, false) }
  local Lt = { themes = THEMES, layout = layout, last = {}, seasonOf = seasonOf }
  local row = { n = #(layout.buttons or {}), x = {}, y = {} }      -- SW1-SW6 in a line, for the looks
  for j = 1, row.n do row.x[j], row.y[j] = row.n > 1 and (j - 1) / (row.n - 1) * 2 - 1 or 0, 0 end
  local C = clean()
  -- police, rainbow and the shows as the state's choice: a look of their own at full brightness (the cap still holds)
  local CH = { police = lk("police", RED, BLUE, 1), rainbow = lk("rainbow", WHITE, WHITE, 1) }
  for _, t in ipairs(THEMES) do CH[t.name] = lk("solid", WHITE, WHITE, 1, t.name) end

  function Lt.config(cfg)
    C = clean(cfg)
    Lt.at = nil                                  -- a new setting shows at once
    return C
  end
  -- feedback lights: dropped at once when that setting is off
  function Lt.loading(f) if f == false or not C.fb then Lt.ld = nil else Lt.ld = { f = type(f) == "number" and num(f, 0, 1, 0) or nil } end end
  function Lt.flash(ok) Lt.fl = C.fb and { ok = ok and true or false } or nil end
  function Lt.nav(page, dir) Lt.nv = C.fb and { page = page and true or false, dir = dir == -1 and -1 or 1 } or nil end
  function Lt.hello(r, g, b, fill) Lt.he = C.fb and { c = colour({ r, g, b }, WHITE), fill = fill and true or nil } or nil end
  function Lt.season(name) Lt.ssn = name and CH[name] and name or nil; Lt.at = nil end
  function Lt.try(name) Lt.tr = name and AIR[name] and name or nil; Lt.at = nil end
  function Lt.policeProg() if not PROG[1] then program() end return PROG end   -- tests: the Police segments
  function Lt.find(lv) Lt.lv = type(lv) == "number" and num(lv, 0, 1, 0) or nil end
  function Lt.preview(l)                              -- the look being edited, or a theme show; disarmed only
    Lt.pv = l and cleanLook(l, DEF.disarmed) or nil
    if Lt.pv and SHOW[l.show] then Lt.pv.show = l.show end
  end

  -- Only changed LEDs go out; -1 marks a button with no colour (a free one off, a switch one back to the radio).
  local function push(i, r, g, b)
    local v = -1
    if r then                                  -- clamp and round inline: this runs for every LED, 20 times a second
      local f = Lt.fI
      if f then r, g, b = r * f, g * f, b * f end
      r = r > 255 and 255 or r < 0 and 0 or floor(r + 0.5)
      g = g > 255 and 255 or g < 0 and 0 or floor(g + 0.5)
      b = b > 255 and 255 or b < 0 and 0 or floor(b + 0.5)
      v = r * 65536 + g * 256 + b
    end
    if Lt.last[i] == v then return 0 end
    Lt.last[i] = v
    if r then out.set(i, r, g, b) else out.set(i) end
    return 1
  end

  local AXES = { "thr", "ail", "ele", "rud" }
  function Lt.step(now, s)
    s = s or {}
    -- what owns the rings this step, chosen once (not per LED): a preview, a switch look, or the state's choice
    local L, m = s.armed and C.armed or C.disarmed, s.armed and C.air or C.ground
    if Lt.ssn and not s.armed then m = Lt.ssn end   -- a season's show on the ground, under switch looks and previews
    for j = #C.switches, 1, -1 do               -- newest switch first
      if s.switches and s.switches[C.switches[j].sw] then L, m = C.switches[j].look, "look"; break end
    end
    if Lt.tr and not s.armed then L, m = C.armed, Lt.tr end   -- trying an In flight choice on the ground
    if Lt.pv and not s.armed then L, m = Lt.pv, "look" end
    if CH[m] then L, m = CH[m], "look" end
    if (m == "heat" or m == "rpm") and not s.armed and not Lt.tr then m = "look" end
    if L.effect == "police" and not PROG[1] then program() return false end   -- its program alone in a call (CPU)
    Lt.stickLook = L.effect == "stick"
    -- stick lights every call (they answer the stick at once), Police too, idle or not (its 70 ms pulses need every
    -- ~50 ms call), the rest 15 a second (CPU: the radio UI shares it)
    -- arming, disarming and failsafe show at once, whatever the rate
    local urgent = (s.armed and true or false) ~= (Lt.was and true or false) or (s.failsafe and true or false) ~= (Lt.fsW or false)
    if not urgent and Lt.at and now >= Lt.at and now - Lt.at < (L.effect == "police" and 0 or Lt.fI and 100 or (Lt.stickLook or m == "rpm") and 0 or 66) then return false end
    -- Flight status: the pack (rest level, sag under load) and the link, worked out once a step
    local P, B
    if m == "status" or C.six == "pack" then
      local p = num(s.pack, 0, 1, nil)
      if p then
        if not Lt.rest or p > Lt.rest or not s.armed or thr01(s) < 0.2 then Lt.rest = p end   -- at rest: low throttle
        local sag = Lt.rest - p > 0.03                -- a small dip is noise, not sag
        local c = packC(Lt.rest)
        P = { rest = Lt.rest, load = sag and p or Lt.rest, sag = sag, c = c, sc = (C.sag == "red" or p <= 0.15) and RED or c }
      end
      if m == "status" and s.link then
        if not s.armed and s.sats and s.sats < 8 then B = { v = s.sats / 12, c = WHITE }    -- GPS lock first
        elseif s.margin then B = { v = min(1, max(0, s.margin / 30)), c = s.margin < 5 and RED or s.margin < 10 and AMBER or WHITE }
        elseif s.lq then B = { v = s.lq / 100, c = s.lq < 50 and RED or s.lq < 70 and AMBER or WHITE } end
      end
    end
    -- the six as a battery: the quad's pack, or the radio's (no quad, or chosen): no sag on the radio.
    -- Flight status with no pack reading shows the radio's too (as Battery does), not six dark buttons
    local P6 = C.six == "pack" and P
    local tx = num(s.tx, 0, 1, nil)
    if (C.six ~= "follow" or m == "status") and not P6 and not (m == "status" and P) and tx then P6 = { rest = tx, load = tx, c = packC(tx) } end
    -- nothing moving (a still look, bars that did not cross an LED): twice a second is enough; any change shows at once
    local sig, bit = (s.armed and 1 or 0) + (s.failsafe and 2 or 0) + (s.link and 4 or 0) + (s.sim and 8 or 0), 16
    for _, e in ipairs(C.switches) do if s.switches and s.switches[e.sw] then sig = sig + bit end; bit = bit * 2 end
    for j = 1, 6 do if s.btn and s.btn[j] then sig = sig + bit end; bit = bit * 2 end
    -- idle: a minute with no stick, switch or state change on the ground, then everything breathes, dimmed. A stick
    -- counts as moved 40 away from where it last moved (a slow move adds up, not only a fast one)
    local mv, ax, st = Lt.swSig ~= sig, Lt.ax or {}, false
    for _, a in ipairs(AXES) do
      local v = s[a] or 0
      if not ax[a] or math.abs(v - ax[a]) > 40 then st = ax[a] ~= nil; ax[a] = v end
    end
    Lt.ax, Lt.swSig, mv = ax, sig, mv or st
    if st and Lt.stickLook and Lt.he then Lt.he = nil end   -- a stick moves: the greeting gives way to the Stick look
    if mv or not Lt.moved or s.armed or s.prearm or s.failsafe or Lt.pv or Lt.lv or Lt.fl or Lt.he or Lt.ld or Lt.nv then Lt.moved = now end
    local idle = C.on and C.idle and now - Lt.moved >= 60000
    if idle then                                   -- fades from full to the breath in 2 s, then 0.15..0.5, 6 s a breath
      local u = now - Lt.moved - 60000
      local br = 0.15 + 0.35 * (0.5 - 0.5 * cos(2 * pi * u / 6000))
      Lt.fI = 1 - min(1, u / 2000) * (1 - br)
    else Lt.fI = nil end
    local q = (m == "look" or CH[m]) and "" or m == "status" and ((B and floor(B.v * 20) or "-") .. "")
      or floor(thr01(s) * 20)
    if P then q = q .. "/" .. floor(P.rest * 60) .. "/" .. floor(P.load * 60) end
    if P6 then q = q .. "/" .. floor(P6.rest * 60) end
    sig = sig .. m .. q
    local still = (L.effect == "solid" or L.effect == "off") and not L.show
    local anim = not still or Lt.fl or Lt.he or Lt.ld or Lt.nv or Lt.lv or s.prearm or (Lt.armedAt and now - Lt.armedAt < 2100)
      or (P and P.sag) or (m == "rpm" and thr01(s) > 0.95) or idle or s.failsafe
    if not anim and not Lt.anim and sig == Lt.sig and Lt.at and now >= Lt.at and now - Lt.at < 500 then return false end
    Lt.at, Lt.sig, Lt.anim = now, sig, anim and true or false
    if s.armed and not Lt.was then Lt.armedAt = now end
    Lt.was, Lt.fsW = s.armed, s.failsafe and true or false
    if not C.on or (s.sim and not C.sim) then
      local n = 0                            -- not the LED owner: give overridden buttons back once
      for _, i in ipairs(layout.buttons or {}) do
        if Lt.last[i] and Lt.last[i] ~= -1 then out.set(i); n = n + 1 end
        Lt.last[i] = nil
      end
      if C.on then                           -- a sim with "In a sim" off: the model's LED lines stay paused, so
        for _, R in ipairs(rings) do for k = 1, R.n do n = n + push(R.ids[k], 0, 0, 0) end end   -- dark, once
      else Lt.last = {} end
      if n > 0 then out.apply() end
      return false
    end
    local cap = C.maxBright
    if now - (Lt.reB or -1e9) >= 5000 then             -- a button's switch type can change in the radio menu:
      Lt.reB = now                                     -- send the six again now and then, so a refusal is seen
      for _, i in ipairs(layout.buttons or {}) do Lt.last[i] = nil end
    end
    if s.armed or s.prearm then Lt.fl, Lt.he, Lt.ld, Lt.nv = nil, nil, nil, nil end   -- system layer: disarmed only
    if Lt.nv then Lt.nv.t = Lt.nv.t or now; if now - Lt.nv.t >= 450 then Lt.nv = nil end end
    if Lt.fl then Lt.fl.t = Lt.fl.t or now end   -- timed from the first frame that shows it
    if Lt.he then Lt.he.t = Lt.he.t or now end
    if Lt.fl and now - Lt.fl.t >= 600 then Lt.fl = nil end
    if Lt.he and now - Lt.he.t >= 1500 then Lt.he = nil end
    local sent, fb, top = 0, Lt.fl or Lt.ld or Lt.nv or Lt.he, Lt.lv or s.prearm or (s.armed and Lt.armedAt and now - Lt.armedAt < 2000)
    for _, R in ipairs(rings) do
      R.cs = nil                                 -- the stick is read again every step, even from a reused table
      -- this ring's owner: 1 look, 2 heat, 3 F1 RPM, 4 pack, 5 a level bar
      local own = m == "rpm" and 3 or m == "heat" and R.left and 2 or m == "status" and (R.left and (C.stLeft == "heat" and s.armed and 2 or P and 4) or not R.left and B and 5) or 1
      for k = 1, R.n do
        local r, g, b
        if s.failsafe then                    -- critical: red double blink, 2 / s
          local p = now % 1000
          r, g, b = (p < 150 or (p >= 300 and p < 450)) and 255 * cap or 0, 0, 0
        else
          if fb then                                         -- system feedback (disarmed only) above all
            r, g, b = busy(Lt, now, R, k, cap, true)       -- the same order as the buttons: flash > hello > loading
            if not r then r, g, b = sweep(Lt, now, R.X[k], cap) end
            if not r then r, g, b = hello(Lt, now, R, k, cap) end
            if not r then r, g, b = busy(Lt, now, R, k, cap, false) end
          end
          if not r and top then
            if Lt.lv then r, g, b = find(now, R, k, s.armed, Lt) else r, g, b = arm(now, s, Lt) end
            if r then r, g, b = r * cap, g * cap, b * cap end
          end
          if not r then
            if own == 1 then r, g, b = look(L, now, s, R, k, cap)
            else
              if own == 2 then r, g, b = heat(s, R, k)
              elseif own == 3 then r, g, b = rpm(now, s, R, k, Lt)
              elseif own == 5 then r, g, b = bar(B, R, k)
              else local c, w = pack(P, now, (R.y[k] + 1) / 2, 0); r, g, b = c[1] * w, c[2] * w, c[3] * w end
              r, g, b = r * cap, g * cap, b * cap
            end
          end
        end
        sent = sent + push(R.ids[k], r, g, b)
      end
    end
    local mode, sys, fs = C.buttons, Lt.fl or Lt.he or Lt.ld or Lt.nv, nil
    local shift, busy6 = m == "rpm" and thr01(s), L.effect == "police" or L.show
    if s.failsafe and mode ~= "radio" then                      -- critical: the same red double blink as the rings
      local p = now % 1000
      fs = (p < 150 or (p >= 300 and p < 450)) and 255 * cap or 0
    end
    for j, i in ipairs(layout.buttons or {}) do
      local r, g, b
      -- automatic: a button set as a switch keeps the model's ON / OFF colours, even on failsafe
      if mode == "all" or (mode == "auto" and not (s.inUse and s.inUse[j])) then
        if fs then r, g, b = fs, 0, 0
        elseif sys then
          r, g, b = button(Lt, now, j, cap)
          if not r then r, g, b = sweep(Lt, now, 0.3 + (j - 1) * 0.08, cap) end
        elseif P6 then                                 -- Six show: a battery, whatever the rings show
          local c, w = pack(P6, now, (j - 1) / row.n, 1 / row.n)
          r, g, b = c[1] * w * cap, c[2] * w * cap, c[3] * w * cap
        elseif shift then                              -- shift lights: green, amber, red; near full all six flash red
          local c = shift > 0.95 and RED or f1((j - 0.5) / 6)
          local on = shift >= j / 7 and not (shift > 0.95 and now % 400 >= 200)
          r, g, b = on and c[1] * cap or 0, on and c[2] * cap or 0, on and c[3] * cap or 0
        elseif m == "status" and P then                -- the pack, SW1 at the bottom
          local c, w = pack(P, now, (j - 1) / row.n, 1 / row.n)
          r, g, b = c[1] * w * cap, c[2] * w * cap, c[3] * w * cap
        end
        if not r and (busy6 or C.six ~= "follow" or mode == "all") then   -- Police, a show, a Six setting, All six:
          r, g, b = look(L, now, s, row, j, cap)            -- the look across the six; an ordinary look keeps them off (asked for)
          if mode == "all" and not (s.btn and s.btn[j]) then r, g, b = r * 0.15, g * 0.15, b * 0.15 end
        end
      end
      sent = sent + push(i, r, g, b)
    end
    if sent > 0 then out.apply() end
    return true
  end

  local LOOK_KEYS = { "effect", "color", "color2", "bright" }
  local function put(o, p, L)
    for _, f in ipairs(LOOK_KEYS) do
      local v = L[f]
      o[#o + 1] = p .. f .. "=" .. (type(v) == "table" and table.concat(v, ",") or tostring(v))
    end
  end
  function Lt.serialize(cfg)
    local c, o = clean(cfg), { "v=1" }
    o[#o + 1] = "on=" .. (c.on and 1 or 0)
    o[#o + 1] = "sim=" .. (c.sim and 1 or 0)
    o[#o + 1] = "maxBright=" .. c.maxBright
    o[#o + 1] = "buttons=" .. c.buttons
    o[#o + 1] = "fb=" .. (c.fb and 1 or 0)
    o[#o + 1] = "ground=" .. c.ground
    o[#o + 1] = "air=" .. c.air
    o[#o + 1] = "stLeft=" .. c.stLeft
    o[#o + 1] = "sag=" .. c.sag
    o[#o + 1] = "six=" .. c.six
    o[#o + 1] = "idle=" .. (c.idle and 1 or 0)
    o[#o + 1] = "seasons=" .. c.seasons
    put(o, "d.", c.disarmed)
    put(o, "a.", c.armed)
    for i, e in ipairs(c.switches) do
      o[#o + 1] = "s" .. i .. ".sw=" .. e.sw
      put(o, "s" .. i .. ".", e.look)
    end
    return table.concat(o, "\n") .. "\n"
  end

  local function value(f, v)
    if f == "color" or f == "color2" then
      local r, g, b = string.match(v, "^(%d+),(%d+),(%d+)$")
      return r and { tonumber(r), tonumber(g), tonumber(b) }
    elseif f == "bright" then return tonumber(v) end
    return v
  end
  function Lt.parse(text)
    if type(text) ~= "string" then return end
    local raw, sw, first = { disarmed = {}, armed = {}, overlays = {} }, {}, true
    for line in string.gmatch(text, "[^\r\n]+") do
      local k, v = string.match(line, "^%s*([%w%.]+)%s*=%s*(.-)%s*$")
      if first then
        if k ~= "v" or v ~= "1" then return end   -- unknown format version: keep defaults
        first = false
      elseif k then
        local p, f = string.match(k, "^(%w+)%.(%w+)$")
        local si = p and tonumber(string.match(p, "^s(%d+)$"))
        if k == "on" or k == "sim" or k == "fb" or k == "idle" then raw[k] = v == "1"
        elseif k == "maxBright" then raw[k] = tonumber(v)
        elseif k == "buttons" or k == "ground" or k == "air" or k == "stLeft" or k == "sag" or k == "six" or k == "seasons" then raw[k] = v
        elseif p == "d" or p == "a" then (p == "d" and raw.disarmed or raw.armed)[f] = value(f, v)
        elseif p == "ov" then raw.overlays[f] = v == "1"
        elseif si then
          sw[si] = sw[si] or { look = {} }
          if f == "sw" then sw[si].sw = v else sw[si].look[f] = value(f, v) end
        end
      end
    end
    if first then return end
    local idx = {}
    for i in pairs(sw) do idx[#idx + 1] = i end
    table.sort(idx)
    raw.switches = {}
    for _, i in ipairs(idx) do raw.switches[#raw.switches + 1] = sw[i] end
    return clean(raw)
  end

  return Lt
end
