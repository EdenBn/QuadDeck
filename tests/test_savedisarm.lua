-- A pack is saved as soon as it is disarmed (>= 10 s armed): a radio turned off right after landing keeps the
-- flight. Later saves of the same pack (its rest voltage, another flight on it) update its one entry.
-- Nothing is written while armed; a bench arm (< 10 s) writes nothing.
bit32 = { band = function(a, b) return a & b end, bor = function(a,b) return a | b end, bxor = function(a, b) return a ~ b end, rshift=function(a,n) return a>>n end, lshift=function(a,n) return (a<<n)&0xffffffff end }
local H = dofile("tests/harness.lua")
local V
local ids, names = {}, {}
function getFieldInfo(n) if not ids[n] then names[#names+1]=n; ids[n]=#names end; return { id = ids[n], name = n } end
function getSourceValue(id) local n = names[id]; local v = V[n]; if v == nil then return 0, true end; return v, true end
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end

local IDX = "/WIDGETS/QuadDeck/logs/ABCD.idx"
local W, wgt, armedWrites
local open0 = io.open
io.open = function(p, m)                            -- every file opened for writing while the quad is armed
  if wgt and wgt.st.armed and (m == "w" or m == "a") and not p:match("slow%.txt$") then armedWrites[#armedWrites + 1] = p end
  return open0(p, m)
end
local function fresh()
  H.files, armedWrites = {}, {}
  V = { RQly = 0, FM = "ACRO*", RxBt = 16.4, Curr = 0, Capa = 0, ["1RSS"] = -60, thr = -1024 }
  W, wgt = H.load({ Demo = 0 })
  wgt.st.craft = { uid = "ABCD", name = "Q5" }; wgt.st.newCraft = false
  V.RQly = 100
end
local function run(sec) for _ = 1, sec * 10 do H.now = H.now + 10; W.refresh(wgt, 0, nil) end end
local function fly(sec) V.FM = "ACRO"; V.Curr = 10; for _ = 1, sec do V.Capa = V.Capa + 3; run(1) end; V.FM = "ACRO*"; V.Curr = 0 end
local function rows()
  local t = {}; for l in (H.files[IDX] or ""):gmatch("[^\n]+") do if l:match("^%d%d%d%d%-") then t[#t + 1] = l end end
  return t
end
local function craftFile() return H.files["/WIDGETS/QuadDeck/crafts/ABCD.txt"] end

-- (1) 20 s flown, disarmed, radio off 5 s later: history and log already saved, once
fresh(); run(5); fly(20); run(5)
local c = wgt.st.craft
local r = rows()
ok(c.hTime == "20" and tonumber(c.dayN) == 1, "saved 5 s after disarm: " .. tostring(c.hTime) .. " / " .. tostring(c.dayN))
ok((craftFile() or ""):match("hTime=20\n"), "craft file holds the pack 5 s after disarm")
ok(#r == 1 and r[1]:match("^[^,]*,[^,]*,20,"), "log line written 5 s after disarm: " .. tostring(r[1]))

-- (2) the summary's time (30 s) updates the same entry: still one pack
run(40)
r = rows()
ok(c.hTime == "20" and tonumber(c.dayN) == 1 and tonumber(c.dayT) == 20, "summary adds no second pack: " .. tostring(c.hTime) .. " / " .. tostring(c.dayN) .. " / " .. tostring(c.dayT))
ok(#r == 1, "one log line after the summary: " .. #r)

-- (3) the same pack flown again: one entry with the total
fly(15); run(5)
r = rows()
ok(c.hTime == "35" and tonumber(c.dayN) == 1 and tonumber(c.dayT) == 35, "re-flown, right after disarm: " .. tostring(c.hTime) .. " / " .. tostring(c.dayN) .. " / " .. tostring(c.dayT))
ok(#r == 1 and r[1]:match("^[^,]*,[^,]*,35,"), "one log line, total 35 s: " .. tostring(r[#r]))
run(40)
r = rows()
ok(c.hTime == "35" and tonumber(c.dayN) == 1 and tonumber(c.dayT) == 35 and #r == 1, "re-flown, after its summary: " .. tostring(c.hTime) .. " / " .. #r)
local tls = 0; for k in pairs(H.files) do if k:match("ABCD%-.*%.tl$") then tls = tls + 1 end end
ok(tls == 1, "one timeline file for the pack: " .. tls)
-- (5) nothing written while armed (through all of the above)
ok(#armedWrites == 0, "no file written while armed: " .. table.concat(armedWrites, " "))

-- a quick re-arm before the first log job ran: still one line
fresh(); run(5); fly(12); V.FM = "ACRO"; run(1); V.FM = "ACRO*"; fly(12); run(40)
r = rows()
ok(wgt.st.craft.hTime == "25" and #r == 1 and r[1]:match("^[^,]*,[^,]*,25,"), "quick re-arm: one entry: " .. tostring(wgt.st.craft.hTime) .. " / " .. tostring(r[#r]))

-- a failsafe (link lost armed) is not a landing: nothing saved at first; 30 s lost armed ends the flight and it is
-- saved in the background (a radio turned off without the link back keeps it), no screen change
fresh(); run(5); V.FM = "ACRO"; V.Curr = 10; run(20); V.RQly = 0
local page0 = wgt.page; run(20)
ok(wgt.st.craft.hTime == nil, "failsafe, 20 s lost: nothing saved yet: " .. tostring(wgt.st.craft.hTime))
run(15)
r = rows()
ok(wgt.st.craft.hTime == "20" and (craftFile() or ""):match("hTime=20\n") and #r == 1 and r[1]:match(",3,[^,]*,[^,]*,[^,]*$"),
  "35 s lost armed: pack saved, marked as a failsafe: " .. tostring(wgt.st.craft.hTime) .. " / " .. tostring(r[1]))
ok(wgt.page == page0 and not wgt.sumOpen, "failsafe save: the screen stays as it was")
-- the link back on the same pack: the later save replaces that entry
V.FM, V.Curr = "ACRO*", 0; V.RQly = 100; run(45)
r = rows()
ok(wgt.st.craft.hTime == "20" and tonumber(wgt.st.craft.dayN) == 1 and tonumber(wgt.st.craft.dayT) == 20 and #r == 1,
  "link back, same pack: one entry: " .. tostring(wgt.st.craft.hTime) .. " / " .. tostring(wgt.st.craft.dayN) .. " / " .. #r)

-- a failsafe, then a fresh pack: the link comes back before the flight mode is fresh (stale "armed", then "!FS!")
for _, first in ipairs({ "ACRO*", "!FS!" }) do
  fresh(); run(5); V.FM = "ACRO"; V.Curr = 10; run(20); V.RQly = 0; run(10)
  local flown = wgt.flight.pack
  V.Curr, V.RxBt, V.RQly, V.FM = 0, 17.2, 100, first; run(2); V.FM = "ACRO*"; run(45)
  ok((wgt.flight.swap or wgt.flight.pack ~= flown) and wgt.st.craft.hTime == "20" and #rows() == 1,
    "fresh pack after a failsafe (" .. first .. "): a new pack, the flown one saved once: " .. tostring(wgt.flight.swap) .. " / " .. tostring(wgt.st.craft.hTime) .. " / " .. #rows())
end

-- the recorder: a fresh pack after a failsafe shows the flown pack disarmed (its save is due, not held as armed)
do
  local R = loadfile("src/WIDGETS/QuadDeck/flight.lua")()()
  local t, s = 0, { link = true, armed = false, v = 16.0, cells = 4 }
  local function go(sec) for _ = 1, sec * 10 do t = t + 100; R.step(t, s) end end
  go(2); s.armed = true; go(20); s.link = false; go(5)
  s.link, s.armed, s.v = true, false, 16.8; go(1)
  ok(R.swap and R.wasArmed == false and R.pack.armedMs >= 10000, "swap after a failsafe: flown pack seen disarmed")
end

-- (4) a 5 s bench arm: nothing saved
fresh(); run(5); fly(5); run(40)
ok(wgt.st.craft.hTime == nil and not H.files[IDX] and not craftFile(), "bench arm saves nothing")

print(fails == 0 and "all save-on-disarm tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
