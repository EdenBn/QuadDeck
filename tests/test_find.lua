-- Self-tests for find.lua with synthetic traces:  lua tests/test_find.lua
local newFind = dofile("src/WIDGETS/QuadDeck/find.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end

local P = { 10, 25, 50, 100, 250, 500, 1000 }
local ERR = { -3, 1, -1, 2, 0, -1, 0 }               -- real dB off the nominal power, per level
local function dbm(mw) return 10 * math.log(mw) / math.log(10) end

-- the world: path loss L(t); the caller applies every `want` at once. Steps every 100 ms.
local function world(idx) return { idx = idx, changes = {} } end
local function run(F, w, t0, t1, L, o)
  o = o or {}
  for t = t0, t1, 100 do
    local s = { powers = P, powerIdx = w.idx, tpwr = P[w.idx], armed = o.armed, link = not (o.lost and o.lost(t)) }
    if s.link then
      local r = dbm(P[w.idx]) + ERR[w.idx] - L(t) + (o.noise and o.noise(t) or 0)
      s.rss1, s.rss2, s.snr = r, r - (o.div or 0), o.snr or 10
      s.lq = r > -90 and 100 or r > -100 and 60 or 20
    end
    w.st = F.step(t, s)
    if w.st.want then w.changes[#w.changes + 1] = { t, w.idx, w.st.want }; w.idx = w.st.want end
  end
end
local function spaced(w)
  for k = 2, #w.changes do if w.changes[k][1] - w.changes[k - 1][1] < 4000 then return false end end
  return true
end
local function const(v) return function() return v end end

-- walk-in: far at max power → close, power steps down, reading stays true to the real path loss
local F, w = newFind(), world(7)
local trendMid
run(F, w, 0, 100000, function(t) return 125 - 70 * t / 200000 end)
trendMid = w.st.trend
run(F, w, 100100, 260000, function(t) return t < 200000 and 125 - 70 * t / 200000 or 55 end)
ok(trendMid == "warmer", "walk-in: trend warmer")
ok(#w.changes >= 6 and w.idx == 1, "walk-in: stepped down to min power (" .. #w.changes .. " changes)")
ok(spaced(w), "walk-in: >= 4 s between changes")
for _, c in ipairs(w.changes) do ok(c[3] == c[2] - 1, "walk-in: only single steps down") end
ok(math.abs(w.st.pathLoss - 55) < 1.5, "walk-in: path loss continuous across steps (" .. w.st.pathLoss .. ")")
ok(w.st.best <= 57, "walk-in: best path loss kept")
ok(w.st.stage == "pinpointing" and w.st.hint == "Very close: turn on the beeper", "walk-in: pinpointing at min power")
ok(#w.st.spark == 30, "spark holds 30 s")
ok(w.st.trend == nil, "standing still: no trend (dead band)")

-- saturation: close by at max power
F, w = newFind(), world(7)
run(F, w, 0, 40000, const(50))
ok(w.idx == 1 and #w.changes == 6 and spaced(w), "saturation: down to 10 mW one step per >= 4 s")
ok(w.changes[1][1] >= 2000, "saturation: waits 2 s of strong signal first")
ok(string.find(w.st.why, "^Down 25 ") and string.find(w.st.why, "10 mW: signal very strong"), "why line: " .. tostring(w.st.why))
ok(w.st.stage == "pinpointing", "saturation: pinpointing")
local lo = w.st.tone
run(F, w, 40100, 41000, const(50), { snr = 14 })
ok(lo and w.st.tone and w.st.tone.freq > lo.freq and w.st.tone.pause < lo.pause, "pinpointing: tone follows SNR")
F.mute(true); run(F, w, 41100, 41200, const(50))
ok(w.st.tone == nil, "muted: no tone"); F.mute(false)

-- link loss and return
local lost = function(t) return t >= 50000 and t < 65000 end
run(F, w, 41300, 64900, const(50), { lost = lost })
ok(w.st.stage == "finding" and w.st.pathLoss == nil and w.st.tone == nil, "link lost: finding, no reading")
ok(w.idx == 7 and string.find(w.st.why, "no link"), "link lost: max power")
ok(spaced(w), "link lost: no hunting")
local F2, w2 = newFind(), world(1)
run(F2, w2, 0, 1000, const(50)); run(F2, w2, 1100, 6000, const(50), { lost = const(true) })
ok(not w2.st.canLower, "lost 5 s: lowering not allowed")
run(F2, w2, 6100, 12000, const(50), { lost = const(true) })
ok(w2.st.canLower, "lost > 10 s: lowering allowed")
local n = #w.changes
run(F, w, 65000, 100000, const(50))
ok(w.st.stage ~= "finding" and #w.changes > n and w.idx == 1 and spaced(w), "link back: steps down again")

-- armed: never lowers, raising still allowed
F, w = newFind(), world(7)
run(F, w, 0, 60000, const(50), { armed = true })
ok(#w.changes == 0, "armed: never lowers")
F, w = newFind(), world(3)
run(F, w, 0, 30000, const(115), { armed = true })
ok(w.idx > 3 and spaced(w), "armed: raises on weak signal")
for _, c in ipairs(w.changes) do ok(c[3] > c[2], "armed: only up") end

-- no hunting: noisy signal around the thresholds
F, w = newFind(), world(4)
run(F, w, 0, 180000, const(78), { noise = function(t) return 9 * math.sin(t / 1300) + 4 * math.sin(t / 370) end })
ok(spaced(w), "noise: >= 4 s between changes")
ok(#w.changes <= 12, "noise: few changes in 3 min (" .. #w.changes .. ")")

-- modes and manual steps
F, w = newFind(), world(7)
run(F, w, 0, 1000, const(50))
ok(F.manual(4) == 4, "manual step accepted"); w.idx = 4
run(F, w, 1100, 30000, const(50))
ok(#w.changes == 0 and w.st.paused, "manual pauses auto")
F.setMode("auto"); run(F, w, 30100, 40000, const(50))
ok(#w.changes > 0, "auto resumes")
F.setMode("max"); run(F, w, 40100, 46000, const(50))
ok(w.idx == 7 and string.find(w.st.why, "always max"), "max mode")
run(F, w, 46100, 47000, const(50), { armed = true })
ok(F.manual(2) == nil and F.manual(7) == 7, "manual: no lowering while armed")

-- diversity hint
F, w = newFind(), world(5)
run(F, w, 0, 1000, const(100), { div = 10 })
ok(w.st.diversity and w.st.hint == "Try stepping sideways", "antennas 10 dB apart: step sideways")
run(F, w, 1100, 2000, const(100), { div = 5 })
ok(not w.st.diversity and w.st.hint == "Turn slowly, radio to chest", "antennas close: the turn-on-the-spot hint")

-- walking across the line to the quad: same distance, so change direction
F, w = newFind(), world(5)
run(F, w, 0, 20000, const(100))
ok(w.st.hint == "Not closer: change direction" and not w.st.peak, "level: change direction (" .. tostring(w.st.hint) .. ")")
-- turning on the spot, radio at the chest: the body blocks ~10 dB with the quad behind; strongest = facing it
F, w = newFind(), world(5)
local turn = function(t) return 100 + 5 * math.cos(2 * math.pi * t / 20000) end
run(F, w, 0, 50000, turn)
ok(w.st.peak and w.st.hint == "Strongest this way: walk", "turning: facing the quad (" .. tostring(w.st.hint) .. ")")
run(F, w, 50100, 60000, turn)
ok(not w.st.peak, "turning: quad behind you, no peak")

-- backup / restore / file round trip
F = newFind()
ok(F.restore() == nil, "nothing saved yet")
ok(F.backup({ powerIdx = 7, dynamic = false, rateIdx = 3 }), "backup stored")
ok(not F.backup({ powerIdx = 1, dynamic = true, rateIdx = 0 }), "second backup ignored")
local r = F.restore()
ok(r.powerIdx == 7 and r.dynamic == false and r.rateIdx == 3, "restore returns the exact saved values (1 W stays 1 W)")
r.powerIdx = 1
ok(F.restore().powerIdx == 7, "restore hands out a copy")
local text = F.serialize()
ok(string.find(text, "^v=1\n"), "file starts with the format version")
local G = newFind()
ok(G.parse(text), "parse ok")
r = G.restore()
ok(r.powerIdx == 7 and r.dynamic == false and r.rateIdx == 3, "serialize round trip")
ok(not newFind().parse("v=2\npowerIdx=1\n"), "unknown version ignored")
F.forget()
ok(F.restore() == nil and not newFind().parse(F.serialize()), "forget clears the backup")

print(fails == 0 and "all find tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
