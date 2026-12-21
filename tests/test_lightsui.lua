-- CRAFT > Lights in the widget: turning on pauses the model's RGB LED line (saved first), a switch is picked by
-- flipping it, a look is edited and saved, turning off puts the LED line back
local H = dofile("tests/harness.lua")
FUNC_SET_SCREEN = FUNC_SET_SCREEN or 40
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local sf = { [0] = { func = 0, active = 1 }, { func = FUNC_SET_SCREEN and FUNC_SET_SCREEN + 2 or 99, active = 1 } }
model.getCustomFunction = function(i) local c = sf[i]; return c and { func = c.func, active = c.active } end
model.setCustomFunction = function(i, c) sf[i] = { func = c.func, active = c.active } end
local leds, sw = {}, { SA = -1024 }
setRGBLedColor = function(i, r, g, b) leds[i] = { r, g, b }; return true end
local realGet = getValue
getValue = function(n) if sw[n] then return sw[n] end; return realGet(n) end
local W, wgt = H.load({})
-- a frame each; a rebuild right after another waits a frame for the LEDs (lights on): that frame is not counted
-- (on the radio a tap comes with its event and builds at once; here a press calls the button straight)
local function run(n)
  for _ = 1, n do
    local b = wgt.builtAt
    H.now = H.now + 10; W.refresh(wgt, 0)
    if wgt.dirty and wgt.builtAt == b then H.now = H.now + 10; W.refresh(wgt, 0) end
  end
end
local function press(label)
  local hs = wgt.hitsForTest()
  for k = #hs, 1, -1 do if hs[k][7] == label then hs[k][5](); return true end end
end
wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "LIGHTS"); run(3)
ok(not wgt.failed, "Lights page draws: " .. tostring(wgt.failed or ""))
ok(press("TXled on/off"), "Turn on button")
run(1)
ok(press("Turn on"), "confirm sheet")
run(8)
ok(wgt.ltCfg.on, "Lights on")
ok(sf[1].active == 0 and sf[0].active == 1, "only the RGB LED line paused")
ok(string.find(H.files["/WIDGETS/QuadDeck/lightsf.txt"] or "", "|1\n$"), "paused line saved first")
ok(next(leds) ~= nil, "LEDs driven")
-- the harness date (Dec 12 2026) is Hanukkah: its show plays, one bar offers Keep / Turn off; off is kept for the season
ok(not wgt.ssn and not wgt.lt.ssn, "seasons: off by default")
wgt.ltCfg.seasons = "xmas"; wgt.ltBoot = nil; run(3)
ok(not wgt.ssn, "seasons: Christmas only, not on Hanukkah")
wgt.ltCfg.seasons = "all"; wgt.ltBoot = nil; run(3)
ok(wgt.ssn and wgt.ssn.n == "hanukkah" and wgt.lt.ssn == "hanukkah", "season: Hanukkah show on the ground")
ok(press("Turn off"), "season bar: Turn off"); run(2)
ok(not wgt.ssn and not wgt.lt.ssn and wgt.set.ssnOff == "hanukkah2026", "season off for this season, saved")
ok(press("Looks"), "Looks page"); run(1)
ok(press("+ Switch"), "+ Switch")
run(2); sw.SA = 1024; run(2)
ok(wgt.ltEdit and wgt.ltEdit.sw == "SA2", "flipped SA picked: " .. tostring(wgt.ltEdit and wgt.ltEdit.sw))
run(1)
-- a 6POS group: SW1 goes off and SW3 goes on in the same moment; the one going on is picked
do
  local keep = wgt.ltEdit
  sw.SW1, sw.SW3 = 1024, -1024; run(2)
  wgt.ltEdit = nil; wgt.dirty = true; run(2); press("+ Switch"); run(2)
  sw.SW1, sw.SW3 = -1024, 1024; run(2)
  ok(wgt.ltEdit and wgt.ltEdit.sw == "SW32", "group press: the button going on: " .. tostring(wgt.ltEdit and wgt.ltEdit.sw))
  sw.SW1, sw.SW3 = nil, nil; wgt.ltEdit = keep; wgt.dirty = true; run(1)
