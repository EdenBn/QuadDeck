--[[
  QuadDeck · flight log and packs (CRAFT › Logs, CRAFT › Packs). Pure logic, tested on the PC.
    local L = logs(fs, dir [, capBytes])      dir = "/WIDGETS/QuadDeck/logs/", cap 2 MB by default
  fs = { read(path) -> text|nil (whole file), write(path, text) -> bool (atomic: the caller's job),
         del(path), list(dir) -> { names }, size(path) -> bytes|nil }
  L.add(uid, S, line, dt [, rec]) -> bool   once per pack save. S = flight summary (time, vLoadMin, mah, health,
      capEst; the caller may add S.pack = chip number and S.sag = recorder sag()), line = timeline (default
      S.line), dt = getDateTime(). Under 10 s armed = bench arm: nothing written, false.
      rec = the pack's own table, kept between saves: once its line is written, the next save of the same pack
      replaces that line and its timeline (same date, time and file) instead of adding a pack.
  L.ready(uid) -> bool   starts loading <uid>.idx (one craft cached at a time, kept until another uid);
  L.work([n]) -> busy    parses at most n idx lines (default 100) per call: one Lua call stays far
      under EdgeTX's instruction limit. L.close() frees the cache.
  After ready: L.list(uid, today "yyyy-mm-dd") -> day groups, newest first:
      { day, label ("Today" / "Yesterday" / "12 Dec" / "12 Dec 2025"), count, total_s, first }
      (first = index of the group's newest row for L.page).
  L.page(uid, first, n) -> rows first..first+n-1, 1 = newest; row = { i, date, time, armed, pack, minV, mah,
      minLQ, worst, tl, capEst, sag } (tl nil = no timeline, or dropped by the cap).
  L.neighbours(uid, row) -> older, newer (nil at the ends).   L.timeline(uid, row) -> points | nil.
  L.packs(uid) -> { { n, cycles, lastDate, sagTrend, capTrend }, ... sorted by n, then unnumbered
      { n = nil, cycles, lastDate } }. Trends = recent median / base median - 1; nil while learning (< 6).
  Files, each starts with "v=1". No header = v0 (read leniently, rewritten as v1 on the next add).
  A higher version is shown empty and never written (unknown layout = read-only).
    <uid>.idx  one line per pack, oldest first:
               date,time,armed_s,pack,minV_cell,mAh,minLQ,worst_health,tl,capEst,sag
               "gone=<stamp>" lines: every timeline up to that stamp was dropped by the cap.
    <uid>-<yyyymmdd-hhmm>[b-z].tl  one point per line "t,V/cell,LQ"; "t,-" = disarmed gap.
]]
local floor = math.floor
local VER = 1
local MON = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local F = "([^,\r]*)"
local P11 = "^" .. string.rep("([^,]*),", 10) .. F
local P8 = "^" .. string.rep("([^,]*),", 7) .. F     -- v0 lines: the first 8 columns only

local function fields(line)
  local a = { string.match(line, P11) }
  if not a[1] then a = { string.match(line, P8) } end
  if not a[1] or not string.find(a[1], "^%d%d%d%d%-%d%d%-%d%d$") then return nil end   -- cut or foreign line
  return a
end

local function version(text) return tonumber(string.match(text or "", "^v=(%d+)")) end

local function median(t, i, j)
  local c = {}
  for k = i, j do c[#c + 1] = t[k] end
  table.sort(c)
  local m = floor((#c + 1) / 2)
  return #c % 2 == 1 and c[m] or (c[m] + c[m + 1]) / 2
end

-- recent (last ≤ 3) against the base: early life (first 5) or the ≤ 20 before the recent ones
local function trend(t, early)
  local n = #t
  if n < 6 then return nil end
  local r = math.min(3, n - 5)
  local b1, b2 = 1, n - r
  if early then b2 = 5 else b1 = math.max(1, b2 - 19) end
  local base = median(t, b1, b2)
  if base == 0 then return nil end
  return median(t, n - r + 1, n) / base - 1
end

local function dayNum(s)
  local y, m, d = string.match(s or "", "^(%d+)%-(%d+)%-(%d+)")
  y, m, d = tonumber(y), tonumber(m), tonumber(d)
  if not d then return nil end
  if m < 3 then y, m = y - 1, m + 12 end
  return 365 * y + floor(y / 4) - floor(y / 100) + floor(y / 400) + floor((153 * (m - 3) + 2) / 5) + d
end

return function(fs, dir, cap)
  cap = cap or 2 * 1024 * 1024
  local L = {}
  local C                                       -- the cached craft: one at a time (memory)

  local function take(c, line)
    local g = string.match(line, "^gone=([%w%-]+)")
    if g then
      if not c.gone or g > c.gone then c.gone = g end
      return
    end
    local a = fields(line)
    if not a then return end
    c.lines[#c.lines + 1] = line                -- raw line: rows are parsed only when shown
    local day, armed = a[1], tonumber(a[3]) or 0
    local gr = c.groups[#c.groups]
    if not gr or gr.day ~= day then gr = { day = day, count = 0, total_s = 0 }; c.groups[#c.groups + 1] = gr; c.byDay[day] = gr end
    gr.count, gr.total_s, gr.k = gr.count + 1, gr.total_s + armed, #c.lines
    local n = tonumber(a[4])
    local key = n or "none"
    local p = c.packs[key]
    if not p then p = { n = n, cycles = 0, sags = {}, caps = {} }; c.packs[key] = p end
    p.cycles, p.lastDate = p.cycles + 1, day
    local ce, sg = tonumber(a[10] or ""), tonumber(a[11] or "")
    if ce then p.caps[#p.caps + 1] = ce end
    if sg then p.sags[#p.sags + 1] = sg end
  end

  local function open(uid)
    local text = fs.read(dir .. uid .. ".idx") or ""
    local c = { uid = uid, text = text, pos = 1, lines = {}, groups = {}, packs = {}, byDay = {} }
    local v = version(text)
    if v and v > VER then c.text, c.ro = "", true
    elseif v then c.pos = (string.find(text, "\n", 1, true) or #text) + 1 end
    c.done = c.pos > #c.text
    if c.done then c.text = nil end
    C = c
  end

  function L.ready(uid)
    if not C or C.uid ~= uid then open(uid) end
    return C.done
  end

  function L.work(n)
    local c = C
    if not c or c.done then return false end
    local text, pos = c.text, c.pos
    for _ = 1, n or 100 do
      if pos > #text then break end
      local e = string.find(text, "\n", pos, true) or #text + 1
      take(c, string.sub(text, pos, e - 1))
      pos = e + 1
    end
    c.pos = pos
    if pos > #text then c.done, c.text = true, nil end
    return not c.done
  end

  function L.close() C = nil end

  local function cached(uid) return C and C.uid == uid and C.done and C or nil end

  local function row(c, i)
    local a = fields(c.lines[#c.lines - i + 1])
    local tl = a[9] ~= nil and a[9] ~= "" and a[9] or nil
    if tl and c.gone and tl <= c.gone then tl = nil end
    return { i = i, date = a[1], time = a[2], armed = tonumber(a[3]) or 0, pack = tonumber(a[4]),
      minV = tonumber(a[5]), mah = tonumber(a[6]), minLQ = tonumber(a[7]), worst = tonumber(a[8]) or 0,
      tl = tl, capEst = tonumber(a[10] or ""), sag = tonumber(a[11] or "") }
  end

  function L.page(uid, first, n)
    local c = cached(uid)
    if not c then return nil end
    local out = {}
    for i = math.max(1, first), math.min(#c.lines, first + n - 1) do out[#out + 1] = row(c, i) end
    return out
  end

  function L.neighbours(uid, r)
    local c = cached(uid)
    if not (c and r and r.i) then return nil, nil end
    local older = r.i < #c.lines and row(c, r.i + 1) or nil
    local newer = r.i > 1 and r.i - 1 <= #c.lines and row(c, r.i - 1) or nil
    return older, newer
  end

  local function label(day, today)
    local td, dn = dayNum(today), dayNum(day)
    local m = MON[tonumber(string.sub(day, 6, 7))]
    if td and dn == td then return "Today" elseif td and dn == td - 1 then return "Yesterday" end
    if not m then return day end
    local s = tonumber(string.sub(day, 9, 10)) .. " " .. m
    return string.sub(day, 1, 4) ~= string.sub(today or "", 1, 4) and (s .. " " .. string.sub(day, 1, 4)) or s
  end
  -- one day (the screen asks only for the days it shows: a season of days costs nothing)
  function L.day(uid, day, today)
    local c = cached(uid)
    local g = c and c.byDay[day]
    if not g then return nil end
    return { day = day, label = label(day, today), count = g.count, total_s = g.total_s, first = #c.lines - g.k + 1 }
  end
  function L.list(uid, today)
    local c = cached(uid)
    if not c then return nil end
    local out = {}
    for j = #c.groups, 1, -1 do out[#out + 1] = L.day(uid, c.groups[j].day, today) end
    return out
  end

  function L.packs(uid)
    local c = cached(uid)
    if not c then return nil end
    local out, none = {}, nil
    for _, p in pairs(c.packs) do
      local e = { n = p.n, cycles = p.cycles, lastDate = p.lastDate }
      if p.n then
        e.sagTrend, e.capTrend = trend(p.sags, false), trend(p.caps, true)
        out[#out + 1] = e
      else none = e end
    end
    table.sort(out, function(a, b) return a.n < b.n end)
    out[#out + 1] = none
    return out
  end

  function L.timeline(uid, r)
    if not (r and r.tl) then return nil end
    local text = fs.read(dir .. uid .. "-" .. r.tl .. ".tl")
    if version(text) ~= VER then return nil end           -- gone, or a format this version can't read
    local pts = {}
    for t, v, q in string.gmatch(text, "\n([^,\n]*),([^,\n\r]*),?([^,\n\r]*)") do
      t = tonumber(t)
      if v == "-" then v = false else v = tonumber(v) end
      if t then pts[#pts + 1] = { t, v, tonumber(q) } end
    end
    return pts
  end

  -- the same, read in steps: job(n) parses n more points; returns the points when done, nil while busy,
  -- false when the timeline is gone or unreadable (a 300-point file at once is ~10 000 instructions)
  function L.timelineJob(uid, r)
    local text = r and r.tl and fs.read(dir .. uid .. "-" .. r.tl .. ".tl")
    if version(text) ~= VER then return function() return false end end
    local pts, pos = {}, (string.find(text, "\n", 1, true) or #text) + 1
    return function(n)
      for _ = 1, n or 80 do
        local e = string.find(text, "\n", pos, true)
        if not e then return pts end
        local t, v, q = string.match(string.sub(text, pos, e - 1), "^([^,]*),([^,\r]*),?([^,\r]*)")
        pos = e + 1
        t = tonumber(t)
        if t then pts[#pts + 1] = { t, v ~= "-" and tonumber(v) or false, tonumber(q) } end
      end
      return pos > #text and pts or nil
    end
  end

  -- whole folder ≤ cap: oldest timelines go first; each craft's idx notes up to where they are gone
  local function trim(total, tls)
    if total <= cap then return end
    table.sort(tls)
    local gone = {}
    for _, k in ipairs(tls) do
      if total <= cap then break end
      local s, nm = string.match(k, "^(%S+) (.+)$")
      local u = string.match(nm, "^(.+)%-%d+%-%d+%a?%.tl$")
      total = total - (fs.size(dir .. nm) or 0)
      fs.del(dir .. nm)
      if not gone[u] or s > gone[u] then gone[u] = s end
    end
    for u, s in pairs(gone) do
      local p = dir .. u .. ".idx"
      local t = fs.read(p)
      if t and version(t) == VER then
        if string.sub(t, -1) ~= "\n" then t = t .. "\n" end
        fs.write(p, t .. "gone=" .. s .. "\n")
      end
      if C and C.uid == u and (not C.gone or s > C.gone) then C.gone = s end
    end
  end

  -- One pack's log, in small steps so no Lua call nears EdgeTX's instruction limit:
  -- timeline points n at a time, then the two files, then the folder size n files at a time.
  function L.begin(uid, S, line, dt, rec)
    if not (uid and S and dt) or (tonumber(S.time) or 0) < 10 then return nil end
    return { uid = uid, S = S, line = line or S.line or {}, dt = rec and rec.dt or dt, j = 1, out = { "v=1" }, ph = 1, rec = rec }
  end
  function L.step(J, n)
    n = n or 40
    if J.ph == 1 then                                    -- timeline: ≤ 300 points (the last one closes the flight)
      local line, last = J.line, #J.line
      local stop = math.min(last, J.j + n - 1)
      for j = J.j, stop do
        local p = line[j]
        if j < 300 or j == last then
          if p[2] == false then J.out[#J.out + 1] = floor(p[1]) .. ",-"
          else J.out[#J.out + 1] = floor(p[1]) .. "," .. (p[2] and string.format("%.2f", p[2]) or "") .. "," .. (p[3] and floor(p[3]) or "") end
        end
        if p[3] and (not J.lq or p[3] < J.lq) then J.lq = p[3] end
      end
      J.j = stop + 1
      if J.j > last then J.ph = 2 end
      return false
    elseif J.ph == 2 then                                -- the two files
      local uid, S, dt = J.uid, J.S, J.dt
      local idx = dir .. uid .. ".idx"
      local old = fs.read(idx)
      local v = version(old)
      if v and v > VER then J.ok, J.ph = false, 4 return true end   -- newer format: read-only
      if not old or old == "" then old = "v=1\n"
      elseif not v then old = "v=1\n" .. old end          -- v0 → v1: old rows kept, read leniently
      if string.sub(old, -1) ~= "\n" then old = old .. "\n" end   -- a line cut by power loss stays apart
      local rec, tail = J.rec, ""
      local stamp = rec and rec.stamp ~= "" and rec.stamp
      if rec and rec.stamp then                            -- this pack saved before: its line is the last one
        local body = string.gsub(old, "\n+$", "")
        local s0 = string.match(body, "()[^\n]*$")
        while s0 > 1 and string.find(body, "^gone=", s0) do   -- the cap's notes, written after the pack's line
          tail = string.sub(body, s0) .. "\n" .. tail
          body = string.sub(body, 1, s0 - 2)
          s0 = string.match(body, "()[^\n]*$")
        end
        local a = fields(string.sub(body, s0))
        if a and a[1] == rec.day and a[2] == rec.hm and (a[9] or "") == rec.stamp then old = string.sub(body, 1, s0 - 1)
        else tail, stamp = "", nil end                     -- not found: a line of its own
      end
      if not stamp then
        local base = string.format("%04d%02d%02d-%02d%02d", dt.year, dt.mon, dt.day, dt.hour, dt.min)
        stamp = base
        for k = 1, 25 do
          if not fs.size(dir .. uid .. "-" .. stamp .. ".tl") then break end
          stamp = base .. string.char(97 + k)              -- two packs in one minute: b, c, ...
        end
      end
      local tlPath = dir .. uid .. "-" .. stamp .. ".tl"
      local tlOk = #J.line > 0 and fs.write(tlPath, table.concat(J.out, "\n") .. "\n")
      J.out = nil
      local worst, lq = 0, J.lq
      for _, h in ipairs(S.health or {}) do if h[1] > worst then worst = h[1] end end
      local day, hm = string.format("%04d-%02d-%02d", dt.year, dt.mon, dt.day), string.format("%02d:%02d", dt.hour, dt.min)
      local r = table.concat({ day, hm, floor(S.time), S.pack and floor(S.pack) or "",
        S.vLoadMin and string.format("%.2f", S.vLoadMin) or "", S.mah and floor(S.mah) or "", lq and floor(lq) or "",
        worst, tlOk and stamp or "", S.capEst and floor(S.capEst) or "", S.sag and string.format("%.4f", S.sag) or "" }, ",")
      if not fs.write(idx, old .. r .. "\n" .. tail) then
        if tlOk and not (rec and rec.stamp == stamp) then fs.del(tlPath) end
        J.ok, J.ph = false, 4 return true
      end
      if C and C.uid == uid then
        if C.done and not (rec and rec.stamp) then take(C, r) else C = nil end   -- appended: no re-parse; else read again
      end
      if rec then rec.dt, rec.day, rec.hm, rec.stamp = dt, day, hm, tlOk and stamp or "" end
      J.ok, J.ph = true, 3
      return false
    elseif J.ph == 3 then                                -- folder size, then the cap
      if not J.names then J.names, J.i, J.total, J.tls = fs.list(dir) or {}, 1, 0, {} return false end
      local names = J.names
      local stop = math.min(#names, J.i + n - 1)
      for k = J.i, stop do
        local nm = names[k]
        J.total = J.total + (fs.size(dir .. nm) or 0)
        local s = string.match(nm, "^.+%-(%d%d%d%d%d%d%d%d%-%d%d%d%d%a?)%.tl$")
        if s then J.tls[#J.tls + 1] = s .. " " .. nm end   -- space sorts before "b": 1120 < 1120b
      end
      J.i = stop + 1
      if J.i <= #names then return false end
      trim(J.total, J.tls)
      J.ph, J.names, J.tls = 4, nil, nil
    end
    return true
  end
  -- all steps at once (PC tests and tools)
  function L.add(uid, S, line, dt, rec)
    local J = L.begin(uid, S, line, dt, rec)
    if not J then return false end
    while not L.step(J, 100000) do end
    return J.ok
  end

  -- the pack number picked on the summary after its line was written: rewrite field 4 of the last line
  function L.setLastPack(uid, n)
    local idx = dir .. uid .. ".idx"
    local old = fs.read(idx)
    if not old or (version(old) or 0) > VER then return false end
    local body = string.gsub(old, "\n+$", "")
    local s0 = string.match(body, "()[^\n]*$")        -- the last line's start, in one C call (no Lua loop per line)
    local tail = ""
    while s0 > 1 and string.find(body, "^gone=", s0) do   -- the cap's notes, written after the pack's line
      tail = string.sub(body, s0) .. "\n" .. tail
      body = string.sub(body, 1, s0 - 2)
      s0 = string.match(body, "()[^\n]*$")
    end
    local a = fields(string.sub(body, s0))
    if not a then return false end
    a[4] = n and tostring(floor(n)) or ""
    if not fs.write(idx, string.sub(body, 1, s0 - 1) .. table.concat(a, ",") .. "\n" .. tail) then return false end
    if C and C.uid == uid then C = nil end            -- re-read on the next visit
    return true
  end

  return L
end
