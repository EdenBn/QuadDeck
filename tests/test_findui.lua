-- LINK > Find in the widget (demo module): a power change is backed up first, leaving Find puts it back
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local W, wgt = H.load({ Demo = 1 })
local function run(n) for _ = 1, n do H.now = H.now + 10; W.refresh(wgt, 0) end end
wgt.goPage("LINK"); run(40)                              -- the module is read
local E = wgt.elrs
ok(E and E.state == "done" and E.f.power and E.f.dyn, "demo module read (power + dynamic)")
local before = E.f.power.value
wgt.goSub("LINK", "FIND"); run(80)
ok(wgt.find.restore() ~= nil, "a change was backed up")
ok(E.f.power.value ~= before or E.f.dyn.value == 0, "Find changed the power or turned Dynamic off")
-- left with the radio's ARM switch on (the quad may fly): nothing is lowered; it waits, then puts back once off
local gov0 = getOutputValue
getOutputValue = function(n) return n == 4 and 1000 or 0 end
wgt.goPage("CRAFT"); run(60)
ok(wgt.find.restore() ~= nil and not wgt.findQ, "ARM switch on: ELRS left on search settings")
getOutputValue = gov0
run(60)                                                -- (demo FLY is armed: restore waits for disarm there)
ok(wgt.find.restore() == nil and not wgt.findQ, "leaving Find put ELRS back")
ok(E.f.power.value == before, "power back to " .. tostring(before) .. ", is " .. tostring(E.f.power.value))
ok(not wgt.failed, "no error " .. tostring(wgt.failed or ""))
-- the module stops answering while putting back: after 30 s on the bench it stops waiting, says so, keeps the backup
do
  wgt.goPage("LINK"); wgt.goSub("LINK", "FIND"); run(80)
  if wgt.find.restore() then
    local st0 = E.state
    wgt.goPage("CRAFT"); run(1)
    E.state = "reading"; local tk = E.tick; E.tick = function() end
    run(310)
    ok(not wgt.findQ and wgt.findMsg and string.find(wgt.findMsg, "Could not", 1, true) and wgt.find.restore() ~= nil,
      "module silent: gives up after 30 s, backup kept")
    E.tick = tk; E.state = st0; wgt.findMsg = nil; wgt.find.forget(); run(2)
  else ok(false, "second Find made no change to test with") end
end
-- Find with the link lost and the two antennas far apart: the hint line is text, never a boolean
do
  local Fd = wgt.find
  local s = Fd.step(H.now * 10, { link = false, armed = false, rss1 = -60, rss2 = -90 })
  ok(s.diversity == true and type(s.hint or "") == "string", "lost link: diversity flag stays a flag")
end
-- ELRS favorites: save the current settings into "Race", change them, apply "Race": every setting back, read back
wgt.goPage("LINK"); run(10)
local L = wgt.link
L.fav, L.phase = 1, "favsave"; wgt.dirty = true; run(1)
local saveBtn
for _, h in ipairs(wgt.hitsForTest and wgt.hitsForTest() or {}) do if h[7] == "Save" then saveBtn = h end end
ok(saveBtn, "save sheet has a Save button")
if saveBtn then saveBtn[5]() end
local fav = H.files["/WIDGETS/QuadDeck/crafts/elrsfav.txt"] or ""
ok(string.find(fav, "rate1=500Hz", 1, true) and string.find(fav, "power1=100", 1, true) and string.find(fav, "tlm1=Std", 1, true), "favorite saved by name: " .. fav)
E.set("rate", 9, H.now * 10); run(20)                     -- someone changed the rate meanwhile
ok(E.f.rate.value == 9, "rate changed to F1000")
-- the radio's ARM channel (CH5) on: ELRS's own "armed", even with no telemetry; nothing is sent
local gov = getOutputValue
getOutputValue = function(n) return n == 4 and 1000 or 0 end
L.fav, L.phase = 1, "fav"; wgt.dirty = true; run(1)
for _, h in ipairs(wgt.hitsForTest()) do if h[7] == "Apply" then h[5]() end end
run(10)
ok(L.phase == "result" and not L.ok and E.f.rate.value == 9, "CH5 on: favorite refused: " .. tostring(L.msg))
getOutputValue = gov
L.fav, L.phase = 1, "fav"; wgt.dirty = true; run(1)
local apply
for _, h in ipairs(wgt.hitsForTest()) do if h[7] == "Apply" then apply = h end end
ok(apply, "apply sheet offers Apply")
if apply then apply[5]() end
run(40)
ok(L.phase == "result" and L.ok and E.f.rate.value == 5, "favorite applied and read back: " .. tostring(L.msg) .. " rate " .. E.f.rate.value)

