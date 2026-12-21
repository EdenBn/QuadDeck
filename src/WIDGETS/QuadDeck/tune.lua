--[[
  QuadDeck · TUNE: rates (MSP_RC_TUNING 111 → 204) and simplified tuning (140 → 141), plus the one
  write path every FC change goes through (safety rule 1). Pure logic, tested on the PC.
  Byte numbers below are 1-based, as in Betaflight's own TX Lua scripts (PAGES/rates.lua, simplified_tuning.lua).
]]
local T = {}

-- layouts we have checked: anything else is read-only
-- (Betaflight 4.3 = API 1.44 ... 2025.12 = 1.47, 2026.12 = 1.49: same 111 / 140 layouts, 2026 only clamps)
-- only the checked versions: 4.3 4.4 4.5 2025.12 2026.12 (no release used 1.48)
local function known(api) return api and ({ [144] = 1, [145] = 1, [146] = 1, [147] = 1, [149] = 1 })[math.floor(api * 100 + 0.5)] ~= nil end

-- RC_TUNING: per axis { rcRate byte, expo byte, rate byte }; rates type at byte 23
T.AXES = { { 1, 2, 3 }, { 13, 14, 4 }, { 12, 11, 5 } }        -- roll, pitch, yaw
T.RTYPE = { [0] = "BETAFLIGHT", "RACEFLIGHT", "KISS", "ACTUAL", "QUICK" }
-- column titles and how a raw byte shows, per rates type (Betaflight Rates tab)
T.COLS = {
  ACTUAL = { { "Center Sens.", function(v) return v * 10 end, 1, 200 }, { "Max Rate", function(v) return v * 10 end, 1, 200 },
             { "Expo", function(v) return string.format("%.2f", v / 100) end, 0, 100 } },
  BETAFLIGHT = { { "RC Rate", function(v) return string.format("%.2f", v / 100) end, 1, 255 },
                 { "Super Rate", function(v) return string.format("%.2f", v / 100) end, 0, 100 },
                 { "RC Expo", function(v) return string.format("%.2f", v / 100) end, 0, 100 } },
}
-- the other three types: names and ranges as Betaflight's TX Lua RATETABLES (RF / KISS / QUICK.lua)
local function f2(v) return string.format("%.2f", v / 100) end
local function x10(v) return v * 10 end
T.COLS.QUICK = { { "RC Rate", f2, 1, 255 }, { "Max Rate", x10, 0, 200 }, { "Expo", f2, 0, 100 } }
T.COLS.KISS = { { "RC Rate", f2, 1, 255 }, { "Rate", f2, 0, 99 }, { "RC Curve", f2, 0, 100 } }
T.COLS.RACEFLIGHT = { { "Rate", x10, 1, 200 }, { "Acro+", tostring, 0, 100 }, { "Expo", tostring, 0, 100 } }
T.COLS.OTHER = { { "Byte 1", tostring, 0, 255 }, { "Byte 2", tostring, 0, 255 }, { "Byte 3", tostring, 0, 100 } }
-- long column names for the confirm list (Configurator's words)
T.LONG = { ["Center Sens."] = "Center Sensitivity" }
-- Throttle, under the rates as in Betaflight's TX Lua rates page: { name, byte, min, max, show, from API }
local LIMIT = { [0] = "OFF", "SCALE", "CLIP" }
T.THR = { { "Mid", 7, 0, 100, f2 }, { "Expo", 8, 0, 100, f2 }, { "Limit Type", 15, 0, 2, function(v) return LIMIT[v] or tostring(v) end, 1.41 },
  { "Limit %", 16, 25, 100, tostring, 1.41 }, { "Hover Point", 24, 0, 100, f2, 1.47 } }
-- grid cell (axis a, column c) → byte. Column order is centre, max/super, expo
local CELL = { 1, 3, 2 }
function T.byte(a, c) return T.AXES[a][CELL[c]] end

function T.rates(b, api)
  if not b or #b < 23 then return nil end
  local ty = T.RTYPE[b[23]]
  return { bytes = b, type = ty or ("TYPE " .. b[23]), cols = T.COLS[ty] or T.COLS.OTHER,
           writable = known(api) and ty ~= nil }
end

-- ACTUAL rates: deg/s at stick x (-1..1), as Betaflight's applyActualRates
function T.actual(b, a, x)
  local ax = T.AXES[a]
  local centre, maxr, expo = b[ax[1]] * 10, b[ax[3]] * 10, b[ax[2]] / 100
  local ax1 = math.abs(x)
  local e = ax1 * (ax1 ^ 5 * expo + ax1 * (1 - expo))
  local r = math.max(0, maxr - centre)
  return x * centre + (x < 0 and -1 or 1) * r * e
end

-- BETAFLIGHT rates: deg/s at stick x, as Betaflight's applyBetaflightRates (fc/rc.c)
function T.bf(b, a, x)
  local ax = T.AXES[a]
  local rc, expo, super = b[ax[1]] / 100, b[ax[2]] / 100, b[ax[3]] / 100
  local ax1 = math.abs(x)
  if expo > 0 then x = x * ax1 ^ 3 * expo + x * (1 - expo) end
  if rc > 2 then rc = rc + 14.54 * (rc - 2) end
  local r = 200 * rc * x
  if super > 0 then r = r / math.min(1, math.max(0.01, 1 - ax1 * super)) end
  return r
end
-- QUICK rates: deg/s at stick x, as Betaflight's applyQuickRates
function T.quick(b, a, x)
  local ax = T.AXES[a]
  local rc, maxd, expo = b[ax[1]] * 2, math.max(b[ax[3]] * 10, b[ax[1]] * 2), b[ax[2]] / 100
  local ax1 = math.abs(x)
  local sf = (maxd / rc - 1) / (maxd / rc)
  local c = ax1 ^ 3 * expo + ax1 * (1 - expo)
  return x * rc / math.min(1, math.max(0.01, 1 - c * sf))
end
-- KISS and Raceflight: deg/s at stick x, as Betaflight's applyKissRates / applyRaceFlightRates (fc/rc.c)
function T.kiss(b, a, x)
  local ax = T.AXES[a]
  local curve = b[ax[2]] / 100
  local use = 1 / math.max(0.01, math.min(1, 1 - math.abs(x) * b[ax[3]] / 100))
  return 2000 * use * (x ^ 3 * curve + x * (1 - curve)) * b[ax[1]] / 1000
end
function T.rf(b, a, x)
  local ax = T.AXES[a]
  return 10 * b[ax[1]] * (1 + 0.01 * b[ax[2]] * (x * x - 1)) * x * (1 + math.abs(x) * b[ax[3]] * 0.01)
end
-- Configurator's own values when the Rates Type changes (RatesSubTab.vue, setDefaultsForRatesType): it starts
-- the new type from these, it does not convert. { rc, expo, rate } bytes, the same for every axis
T.DEFAULTS = { BETAFLIGHT = { 100, 0, 70 }, KISS = { 100, 0, 70 }, RACEFLIGHT = { 37, 50, 80 }, ACTUAL = { 7, 0, 67 },
  QUICK = { 100, 0, 67 } }
function T.defaults(b, to)
  local d, n = T.DEFAULTS[to], T.copy(b)
  if not d then return nil end
  for a = 1, 3 do local ax = T.AXES[a]; n[ax[1]], n[ax[2]], n[ax[3]] = d[1], d[2], d[3] end
  for i, v in pairs(T.RTYPE) do if v == to then n[23] = i end end
  return n
end
-- deg/s at stick x for the types we can draw; nil for the rest
-- (Betaflight caps every type at the axis' rate_limit, MSP 111 bytes 17-22, default 1998)
function T.raw(ty, b, a, x)                -- (the conversion fits the feel, so it uses the uncapped curve)
  if ty == "ACTUAL" then return T.actual(b, a, x) elseif ty == "BETAFLIGHT" then return T.bf(b, a, x)
  elseif ty == "QUICK" and b[T.AXES[a][1]] > 0 then return T.quick(b, a, x)
  elseif ty == "KISS" then return T.kiss(b, a, x) elseif ty == "RACEFLIGHT" then return T.rf(b, a, x) end
end
function T.curve(ty, b, a, x)
  local r = T.raw(ty, b, a, x)
  local k = 15 + 2 * a
  local lim = r and b[k + 1] and (b[k] + b[k + 1] * 256)
  if lim and lim > 0 then r = math.max(-lim, math.min(lim, r)) end
  return r
end

-- rates type switch: the same feel in the other type. The centre (slope at the middle) sets the base; expo and
-- the rest are fitted at 1/4, 1/2, 3/4, 0.9 and full stick (within ~5 % of max). Only ACTUAL <-> BETAFLIGHT.
local XS = { 0.25, 0.5, 0.75, 0.9, 1 }
local function err(f, ref)
  local e = 0
  for _, x in ipairs(XS) do local d = f(x) - ref[x]; e = e + d * d end
  return e
end
local function cut(v, lo, hi) return math.max(lo, math.min(hi, math.floor(v + 0.5))) end
-- T.convertJob(b, to) -> job; each job() tries 7 expo values of one axis (~3 000 instructions, so a radio refresh
-- stays under the CPU limit) and returns the new bytes when all three axes are done, nil before.
-- T.convert(b, to) runs it at once (PC, tests).
function T.convertJob(b, to)
  local from = T.RTYPE[b[23]]
  if not (from == "ACTUAL" or from == "BETAFLIGHT") or not (to == "ACTUAL" or to == "BETAFLIGHT") or from == to then return nil end
  local n, t, a, e = T.copy(b), T.copy(b), 1, 0
  t[23] = to == "ACTUAL" and 3 or 0
  local ref, maxr, centre, best, bestE
  return function()
    local ax = T.AXES[a]
    if e == 0 then                                    -- a new axis: its curve in the old type
      ref, best, bestE = {}, nil, nil
      for _, x in ipairs(XS) do ref[x] = T.raw(from, b, a, x) end
      maxr = ref[1]
      centre = (T.raw(from, b, a, 0.01) - T.raw(from, b, a, 0)) / 0.01
    end
    for _ = 1, 7 do                                   -- expo in steps of 0.05: the rest follows from centre and max
      if e > 100 then break end
      if to == "ACTUAL" then
        t[ax[1]], t[ax[3]], t[ax[2]] = cut(centre / 10, 1, 200), cut(maxr / 10, 1, 200), e
      else
        local rc = centre / (200 * math.max(0.01, 1 - e / 100))
        if rc > 2 then rc = (rc + 14.54 * 2) / 15.54 end      -- undo Betaflight's boost above 2.0
        local eff = rc > 2 and rc + 14.54 * (rc - 2) or rc
        t[ax[1]], t[ax[2]], t[ax[3]] = cut(rc * 100, 1, 255), e, cut((1 - 200 * eff / math.max(1, maxr)) * 100, 0, 100)
      end
      local ee = err(function(x) return T.raw(to, t, a, x) end, ref)
      if not bestE or ee < bestE then best, bestE = { t[ax[1]], t[ax[2]], t[ax[3]] }, ee end
      e = e + 5
    end
    if e <= 100 then return nil end
    n[ax[1]], n[ax[2]], n[ax[3]] = best[1], best[2], best[3]
    t[ax[1]], t[ax[2]], t[ax[3]] = best[1], best[2], best[3]
    if a < 3 then a, e = a + 1, 0; return nil end
    n[23] = t[23]
    return n
  end
end
function T.convert(b, to)
  local job = T.convertJob(b, to)
  if not job then return nil end
  local r
  repeat r = job() until r
  return r
end

-- simplified tuning: what Betaflight's Configurator shows, byte number, range (0..200 = 0.00..2.00, step 5)
-- order and names as the Configurator's PID Tuning tab (ref: PAGES/simplified_tuning.lua)
T.SIMPLE = {
  { "Damping", 5, "D Gains" }, { "Tracking", 6, "P&I Gains" }, { "Stick Response", 8, "FF Gains" },
  { "Dynamic Damping", 7, "D Max" }, { "Drift - Wobble", 4, "I Gains" }, { "Pitch Damping", 3, "Pitch:Roll D" },
  { "Pitch Tracking", 9, "Pitch:Roll P,I&FF" }, { "Master Multiplier", 2, "" },
}
T.PIDMODE = { [0] = "OFF", "RP", "RPY" }
-- simplified filter sliders, same message (names as PAGES/simplified_tuning.lua): { name, byte, min, max, on/off }
T.FILT = { { "Gyro Tuning", 36, 0, 1, true }, { "Gyro Multiplier", 37, 10, 200 }, { "D Tuning", 18, 0, 1, true }, { "D Multiplier", 19, 10, 200 } }
-- read-back test for 141: only the bytes QuadDeck edits. Betaflight recalculates the filter cutoffs
-- (and other derived bytes) from the sliders on the write, so a whole-message compare always fails.
local EDIT140 = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 18, 19, 36, 37 }
function T.check140(new)
  return function(back)
    if not back then return false end
    for _, i in ipairs(EDIT140) do if back[i] ~= new[i] then return false, i end end
    return true
  end
end
function T.filtShow(f, v) if f[5] then return v == 1 and "ON" or "OFF" end return string.format("%.2f", v / 100) end

-- what a write changes, as lines for the confirm sheet: "Roll Center Sensitivity 70 > 75" (rates 111, PIDs 140)
local AXN = { "Roll", "Pitch", "Yaw" }
function T.changeLines(read, old, new)
  local out = {}
  if read == 140 then
    for _, f in ipairs(T.SIMPLE) do
      local a, b = old[f[2]], new[f[2]]
      if a and b and a ~= b then out[#out + 1] = string.format("%s %.2f > %.2f", f[1], a / 100, b / 100) end
    end
    for _, f in ipairs(T.FILT) do
      local a, b = old[f[2]], new[f[2]]
      if a and b and a ~= b then out[#out + 1] = f[1] .. " " .. T.filtShow(f, a) .. " > " .. T.filtShow(f, b) end
    end
    return out
  end
  local t0, t1 = T.RTYPE[old[23]], T.RTYPE[new[23]]
  if t0 ~= t1 then
    out[1] = "Rates Type " .. tostring(t0) .. " > " .. tostring(t1)
    for a = 1, 3 do
      local m0, m1 = T.curve(t0, old, a, 1), T.curve(t1, new, a, 1)
      if m0 and m1 then out[#out + 1] = string.format("%s max %d > %d °/s", AXN[a], math.floor(m0 + 0.5), math.floor(m1 + 0.5)) end
    end
    return out
  end
  for _, f in ipairs(T.THR) do
    local i = f[2]
    if old[i] and new[i] and old[i] ~= new[i] then out[#out + 1] = "Throttle " .. f[1] .. " " .. f[5](old[i]) .. " > " .. f[5](new[i]) end
  end
  local cols = T.COLS[t1] or T.COLS.OTHER
  for a = 1, 3 do
    for c = 1, 3 do
      local i = T.byte(a, c)
      if old[i] ~= new[i] and old[i] and new[i] then
        out[#out + 1] = AXN[a] .. " " .. (T.LONG[cols[c][1]] or cols[c][1]) .. " " .. cols[c][2](old[i]) .. " > " .. cols[c][2](new[i])
      end
    end
  end
  return out
end
function T.simple(b, api)
  if not b or #b < 53 then return nil end
  return { bytes = b, on = b[1] ~= 0, writable = known(api) }
end

-- MSP 142 (calculate simplified PIDs, nothing saved): request = the first 17 bytes of 140; reply per axis
-- P, I, D, D min (u8) and F (u16) → { { P, I, D, Dmin, F }, ... roll, pitch, yaw } or nil
function T.pidReq(b) local r = {}; for i = 1, 17 do r[i] = b[i] or 0 end; return r end
function T.pids(b)
  if not b or #b < 18 then return nil end
  local out = {}
  for ax = 0, 2 do
    local o = ax * 6
    out[ax + 1] = { b[o + 1], b[o + 2], b[o + 3], b[o + 4], b[o + 5] + b[o + 6] * 256 }
  end
  return out
end
-- "Roll P 45>48 D 32>35" for the terms that change (P, I, D, FF), roll and pitch
function T.pidLine(a, b)
  if not (a and b) then return nil end
  local names, parts = { "P", "I", "D", nil, "FF" }, {}
  for ax, an in ipairs({ "Roll", "Pitch" }) do
    local t = {}
    for k = 1, 5 do
      if names[k] and a[ax][k] ~= b[ax][k] then t[#t + 1] = names[k] .. " " .. a[ax][k] .. ">" .. b[ax][k] end
    end
    if #t > 0 then parts[#parts + 1] = an .. " " .. table.concat(t, " ") end
  end
  return #parts > 0 and table.concat(parts, "   ") or "Same PIDs"
end

function T.copy(b) local c = {}; for i = 1, #b do c[i] = b[i] end; return c end
function T.diff(a, b)
  local n = 0
  for i = 1, math.max(#a, #b) do if a[i] ~= b[i] then n = n + 1 end end
  return n
end
function T.hex(b) local t = {}; for i = 1, #b do t[i] = string.format("%02X", b[i]) end; return table.concat(t) end
function T.unhex(s)
  local b = {}
  for h in string.gmatch(s or "", "%x%x") do b[#b + 1] = tonumber(h, 16) end
  return b
end

--[[ The write path. writer(msp, P, apiFn) -> W; W.run(readCmd, writeCmd, new, onDone, onStep, prof)
  1. STATUS_EX: refuse if armed, or if the FC's profile is not the one the values were read from (prof);
     then read again: refuse unless held(fresh) (the FC still holds what the edit started from)
  2. write (never sent twice: on a timeout it is read back to see if it landed)   3. EEPROM_WRITE 250
  4. read back   5. verify byte by byte
  onDone(ok, msg, back, kind): kind "saved" | "active" (in use until power off) | "unknown" | "none" (nothing written)
  The caller has already: validated the layout, shown the confirm screen, backed up the old bytes. ]]
function T.writer(msp, P, api)
  local W = { busy = false }
  -- check(back) -> ok, byte: a read-back test of its own when the read and the write differ in shape
  -- try: written and read back without MSP_EEPROM_WRITE (Betaflight runs it from RAM; a power cycle undoes it)
  function W.run(readCmd, writeCmd, new, done, step, prof, check, try, held)
    if W.busy then return done(false, "Busy", nil, "none") end
    W.busy = true
    local function fin(ok, msg, back, kind) W.busy = false; done(ok, msg, back, kind or (ok and "saved" or "none")) end
    local function s(n) if step then step(n) end end
    local function same(back)
      if not back then return false end
      if check then return check(back) end
      for i = 1, #new do if back[i] ~= new[i] then return false, i end end
      return true
    end
    local function verify()                           -- try: read back only, nothing saved
      s("Checking")
      msp.request(readCmd, nil, function(back, e3)
        if not back or e3 then return fin(false, "No reply to the check", nil, "unknown") end
        local ok, at = same(back)
        if not ok then return fin(false, "Check failed at byte " .. at, back, "unknown") end
        fin(true, "Trying - not saved", back, "trying")
      end)
    end
    local function save()
      if try then return verify() end
      s("Saving")
      msp.request(250, nil, function(_, e2)
        if e2 then return fin(false, "The save was not acknowledged: unplugging the battery undoes it", nil, "active") end
        s("Checking")
        msp.request(readCmd, nil, function(back, e3)
          if not back or e3 then return fin(false, "No reply to the check", nil, "unknown") end
          local ok, at = same(back)
          if not ok then return fin(false, "Check failed at byte " .. at, back, "unknown") end
          fin(true, "Saved and checked", back)
        end)
      end, true)
    end
    s("Checking disarmed")
    msp.request(150, nil, function(b, err)
      if not b or err then return fin(false, "No reply from the FC. Check the battery is plugged in") end
      local st = P.statusEx(b, api())
      if not st or st.armed then return fin(false, "Armed - nothing written") end
      local was, now = prof and (prof.pid or prof.rate), prof and (prof.pid and st.pidProfile or st.rateProfile)
      if was and now ~= was then
        return fin(false, "Profile changed on the FC (was " .. was .. ", now " .. tostring(now) .. "). Reopen to edit", nil, "none")
      end
      local function write()
        if step and step("Writing") == false then     -- the caller's backup failed: nothing is sent
          return fin(false, "Backup could not be saved (SD card full?) - nothing written")
        end
        msp.request(writeCmd, new, function(_, e1)
          if not e1 then return save() end
          if e1 == "error" then return fin(false, "The FC refused the write - nothing changed") end
          if e1 == "refused" then return fin(false, (msp.why or "Not safe") .. " - nothing written") end
          if e1 ~= "timeout" then                       -- cancelled (link lost, armed): the frames may have landed
            return fin(false, "Interrupted - the FC may run the new values until power-off. Reopen to check", nil, "unknown")
          end
          s("Checking")
          msp.request(readCmd, nil, function(back)
            if same(back) then return save() end
            fin(false, back and "No reply to the write - nothing changed" or "No reply to the write or the check",
              nil, back and "none" or "unknown")
          end)
        end, true)
      end
      if not held then return write() end
      s("Reading")
      msp.request(readCmd, nil, function(cur)          -- changed since it was read (Configurator, another radio)?
        if not cur then return fin(false, "No reply from the FC. Check the battery is plugged in") end
        if not held(cur) then return fin(false, "Changed on the FC since it was read - nothing written", cur) end
        write()
      end)
    end)
  end
  return W
end

return T
