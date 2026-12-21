-- QuadDeck · SWITCHES tab: Betaflight modes, channels, the sim view (loaded the first time the tab opens; the shared screen kit comes in U)
-- © 2026 Eden Banim
return function(U)
local C, F_B, F_S, P, T, auxName, box, button = U.C, U.F_B, U.F_S, U.P, U.T, U.auxName, U.box, U.button
local chUs, floor, knownCrafts, live, max, min, moved, rangeOn = U.chUs, U.floor, U.knownCrafts, U.live, U.max, U.min, U.moved, U.rangeOn
local simKind, swLabel, switchRows, text = U.simKind, U.swLabel, U.switchRows, U.text
---------------------------------------------------------------- SWITCHES
local function simView(wgt, W, H, y0)
  local names = { "Roll", "Pitch", "Throttle", "Yaw", "AUX1", "AUX2", "AUX3", "AUX4" }
  local lw = 200
  box(4, y0, lw, H - 46 - y0 - 4, C.surface, 8)
  for ch = 1, 8 do
    local y = y0 + 6 + (ch - 1) * 18
    text(10, y, 70, names[ch], F_S, C.muted)
    box(80, y + 6, 70, 6, C.bg, 3)
    local t = box(80, y + 3, 3, 12, C.text)
    live(t, "x", function() return 80 + floor((min(2000, max(1000, chUs(ch))) - 1000) / 1000 * 67) end)
    text(152, y, 46, function() return tostring(chUs(ch)) end, F_S, C.text, RIGHT)
  end
  -- the sim never tells the radio it armed: the switch set here (as in the sim) is what TXled shows as armed
  local by = y0 + 6 + 8 * 18
  for _, it in ipairs({ { "simArm", "ARM" }, { "simReset", "Reset" } }) do
    local v = wgt.set and wgt.set[it[1]]
    if v == "-" then v = nil end
    if wgt.ltPick and wgt.ltPick.arm and (wgt.ltPick.key or "simArm") == it[1] then
      text(10, by + 8, lw - 12, "Flip your " .. it[2] .. " switch...", F_S, C.accent)
    else
      button(8, by, v and lw - 52 or lw - 8, 36, v and ("Sim " .. it[2] .. ": " .. swLabel(v)) or ("Set sim " .. it[2] .. " switch"), function()
        wgt.ltPick = { at = getTime(), arm = true, key = it[1] }; wgt.dirty = true
      end, C.rule, C.text, F_S)
      if v then
        button(lw - 40, by, 36, 36, "X", function() wgt.set[it[1]] = nil; U.store.save("settings", wgt.set); wgt.dirty = true end, C.rule, C.text, F_S)
        U.K.hits[#U.K.hits][7] = "X " .. it[2]
      end
    end
    by = by + 40
  end
  local x, rw = lw + 10, W - lw - 14
  box(x, y0, rw, H - 46 - y0 - 4, C.surface, 8)
  text(x + 8, y0 + 4, rw - 16, "Your quads' rates for the sim", F_S, C.muted)
  local y = y0 + 24
  for _, c in ipairs(knownCrafts()) do
    if y + 44 >= H - 50 then break end             -- the panel is full: the rest are not worked out
    local hex
    for p = 1, 6 do if c["fR" .. p] then hex = c["fR" .. p]; break end end
    local b = hex and T.unhex(hex)
    local r = b and T.rates(b)
    if r then
      text(x + 8, y, rw - 16, (c.name or "?") .. " - " .. string.lower(r.type) .. " rates", F_S, C.text)
      local cw3 = floor((rw - 16) / 3)
      for a, an in ipairs({ "R", "P", "Y" }) do         -- centre / max / expo (or RC rate / super / expo)
        local v = {}
        for col = 1, 3 do v[col] = tostring(r.cols[col][2](b[T.byte(a, col)])) end
        text(x + 8 + (a - 1) * cw3, y + 18, cw3, an .. " " .. table.concat(v, "/"), F_S, C.muted)
      end
      y = y + 42
    end
  end
  if y == y0 + 24 then text(x + 8, y, rw - 16, "Connect each quad once: its rates are kept here.", F_S, C.muted) end
  text(x + 8, H - 46 - 24, rw - 16, "Sim rates add to this model's expo.", F_S, C.muted)
end

-- a segmented selector: one button per view, the open one filled
local function segs(wgt, page, list, x, y, w)
  local sw = floor((w - (#list - 1) * 4) / #list)
  for k, v in ipairs(list) do
    local on = wgt.sub[page] == v[1]
    button(x + (k - 1) * (sw + 4), y, sw, 34, v[2], function() wgt.goSub(page, v[1]) end,
      on and C.accent or C.surface, on and C.dark or C.text, F_S)          -- the open one in accent, as Sticks / Throttle
  end
end
local function pageSwitches(wgt, W, H)
  local st = wgt.st
  local simSeen = simKind(wgt) or (wgt.set and wgt.set.simUsed == 1)   -- Sim shows once a sim has been used here
  segs(wgt, "SWITCHES", simSeen and { { "MODES", "Betaflight modes" }, { "CHANNELS", "Radio switches" }, { "SIM", "Sim" } }
    or { { "MODES", "Betaflight modes" }, { "CHANNELS", "Radio switches" } }, 4, 4, W - 8)
  local y0 = 42
  if wgt.sub.SWITCHES == "SIM" then return simView(wgt, W, H, y0) end
  if wgt.sub.SWITCHES == "CHANNELS" then
    switchRows(4, y0, W - 8, H - 46 - y0 - 4, 2)
    return
  end
  if not st.fc.ranges or #st.fc.ranges == 0 then
    text(10, y0, W - 20, st.link == "up" and "No modes read yet - the radio's switches:"
      or "Radio switches (modes appear when a craft connects)", F_S, C.muted)
    switchRows(4, y0 + 20, W - 8, H - 46 - y0 - 24, 2)
    return
  end
  text(10, y0, 140, "Mode", F_S, C.muted); text(172, y0, 80, "Switch", F_S, C.muted)
  text(250, y0, 140, "Range (us)", F_S, C.muted); text(W - 70, y0, 60, "Now", F_S, C.muted)
  local n = min(#st.fc.ranges, floor((H - 46 - y0 - 18) / 26))
  for k = 1, n do
    local r = st.fc.ranges[k]
    local y = y0 + 16 + (k - 1) * 26
    box(4, y, W - 8, 24, function() return moved(5 + r.aux) and C.rule or C.surface end, 4)   -- the switch just moved:
    live(box(4, y + 3, 4, 18, C.accent, 2), "show", function() return moved(5 + r.aux) end)    -- lighter, with an accent bar
    local mn = P.boxName(r.id) .. (r.logic == "AND" and " (AND)" or "")
    text(10, y + (#mn > 12 and 5 or 2), 148, mn, #mn > 12 and F_S or F_B, C.text)
    text(172, y + 2, 76, auxName(r.aux), F_B, C.text)
    text(250, y + 4, 140, r.lo .. "-" .. r.hi, F_S, C.muted)
    -- position bar: the range in grey, where the channel is now as a white tick
    local bx, bw = 330, W - 420
    box(bx, y + 10, bw, 4, C.bg, 2)
    box(bx + floor((r.lo - 900) / 1200 * bw), y + 9, max(2, floor((r.hi - r.lo) / 1200 * bw)), 6, C.muted, 2)
    local tick = box(bx, y + 5, 2, 14, C.text)
    live(tick, "x", function() return bx + floor((min(2100, max(900, chUs(5 + r.aux))) - 900) / 1200 * bw) end)
    text(W - 70, y + 2, 64, function() return rangeOn(r) and "on" or "off" end, F_B + BOLD,
      function() return rangeOn(r) and C.accent or C.muted end)
  end
  text(10, H - 46 - 18, W - 20, (#st.fc.ranges > n and ("+" .. (#st.fc.ranges - n) .. " more - ") or "") ..
    "Move a switch: its rows are marked", F_S, C.muted)
end

return { page = pageSwitches }
end
