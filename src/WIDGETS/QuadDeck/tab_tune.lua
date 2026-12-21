-- QuadDeck · TUNE tab: rates, PIDs, filters, profiles, history; every write through T.writer (loaded the first time the tab opens; the shared screen kit comes in U)
-- © 2026 Eden Banim
return function(U)
local C, F_B, F_S, F_T, K, P, T, backRow = U.C, U.F_B, U.F_S, U.F_T, U.K, U.P, U.T, U.backRow
local box, button, cover, floor, hit, icon, live, max = U.box, U.button, U.cover, U.floor, U.hit, U.icon, U.live, U.max
local min, store, text, tile = U.min, U.store, U.text, U.tile
---------------------------------------------------------------- TUNE
-- reads 111 (+140) when TUNE opens on a connected, disarmed craft; every write goes through T.writer
local function tuneRead(wgt)
  local tu, st = wgt.tune, wgt.st
  if st.link ~= "up" then tu.asked = false end            -- link back: read again (the FC may have changed meanwhile)
  if tu.asked or st.link ~= "up" or st.armed or st.reading then return end
  tu.asked = true
  local api = st.fc.api and st.fc.api.v
  local function same(a, b) return a and b and T.diff(a.bytes, b) == 0 end   -- the FC unchanged: the edits stay
  wgt.msp.request(150, nil, function(b)
    local s2 = b and P.statusEx(b, api)
    if s2 then st.fc.status = s2; tu.prof = { pid = s2.pidProfile, rate = s2.rateProfile }; wgt.dirty = true end
  end)
  wgt.msp.request(111, nil, function(b)
    local keep = same(tu.rates, b) and tu.redit
    tu.rates = T.rates(b, api)
    tu.redit = tu.rates and (keep or T.copy(b))
    wgt.dirty = true
    if api and api >= 1.44 then
      wgt.msp.request(140, nil, function(b2)
        local keep = same(tu.simple, b2) and tu.sedit
        tu.simple, tu.pvBase = T.simple(b2, api), keep and tu.pvBase
        tu.sedit = tu.simple and (keep or T.copy(b2))
        wgt.dirty = true
      end)
    end
  end)
end

local function tuneSet(wgt, phase, msg)
  wgt.tune.phase, wgt.tune.msg, wgt.tune.at = phase, msg, getTime(); wgt.dirty = true
  local Lt = wgt.lt                                   -- Lights: the buttons run while writing, then flash the result
  if Lt and phase == "busy" then Lt.loading() elseif Lt and phase == "result" then Lt.loading(false); Lt.flash(wgt.tune.ok) end
end

-- what Save writes for the open view: { read, write, old, new, name }
local function tuneJob(wgt)
  local tu = wgt.tune
  if tu.view == "PIDS" or tu.view == "FILTERS" then
    return tu.simple and { read = 140, write = 141, old = tu.simple.bytes, new = tu.sedit, name = tu.view == "PIDS" and "PIDs" or "filters" }
  end
  return tu.rates and { read = 111, write = 204, old = tu.rates.bytes, new = tu.redit, name = "rates" }
end
local function tuneChanges(wgt)
  local n = 0
  for _, v in ipairs({ "RATES", "PIDS" }) do
    local o = wgt.tune.view; wgt.tune.view = v
    local j = tuneJob(wgt); if j then n = n + T.diff(j.old, j.new) end
    wgt.tune.view = o
  end
  return n
end

