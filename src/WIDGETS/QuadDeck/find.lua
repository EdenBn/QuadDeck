--[[
  QuadDeck · Find a lost quad. Pure logic (no screen, no sound calls), tested on the PC.
    Fd = newFind()
    st = Fd.step(nowMs, s)   s = { link, armed, rss1, rss2, ant, lq, snr, tpwr, powers, powerIdx, gps, sats }
      rss1 / rss2 dBm (nil if absent), tpwr = mW in use, powers = mW per ELRS power choice (1-based list),
      powerIdx = 1-based index into powers, armed = FC flight mode says armed.
    st = { stage = "finding" | "closing" | "pinpointing", pathLoss, best, trend = "warmer" | "colder" | nil,
           spark (≤ 30 path-loss samples, 1 per s, oldest first), why, hint, peak (facing the strongest way), diversity, tone = { freq, len, pause }
           or nil, want = power index to apply now or nil, canLower, mode, paused, rssi, lq, snr, ant, gps, sats }
  Path loss = TX dBm − best antenna RSSI, smoothed ~1 s. TX dBm per power level is learned from the RSSI step
  (2 s before vs after each change), so the reading stays continuous across power changes.
  Power (auto): down one step after RSSI > −60 dBm and LQ ≥ 90 for 2 s; up one step at once on LQ < 70 or
  RSSI < −95; no link → max. ≥ 4 s between changes. Lowering only when disarmed with link, or lost > 10 s.
    Fd.setMode("auto" | "max")   also ends a manual pause
    Fd.manual(idx) → idx or nil  a manual step; pauses auto. nil = not allowed now (would lower while armed)
    Fd.mute(on)                  tone = nil while muted
    Fd.backup(t)                 { powerIdx, dynamic, rateIdx } as found, before the first change (later calls ignored)
    Fd.restore() → t or nil      the exact saved table; Fd.forget() once it is applied
    Fd.serialize() / Fd.parse(text)   "v=1" + key=value lines for find_state.txt
]]
local floor, max, min, abs, log = math.floor, math.max, math.min, math.abs, math.log
local ARROW = "to"                                 -- radio fonts have no arrow glyph
local SAT, WEAK, LQ_OK, LQ_BAD = -60, -95, 90, 70
local GAP, SAT_FOR, LOST_FOR = 4000, 2000, 10000

local function dbm(mw) return 10 * log(mw) / log(10) end
local function clamp(x) return x < 0 and 0 or x > 1 and 1 or x end

