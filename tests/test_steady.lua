-- A screen left open: nothing periodic is heavy. 60 s on FLY with TXled on (no link, link up, USB sim waiting
-- for its ARM switch): no rebuild after the first, no file opened, no call far above the rest, little garbage.
-- (The radio logged 200-500 ms stalls every few seconds: a rebuild every 15 s in a sim, ~50 kB/s of garbage.)
--   lua tests/test_steady.lua
bit32 = bit32 or { band = function(a, b) return a & b end, bor = function(a, b) return a | b end, bxor = function(a, b) return a ~ b end,
  rshift = function(a, n) return a >> n end, lshift = function(a, n) return (a << n) & 0xffffffff end }
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) else print("ok   " .. m) end end
local D = "/WIDGETS/QuadDeck/"
local V, ids, names = {}, {}, {}
function getFieldInfo(n) if not ids[n] then names[#names + 1] = n; ids[n] = #names end; return { id = ids[n], name = n } end
function getSourceValue(id) local v = V[names[id]]; if v == nil then return 0, true end; return v, true end
local mod = { Type = 5 }
model.getModule = function() return mod end
local opened, rawOpen = {}, io.open
io.open = function(p, m) opened[#opened + 1] = m .. " " .. p; return rawOpen(p, m) end
local clears, rawClear = 0, lvgl.clear
lvgl.clear = function() clears = clears + 1; return rawClear() end

for _, case in ipairs({ "no link", "link up", "USB sim" }) do
  for k in pairs(H.files) do H.files[k] = nil end
  for k in pairs(V) do V[k] = nil end
  H.files[D .. "lights.txt"] = "v=1\non=1\nsim=1\nbuttons=auto\nground=look\nair=rpm\nsix=follow\nidle=1\nseasons=off\n"
    .. "d.effect=breathe\nd.color=255,255,255\nd.bright=0.2\na.effect=stick\na.color2=0,220,60\na.bright=1.0\n"
  if case == "link up" then V.RQly, V["1RSS"], V.RxBt, V.RFMD = 100, -60, 4.1, 25 end
  mod = { Type = case == "USB sim" and 0 or 5 }
  local W, wgt = H.load({})
  for _ = 1, 40 do H.now = H.now + 5; W.refresh(wgt, 0) end       -- settled: built, files read at start
  if case == "USB sim" then ok(wgt.simAsk == "arm", "USB sim: asks for its ARM switch") end
  opened, clears = {}, 0
  collectgarbage("collect"); collectgarbage("stop")
  local m0, sum, most, n = collectgarbage("count"), 0, 0, 0
  for _ = 1, 20 * 60 do
    H.now = H.now + 5
    local c = H.count(W.refresh, wgt, 0, nil)
    sum, most, n = sum + c, math.max(most, c), n + 1
  end
  local kb = (collectgarbage("count") - m0) / n
  collectgarbage("restart")
  ok(not wgt.failed, case .. ": runs " .. tostring(wgt.failed or ""))
  ok(clears == 0, case .. ": no rebuild in 60 s (" .. clears .. ")")
  ok(#opened == 0, case .. ": no file opened in 60 s " .. (opened[1] or ""))
  ok(most <= 3 * sum / n, string.format("%s: worst call %d instructions, average %d", case, most, sum // n))
  ok(kb < 1, string.format("%s: %.2f kB of garbage per refresh", case, kb))
  if case == "USB sim" then ok(wgt.simAsk == "arm" and wgt.ltPick and wgt.ltPick.ask, "USB sim: still waiting for the switch") end
end
print(fails == 0 and "all steady tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