end
ok(press("Police"), "effect buttons")
ok(press("Done"), "Done")
run(2)
ok(#wgt.ltCfg.switches == 1 and wgt.ltCfg.switches[1].look.effect == "police", "switch look saved")
ok(string.find(H.files["/WIDGETS/QuadDeck/lights.txt"] or "", "s1.sw=SA2", 1, true), "written to lights.txt")
-- Remove: red, and it takes a second tap (it can't be undone)
do
  local keep = wgt.ltCfg.switches[1]
  wgt.ltEdit = nil; wgt.ltView = "looks"; wgt.dirty = true; run(1)
  local hs, lab = wgt.hitsForTest()
  for _, h in ipairs(hs) do if type(h[7]) == "string" and h[7]:sub(1, 3) == "SA " then lab = h[7] end end
  ok(lab and press(lab), "switch look opens: " .. tostring(lab)); run(1)
  ok(press("Remove"), "Remove shown"); run(1)
  ok(#wgt.ltCfg.switches == 1 and wgt.ltEdit, "one tap: nothing removed yet")
  ok(press("Tap again"), "second tap asked"); run(1)
  ok(#wgt.ltCfg.switches == 0 and not wgt.ltEdit, "second tap: removed")
  wgt.ltCfg.switches[1] = keep; wgt.lightsSaveForTest(wgt.ltCfg); wgt.dirty = true; run(1)
end
-- an In flight choice plays on the ground at once (8 s); picking your own look opens its editor
do
  press("< TXled"); run(1)
  ok(press("In flight"), "In flight picker"); run(1)
  ok(press("Rainbow"), "pick Rainbow"); run(1)
  ok(wgt.ltTry and wgt.lt.tr, "Rainbow plays on the ground now")
  run(900)
  ok(not wgt.ltTry, "and stops after 8 s")
  press("In flight"); run(1); ok(press("Armed look"), "pick Armed look"); run(1)
  ok(wgt.ltEdit and wgt.ltEdit.key == "armed", "Armed look: its editor opens at once")
  press("< TXled"); run(1)
end
ok(press("Settings"), "TXled, then Settings"); run(1)
-- Feedback lights: a picker, off and back on (false must stay false, not fall back to the default)
ok(press("Event flashes"), "Event flashes picker opens"); run(1)
ok(wgt.pick and press("Off"), "pick: off"); run(1)
ok(wgt.ltCfg.fb == false and string.find(H.files["/WIDGETS/QuadDeck/lights.txt"] or "", "fb=0", 1, true), "feedback off saved")
press("Event flashes"); run(1); press("On"); run(1)
ok(wgt.ltCfg.fb == true, "feedback on again")
-- 6POS buttons: a picker, then All six: the pressed one lit and the others dim
ok(press("6POS buttons used"), "6POS picker opens"); run(1)
ok(wgt.pick and press("All six"), "pick: all six"); run(1)
ok(wgt.ltCfg.buttons == "all" and not wgt.pick, "buttons = all, picker closed")
-- on the radio a button set as a switch refuses setRGBLedColor: its colour goes as the switch's override.
-- SW1-SW3 are switches here, SW4-SW6 are set to None (never "on")
local cfs = {}
setRGBLedColor = function(i, r, g, b) if i >= 20 and i <= 22 then return false end; leds[i] = { r, g, b }; return true end
setCFSLedColor = function(n, r, g, b) cfs[n] = r and { r, g, b } or nil end
local function sum(c) c = c or { 0, 0, 0 }; return c[1] + c[2] + c[3] end
sw.SA = -1024                                            -- the police switch look off: a steady look to compare
sw.SW2 = 1024; sw.SW5 = 1024; run(30)
ok(sum(cfs.SW2) > 3 * sum(cfs.SW1) and sum(cfs.SW1) > 0, "switch SW2 on: lit by override, SW1 dim")
ok(sum(leds[24]) == sum(leds[23]), "SW5 has no switch use: never 'on', same as SW4")
sw.SW2, sw.SW3 = -1024, 1024; run(30)
ok(sum(cfs.SW3) > 3 * sum(cfs.SW2), "SW3 on now, SW2 dim")
-- SW5 made a switch in the radio menu while running: within ~5 s it is seen (EdgeTX refuses it now)
setRGBLedColor = function(i, r, g, b) if (i >= 20 and i <= 22) or i == 24 then return false end; leds[i] = { r, g, b }; return true end
sw.SW5 = 1024; run(600)
ok(wgt.ltInUse[5] and sum(cfs.SW5) >= sum(cfs.SW2), "SW5 turned into a switch: noticed, lit as on")
press("< TXled"); run(1)
ok(press("TXled on/off"), "turn off")
run(8)                                                   -- the engine steps at most 20 times a second
ok(not wgt.ltCfg.on and sf[1].active == 1, "LED line back on")
ok(next(cfs) == nil, "overrides cancelled: the model's own button colours are back")
ok((H.files["/WIDGETS/QuadDeck/lightsf.txt"] or "") == "", "restore file emptied")
-- two models: each keeps its own paused line; turning off on model B never touches model A's
do
  local name = "A"
  model.getInfo = function() return { name = name } end
  sf[1].active = 1
  press("TXled on/off"); run(1); press("Turn on"); run(4)
  ok(sf[1].active == 0, "model A: LED line paused")
  name = "B"; press("TXled on/off"); run(2)
  ok(sf[1].active == 0 and string.find(H.files["/WIDGETS/QuadDeck/lightsf.txt"] or "", "A|1", 1, true), "off on model B leaves A's record")
  name = "A"; press("TXled on/off"); run(1); press("Turn on"); run(2); press("TXled on/off"); run(2)
  ok(sf[1].active == 1, "back on model A: its LED line is put back")
end
-- a model with no LED line of its own: off goes dark, not frozen on the last colour
do
  local name = "C"
  model.getInfo = function() return { name = name } end
  local keep = sf[1].func; sf[1].func = 0
  setRGBLedColor = function(i, r, g, b) leds[i] = { r, g, b }; return true end   -- no button set as a switch here
  LED_STRIP_LENGTH = LED_STRIP_LENGTH or 40
  press("TXled on/off"); run(1); press("Turn on"); run(8)
  press("TXled on/off"); run(2)
  local lit = false
  for _, c in pairs(leds) do if c[1] + c[2] + c[3] > 0 then lit = true end end
  ok(not wgt.ltCfg.on and not lit, "no LED line: off = dark")
  sf[1].func = keep
end
-- a theme show runs while TXled is open (well past the old 6 s) and stops when you leave it
do
  wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "LIGHTS"); run(3)
  wgt.ltShowUntil = true; wgt.lt.preview(wgt.lt.themes[1].disarmed)
  run(1500)
  ok(wgt.lt.pv and wgt.lt.pv.show == "xmas", "theme show still on after 15 s on TXled")
  wgt.goPage("FLY"); run(3)
  ok(not wgt.lt.pv and not wgt.ltShowUntil, "theme show ends when TXled closes")
end
-- one quad with its own looks: saved in its own file, the radio's looks back for another quad
do
  local c = { uid = "3A0102030405060708090A0B", name = "AIR75" }
  wgt.st.craft = c
  wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "LIGHTS"); run(2)
  ok(press("AIR75 only"), "Looks for: AIR75 only")
  local f = "/WIDGETS/QuadDeck/crafts/" .. c.uid .. "-lt.txt"
  ok(c.ltOwn == "1" and H.files[f], "own looks file written")
  local before = H.files["/WIDGETS/QuadDeck/lights.txt"]
  local cfg = wgt.ltCfg; cfg.disarmed.color = { 1, 2, 3 }; wgt.lightsSaveForTest(cfg)
  ok(H.files["/WIDGETS/QuadDeck/lights.txt"] == before and string.find(H.files[f], "1,2,3"), "a change goes to the quad's file only")
  local on = wgt.ltCfg.on
  wgt.st.craft = { uid = "3A0102030405060708090A0C", name = "OTHER" }; run(2)
  ok(wgt.ltCfg.disarmed.color[1] ~= 1 and wgt.ltCfg.on == on, "another quad: the radio's looks, on / off unchanged")
  wgt.st.craft = c; run(2)
  ok(wgt.ltCfg.disarmed.color[1] == 1, "back to the quad: its own looks")
  -- a quad connects while a TXled picker is open: the pick goes into the looks in use now (the new quad's),
  -- not the table the page was drawn with (that would save the old looks over the new quad's)
  local function pickAcross(open, choice, key, want)
    wgt.st.craft = { uid = "3A0102030405060708090A0C", name = "OTHER" }; run(2)
    open(); run(1)
    ok(wgt.pick, "picker open for " .. key)
    wgt.st.craft = c; run(2)                            -- AIR75 connects: its own looks (disarmed colour 1,2,3)
    ok(press(choice), "pick " .. choice); run(1)
    ok(wgt.ltCfg[key] == want and wgt.ltCfg.disarmed.color[1] == 1 and string.find(H.files[f], "1,2,3"),
      key .. " picked across a quad change: AIR75's looks kept (disarmed " .. tostring(wgt.ltCfg.disarmed.color[1]) .. ")")
  end
  wgt.ltView = "settings"
  pickAcross(function() press("Event flashes") end, "Off", "fb", false)
  wgt.ltView = nil
  pickAcross(function() press("On the ground") end, "Police", "ground", "police")
  wgt.st.craft = c; run(2)
end
-- a profile change seen in STATUS_EX: the "done" flash once; the first reading after a connect is not a change
do
  local st = wgt.st
  local was = { link = st.link, armed = st.armed, status = st.fc.status }
  local upd = st.update; st.update = function() end         -- hold the link up (no telemetry in the harness)
  st.link, st.armed, st.fc.status = "up", false, { pidProfile = 1, rateProfile = 1 }
  wgt.lt.fl = nil; run(30)
  ok(not wgt.lt.fl, "profile: first reading, no flash")
  st.fc.status = { pidProfile = 2, rateProfile = 1 }; run(30)
  ok(wgt.lt.fl and wgt.lt.fl.ok == true, "profile changed: the done flash")
  wgt.lt.fl = nil; st.armed = true; st.fc.status = { pidProfile = 3, rateProfile = 1 }; run(30)
  ok(not wgt.lt.fl, "profile: never while armed")
  st.link, st.armed, st.fc.status, st.update = was.link, was.armed, was.status, upd
end
if fails > 0 then print(fails .. " failed"); os.exit(1) end
print("all lights-ui tests passed")
