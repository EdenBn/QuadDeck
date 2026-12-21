--[[
  QuadDeck · state layer: what is connected, armed or not, and what the FC told us.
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
    statusAt = -1e9,
    raw = {},             -- connect reads as they came, for the change check
  }

  -- one-time reads after the link comes up, in order; each step optional by API version
  local STEPS = {
    { 1,   function(b) S.fc.api = P.api(b) end },
    { 2,   function(b) S.fc.variant = P.variant(b) end },
    { 3,   function(b) S.fc.version = P.fcVersion(b) end },
    { 4,   function(b) S.fc.board = P.board(b) end },
    { 160, function(b) S.fc.uid = P.uid(b) end },
    { 10,  function(b) S.fc.name = P.name(b) end },
    { 88,  function(b) S.fc.vtx = P.vtx(b) end },
    { 32,  function(b) S.fc.battery = P.batteryConfig(b) end },
    { 130, function(b) S.fc.cells = (b[1] or 0) > 0 and b[1] or nil end },   -- MSP_BATTERY_STATE: cells the FC detected (0 = none)
    { 34,  function(b) S.fc.ranges = P.modeRanges(b) end },
    { 238, function(b) if S.fc.ranges then P.modeExtra(b, S.fc.ranges) end end, 1.41 },
    { 119, function(b) S.fc.boxIds = P.boxIds(b) end },
    -- a page holds 32 modes (msp_box.c): a full page means more, e.g. USER1-4 on a big build
    { 119, function(b) local t = P.boxIds(S.fc.boxIds); for _, x in ipairs(b) do t[#t + 1] = x end; S.fc.boxIds = t end,
      page = 1, when = function() return S.fc.boxIds and #S.fc.boxIds == 32 end },
    { 70,  function(b) S.fc.flash = P.flash(b) end },
    { 42,  function(b) S.fc.mixer = P.mixer(b) end },
    { 150, function(b) S.fc.status = P.statusEx(b, S.fc.api and S.fc.api.v); if S.noFm and S.fc.status then S.armed = S.fc.status.armed end end },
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
        return a and b and a ~= b and ("Capacity " .. a .. " to " .. b .. " mAh") or "Battery settings"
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
        local o = c[k] and tostring(c[k])        -- an all-digit fingerprint reads back from the file as a number
        if o and o ~= v then news[#news + 1] = f[3](o, v) end
        c[k] = v
      end
    end
    local api = S.fc.api and S.fc.api.v
    local fA = tonumber(c.fA)                    -- (a damaged file: not a number, no news)
    if api and fA and math.abs(fA - api) > 0.001 then news[#news + 1] = string.format("Firmware API %.2f to %.2f", fA, api) end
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
    if step.when and not step.when() then return nextStep(i + 1, now) end
    msp.request(step[1], step.page and { step.page } or nil, function(b, err)
      if err == "cancelled" then S.reading, S.retryAt = nil, S.now + 1000 return end   -- start over (see below)
      if i == 1 and not b then                   -- no answer at all: receiver linked, FC silent; retry in 5 s
        S.fc.silent, S.retryAt, S.reading = true, S.now + 5000, nil
        return
      end
      S.fc.silent = nil
      if b and not err then step[2](b); if not step.page then S.raw[step[1]] = b end end      -- a failed read leaves that part nil (hidden in the UI)
      nextStep(i + 1, now)
    end)
  end

  function S.update(now, inp)
    S.now = now
    -- armed: the CRSF flight mode ends in '*' while disarmed; Betaflight 2025+ also '!' (arming disabled)
    -- and '?' (GPS rescue not ready)
    -- "!FS!" (failsafe) carries no suffix, armed or not (crsf.c): it keeps the last known state
    S.noFm = inp.link and not inp.fm                -- no FM sensor: armed comes from STATUS_EX alone
    if inp.link and inp.fm and inp.fm ~= "!FS!" then
      S.armed = not string.find(inp.fm, "[%*!%?]$")
    end

    if inp.link and S.link ~= "up" then         -- link came (back)
      S.link, S.failsafe = "up", false
      S.fc, S.raw, S.reading = {}, {}, nil
      if not S.armed then nextStep(1, now) end
    elseif not inp.link and S.link == "up" then  -- link went
      S.link = "lost"
      S.lastArmed = S.armed
      S.failsafe = S.armed
      if not inp.fm then S.armed = false end     -- no FM: unknown now; STATUS_EX tells again after the link
      msp.cancel()
    end

    if S.armed and not S.noFm then               -- (no FM: the STATUS_EX poll must run)
      if msp.busy() then msp.cancel() end        -- arming stops every question at once
      if S.reading then S.reading = nil end
    end

    -- linked, disarmed, nothing read yet (FC silent, reads cancelled, or the link came back while armed): read again
    if S.link == "up" and not S.armed and not S.fc.uid and not S.reading and now >= (S.retryAt or 0) and not msp.busy() then
      S.retryAt = now + 5000
      nextStep(1, now)
    end

    -- STATUS_EX once a second on FLY, every 5 s elsewhere (FC temperature); disarmed, after the connect reads
    -- (no FM sensor: STATUS_EX keeps going every 2 s while armed, the only way to see the disarm)
    local allowed = S.link == "up" and (not S.armed or S.noFm)
    if allowed and not S.reading and S.fc.uid and now >= S.statusAt + (S.armed and 2000 or inp.page == "FLY" and 1000 or 5000) and not msp.busy() then
      S.statusAt = now
      msp.request(150, nil, function(b, err)
        if b and not err then
          S.fc.status = P.statusEx(b, S.fc.api and S.fc.api.v)
          if S.fc.status and (S.fc.status.armed or S.noFm) then S.armed = S.fc.status.armed end
        end
      end)
      if not S.armed and not S.fc.noEsc and now >= (S.escDue or 0) then         -- hottest ESC every 5 s, if it reports any
        S.escDue = now + 5000
        msp.request(134, nil, function(b, err)
          if err == "error" then S.fc.noEsc = true end
          S.fc.escTemp = b and not err and P.escTemp(b) or nil
        end)
      end
    end
    msp.tick(now, allowed)
  end

  return S
end