return function()
  local Fd = { mode = "auto", paused = false, muted = false }
  local eff, hist, spark, sparkT = {}, {}, {}, {}   -- eff[mW] = learned TX dBm; hist = { t, rssi, mW } last 2.5 s
  local ema, best, lastT, lastSpark, satSince, lostSince, lastChange, lastDown, hold, prevMw, learn, why
  local saved, last = nil, {}

  local function txDbm(mw) return eff[mw] or dbm(mw) end

  -- slope of the smoothed path loss (dB per ms) from the sample ~5 s ago, or nil
  local function slope(now, pl)
    for j = #spark, 1, -1 do
      if sparkT[j] <= now - 5000 then
        if now - sparkT[j] <= 6500 then return (pl - spark[j]) / (now - sparkT[j]) end
        return nil
      end
    end
  end

  local function label(P, i) return P[i] and (P[i] .. " mW") or "?" end

  function Fd.step(now, s)
    local P = s.powers or {}
    local n, idx = #P, s.powerIdx
    local mw = s.tpwr or (idx and P[idx])
    local rssi = s.rss1 and s.rss2 and max(s.rss1, s.rss2) or s.rss1 or s.rss2
    local up = s.link and rssi and mw and mw > 0
    if s.link then lostSince = nil else lostSince = lostSince or now end

    -- a power change (ours, manual or external): start measuring its real size
    if up and prevMw and mw ~= prevMw then
      local sum, ts, k = 0, 0, 0
      for _, h in ipairs(hist) do
        if h[3] == prevMw and h[1] >= now - 2000 then sum, ts, k = sum + h[2], ts + h[1], k + 1 end
      end
      learn = k >= 3 and { t = now, from = prevMw, to = mw, before = sum / k, bt = ts / k,
        drift = ema and slope(now, ema), sum = 0, ts = 0, n = 0 } or nil
    end
    if not up then learn, hist = nil, {} end
    if mw then prevMw = mw end

    local pl
    if up then
      hist[#hist + 1] = { now, rssi, mw }
      while hist[1][1] < now - 2500 do table.remove(hist, 1) end
      if learn and mw ~= learn.to then learn = nil end
      if learn and now - learn.t > 2500 then
        if learn.n >= 3 then
          -- real step = RSSI change, minus what walking changed meanwhile (5 s trend before the change)
          local gap = learn.ts / learn.n - learn.bt
          local d = learn.sum / learn.n - learn.before + (learn.drift or 0) * gap
          if abs(d - (dbm(learn.to) - dbm(learn.from))) <= 6 then
            local fix = txDbm(learn.from) + d - txDbm(learn.to)
            eff[learn.to] = txDbm(learn.to) + fix
            ema = ema and ema + fix                -- re-base what was read since the change: no jump, no false trend
            for j = 1, #spark do if sparkT[j] >= learn.t then spark[j] = spark[j] + fix end end
          end
        end
        learn = nil
      elseif learn and now - learn.t > 500 then   -- skip the first 0.5 s: telemetry lags the change
        learn.sum, learn.ts, learn.n = learn.sum + rssi, learn.ts + now, learn.n + 1
      end
      local raw = txDbm(mw) - rssi
      local dt = lastT and now - lastT or 0
      ema = ema and ema + (raw - ema) * dt / (1000 + dt) or raw
      best = best and min(best, ema) or ema
      pl = ema
      if not lastSpark or now - lastSpark >= 1000 then
        spark[#spark + 1], sparkT[#sparkT + 1], lastSpark = pl, now, now
        if #spark > 30 then table.remove(spark, 1); table.remove(sparkT, 1) end
      end
    else
      ema = nil
    end
    lastT = now

    local trend
    local sl = pl and slope(now, pl)
    if sl then trend = sl * 5000 < -1 and "warmer" or sl * 5000 > 1 and "colder" or nil end

    local sat = up and rssi > SAT and (s.lq or 0) >= LQ_OK
    satSince = sat and (satSince or now) or nil
    local lqBad = s.lq and s.lq < LQ_BAD
    local weak = s.link and (lqBad or (rssi and rssi < WEAK))
    local canLower = (s.link and not s.armed) or (lostSince ~= nil and now - lostSince > LOST_FOR)

    local want
    if idx and n > 0 and not Fd.paused and (not lastChange or now - lastChange >= GAP) then
      local to, text
      if Fd.mode == "max" or not s.link then
        if idx < n then to, text = n, Fd.mode == "max" and "always max" or "no link" end
      elseif weak and idx < n then
        to, text = idx + 1, lqBad and "link quality low" or "signal weak"
      elseif satSince and now - satSince >= SAT_FOR and idx > 1 and canLower
          and not (hold and now < hold.untl and idx - 1 < hold.idx) then
        to, text = idx - 1, "signal very strong"
      end
      if to then
        -- raised right after lowering: stay at this level a while (no hunting)
        if to > idx and lastDown and now - lastDown < 10000 then hold = { idx = to, untl = now + 30000 } end
        if to < idx then lastDown = now end
        want, lastChange = to, now
        why = (to > idx and "Up " or "Down ") .. P[idx] .. " " .. ARROW .. " " .. label(P, to) .. ": " .. text
      end
    end

    local stage = not s.link and "finding" or (sat and idx == 1) and "pinpointing" or "closing"
    local diversity = s.rss1 and s.rss2 and abs(s.rss1 - s.rss2) > 8 or false
    -- body block: turning on the spot with the radio at your chest, the signal is weakest with the quad behind
    -- you and strongest facing it. Strongest of the last 15 s (and it varied 4 dB+) = facing the quad.
    local peak, level = false, s.link and pl and sl and abs(sl * 5000) <= 1
    if s.link and pl and #spark >= 8 then
      local lo, hi = pl, pl
      for j = max(1, #spark - 14), #spark do lo, hi = min(lo, spark[j]), max(hi, spark[j]) end
      peak = hi - lo >= 4 and pl <= lo + 1
    end
    local hint = stage == "pinpointing" and "Very close: turn on the beeper"
      or peak and "Strongest this way: walk"
      or level and "Not closer: change direction"
      or (s.link and diversity) and "Try stepping sideways"
      or (s.link and #spark < 8) and "Turn slowly, radio to chest" or nil

    -- vario beep: higher and faster when closer; at min power the SNR takes over
    local tone
    if not Fd.muted and pl then
      if stage == "pinpointing" then
        local t = clamp((s.snr or 0) / 15)
        tone = { freq = 1600 + floor(600 * t), len = 50, pause = floor(200 - 150 * t) }
      else
        local t = clamp((130 - pl) / 70)
        tone = { freq = 400 + floor(1200 * t), len = 80, pause = floor(900 - 700 * t) }
      end
    end

    last = { idx = idx, P = P, canLower = canLower, now = now }
    return { stage = stage, pathLoss = pl, best = best, trend = trend, spark = spark, why = why, hint = hint, peak = peak,
      diversity = diversity, tone = tone, want = want, canLower = canLower, mode = Fd.mode, paused = Fd.paused,
      rssi = rssi, lq = s.lq, snr = s.snr, ant = s.ant, gps = s.gps, sats = s.sats }
  end

  -- which way to walk, for the page's big arrow: "up" closer, "down" farther, nil on the level; and in words
  function Fd.cue(st)
    if not st or st.stage == "finding" or not st.pathLoss then return nil, "No link yet" end
    if st.peak then return "up", "This way: walk" end
    if st.trend == "warmer" then return "up", "Closer: keep going" end
    if st.trend == "colder" then return "down", "Farther: turn back" end
    return nil, "Try another way"
  end
  function Fd.setMode(m) Fd.mode, Fd.paused = m, false end
  function Fd.mute(on) Fd.muted = on and true or false end

  function Fd.manual(i)
    local cur, P = last.idx, last.P or {}
    if not P[i] or (cur and i < cur and not last.canLower) then return nil end
    Fd.paused, lastChange = true, last.now
    if cur and i ~= cur then
      why = "Manual " .. label(P, cur) .. " " .. ARROW .. " " .. label(P, i)
      if i < cur then lastDown = last.now end
    end
    return i
  end

  function Fd.backup(t)
    if saved or not t then return false end
    saved = {}
    for k, v in pairs(t) do saved[k] = v end
    return true
  end

  function Fd.restore()
    if not saved then return nil end
    local t = {}
    for k, v in pairs(saved) do t[k] = v end
    return t
  end

  function Fd.forget() saved = nil end
  -- a new search: the last one's readings, best and trail go (the learned power steps and the backup stay)
  function Fd.fresh()
    hist, spark, sparkT, last = {}, {}, {}, {}
    ema, best, lastT, lastSpark, satSince, lostSince, lastChange, lastDown, hold, prevMw, learn, why = nil
  end

  function Fd.serialize()
    local keys, out = {}, { "v=1" }
    for k in pairs(saved or {}) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do out[#out + 1] = k .. "=" .. tostring(saved[k]) end
    return table.concat(out, "\n") .. "\n"
  end

  -- true when the text held a saved backup (unknown format version → ignored)
  function Fd.parse(text)
    if not text or string.match(text, "^v=(%d+)") ~= "1" then return false end
    local t, any = {}, false
    for k, v in string.gmatch(text, "([%a_]+)=([^\n\r]*)") do
      if k ~= "v" then
        if v == "true" then t[k] = true elseif v == "false" then t[k] = false else t[k] = tonumber(v) or v end
        any = true
      end
    end
    saved = any and t or nil
    return any
  end

  return Fd
end
