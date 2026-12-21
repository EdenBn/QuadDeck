-- Ease of use: TXled "Looks for" choice, touch targets >= 36 px, ELRS "Std" explained, PIT steps picture,
-- the quad's hidden suggestions reachable
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local texts = {}
local label = lvgl.label
lvgl.label = function(a) texts[#texts + 1] = tostring(a.text); return label(a) end
local W, wgt = H.load({ Demo = 1 })
local function run(n) for _ = 1, n do H.now = H.now + 10; W.refresh(wgt, 0) end end
local function hits() return wgt.hitsForTest() end
local function find(lab) local hs = hits(); for k = #hs, 1, -1 do if hs[k][7] == lab then return hs[k] end end end
local function press(lab) local h = find(lab); if h then h[5](); return true end end
local function build() texts = {}; wgt.dirty = true; run(2) end
local function shown(s) for _, t in ipairs(texts) do if string.find(t, s, 1, true) then return t end end end
local function tall(lab, m) local h = find(lab); ok(h and h[4] >= 36, m .. " " .. lab .. " is " .. tostring(h and h[4]) .. " px") end
wgt.demoAnalog = true; wgt.goPage("LINK")
for _ = 1, 400 do run(1); if wgt.st.craft and wgt.st.craft.uid and wgt.elrs and wgt.elrs.state == "done" then break end end
local c = wgt.st.craft
ok(c and c.uid, "demo craft known")

-- 1. TXled: "Looks for" names both choices; the selected one is the accent
wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "LIGHTS"); build()
local mine = (c.name or "This quad") .. " only"
ok(find("All quads") and find(mine), "Looks for: All quads / " .. mine .. " both shown")
ok(shown("Looks for"), "Looks for: labelled")
ok(press(mine), "pick this quad only"); build()
ok(c.ltOwn == "1", "this quad's own looks on")
ok(press("All quads"), "pick all quads"); build()
ok(c.ltOwn == nil, "back to all quads")
tall("All quads", "TXled header:"); tall("TXled on/off", "TXled header:")
-- TXled look editor and Looks page: header buttons and switch chips 36 px
wgt.ltCfg.switches[1] = { sw = "SA2", look = { effect = "solid", color = { 255, 0, 0 }, color2 = { 0, 0, 0 }, bright = 0.5 } }
wgt.ltView = "looks"; build()
tall("+ Switch", "Looks:"); tall("SA down", "Looks:")
wgt.ltEdit = { key = 1, title = "SA look", look = wgt.ltCfg.switches[1].look }; build()
tall("< TXled", "look editor:"); tall("Done", "look editor:"); tall("Remove", "look editor:")
wgt.ltEdit, wgt.ltView = nil, nil; table.remove(wgt.ltCfg.switches, 1)

-- 2. calibration and VTX buttons 36 px
wgt.goSub("CRAFT", "QUAD"); wgt.cal = { phase = "pick", ch = 500, meter = 16.2 }; build()
tall("-", "Calibrate:"); tall("+", "Calibrate:"); tall("Write", "Calibrate:")
wgt.cal = nil
wgt.goPage("SWITCHES"); wgt.goSub("SWITCHES", "SIM"); wgt.set.simArm = "SA2"; build()
tall("X ARM", "Sim:")
wgt.set.simArm = nil

-- 3. LINK: "Std" says what it is (the telemetry ratio, set by ELRS for the packet rate)
wgt.goPage("LINK"); build()
local E = wgt.elrs
local f = E and E.f.tlm
if f then for k, o in ipairs(f.options) do if o == "Std" then f.value = k - 1 end end end
build()
ok(f and shown("Telem ratio: Std (auto)"), "LINK tile explains Std: " .. tostring((shown("Std"))))
ok(press("ELRS settings"), "ELRS settings list"); build()
local row
for _, o in ipairs(wgt.pick and wgt.pick.list or {}) do if o[2] == "tlm" then row = o end end
ok(row and row[3] == "Std (auto)", "settings list: Std (auto): " .. tostring(row and row[3]))
wgt.pick = nil; wgt.link.key, wgt.link.phase = "tlm", "pick"; build()
ok(find("Std (auto)"), "Telem ratio choices: Std (auto)")
wgt.link.phase = nil
-- VTX change: every button 36 px
local v, t = wgt.st.fc.vtx, wgt.vtxt
if v and v.kind == "analog" and t and t.ok then
  wgt.vtxUi = { phase = "pick", band = v.band, chan = v.channel, power = v.power, pit = v.pit }; build()
  for _, lab in ipairs({ t.bands[1].letter, "1", "Off", "On", "+ Save" }) do tall(lab, "VTX:") end
  wgt.vtxUi = nil
else ok(false, "demo analog VTX and its table read") end

-- 4. CRAFT > PIT: the steps as a picture in the box
wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "PIT"); build()
ok(not wgt.failed, "PIT draws " .. tostring(wgt.failed or ""))
for _ = 1, 3 do if shown("Video back") then break end; run(1) end
ok(shown("Pick a switch") and shown("Video off") and shown("Video back"), "PIT: three steps drawn")

-- 5. the quad's suggestions: the ones that don't fit open with a tap
wgt.etxOld = "2.11.0"; c.chg = "Rates Roll"
wgt.goSub("CRAFT", "QUAD"); build()
local n = #wgt.tipsForTest()
local more
for _, h in ipairs(hits()) do if type(h[7]) == "string" and string.match(h[7], "^%+%d+ more") then more = h end end
ok(n >= 3 and more, "+N more is a button (" .. n .. " suggestions)")
if more then
  more[5](); build()
  ok(wgt.craftView == "tips", "More: the rest open")
  ok(find("< Quad") and (find("Got it") or find("Change") or find("Apply")), "More: the rest with their buttons")
  press("< Quad"); build()
  ok(wgt.craftView == nil, "back to the quad")
end

-- 6. the rest of the touch targets >= 36 px: CRAFT > Quad Trends / Calibrate / Back, suggestions, Logs and pack summary headers
wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "QUAD"); wgt.craftView = nil; build()
tall("Trends", "Quad:"); tall("Calibrate", "Quad:")
wgt.craftView, wgt.tipFrom = "tips", 1; build()
tall("Not now", "suggestion:")
for k, t in ipairs(wgt.tipsForTest()) do if t[2] == "OK" then wgt.tipFrom = k end end
build(); tall("Got it", "suggestion:")
wgt.craftView = nil; build()
press("Trends"); build(); tall("Back", "Trends:")
wgt.craftView = "props"; build(); tall("Back", "Props:")
wgt.craftView = nil
wgt.goSub("CRAFT", "LOGS"); for _ = 1, 30 do run(1) end
local rows = wgt.logs.page(c.uid, 1, 2)
if rows and rows[2] then
  wgt.logRow = rows[2]; build()
  tall("< Logs", "log summary:"); tall("Older", "log summary:"); tall("Newer", "log summary:")
  wgt.logRow = nil
else ok(false, "demo logs") end
local scene = wgt.demo.summaryScene
wgt.demo.summaryScene = function() return true end
wgt.goSub("CRAFT", nil); wgt.goPage("FLY"); build()
tall("Close", "pack summary:"); tall("Pack #?", "pack summary:")
wgt.demo.summaryScene = scene

print(fails == 0 and "all ux2 tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
