-- A real flight (Demo off): 25 min armed, land, wait. The landing writes the log over several ticks and no
-- refresh goes over the budget; the pack is counted once.
bit32 = { band = function(a, b) return a & b end, bor = function(a,b) return a | b end, bxor = function(a, b) return a ~ b end, rshift=function(a,n) return a>>n end, lshift=function(a,n) return (a<<n)&0xffffffff end }
local H = dofile("tests/harness.lua")
local V = { RQly = 0, FM = "ACRO*", RxBt = 16.4, Curr = 0, Capa = 0, ["1RSS"] = -60, thr = -1024 }
local ids, names = {}, {}
function getFieldInfo(n) if not ids[n] then names[#names+1]=n; ids[n]=#names end; return { id = ids[n], name = n } end
function getSourceValue(id) local n = names[id]; local v = V[n]; if v == nil then return 0, true end; return v, true end
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local W, wgt = H.load({ Demo = 0 })
wgt.st.craft = { uid = "ABCD", name = "Q5" }; wgt.st.newCraft = false
local function run(sec)
  local worst = 0
  for _ = 1, sec * 10 do H.now = H.now + 10
    local n = H.count(W.refresh, wgt, 0, nil); if n > worst then worst = n end
    if wgt.failed then print("FAILED", wgt.failed) os.exit(1) end
  end
  return worst
end
V.RQly = 100; run(5)
V.FM = "ACRO"; V.Curr = 20; V.thr = 0
for s = 1, 1500 do V.Capa = s; V.RxBt = 16.4 - s * 0.002; run(1) end
V.FM = "ACRO*"; V.Curr = 0
local w = run(40)
local c = wgt.st.craft
ok(w <= 12000, "landing frames stay under 12000: " .. w)
ok(H.files["/WIDGETS/QuadDeck/logs/ABCD.idx"] and wgt.logged, "log line written")
ok(c.hTime == "1500" and tonumber(c.dayN) == 1, "pack counted once: " .. tostring(c.hTime) .. " / " .. tostring(c.dayN))
local tl = 0
for k, v in pairs(H.files) do if k:match("ABCD%-.*%.tl$") then for _ in v:gmatch("\n") do tl = tl + 1 end end end
ok(tl > 100 and tl <= 301, "whole flight kept in <= 300 points: " .. tl)
-- the same pack flown again after its summary: still one pack, only the new 300 s added to the day, its log line updated
wgt.closeSummary(); run(2)
V.FM = "ACRO"; V.Curr = 20
for s = 1, 300 do V.Capa = 1500 + s; run(1) end
V.FM = "ACRO*"; V.Curr = 0
run(40)
local idx = H.files["/WIDGETS/QuadDeck/logs/ABCD.idx"] or ""
local rows = {}; for l in idx:gmatch("[^\n]+") do if l:match("^%d%d%d%d%-") then rows[#rows + 1] = l end end
ok(c.hTime == "1800" and tonumber(c.dayN) == 1 and tonumber(c.dayT) == 1800, "re-flown pack: " .. tostring(c.hTime) .. " / " .. tostring(c.dayN) .. " / " .. tostring(c.dayT))
ok(#rows == 1 and rows[1]:match("^[^,]*,[^,]*,1800,"), "one log line, its total now 1800 s: " .. tostring(rows[#rows]))

-- a new pack: the LOW warning comes again (it once stayed silent after a pack that reached LAND)
do
  wgt.closeSummary(); run(2)
  local said = {}
  local step0 = wgt.alerts.step
  wgt.alerts.step = function(n, s) local r = step0(n, s); if r then said[#said + 1] = r.file end; return r end
  V.RxBt, V.RQly = 0, 0; run(3); V.RxBt, V.RQly = 16.8, 100; run(5)   -- pack out (link gone), a full one in
  V.FM = "ACRO"; V.Curr = 20
  for s = 1, 200 do V.RxBt = 16.8 - s * 0.017; run(1) end
  V.FM = "ACRO*"; V.Curr = 0
  local low = false; for _, f in ipairs(said) do if f == "batlow" or f == "landnow" then low = true end end
  ok(low, "second pack warns LOW again: " .. table.concat(said, ","))
  wgt.alerts.step = step0
end
-- ELRS RFMD → rate and sensitivity floor, per module version and band (ELRS 3.6.4 / 4.1.0 source)
do
  local function rf(n, ver) V.RFMD = n; wgt.mod.ver = ver; run(1); return wgt.inp.rate, wgt.inp.floor end
  local r, f = rf(27, nil); ok(r == "250Hz" and f == -108, "4.x 2.4 GHz 27 = 250Hz -108: " .. tostring(r) .. " " .. tostring(f))
  r = rf(2, nil); ok(r == nil, "version unknown, below 20: no guess")
  r, f = rf(2, "3"); ok(r == "50Hz" and f == -115, "3.x 2 = 50Hz -115: " .. tostring(r) .. " " .. tostring(f))
  r, f = rf(15, "3"); ok(r == "200Hz Full" and f == -111, "3.x 15 = 200Hz Full")
  r, f = rf(1, "4"); ok(r == "50Hz" and f == -120, "4.x 900 MHz 1 = 50Hz -120: " .. tostring(f))
  r, f = rf(100, "4"); ok(r == "100Hz Full" and f == -112, "4.x dual band 100")
  V.RFMD = nil
end
print(fails == 0 and "all landing tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
