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
  }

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
      if b and not err then step[2](b) end      -- a failed read leaves that part nil (hidden in the UI)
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
      S.fc, S.reading = {}, nil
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
