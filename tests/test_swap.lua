-- A different quad plugged in while TUNE holds values read (or edited) for the last one: they are dropped,
-- so a Save can never send one quad's rates to another
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local W, wgt = H.load({})
local function run(n) for _ = 1, n do H.now = H.now + 10; W.refresh(wgt, 0) end end
wgt.goPage("TUNE"); run(2)
wgt.st.fc.uid = { uid = "AAAA" }; run(1)            -- as P.uid gives it: a new table on every connect
wgt.tune.redit, wgt.tune.rates, wgt.tune.phase = { 1, 2, 3 }, { bytes = { 1, 2, 3 } }, "confirm"
run(1)
ok(wgt.tune.redit, "same quad: edits kept")
wgt.st.fc.uid = { uid = "AAAA" }; run(1)             -- the same quad reconnects: a new table, the same UID
ok(wgt.tune.redit and wgt.tune.phase == "confirm", "same quad reconnected: edits (and a trial) kept")
wgt.st.fc.uid = { uid = "BBBB" }; run(1)
ok(not wgt.tune.redit and not wgt.tune.rates and not wgt.tune.phase, "other quad: last quad's values and confirm dropped")
-- another quad (and so another battery) on the bench: LOW and LAND warn again
wgt.st.craft = { uid = "AAAA", name = "A" }; run(1)
wgt.alerts.packLow = true
wgt.st.craft = { uid = "AAAA", name = "A" }; run(1)
ok(wgt.alerts.packLow, "same quad: the pack's warning state kept")
wgt.st.craft = { uid = "BBBB", name = "B" }; run(1)
ok(not wgt.alerts.packLow, "other quad: LOW warns again")
print(fails == 0 and "all swap tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