-- Digital PIT Mode: the checked write of one mode slot (demo FC), then Undo puts the slot back
wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "PIT"); run(5)
local function press(label)                 -- the topmost (last drawn) button with that label
  local hs = wgt.hitsForTest()
  for k = #hs, 1, -1 do if hs[k][7] == label then hs[k][5](); return true end end
end
wgt.pit.aux, wgt.pit.phase = 7, "confirm"; wgt.dirty = true; run(1)
ok(press("Write"), "confirm sheet has Write")
run(5)
ok(wgt.pit.phase == "result" and wgt.pit.ok, "PIT write saved and checked: " .. tostring(wgt.pit.msg))
local bak = H.files["/WIDGETS/QuadDeck/crafts/3A010203040506070809C902-bak-34.txt"]
ok(bak and string.find(bak, "slot=7", 1, true), "mode slots backed up first (slot 7)")
wgt.pit.phase = "undo"; wgt.dirty = true; run(1)
ok(press("Undo"), "undo sheet has Undo")
run(5)
ok(wgt.pit.phase == "result" and wgt.pit.ok, "undo checked: " .. tostring(wgt.pit.msg))

-- TUNE try before saving: Try writes without 250, Keep saves, a power cycle ends the trial
do
  wgt.goPage("TUNE"); wgt.goSub("TUNE", "RATES"); run(10)
  local tu = wgt.tune
  local b = tu.redit
  b[T and 1 or 1] = b[1] + 1; wgt.dirty = true; run(1)
  tu.phase, tu.at = "confirm", getTime(); wgt.dirty = true; run(1)
  ok(press("Try"), "confirm sheet offers Try")
  run(5)
  ok(tu.kind == "trying" and tu.trial and tu.trial.read == 111, "trying: " .. tostring(tu.msg))
  press("OK"); run(3)
  ok(press("Keep"), "strip offers Keep")
  run(5)
  ok(tu.kind == "saved" and not tu.trial, "kept and saved: " .. tostring(tu.msg))
end

-- a write that never went (no reply) leaves the last real backup alone, so Restore still undoes it
do
  local tu = wgt.tune
  wgt.goPage("TUNE"); wgt.goSub("TUNE", "RATES"); run(10)
  local f = "/WIDGETS/QuadDeck/crafts/" .. wgt.st.craft.uid .. "-bak-111.txt"
  local before = H.files[f]
  tu.redit[1] = tu.redit[1] + 2; wgt.dirty = true; run(1)
  tu.phase, tu.at = "confirm", getTime(); wgt.dirty = true; run(1)
  wgt.msp.fault = "noreply"
  press("Save to FC"); run(5)
  wgt.msp.fault = nil
  ok(not tu.ok, "no reply: not saved")
  ok(H.files[f] == before, "no reply: backup untouched")
  tu.phase = nil; for i = 1, #tu.redit do tu.redit[i] = tu.rates and tu.rates.bytes[i] or tu.redit[i] end
end

-- while values are being tried, other FC saves (PIT setup) wait: they would keep the tried values
do
  local tu = wgt.tune
  wgt.goPage("TUNE"); wgt.goSub("TUNE", "RATES"); run(10)
  tu.redit[1] = tu.redit[1] + 1; wgt.dirty = true; run(1)
  tu.phase, tu.at = "confirm", getTime(); wgt.dirty = true; run(1)
  press("Try"); run(5); press("OK"); run(3)
  ok(tu.trial, "trial running")
  wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "PIT"); run(5)
  wgt.pit.aux, wgt.pit.phase = 7, "confirm"; wgt.dirty = true; run(1)
  press("Write"); run(5)
  ok(wgt.pit.phase == "result" and not wgt.pit.ok and string.find(wgt.pit.msg or "", "trying", 1, true), "PIT save blocked in a trial: " .. tostring(wgt.pit.msg))
  wgt.pit.phase = nil
  wgt.goPage("TUNE"); wgt.goSub("TUNE", "RATES"); run(3)
  ok(press("Revert"), "strip offers Revert"); run(5)
  ok(not tu.trial, "reverted: " .. tostring(tu.msg))
  press("OK"); run(2)
