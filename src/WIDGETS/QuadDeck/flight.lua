--[[
  QuadDeck · pack recorder and pack summary (see the guide, "Pack summary" and "Smart features"). Pure logic, tested on the PC.
  F.step(nowMs, s) every refresh; s = { link, armed, v (pack V), cells, a (A), mah, lq, margin,
  thr, ail, ele, rud (-1024..1024) }.
  Session = every arm on one pack. A new pack = first link, or the link came back disarmed with the voltage up
  > 0.1 V/cell. The summary opens 30 s after the last disarm, or when the link drops while disarmed
  (a drop while armed is a failsafe: nothing opens). Re-arming or F.close() closes it.
  The pack is saved by the caller at each disarm (>= 10 s armed), once more when p.final is set, and after 30 s
  lost while armed (p.fsEnd: the flight ended in a failsafe). s.known = false: the FC state is not fresh yet.
]]
local F = {}

-- resting voltage per cell → state of charge % (LiPo). shortcut: LiHV is mapped onto it linearly
-- above 3.7 V; replace with a LiHV table if LiHV estimates look off.
local SOC = { { 3.27, 0 }, { 3.61, 5 }, { 3.69, 10 }, { 3.71, 15 }, { 3.73, 20 }, { 3.75, 25 }, { 3.77, 30 },
  { 3.79, 35 }, { 3.80, 40 }, { 3.82, 45 }, { 3.84, 50 }, { 3.85, 55 }, { 3.87, 60 }, { 3.91, 65 },
  { 3.95, 70 }, { 3.98, 75 }, { 4.02, 80 }, { 4.08, 85 }, { 4.11, 90 }, { 4.15, 95 }, { 4.20, 100 } }
function F.soc(v, hv)
  if hv and v > 3.7 then v = 3.7 + (v - 3.7) * 0.5 / 0.65 end
  if v <= SOC[1][1] then return 0 end
  for i = 2, #SOC do
    local a, b = SOC[i - 1], SOC[i]
    if v <= b[1] then return a[2] + (b[2] - a[2]) * (v - a[1]) / (b[1] - a[1]) end
  end
  return 100
end