-- the trial running on this quad (one tried on another quad is not this one's)
local function trialOf(wgt)
  local tr, c = wgt.tune.trial, wgt.st.craft
  if tr and (not tr.uid or tr.uid == (c and c.uid)) then return tr end
end

local function tuneWrite(wgt, job)
  local st, tu = wgt.st, wgt.tune
  local uid = st.craft and st.craft.uid or "unknown"
  local tr = trialOf(wgt)
  local again = tr and tr.read == job.read and (job.try or job.keep or job.revert)
  if tr and not again then                                 -- any 250 would keep the tried values: Keep or Revert first
    tu.ok, tu.kind, tu.noRestore = false, "none", true
    return tuneSet(wgt, "result", "Keep or revert the values you are trying first")
  end
  local was = again and tr.new or job.old                  -- what the FC holds now: checked again just before the write
  local function holds(b, x) if job.read == 140 then return (T.check140(x)(b)) end return T.diff(b, x) == 0 end
  if job.try and again then job.old = tr.old end           -- trying again: "old" stays the saved values
  local function backup()                                  -- backup first (TUNE > History), only once the write really goes
    if again then return end
    local d = getDateTime and getDateTime()                -- (a restore backs up what it replaces: restore again = undo)
    return store.save(uid .. "-bak-" .. job.read, { hex = T.hex(job.old), api = st.fc.api and st.fc.api.v, len = #job.old,
      prof = tu.prof and (job.read == 140 and tu.prof.pid or tu.prof.rate),
      at = d and string.format("%02d.%02d %02d:%02d", d.day, d.mon, d.hour, d.min) or "" })
  end
  tu.lastRead, tu.noRestore = job.read, nil
  if not tu.prof then tu.ok, tu.kind = false, "none"; return tuneSet(wgt, "result", "Profile not read yet - nothing written. Reopen TUNE") end
  tuneSet(wgt, "busy", "Checking disarmed")
  local pr = tu.prof and (job.write == 141 and { pid = tu.prof.pid } or { rate = tu.prof.rate })
  tu.retry = nil
  wgt.writer.run(job.read, job.write, job.new, function(ok, msg, back, kind)
    if ok and not job.try then st.snap(job.read, back) end   -- (a trial is not the quad's saved state)
    if kind ~= "none" or string.find(msg, "Profile", 1, true) or string.find(msg, "Changed on the FC", 1, true) then   -- show what the FC holds now
      tu.asked = false; tu.rates, tu.simple = nil, nil
      tuneRead(wgt)
    end
    if string.find(msg, "No reply from the FC", 1, true) then tu.retry = job end
    if ok and job.revert then tu.trial, kind, msg = nil, "reverted", "The saved values run again"
    elseif (ok or kind == "unknown") and job.try then   -- unknown: it may run, so Keep / Revert stay offered
      tu.trial = { read = job.read, write = job.write, new = job.new, old = job.old, name = job.name, uid = st.craft and st.craft.uid }
    elseif ok and job.keep then tu.trial = nil end
    tu.ok, tu.kind = ok, kind
    tuneSet(wgt, "result", msg)
  end, function(stepName) tu.msg = stepName; if stepName == "Writing" and backup() == false then return false end end, pr, job.write == 141 and T.check140(job.new) or nil, job.try,
    function(b) return holds(b, was) or (again and holds(b, tr.old)) end)   -- Revert saves too: Betaflight may have saved the trial on a disarm
end

-- switch PID or rate profile: disarmed check → MSP_SELECT_SETTING → EEPROM → read back (rule 1)
local function profileSwitch(wgt, kind, n)
  local st, tu, m = wgt.st, wgt.tune, wgt.msp
  local api = st.fc.api and st.fc.api.v
  local was = st.fc.status and (kind == "pid" and st.fc.status.pidProfile or st.fc.status.rateProfile)
  local label = (kind == "pid" and "PID" or "Rate") .. " profile "
  local function done(ok, msg, k) tu.ok, tu.kind, tu.noRestore = ok, k or (ok and "saved" or "none"), true; tuneSet(wgt, "result", msg) end
  if trialOf(wgt) then return done(false, "Keep or revert the values you are trying first") end
  tu.prevProfile = { kind, was }
  tuneSet(wgt, "busy", "Checking disarmed")
  m.request(150, nil, function(b)
    local s0 = b and P.statusEx(b, api)
    if not s0 then return done(false, "No reply from the FC. Check the battery is plugged in") end
    if s0.armed then return done(false, "Armed - nothing changed") end
    local function save()
      tu.msg = "Saving"
      m.request(250, nil, function(_, err2)
        if err2 then tu.asked = false; return done(false, "Switched, not saved: unplugging the battery undoes it", "active") end
        m.request(150, nil, function(b2)
          local s2 = b2 and P.statusEx(b2, api)
          if s2 then st.fc.status = s2 end
          local now = s2 and (kind == "pid" and s2.pidProfile or s2.rateProfile)
          tu.asked = false; tu.rates, tu.simple = nil, nil              -- read the new profile's values
          if now == n then done(true, label .. n .. " (was " .. (was or "?") .. ")")
          else done(false, "Read back shows profile " .. tostring(now), "unknown") end
        end)
      end, true)
    end
    tu.msg = "Switching"
    m.request(210, { kind == "pid" and (n - 1) or (n - 1 + 128) }, function(_, err)
      if not err then return save() end
      if err == "error" then return done(false, "The FC refused the switch") end
      if err == "refused" then return done(false, (m.why or "Not safe") .. " - nothing changed") end
      m.request(150, nil, function(b2)                -- no reply (timeout, link lost): the switch may have landed
        local s2 = b2 and P.statusEx(b2, api)
        local now = s2 and (kind == "pid" and s2.pidProfile or s2.rateProfile)
        if now == n then return save() end
        if s2 then return done(false, "No reply to the switch - nothing changed") end
        done(false, "No reply to the switch or the check - read again", "unknown")
      end)
    end, true)
  end)
end

-- trying values (not saved): an amber strip on TUNE with Keep (save) and Revert (the saved values again)
local function trialStrip(wgt, W, y)
  local tu, st = wgt.tune, wgt.st
  local tr = trialOf(wgt)
  if not tr then
    if tu.trialMsg then
      box(4, y, W - 8, 38, C.surface, 6)
      text(12, y + 10, W - 110, tu.trialMsg, F_S, C.text)
      button(W - 92, y + 1, 84, 36, "OK", function() tu.trialMsg = nil; wgt.dirty = true end, C.rule, C.text, F_S)
      return true
    end
    return false
  end
  box(4, y, W - 8, 38, C.warnDark, 6)
  text(12, y + 10, W - 200, "Trying " .. tr.name .. " - not saved", F_S, C.white)
  local function job(extra)
    local j = { read = tr.read, write = tr.write, name = tr.name }
    for k, v in pairs(extra) do j[k] = v end
    return j
  end
  button(W - 184, y + 1, 84, 36, "Revert", function()
    if st.link == "up" and not st.armed and not tu.phase then
      tuneWrite(wgt, job({ new = T.copy(tr.old), old = tr.new, restore = true, revert = true }))
    end
  end, C.rule, C.text, F_S)
  button(W - 94, y + 1, 86, 36, "Keep", function()
    if st.link == "up" and not st.armed and not tu.phase then
      tuneWrite(wgt, job({ new = T.copy(tr.new), old = tr.old, keep = true }))
    end
  end, C.accent, C.dark, F_S)
  return true
end
local function tuneHome(wgt, W, H)
  local tu, st = wgt.tune, wgt.st
  local s2 = st.fc.status
  local uid = st.craft and st.craft.uid or "unknown"
  local nBak = (store.load(uid .. "-bak-111") and 1 or 0) + (store.load(uid .. "-bak-140") and 1 or 0)
  local list = {
    { "Rates", function() local r = tu.rates; if not r then return st.link == "up" and "reading..." or "connect a craft" end
        local m = T.curve(r.type, r.bytes, 1, 1)
        local tn = tostring(r.type or "?"); return string.upper(string.sub(tn, 1, 1)) .. string.lower(string.sub(tn, 2)) .. ", roll max" end, "RATES", nil,
      function() local r = tu.rates; local m = r and T.curve(r.type, r.bytes, 1, 1); return m and { tostring(floor(m + 0.5)), "°/s" } end },
    { "PIDs", function() local p = tu.simple; if not p then return st.link == "up" and "reading..." or "connect a craft" end
        return p.on and "Betaflight's sliders" or "PID Tuning off (read-only)" end, "PIDS", nil,
      function() local p = tu.simple; return p and (p.on and { "On", p.bytes[1] == 2 and "roll, pitch, yaw" or "roll, pitch" } or { "Off" }) end },
    { "Filters", function() local p = tu.simple; if not p then return st.link == "up" and "reading..." or "connect a craft" end
        return "Gyro" .. (p.bytes[36] == 1 and "" or " (off)") .. ", D " .. T.filtShow(T.FILT[4], p.bytes[19]) .. (p.bytes[18] == 1 and "" or " (off)") end, "FILTERS", nil,
      function() local p = tu.simple; return p and { T.filtShow(T.FILT[2], p.bytes[37]), "gyro" } end },
    { "Profiles", function() return s2 and "PID profile / rate profile" or "-" end, "PROFILES", nil,
      function() return s2 and { s2.pidProfile .. " / " .. s2.rateProfile } end },
    { "History", nBak > 0 and "backups to restore" or "no changes yet", "HISTORY", nil, function() return nBak > 0 and { tostring(nBak) } end },
  }
  local y0 = trialStrip(wgt, W, 6) and 48 or 6
  local ch = floor((H - 46 - y0 - 6 - 6) / 2)
  for k, t in ipairs(list) do                    -- no holes: the last row's tiles share its width
    local r, i = floor((k - 1) / 3), (k - 1) % 3
    local n = min(3, #list - r * 3)
    local cw = floor((W - 8 - (n - 1) * 6) / n)
    tile(4 + i * (cw + 6), y0 + r * (ch + 6), cw, ch, t[1], t[2], function() wgt.goSub("TUNE", t[3]) end, t[4], t[5])
  end
end
local function tuneProfiles(wgt, W, H)
  local st = wgt.st
  backRow(wgt, "TUNE", "Tune", "Profiles")
  local s2 = st.fc.status
  if not s2 then text(8, 60, W - 16, st.link == "up" and "Reading from the FC..." or "Connect a craft to switch profiles.", F_B, C.muted) return end
  text(8, 46, W - 16, "Tap a number to switch. You confirm first; the FC saves it.", F_S, C.muted)
  for row, kind in ipairs({ "pid", "rate" }) do
    local y = 70 + (row - 1) * 80
    local count = min(8, kind == "pid" and (s2.pidCount or 4) or (s2.rateCount or 4))
    text(8, y, 120, kind == "pid" and "PID profile" or "Rate profile", F_B, C.text)
    local bw = floor((W - 16 - (count - 1) * 8) / count)
    for k = 1, count do
      button(8 + (k - 1) * (bw + 8), y + 24, bw, 44, tostring(k), function()
        local now = kind == "pid" and st.fc.status.pidProfile or st.fc.status.rateProfile
        if k == now then return end
        local why = st.armed and "Armed: disarm to switch" or st.link ~= "up" and "No link to the craft"
          or tuneChanges(wgt) > 0 and "Save or revert your rate / PID changes first"
        if why then local tu = wgt.tune; tu.ok, tu.kind, tu.noRestore = false, "none", true; return tuneSet(wgt, "result", why) end
        wgt.tune.pick, wgt.tune.pickTo = kind, k; tuneSet(wgt, "pswitch")
      end, function() local now = st.fc.status and (kind == "pid" and st.fc.status.pidProfile or st.fc.status.rateProfile)
        return now == k and C.accent or C.surface end,
        function() local now = st.fc.status and (kind == "pid" and st.fc.status.pidProfile or st.fc.status.rateProfile)
        return now == k and C.dark or C.text end)
    end
  end
end
local function tuneHistory(wgt, W, H)
  local st, tu = wgt.st, wgt.tune
  backRow(wgt, "TUNE", "Tune", "History")
  text(8, 46, W - 16, "Values from before your last save. Restore writes them back, checked.", F_S, C.muted)
  local uid = st.craft and st.craft.uid or "unknown"
  local y = 76
  for _, r in ipairs({ { 111, 204, "Rates" }, { 140, 141, "PIDs" } }) do
    local bak = store.load(uid .. "-bak-" .. r[1])
    box(4, y, W - 8, 56, C.surface, 8)
    text(14, y + 8, 200, r[3], F_B + BOLD, C.text)
    text(14, y + 32, 260, bak and ((bak.at and bak.at ~= "") and ("saved before " .. bak.at) or "from an earlier save") or "no backup yet", F_S, C.muted)
    -- Restore follows Save's rules: a layout this QuadDeck knows, the same firmware and profile as the
    -- backup, and the values it replaces backed up first (so Restore again undoes it)
    local cur = r[1] == 140 and tu.simple or tu.rates
    local prof = tu.prof and (r[1] == 140 and tu.prof.pid or tu.prof.rate)
    local api = st.fc.api and st.fc.api.v
    local raw = bak and bak.hex and T.unhex(bak.hex)
    local why
    if raw then
      why = not (cur and cur.writable) and ("open " .. r[3] .. " first (read-only on this firmware)")
        or (bak.api and api and math.abs((tonumber(bak.api) or -1) - api) > 0.001) and "made on other firmware"   -- (unreadable: other)
        or ((bak.len and tonumber(bak.len) ~= #raw) or #raw ~= #cur.bytes) and "other layout"
        or (bak.prof and prof and tonumber(bak.prof) ~= prof) and ("made on profile " .. bak.prof) or nil
    end
    if raw then
      if why then text(W - 220, y + 18, 206, why, F_S, C.muted, RIGHT)
      else
        button(W - 140, y + 10, 126, 36, "Restore", function()
          if st.armed or st.link ~= "up" then return end
          tu.restoreJob = { read = r[1], write = r[2], new = raw, old = T.copy(cur.bytes), name = r[1] == 140 and "PIDs" or "rates", restore = true }
          tuneSet(wgt, "confirm")
        end, C.rule)
      end
    end
    y = y + 64
  end
end

local function pageTune(wgt, W, H)
  local tu, st = wgt.tune, wgt.st
  local sub = wgt.sub.TUNE
  if not sub then return tuneHome(wgt, W, H) end
  if sub == "PROFILES" then return tuneProfiles(wgt, W, H) end
  if sub == "HISTORY" then return tuneHistory(wgt, W, H) end
  if tu.phase == "compare" then return end            -- the compare step fills the screen (CPU: no page under it)
  local y0 = 6
  local locked = function() return st.armed or st.link ~= "up" end
  -- top bar: view switch left, Revert / Save right
  local job = tuneJob(wgt)
  local function changes() return job and T.diff(job.old, job.new) or 0 end
  -- one trial at a time: while values are being tried, the top row is Keep / Revert and editing waits
  local trying = trialStrip(wgt, W, y0) and trialOf(wgt)
  if not trying then
    if tu.trialMsg then tu.trialMsg = nil end
    backRow(wgt, "TUNE", "Tune", tu.view == "PIDS" and "PIDs" or tu.view == "FILTERS" and "Filters" or "Rates")
  end
  local writable = not trying and job and ((tu.view == "PIDS" and tu.simple.writable and tu.simple.on) or (tu.view == "FILTERS" and tu.simple.writable)
    or (tu.view == "RATES" and tu.rates.writable))
  if writable then
    button(W - 214, y0 - 2, 90, 36, "Revert", function()   -- grey text until something changed: nothing to revert
      if changes() > 0 then
        if tu.view ~= "RATES" then tu.sedit = T.copy(tu.simple.bytes) else tu.redit = T.copy(tu.rates.bytes) end
        wgt.dirty = true
      end
    end, C.surface, function() return changes() > 0 and C.text or C.muted end)
    button(W - 120, y0 - 2, 116, 36, function() local n = changes(); return n > 0 and ("Save " .. n) or "Save" end, function()
      if changes() > 0 and not locked() then tuneSet(wgt, "confirm") end
    end, function() return changes() > 0 and C.accent or C.surface end, function() return changes() > 0 and C.dark or C.muted end)
  end
  -- profile: which one the FC flies now; tap to switch (disarmed, nothing unsaved)
  local pkind = tu.view == "RATES" and "rate" or "pid"
  if not trying then button(172, y0 - 2, 90, 36, function()
    if st.armed then return "Locked" end
    local s2 = st.fc.status
    local n = s2 and (pkind == "pid" and s2.pidProfile or s2.rateProfile)
    return n and ("Profile " .. n) or "Profile"
  end, function()
    if locked() or not st.fc.status or tuneChanges(wgt) > 0 then return end
    tu.pick = pkind; tuneSet(wgt, "profile")
  end, C.surface, C.text, F_S) end

  local top = y0 + 40
  if st.link ~= "up" and not job then
    text(8, top + 8, W - 16, "Connect a craft (battery in, link up) to read its rates and PIDs.", F_B, C.muted)
    return
  end
  if not job then
    local old = tu.view ~= "RATES" and st.fc.api and st.fc.api.v < 1.44
    text(8, top + 8, W - 16, old and "PIDs and filters here need Betaflight 4.3 or newer." or "Reading from the FC...", F_B, C.muted)
    return
  end
  if not writable then
    local why = trying and "Fly it, then Keep or Revert. Editing waits until then."
      or tu.view == "PIDS" and not tu.simple.on and "Simplified tuning is off on this craft: read-only here."
      or "Read-only: this Betaflight version is not checked yet."
    text(8, H - 64, W - 16, why, F_S, C.muted)
  end

  if tu.view == "RATES" then
    local r, b = tu.rates, tu.redit
    local ty = T.RTYPE[b[23]] or r.type              -- the type being edited (a switch shows the new one)
    local cols = T.COLS[ty] or T.COLS.OTHER
    local NAME = { ACTUAL = "Actual", BETAFLIGHT = "Betaflight", QUICK = "Quick", KISS = "KISS", RACEFLIGHT = "Raceflight" }
    -- Rates Type, like Configurator's dropdown above the grid: step 1 of a type change (pick, compare, Try / Save)
    local conv = writable and T.DEFAULTS[ty] and ty == r.type
    button(4, top - 2, 200, 36, "", function()
      if not conv or locked() then return end
      -- Actual <> Betaflight keep the feel; any other change starts from Configurator's own values for that type
      local feel = ty == "ACTUAL" or ty == "BETAFLIGHT"
      local function how(to) return (feel and (to == "ACTUAL" or to == "BETAFLIGHT")) and "same feel" or "starting values" end
      wgt.pick = { title = "Rates Type (step 1 of 3)", cur = ty,
        list = { { "Actual", "ACTUAL", how("ACTUAL") }, { "Betaflight", "BETAFLIGHT", how("BETAFLIGHT") },
          { "Quick", "QUICK", how("QUICK") }, { "KISS", "KISS", how("KISS") }, { "Raceflight", "RACEFLIGHT", how("RACEFLIGHT") } },
        set = function(to)
          -- the edit table as it is now: a read of the FC since this page was drawn (after a save, a link back)
          -- puts a new one in tu.redit, and the old one would take the change unseen (compare stuck on "Working out")
          local b = tu.redit
          if not b or to == (T.RTYPE[b[23]] or r.type) then return end
          tu.cmpOld = T.copy(b)
          if how(to) == "same feel" then tu.conv, tu.cmpHow = T.convertJob(T.copy(b), to), "Worked out to keep the same feel."
          else
            local nb = T.defaults(b, to)
            for i = 1, #nb do b[i] = nb[i] end
            tu.cmpHow = (NAME[to] or to) .. ": Configurator's starting values."
          end
          tuneSet(wgt, "compare")
        end }
      wgt.dirty = true
    end, C.surface)
    K.hits[#K.hits][7] = "Rates Type"
    text(12, top + 6, 190, "Rates Type: " .. (NAME[ty] or ty) .. (ty ~= r.type and " (new)" or ""), F_S, ty ~= r.type and C.accent or C.text)
    if conv then icon(186, top + 9, "chev_w") end
    -- Sticks (the grid) or Throttle (Mid / Expo / Limit), both on Betaflight's Rates page
    local thr = tu.rview == "THR"
    for k, v in ipairs({ { "Sticks", nil }, { "Throttle", "THR" } }) do
      local on = tu.rview == v[2]
      button(W - 172 + (k - 1) * 84, top - 2, 82, 36, v[1], function() tu.rview = v[2]; wgt.dirty = true end,
        on and C.accent or C.surface, on and C.dark or C.text, F_S)
    end
    local gy = top + 40
    if thr then
      local api = st.fc.api and st.fc.api.v or 0
      local y, rh = gy, 36
      for _, f in ipairs(T.THR) do
        if (not f[6] or api >= f[6]) and b[f[2]] then
          local i = f[2]
          box(4, y, W - 8, rh - 2, C.surface, 4)
          text(12, y + 8, 200, "Throttle " .. f[1], F_B, C.text)
          text(W - 200, y + 7, 70, function() return f[5](b[i]) end, F_B + BOLD, function() return b[i] ~= r.bytes[i] and C.accent or C.text end, CENTER)
          if writable then
            local function bump(d) if not locked() then b[i] = max(f[3], min(f[4], b[i] + d)) end end
            button(W - 270, y + 1, 64, rh - 4, "-", function() bump(-1) end, C.rule)
            button(W - 124, y + 1, 64, rh - 4, "+", function() bump(1) end, C.rule)
          end
          y = y + rh
        end
      end
      return
    end
    local cx, cw = 62, 72
    local rh = min(38, floor((H - 46 - gy - 30 - 12 - 40) / 3))
    -- two-line column heads as Betaflight's TX Lua tables ("Center / Sens."), then max °/s like Configurator's Max Vel
    for c = 1, 3 do
      local n = cols[c][1]
      local a1, a2 = string.match(n, "^(%S+) (.+)$")
      text(cx + (c - 1) * (cw + 4), gy - 3, cw, a1 or "", F_S, C.muted, CENTER)
      text(cx + (c - 1) * (cw + 4), gy + 10, cw, a2 or n, F_S, C.muted, CENTER)
    end
    local mx = cx + 3 * (cw + 4)
    text(mx, gy - 3, 50, "Max", F_S, C.muted, CENTER)
    text(mx, gy + 10, 50, "°/s", F_S, C.muted, CENTER)
    for a, name in ipairs({ "Roll", "Pitch", "Yaw" }) do
      local y = gy + 30 + (a - 1) * (rh + 4)
      text(8, y + 9, 54, name, F_B, C.text)
      for c = 1, 3 do
        local x = cx + (c - 1) * (cw + 4)
        local function sel() return tu.sel[1] == a and tu.sel[2] == c end
        box(x - 2, y - 2, cw + 4, rh + 4, function() return sel() and C.accent or C.bg end, 8)
        box(x, y, cw, rh, C.surface, 6)
        -- changed from the FC's value: the value in accent, as the steppers (DESIGN: Stepper)
        text(x, y + 7, cw, function() return tostring(cols[c][2](b[T.byte(a, c)])) end, F_B + BOLD,
          function() return b[T.byte(a, c)] ~= r.bytes[T.byte(a, c)] and C.accent or C.text end, CENTER)
        hit(x, y, cw, rh, function() tu.sel = { a, c } end, true)
      end
      text(mx, y + 9, 50, function() local m = T.curve(ty, b, a, 1); return m and tostring(floor(m + 0.5)) or "-" end, F_B, C.muted, CENTER)
    end
    -- curve of the selected axis: deg/s against stick, both halves
    local gx, gh = mx + 54, 3 * (rh + 4) - 4
    local gw, gy2 = W - 4 - gx, gy + 30
    box(gx, gy2, gw, gh, C.surface, 6)
    box(gx + floor(gw / 2), gy2 + 4, 1, gh - 8, C.rule)
    box(gx + 4, gy2 + floor(gh / 2), gw - 8, 1, C.rule)
    if T.curve(ty, b, 1, 1) then
      local N, cv = 17, { ys = {} }               -- 17 dots, as the compare step (CPU: every object costs)
      local function curve()                  -- the dots' y, worked out again only when the axis or its values change
        local t0 = getTime()                     -- 21 dots ask in one update: the key is built once (CPU)
        if cv.at == t0 and cv.key then return cv end
        cv.at = t0
        local a, ax = tu.sel[1], T.AXES[tu.sel[1]]
        local key = a .. "," .. b[ax[1]] .. "," .. b[ax[2]] .. "," .. b[ax[3]]
        if key ~= cv.key then
          cv.key, cv.top = key, T.curve(ty, b, a, 1)
          local top2 = max(200, cv.top)
          for k = 0, N - 1 do
            cv.ys[k] = gy2 + floor(gh / 2 - T.curve(ty, b, a, -1 + 2 * k / (N - 1)) / top2 * (gh / 2 - 6)) - 1
          end
        end
        return cv
      end
      for k = 0, N - 1 do
        local dot = box(gx + 4 + floor(k * (gw - 12) / (N - 1)), gy2, 3, 3, C.accent, 1)
        live(dot, "y", function() return curve().ys[k] end)
      end
      text(gx + 4, gy2 + 2, gw - 8, function()
        local a = tu.sel[1]
        local was = T.curve(r.type, r.bytes, a, 1)
        was = was and floor(was + 0.5)
        return ({ "Roll", "Pitch", "Yaw" })[a] .. (was and was ~= floor(curve().top + 0.5) and (" was " .. was) or "")
      end, F_S, C.muted)
    end
    -- edit bar: − value +  (the wheel edits the ringed cell too)
    if writable then
      local ey = gy + 30 + 3 * (rh + 4) + 2
      local eh = min(40, H - 46 - ey - 4)
      local function bump(d)
        if locked() then return end
        local c = cols[tu.sel[2]]
        local i = T.byte(tu.sel[1], tu.sel[2])
        b[i] = max(c[3], min(c[4], b[i] + d))
      end
      tu.bump = bump
      button(8, ey, 70, eh, "-", function() bump(-1) end)
      text(84, ey + (eh > 34 and 2 or -2), 150, function() return ({ "Roll", "Pitch", "Yaw" })[tu.sel[1]] .. " " .. cols[tu.sel[2]][1] end, F_S, C.muted, CENTER)
      text(84, ey + (eh > 34 and 16 or 10), 150, function() return tostring(cols[tu.sel[2]][2](b[T.byte(tu.sel[1], tu.sel[2])])) end, F_B + BOLD, C.text, CENTER)
      button(240, ey, 70, eh, "+", function() bump(1) end)
    end
  elseif tu.view == "FILTERS" then
    -- Betaflight's simplified filter sliders: Gyro / D Tuning ON lets the multiplier set the filters
    local b = tu.sedit
    text(8, top + 6, W - 16, "Simplified Filter (PID Profile " .. (tu.prof and tu.prof.pid or "?") .. ")", F_S, C.muted)
    for k, f in ipairs(T.FILT) do
      local y, i = top + 28 + (k - 1) * 44, f[2]
      local off = not f[5] and b[i - 1] ~= 1                -- a multiplier does nothing while its tuning is OFF
      box(4, y, W - 8, 40, C.surface, 4)
      text(12, y + 9, 200, f[1], F_B, off and C.muted or C.text)
      text(W - 200, y + 9, 70, function() return T.filtShow(f, b[i]) end, F_B + BOLD,
        function() return b[i] ~= tu.simple.bytes[i] and C.accent or (off and C.muted or C.text) end, CENTER)
      if writable then
        local function bump(d) if not locked() then b[i] = max(f[3], min(f[4], b[i] + d)) end end
        if f[5] then
          button(W - 124, y + 2, 116, 36, b[i] == 1 and "Turn OFF" or "Turn ON", function() bump(b[i] == 1 and -1 or 1); wgt.dirty = true end, C.rule, C.text, F_S)
        else
          button(W - 270, y + 2, 64, 36, "-", function() bump(-5) end, C.rule)
          button(W - 124, y + 2, 64, 36, "+", function() bump(5) end, C.rule)
        end
      end
    end
    text(8, top + 28 + 4 * 44 + 2, W - 16, "Higher = less filtering, quicker; lower = smoother. The FC works out the filters.", F_S, C.muted)
  else
    local b = tu.sedit
    -- Betaflight's 8 sliders in its order, 4 a page so each row is finger-sized
    local pg = tu.ppage or 1
    text(8, top + 6, 220, "PID Tuning: " .. (T.PIDMODE[b[1]] or "?") .. (b[1] == 1 and " (roll, pitch)" or b[1] == 2 and " (all axes)" or ""), F_S, C.muted)
    -- Sliders 1-4 / 5-8, or Numbers: the P I D D Max FF table the FC works out from the sliders (as Configurator)
    for k, v in ipairs({ { "Sliders 1-4", 1 }, { "Sliders 5-8", 2 }, { "Numbers", 3 } }) do
      local on = pg == v[2]
      button(W - 254 + (k - 1) * 84, top - 2, 82, 36, v[1], function() tu.ppage = v[2]; wgt.dirty = true end,
        on and C.accent or C.surface, on and C.dark or C.text, F_S)
    end
    if pg == 3 then
      local HD = { "P", "I", "D", "D Max", "FF" }
      local cw, x0, y = floor((W - 96) / 5), 88, top + 44
      for c = 1, 5 do text(x0 + (c - 1) * cw, y, cw, HD[c], F_S, C.muted, CENTER) end
      for a, an in ipairs({ "Roll", "Pitch", "Yaw" }) do
        local yy = y + 20 + (a - 1) * 42
        box(4, yy, W - 8, 38, C.surface, 4)
        text(12, yy + 9, 70, an, F_B, C.text)
        for c = 1, 5 do
          text(x0 + (c - 1) * cw, yy + 9, cw, function()
            local o, n = tu.pvBase, T.diff(tu.simple.bytes, b) > 0 and tu.pvNew
            local ov, nv = o and o[a][c], n and n[a][c]
            if not ov then return "-" end
            return (nv and nv ~= ov) and (ov .. ">" .. nv) or tostring(ov)
          end, F_B, function()
            local o, n = tu.pvBase, T.diff(tu.simple.bytes, b) > 0 and tu.pvNew
            return o and n and n[a][c] ~= o[a][c] and C.accent or C.text
          end, CENTER)
        end
      end
      text(8, y + 20 + 3 * 42 + 4, W - 16, "Worked out by the FC from the sliders; nothing is saved here.", F_S, C.muted)
      return
    end
    local ph, y1 = min(42, floor((H - 46 - top - 36 - 32) / 4)), top + 36   -- 2 lines left for the PID preview
    for k = pg * 4 - 3, pg * 4 do
      local f = T.SIMPLE[k]
      local y = y1 + (k - pg * 4 + 3) * ph
      box(4, y, W - 8, ph - 2, C.surface, 4)
      text(12, y + (f[3] ~= "" and 1 or floor((ph - 22) / 2)), 200, f[1], F_B, C.text)
      if f[3] ~= "" then text(12, y + ph - 18, 200, f[3], F_S, C.muted) end
      text(W - 200, y + floor((ph - 22) / 2), 70, function() return string.format("%.2f", b[f[2]] / 100) end, F_B + BOLD,
        function() return b[f[2]] ~= tu.simple.bytes[f[2]] and C.accent or C.text end, CENTER)
      if writable then
        local function bump(d) if not locked() then b[f[2]] = max(0, min(200, b[f[2]] + d)) end end
        button(W - 270, y + 1, 64, ph - 4, "-", function() bump(-5) end, C.rule)
        button(W - 124, y + 1, 64, ph - 4, "+", function() bump(5) end, C.rule)
      end
    end
    -- what the sliders do to the PIDs (the FC calculates it, nothing is saved)
    text(8, y1 + 4 * ph + 1, W - 16, function()
      if T.diff(tu.simple.bytes, b) == 0 then return "" end
      return tu.pvLine or "Calculating the PIDs..."
    end, F_S, C.muted)
  end
end

-- overlays: confirm, busy, result, leave-with-changes
local function tuneOverlay(wgt, W, H)
  local tu = wgt.tune
  if not tu.phase then return end
  local job = tu.restoreJob or tuneJob(wgt)
  cover(W, H, 0)
  box(24, 56, W - 48, H - 112, C.surface, 10)
  local name = wgt.st.craft and wgt.st.craft.name or "the FC"
  local bx, by, bw = 40, H - 112, floor((W - 96) / 2)
  if tu.phase == "confirm" then
    local what = job.restore and ("Put the previous " .. job.name .. " back on " .. name .. "?")
      or ("Write " .. T.diff(job.old, job.new) .. (T.diff(job.old, job.new) == 1 and " change" or " changes") .. " to the " .. job.name .. " of " .. name .. "?")
    local pr = tu.prof and (job.read == 140 and ("PID Profile " .. tu.prof.pid) or ("Rate Profile " .. tu.prof.rate))
    text(40, 64, W - 80, what, F_B + BOLD, C.text)
    -- what changes, old > new (up to 4 lines), so nothing is written on trust
    local lines = job.restore and {} or T.changeLines(job.read, job.old, job.new)
    local ly = 92
    if pr then text(40, ly, W - 80, pr, F_S, C.muted); ly = ly + 18 end
    for k = 1, min(4, #lines) do
      text(52, ly, W - 104, (k == 4 and #lines > 4) and ("+" .. (#lines - 3) .. " more") or lines[k], F_S, C.text)
      ly = ly + 18
    end
    text(40, by - 24, W - 80, job.restore and "Disarmed is checked first, then saved and read back."
      or "Try = runs, not saved. Save = saved on the FC. Old values backed up.", F_S, C.muted)
    local function go(try)
      if getTime() - (tu.at or 0) > 6000 then                     -- open over 60 s: the FC may have changed
        tu.restoreJob, tu.ok, tu.kind, tu.noRestore = nil, false, "none", true
        return tuneSet(wgt, "result", "Expired, open again")
      end
      tu.restoreJob = nil; job.try = try; tuneWrite(wgt, job)
    end
    if job.restore then
      button(bx, by, bw, 44, "Cancel", function() tu.restoreJob = nil; tuneSet(wgt, nil) end, C.rule)
      button(bx + bw + 16, by, bw, 44, "Restore", function() go(false) end, C.accent, C.dark)
    else
      local b3 = floor((W - 80 - 24) / 3)
      button(bx, by, b3, 44, "Cancel", function() tu.restoreJob = nil; tuneSet(wgt, nil) end, C.rule)
      button(bx + b3 + 12, by, b3, 44, "Try", function() go(true) end, C.rule)
      button(bx + 2 * (b3 + 12), by, b3, 44, "Save to FC", function() go(false) end, C.accent, C.dark)
    end
  elseif tu.phase == "compare" then              -- rates type change, step 2: old and new feel side by side
    local old, b = tu.cmpOld, tu.redit
    if not old then tuneSet(wgt, nil) return end
    local t0, t1 = T.RTYPE[old[23]], T.RTYPE[b[23]]
    text(40, 62, W - 80, "Step 2 of 3: compare", F_S, C.muted)
    if tu.conv or t0 == t1 then
      text(40, 90, W - 80, "Working out the same feel...", F_T, C.text)
      return
    end
    text(40, 78, W - 80, "Rates Type " .. t0 .. " > " .. t1, F_B + BOLD, C.text)
    local lines = T.changeLines(111, old, b)
    for k = 2, #lines do text(52, 68 + k * 18, 230, lines[k], F_S, C.text) end
    -- roll: old curve grey, new accent (same scale)
    local gx, gy, gw, gh = 290, 100, W - 330, by - 130
    box(gx, gy, gw, gh, C.bg, 6)
    box(gx + floor(gw / 2), gy + 4, 1, gh - 8, C.rule)
    local top2 = max(200, T.curve(t0, old, 1, 1) or 200, T.curve(t1, b, 1, 1) or 200)
    for k = 0, 16 do
      local x = -1 + k / 8
      for j, c in ipairs({ { t0, old, C.muted }, { t1, b, C.accent } }) do
        local v = T.curve(c[1], c[2], 1, x) or 0
        box(gx + 4 + floor(k * (gw - 12) / 16), gy + floor(gh / 2 - v / top2 * (gh / 2 - 6)) - 1, 3, 3, c[3], 1)
      end
    end
    text(52, 68 + (#lines + 1) * 18, 230, "Curve, roll: grey now, yellow new", F_S, C.muted)
    text(40, by - 24, W - 80, (tu.cmpHow or "") .. " Nothing is sent yet.", F_S, C.muted)
    button(bx, by, bw, 44, "Back", function()
      for i = 1, #old do b[i] = old[i] end
      tu.cmpOld = nil; tuneSet(wgt, nil)
    end, C.rule)
    button(bx + bw + 16, by, bw, 44, "Next", function() tu.cmpOld = nil; tuneSet(wgt, "confirm") end, C.accent, C.dark)
  elseif tu.phase == "profile" then
    local s2 = wgt.st.fc.status or {}
    local pid = tu.pick == "pid"
    local count = min(8, pid and (s2.pidCount or 4) or (s2.rateCount or 4))
    local now = pid and s2.pidProfile or s2.rateProfile
    text(40, 70, W - 80, (pid and "PID" or "Rate") .. " profile for " .. name, F_T, C.text)
    text(40, 104, W - 80, "The FC switches and saves it. Disarmed is checked first.", F_S, C.muted)
    local cw = floor((W - 80 - (count - 1) * 8) / count)
    for k = 1, count do
      button(40 + (k - 1) * (cw + 8), H >= 300 and 132 or 120, cw, H >= 300 and 48 or 34, tostring(k), function()
        if k ~= now then profileSwitch(wgt, tu.pick, k) end
      end, k == now and C.accent or C.rule, k == now and C.dark or C.text)
    end
    button(bx, by, bw, 44, "Cancel", function() tuneSet(wgt, nil) end, C.rule)
  elseif tu.phase == "pswitch" then
    local s2 = wgt.st.fc.status or {}
    local pid = tu.pick == "pid"
    local label = pid and "PID Profile " or "Rate Profile "
    text(40, 70, W - 80, "Switch " .. name .. " to " .. label .. tu.pickTo .. "?", F_T, C.text)
    text(40, 112, W - 80, "Now " .. label .. tostring(pid and s2.pidProfile or s2.rateProfile) .. ". The FC switches and saves it; disarmed is checked first.", F_S, C.muted)
    button(bx, by, bw, 44, "Cancel", function() tuneSet(wgt, nil) end, C.rule)
    button(bx + bw + 16, by, bw, 44, "Switch", function() profileSwitch(wgt, tu.pick, tu.pickTo) end, C.accent, C.dark)
  elseif tu.phase == "busy" then
    text(40, 90, W - 80, function() return (tu.msg or "") .. "..." end, F_T, C.text, CENTER)
    text(40, 140, W - 80, "Keep the craft disarmed and the link up.", F_S, C.muted, CENTER)
  elseif tu.phase == "result" then
    local head = { saved = "Saved and verified", active = "Active until power off", unknown = "Unknown - read again",
      trying = "Trying - not saved", reverted = "Old values back" }
    text(40, 72, W - 80, head[tu.kind] or "Nothing changed", F_T, (tu.kind == "active" or tu.kind == "unknown") and C.warn or C.text)
    if tu.kind == "trying" then
      text(40, 108, W - 80, "Fly it. TUNE shows Keep and Revert; unplugging the battery also puts the saved values back.", F_B, C.muted)
    elseif tu.msg ~= "Saved and checked" then text(40, 108, W - 80, tu.msg or "", F_B, C.muted) end
    local uid = wgt.st.craft and wgt.st.craft.uid or "unknown"
    local read = tu.lastRead or (tu.view == "RATES" and 111 or 140)
    local bak = not tu.noRestore and tu.kind ~= "none" and tu.kind ~= "trying" and tu.kind ~= "reverted" and store.load(uid .. "-bak-" .. read)
    button(bx, by, bw, 44, "OK", function() tu.noRestore = nil; tuneSet(wgt, nil) end, C.accent, C.dark)
    if tu.retry then
      button(bx + bw + 16, by, bw, 44, "Retry", function() local j = tu.retry; tu.retry = nil; tuneWrite(wgt, j) end, C.rule)
    elseif bak and bak.hex then
      button(bx + bw + 16, by, bw, 44, "Restore previous", function()   -- History: the one restore, with its checks
        tu.noRestore = nil; tuneSet(wgt, nil); wgt.goSub("TUNE", "HISTORY")
      end, C.rule)
    end
  elseif tu.phase == "leave" then
    text(40, 80, W - 80, tuneChanges(wgt) .. (tuneChanges(wgt) == 1 and " change" or " changes") .. " not saved.", F_T, C.text)
    local w3 = floor((W - 112) / 3)
    button(40, by, w3, 44, "Stay", function() tuneSet(wgt, nil) end, C.rule)
    button(56 + w3, by, w3, 44, "Discard", function()
      if tu.rates then tu.redit = T.copy(tu.rates.bytes) end
      if tu.simple then tu.sedit = T.copy(tu.simple.bytes) end
      local to = tu.leaveTo; tuneSet(wgt, nil); wgt.goPage(to)
    end, C.rule, C.errText)                                   -- throws the edits away: red, like Remove
    button(72 + 2 * w3, by, w3, 44, "Save", function() tuneSet(wgt, "confirm") end, C.accent, C.dark)
  end
end

return { read = tuneRead, set = tuneSet, changes = tuneChanges, page = pageTune, overlay = tuneOverlay }
end
