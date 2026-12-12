-- Self-tests for logs.lua:  lua tests/test_logs.lua
local newLogs = dofile("src/WIDGETS/QuadDeck/logs.lua")
local fails = 0
local function ok(c, what) if not c then fails = fails + 1; print("FAIL " .. what) end end
local DIR = "/LOGS/"
local floor = math.floor

-- fake SD card: path → text
local function fakeFs()
  local files, reads = {}, 0
  local fs = { files = files }
  function fs.read(p) reads = reads + 1; return files[p] end
  function fs.write(p, t) if fs.full then return false end; files[p] = t; return true end
  function fs.del(p) files[p] = nil end
  function fs.size(p) return files[p] and #files[p] or nil end
  function fs.list(d)
    local t = {}
    for p in pairs(files) do if string.sub(p, 1, #d) == d then t[#t + 1] = string.sub(p, #d + 1) end end
    return t
  end
  function fs.reads() return reads end
  return fs
end
local function dt(y, mo, d, h, mi) return { year = y, mon = mo, day = d, hour = h, min = mi } end
local function load(L, uid) local calls = 0; while not L.ready(uid) do L.work(); calls = calls + 1 end; return calls end
local function line(n, v)
  local t = {}
  for j = 1, n do t[j] = { (j - 1) * 2, v or 3.9, 100 - j % 30 } end
  return t
end
local S = { time = 125, vLoadMin = 3.456, mah = 640, health = { { 2, "x" }, { 1, "y" } }, capEst = 650, pack = 3 }

-- bench arm: nothing written
local fs = fakeFs()
local L = newLogs(fs, DIR)
ok(L.add("U1", { time = 9, line = line(3) }, nil, dt(2026, 12, 12, 11, 0)) == false, "bench arm < 10 s ignored")
ok(next(fs.files) == nil, "bench arm writes nothing")

-- one flight: idx line + timeline, both with a version line
local tl = line(5); tl[3] = { 4, nil, 55 }; tl[6] = { 10, false }
ok(L.add("U1", S, tl, dt(2026, 12, 12, 11, 20)), "flight added")
ok(fs.files[DIR .. "U1.idx"] == "v=1\n2026-12-12,11:20,125,3,3.46,640,55,2,20261212-1120,650,\n", "idx line: " .. fs.files[DIR .. "U1.idx"])
local tlText = fs.files[DIR .. "U1-20261212-1120.tl"]
ok(tlText and string.sub(tlText, 1, 4) == "v=1\n" and string.find(tlText, "\n4,,55\n", 1, true) and string.find(tlText, "\n10,-\n", 1, true), "timeline file")
-- same minute: second pack gets its own file
ok(L.add("U1", { time = 60, line = line(2) }, nil, dt(2026, 12, 12, 11, 20)), "second pack same minute")
ok(fs.files[DIR .. "U1-20261212-1120b.tl"], "suffix b for the same minute")

-- timeline round trip
ok(L.ready("U1") or load(L, "U1") >= 0, "loads")
local r = L.page("U1", 2, 1)[1]
local pts = L.timeline("U1", r)
ok(r.pack == 3 and r.armed == 125 and r.minLQ == 55 and r.worst == 2 and r.capEst == 650 and r.sag == nil, "row fields")
ok(#pts == 6 and pts[1][2] == 3.9 and pts[3][2] == nil and pts[3][3] == 55 and pts[6][2] == false, "timeline points, gap and missing V")
local p1 = L.page("U1", 1, 1)[1]
ok(p1.pack == nil and p1.mah == nil and p1.minV == nil and p1.worst == 0, "empty columns read as nil")

-- ≤ 300 points, last kept
fs = fakeFs(); L = newLogs(fs, DIR)
local long = line(320); long[320] = { 999, false }
L.add("U2", { time = 700 }, long, dt(2026, 12, 12, 9, 5))
local nLines = select(2, string.gsub(fs.files[DIR .. "U2-20261212-0905.tl"], "\n", ""))
ok(nLines == 301, "300 points + version line: " .. nLines)
load(L, "U2")
local p = L.timeline("U2", L.page("U2", 1, 1)[1])
ok(#p == 300 and p[300][1] == 999 and p[300][2] == false, "last point kept")

-- list grouped by day, newest first; page and neighbours
fs = fakeFs(); L = newLogs(fs, DIR)
local days = { { 2025, 12, 30 }, { 2026, 12, 10 }, { 2026, 12, 10 }, { 2026, 12, 11 }, { 2026, 12, 12 }, { 2026, 12, 12 }, { 2026, 12, 12 } }
for k, d in ipairs(days) do L.add("U3", { time = 100 + k, line = line(2) }, nil, dt(d[1], d[2], d[3], 10, k)) end
load(L, "U3")
local g = L.list("U3", "2026-12-12")
ok(#g == 4 and g[1].label == "Today" and g[1].count == 3 and g[1].total_s == 105 + 106 + 107 and g[1].first == 1, "today group")
ok(g[2].label == "Yesterday" and g[2].first == 4, "yesterday")
ok(g[3].label == "10 Dec" and g[3].count == 2 and g[3].first == 5, "older day: date")
ok(g[4].label == "30 Dec 2025" and g[4].first == 7, "other year shows the year")
ok(L.list("U3", "2025-12-31")[4].label == "Yesterday", "yesterday from the 31st")
ok(L.list("U3", "2026-01-01")[4].label == "30 Dec 2025", "two days back across a year end")
ok(L.list("U3", "2027-01-01")[1].label == "12 Dec 2026", "last year's flights show the year")
local pg = L.page("U3", 2, 3)
ok(#pg == 3 and pg[1].i == 2 and pg[1].armed == 106 and pg[3].armed == 104, "page 2..4 newest first")
ok(#L.page("U3", 6, 10) == 2, "page clipped at the end")
local older, newer = L.neighbours("U3", pg[1])
ok(older.armed == 105 and newer.armed == 107, "neighbours")
older, newer = L.neighbours("U3", L.page("U3", 7, 1)[1])
ok(older == nil and newer.armed == 102, "oldest has no older")

-- add after load: cache appended, no re-read of the idx
local before = fs.reads()
L.add("U3", { time = 50, line = line(2) }, nil, dt(2026, 12, 12, 18, 0))
local readsInAdd = fs.reads() - before
before = fs.reads()
ok(L.ready("U3") and L.page("U3", 1, 1)[1].armed == 50 and L.list("U3", "2026-12-12")[1].count == 4, "cache updated by add")
ok(fs.reads() == before and readsInAdd == 1, "no re-parse after add")

-- 600-row idx parses over several work() calls, each far under EdgeTX's ~20 000 instruction limit
fs = fakeFs(); L = newLogs(fs, DIR)
local rows = { "v=1" }
for k = 1, 600 do
  rows[#rows + 1] = string.format("2026-11-%02d,10:%02d,%d,%d,3.50,500,90,0,,%d,0.0050", 1 + floor((k - 1) / 25), k % 60, 100 + k, 1 + k % 4, 600)
end
fs.files[DIR .. "BIG.idx"] = table.concat(rows, "\n") .. "\n"
local maxIns, calls = 0, 0
ok(not L.ready("BIG"), "big idx not ready at once")
while true do
  local n = 0
  debug.sethook(function() n = n + 1 end, "", 1)
  local busy = L.work()
  debug.sethook()
  calls = calls + 1
  if n > maxIns then maxIns = n end
  if not busy then break end
end
ok(calls >= 6 and L.ready("BIG"), "600 rows over " .. calls .. " work() calls")
print("  work(): " .. calls .. " calls, worst " .. maxIns .. " instructions")
ok(maxIns < 20000, "one work() call: " .. maxIns .. " instructions")
ok(L.page("BIG", 1, 1)[1].armed == 700 and L.page("BIG", 600, 1)[1].armed == 101, "first and last rows")

-- cap: oldest timelines dropped first, idx lines kept and marked
fs = fakeFs(); L = newLogs(fs, DIR, 12000)
for k = 1, 8 do L.add("A", { time = 100, line = line(150) }, nil, dt(2026, 12, k, 10, 0)) end
local nTl, total = 0, 0
for _, nm in ipairs(fs.list(DIR)) do total = total + #fs.files[DIR .. nm]; if string.find(nm, "%.tl$") then nTl = nTl + 1 end end
ok(total <= 12000 and nTl < 8 and nTl > 0, "folder ≤ cap: " .. total .. " B, " .. nTl .. " timelines")
ok(fs.files[DIR .. "A-20261208-1000.tl"] and not fs.files[DIR .. "A-20261201-1000.tl"], "oldest dropped, newest kept")
ok(string.find(fs.files[DIR .. "A.idx"], "\ngone=", 1, true), "idx marks dropped timelines")
load(L, "A")
local all = L.page("A", 1, 8)
ok(#all == 8 and all[8].tl == nil and all[1].tl ~= nil and L.timeline("A", all[8]) == nil, "rows kept, gone timeline = nil")
-- a fresh instance reads the gone mark from the file
local L2 = newLogs(fs, DIR, 12000); load(L2, "A")
ok(L2.page("A", 8, 1)[1].tl == nil and L2.page("A", 1, 1)[1].tl ~= nil, "gone mark survives a restart")

-- versions and damaged files: never crash
fs = fakeFs(); L = newLogs(fs, DIR)
fs.files[DIR .. "NEW.idx"] = "v=9\nwhatever;format;this;is\n"
load(L, "NEW")
ok(#L.list("NEW", "2026-12-12") == 0 and #L.packs("NEW") == 0, "newer idx: shown empty")
ok(L.add("NEW", S, line(2), dt(2026, 12, 12, 1, 1)) == false and fs.files[DIR .. "NEW.idx"] == "v=9\nwhatever;format;this;is\n", "newer idx: never written")
fs.files[DIR .. "OLD.idx"] = "2026-12-01,10:00,90,2,3.60,400,80,1\ngarbage\n2026-12-02,10:00,95,2,3.5"
load(L, "OLD")
ok(#L.page("OLD", 1, 10) == 1 and L.page("OLD", 1, 1)[1].tl == nil, "v0 rows read, garbage and a cut line skipped")
ok(L.add("OLD", S, line(2), dt(2026, 12, 12, 1, 1)), "add on a v0 file")
ok(string.sub(fs.files[DIR .. "OLD.idx"], 1, 4) == "v=1\n", "v0 migrated to v1 on write")
L.close(); load(L, "OLD")
ok(#L.page("OLD", 1, 10) == 2 and L.page("OLD", 1, 1)[1].pack == 3, "migrated file reads all rows")
fs.files[DIR .. "OLD-x.tl"] = "v=2\n1,2,3\n"
ok(L.timeline("OLD", { tl = "x" }) == nil, "newer timeline format: nil")
fs.files[DIR .. "OLD-y.tl"] = "v=1\n1,abc,\n,,\n2,3.80,99\r\n"
local q = L.timeline("OLD", { tl = "y" })
ok(q and #q == 2 and q[1][2] == nil and q[2][3] == 99, "damaged timeline points skipped")
fs.full = true
ok(L.add("OLD", S, line(2), dt(2026, 12, 12, 2, 2)) == false, "card full: add fails cleanly")
ok(L.ready("ZERO") and #L.list("ZERO", "2026-12-12") == 0 and L.timeline("ZERO", nil) == nil, "no file: empty")

-- packs: cycles, last use, sag and capacity trends from own history
fs = fakeFs(); L = newLogs(fs, DIR)
for k = 1, 8 do
  L.add("P", { time = 120, pack = 4, capEst = k <= 5 and 650 or 520, line = line(2) }, nil, dt(2026, 12, k, 10, 0))
  fs.files[DIR .. "P.idx"] = string.gsub(fs.files[DIR .. "P.idx"], ",\n$", "," .. (k <= 5 and "0.0050" or "0.0080") .. "\n")
end
for k = 1, 3 do L.add("P", { time = 90, pack = 2, line = line(2) }, nil, dt(2026, 12, 9, k, 0)) end
for k = 1, 2 do L.add("P", { time = 90, line = line(2) }, nil, dt(2026, 12, 10, k, 0)) end
L.close(); load(L, "P")
local pk = L.packs("P")
ok(#pk == 3 and pk[1].n == 2 and pk[2].n == 4 and pk[3].n == nil, "packs sorted, unnumbered last")
ok(pk[2].cycles == 8 and pk[2].lastDate == "2026-12-08" and pk[3].cycles == 2, "cycles and last use")
ok(pk[2].capTrend and math.abs(pk[2].capTrend - (520 / 650 - 1)) < 0.001, "capacity fading: " .. tostring(pk[2].capTrend))
ok(pk[2].sagTrend and math.abs(pk[2].sagTrend - 0.6) < 0.001, "sag up 60 %: " .. tostring(pk[2].sagTrend))
ok(pk[1].sagTrend == nil and pk[1].capTrend == nil, "learning: no trend under 6 flights")

-- setLastPack: rewrites the pack number of the newest line only
do
  local files = {}
  local fs2 = { read = function(p) return files[p] end, write = function(p, b) files[p] = b; return true end,
    del = function(p) files[p] = nil end, list = function() return {} end, size = function(p) return files[p] and #files[p] end }
  local L2 = newLogs(fs2, "/l/")
  local S = { time = 60, vLoadMin = 3.5, health = {} }
  L2.add("u1", S, {}, { year = 2026, mon = 12, day = 1, hour = 10, min = 0 })
  L2.add("u1", S, {}, { year = 2026, mon = 12, day = 1, hour = 11, min = 0 })
  ok(L2.setLastPack("u1", 4), "setLastPack ok")
  while not L2.ready("u1") do L2.work() end
  local r = L2.page("u1", 1, 2)
  ok(r[1].pack == 4 and r[2].pack == nil, "only the newest line gets pack 4")
end

-- timelineJob: same points as timeline(), in steps
do
  local files = {}
  local fs2 = { read = function(p) return files[p] end, write = function(p, b) files[p] = b; return true end,
    del = function(p) files[p] = nil end, list = function() return {} end, size = function(p) return files[p] and #files[p] end }
  local L2 = newLogs(fs2, "/t/")
  local line = {}
  for t = 0, 398, 2 do line[#line + 1] = { t, 3.7, 90 } end
  line[#line + 1] = { 400, false }
  L2.add("u", { time = 400, health = {} }, line, { year = 2026, mon = 12, day = 1, hour = 1, min = 1 })
  while not L2.ready("u") do L2.work() end
  local r = L2.page("u", 1, 1)[1]
  local a, job, steps, got = L2.timeline("u", r), L2.timelineJob("u", r), 0, nil
  repeat got = job(80); steps = steps + 1 until got ~= nil or steps > 20
  ok(got and #got == #a and got[#got][2] == false and got[1][2] == a[1][2], "timelineJob = timeline, " .. steps .. " steps")
  ok(L2.timelineJob("u", { tl = "none" })(80) == false, "missing timeline: false")
end

print(fails == 0 and "all logs tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
