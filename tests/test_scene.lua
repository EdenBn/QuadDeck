-- A page change shows the old screen or the new one, never parts of a third: an object that shows only at times
-- (FLY's "Find my quad" chip, the lost-quad GPS card, the flag chip) is drawn hidden from the start, not shown
-- until its turn in the live updates (a fifth of the list a frame: about 0.2 s of a lost-quad screen on FLY)
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local W, wgt = H.load({ Demo = 1 })
local function run(n) for _ = 1, n do H.now = H.now + 10; W.refresh(wgt, 0) end end
run(20)
H.track = true
-- every created object whose "show" value is false now must be hidden, in each frame after the change
local function wrong()
  local n, what = 0, nil
  for _, l in ipairs(wgt.liveForTest()) do
    if l[2] == "show" then
      local o = rawget(l[1], "real") or l[1]
      local a = type(o) == "table" and rawget(o, "a")
      if a and not a.hidden and not l[3]() then n = n + 1; what = what or a.text end
    end
  end
  return n, what
end
for _, to in ipairs({ { "LINK", "FIND" }, { "CRAFT" }, { "TUNE" }, { "SWITCHES" } }) do
  wgt.goPage(to[1]); if to[2] then wgt.goSub(to[1], to[2]) end; run(12)
  wgt.goPage("FLY")
  for f = 1, 8 do
    run(1)
    local n, what = wrong()
    ok(n == 0, to[1] .. " > FLY, frame " .. f .. ": " .. n .. " object(s) showing that should be hidden (" .. tostring(what) .. ")")
    if n > 0 and f > 3 then break end
  end
end
H.track = nil
ok(not wgt.failed, "no error " .. tostring(wgt.failed or ""))
print(fails == 0 and "all scene tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