end

-- TUNE > Profiles: a tap asks first (rule 1); only Switch writes
do
  local tu, s2 = wgt.tune, wgt.st.fc.status
  wgt.goPage("TUNE"); wgt.goSub("TUNE", "PROFILES"); run(5)
  local was = s2.rateProfile   -- press() takes the last drawn "2": the Rate Profile row
  local to = was == 2 and 3 or 2
  ok(press(tostring(to)), "profile button")
  run(3)
  ok(tu.phase == "pswitch" and wgt.st.fc.status.rateProfile == was, "tap opens the confirm, nothing switched yet")
  ok(press("Switch"), "confirm has Switch")
  run(8)
  ok(tu.kind == "saved" and wgt.st.fc.status.rateProfile == to, "switched and saved: " .. tostring(tu.msg))
end

-- TUNE > Rates: Rates Type picker (step 1), compare (step 2), confirm lists the type change (step 3);
-- Back puts the old values back. Throttle view edits Mid, listed in the confirm.
do
  local tu = wgt.tune
  wgt.goPage("TUNE"); wgt.goSub("TUNE", "RATES"); tu.phase = nil; run(10)
  local ty0 = tu.redit[23]
  local to = ty0 == 3 and "Betaflight" or "Actual"
  ok(press("Rates Type"), "Rates Type opens a picker"); run(1)
  ok(wgt.pick and press(to), "picker offers " .. to); run(30)
  ok(tu.phase == "compare" and not tu.conv and tu.redit[23] ~= ty0, "compare step after converting")
  ok(press("Back"), "compare has Back"); run(2)
  ok(tu.redit[23] == ty0 and not tu.phase, "Back keeps the old type")
  -- KISS: no conversion, Configurator's starting values at once, then the same compare and Back
  press("Rates Type"); run(1)
  ok(press("KISS"), "picker offers KISS"); run(2)
  ok(tu.phase == "compare" and tu.redit[23] == 2 and tu.redit[1] == 100 and tu.redit[3] == 70
    and string.find(tu.cmpHow or "", "starting values", 1, true), "KISS: starting values, compare")
  press("Back"); run(2)
  ok(tu.redit[23] == ty0 and not tu.phase, "Back from KISS: the old values")
  press("Rates Type"); run(1); press("KISS"); run(2)
  wgt.goPage("LINK"); run(2)
  ok(tu.redit[23] == ty0 and not tu.phase and not wgt.pick, "left TUNE in the compare step: old values back, nothing half open")
  wgt.goPage("TUNE"); wgt.goSub("TUNE", "RATES"); run(10)
  press("Rates Type"); run(1); press(to); run(30); press("Next"); run(1)
  ok(tu.phase == "confirm", "Next opens the confirm")
  local T = dofile("src/WIDGETS/QuadDeck/tune.lua")
  local l = T.changeLines(111, tu.rates.bytes, tu.redit)
  ok(l[1] and string.find(l[1], "Rates Type", 1, true), "confirm lists the type change: " .. tostring(l[1]))
  press("Cancel"); run(1)
  for i = 1, #tu.redit do tu.redit[i] = tu.rates.bytes[i] end
  ok(press("Throttle"), "Throttle view"); run(2)
  ok(press("-"), "Throttle Limit % - (last row)"); run(1)
  l = T.changeLines(111, tu.rates.bytes, tu.redit)
  ok(l[1] and string.find(l[1], "Throttle ", 1, true), "Throttle change listed: " .. tostring(l[1]))
  for i = 1, #tu.redit do tu.redit[i] = tu.rates.bytes[i] end
  press("Sticks"); run(2)
  ok(not wgt.failed, "no error " .. tostring(wgt.failed or ""))
end

