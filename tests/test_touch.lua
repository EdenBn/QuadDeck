-- Touch as the radio sends it (lua_widget.cpp): FIRST and SLIDE positions measured from the drawn box under the
-- finger (small, useless for aiming), BREAK with none, TAP with the true point in screen coordinates (the widget
-- may sit lower on the screen), and BREAK / TAP of one release can arrive seconds apart after a slow build.
-- A press acts once, on what was under the finger, anywhere on the screen (the tab row included).
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local W, wgt = H.load({ Demo = 0 })
local function run(n, e, t) for _ = 1, n do H.now = H.now + 5; W.refresh(wgt, e or 0, t) end end
local OFF = 40                                    -- the widget 40 px down the screen
wgt.zone.yabs = OFF
local function tap(x, y, gap)
  run(1, EVT_TOUCH_FIRST, { x = x % 37, y = y % 23 })   -- relative to whatever box is under the finger
  run(1, EVT_TOUCH_BREAK, { x = 0, y = 0 })
  run(gap or 1)                                   -- the page the press opened builds (slow on the radio)
  run(1, EVT_TOUCH_TAP, { x = x, y = y + OFF })   -- screen coordinates
  run(3)
end
run(4); wgt.goPage("CRAFT"); run(4)
local txled
for _, h in ipairs(wgt.hitsForTest()) do if h[2] > 100 and h[1] < 10 and h[2] < 270 then txled = h end end
tap(txled[1] + 20, txled[2] + 20, 1)
ok(wgt.sub.CRAFT == "LIGHTS", "TXled tile opens TXled: " .. tostring(wgt.sub.CRAFT))
tap(20, 20, 60)                                   -- "< Craft", the TAP 3 s later
ok(wgt.page == "CRAFT" and wgt.sub.CRAFT == nil, "Back goes back and stays (late TAP ignored): " .. tostring(wgt.sub.CRAFT))
-- the next press works as usual
run(50)
local hs, quad = wgt.hitsForTest(), nil
quad = hs[1]
tap(quad[1] + 20, quad[2] + 20)
ok(wgt.sub.CRAFT == "QUAD", "first tile opens Quad")
-- every tile, and the tab row at the bottom, by its true point
wgt.goSub("CRAFT", nil); run(3)
for _, h in ipairs(wgt.hitsForTest()) do
  if h[2] < 270 and h[2] > 0 and not (h[2] < 100 and h[1] > 100) then   -- (Packs and Logs: off with no quad)
    wgt.goSub("CRAFT", nil); run(3)
    local want
    for _, h2 in ipairs(wgt.hitsForTest()) do if h2[1] == h[1] and h2[2] == h[2] then want = h2 end end
    local before = wgt.sub.CRAFT
    tap(h[1] + h[3] / 2, h[2] + h[4] / 2, 20)
    ok(wgt.sub.CRAFT ~= before, "tile at " .. h[1] .. "," .. h[2] .. " opens its page: " .. tostring(wgt.sub.CRAFT))
  end
end
wgt.goSub("CRAFT", nil); run(3)
tap(4 + 39, 278 + 19, 10)                          -- FLY, in the tab row
ok(wgt.page == "FLY", "tab row: FLY: " .. wgt.page)
tap(332 + 39, 278 + 19, 10)                        -- CRAFT
ok(wgt.page == "CRAFT", "tab row: CRAFT: " .. wgt.page)
tap(quad[1] + 20, quad[2] + 20, 10)
ok(wgt.sub.CRAFT == "QUAD", "Quad again")
-- RTN: a sub-page goes up to its tiles; on a tab, back to the tab before; then FLY
run(1, EVT_VIRTUAL_EXIT); run(2)
ok(wgt.page == "CRAFT" and not wgt.sub.CRAFT, "RTN: Quad > CRAFT tiles")
wgt.goPage("LINK"); run(3)
run(1, EVT_VIRTUAL_EXIT); run(2)
ok(wgt.page == "CRAFT", "RTN: LINK > CRAFT (the tab before)")
-- TELE walks the CRAFT pages, TXled included
local seen = {}
for _ = 1, 6 do run(1, EVT_TELEM_BREAK); run(2); seen[wgt.sub.CRAFT or "-"] = true end
ok(seen.LIGHTS, "TELE reaches TXled")
-- Lock tabs while armed (setting): a tab tap does nothing while armed, PAGE still works; off = taps work
do
  wgt.goPage("CRAFT"); wgt.goSub("CRAFT", nil); run(3)
  local function armedTap(x, y)
    for _, e in ipairs({ { EVT_TOUCH_FIRST, { x = 1, y = 1 } }, { EVT_TOUCH_BREAK, { x = 0, y = 0 } }, { EVT_TOUCH_TAP, { x = x, y = y + OFF } } }) do
      wgt.st.armed = true; H.now = H.now + 5; W.refresh(wgt, e[1], e[2])
    end
  end
  wgt.set.TabLock = 1
  armedTap(4 + 39, 278 + 19)
  ok(wgt.page == "CRAFT", "locked: armed tab tap stays: " .. wgt.page)
  wgt.set.TabLock = 0
  armedTap(4 + 39, 278 + 19)
  ok(wgt.page == "FLY", "lock off: armed tab tap works: " .. wgt.page)
  wgt.set.TabLock = nil
  wgt.st.armed = false; run(3)
end
-- the wheel: every button on the page, never a tab (PAGE changes the page); Enter on a value, then the wheel edits it
do
  wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "LIGHTS"); wgt.ltView = "settings"; run(3)
  local seen, tabHit = 0, false
  for _ = 1, 60 do
    run(1, EVT_ROT_RIGHT)
    seen = seen + 1
    for _, h in ipairs(wgt.hitsForTest()) do if h.tab and wgt.focusForTest() == h then tabHit = true end end
  end
  ok(not tabHit and wgt.page == "CRAFT", "wheel: never on a tab")
  local cfg = wgt.ltCfg
  local before = cfg.maxBright
  for _ = 1, 60 do
    local h = wgt.focusForTest()
    if h and h[7] == "Brightness" then break end
    run(1, EVT_ROT_RIGHT)
  end
  ok(wgt.focusForTest() and wgt.focusForTest()[7] == "Brightness", "wheel reaches Bright")
  run(1, EVT_VIRTUAL_ENTER)
  ok(not wgt.pick, "Enter on a value: no picker, edit")
  run(1, EVT_ROT_RIGHT); run(2)
  ok(wgt.ltCfg.maxBright ~= before, "wheel changes Bright: " .. tostring(before) .. " > " .. tostring(wgt.ltCfg.maxBright))
  run(1, EVT_VIRTUAL_ENTER); run(1, EVT_ROT_RIGHT)
  ok(wgt.focusForTest() and wgt.focusForTest()[7] ~= "Brightness", "Enter again: the wheel moves on")
end
-- not full screen yet: the hold-to-open cover builds, disarmed and armed
do
  local was = lvgl.isFullScreen
  lvgl.isFullScreen = function() return false end
  local good = pcall(function() wgt.dirty = true; run(5); wgt.st.armed = true; wgt.dirty = true; run(5) end)
  wgt.st.armed = false; lvgl.isFullScreen = was; run(3)
  ok(good and not wgt.failed, "cover builds: " .. tostring(wgt.failed))
end
print(fails == 0 and "all touch tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
