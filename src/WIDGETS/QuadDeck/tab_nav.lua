-- QuadDeck · Nav: flight instruments for a quad that has Nav on (CRAFT > Settings > Screen). Opened by tapping the
-- first tab again; never by itself. Loaded the first time it opens: a quad with Nav off never loads this file.
-- © 2026 Eden Banim
return function(U)
local C, F_B, F_S, F_V, K = U.C, U.F_B, U.F_S, U.F_V, U.K
local box, text, live, floor, max, min, tlm = U.box, U.text, U.live, U.floor, U.max, U.min, U.tlm
local rad, deg, sin, cos, sqrt, abs = math.rad, math.deg, math.sin, math.cos, math.sqrt, math.abs
local atan2 = math.atan2 or math.atan

-- one reading for everything, at most 5 times a second (ELRS sends attitude no faster): every object asks get()
local now, at = {}, -100
local function get(wgt)
  local t = getTime()
  if t - at < 20 and t >= at then return now end
  at = t
  local i = wgt.inp or {}
  local n = { link = i.link, lq = i.lq, fm = wgt.st and wgt.st.armed and U.turtleOn(wgt.st) and "TURTLE" or i.fm, v = i.v, mah = i.mah, sats = i.sats, fix = i.gps ~= nil }
  -- Betaflight sends its own pitch, nose down = plus (its MAVLink output flips it): here nose up = plus. Roll right = plus.
  local p, r = tlm("Ptch"), tlm("Roll")
  n.pitch, n.roll = p and -deg(p), r and deg(r)
  n.spd, n.vs = tlm("GSpd"), tlm("VSpd")
  n.hdg = tlm("Hdg") or (tlm("Yaw") and (deg(tlm("Yaw")) % 360))
  n.alt = tlm("Alt")
  local ga = tlm("GAlt")
  if not n.alt and ga then
    if not wgt.st.armed then wgt.navAlt0 = ga end           -- GPS altitude at the arming spot = 0 m
    n.alt = wgt.navAlt0 and ga - wgt.navAlt0 or ga
  end
  local g, h = i.gps, wgt.armSpot
  if g and h then                                       -- flat-earth distance and bearing: exact enough within 100 km
    local dy = (h[1] - g.lat) * 110540
    local dx = (h[2] - g.lon) * 111320 * cos(rad(g.lat))
    n.dist, n.brg = sqrt(dx * dx + dy * dy), (deg(atan2(dx, dy)) + 360) % 360
    if n.hdg then n.rel = ((n.brg - n.hdg + 540) % 360) - 180 end
  end
  n.rescue = n.fm == "RTH" or n.fm == "!FS!"
  now = n
  return n
end

local function fmt(v, f) return v and string.format(f, v) or "-" end
-- the distance home in at most 4 characters: 234 m, 1.25 km, 25.0 km, 250 km
local function km(d) return d < 1000 and tostring(floor(d)) or d < 9995 and string.format("%.2f", d / 1000) or d < 99950 and string.format("%.1f", d / 1000) or tostring(floor(d / 1000)) end