-- CRAFT > Logs: the wheel past the last row scrolls one row; a finger slide up scrolls and opens nothing
do
  wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "LOGS"); wgt.logTop = 1; run(40)
  local function ev(e, ts) H.now = H.now + 10; W.refresh(wgt, e, ts) end
  for _ = 1, 40 do ev(EVT_VIRTUAL_NEXT) ; if (wgt.logTop or 1) > 1 then break end end
  ok((wgt.logTop or 1) == 2, "wheel past the last row scrolls one row: " .. tostring(wgt.logTop))
  run(3)
  local t0 = wgt.logTop
  -- as the radio sends them: SLIDE carries the place, BREAK comes from an empty slot (x = y = 0)
  ev(EVT_TOUCH_FIRST, { x = 200, y = 200 }); ev(EVT_TOUCH_SLIDE, { x = 200, y = 120, slideY = -80 })
  ev(EVT_TOUCH_BREAK, { x = 0, y = 0 }); ev(EVT_TOUCH_TAP, { x = 200, y = 120 })
  ok(wgt.logTop == t0 + 2 and not wgt.logRow, "slide up scrolls 2 rows, opens nothing: " .. tostring(wgt.logTop))
  run(3)
end

-- a plain tap on a sub-page: FIRST, BREAK at 0,0, TAP. "< Back" (top left) must not fire
do
  wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "LOGS"); run(5)
  local function ev(e, ts) H.now = H.now + 10; W.refresh(wgt, e, ts) end
  ev(EVT_TOUCH_FIRST, { x = 470, y = 150 }); ev(EVT_TOUCH_BREAK, { x = 0, y = 0 }); ev(EVT_TOUCH_TAP, { x = 470, y = 150 })
  run(3)
  ok(wgt.sub.CRAFT == "LOGS", "BREAK at 0,0 does not press Back: " .. tostring(wgt.sub.CRAFT))
end

-- a new craft is set up in steps (nothing written to the FC) and remembered at the end
do
  local st = wgt.st
  wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "QUAD"); run(5)
  wgt.cw = 1; wgt.dirty = true; run(2)                 -- (the demo craft is never new: open the steps directly)
  ok(press("Later"), "step 1 has Later"); run(1)
  ok(not wgt.cw, "Later closes")
  wgt.cw = 1; wgt.dirty = true; run(2)
  for _ = 1, 3 do press("Next"); run(1) end
  ok(press("Save craft"), "last step saves"); run(2)
  ok(not st.newCraft and not wgt.cw and not wgt.failed, "craft remembered, steps closed " .. tostring(wgt.failed or ""))
end
-- PIT test in steps: video off, then back on, marks the pad as tested
do
  local c = wgt.st.craft
  wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "PIT"); run(3)
  wgt.pit.phase = "test"; wgt.dirty = true; run(1)
  ok(press("Yes, it went off"), "step 2 answer"); run(1)
  ok(wgt.pit.phase == "back" and press("Yes, it's back"), "step 3 answer"); run(1)
  ok(c.pitOk == 1 and wgt.pit.ok, "pad marked tested")
  press("OK"); run(1)
end

-- LiHV: the craft says LiHV, the FC counts cells at 4.30 V: CRAFT offers 4.40, the checked write sets it
do
  local st = wgt.st
  st.craft.hv, st.craft.dHv, st.craft.chg, st.craft.hCap = "1", nil, nil, nil; wgt.etxOld = nil
  wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "QUAD"); wgt.dirty = true; run(2)
  ok(press("Change"), "LiHV tip offers Change")
  run(1)
  ok(wgt.hvJob and wgt.hvJob.phase == "confirm" and press("Write"), "LiHV confirm has Write")
  run(5)
  ok(wgt.hvJob and wgt.hvJob.ok, "Max Cell Voltage written and checked: " .. tostring(wgt.hvJob and wgt.hvJob.msg))
  local m = wgt.msp
  local got
  m.request(32, nil, function(b) got = b end)
  ok(got and got[2] == 44 and got[10] + got[11] * 256 == 440 and got[1] == 33 and got[3] == 35, "FC holds 4.40, min and warning kept")
  ok(H.files["/WIDGETS/QuadDeck/crafts/" .. st.craft.uid .. "-bak-32.txt"], "old battery config backed up")
end

-- voltage calibration reads the pack in 0.01 V steps (MSP 130), not telemetry's 0.1 V
do
  wgt.goPage("CRAFT"); run(5)
  wgt.cal = { phase = "pick" }; wgt.calRead(); run(10)
  ok(wgt.cal.v100 and math.abs(wgt.cal.v100 * 100 - math.floor(wgt.cal.v100 * 100 + 0.5)) < 1e-6 and wgt.cal.v100 > 3, "MSP 130 voltage: " .. tostring(wgt.cal.v100))
  wgt.cal = nil
