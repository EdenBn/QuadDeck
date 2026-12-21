-- The LEDs answer at once, from the first refresh after create: a Stick look follows the stick within one
-- lightsTick, the LEDs never miss two frames in a row (not even while the screen rebuilds every frame), and the
-- start greeting gives way to the stick. (A slow start once hid all of this: a rate gate, build-frame waits and
-- the greeting added up to about 2 s.)
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local leds, stick = {}, { thr = 0, rud = 0, ail = 0, ele = 0 }
setRGBLedColor = function(i, r, g, b) leds[i] = r * 65536 + g * 256 + b; return true end
getFieldInfo = function(n) return { id = n, name = n } end
getSourceValue = function(id) return stick[id] or 0, true end
local function ring() local t = {} for i = 0, 19 do t[#t + 1] = leds[i] or -1 end return table.concat(t, ",") end
-- Lights on with a Stick look, saved before: create() loads the engine
local Lt0 = dofile("src/WIDGETS/QuadDeck/lights.lua")({ set = function() end, apply = function() end })
H.files["/WIDGETS/QuadDeck/lights.txt"] = Lt0.serialize({ on = true, maxBright = 1, buttons = "auto",
  disarmed = { effect = "stick", color = { 0, 0, 255 }, bright = 1 }, armed = { effect = "stick", color = { 0, 255, 0 }, bright = 1 } })
local W, wgt = H.load({})
ok(wgt.lt and wgt.ltCfg.on, "lights on after create")
-- count steps that ran
local steps, realStep = 0, wgt.lt.step
wgt.lt.step = function(...) local r = realStep(...); if r then steps = steps + 1 end; return r end

-- 1. from the first refresh: the stick moves every frame (30 ms apart), the ring must change at least every
--    second frame, the greeting included
local miss, worst, before = 0, 0, ring()
for f = 1, 60 do
  stick.thr = (f % 2 == 0) and 1000 or -1000; stick.rud = (f % 4 < 2) and 800 or -800
  H.now = H.now + 3; W.refresh(wgt, 0)
  local now = ring()
  if now == before then miss = miss + 1 else miss = 0 end
  worst = math.max(worst, miss); before = now
end
ok(worst <= 1, "from the first refresh: the ring follows the stick, at most 1 frame missed in a row (worst " .. worst .. ")")

-- 2. the screen rebuilding every frame: the LEDs still step at least every other frame
local gap, wgap = 0, 0
for _ = 1, 40 do
  wgt.dirty = true
  local s0 = steps
  H.now = H.now + 3; W.refresh(wgt, 0)
  if steps == s0 then gap = gap + 1 else gap = 0 end
  wgap = math.max(wgap, gap)
end
ok(wgap <= 1, "rebuilding every frame: the LEDs never miss two frames in a row (worst " .. wgap .. ")")

-- 3. the greeting on a later start (a new create) gives way to the first stick move
do
  local W2, w2 = H.load({})
  local Lt = w2.lt
  H.now = H.now + 3; W2.refresh(w2, 0); H.now = H.now + 3; W2.refresh(w2, 0)
  local greeted = Lt.he ~= nil
  stick.thr = -stick.thr
  H.now = H.now + 3; W2.refresh(w2, 0); H.now = H.now + 3; W2.refresh(w2, 0)
  ok(greeted and Lt.he == nil, "the start greeting gives way to a stick move")
end
-- 4. arming and a failsafe: the rings show it on the next lightsTick, and the screen's live values all update
--    in that same frame (not a fifth a frame, which mixed old and new state for up to 5 frames)
do
  wgt.dirty = false
  for _ = 1, 10 do H.now = H.now + 3; W.refresh(wgt, 0) end
  local cfg = wgt.ltCfg
  cfg.armed = { effect = "solid", color = { 0, 0, 255 }, bright = 1 }; wgt.ltCfg = wgt.lt.config(cfg)
  for _ = 1, 3 do H.now = H.now + 3; W.refresh(wgt, 0) end
  wgt.st.armed = true
  H.now = H.now + 3; W.refresh(wgt, 0)
  ok(leds[10] == 0 * 65536 + 220 * 256 + 60, "arming: the rings show the arm green on the next frame")
  ok(wgt.livePassForTest() == 1, "arming: every live value on the screen updates in that frame")
  for _ = 1, 3 do H.now = H.now + 3; W.refresh(wgt, 0) end
  wgt.st.failsafe = true
  H.now = H.now + 3; W.refresh(wgt, 0)
  local function fsOn(v) return v == 255 * 65536 or v == 0 end    -- the red double blink (on or between blinks)
  local fs = leds[10]
  H.now = H.now + 3; W.refresh(wgt, 0)
  ok(fsOn(fs) or fsOn(leds[10]), "failsafe: the rings switch to the red blink within one frame")
  wgt.st.armed, wgt.st.failsafe = false, false
end
print(fails == 0 and "all light-start tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
