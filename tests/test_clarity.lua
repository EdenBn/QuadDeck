-- Which one is current must be plain at a glance (the Find lesson): the picked choice in accent, a changed value in
-- accent as the steppers, a switch just moved marked with a bar, not only a slightly lighter grey
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local W, wgt = H.load({ Demo = 1 })
local function run(n) for _ = 1, n do H.now = H.now + 10; W.refresh(wgt, 0) end end
local ACCENT = lcd.RGB(243, 191, 45)
local function val(v) if type(v) == "function" then return v() end return v end
local function build(f) H.made = {}; f(); wgt.dirty = true; run(12); local m = H.made; H.made = nil; return m end

-- CRAFT > PIT with two USER modes: the picked one is in accent, the other not
do
  local fc = wgt.st.fc                       -- the demo FC's own lists (built again each tick from the same tables)
  local ids, names = fc.boxIds, fc.boxNames
  ids[#ids + 1], names[#names + 1] = 41, "USER2"
  wgt.pit.pick = 2
  local made = build(function() wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "PIT") end)
  local col = {}
  for _, a in ipairs(made) do if type(a) == "table" and (a.text == "VTX PWR" or a.text == "USER2") then col[a.text] = val(a.color) end end
  ok(col.USER2 == ACCENT and col["VTX PWR"] and col["VTX PWR"] ~= ACCENT, "PIT: the picked USER mode in accent (USER1 "
    .. tostring(col["VTX PWR"]) .. ", USER2 " .. tostring(col.USER2) .. ")")
  ids[#ids], names[#names], wgt.pit.pick = nil, nil, nil
end

-- TUNE > Rates: a value changed from the FC's turns accent, as on PIDs, Filters and Throttle
do
  build(function() wgt.goPage("TUNE"); wgt.goSub("TUNE", "RATES") end)
  local tu = wgt.tune
  local function accents() local n = 0
    for _, l in ipairs(wgt.liveForTest()) do if l[2] == "color" and l[3]() == ACCENT then n = n + 1 end end
    return n end
  local before = accents()
  tu.redit[1] = tu.redit[1] + 1
  local after = accents()
  ok(after == before + 2, "Rates grid: the changed value turns accent, with Save (" -- (before: Save only)
    .. before .. " > " .. after .. ")")
  tu.redit[1] = tu.redit[1] - 1
end

-- SWITCHES: the row of a switch just moved gets an accent bar (Modes; Radio switches draws it the same way)
do
  local function bars(m) local n = 0
    for _, a in ipairs(m) do if type(a) == "table" and a.w == 4 and a.color == ACCENT then n = n + 1 end end
    return n end
  local m1 = build(function() wgt.goPage("SWITCHES"); wgt.goSub("SWITCHES", "MODES") end)
  ok(#(wgt.st.fc.ranges or {}) > 0 and bars(m1) >= #wgt.st.fc.ranges - 1, "Modes: a moved-switch bar per row (" .. bars(m1) .. ")")
end
-- Rates Type picked after the FC was read again (a save, a link back: tu.redit is a new table): the change goes
-- into the values being edited, so the compare step shows it instead of "Working out the same feel..." for ever
do
  local function press(label)
    local hs = wgt.hitsForTest()
    for k = #hs, 1, -1 do if hs[k][7] == label then hs[k][5](); return true end end
  end
  local tu = wgt.tune
  wgt.goPage("TUNE"); wgt.goSub("TUNE", "RATES"); tu.phase = nil; run(10)
  local ty0 = tu.redit[23]
  ok(press("Rates Type"), "Rates Type opens a picker"); run(1)
  tu.redit = { table.unpack(tu.redit) }                 -- as tuneRead does when the FC is read again
  ok(press("KISS"), "picker offers KISS"); run(30)
  ok(tu.phase == "compare" and tu.redit[23] == 2 and not tu.conv, "KISS after a re-read: the edited values are KISS (type "
    .. tostring(tu.redit[23]) .. ")")
  ok(press("Back"), "compare has Back"); run(2)
  ok(tu.redit[23] == ty0 and not tu.phase, "Back: the old type again")
  -- the same-feel conversion (Actual <> Betaflight) after a re-read
  press("Rates Type"); run(1)
  tu.redit = { table.unpack(tu.redit) }
  press(ty0 == 3 and "Betaflight" or "Actual"); run(40)
  ok(tu.phase == "compare" and tu.redit[23] ~= ty0 and not tu.conv, "same feel after a re-read: converted (type " .. tostring(tu.redit[23]) .. ")")
  press("Back"); run(2)
end
ok(not wgt.failed, "no error " .. tostring(wgt.failed or ""))
print(fails == 0 and "all clarity tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
