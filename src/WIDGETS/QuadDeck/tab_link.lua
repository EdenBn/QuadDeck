-- QuadDeck · LINK tab: ELRS rate / power / telem / presets, VTX, Find screen, sim (loaded the first time the tab opens; the shared screen kit comes in U)
-- © 2026 Eden Banim
return function(U)
local C, FINDF, F_B, F_S, F_T, F_V, K, P = U.C, U.FINDF, U.F_B, U.F_S, U.F_T, U.F_V, U.K, U.P
local SIMNAME, backRow, box, button, cover, elrsPowers, findRestore, floor = U.SIMNAME, U.backRow, U.box, U.button, U.cover, U.elrsPowers, U.findRestore, U.floor
local fsx, icon, live, margin, max, min, modCheckNow, safeWrite = U.fsx, U.icon, U.live, U.margin, U.max, U.min, U.modCheckNow, U.safeWrite
local simKind, store, text, usbStart = U.simKind, U.store, U.text, U.usbStart
---------------------------------------------------------------- LINK screens
local function rangeLeft(m)
  if not m then return "" end
  if m <= 0 then return "At the edge of range" end
  if m >= 20 then return "Over 10x this distance left" end
  return string.format("About %.1fx this distance left", 10 ^ (m / 20))
end

-- ELRS module settings: pick → confirm → write → read back (disarmed only)
-- ELRS presets: packet rate + TX power + telemetry ratio, kept by option name. Race / Freestyle / Long range come
-- ready (rate and telemetry only: the power stays yours) until you save over them (elrsfav.txt); "This quad" is
-- saved per craft (<uid>-elrs.txt). Telemetry stays Std: Off / Race would blank the alerts in flight.
local FAVKEYS = { { "rate", "Packet rate", "" }, { "power", "TX power", " mW" }, { "tlm", "Telem Ratio", "" } }
local READY = { { "Race", rate = "500Hz", tlm = "Std" }, { "Freestyle", rate = "250Hz", tlm = "Std" },
  { "Long range", rate = "50Hz", tlm = "Std" }, { "Custom" } }
local function favs(uid)
  local t, q = store.load("elrsfav") or {}, uid and (store.load(uid .. "-elrs") or {})
  local out = {}
  for k, def in ipairs(READY) do
    local f = { name = t["n" .. k] or def[1] }      -- m<k>=1: edited or saved by you (it may keep all three as yours)
    local mine = t["m" .. k] == 1 or t["rate" .. k] ~= nil or t["power" .. k] ~= nil
    for _, fk in ipairs(FAVKEYS) do f[fk[1]] = mine and t[fk[1] .. k] or (not mine and def[fk[1]]) or nil end
    f.set, f.mine = f.rate ~= nil or f.power ~= nil or f.tlm ~= nil, mine
    out[k] = f
  end
  if q then
    local f = { name = "This quad", quad = true }
    for _, fk in ipairs(FAVKEYS) do f[fk[1]] = q[fk[1]] end
    f.set, f.mine = f.rate ~= nil or f.power ~= nil or f.tlm ~= nil, true
    out[5] = f
  end
  return out, t, q
end
local function optIdx(f, name)
  if not (f and f.options and name) then return nil end
  for k, o in ipairs(f.options) do if o == tostring(name) then return k - 1 end end
end
-- ELRS's "Std" telemetry ratio: the module picks it for the packet rate; said in plain words wherever it shows
local function nm(key, o) return key == "tlm" and o == "Std" and "Std (auto)" or o end
local function curOpt(E, key) local f = E.f[key]; return f and f.options and f.options[(f.value or 0) + 1] end
local function favOn(E, fv)                    -- the module runs this preset now
  if not fv.set then return false end
  for _, fk in ipairs(FAVKEYS) do if fv[fk[1]] and tostring(fv[fk[1]]) ~= curOpt(E, fk[1]) then return false end end
  return true
end
local function favLine(fv)                    -- yours says where it applies: every quad, or this quad only
  local v = fv.set and ((fv.rate or "-") .. ", " .. (fv.power and (fv.power .. " mW") or "power kept") .. ", telem " .. (nm("tlm", fv.tlm) or "-"))
  if fv.quad then return "This quad only: " .. (v or "empty, tap to set") end
  if not fv.set then return "All quads: empty, tap to set" end
  return fv.mine and ("All quads: " .. v) or v
end

-- bind code: the 6-byte UID the setup page made from your phrase (bind.txt holds the UID only, never the phrase)
local BINDF, READING = "/WIDGETS/QuadDeck/bind.txt", "Reading the module..."
local function bindCode()
  local f = io.open(BINDF, "r")
  if not f then return nil end
  local s = io.read(f, 64) or ""
  io.close(f)
  return string.match(s, "^v=1\r?\nuid=(" .. string.rep("%x", 12) .. ")\r?\n")
end
local function bindWhy(wgt, E)                -- nil = it may go now; else why not, in plain words
  local st = wgt.st
  if st.armed or st.failsafe or fsx.armSwitch(st.fc.ranges) then return "Armed (or ARM switch on): land and disarm first." end
  if not E or E.state == "failed" then return "The module did not answer. Open LINK again to retry." end
  if E.state ~= "done" then return READING end
  if not E.bindOk then
    if not E.ver or tonumber(string.match(E.ver, "^%d+")) >= 4 then return "Not an ExpressLRS module: nothing to bind here." end
    return "This module runs ExpressLRS " .. E.ver .. ": only 4.x takes a code from here. Set the phrase with the ExpressLRS"
      .. " Lua script (SYS > Tools > ExpressLRS > WiFi Connectivity, its web page), or when you flash the module."
  end