local function page(wgt, W, H)
  local st = wgt.st
  local function N() return get(wgt) end
  local function vc() return N().link and C.text or C.muted end     -- link lost: the last values stay, in grey
  -- top bar: link, satellites, flight mode (orange while GPS rescue or failsafe flies the quad)
  text(8, 6, 90, function() local n = N(); return n.link and ("LQ " .. floor(n.lq or 0)) or "LOST" end, F_B + BOLD,
    function() return N().link and C.text or C.warn end)
  text(96, 9, 80, function() local s = N().sats; return s and ("GPS " .. floor(s)) or "No GPS" end, F_S, C.muted)
  local fmBox = box(W - 112, 4, 108, 28, C.surface, 6)
  live(fmBox, "color", function() return N().rescue and C.warn or C.surface end)
  text(W - 112, 8, 108, function() local n = N(); return n.fm == "RTH" and "RESCUE" or n.fm == "!FS!" and "FAILSAFE" or n.fm or "-" end, F_B,
    function() return N().rescue and C.dark or C.text end, CENTER)

  -- heading tape across the top, centred on the aircraft symbol; the yellow mark is home
  local HY, HH, cx = 36, 28, floor(W / 2)
  local PXD = 2.8
  box(4, HY, W - 8, HH, C.surface, 6)
  local ticks = {}
  for k = 1, 17 do
    ticks[k] = box(0, HY + HH - 8, 2, 8, C.muted)
    live(ticks[k], "x", function()
      local h = N().hdg
      if not h then return -10 end                       -- no heading: an empty tape, not a made-up north
      local x = cx + ((floor(h / 10) + k - 9) * 10 - h) * PXD
      return (x > 8 and x < W - 10) and floor(x) or -10
    end)
  end
  local NAMES = { [0] = "N", [9] = "E", [18] = "S", [27] = "W" }
  for k = 1, 5 do
    local function lab() local h = N().hdg or 0; return (floor(h / 30) + k - 3) % 12 end
    local l = text(0, HY + 2, 30, function() local v = lab() * 3; return NAMES[v] or tostring(v) end, F_S, C.text, CENTER)
    live(l, "x", function()
      local h = N().hdg
      if not h then return -40 end
      local x = cx + ((floor(h / 30) + k - 3) * 30 - h) * PXD - 15
      return (x > 6 and x < W - 36 and abs(x + 15 - cx) > 34) and floor(x) or -40
    end)
  end
  local hb = box(-20, HY + HH - 10, 14, 10, C.accent, 3)
  live(hb, "x", function()
    local r = N().rel
    if not r or abs(r) > 80 then return -20 end      -- off the tape: the arrow below says where
    return floor(cx + r * PXD - 7)
  end)
  box(cx - 26, HY + 2, 52, 22, C.dark, 4)
  text(cx - 26, HY + 4, 52, function() local h = N().hdg; return h and (floor(h + 0.5) % 360 .. "°") or "-" end, F_B + BOLD, vc, CENTER)

  -- attitude: sky, ground cut along the horizon (a clipped polygon in up to 3 triangles), roll pointer, aircraft
  local AX, AY, AW, AH = 68, 68, W - 136, 138
  local acx, acy = floor(AW / 2), floor(AH / 2) + 6
  local A = lvgl.box({ x = AX, y = AY, w = AW, h = AH, scrollBar = false })   -- made now (a parent cannot be a deferred stand-in); the long horizon line would show scroll bars
  lvgl.rectangle(A, { x = 0, y = 0, w = AW, h = AH, color = lcd.RGB(42, 85, 128), filled = true })
  local PP = 2.6
  local geo, gkey                                   -- the horizon only moves when it moved by a pixel / a degree
  local function horizon()
    local n = N()
    local r, p = n.roll or 0, n.pitch or 0
    local key = floor(r + 0.5) * 1000 + floor(p * PP + 0.5)
    if key == gkey then return geo end
    gkey = key
    local a = rad(-r)
    local dx, dy = cos(a), sin(a)
    local ox, oy = acx, acy + p * PP                -- a point on the horizon (nose up: the horizon drops)
    -- ground = the box on the side of the line facing down the screen
    local nx, ny = -dy, dx
    local function side(x, y) return (x - ox) * nx + (y - oy) * ny end
    local poly, pts = {}, { { 0, 0 }, { AW, 0 }, { AW, AH }, { 0, AH } }
    for k = 1, 4 do
      local q1, q2 = pts[k], pts[k % 4 + 1]
      local s1, s2 = side(q1[1], q1[2]), side(q2[1], q2[2])
      if s1 >= 0 then poly[#poly + 1] = q1 end
      if (s1 >= 0) ~= (s2 >= 0) then
        local t = s1 / (s1 - s2)
        poly[#poly + 1] = { floor(q1[1] + t * (q2[1] - q1[1])), floor(q1[2] + t * (q2[2] - q1[2])) }
      end
    end
    local L = 400
    geo = { poly = poly, line = { { floor(ox - dx * L), floor(oy - dy * L) }, { floor(ox + dx * L), floor(oy + dy * L) } }, a = a, ox = ox, oy = oy }
    return geo
  end
  local NONE = { { -5, -5 }, { -5, -5 }, { -5, -5 } }
  for k = 1, 3 do
    lvgl.triangle(A, { color = lcd.RGB(91, 61, 32), pts = function()
      local p = horizon().poly
      if #p < k + 2 then return NONE end
      return { p[1], p[k + 1], p[k + 2] }
    end })
  end
  lvgl.line(A, { color = C.text, thickness = 2, pts = function() return horizon().line end })
  for _, d in ipairs({ -20, -10, 10, 20 }) do                -- pitch ladder, 10° apart
    lvgl.line(A, { color = lcd.RGB(255, 255, 255), thickness = 1, pts = function()
      if not now.roll then return NONE end                 -- no attitude: no ladder (the note sits there)
      local g = horizon()
      local cxl, cyl = g.ox - sin(g.a) * d * PP * -1, g.oy - cos(g.a) * d * PP
      local hw = abs(d) == 10 and 18 or 26
      return { { floor(cxl - cos(g.a) * hw), floor(cyl - sin(g.a) * hw) }, { floor(cxl + cos(g.a) * hw), floor(cyl + sin(g.a) * hw) } }
    end })
  end
  lvgl.triangle(A, { color = C.accent, pts = function()       -- roll pointer on a fixed arc
    local a = horizon().a
    local function at(r2, o) return { floor(acx + sin(a + o) * r2), floor(acy - cos(a + o) * r2) } end
    return { at(58, 0), at(66, 0.07), at(66, -0.07) }
  end })
  for _, o in ipairs({ -60, -30, 0, 30, 60 }) do               -- the fixed roll scale
    local a = rad(o)
    lvgl.line(A, { color = C.text, thickness = 2, pts = { { floor(acx + sin(a) * 68), floor(acy - cos(a) * 68) }, { floor(acx + sin(a) * 76), floor(acy - cos(a) * 76) } } })
  end
  -- the aircraft: fixed, yellow, on a dark outline
  for _, sp in ipairs({ { C.dark, 7 }, { C.accent, 4 } }) do
    lvgl.line(A, { color = sp[1], thickness = sp[2], pts = { { acx - 62, acy }, { acx - 24, acy }, { acx - 24, acy + 8 } } })
    lvgl.line(A, { color = sp[1], thickness = sp[2], pts = { { acx + 62, acy }, { acx + 24, acy }, { acx + 24, acy + 8 } } })
  end
  lvgl.rectangle(A, { x = acx - 4, y = acy - 4, w = 8, h = 8, color = C.accent, filled = true })
  local ban = lvgl.rectangle(A, { x = 0, y = AH - 20, w = AW, h = 20, color = C.warn, filled = true })
  local banT = lvgl.label(A, { x = 0, y = AH - 19, w = AW, text = function() return N().fm == "RTH" and "GPS rescue: the quad is flying home" or "Failsafe on the quad" end, font = F_S, color = C.dark, align = CENTER })
  live(ban, "show", function() return N().rescue end); live(banT, "show", function() return N().rescue end)
  text(AX + 8, AY + AH - 20, 160, function() local n = N(); return n.roll and "" or "No attitude from the quad" end, F_S, C.text)

  -- speed (left) and altitude (right) tapes: the value in a pointer box at the aircraft's height
  local function tape(x, w, val, step, px, unit, right)
    box(x, AY, w, AH, C.surface, 6)
    for k = 1, 7 do
      local tk = box(right and x + w - 9 or x + 1, 0, 8, 2, C.muted)
      live(tk, "y", function()
        local v = val() or 0
        local y = AY + acy - ((floor(v / step) + k - 4) * step - v) * px / step
        return (y > AY + 4 and y < AY + AH - 22) and floor(y) or -10
      end)
    end
    box(x, AY + acy - 14, w, 28, C.dark, 4)
    text(x + 2, AY + acy - 12, w - 6, function() local v = val(); return v and tostring(floor(v + 0.5)) or "-" end, F_B + BOLD, vc, right and nil or RIGHT)
    text(x, AY + AH - 18, w, unit, F_S, C.muted, CENTER)
  end
  tape(4, 60, function() return N().spd end, 10, 22, "km/h", false)
  tape(W - 64, 46, function() return N().alt end, 10, 18, "m", true)
  local VX = W - 16                                              -- climb: a bar from the middle, up or down
  box(VX, AY, 12, AH, C.surface, 4)
  local vb = box(VX + 3, AY + acy, 6, 1, C.text)
  live(vb, "y", function() local v = N().vs or 0; return floor(AY + acy - max(0, min(5, v)) * 12) end)
  live(vb, "h", function() local v = N().vs or 0; return max(1, floor(abs(max(-5, min(5, v))) * 12)) end)
  text(W - 64, AY + acy + 16, 46, function() local v = N().vs; return v and string.format("%+.1f", v) or "" end, F_S, C.text, CENTER)

  -- home: the way back as an arrow (up = the nose points home), the distance large, which side, height above home
  local BY, BH = 210, H - 46 - 4 - 210
  local hbx = box(4, BY, floor(W * 0.62) - 4, BH, C.surface, 8)
  live(hbx, "color", function() return N().rescue and C.warnDark or C.surface end)
  U.mk("circle", { x = 38, y = BY + floor(BH / 2), radius = 24, color = C.dark, filled = true })   -- in build order, after its box
  U.mk("triangle", { color = C.accent, pts = function()
    local r = N().rel
    if not r then return NONE end
    local a, ccx, ccy = rad(r), 38, BY + floor(BH / 2)
    local function at(d, o) return { floor(ccx + sin(a + o) * d), floor(ccy - cos(a + o) * d) } end
    return { at(19, 0), at(15, 2.5), at(15, -2.5) }
  end })
  text(72, BY + 4, 120, "Home", F_S, C.muted)
  text(72, BY + 20, 130, function() local d = N().dist; return d and km(d) or "-" end, F_V, vc)
  text(150, BY + 32, 40, function() local d = N().dist; return d and (d < 1000 and "m" or "km") or "" end, F_S, C.muted)
  local rw = floor(W * 0.62) - 8
  text(rw - 120, BY + 6, 120, function() local r = N().rel; local n = N()
    if not n.dist then return not n.sats and "No GPS" or n.fix and "Home not set" or "No GPS fix" end
    local r = n.rel
    return r and (abs(r) < 5 and "ahead" or (floor(abs(r) + 0.5) .. "° " .. (r > 0 and "right" or "left"))) or "" end, F_S, C.text, RIGHT)
  text(rw - 120, BY + 24, 120, function()
    local n = N()
    if not (n.dist and n.spd and n.spd > 15) then return "" end
    local s = n.dist / (n.spd / 3.6)
    return string.format("%d:%02d away", floor(s / 60), floor(s % 60))
  end, F_S, C.text, RIGHT)                                      -- (on the orange box in rescue: white, not orange on orange)
  text(rw - 120, BY + 42, 120, function() local a = N().alt; return a and (a < -0.5 and (floor(-a + 0.5) .. " m below home") or (floor(a + 0.5) .. " m above home")) or "" end, F_S, function() return N().rescue and C.text or C.muted end, RIGHT)

  -- pack beside it
  local px0 = floor(W * 0.62) + 4
  box(px0, BY, W - 4 - px0, BH, C.surface, 8)
  text(px0 + 10, BY + 4, 100, "Pack", F_S, C.muted)
  text(px0 + 10, BY + 22, W - px0 - 24, function() return fmt(N().v, "%.1f V") end, F_B + BOLD, vc)
  text(px0 + 10, BY + 44, W - px0 - 24, function() local m = N().mah; return m and (floor(m) .. " mAh used") or "" end, F_S, C.muted)
  return true
end

return { page = page }
end
