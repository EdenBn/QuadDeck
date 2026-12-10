--[[
  TXLauncher · state layer: what is connected, armed or not, and what the FC told us.
  Pure logic (no EdgeTX calls), so it is tested on the PC. main.lua feeds it once per refresh:
    st.update(nowMs, { link = bool, fm = "ACRO*" | nil, page = "FLY" | ... })
  Safety rules: no MSP while armed or without telemetry; identifying a craft never writes;
  a link drop while armed is a failsafe, not a landing.
]]
return function(msp, P, store)
  local S = {
    link = "none",        -- none | up | lost
    armed = false,        -- from the CRSF flight mode (no '*' = armed), else STATUS_EX
    lastArmed = false,    -- last known state before the link went away
    failsafe = false,     -- link lost while armed
    fc = {},              -- api, uid, name, vtx, ranges, boxIds, status
    craft = store.load("last"), -- last used craft, kept while unplugged (shown "last seen")
    reading = nil,        -- connect read step, nil when done
    statusDue = 0,
    raw = {},             -- connect reads as they came, for the change check
  }

  -- one-time reads after the link comes up, in order; each step optional by API version
  local STEPS = {
    { 1,   function(b) S.fc.api = P.api(b) end },
    { 160, function(b) S.fc.uid = P.uid(b) end },
    { 10,  function(b) S.fc.name = P.name(b) end },
    { 88,  function(b) S.fc.vtx = P.vtx(b) end },
    { 32,  function(b) S.fc.battery = P.batteryConfig(b) end },
    { 34,  function(b) S.fc.ranges = P.modeRanges(b) end },
    { 238, function(b) if S.fc.ranges then P.modeExtra(b, S.fc.ranges) end end, 1.41 },
    { 119, function(b) S.fc.boxIds = P.boxIds(b) end },
    { 70,  function(b) S.fc.flash = P.flash(b) end },
    { 42,  function(b) S.fc.mixer = P.mixer(b) end },
    { 150, function(b) S.fc.status = P.statusEx(b, S.fc.api and S.fc.api.v) end },
    { 111, function() end },                     -- rates and PID sliders: read only to notice changes
    { 140, function() end },
  }

  -- what each read looks like, kept per craft; a different look at the next connect = "changed in Betaflight".
  -- Rates and PID sliders are kept per profile. shortcut: with PID sliders off, plain PID edits go unnoticed.
  local function hx(b, n) local t = {}; for i = 1, math.min(n, #b) do t[i] = string.format("%02X", b[i]) end; return table.concat(t) end
  local function un(s) local b = {}; for h in string.gmatch(s, "%x%x") do b[#b + 1] = tonumber(h, 16) end; return b end
  local AXES = { Roll = { 1, 2, 3 }, Pitch = { 13, 14, 4 }, Yaw = { 12, 11, 5 } }
  local SL = { "", "Master", "Roll:pitch", "I", "D", "P&I", "Dyn. damping", "FF" }
  local FP = {
    [111] = { "R", function(b) return #b >= 23 and hx(b, 23) end, function(o, n)
      local a, b, t = un(o), un(n), {}
      if a[23] ~= b[23] then return "Rates type" end
      for _, k in ipairs({ "Roll", "Pitch", "Yaw" }) do
        for _, i in ipairs(AXES[k]) do if a[i] ~= b[i] then t[#t + 1] = k; break end end
      end
      return "Rates " .. (#t > 0 and table.concat(t, ", ") or "throttle curve")
    end },
    [140] = { "P", function(b) return #b >= 8 and hx(b, 8) end, function(o, n)
      local a, b, t = un(o), un(n), {}
      if a[1] ~= b[1] then return "PID sliders turned " .. (b[1] == 0 and "off" or "on") end
      for i = 2, 8 do if a[i] ~= b[i] then t[#t + 1] = string.format("%s %.2f to %.2f", SL[i], a[i] / 100, b[i] / 100) end end
      return "PIDs " .. table.concat(t, ", ")
    end },
    [32] = { "B", function(b) local c = P.batteryConfig(b); return c and string.format("%d,%.2f,%.2f,%.2f", c.capacity, c.min, c.max, c.warn) end,
      function(o, n)
        local a, b = string.match(o, "^(%d+)"), string.match(n, "^(%d+)")
        return a ~= b and ("Capacity " .. a .. " to " .. b .. " mAh") or "Battery voltages"
      end },
    [34] = { "M", function(b) local t = {}; for _, r in ipairs(P.modeRanges(b) or {}) do t[#t + 1] = r.id .. ":" .. r.aux .. ":" .. r.lo .. "-" .. r.hi end
      return table.concat(t, ";") end, function() return "Mode switches" end },
    [88] = { "V", function(b) local v = P.vtx(b); return v and v.band and (v.band .. "," .. v.channel .. "," .. v.power) end,
      function() return "VTX channel / power" end },
    [42] = { "X", function(b) local m = P.mixer(b); return m and (m.name .. (m.propsOut and ", props out" or ", props in")) end,
      function(_, n) return "Frame now " .. n end },
  }
  local function fpKey(cmd)
    local st, k = S.fc.status, FP[cmd][1]
    if cmd == 111 then return "f" .. k .. (st and st.rateProfile or 1) end
    if cmd == 140 then return "f" .. k .. (st and st.pidProfile or 1) end
    return "f" .. k
  end
  -- a write from this widget is not news: keep the new look without reporting it
  function S.snap(cmd, b)
    local c = S.craft
    local v = c and FP[cmd] and b and FP[cmd][2](b)
    if not v then return end
    c[fpKey(cmd)] = v
    if not S.newCraft then store.save(c.uid, c) end
  end

  local function identify(now)
    local uid = S.fc.uid and S.fc.uid.uid
    if not uid then return end
    local c = store.load(uid)
    S.newCraft = c == nil
    c = c or { uid = uid }                       -- new craft: suggested in the header, nothing written
    c.name = (S.fc.name and S.fc.name.name ~= "" and S.fc.name.name) or c.name or "CRAFT"
    c.video = S.fc.vtx and S.fc.vtx.kind
    c.capacity = S.fc.battery and S.fc.battery.capacity or c.capacity
    c.lastSeen = now
    local news = {}
    for cmd, f in pairs(FP) do
      local b, k = S.raw[cmd], fpKey(cmd)
      local v = b and f[2](b)
      if v then
        if c[k] and c[k] ~= v then news[#news + 1] = f[3](c[k], v) end
        c[k] = v
      end
    end
    local api = S.fc.api and S.fc.api.v
    if api and c.fA and math.abs(c.fA - api) > 0.001 then news[#news + 1] = string.format("Firmware API %.2f to %.2f", c.fA, api) end
    c.fA = api or c.fA
    if #news > 0 then                            -- kept until OK on CRAFT; newest first, 200 chars at most
      table.sort(news)
      c.chg = string.sub(table.concat(news, "; ") .. (c.chg and ("; " .. c.chg) or ""), 1, 200)
    end
    S.craft = c
    store.save("last", c)
    if not S.newCraft then store.save(uid, c) end
  end

  local function nextStep(i, now)
    local api = S.fc.api and S.fc.api.v or 0
    while STEPS[i] and STEPS[i][3] and api < STEPS[i][3] do i = i + 1 end
    S.reading = STEPS[i] and i or nil
    if not S.reading then identify(now) return end
    local step = STEPS[i]
    msp.request(step[1], nil, function(b, err)
      if i == 1 and not b then                   -- no answer at all: receiver linked, FC silent; retry in 5 s
        if err ~= "cancelled" then S.fc.silent, S.retryAt, S.reading = true, S.now + 5000, nil end
        return
      end
      S.fc.silent = nil
      if b and not err then step[2](b); S.raw[step[1]] = b end      -- a failed read leaves that part nil (hidden in the UI)
      if err ~= "cancelled" then nextStep(i + 1, now) end
    end)
  end

  function S.update(now, inp)
    S.now = now
    -- armed: CRSF flight mode carries '*' while disarmed (Betaflight)
    if inp.link and inp.fm then
      S.armed = string.sub(inp.fm, -1) ~= "*"
    end

    if inp.link and S.link ~= "up" then         -- link came (back)
      S.link, S.failsafe = "up", false
      S.fc, S.raw, S.reading = {}, {}, nil
      if not S.armed then nextStep(1, now) end
    elseif not inp.link and S.link == "up" then  -- link went
      S.link = "lost"
      S.lastArmed = S.armed
      S.failsafe = S.armed
      msp.cancel()
    end

    if S.armed then
      if msp.busy() then msp.cancel() end        -- arming stops every question at once
      if S.reading then S.reading = nil end
    end

    if S.link == "up" and not S.armed and S.fc.silent and now >= (S.retryAt or 0) and not msp.busy() then
      S.retryAt = now + 5000
      nextStep(1, now)
    end

    -- STATUS_EX once a second, disarmed, on FLY, after the connect reads
    local allowed = S.link == "up" and not S.armed
    if allowed and not S.reading and S.fc.uid and inp.page == "FLY" and now >= S.statusDue and not msp.busy() then
      S.statusDue = now + 1000
      msp.request(150, nil, function(b, err)
        if b and not err then
          S.fc.status = P.statusEx(b, S.fc.api and S.fc.api.v)
          if S.fc.status and S.fc.status.armed then S.armed = true end
        end
      end)
    end
    msp.tick(now, allowed)
  end

  return S
end
