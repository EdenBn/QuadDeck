--[[
  TXLauncher · TUNE: rates (MSP_RC_TUNING 111 → 204) and simplified tuning (140 → 141), plus the one
  write path every FC change goes through (safety rule 1). Pure logic, tested on the PC.
  Byte numbers below are 1-based, as in Betaflight's own TX Lua scripts (PAGES/rates.lua, simplified_tuning.lua).
]]
local T = {}

-- layouts we have checked: anything else is read-only
local function known(api) return api and api >= 1.44 and api < 1.48 end

-- RC_TUNING: per axis { rcRate byte, expo byte, rate byte }; rates type at byte 23
T.AXES = { { 1, 2, 3 }, { 13, 14, 4 }, { 12, 11, 5 } }        -- roll, pitch, yaw
T.RTYPE = { [0] = "BETAFLIGHT", "RACEFLIGHT", "KISS", "ACTUAL", "QUICK" }
-- column titles and how a raw byte shows, per rates type (Betaflight Rates tab)
T.COLS = {
  ACTUAL = { { "Center", function(v) return v * 10 end, 1, 200 }, { "Max °/s", function(v) return v * 10 end, 1, 200 },
             { "Expo", function(v) return string.format("%.2f", v / 100) end, 0, 100 } },
  BETAFLIGHT = { { "RC rate", function(v) return string.format("%.2f", v / 100) end, 1, 255 },
                 { "Super", function(v) return string.format("%.2f", v / 100) end, 0, 100 },
                 { "Expo", function(v) return string.format("%.2f", v / 100) end, 0, 100 } },
}
-- shortcut: RACEFLIGHT / KISS / QUICK show raw numbers with generic titles; add their columns if a user flies them
T.COLS.OTHER = { { "Rate 1", tostring, 0, 255 }, { "Rate 2", tostring, 0, 255 }, { "Expo", tostring, 0, 100 } }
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

-- simplified tuning: what Betaflight's Configurator shows, byte number, range (0..200 = 0.00..2.00, step 5)
T.SIMPLE = {
  { "Master multiplier", 2 }, { "Damping (D)", 5 }, { "Tracking (P&I)", 6 }, { "Stick response (FF)", 8 },
  { "Dynamic damping", 7 }, { "Drift - wobble (I)", 4 },
}
function T.simple(b, api)
  if not b or #b < 53 then return nil end
  return { bytes = b, on = b[1] ~= 0, writable = known(api) }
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

--[[ The write path. writer(msp, P, apiFn) → W; W.run(readCmd, writeCmd, new, onDone, onStep)
  1. STATUS_EX: refuse if armed   2. write   3. EEPROM_WRITE 250   4. read back   5. verify byte by byte
  The caller has already: validated the layout, shown the confirm screen, backed up the old bytes. ]]
function T.writer(msp, P, api)
  local W = { busy = false }
  function W.run(readCmd, writeCmd, new, done, step)
    if W.busy then return done(false, "Busy") end
    W.busy = true
    local function fin(ok, msg, back) W.busy = false; done(ok, msg, back) end
    local function s(n) if step then step(n) end end
    s("Checking disarmed")
    msp.request(150, nil, function(b, err)
      if not b or err then return fin(false, "No reply from the FC") end
      local st = P.statusEx(b, api())
      if not st or st.armed then return fin(false, "Armed - nothing written") end
      s("Writing")
      msp.request(writeCmd, new, function(_, e1)
        if e1 then return fin(false, "Write failed (" .. e1 .. ")") end
        s("Saving")
        msp.request(250, nil, function(_, e2)
          if e2 then return fin(false, "Save failed (" .. e2 .. ") - power-cycle loses it") end
          s("Checking")
          msp.request(readCmd, nil, function(back, e3)
            if not back or e3 then return fin(false, "Read-back failed") end
            for i = 1, #new do
              if back[i] ~= new[i] then return fin(false, "Check failed at byte " .. i) end
            end
            fin(true, "Saved and checked", back)
          end)
        end, true)
      end, true)
    end)
  end
  return W
end

return T
