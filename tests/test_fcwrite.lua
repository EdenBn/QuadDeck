-- FC writes from stale data (demo FC): a trial blocks other writes, a write re-reads first, PIT Undo checks the slot,
-- a lost profile-switch reply is read back, TUNE reads again after the link comes back, a trial belongs to its quad
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local W, wgt = H.load({ Demo = 1 })
local function run(n) for _ = 1, n do H.now = H.now + 10; W.refresh(wgt, 0) end end
local function press(label)
  local hs = wgt.hitsForTest()
  for k = #hs, 1, -1 do if hs[k][7] == label then hs[k][5](); return true end end
end
local m = wgt.msp
local sent, req = {}, m.request
local function spy(cmd, pl, cb, w) sent[#sent + 1] = cmd; return req(cmd, pl, cb, w) end
m.request = spy
local function saw(cmd) for _, c in ipairs(sent) do if c == cmd then return true end end end
local function fcRates() local r; req(111, nil, function(b) r = b end); return r end
local tu = wgt.tune
local function try1()
  tu.redit[1] = tu.redit[1] + 1; wgt.dirty = true; run(1)
  tu.phase, tu.at = "confirm", getTime(); wgt.dirty = true; run(1)
  press("Try"); run(5); press("OK"); run(2)
end

-- #11 a History Restore while values are being tried: refused, no EEPROM save, the pre-trial backup kept
wgt.goPage("TUNE"); wgt.goSub("TUNE", "RATES"); run(10)
try1()
ok(tu.trial, "trial running")
local f = "/WIDGETS/QuadDeck/crafts/" .. wgt.st.craft.uid .. "-bak-111.txt"
local bak0 = H.files[f]
wgt.goSub("TUNE", "HISTORY"); run(3)
ok(press("Restore"), "History offers Restore"); run(1)
sent = {}
ok(tu.phase == "confirm" and press("Restore"), "restore confirm"); run(5)
ok(not tu.ok and string.find(tu.msg or "", "trying", 1, true), "restore in a trial refused: " .. tostring(tu.msg))
ok(not saw(250) and not saw(204), "nothing written or saved in a trial")
ok(H.files[f] == bak0, "pre-trial backup kept")
tu.phase = nil
wgt.goSub("TUNE", "RATES"); run(3)
press("Revert"); run(5); press("OK"); run(2)
ok(not tu.trial, "reverted")

-- #13 the FC changed after TUNE read it (Configurator, another radio): Save writes nothing
wgt.goPage("LINK"); run(2); wgt.goPage("TUNE"); wgt.goSub("TUNE", "RATES"); run(10)
tu.redit[1] = tu.redit[1] + 1; wgt.dirty = true; run(1)
local fc = fcRates(); fc[3] = fc[3] + 5; req(204, fc, function() end)
tu.phase, tu.at = "confirm", getTime(); wgt.dirty = true; run(1)
sent = {}
press("Save to FC"); run(5)
ok(not tu.ok and string.find(tu.msg or "", "Changed on the FC", 1, true), "stale save refused: " .. tostring(tu.msg))
ok(not saw(204) and fcRates()[3] == fc[3], "FC values left as they were")
run(5)
ok(tu.rates and tu.rates.bytes[3] == fc[3], "TUNE shows the FC's values again")
tu.phase = nil

-- #13 link lost and back on TUNE: read again (the FC may have been changed or swapped meanwhile); edits kept if not
local ds, down = wgt.demo.state, false
wgt.demo.state = function(w) ds(w); if down then w.st.link = "lost" end end
run(3)
down = true; run(3)
fc = fcRates(); fc[3] = fc[3] + 5; req(204, fc, function() end)
down = false; run(10)
ok(tu.rates and tu.rates.bytes[3] == fc[3], "link back: TUNE read again (" .. tostring(tu.rates and tu.rates.bytes[3]) .. ")")
tu.redit[1] = tu.redit[1] + 1
local e1 = tu.redit[1]
down = true; run(3); down = false; run(10)
ok(tu.redit[1] == e1, "link back, FC unchanged: the edit stays")
tu.redit[1] = tu.rates.bytes[1]
wgt.demo.state = ds

-- #14 the profile switch reply is lost but the FC switched: read back, saved, not "refused"
do
  wgt.goSub("TUNE", "PROFILES"); run(5)
  local to = wgt.st.fc.status.rateProfile == 2 and 3 or 2
  m.request = function(cmd, pl, cb, w)
    if cmd == 210 then req(cmd, pl, function() end, w); return cb(nil, "timeout") end
    return spy(cmd, pl, cb, w)
  end
  press(tostring(to)); run(2); press("Switch"); run(8)
  ok(tu.kind == "saved" and wgt.st.fc.status.rateProfile == to, "lost reply, switched: saved (" .. tostring(tu.msg) .. ")")
  tu.phase = nil; run(2)
  local back = wgt.st.fc.status.rateProfile == 2 and 3 or 2
  m.request = function(cmd, pl, cb, w) if cmd == 210 then return cb(nil, "timeout") end return spy(cmd, pl, cb, w) end
  sent = {}
  press(tostring(back)); run(2); press("Switch"); run(8)
  ok(tu.kind == "none" and not string.find(tu.msg or "", "refused", 1, true) and not saw(250), "lost and not switched: nothing changed (" .. tostring(tu.msg) .. ")")
  m.request = spy
  tu.phase = nil
end

-- a trial belongs to its quad: another quad on the link is not offered Revert (A's old values) and is not blocked
do
  wgt.goPage("LINK"); run(2); wgt.goPage("TUNE"); wgt.goSub("TUNE", "RATES"); run(10)
  try1()
  ok(tu.trial and tu.trial.uid == wgt.st.craft.uid, "trial knows its quad")
  local a = wgt.st.craft
  local b = {}; for k, v in pairs(a) do b[k] = v end; b.uid = "B0B0B0B0B0B0B0B0B0B0B0B0"
  wgt.st.craft = b; wgt.dirty = true; run(3)
  ok(not press("Keep") and not press("Try"), "other quad: no Keep / Revert strip for A's trial, editing open")
  wgt.st.craft = a; wgt.dirty = true; run(3)
  press("Revert"); run(5); press("OK"); run(2)
  ok(not tu.trial, "back on A: reverted")
end

-- #12 PIT Undo after the slot was changed in Betaflight: refused; untouched: put back
wgt.goPage("CRAFT"); wgt.goSub("CRAFT", "PIT"); run(5)
local function slot34(s) local r; req(34, nil, function(b) r = b end); return { r[s * 4 + 1], r[s * 4 + 2], r[s * 4 + 3], r[s * 4 + 4] } end
wgt.pit.aux, wgt.pit.phase = 7, "confirm"; wgt.dirty = true; run(1)
press("Write"); run(5)
ok(wgt.pit.ok, "PIT written: " .. tostring(wgt.pit.msg))
req(35, { 7, 13, 2, 10, 20 }, function() end)                 -- someone used slot 7 for another mode since
wgt.pit.phase = "undo"; wgt.dirty = true; run(1)
press("Undo"); run(5)
local s7 = slot34(7)
ok(not wgt.pit.ok and string.find(wgt.pit.msg or "", "Changed in Betaflight", 1, true), "undo of a changed slot refused: " .. tostring(wgt.pit.msg))
ok(s7[1] == 13 and s7[2] == 2, "the other mode left in slot 7")
req(35, { 7, 0, 0, 0, 0 }, function() end)
wgt.pit.aux, wgt.pit.phase = 7, "confirm"; wgt.dirty = true; run(1)
press("Write"); run(5)
wgt.pit.phase = "undo"; wgt.dirty = true; run(1)
press("Undo"); run(5)
ok(wgt.pit.ok and slot34(7)[1] == 0, "untouched slot: put back (" .. tostring(wgt.pit.msg) .. ")")

ok(not wgt.failed, "no error " .. tostring(wgt.failed or ""))
print(fails == 0 and "all fc-write tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