end

local function linkOverlay(wgt, W, H)
  local L, E = wgt.link, wgt.elrs
  if L.phase == "bind" then                             -- confirm: the code, what happens, then Apply
    local why = function() return bindWhy(wgt, wgt.elrs) end   -- live: the module may still be read when this opens
    cover(W, H, 0)
    box(24, 40, W - 48, H - 88, C.surface, 10)
    text(40, 50, W - 80, "Apply bind code?", F_T, C.text)
    text(40, 86, W - 80, "Code  " .. string.upper((string.gsub(L.code, "(%x%x)", "%1 "))), F_B, C.text)
    text(40, 114, W - 80, function() return why() or ("The radio module takes this binding and restarts. Your receiver"
      .. " must use the same phrase. A quad linked now loses its link until it has it too.") end, F_S,
      function() local w = why(); return w and w ~= READING and C.warn or C.muted end)
    local bx, by, bw = 40, H - 96, floor((W - 96) / 2)
    button(bx, by, bw, 44, "Cancel", function() L.phase = nil; wgt.dirty = true end, C.rule)
    button(bx + bw + 16, by, bw, 44, "Apply", function()
      if why() then return end                          -- asked again on the tap: the state may have changed
      if wgt.elrs.bind(L.code, getTime() * 10) then
        wgt.quietUntil, L.phase, wgt.bindE = getTime() + 400, "bindbusy", wgt.elrs   -- the restart is not a landing;
                                                        -- bindE: checked to the end whatever page is open
      else L.phase, L.ok, L.msg = "result", false, "The radio was busy: nothing sent. Try again." end
      wgt.dirty = true
    end, function() return why() and C.rule or C.accent end, function() return why() and C.muted or C.dark end)
    return
  end
  if not L.phase or not E then return end
  if L.phase == "sim" then                              -- two deliberate taps: open, then pick
    cover(W, H, 0)
    box(24, 40, W - 48, H - 88, C.surface, 10)
    text(40, 50, W - 80, "Simulator", F_T, C.text)
    text(40, 84, W - 80, "USB: the radio module and gimbal LEDs turn off; plug in, pick USB Joystick. EdgeTX resets the module's Arm using switch and failsafe options: check them after Stop. WiFi / Bluetooth: the ELRS module becomes the joystick.", F_S, C.muted)
    local keys = { "usb" }
    for _, k in ipairs({ "wifi", "ble" }) do if E.f[k] then keys[#keys + 1] = k end end
    local bw2 = floor((W - 80 - (#keys - 1) * 12) / #keys)
    for n, k in ipairs(keys) do
      button(40 + (n - 1) * (bw2 + 12), H - 150, bw2, 44, k == "usb" and "USB cable" or SIMNAME[k], function()
        if wgt.st.link == "up" or wgt.st.armed then L.phase = nil; wgt.dirty = true return end   -- never takes a quad's link
        if k == "usb" then
          if usbStart() then modCheckNow(); wgt.usbOwn = true; L.phase = nil; wgt.goPage("FLY") end
        elseif E.run(k, getTime() * 10) then L.phase = nil; wgt.goPage("FLY") end
      end, C.accent, C.dark)
    end
    button(40, H - 96, W - 80, 40, "Cancel", function() L.phase = nil; wgt.dirty = true end, C.rule)
    return
  end
  if L.phase == "fav" and E.state ~= "done" then        -- opened from a suggestion: the module's settings first
    if E.state == "failed" or E.state == "off" then L.phase = nil return end
    cover(W, H, 0)
    box(24, 40, W - 48, H - 88, C.surface, 10)
    text(40, 50, W - 80, "Reading the module...", F_T, C.text)
    button(40, H - 96, W - 80, 40, "Cancel", function() L.phase = nil; wgt.dirty = true end, C.rule)
    return
  end
  if L.phase == "fav" or L.phase == "favsave" or L.phase == "favedit" then
    local uid = wgt.st.craft and wgt.st.craft.uid
    local list, t, q = favs(uid)
    local fv = list[L.fav]
    if not fv then L.phase = nil return end
    local function store2(vals)                    -- a preset's three values (nil = keep yours) into its file
      if fv.quad then
        for _, fk in ipairs(FAVKEYS) do q[fk[1]] = vals[fk[1]] end
        store.save(uid .. "-elrs", q); U.forgetPreset(wgt)
      else
        for _, fk in ipairs(FAVKEYS) do t[fk[1] .. L.fav] = vals[fk[1]] end
        t["n" .. L.fav], t["m" .. L.fav] = fv.name, 1
        store.save("elrsfav", t)
      end
      L.phase = nil; wgt.dirty = true
    end
    if L.phase == "favedit" then                   -- edit: each value from the module's own choices, or keep yours
      local ed, bx, by = L.fedit or {}, 40, H - 96
      L.fedit = ed
      cover(W, H, 0)
      box(24, 40, W - 48, H - 88, C.surface, 10)
      text(40, 50, W - 80, "Edit " .. ((fv.quad and wgt.st.craft and wgt.st.craft.name) or fv.name), F_T, C.text)
      local rh = H >= 300 and 40 or 34
      for n, fk in ipairs(FAVKEYS) do
        local y = 86 + (n - 1) * (rh + 4)
        button(40, y, W - 80, rh, "", function()
          local f = E.f[fk[1]]
          if not (f and f.options) then return end
          local list = {}
          for _, o in ipairs(f.options) do if o ~= "" then list[#list + 1] = { nm(fk[1], o) .. fk[3], o } end end
          list[#list + 1] = { "Keep yours", "-", "not changed" }
          wgt.pick = { title = fv.name .. ": " .. fk[2], list = list, cur = ed[fk[1]] or "-", cols = #list > 9 and 4 or 3,
            set = function(v) ed[fk[1]] = v ~= "-" and v or nil end }
          wgt.dirty = true
        end, C.rule)
        K.hits[#K.hits][7] = fk[2]
        text(56, y + floor(rh / 2) - 8, 150, fk[2], F_S, C.muted)
        text(200, y + floor(rh / 2) - 10, W - 280, ed[fk[1]] and (nm(fk[1], ed[fk[1]]) .. fk[3]) or "keep yours", F_B, ed[fk[1]] and C.text or C.muted)
        icon(W - 68, y + floor(rh / 2) - 7, "chev_w")
      end
      local any = ed.rate or ed.power or ed.tlm
      local bw = floor((W - 80 - 24) / 3)
      button(bx, by, bw, 44, "Cancel", function() L.phase = nil; wgt.dirty = true end, C.rule)
      button(bx + bw + 12, by, bw, 44, "Settings now", function()
        for _, fk in ipairs(FAVKEYS) do ed[fk[1]] = curOpt(E, fk[1]) end
        wgt.dirty = true
      end, C.rule, C.text, F_S)
      button(bx + 2 * (bw + 12), by, bw, 44, any and "Save" or "Set one first", function()
        if any then store2(ed) end
      end, any and C.accent or C.rule, any and C.dark or C.muted)
      return
    end
    cover(W, H, 0)
    box(24, 40, W - 48, H - 88, C.surface, 10)
    local bx, by = 40, H - 96
    local function save()
      local now = {}
      for _, fk in ipairs(FAVKEYS) do now[fk[1]] = curOpt(E, fk[1]) end
      store2(now)
    end
    if L.phase == "favsave" then
      text(40, 50, W - 80, "Save the module's settings now as " .. fv.name .. "?", F_T, C.text)
      local y = 100
      for _, fk in ipairs(FAVKEYS) do
        text(40, y, 140, fk[2], F_S, C.muted); text(180, y - 2, W - 220, (nm(fk[1], curOpt(E, fk[1])) or "-") .. fk[3], F_B, C.text); y = y + 26
      end
      local bw = floor((W - 96) / 2)
      button(bx, by, bw, 44, "Cancel", function() L.phase = nil; wgt.dirty = true end, C.rule)
      button(bx + bw + 16, by, bw, 44, "Save", save, C.accent, C.dark)
      return
    end
    text(40, 50, W - 80, "Apply " .. fv.name .. "?", F_T, C.text)
    local y, q = 88, {}
    for _, fk in ipairs(FAVKEYS) do
      local want, now = fv[fk[1]], curOpt(E, fk[1])
      local wn, nn = nm(fk[1], want), nm(fk[1], now)
      local idx = optIdx(E.f[fk[1]], want)
      text(40, y, 140, fk[2], F_S, C.muted)
      local miss = want and tostring(want) ~= now and not idx   -- saved on another band / module: not offered here
      text(180, y - 2, W - 220, miss and ((nn or "-") .. fk[3] .. "  (" .. wn .. " not on this module, kept)")
        or want and ((nn or "-") .. fk[3] .. (tostring(want) ~= now and ("  to  " .. wn .. fk[3]) or "  (same)"))
        or ((nn or "-") .. fk[3] .. "  (kept)"), F_B,
        want and tostring(want) ~= now and not miss and C.text or C.muted)
      if idx and tostring(want) ~= now then q[#q + 1] = { fk[1], idx } end
      y = y + 26
    end
    local quiet = fv.tlm and (fv.tlm == "Off" or fv.tlm == "Race")          -- ELRS sends no telemetry while armed
    text(40, y + 4, W - 80, quiet and "No telemetry while armed: battery, LQ and failsafe warnings go blank in flight." or "The link drops for a moment if the packet rate changes. Disarmed only.", F_S, quiet and C.warn or C.muted)
    local bw = floor((W - 80 - 24) / 3)
    button(bx, by, bw, 44, "Cancel", function() L.phase = nil; wgt.dirty = true end, C.rule)
    button(bx + bw + 12, by, bw, 44, "Edit", function()
      L.fedit, L.phase = { rate = fv.rate, power = fv.power, tlm = fv.tlm }, "favedit"; wgt.dirty = true
    end, C.rule, C.text, F_S)
    button(bx + 2 * (bw + 12), by, bw, 44, #q > 0 and "Apply" or "Nothing to do", function()
      if #q == 0 then L.phase = nil; wgt.dirty = true return end
      if wgt.st.armed or wgt.st.failsafe or fsx.armSwitch(wgt.st.fc.ranges) then L.phase, L.ok, L.msg = "result", false, "Armed (or ARM switch on) - nothing changed"; wgt.dirty = true return end
      L.q, L.phase = q, "busy"; wgt.dirty = true
    end, C.accent, C.dark)
    return
  end
  local f = E.f[L.key]
  if not f and L.phase ~= "busy" and L.phase ~= "bindbusy" and L.phase ~= "result" then L.phase = nil return end   -- (a favorite has no single key)
  local what = L.key == "rate" and "Packet rate" or L.key == "tlm" and "Telem Ratio" or "TX power"
  local unit = L.key == "power" and " mW" or ""
  cover(W, H, 0)
  box(24, 40, W - 48, H - 88, C.surface, 10)
  local bx, by, bw = 40, H - 96, floor((W - 96) / 2)
  if L.phase == "pick" then
    text(40, 50, W - 80, what, F_T, C.text)
    local list = {}
    for k, o in ipairs(f.options) do if o ~= "" then list[#list + 1] = { k - 1, o } end end
    local cols = (#list > 9 and H < 300) and 4 or 3
    local cw = floor((W - 80 - (cols - 1) * 8) / cols)
    for n, o in ipairs(list) do
      if n > 12 then break end
      local x, y = 40 + ((n - 1) % cols) * (cw + 8), 84 + floor((n - 1) / cols) * 36
      local on = o[1] == f.value
      button(x, y, cw, 30, nm(L.key, o[2]) .. unit, function()
        if not on then L.pick, L.phase = o[1], "confirm"; wgt.dirty = true end
      end, on and C.accent or C.rule, on and C.dark or C.text, F_S)
    end
    button(bx, by + 8, W - 80, 36, "Cancel", function() L.phase = nil; wgt.dirty = true end, C.rule)
  elseif L.phase == "confirm" then
    text(40, 60, W - 80, what .. ": " .. (nm(L.key, f.options[f.value + 1]) or "?") .. unit .. "  to  " .. nm(L.key, f.options[L.pick + 1]) .. unit .. "?", F_T, C.text)
    local to = f.options[L.pick + 1]
    local quiet = L.key == "tlm" and (to == "Off" or to == "Race")
    text(40, 110, W - 80, L.key == "rate" and "The link drops for a moment while the quad follows. Disarmed only."
      or quiet and "No telemetry while armed: battery, LQ and failsafe warnings go blank in flight."
      or L.key == "tlm" and "How often the quad sends telemetry back. Std (auto): ELRS sets it for the packet rate. Disarmed only."
      or "Higher power reaches further and runs the module warmer. Disarmed only.", F_S, quiet and C.warn or C.muted)
    button(bx, by, bw, 44, "Cancel", function() L.phase = nil; wgt.dirty = true end, C.rule)
    button(bx + bw + 16, by, bw, 44, "Change", function()
      if wgt.st.armed or wgt.st.failsafe or fsx.armSwitch(wgt.st.fc.ranges) then L.phase, L.msg = "result", "Armed (or ARM switch on) - nothing changed"; wgt.dirty = true return end
      if L.key == "rate" then wgt.quietUntil = getTime() + 400 end   -- the short drop is not a landing
      if E.set(L.key, L.pick, getTime() * 10) then L.phase = "busy" else L.phase, L.msg = "result", "Not a valid choice" end
      wgt.dirty = true
    end, C.accent, C.dark)
  elseif L.phase == "busy" or L.phase == "bindbusy" then
    text(40, 100, W - 80, L.phase == "bindbusy" and "Applying, the module restarts..." or "Changing...", F_T, C.text, CENTER)
  elseif L.phase == "result" then
    text(40, 80, W - 80, L.msg or "", F_T, L.ok and C.text or C.errText)
    button(bx, by, W - 80, 44, "OK", function() L.phase = nil; wgt.dirty = true end, C.accent, C.dark)
  end
end

-- VTX (analog): band / channel / power from the FC's own VTX table, written the safe way
-- "Power 3 (200 mW)": the level as Betaflight counts it, its table label (mW when it is a number)
local function vtxPow(t, p)
  local L = t.powers[p] and t.powers[p].label
  return "Power " .. tostring(p) .. (L and (" (" .. L .. (tonumber(L) and " mW" or "") .. ")") or "")
end
local function vtxOverlay(wgt, W, H)
  local V, t, v = wgt.vtxUi, wgt.vtxt, wgt.st.fc.vtx
  if not (V and V.phase and t and v) then return end
  cover(W, H, 0)
  local big = H >= 300                                    -- TX15: 36 px buttons, the sheet uses the full height
  local top, bh = big and 4 or 38, big and 36 or 30
  box(12, top, W - 24, big and H - 8 or H - 84, C.surface, 10)
  local x0, cw = 24, W - 48
  if V.phase == "busy" then text(x0, 100, cw, function() return (V.msg or "") .. "..." end, F_T, C.text, CENTER) return end
  if V.phase == "result" then
    text(x0, 80, cw, V.msg or "", F_T, V.ok and C.text or C.errText)
    button(x0, H - 92, cw, 40, "OK", function() wgt.vtxUi = nil; wgt.dirty = true end, C.accent, C.dark)
    return
  end
  local function freq(b, ch) local B = t.bands[b]; return B and B.freqs[ch] end
  -- Betaflight's VTX words: Band, Channel, Power <level> (<label> mW), Pit Mode
  local function lbl(b, ch, p, pit)
    local B = t.bands[b]
    return (B and B.letter or "?") .. ch .. " " .. (freq(b, ch) or "?") .. " - " .. vtxPow(t, p) .. (pit and " - Pit Mode" or "")
  end
  -- presets: up to 3 per craft ("R,1,2,0" = band letter, channel, power level, Pit Mode), newest first. A tap
  -- only fills the choice below: Send still asks. The band is found by its letter (another table, same letter)
  local uid, y0 = wgt.st.craft and wgt.st.craft.uid, big and 40 or 62
  local py = top + 8                                      -- the presets row
  if big and uid then
    y0 = py + bh + 6
    V.favs = V.favs or store.load(uid .. "-vtx") or {}
    local favs, fx = V.favs, x0 + 74
    text(x0, py + floor(bh / 2) - 8, 70, "Presets", F_S, C.muted)
    for k = 1, 3 do
      local L, c, p, pt = string.match(favs["f" .. k] or "", "^(%a),(%d+),(%d+),(%d)$")
      if L then
        local bi
        for i, B in ipairs(t.bands) do if B.letter == L then bi = i end end
        local pl = t.powers[tonumber(p)] and t.powers[tonumber(p)].label     -- "R1 25mW", as the rows below
        pl = pl and (tonumber(pl) and pl .. "mW" or pl) or ("P" .. p)
        button(fx, py, 84, bh, L .. c .. " " .. (pt == "1" and "Pit" or pl), function()
          if bi then V.band, V.chan, V.power, V.pit = bi, tonumber(c), tonumber(p), pt == "1"; wgt.dirty = true end
        end, C.rule, bi and C.text or C.muted, F_S)
        fx = fx + 90
      end
    end
    button(fx, py, 70, bh, "+ Save", function()
      local B = t.bands[V.band]
      if not B then return end
      local n, out = B.letter .. "," .. V.chan .. "," .. V.power .. "," .. (V.pit and 1 or 0), {}
      out[1] = n
      for k = 1, 3 do local o = favs["f" .. k]; if o and o ~= n and #out < 3 then out[#out + 1] = o end end
      favs.f1, favs.f2, favs.f3 = out[1], out[2], out[3]
      store.save(uid .. "-vtx", favs); wgt.dirty = true
    end, C.rule, C.text, F_S)
  else
    text(x0, top + 6, cw, "Now " .. lbl(v.band, v.channel, v.power, v.pit), F_S, C.muted)
  end
  local function rowOf(y, n, label, key, name)
    text(x0, y + floor(bh / 2) - 8, 70, label, F_S, C.muted)
    local bw = min(48, floor((cw - 74 - (n - 1) * 6) / n))
    for k = 1, n do
      local on = V[key] == k
      button(x0 + 74 + (k - 1) * (bw + 6), y, bw, bh, name(k), function() V[key] = k; wgt.dirty = true end,
        on and C.accent or C.rule, on and C.dark or C.text, F_S)
    end
  end
  local g = big and bh + 4 or 33
  rowOf(y0, #t.bands, "Band", "band", function(k) return t.bands[k].letter end)
  rowOf(y0 + g, t.bands[V.band] and t.bands[V.band].count or 8, "Channel", "chan", function(k) return tostring(k) end)
  rowOf(y0 + 2 * g, #t.powers, "Power", "power", function(k) return tostring(k) end)
  text(x0, y0 + 3 * g + floor(bh / 2) - 8, 70, "Pit Mode", F_S, C.muted)
  for k, o in ipairs({ { "Off", false }, { "On", true } }) do
    local on = (V.pit or false) == o[2]
    button(x0 + 74 + (k - 1) * 66, y0 + 3 * g, 60, bh, o[1], function() V.pit = o[2]; wgt.dirty = true end,
      on and C.accent or C.rule, on and C.dark or C.text, F_S)
  end
  text(x0 + 214, y0 + 3 * g + floor(bh / 2) - 8, cw - 214, "Pit Mode: lowest power, for the bench", F_S, C.muted)
  local f = freq(V.band, V.chan)
  local same = V.band == v.band and V.chan == v.channel and V.power == v.power and (V.pit or false) == (v.pit or false)
  text(x0, y0 + 2 + 4 * g, cw, f and (f > 0 and ("Send " .. lbl(V.band, V.chan, V.power, V.pit) .. "?  Nobody else on it?")
    or "This channel is empty in the VTX table") or "", F_S, C.text)
  local bw2 = floor((cw - 12) / 2)
  local byy = big and H - 52 or H - 86
  button(x0, byy, bw2, 36, "Cancel", function() wgt.vtxUi = nil; wgt.dirty = true end, C.rule)
  local can = f and f > 0 and not same
  button(x0 + bw2 + 12, byy, bw2, 36, "Send", function()
    if not can then return end
    local idx, pw, b0, c0, pit = (V.band - 1) * 8 + (V.chan - 1), V.power, V.band, V.chan, V.pit or false
    V.phase, V.msg = "busy", "Checking disarmed"
    safeWrite(wgt, { read = 88, parse = function(b) local x = P.vtx(b); return x and x.band and x.kind == "analog" and x end,
      write = 89, name = "VTX",
      payload = function() return { idx % 256, floor(idx / 256), pw, pit and 1 or 0 } end,
      -- Pit Mode is the VTX's own state (msp.c reads it from the device), set over SmartAudio / Tramp a moment
      -- later and not kept by the FC: band, channel and power are checked; Pit Mode is reported, not claimed
      verify = function(o) return o.band == b0 and o.channel == c0 and o.power == pw end },
      function(ok, msg)
        if ok and pit ~= (wgt.st.fc.vtx.pit or false) then
          msg = msg .. (pit and ". Pit Mode asked: check the video. Until the VTX powers off" or ". Pit Mode off asked: check the video")
        end
        V.ok, V.msg, V.phase = ok, msg, "result"
        if ok then wgt.st.fc.vtx.band, wgt.st.fc.vtx.channel, wgt.st.fc.vtx.power, wgt.st.fc.vtx.pit = b0, c0, pw, pit end
        wgt.dirty = true
      end, function(m) V.msg = m end)
    wgt.dirty = true
  end, can and C.accent or C.rule, can and C.dark or C.muted)
end


local function pageFind(wgt, W, H)
  local Fd = wgt.find
  local S = function() return wgt.findSt or {} end
  backRow(wgt, "LINK", "Link", "Find my quad")
  -- stages as steps: done ones with a check, the current one filled in accent, the next ones outlined
  local names = { { "finding", "Find link" }, { "closing", "Get closer" }, { "pinpointing", "Pinpoint" } }
  local at = { finding = 1, closing = 2, pinpointing = 3 }
  local function stepOf() return at[S().stage] or 1 end
  -- clear of the page title; the name 21 px in, so "Get closer" (~58 px) keeps a margin on 480-wide screens
  local sw = floor((W - 206 - 4 - 8) / 3)
  for k, n in ipairs(names) do
    local x = 206 + (k - 1) * (sw + 4)
    box(x, 8, sw, 28, function() return stepOf() == k and C.accent or C.surface end, 6)
    if k > 1 then                                  -- a later step: outlined while it is still ahead
      local ol = U.mk("rectangle", { x = x, y = 8, w = sw, h = 28, filled = false, thickness = 1, rounded = 6, color = C.muted })
      live(ol, "show", function() return stepOf() < k end)
    end
    local function ink() local c = stepOf(); return c == k and C.dark or c > k and C.muted or C.text end
    local ic = icon(x + 4, 15, "check_g", 14)       -- done: a check where its number was
    live(ic, "show", function() return stepOf() > k end)
    live(text(x + 6, 14, 12, tostring(k), F_S, ink), "show", function() return stepOf() <= k end)
    text(x + 21, 14, sw - 23, n[2], F_S, ink)
  end
  -- left: the way to go as a big arrow (up = closer, keep going; down = farther, turn back), path loss, best, history
  local lw = 228
  box(4, 42, lw, H - 46 - 42 - 44, C.surface, 8)
  local function way() return (Fd.cue(S())) end
  local AX, AY = lw - 34, 70                      -- arrow centre, in the box's top right
  U.mk("circle", { x = AX, y = AY, radius = 24, color = C.dark, filled = true })
  local tri = U.mk("triangle", { color = C.accent, pts = function()
      local w = way()
      if w == "up" then return { { AX, AY - 16 }, { AX - 14, AY + 10 }, { AX + 14, AY + 10 } } end
      if w == "down" then return { { AX, AY + 16 }, { AX - 14, AY - 10 }, { AX + 14, AY - 10 } } end
      return { { -5, -5 }, { -5, -5 }, { -5, -5 } }
    end })
  live(tri, "color", function() return way() == "down" and C.text or C.accent end)
  text(AX - 24, AY - 8, 48, function() local w, say = Fd.cue(S()); return w and "" or say == "No link yet" and "?" or "=" end,
    F_B + BOLD, C.muted, CENTER)
  text(12, 46, lw - 80, function() local _, say = Fd.cue(S()); return say end, F_B + BOLD,
    function() return way() == "up" and C.accent or C.text end)
  text(12, 72, 130, function() local p = S().pathLoss; return p and (floor(p + 0.5) .. " dB") or "-" end, F_V, C.text)
  text(12, 104, lw - 70, function() local b = S().best; return b and ("path loss, best " .. floor(b + 0.5) .. " dB") or "path loss (lower = closer)" end, F_S, C.muted)
  local gx, gy, gw, gh = 12, 126, lw - 16, H - 46 - 44 - 126 - 6
  box(gx, gy, gw, gh, C.bg, 4)
  local bars, bw1 = {}, floor((gw - 4) / 30)
  for k = 1, 30 do bars[k] = box(gx + 2 + (k - 1) * bw1, gy + gh - 3, bw1 - 1, 1, C.text) end   -- a bar a second, taller = closer
  live({ set = function(_, t)                     -- all 30 at once, only when a new sample arrives (once a second)
    local sp = t.n and (S().spark or {}) or {}
    for k = 1, 30 do
      local v = sp[#sp - 30 + k]
      local h = v and max(1, min(gh - 4, floor((140 - v) / 100 * (gh - 4)))) or 1
      bars[k]:set({ y = gy + gh - 2 - h, h = h })
    end
  end }, "n", function() local sp = S().spark; return sp and (#sp .. "/" .. tostring(sp[#sp])) end)
  -- right: what the radio is doing and why, then the raw numbers
  local rx, rw = lw + 10, W - lw - 14
  box(rx, 42, rw, H - 46 - 42 - 44, C.surface, 8)
  text(rx + 8, 46, rw - 16, function()
    local p = wgt.inp.pwr
    return "TX power " .. (p and (floor(p) .. " mW") or "-") .. (Fd.paused and " (manual)" or Fd.mode == "max" and " (max)" or " (auto)")
  end, F_B, C.text)
  text(rx + 8, 70, rw - 16, function() return S().why or "Power follows the signal by itself." end, F_S, C.muted)
  text(rx + 8, 106, rw - 16, function() return S().hint or "" end, F_S, function() return S().peak and C.accent or C.text end)
  text(rx + 8, 142, rw - 16, function()
    local i = wgt.inp
    return "LQ " .. (i.lq and floor(i.lq) or "-") .. "   RSSI " .. (i.rss1 and floor(i.rss1) or "-") .. " / " .. (i.rss2 and floor(i.rss2) or "-")
  end, F_S, C.text)
  text(rx + 8, 162, rw - 16, function()
    local f = wgt.fix
    return f and string.format("GPS %.5f %.5f", f.lat, f.lon) or ""
  end, F_S, C.text)
  -- controls: Auto / Always max, sound, manual steps
  local by, bw = H - 46 - 40, floor((W - 8 - 12) / 4)
  button(4, by, bw, 36, function() return Fd.mode == "max" and "Power: max" or "Power: auto" end, function()
    Fd.setMode(Fd.mode == "max" and "auto" or "max"); wgt.dirty = true end, C.rule, C.text, F_S)
  button(8 + bw, by, bw, 36, function() return Fd.muted and "Sound off" or "Sound on" end, function()
    Fd.mute(not Fd.muted); wgt.dirty = true end, C.rule, C.text, F_S)
  local function stepTo(d)
    local P, map, cur = elrsPowers(wgt.elrs)
    local E = wgt.elrs
    if not (P and cur and E and E.state == "done") then return end
    local to = Fd.manual(cur + d)
    if to and map[to] then
      if Fd.backup({ power = E.f.power.value, dyn = E.f.dyn and E.f.dyn.value, rate = E.f.rate and E.f.rate.value, model = fsx.rxKey() }) then
        if not wgt.demo then fsx.write(FINDF, Fd.serialize()) end
      end
      if E.f.dyn and E.f.dyn.value ~= 0 then E.set("dyn", 0, getTime() * 10); wgt.findWant = map[to]   -- Dynamic power
      else E.set("power", map[to], getTime() * 10) end                  -- off first, or the module overrides it
    end
  end
  button(12 + 2 * bw, by, bw, 36, "Power -", function() stepTo(-1) end, C.rule, C.text, F_S)
  button(16 + 3 * bw, by, bw, 36, "Power +", function() stepTo(1) end, C.rule, C.text, F_S)
end

local function pageLink(wgt, W, H)
  if wgt.sub.LINK == "FIND" then return pageFind(wgt, W, H) end
  local i = setmetatable({}, { __index = function(_, k) return wgt.inp[k] end })
  local st = wgt.st
  local y0 = 6
  local lw = floor(W * 0.5) - 6
  box(4, y0, lw, 92, C.surface, 8)
  text(12, y0 + 4, 200, "Link margin", F_S, C.muted)
  text(12, y0 + 20, lw - 16, function() local m = margin(i); return m and string.format("%+d dB", m) or "-" end, F_V,
    function() local m = margin(i); return m and m < 5 and C.errText or m and m < 10 and C.warn or C.text end)
  text(12, y0 + 56, lw - 16, function() return rangeLeft(margin(i)) end, F_S, C.text)
  text(12, y0 + 72, lw - 16, function()
    local f = i.floor
    return f and i.rate and ("above the " .. f .. " dBm floor of " .. i.rate) or "rate unknown"
  end, F_S, C.muted)
  local rows = {
    { "LQ", function() return i.lq and (floor(i.lq) .. " %") or "-" end },
    { "RSSI 1 / 2", function() if not (i.rss1 or i.rss2) then return "-" end
      return (i.rss1 and floor(i.rss1) or "-") .. " / " .. (i.rss2 and floor(i.rss2) or "-") .. " dBm" end },
    { "SNR", function() return i.snr and (floor(i.snr) .. " dB") or "-" end },
    { "TX power now", function() return i.pwr and (floor(i.pwr) .. " mW") or "-" end },
  }
  for k, r in ipairs(rows) do
    local y = y0 + 100 + (k - 1) * 24
    text(12, y, 110, r[1], F_S, C.muted)
    text(120, y - 2, lw - 120, r[2], F_B, C.text)
  end
  -- Find my quad, or (switched off inside Find / restore pending) putting ELRS back
  local fy = H - 46 - 40
  local fr = wgt.find.restore()
  local code = not st.armed and bindCode()             -- a bind code from the setup page: its button beside Find
  local fw = code and floor((lw - 4) / 2) or lw
  if code then
    button(8 + fw, fy, lw - fw - 4, 36, "Apply bind code", function()
      wgt.link.phase, wgt.link.code = "bind", code; wgt.dirty = true end, C.accent, C.dark, F_S)
  end
  if fr and not wgt.findQ and fsx.mine(fr.model) then
    button(4, fy, fw, 36, code and "Put ELRS back" or "Put ELRS back (search settings)", function()
      if not (st.armed and st.link == "up") and not fsx.armSwitch(st.fc.ranges) then findRestore(wgt); wgt.dirty = true end end, C.accent, C.dark, F_S)
  else
    button(4, fy, fw, 36, wgt.findQ and "Putting ELRS back..." or (wgt.findMsg or "Find my quad"), function()
      if not wgt.findQ then wgt.findMsg = nil; wgt.goSub("LINK", "FIND") end end, C.rule, C.text, F_S)
  end
  -- right: the module's own settings
  local rx, rw = lw + 12, W - lw - 16
  box(rx, y0, rw, H - 46 - y0 - 4, C.surface, 8)
  text(rx + 8, y0 + 4, rw - 16, "ELRS module", F_S, C.muted)
  local E = wgt.elrs
  -- two tiles: what the module runs now (tap: change one setting), and presets (ready-made or saved, one tap)
  local MR = { { "rate", "Packet rate", "" }, { "power", "TX power", " mW" }, { "tlm", "Telem Ratio", "" } }
  local ok = E and E.state == "done" and (E.f.rate or E.f.power) and not st.armed
  local th = H >= 300 and 58 or 52
  local uid = st.craft and st.craft.uid
  if ok then
    local y1, th1 = y0 + 22, th + 18
    button(rx + 8, y1, rw - 16, th1, "", function()
      local out = {}
      for _, m in ipairs(MR) do if E.f[m[1]] then out[#out + 1] = { m[2], m[1], (nm(m[1], curOpt(E, m[1])) or "-") .. m[3] } end end
      wgt.pick = { title = "ELRS settings", list = out, cur = -1,
        set = function(key) if not st.armed then wgt.link.key, wgt.link.phase = key, "pick" end end }
      wgt.dirty = true
    end, C.rule)
    K.hits[#K.hits][7] = "ELRS settings"
    text(rx + 16, y1 + 5, rw - 50, "Settings now", F_S, C.muted)
    text(rx + 16, y1 + 22, rw - 50, function() return (curOpt(E, "rate") or "-") .. " / " .. (curOpt(E, "power") or "-") .. " mW" end, F_B, C.text)
    text(rx + 16, y1 + th1 - 22, rw - 50, function() return "Telem ratio: " .. (nm("tlm", curOpt(E, "tlm")) or "-") end, F_S, C.muted)
    icon(rx + rw - 28, y1 + floor(th1 / 2) - 7, "chev_w")
    local y2, fl = y1 + th1 + 4, favs(uid)              -- read once per build, not per live update (SD)
    button(rx + 8, y2, rw - 16, th, "", function()
      local list, out = favs(uid), {}
      for k, fv in ipairs(list) do
        out[k] = { fv.quad and (st.craft.name or fv.name) or fv.name, k, favLine(fv), fv.mine or not fv.set or nil }
      end
      wgt.pick = { title = "ELRS presets", list = out, cols = 2, cur = -1,
        note = "Outlined: yours. Tap one to see its change first; Edit there sets each value.",
        set = function(k)                      -- an empty one opens the editor, filled with the settings now
          local L2 = wgt.link
          L2.fav = k
          if list[k].set then L2.phase = "fav"
          else
            L2.fedit = {}
            for _, fk in ipairs(FAVKEYS) do L2.fedit[fk[1]] = curOpt(E, fk[1]) end
            L2.phase = "favedit"
          end
        end }
      wgt.dirty = true
    end, C.rule)
    K.hits[#K.hits][7] = "Presets"
    text(rx + 16, y2 + 5, rw - 50, "Presets", F_S, C.muted)
    text(rx + 16, y2 + th - 28, rw - 50, function()
      for _, fv in ipairs(fl) do if favOn(E, fv) then return fv.name .. " (on now)" end end
      return "None on now"
    end, F_B, C.text)
    icon(rx + rw - 28, y2 + floor(th / 2) - 7, "chev_w")
  else
    text(rx + 8, y0 + 26, rw - 16, function()
      if st.armed then return "Armed - change it after landing" end
      if not E then return "" end
      if E.state == "failed" then return "The module did not answer. Use the ELRS Lua." end
      if E.state ~= "done" then return "Reading the module..." end
      return "Not found on this module. Use the ELRS Lua."
    end, F_S, function() return E and E.state == "failed" and C.warn or C.muted end)
  end
  -- VTX on the quad: the same tile as the two above, under a gap, so it doesn't read as part of the ELRS module
  local vy = H - 50 - th - 4
  box(rx, vy - 10, rw, 6, C.bg)
  if st.link ~= "up" and not st.armed and (not wgt.usbSim or wgt.usbOwn) then
    button(rx + 8, vy, rw - 16, th, "", function()
      if E and (E.state == "done" or E.state == "failed" or wgt.usbOwn) and not st.armed and st.link ~= "up" and not simKind(wgt) then
        wgt.link.phase = "sim"; wgt.dirty = true
      end
    end, C.rule)
    K.hits[#K.hits][7] = "Simulator"
    text(rx + 16, vy + 5, rw - 50, "No quad linked", F_S, C.muted)
    text(rx + 16, vy + th - 28, rw - 50, function()
      local sk = simKind(wgt)
      return sk and ((sk == "usb" and "USB" or SIMNAME[sk]) .. " sim on - Stop on FLY") or "Simulator"
    end, F_B, C.text)
    icon(rx + rw - 28, vy + floor(th / 2) - 7, "chev_w")
    return
  end
  button(rx + 8, vy, rw - 16, th, "", function()
    local v, t = st.fc.vtx, wgt.vtxt
    if st.armed or not (v and v.kind == "analog" and t and t.ok) then return end
    wgt.vtxUi = { phase = "pick", band = v.band, chan = v.channel, power = v.power, pit = v.pit }; wgt.dirty = true
  end, C.rule)
  K.hits[#K.hits][7] = "VTX"
  text(rx + 16, vy + 5, rw - 50, "VTX on the quad", F_S, C.muted)
  text(rx + 16, vy + th - 28, rw - 50, function()   -- the type is read from the FC on every connect, never cached
    local v, t = st.fc.vtx, wgt.vtxt
    if not v or not v.kind then return st.link ~= "up" and "Connect the quad" or st.reading and "Reading the quad..." or "No VTX found" end
    if v.kind == "digital" then return "Digital: goggles" end
    if not (t and t.ok) then return t and t.bad and "Table unreadable" or "Reading table..." end
    local B, L = t.bands[v.band], t.powers[v.power] and t.powers[v.power].label
    local pw = L and (tonumber(L) and (L .. "mW") or L) or ("P" .. v.power)
    return (B and B.letter or "?") .. v.channel .. " " .. (B and B.freqs[v.channel] or "?") .. " " .. (v.pit and "Pit" or pw)
  end, F_B, C.text)
  icon(rx + rw - 28, vy + floor(th / 2) - 7, "chev_w")
end

return { page = pageLink, overlay = linkOverlay, vtx = vtxOverlay }
end
