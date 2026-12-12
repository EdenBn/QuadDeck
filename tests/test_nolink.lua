-- A real radio with its ELRS module read but no quad ever connected: every tab opens, nothing fails.
-- (The demo always has a link: this is the state a radio is in right after switching on.)
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local W, wgt = H.load({ Demo = 0 })
local function run(n) for _ = 1, n do H.now = H.now + 10; W.refresh(wgt, 0) end end
run(3)
wgt.elrs = { state = "done", tick = function() end, f = { rate = { options = { "500Hz(-105dBm)", "250Hz(-108dBm)" }, value = 0 } } }
for _, p in ipairs({ "LINK", "FLY", "TUNE", "SWITCHES", "CRAFT", "LINK" }) do
  wgt.goPage(p); run(6)
  ok(not wgt.failed, p .. " with no quad: " .. tostring(wgt.failed or ""))
  wgt.failed = nil
end
for _, page in ipairs({ "TUNE/RATES", "TUNE/PIDS", "TUNE/FILTERS", "TUNE/PROFILES", "TUNE/HISTORY", "SWITCHES/CHANNELS",
  "SWITCHES/SIM", "LINK/FIND", "CRAFT/PIT", "CRAFT/LIGHTS", "CRAFT/QUAD", "CRAFT/PACKS", "CRAFT/LOGS", "CRAFT/SETTINGS" }) do
  local tab, sub = string.match(page, "^(%w+)/(%w+)$")
  if wgt.page ~= tab then wgt.goPage(tab) end
  wgt.goSub(tab, sub); run(6)
  ok(not wgt.failed, page .. " with no quad: " .. tostring(wgt.failed or ""))
  wgt.failed = nil
end
ok(wgt.inp.floor == nil and wgt.inp.rate == nil, "no link: no packet rate and no floor shown as current")
print(fails == 0 and "all no-link tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
