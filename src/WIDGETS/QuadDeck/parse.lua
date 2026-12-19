--[[
  QuadDeck · MSP reply parsers (Betaflight). Each takes the reply bytes (1-based) and returns a table,
  or nil + reason when the reply is too short. Missing data stays nil: the UI hides it, never shows 0.
  Layouts from Betaflight src/main/msp/msp.c; API version picks the arming flag names.
]]
local P = {}

local function u8(b, i) return b[i] end
local function u16(b, i) return b[i + 1] and b[i] + b[i + 1] * 256 end
-- plain arithmetic: the top bit does not fit EdgeTX's signed 32-bit integers
local function u32(b, i) return b[i + 3] and b[i] + b[i + 1] * 256 + b[i + 2] * 65536 + b[i + 3] * 16777216.0 end
local function str(b, from, to)
  local t = {}
  for i = from, math.min(to, #b) do
    if b[i] >= 32 and b[i] < 127 then t[#t + 1] = string.char(b[i]) end
  end
  return (string.gsub(table.concat(t), "^%s*(.-)%s*$", "%1"))
end
local function bits(v, n)          -- list of set bit numbers in v (a number up to 2^32)
  local out = {}
  for i = 0, n - 1 do
    if v < 1 then break end
    if v % 2 >= 1 then out[#out + 1] = i end
    v = math.floor(v / 2)
  end
  return out
end
P.bits = bits

-- MSP_API_VERSION 1
function P.api(b)
  if #b < 3 then return nil, "short" end
  return { protocol = b[1], major = b[2], minor = b[3], v = b[2] + b[3] / 100 }
end

-- MSP_FC_VARIANT 2, MSP_FC_VERSION 3 (2025+: year since 2000, month, patch, then the version text),
-- MSP_BOARD_INFO 4 (board name if set, else target name, else the 4-letter id)
local FW = { BTFL = "Betaflight", INAV = "INAV", EMUF = "EmuFlight" }
function P.variant(b) local s = str(b, 1, 4); return FW[s] or s end
function P.fcVersion(b)
  if #b < 3 then return nil end
  if #b > 4 and b[4] > 0 then return str(b, 5, 4 + b[4]) end
  return (b[1] >= 25 and (2000 + b[1]) or b[1]) .. "." .. b[2] .. "." .. b[3]
end
function P.board(b)
  local n = b[9]
  if not n then return str(b, 1, 4) end
  local m = b[10 + n]
  return m and m > 0 and str(b, 11 + n, 10 + n + m) or n > 0 and str(b, 10, 9 + n) or str(b, 1, 4)
end

-- MSP_NAME 10
function P.name(b) return { name = str(b, 1, #b) } end

-- MSP_UID 160: three 32-bit words, shown and stored as 24 hex digits
function P.uid(b)
  if #b < 12 then return nil, "short" end
  local t = {}
  for i = 1, 12 do t[i] = string.format("%02X", b[i]) end
  return { uid = table.concat(t) }
end

--[[ Arming disable flags: Betaflight's own names (runtime_config.c armingDisableFlagNames), bit order,
  checked against 4.3 / 4.4 / 4.5 / 2025.12 / 2026.12 source. Bits a table does not know show as
  "FLAG n" (never guessed); the FC's last flag is always the ARM switch. ]]
local A44 = { [0] = "NOGYRO", "FAILSAFE", "RXLOSS", "BADRX", "BOXFAILSAFE", "RUNAWAY", "CRASH", "THROTTLE",
  "ANGLE", "BOOTGRACE", "NOPREARM", "LOAD", "CALIB", "CLI", "CMS", "BST", "MSP", "PARALYZE", "GPS",
  "RESCUE_SW", "RPMFILTER", "REBOOT_REQD", "DSHOT_BBANG", "NO_ACC_CAL", "MOTOR_PROTO", "ARMSWITCH" }
local A46, A47, A49 = {}, {}, {}
for k, v in pairs(A44) do A46[k] = v; A47[k] = v end
A46[3], A46[20] = "NOT_DISARMED", "DSHOT_TELEM"                       -- BF 4.5 (API 1.46)
A47[3], A47[20] = "NOT_DISARMED", "DSHOT_TELEM"                       -- BF 2025.12 (API 1.47)
A47[25], A47[26], A47[27], A47[28] = "FLIP_SWITCH", "ALT_HOLD_SW", "POS_HOLD_SW", "ARM_SWITCH"
for k, v in pairs(A47) do A49[k] = v end
A49[28], A49[29] = "AUTOPILOT_SW", "ARM_SWITCH"                     -- BF 2026.12 (API 1.49)

function P.armFlagName(bit, count, api)
  local t = (not api or api < 1.46) and A44 or api < 1.47 and A46 or api < 1.48 and A47 or api < 1.50 and A49 or nil
  if t and t[bit] then return t[bit] end
  if count > 0 and bit == count - 1 then return "ARM_SWITCH" end
  return "FLAG " .. bit
end

-- MSP_STATUS_EX 150. armed = box bit 0 (ARM is always the first box).
function P.statusEx(b, api)
  if #b < 16 then return nil, "short" end
  local modes = u32(b, 7)
  local s = { cycle = u16(b, 1), sensors = u16(b, 5), modeBits = modes, armed = modes % 2 >= 1,
    pidProfile = b[11] + 1, cpu = u16(b, 12), pidCount = b[14], rateProfile = b[15] + 1 }
  local i = 17 + b[16]                       -- skip the extra mode-flag bytes
  local count = b[i]
  local f = u32(b, i + 1)
  if not count or not f then return nil, "short" end
  s.flagCount, s.flags = count, {}
  for _, n in ipairs(bits(f, 32)) do s.flags[#s.flags + 1] = P.armFlagName(n, count, api) end
  s.rebootNeeded = b[i + 5] and b[i + 5] % 2 == 1 or false
  -- rate profile count follows the core temperature on newer firmware; older ones had 6
  local ct = (api or 0) >= 1.46 and u16(b, i + 6)
  s.coreTemp = ct and ct > 0 and ct < 150 and ct or nil  -- FC processor °C (0 = no sensor)
  local rc = b[i + 8]
  s.rateCount = rc and rc >= 1 and rc <= 8 and rc or ((api or 0) >= 1.44 and 4 or 6)
  return s
end

-- MSP_ESC_SENSOR_DATA 134: count, then per motor temp °C (u8) + rpm (u16). 0 °C = not reported
-- (needs ESC telemetry or extended DShot telemetry). Returns the hottest, or nil.
function P.escTemp(b)
  local n, hot = b and b[1] or 0, nil
  for k = 0, n - 1 do
    local t = b[2 + k * 3]
    if t and t > 0 and t < 200 and (not hot or t > hot) then hot = t end
  end
  return hot
end

--[[ Mode permanent IDs (stable across Betaflight versions, src/main/msp/msp_box.c).
  Unknown IDs show as "MODE n". ]]
local BOX = { [0] = "ARM", "ANGLE", "HORIZON", "ALTHOLD", "ANTI GRAVITY", "MAG", "HEADFREE", "HEADADJ",
  "CAMSTAB", [11] = "POSHOLD", [12] = "PASSTHRU", [13] = "BEEPER", [15] = "LEDLOW", [17] = "CALIB",
  [19] = "OSD OFF", [20] = "TELEMETRY", [23] = "SERVO1", [24] = "SERVO2", [25] = "SERVO3",
  [26] = "BLACKBOX", [27] = "FAILSAFE", [28] = "AIRMODE", [29] = "3D", [30] = "FPV ANGLE MIX",
  [31] = "BLACKBOX ERASE", [32] = "CAMERA 1", [33] = "CAMERA 2", [34] = "CAMERA 3", [35] = "FLIP OVER AFTER CRASH",
  [36] = "PREARM", [37] = "GPS BEEP", [39] = "VTX PIT MODE", [40] = "USER1", [41] = "USER2",
  [42] = "USER3", [43] = "USER4", [44] = "PID AUDIO", [45] = "PARALYZE", [46] = "GPS RESCUE",
  [47] = "ACRO TRAINER", [48] = "VTX CTRL OFF", [49] = "LAUNCH CONTROL", [50] = "MSP OVERRIDE",
  [51] = "STICK CMD OFF", [52] = "BEEPER MUTE", [53] = "READY", [54] = "LAP TIMER RESET", [55] = "CHIRP" }
function P.boxName(id) return BOX[id] or ("MODE " .. id) end
-- the short names pilots say, for the small FLY chips
local SHORT = { ["FLIP OVER AFTER CRASH"] = "TURTLE", ["LAUNCH CONTROL"] = "LAUNCH" }
function P.shortName(id) local n = P.boxName(id); return SHORT[n] or n end

-- MSP_BOXIDS 119: permanent ID per box, in box-bit order (bit n of STATUS_EX = ids[n+1])
function P.boxIds(b)
  local ids = {}
  for i = 1, #b do ids[i] = b[i] end
  return ids
end

-- MSP_MODE_RANGES 34: {id, aux (0 = AUX1), lo, hi} in µs; empty slots (lo == hi) dropped
function P.modeRanges(b)
  if #b % 4 ~= 0 then return nil, "length" end
  local out = {}
  for i = 1, #b, 4 do
    if b[i + 3] > b[i + 2] then
      out[#out + 1] = { slot = (i + 3) / 4, id = b[i], aux = b[i + 1], lo = 900 + 25 * b[i + 2], hi = 900 + 25 * b[i + 3] }
    end
  end
  return out
end

-- MSP_MODE_RANGES_EXTRA 238 (API 1.41+): per slot {id, logic 0 OR / 1 AND, linked id}; adds to ranges
function P.modeExtra(b, ranges)
  local n = b[1]
  if not n or #b < 1 + 3 * n then return nil, "short" end
  for _, r in ipairs(ranges) do
    local k = 2 + 3 * (r.slot - 1)
    if r.slot <= n and b[k] == r.id then r.logic = b[k + 1] == 1 and "AND" or "OR"; r.linked = b[k + 2] ~= 0 and b[k + 2] or nil end
  end
  return ranges
end

-- MSP_BATTERY_CONFIG 32 (13 bytes): thresholds in V, capacity, meter sources
-- currentMeterSource: 0 none, 1 ADC (real sensor), 2 virtual (estimated), 3 ESC, 4 MSP
function P.batteryConfig(b)
  if #b < 7 then return nil, "short" end
  local c = { min = b[1] / 10, max = b[2] / 10, warn = b[3] / 10, capacity = u16(b, 4), vSource = b[6], iSource = b[7] }
  if #b >= 13 then c.min, c.max, c.warn = u16(b, 8) / 100, u16(b, 10) / 100, u16(b, 12) / 100 end
  c.realCurrent = c.iSource == 1 or c.iSource == 3   -- ADC or ESC sensor; virtual / none = estimated
  return c
end

-- MSP_VTX_CONFIG 88: video class only (analog / digital / none), never a brand
local VTX_KIND = { [1] = "analog", [3] = "analog", [4] = "analog", [5] = "digital" }
function P.vtx(b)
  if #b < 1 then return nil, "short" end
  local v = { type = b[1], kind = VTX_KIND[b[1]] }
  if #b >= 5 then v.band, v.channel, v.power, v.pit = b[2], b[3], b[4], b[5] == 1 end
  if #b >= 7 then v.freq = u16(b, 6) end
  if #b >= 15 and b[12] == 1 then v.bands, v.channels, v.powers = b[13], b[14], b[15] end   -- VTX table (API 1.42+)
  return v
end

-- MSP_VTXTABLE_BAND 137 (asked per band): name, letter, frequencies. nil when the layout does not check out
function P.vtxBand(b, want)
  if #b < 4 or b[1] ~= want or b[2] > 16 then return nil, "layout" end
  local n = b[2]
  local i = 3 + n
  local band = { name = str(b, 3, 2 + n), letter = b[i] and string.char(b[i]) or "?", count = b[i + 2], freqs = {} }
  if not band.count or band.count < 1 or band.count > 8 or #b < i + 2 + band.count * 2 then return nil, "layout" end
  for k = 1, band.count do
    local f = u16(b, i + 1 + k * 2)
    if f ~= 0 and (f < 4900 or f > 6100) then return nil, "layout" end
    band.freqs[k] = f
  end
  return band
end

-- MSP_VTXTABLE_POWERLEVEL 138 (asked per level): value and label
function P.vtxPower(b, want)
  if #b < 4 or b[1] ~= want or b[4] > 8 or #b < 4 + b[4] then return nil, "layout" end
  return { value = u16(b, 2), label = str(b, 5, 4 + b[4]) }
end

-- MSP_MIXER_CONFIG 42: frame type and motor direction ("props out" = yaw_motors_reversed). Read-only.
local MIXERS = { [1] = { "Tri", 3 }, [3] = { "Quad X", 4 }, [2] = { "Quad +", 4 }, [10] = { "Hex X", 6 },
  [7] = { "Hex +", 6 }, [11] = { "Octo X8", 8 }, [12] = { "Octo flat +", 8 }, [13] = { "Octo flat X", 8 },
  [26] = { "Quad X 1234", 4 } }                    -- mixerMode_e (flight/mixer.h)
function P.mixer(b)
  if #b < 2 then return nil, "short" end
  local m = MIXERS[b[1]]
  if not m or b[2] > 1 then return nil, "layout" end
  return { name = m[1], motors = m[2], propsOut = b[2] == 1 }
end

-- MSP_DATAFLASH_SUMMARY 70: on-board blackbox chip; nil when there is none
function P.flash(b)
  if #b < 13 then return nil, "short" end
  local total, used = u32(b, 6), u32(b, 10)
  if b[1] % 4 < 2 or not total or total == 0 then return nil, "none" end   -- bit 1 = supported
  return { total = total, used = used, pct = math.floor(used / total * 100 + 0.5) }
end

-- MSP_VOLTAGE_METER_CONFIG 56 / MSP_CURRENT_METER_CONFIG 40: the battery meter (id 10). Each meter is a
-- sub-frame with its own length, so the layout is checked; anything unexpected = nil (read-only).
function P.meter(b, kind)
  local want = kind == "v" and 5 or 6
  local i, n = 2, b[1] or 0
  for _ = 1, n do
    local len = b[i]
    if not len or len < want or #b < i + len then return nil, "layout" end
    if b[i + 1] == 10 then
      if kind == "v" then return { id = 10, scale = b[i + 3], divval = b[i + 4], divmul = b[i + 5] } end
      local off = u16(b, i + 5); if off >= 32768 then off = off - 65536 end
      local sc = u16(b, i + 3); if sc >= 32768 then sc = sc - 65536 end   -- int16 in Betaflight (a sensor wired backwards is negative)
      return { id = 10, type = b[i + 2], scale = sc, offset = off }
    end
    i = i + 1 + len
  end
  return nil, "no battery meter"
end

return P