end
-- a trial outlives a radio restart: the quad (still powered) runs the tried values, so the strip comes back
do
  local tu = wgt.tune
  wgt.goPage("TUNE"); wgt.goSub("TUNE", "RATES"); run(10)
  tu.redit[1] = tu.redit[1] + 3; wgt.dirty = true; run(1)
  tu.phase, tu.at = "confirm", getTime(); wgt.dirty = true; run(1)
  press("Try"); run(5); press("OK"); run(3)
  ok(tu.trial, "trial running before the restart")
  local W2, w2 = H.load({ Demo = 1 })
  w2.useMsp(wgt.msp)                                     -- the same quad, still powered
  w2.goPage("TUNE"); w2.goSub("TUNE", "RATES")
  for _ = 1, 40 do H.now = H.now + 10; W2.refresh(w2, 0) end
  ok(w2.tune.trial and w2.tune.trial.read == 111, "after a radio restart the trial is known again")
  wgt.goPage("TUNE"); wgt.goSub("TUNE", "RATES"); run(3); press("Revert"); run(5)
end
-- LINK, ELRS: two tiles. "Settings now" opens one setting; "Presets" has ready-made ones (power kept) and This quad
do
  wgt.goPage("LINK"); wgt.link.phase = nil; wgt.pick = nil; run(20)
  local E2 = wgt.elrs
  ok(press("ELRS settings") and wgt.pick and #wgt.pick.list == 3, "Settings tile: rate, power, telemetry"); run(1)
  ok(press("Packet rate") and wgt.link.phase == "pick" and wgt.link.key == "rate", "one setting opens its choices")
  wgt.link.phase = nil; run(2)
  ok(press("Presets") and wgt.pick and wgt.pick.list[2][1] == "Freestyle" and string.find(wgt.pick.list[2][3], "250Hz, power kept", 1, true),
    "Freestyle ready-made: " .. tostring(wgt.pick and wgt.pick.list[2][3]))
  local uid = wgt.st.craft and wgt.st.craft.uid
  ok(uid and wgt.pick.list[5] and wgt.pick.list[5][1] == wgt.st.craft.name and wgt.pick.list[5][4] and string.find(wgt.pick.list[5][3], "This quad only", 1, true), "the quad's own preset: its name, outlined, this quad only")
  run(1); press("Freestyle"); run(1)
  ok(wgt.link.phase == "fav", "a ready-made preset goes to its check sheet")
  local p0 = E2.f.power.value
  press("Apply"); run(40)
  ok(E2.f.rate.options[E2.f.rate.value + 1] == "250Hz" and E2.f.power.value == p0, "Freestyle: 250Hz, power kept")
  wgt.link.phase = nil; run(2)
  wgt.link.fav, wgt.link.phase = 5, "favsave"; wgt.dirty = true; run(1)
  press("Save"); run(2)
  local qf
  for k, v in pairs(H.files) do if string.find(k, uid .. "-elrs", 1, true) then qf = v end end
  ok(qf and string.find(qf, "rate=250Hz", 1, true), "This quad saved per craft: " .. tostring(qf))
  run(10); wgt.dirty = true; run(30)
  ok(press("Presets") and string.find(wgt.pick.list[5][3], "250Hz", 1, true), "This quad shows its values")
  wgt.pick = nil; wgt.link.phase = nil; run(2)
end
-- editing a preset: Freestyle's TX power set from the module's own list, saved for all quads, marked yours
do
  wgt.goPage("LINK"); wgt.link.phase = nil; wgt.pick = nil; run(5)
  wgt.link.fav, wgt.link.phase = 2, "fav"; wgt.dirty = true; run(1)
  ok(press("Edit") and wgt.link.phase == "favedit", "Edit opens the editor"); run(1)
  ok(press("TX power") and wgt.pick and wgt.pick.list[#wgt.pick.list][1] == "Keep yours", "power: the module's choices + Keep yours"); run(1)
  local pick
  for _, o in ipairs(wgt.pick.list) do if o[2] ~= "-" then pick = o end end
  press(pick[1]); run(1)
  ok(wgt.link.fedit.power == pick[2] and wgt.link.fedit.rate == "250Hz", "power set, rate as it was")
  press("Save"); run(2)
  local fav = H.files["/WIDGETS/QuadDeck/crafts/elrsfav.txt"] or ""
  ok(string.find(fav, "power2=" .. pick[2], 1, true) and string.find(fav, "m2=1", 1, true), "saved as yours: " .. fav)
  ok(press("Presets") and wgt.pick.list[2][4] and string.find(wgt.pick.list[2][3], "All quads", 1, true), "Freestyle now outlined, all quads")
  run(1); press("Custom"); run(1)
  ok(wgt.link.phase == "favedit" and wgt.link.fedit.rate ~= nil, "empty preset: the editor, filled with the settings now")
  wgt.link.phase = nil; wgt.pick = nil; run(2)
end
-- LINK still reading (here: the VTX table): the 6POS buttons run the loading look, then stop
do
  local Lt = wgt.lightsGetForTest()
  local cfg = wgt.ltCfg; cfg.on = true; wgt.ltCfg = Lt.config(cfg)
  wgt.goPage("LINK"); run(5)
  local keep = wgt.vtxt
  local pre = wgt.lightsPreForTest; wgt.lightsPreForTest = false    -- not in PREARM (it hides the loading look)
  wgt.vtxt = { bands = {}, powers = {}, left = 1 }; run(2)
  ok(Lt.ld ~= nil, "reading: buttons loading")
  wgt.lightsPreForTest = pre
  wgt.vtxt.ok = true; run(2)
  ok(Lt.ld == nil, "read: loading stops")
  wgt.vtxt = keep; cfg.on = false; wgt.ltCfg = Lt.config(cfg); run(2)
end
-- Telem Ratio Race: telemetry stops at arming, so the radio's ARM switch says "armed" (no writes, no auto screens)
do
  local E3 = wgt.elrs
  local t0 = E3.f.tlm.value
  E3.f.tlm.value = 9                                           -- "Race"
  local gov1 = getOutputValue
  getOutputValue = function(n) return n == 4 and 1000 or 0 end
  run(3)
  ok(wgt.inp.fm == "ARM" and wgt.inp.link, "Race telemetry + ARM switch on: given to the state as armed, link kept")
  getOutputValue = gov1; E3.f.tlm.value = t0; run(3)
end
-- no flight mode from the quad (no FM sensor, or the first frames after a radio restart) and ARM switch on: armed
do
  local di = wgt.demo.inputs
  wgt.demo.inputs = function(w) local t = di(w); t.fm = nil; return t end
  local gov1 = getOutputValue
  getOutputValue = function(n) return n == 4 and 1000 or 0 end
  run(2)
  ok(wgt.inp.fm == "ARM", "no FM + ARM switch on: given to the state as armed")
  getOutputValue = gov1; run(2)
  ok(wgt.inp.fm == nil, "no FM, ARM switch off: unknown, as before")
  wgt.demo.inputs = di; run(2)
end
-- a tab file missing on the SD card: says which, and restart goes back to FLY instead of failing again
do
  local ls = loadScript
  loadScript = function(p, ...) if string.find(p, "tab_switches", 1, true) then return nil end return ls(p, ...) end
  wgt.goPage("SWITCHES"); run(5)
  ok(string.find(tostring(wgt.failed), "tab_switches.lua is missing", 1, true), "missing tab file named: " .. tostring(wgt.failed))
  W.refresh(wgt, EVT_VIRTUAL_ENTER); run(10)
  ok(wgt.page == "FLY" and not wgt.failed, "ENTER: back on FLY, running")
  loadScript = ls
end
-- SWITCHES > Sim: the sim's ARM switch, set by flipping it; then it is what TXled shows as armed in a sim
do
  wgt.set.simUsed = 1
  wgt.goPage("SWITCHES"); wgt.goSub("SWITCHES", "SIM"); run(3)
  ok(press("Set sim ARM switch"), "Sim: Set sim ARM switch button")
  local gv = getValue
  run(2)                                          -- the first look: every switch's place now
  getValue = function(n) if n == "SF" then return 1024 end return gv(n) end
  run(2)
  ok(wgt.set.simArm == "SF2" and not wgt.ltPick, "SF flipped: Sim ARM is SF2: " .. tostring(wgt.set.simArm))
  run(3)
  ok(press("X ARM"), "Sim: clear the ARM switch")
  ok(wgt.set.simArm == nil, "cleared")
  getValue = gv
  wgt.goPage("FLY"); run(3)
end
-- a sim starts: asked once for the ARM switch, then a Reset switch; Skip remembers "none"
do
  wgt.set.simArm, wgt.set.simReset = nil, nil
  local gv = getValue
  local demo = wgt.demo; wgt.demo = nil              -- (the demo never runs a USB sim)
  local gm = model.getModule
  local function simOn(v) model.getModule = v and function() return { Type = 0 } end or gm; H.now = H.now + 300; run(3) end
  simOn(true)
  ok(wgt.simAsk == "arm", "asking for the ARM switch: " .. tostring(wgt.simAsk))
  getValue = function(n) if n == "SB" then return 1024 end return gv(n) end
  run(3)
  ok(wgt.set.simArm == "SB2" and wgt.simAsk == "reset", "SB flipped: ARM set, now Reset: " .. tostring(wgt.set.simArm) .. " " .. tostring(wgt.simAsk))
  run(2)
  ok(press("Skip"), "Skip the Reset switch")
  run(2)
  ok(wgt.set.simReset == "-" and not wgt.simAsk and not wgt.ltPick, "Reset skipped, not asked again")
  simOn(false); simOn(true)
  ok(not wgt.simAsk, "next sim start: nothing to ask")
  simOn(false); getValue = gv; wgt.demo = demo; run(3)
end
-- Find page: the three steps look different (done = check, now = accent, ahead = outlined) and a big arrow says
-- which way: up = closer, down = farther, none on the level; the line beside it says it in words
do
  local demo = wgt.demo
  H.made = {}
  wgt.goPage("LINK"); wgt.goSub("LINK", "FIND"); wgt.dirty = true; run(3)
  local made = H.made; H.made = nil
  local fs0 = wgt.findSt
  local function val(v) if type(v) == "function" then return v() end return v end
  local tri, labels = nil, {}
  for _, a in ipairs(made) do
    if type(a) == "table" then
      if type(a.pts) == "function" and a.x == nil then tri = tri or a end
      if a.text ~= nil then labels[#labels + 1] = a end
    end
  end
  local function shown(word) local _, say = wgt.find.cue(wgt.findSt); return say == word end
  local function tip(st) wgt.findSt = st; local p = val(tri and tri.pts); return p and p[1] and p[1][2], p and p[2][2] end
  ok(tri ~= nil, "Find has a direction arrow")
  if tri then
    local ty, by = tip({ stage = "closing", pathLoss = 90, trend = "warmer" })
    ok(ty and by and ty < by, "closer: the arrow points up")
    ok(shown("Closer: keep going"), "closer: says Closer: keep going")
    ty, by = tip({ stage = "closing", pathLoss = 95, trend = "colder" })
    ok(ty and by and ty > by, "farther: the arrow points down")
    ok(shown("Farther: turn back"), "farther: says Farther: turn back")
    ty = tip({ stage = "closing", pathLoss = 95 })
    ok(ty and ty < 0, "level: no arrow")
    ok(shown("Try another way"), "level: says try another way")
    tip({ stage = "finding" })
    ok(shown("No link yet"), "no link: says Waiting for a link")
  end
  local function drawn(word) for _, a in ipairs(labels) do if a.text == word then return true end end end
  ok(drawn("Find link") and drawn("Get closer") and drawn("Pinpoint"), "the three numbered steps")
  -- each step's name fits its chip with a margin (small font ~6 px a letter: "Get closer" ~58 px on the radio)
  local chips = {}
  for _, m in ipairs(made) do if type(m) == "table" and m.h == 28 and m.y == 8 and m.filled ~= false then chips[#chips + 1] = m end end
  for _, m in ipairs(made) do
    if type(m) == "table" and (m.text == "Find link" or m.text == "Get closer" or m.text == "Pinpoint") then
      local c
      for _, b in ipairs(chips) do if m.x > b.x and m.x < b.x + b.w then c = b end end
      local need = 6 * #m.text
      ok(c and m.w >= need and c.x + c.w - m.x >= need + 6 and c.x + c.w <= 480,
        m.text .. " fits its step chip with a margin (room " .. (c and (c.x + c.w - m.x) or -1) .. " px, needs " .. (need + 6) .. ")")
    end
  end
  wgt.findSt = fs0; wgt.demo = demo
end
print(fails == 0 and "all find-ui tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
