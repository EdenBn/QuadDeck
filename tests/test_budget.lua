-- Instruction budget per call (EdgeTX stops a script over 20 000; we keep ≤ 12 000) and rebuild count.
-- Ends with a per-screen report: the heaviest calls, as a share of EdgeTX's limit.
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) else print("ok   " .. m) end end
local W, wgt = H.load({ Demo = 1 })
local LIMIT = 12000
local report = {}
ok(H.createCost <= LIMIT, "create() " .. H.createCost .. " instructions (demo)")
do local _ = H.load({ Demo = 0 }); ok(H.createCost <= LIMIT, "create() " .. H.createCost .. " instructions (real)") end
local list = { "FLY", "TUNE", "LINK", "SWITCHES", "CRAFT", "TUNE/RATES", "TUNE/PIDS", "TUNE/FILTERS", "TUNE/PROFILES", "TUNE/HISTORY",
  "SWITCHES/CHANNELS", "SWITCHES/SIM", "LINK/FIND", "CRAFT/PIT", "CRAFT/LIGHTS", "CRAFT/QUAD", "CRAFT/PACKS", "CRAFT/LOGS", "CRAFT/SETTINGS" }
for _, page in ipairs(list) do
  local tab, sub = string.match(page, "^(%w+)/?(%w*)$")
  if wgt.page ~= tab then wgt.goPage(tab) end
  wgt.goSub(tab, sub ~= "" and sub or (tab == "SWITCHES" and "MODES" or nil))
  H.now = H.now + 5
  local build = H.count(W.refresh, wgt, 0, nil)
  local most = 0
  for _ = 1, 40 do H.now = H.now + 5; most = math.max(most, H.count(W.refresh, wgt, 0, nil)) end
  report[#report + 1] = { page, build, most }
  ok(build <= LIMIT, string.format("%-17s build %5d instructions, %3d objects", page, build, H.objs))
  ok(not wgt.failed, page .. " runs without error " .. tostring(wgt.failed or ""))
  ok(most <= LIMIT, string.format("%-17s refresh %5d instructions (worst of 40)", page, most))
end
-- Nav (on for this quad only): built on the second tap of the first tab, then refreshed; off again = FLY as before
do
  wgt.goPage("FLY")
  local c = wgt.st.craft or {}; wgt.st.craft = c
  c.nav = "1"; wgt.goPage("FLY")
  H.now = H.now + 5
  local load = H.count(W.refresh, wgt, 0, nil)                 -- the first frame loads tab_nav.lua, the next builds
  ok(load <= LIMIT, "FLY/NAV file load " .. load .. " instructions")
  H.now = H.now + 5
  local build = H.count(W.refresh, wgt, 0, nil)
  local most = 0
  for _ = 1, 40 do H.now = H.now + 5; most = math.max(most, H.count(W.refresh, wgt, 0, nil)) end
  report[#report + 1] = { "FLY/NAV", build, most }
  ok(wgt.navOn and build <= LIMIT and not wgt.failed, string.format("%-17s build %5d instructions, %3d objects", "FLY/NAV", build, H.objs))
  ok(most <= LIMIT, string.format("%-17s refresh %5d instructions (worst of 40)", "FLY/NAV", most))
  wgt.goPage("FLY"); c.nav = nil
  ok(not wgt.navOn, "the first tab again: back to FLY")
end

-- one logged flight opened from CRAFT > Logs, then older / newer
wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "LOGS")
for _ = 1, 30 do H.now = H.now + 5; W.refresh(wgt, 0) end
local uid = wgt.st.craft and wgt.st.craft.uid
local rows = uid and wgt.logs.page(uid, 1, 2)
ok(rows and #rows == 2, "demo log has flights")
if rows then
  wgt.logRow = rows[1]; wgt.dirty = true
  local b = H.count(W.refresh, wgt, 0, nil)
  for _ = 1, 8 do H.now = H.now + 5; b = math.max(b, H.count(W.refresh, wgt, 0, nil)) end   -- timeline read, then the charts
  ok(b <= LIMIT and not wgt.failed, "log flight summary " .. b .. " instructions " .. tostring(wgt.failed or ""))
  local older = wgt.logs.neighbours(uid, rows[1])
  ok(older and older.i == 2, "older neighbour")
end
wgt.logRow = nil; wgt.goSub("CRAFT", nil)
-- TUNE rates type switch: the conversion runs an axis per refresh
wgt.goPage("TUNE"); wgt.goSub("TUNE", "RATES")
for _ = 1, 10 do H.now = H.now + 5; W.refresh(wgt, 0) end
local tb = wgt.tune.redit
wgt.tune.conv = dofile("src/WIDGETS/QuadDeck/tune.lua").convertJob(tb, "BETAFLIGHT")
local worst = 0
for _ = 1, 20 do H.now = H.now + 5; worst = math.max(worst, H.count(W.refresh, wgt, 0, nil)) end
ok(worst <= LIMIT and tb[23] == 0, "rates type switch: worst refresh " .. worst .. ", type now " .. tostring(tb[23]))
-- Lights on (stick follow + throttle heat + a switch look) while FLY runs: the LEDs fit in the same frame
do
  local Lt = wgt.lightsGetForTest()
  local cfg = wgt.ltCfg
  cfg.on, cfg.armed.effect, cfg.disarmed.effect = true, "stick", "gradient"
  cfg.switches = { { sw = "SA2", look = { effect = "breathe", color = { 0, 60, 255 }, color2 = { 0, 0, 0 }, bright = 0.3 } } }
  wgt.ltCfg = Lt.config(cfg)
  wgt.tune.redit = dofile("src/WIDGETS/QuadDeck/tune.lua").copy(wgt.tune.rates.bytes)   -- no unsaved change holds TUNE
  wgt.goPage("CRAFT"); for _ = 1, 10 do H.now = H.now + 5; W.refresh(wgt, 0) end
  wgt.goPage("FLY")
  ok(wgt.page == "FLY", "on FLY for the Lights check")
  local worst = 0
  for _ = 1, 40 do H.now = H.now + 5; worst = math.max(worst, H.count(W.refresh, wgt, 0, nil)) end
  ok(worst <= LIMIT, "FLY with Lights on: worst refresh " .. worst)
  local ev = 0                                   -- a wheel turn, a slide and a tap: each is a full pass on top
  for _, e in ipairs({ { EVT_ROT_RIGHT }, { EVT_ROT_LEFT }, { EVT_TOUCH_SLIDE, { x = 240, y = 160, slideX = 0, slideY = 20 } },
    { EVT_TOUCH_TAP, { x = 470, y = 310 } } }) do
    H.now = H.now + 5; ev = math.max(ev, H.count(W.refresh, wgt, e[1], e[2]))
  end
  ok(ev <= LIMIT and wgt.page == "FLY", "FLY with Lights on, wheel / slide / tap: worst " .. ev)
  local bgw = 0
  for _ = 1, 20 do H.now = H.now + 5; bgw = math.max(bgw, H.count(W.background, wgt)) end
  ok(bgw <= LIMIT, "background with Lights on: " .. bgw)
  wgt.ltCfg.ground, wgt.ltCfg.air = "police", "police"; wgt.ltCfg = Lt.config(wgt.ltCfg)   -- Police steps every call
  local pw = 0
  for _ = 1, 40 do H.now = H.now + 5; pw = math.max(pw, H.count(W.refresh, wgt, 0, nil)) end
  ok(pw <= LIMIT, "FLY with Police on the rings: worst refresh " .. pw)
  wgt.ltCfg.ground, wgt.ltCfg.air = "look", "heat"
  wgt.ltCfg.on = false; wgt.ltCfg = Lt.config(wgt.ltCfg)
end
-- a season: 20 craft files on the card, 100 flying days in the log. Every frame until the page is whole.
do
  local function craftFile(i)
    local t = { "v=1", "name=Quad " .. i, "uid=" .. string.format("%024X", i), "cells=4", "video=digital", "capacity=1300",
      "hTime=" .. string.rep("185,", 19) .. "185", "hHover=" .. string.rep("31,", 19) .. "31", "hCap=" .. string.rep("1280,", 19) .. "1280",
      "fM=" .. string.rep("0:0:1700-2100;", 12), "fB=1300,3.30,4.30,3.50", "fV=1,1,25", "fX=Quad X, props out" }
    for p = 1, 4 do t[#t + 1] = "fR" .. p .. "=" .. string.rep("0A", 23); t[#t + 1] = "fP" .. p .. "=" .. string.rep("64", 8) end
    return table.concat(t, "\n") .. "\n"
  end
  for i = 1, 20 do H.files["/WIDGETS/QuadDeck/crafts/" .. string.format("%024X", i) .. ".txt"] = craftFile(i) end
  W, wgt = H.load({ Demo = 1 })                -- a fresh start: nothing kept from the pages above
  for _ = 1, 5 do H.now = H.now + 5; W.refresh(wgt, 0) end
  for _, pg in ipairs({ { "CRAFT", "QUAD" }, { "SWITCHES", "SIM" } }) do
    wgt.goPage(pg[1]); wgt.goSub(pg[1], pg[2])
    local w = 0
    for _ = 1, 20 do H.now = H.now + 5; w = math.max(w, H.count(W.refresh, wgt, 0, nil)) end
    ok(w <= LIMIT and not wgt.failed, pg[1] .. "/" .. pg[2] .. " with 20 craft files: worst " .. w)
  end
  local u = wgt.st.craft and wgt.st.craft.uid
  local t = { "v=1" }
  for d = 1, 100 do for k = 1, 4 do
    t[#t + 1] = string.format("2026-%02d-%02d,1%d:00,180,%d,3.51,850,92,1,,1300,0.0123", 1 + (d - 1) // 28, 1 + (d - 1) % 28, k, k)
  end end
  H.files["/WIDGETS/QuadDeck/logs/" .. u .. ".idx"] = table.concat(t, "\n") .. "\n"
  wgt.logs.close()                              -- read the new log
  wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "LOGS")
  local w = 0
  for _ = 1, 60 do H.now = H.now + 5; w = math.max(w, H.count(W.refresh, wgt, 0, nil)) end
  ok(w <= LIMIT and not wgt.failed, "CRAFT/LOGS with 100 flying days: worst " .. w)
end
local bg = H.count(W.background, wgt)
ok(bg <= LIMIT, "background " .. bg .. " instructions")
-- the other two demo crafts: every page runs within the budget, with their own pack and link
-- (FLY in its armed scene: the scene changes rebuild FLY, measured with the whoop above)
for k, want in ipairs({ false, { "APEX5", 6, nil }, { "LR7", 6, "1" } }) do
  if want then
    H.now = (H.now // 3600 + 1) * 3600 + 1210
    H.files = {}                                  -- a fresh card: no files left from the tests above
    local W2, w2 = H.load({ Demo = 1, DemoCraft = k })
    for _, page in ipairs(list) do
      local tab, sub = string.match(page, "^(%w+)/?(%w*)$")
      if w2.page ~= tab then w2.goPage(tab) end
      w2.goSub(tab, sub ~= "" and sub or (tab == "SWITCHES" and "MODES" or nil))
      H.now = H.now + 5
      local build, most = H.count(W2.refresh, w2, 0, nil), 0
      for _ = 1, 20 do H.now = H.now + 5; most = math.max(most, H.count(W2.refresh, w2, 0, nil)) end
      ok(not w2.failed and build <= LIMIT and most <= LIMIT,
        string.format("%s %-17s build %5d, refresh %5d %s", want[1], page, build, most, tostring(w2.failed or "")))
    end
    local c, i = w2.st.craft, w2.inp
    ok(c and c.name == want[1] and c.cells == want[2] and c.hv == want[3], want[1] .. ": name, cells, LiHV")
    ok(i and i.v and i.v > 20, want[1] .. ": 6S pack volts " .. tostring(i and i.v))
    ok((i.sats ~= nil) == (k == 3), want[1] .. ": GPS only on the long range craft")
  end
end
-- a whole demo cycle on FLY (arming flag, PREARM, armed, low, link lost, pack summary): no call reaches EdgeTX's stop
do
  local W3, w3 = H.load({ Demo = 1 })
  w3.goPage("FLY")
  local worst = 0
  for _ = 1, 1500 do H.now = H.now + 5; worst = math.max(worst, H.count(W3.refresh, w3, 0, nil)) end
  ok(worst <= LIMIT and not w3.failed, "demo FLY cycle with the pack summary: worst " .. worst)
  report[#report + 1] = { "FLY demo cycle", worst, worst }
end
table.sort(report, function(a, b) return math.max(a[2], a[3]) > math.max(b[2], b[3]) end)
print("\nPer screen (instructions; EdgeTX stops at 20000)\n  screen              build  refresh  of limit")
for _, r in ipairs(report) do
  print(string.format("  %-18s %6d  %6d    %3d%%", r[1], r[2], r[3], math.floor(math.max(r[2], r[3]) / 200 + 0.5)))
end
print(fails == 0 and "all budget tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