function F.median(t)
  if #t == 0 then return nil end
  local c = {}; for i, v in ipairs(t) do c[i] = v end
  table.sort(c)
  local m = math.floor((#c + 1) / 2)
  return #c % 2 == 1 and c[m] or (c[m] + c[m + 1]) / 2
end

local function hist() local h = {}; for i = 0, 20 do h[i] = 0 end; return h end
-- value under which 99 % of the samples fall (ignores the top 1 %: bumps, flips)
local function p99(h, n)
  if n == 0 then return 0 end
  local lim, acc = n * 0.99, 0
  for i = 0, 20 do acc = acc + h[i]; if acc >= lim then return math.min(100, i * 5) end end
  return 100
end

return function()
  local R = { pack = nil, open = false, lastV = nil, wasLink = false, wasArmed = false }

  local function newPack(now)
    R.pack = { arms = 0, armedMs = 0, t0 = nil, mah0 = nil, mah = 0, vLoadMin = nil, lowLoadMs = 0,
      restBefore = nil, restAfter = nil, aPeak = 0, aSum = 0, aN = 0, punch = 0, above80 = 0, inPunch = 0,
      stick = { hist(), hist(), hist() }, stickN = 0, hoverSum = 0, hoverN = 0, win = {},
      line = {}, lineDue = 0, rN = 0, rA = 0, rV = 0, rAA = 0, rAV = 0, minMargin = nil, lastDisarm = nil, shown = false, hv = false, realStart = now,
      fs = {}, mahNow = nil, use = {} }
    R.open = false
  end

  -- volts per cell lost per amp on this pack (from this flight's spread of current); nil until reliable
  function R.sag()
    local p = R.pack
    if not p or p.rN < 50 then return nil end
    local n = p.rN
    local var = p.rAA / n - (p.rA / n) ^ 2
    if var < 4 then return nil end                      -- needs at least ~2 A of spread
    local k = -((p.rAV / n) - (p.rA / n) * (p.rV / n)) / var
    return k > 0 and k < 0.1 and k or nil
  end

  function R.close()
    R.open = false; if R.pack then R.pack.shown = true end
    if R.swap then R.swap = nil; newPack(R.lastT or 0) end   -- the flown pack's summary was shown: now the new one
  end

  function R.step(now, s)
    local pc = s.v and s.cells and s.cells > 0 and s.v > 0 and s.v / s.cells or nil
    -- pack change: first link, or link back with the voltage up
    if s.link and not R.wasLink then
      if not R.pack then newPack(now) else R.back, R.pack.fsEnd = now, nil end
    end
    -- link dropped: opens the summary only if last known state was disarmed; while armed it is a failsafe
    if not s.link and R.wasLink then
      local p = R.pack
      if p and p.armedMs >= 10000 and not R.wasArmed and not p.shown then R.open = true end   -- < 10 s armed: a bench arm
      if p and R.wasArmed and #p.fs < 5 then p.fs[#p.fs + 1] = { math.floor(p.armedMs / 1000), R.lastLq } end
      if R.wasArmed then R.lostAt = now end
    end
    if s.link and s.lq then R.lastLq = s.lq end
    R.wasLink = s.link
    -- lost armed for 30 s: the flight ended in a failsafe; the caller saves it (a radio turned off keeps it)
    local p0 = R.pack
    if not s.link and R.wasArmed and p0 and R.lostAt and now - R.lostAt >= 30000 and p0.armedMs >= 10000 then p0.fsEnd = true end
    if R.back and s.link then
      -- link back: the FC's state comes after the link (s.known = false while it says only "!FS!"), the pack
      -- voltage a moment later; until then the pack is not judged (a stale "armed" kept a fresh pack as the old one)
      local wait = now - R.back
      if s.known ~= nil and wait < 5000 and (s.known == false or (not s.armed and wait < 1000)) then R.lastT = now return end
      R.back = nil
      if pc and R.lastV and pc > R.lastV + 0.1 and not s.armed then   -- armed: back from a sag, the same pack
        -- swapped while the link was gone (a failsafe, then a fresh pack): the flown pack gets its summary first
        if R.pack.armedMs >= 10000 and not R.pack.shown and not R.open then R.swap, R.open = true, true else newPack(now) end
      end
    end
    if R.swap then                                       -- the flown pack stays as it was until its summary closes
      if s.armed then R.swap = nil; newPack(now) else R.lastT, R.wasArmed = now, false return end   -- (seen disarmed)
    end
    if not s.link or not R.pack then return end
    local p = R.pack
    if pc then R.lastV = pc end

    if s.armed then
      if not R.wasArmed then                              -- arm
        p.arms = p.arms + 1
        R.open, p.shown, p.final = false, false, nil
        p.mah0 = p.mah0 or s.mah
      end
      local dt = R.lastT and math.min(500, now - R.lastT) or 0
      p.armedMs = p.armedMs + dt
      if s.mah and p.mah0 then p.mah = s.mah - p.mah0 end
      if s.mah then                                       -- mAh use over the last 30 s, for time left
        p.mahNow = s.mah
        local u = p.use
        if not u[#u] or now - u[#u][1] >= 2000 then u[#u + 1] = { now, s.mah } end
        while #u > 1 and now - u[1][1] > 30000 do table.remove(u, 1) end
      end
      if pc then
        p.vLoadMin = math.min(p.vLoadMin or 99, pc)
        if pc < 3.3 then p.lowLoadMs = p.lowLoadMs + dt end
      end
      if s.a then
        p.aPeak = math.max(p.aPeak, s.a); p.aSum = p.aSum + s.a; p.aN = p.aN + 1
        if pc then                                        -- running sums for sag: V/cell against A
          p.rN = p.rN + 1; p.rA = p.rA + s.a; p.rV = p.rV + pc; p.rAA = p.rAA + s.a * s.a; p.rAV = p.rAV + s.a * pc
        end
      end
      if s.margin then p.minMargin = math.min(p.minMargin or 999, s.margin) end
      -- throttle: punch-outs (> 80 % for > 0.5 s) and time above 80 %
      local thrPct = s.thr and (s.thr + 1024) / 20.48
      if thrPct then
        if thrPct > 80 then
          p.above80 = p.above80 + dt
          p.inPunch = p.inPunch + dt
          if p.inPunch >= 500 and p.inPunch - dt < 500 then p.punch = p.punch + 1 end
        else p.inPunch = 0 end
        -- hover: throttle steady within ±2 % and roll/pitch near centre for 2 s
        local w = p.win
        w[#w + 1] = { now, thrPct, math.abs(s.ail or 0) < 100 and math.abs(s.ele or 0) < 100 }
        while w[1] and now - w[1][1] > 2000 do table.remove(w, 1) end
        if now - (p.realStart or now) > 0 and #w > 3 and w[#w][1] - w[1][1] >= 1800 then
          local lo, hi, calm = 101, -1, true
          for _, x in ipairs(w) do lo = math.min(lo, x[2]); hi = math.max(hi, x[2]); calm = calm and x[3] end
          if calm and hi - lo <= 4 and thrPct > 5 then p.hoverSum = p.hoverSum + thrPct; p.hoverN = p.hoverN + 1 end
        end
      end
      -- stick use per axis
      for k, v in ipairs({ s.ail, s.ele, s.rud }) do
        if v then local b = math.min(20, math.floor(math.abs(v) / 1024 * 20 + 0.5)); p.stick[k][b] = p.stick[k][b] + 1 end
      end
      p.stickN = p.stickN + 1
      -- timeline, one point per 2 s; at 300 points every other one goes and the step doubles (long flights
      -- keep their whole shape). Lows kept as it records, so the summary never scans the line.
      if now >= p.lineDue then
        if #p.line >= 300 then
          local t = {}
          for k = 1, #p.line, 2 do t[#t + 1] = p.line[k] end
          p.line, p.lineStep = t, (p.lineStep or 2000) * 2
        end
        p.lineDue = now + (p.lineStep or 2000)
        p.line[#p.line + 1] = { math.floor(p.armedMs / 1000), pc, s.lq }
        if pc and (not p.lo2 or pc < p.lo2) then p.lo2 = pc end
        if s.lq and (not p.lo3 or s.lq < p.lo3) then p.lo3 = s.lq end
      end
    else
      if R.wasArmed then p.lastDisarm = now; p.line[#p.line + 1] = { math.floor(p.armedMs / 1000), false } end
      if p.arms == 0 and pc and (not s.a or s.a < 1) then   -- resting before the first arm
        p.restBefore = pc; p.hv = s.hv or pc > 4.22   -- the craft says LiHV, or a full one shows it
      end
      if p.lastDisarm then
        local since = now - p.lastDisarm
        if since >= 10000 and since <= 30000 and pc then p.restAfter = pc end
        if since >= 30000 then p.final = true end                 -- rest measured: the pack's last save
        if since >= 30000 and p.armedMs >= 10000 and not p.shown then R.open = true end
      end
    end
    R.wasArmed = s.armed
    R.lastT = now
  end

  -- seconds of flying left before 80 % of the pack is used, at the last 30 s rate; nil when unknown
  -- (needs a real current sensor, the FC capacity and 10 s of samples)
  function R.timeLeft(cap, real)
    local p = R.pack
    if not (p and real and cap and cap > 0 and p.mahNow and R.wasArmed) then return nil end
    local u = p.use
    if #u < 6 then return nil end
    local rate = (u[#u][2] - u[1][2]) / ((u[#u][1] - u[1][1]) / 1000)   -- mAh per second
    if rate <= 0.05 then return nil end
    return math.max(0, math.floor((cap * 0.8 - p.mahNow) / rate))
  end

  -- the numbers the summary shows; cap = FC battery_capacity (mAh), real = real current sensor
  function R.summary(cap, real)
    local p = R.pack
    if not p or p.arms == 0 then return nil end
    local S = { arms = p.arms, time = math.floor(p.armedMs / 1000), mah = real and p.mah or nil,
      pctCap = real and cap and cap > 0 and math.floor(p.mah / cap * 100 + 0.5) or nil,
      vLoadMin = p.vLoadMin, restAfter = p.restAfter, restBefore = p.restBefore,
      aPeak = p.aPeak > 0 and p.aPeak or nil, aAvg = p.aN > 0 and p.aSum / p.aN or nil,
      punch = p.punch, above80 = p.armedMs > 0 and math.floor(p.above80 / p.armedMs * 100 + 0.5) or 0,
      hover = p.hoverN >= 5 and math.floor(p.hoverSum / p.hoverN + 0.5) or nil,
      stick = p.stickN > 20 and { p99(p.stick[1], p.stickN), p99(p.stick[2], p.stickN), p99(p.stick[3], p.stickN) } or nil,
      minMargin = p.minMargin, line = p.line, lineLo = { nil, p.lo2, p.lo3 }, lowLoadMs = p.lowLoadMs }
    -- capacity estimate: mAh ÷ SOC used, only with a real sensor and > 30 % of the pack used
    if real and p.restBefore and p.restAfter and p.mah > 0 then
      local d = (F.soc(p.restBefore, p.hv) - F.soc(p.restAfter, p.hv)) / 100
      if d >= 0.3 then S.capEst = math.floor(p.mah / d / 10 + 0.5) * 10 end
    end
    -- health: at most 3 lines, worst first (per cell thresholds)
    local H = {}
    local r = p.restAfter
    if r then
      if r < 3.0 then H[#H + 1] = { 3, "Rest " .. string.format("%.2f", r) .. " V/cell: possibly damaged - charge slowly" }
      elseif r < 3.3 then H[#H + 1] = { 3, "Over-discharged (" .. string.format("%.2f", r) .. " V/cell at rest)" }
      elseif r < 3.5 then H[#H + 1] = { 2, "Flown deep: " .. string.format("%.2f", r) .. " V/cell at rest" }
      elseif r < 3.6 then H[#H + 1] = { 1, "Rest " .. string.format("%.2f", r) .. " V/cell - land a bit earlier" } end
    end
    if p.vLoadMin and p.vLoadMin < 3.0 then H[#H + 1] = { 3, "Dipped under 3.0 V/cell under load" }
    elseif p.lowLoadMs > 3000 then H[#H + 1] = { 2, string.format("%d s under 3.3 V/cell under load", math.floor(p.lowLoadMs / 1000)) } end
    for _, f in ipairs(p.fs) do
      H[#H + 1] = { 3, string.format("Failsafe at %d:%02d - link lost while armed%s", math.floor(f[1] / 60), f[1] % 60,
        f[2] and string.format(" (LQ was %d%%)", math.floor(f[2])) or "") }
    end
    if S.pctCap and S.pctCap > 90 then H[#H + 1] = { 3, S.pctCap .. " % of the pack used" }
    elseif S.pctCap and S.pctCap > 80 then H[#H + 1] = { 2, S.pctCap .. " % of the pack used" } end
    table.sort(H, function(a, b) return a[1] > b[1] end)
    while #H > 3 do table.remove(H) end
    S.health = H
    return S
  end

  return R
end, F
