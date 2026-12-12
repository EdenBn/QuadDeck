-- LINK > VTX presets (analog): "+ Save" keeps the choice per craft, newest first (3 at most, no doubles);
-- a tap on a preset only fills the choice, Send still asks
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local W, wgt = H.load({ Demo = 1 })
wgt.demoAnalog = true
local function run(n) for _ = 1, n do H.now = H.now + 10; W.refresh(wgt, 0) end end
local function press(label)
  local hs = wgt.hitsForTest()
  for k = #hs, 1, -1 do if hs[k][7] == label then hs[k][5](); return true end end
end
wgt.goPage("LINK"); run(300)
local v, t = wgt.st.fc.vtx, wgt.vtxt
ok(v and v.kind == "analog" and t and t.ok, "demo analog VTX and its table read")
wgt.vtxUi = { phase = "pick", band = v.band, chan = v.channel, power = v.power, pit = v.pit }; wgt.dirty = true; run(1)
ok(not wgt.failed and press("+ Save"), "presets row: + Save")
local file = "/WIDGETS/QuadDeck/crafts/" .. wgt.st.craft.uid .. "-vtx.txt"
local L0 = t.bands[v.band].letter
local first = L0 .. "," .. v.channel .. "," .. v.power .. ",0"
ok(string.find(H.files[file] or "", "f1=" .. first, 1, true), "saved per craft: " .. tostring(H.files[file]))
local U = wgt.vtxUi
U.band, U.chan, U.power = 1, 2, 1; wgt.dirty = true; run(1)
press("+ Save"); run(1)
local second = t.bands[1].letter .. ",2,1,0"
ok(string.find(H.files[file], "f1=" .. second, 1, true) and string.find(H.files[file], "f2=" .. first, 1, true), "newest first")
local pl = t.powers[v.power].label
ok(press(L0 .. v.channel .. " " .. (tonumber(pl) and pl .. "mW" or pl)), "tap the older preset (named with its mW)")
ok(U.band == v.band and U.chan == v.channel and U.power == v.power and U.phase == "pick", "it fills the choice, nothing sent")
press("+ Save"); run(1)
ok(string.find(H.files[file], "f1=" .. first, 1, true) and string.find(H.files[file], "f2=" .. second, 1, true)
  and not string.find(H.files[file], "f3=", 1, true), "saving one again moves it up, no double")
print(fails == 0 and "all vtx tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
